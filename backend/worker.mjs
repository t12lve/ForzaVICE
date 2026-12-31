import { EmailMessage } from "cloudflare:email";

// ForzaVICE Online Leaderboard & Contact Worker (Workers Free + D1 Free — $0 guaranteed)
// Top 100 seasonal (monthly UTC reset) + #101 Kushamne (12) always pinned last.

const API_VERSION = "1.0.0";
const TOP_LIMIT = 100;
const LEADERBOARD_CACHE_TTL_MS = 60_000;
const ARCHIVES_CACHE_TTL_MS = 6 * 3600_000;

const KUSHAMNE_ENTRY = Object.freeze({
  rank: 101,
  display_name: "Kushamne",
  score: 12,
  total_banked: 12,
  best_chain: 12,
  is_vip: true,
  always_last: true,
});

const RESERVED_NAMES = new Set([
  "kushamne", "admin", "administrator", "moderator", "mod",
  "system", "forzavice", "horizon", "rockstar", "official", "support",
  "pilote supprime", "deleted driver",
]);

const BANNED_FRAGMENTS = [
  "nigger", "nigga", "faggot", "hitler", "nazi", "rape", "pedophil",
  "kkk", "terrorist", "suicide", "cunt", "whore", "slut", "encule",
  "fdp", "salope", "pute", "connard", "batard",
];

// Ephemeral in-memory isolate cache & rate limiter (zero PII stored in D1)
const memCache = {
  leaderboard: new Map(), // seasonId -> { json, etag, expiresAt }
  archives: null,         // { json, etag, expiresAt }
};
const rateBuckets = new Map(); // key -> { count, resetAt }
let ephemeralSalt = null;
function getEphemeralSalt() {
  if (!ephemeralSalt) ephemeralSalt = crypto.randomUUID();
  return ephemeralSalt;
}

function nowSec() {
  return Math.floor(Date.now() / 1000);
}

function getSeasonInfo(date = new Date()) {
  const y = date.getUTCFullYear();
  const m = date.getUTCMonth() + 1;
  const seasonId = `${y}-${String(m).padStart(2, "0")}`;
  const nextY = m === 12 ? y + 1 : y;
  const nextM = m === 12 ? 1 : m + 1;
  const nextReset = Math.floor(Date.UTC(nextY, nextM - 1, 1, 0, 0, 0) / 1000);
  return { seasonId, nextReset };
}

function getPreviousSeasonId(date = new Date()) {
  const y = date.getUTCFullYear();
  const m = date.getUTCMonth() + 1;
  const prevY = m === 1 ? y - 1 : y;
  const prevM = m === 1 ? 12 : m - 1;
  return `${prevY}-${String(prevM).padStart(2, "0")}`;
}

function isValidSeasonId(s) {
  return typeof s === "string" && /^\d{4}-(0[1-9]|1[0-2])$/.test(s);
}

function corsHeaders(request) {
  const origin = request.headers.get("Origin") || "";
  const allowed =
    origin === "https://t12lve.github.io" ||
    /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin);
  return {
    "Access-Control-Allow-Origin": allowed ? origin : "https://t12lve.github.io",
    "Access-Control-Allow-Methods": "GET, POST, PATCH, DELETE, OPTIONS",
    "Access-Control-Allow-Headers": "Content-Type, Authorization, If-None-Match, X-Admin-Key, X-FV-Proof",
    "Access-Control-Max-Age": "86400",
    "Vary": "Origin",
    "X-Content-Type-Options": "nosniff",
  };
}

function jsonResponse(request, data, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...corsHeaders(request),
      ...extraHeaders,
    },
  });
}

async function sha256Hex(input) {
  const buf = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", buf);
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function ipBucketKey(request, action) {
  const ip = request.headers.get("CF-Connecting-IP") || "unknown";
  const h = await sha256Hex(`${getEphemeralSalt()}:${action}:${ip}`);
  return `${action}:${h.slice(0, 16)}`;
}

function checkRateLimit(key, maxCount, windowMs) {
  const now = Date.now();
  // Periodic light cleanup so map stays small
  if (rateBuckets.size > 2000) {
    for (const [k, v] of rateBuckets) {
      if (v.resetAt <= now) rateBuckets.delete(k);
    }
  }
  const cur = rateBuckets.get(key);
  if (!cur || cur.resetAt <= now) {
    rateBuckets.set(key, { count: 1, resetAt: now + windowMs });
    return { allowed: true, retryAfterSec: 0 };
  }
  if (cur.count >= maxCount) {
    return { allowed: false, retryAfterSec: Math.max(1, Math.ceil((cur.resetAt - now) / 1000)) };
  }
  cur.count += 1;
  return { allowed: true, retryAfterSec: 0 };
}

function validateDisplayName(raw) {
  if (typeof raw !== "string") return { ok: false, error: "invalid_name" };
  const cleaned = raw.trim().replace(/\s+/g, " ");
  if (cleaned.length < 3 || cleaned.length > 16) {
    return { ok: false, error: "name_length_3_16" };
  }
  if (!/^[A-Za-z0-9 _.-]+$/.test(cleaned)) {
    return { ok: false, error: "name_chars_alnum_only" };
  }
  const lower = cleaned.toLowerCase();
  if (RESERVED_NAMES.has(lower)) {
    return { ok: false, error: "name_reserved" };
  }
  const compact = lower.replace(/[^a-z0-9]/g, "");
  for (const bad of BANNED_FRAGMENTS) {
    if (compact.includes(bad)) {
      return { ok: false, error: "name_not_allowed" };
    }
  }
  return { ok: true, name: cleaned, lower };
}

function generateSecretToken() {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function extractBearer(request) {
  const h = request.headers.get("Authorization") || "";
  if (!h.startsWith("Bearer ")) return null;
  const tok = h.slice(7).trim();
  return tok.length >= 32 && tok.length <= 128 ? tok : null;
}

async function authenticatePlayer(request, env) {
  const tok = extractBearer(request);
  if (!tok) return null;
  const hash = await sha256Hex(tok);
  const row = await env.DB.prepare(
    "SELECT player_id, display_name, opted_in, consent_ver, consent_at, mod_version, banned, created_at, last_seen_at FROM players WHERE secret_hash = ? LIMIT 1"
  ).bind(hash).first();
  return row || null;
}

async function parseJsonBody(request, maxBytes = 8192) {
  const text = await request.text();
  if (text.length > maxBytes) {
    throw new Error("payload_too_large");
  }
  try {
    const parsed = JSON.parse(text);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      throw new Error("invalid_json");
    }
    return parsed;
  } catch {
    throw new Error("invalid_json");
  }
}

function invalidateSeasonCache(seasonId) {
  memCache.leaderboard.delete(seasonId);
}

async function handleGetLeaderboard(request, env, url) {
  const { seasonId: curSeason, nextReset } = getSeasonInfo();
  const reqSeason = url.searchParams.get("season");
  const seasonId = !reqSeason || reqSeason === "current" ? curSeason : reqSeason;
  if (!isValidSeasonId(seasonId)) {
    return jsonResponse(request, { error: "invalid_season" }, 400);
  }

  const now = Date.now();
  const cached = memCache.leaderboard.get(seasonId);
  if (cached && cached.expiresAt > now) {
    if (request.headers.get("If-None-Match") === cached.etag) {
      return new Response(null, {
        status: 304,
        headers: {
          ...corsHeaders(request),
          "ETag": cached.etag,
          "Cache-Control": "public, max-age=60, stale-while-revalidate=30",
        },
      });
    }
    return new Response(cached.json, {
      status: 200,
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        ...corsHeaders(request),
        "ETag": cached.etag,
        "Cache-Control": "public, max-age=60, stale-while-revalidate=30",
        "X-Cache": "HIT-MEM",
      },
    });
  }

  const totalQ = env.DB.prepare(`
    SELECT p.display_name, s.total_banked, s.best_chain, s.best_drift, s.max_kmh, s.submitted_at
    FROM season_scores s
    JOIN players p ON p.player_id = s.player_id
    WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
    ORDER BY s.total_banked DESC, s.best_chain DESC, s.submitted_at ASC
    LIMIT ?
  `).bind(seasonId, TOP_LIMIT);

  const chainQ = env.DB.prepare(`
    SELECT p.display_name, s.total_banked, s.best_chain, s.best_drift, s.max_kmh, s.submitted_at
    FROM season_scores s
    JOIN players p ON p.player_id = s.player_id
    WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
    ORDER BY s.best_chain DESC, s.total_banked DESC, s.submitted_at ASC
    LIMIT ?
  `).bind(seasonId, TOP_LIMIT);

  const countQ = env.DB.prepare(`
    SELECT COUNT(*) AS cnt
    FROM season_scores s
    JOIN players p ON p.player_id = s.player_id
    WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
  `).bind(seasonId);

  const [totalRes, chainRes, countRes] = await env.DB.batch([totalQ, chainQ, countQ]);

  const totalList = (totalRes.results || []).map((r, i) => ({
    rank: i + 1,
    display_name: r.display_name,
    score: r.total_banked,
    total_banked: r.total_banked,
    best_chain: r.best_chain,
    best_drift: r.best_drift,
    max_kmh: Math.round(r.max_kmh || 0),
    is_vip: false,
    always_last: false,
  }));
  totalList.push({ ...KUSHAMNE_ENTRY });

  const chainList = (chainRes.results || []).map((r, i) => ({
    rank: i + 1,
    display_name: r.display_name,
    score: r.best_chain,
    total_banked: r.total_banked,
    best_chain: r.best_chain,
    best_drift: r.best_drift,
    max_kmh: Math.round(r.max_kmh || 0),
    is_vip: false,
    always_last: false,
  }));
  chainList.push({ ...KUSHAMNE_ENTRY });

  const payload = {
    api_version: API_VERSION,
    season_id: seasonId,
    is_current: seasonId === curSeason,
    resets_at_utc: nextReset,
    updated_at: nowSec(),
    player_count: countRes.results?.[0]?.cnt || 0,
    total: totalList,
    chain: chainList,
  };
  const json = JSON.stringify(payload);
  const etag = `"${(await sha256Hex(json)).slice(0, 16)}"`;
  memCache.leaderboard.set(seasonId, {
    json,
    etag,
    expiresAt: now + LEADERBOARD_CACHE_TTL_MS,
  });

  if (request.headers.get("If-None-Match") === etag) {
    return new Response(null, {
      status: 304,
      headers: {
        ...corsHeaders(request),
        "ETag": etag,
        "Cache-Control": "public, max-age=60, stale-while-revalidate=30",
      },
    });
  }

  return new Response(json, {
    status: 200,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...corsHeaders(request),
      "ETag": etag,
      "Cache-Control": "public, max-age=60, stale-while-revalidate=30",
      "X-Cache": "MISS",
    },
  });
}

async function handleGetArchives(request, env) {
  const now = Date.now();
  if (memCache.archives && memCache.archives.expiresAt > now) {
    if (request.headers.get("If-None-Match") === memCache.archives.etag) {
      return new Response(null, {
        status: 304,
        headers: {
          ...corsHeaders(request),
          "ETag": memCache.archives.etag,
          "Cache-Control": "public, max-age=3600",
        },
      });
    }
    return new Response(memCache.archives.json, {
      status: 200,
      headers: {
        "Content-Type": "application/json; charset=utf-8",
        ...corsHeaders(request),
        "ETag": memCache.archives.etag,
        "Cache-Control": "public, max-age=3600",
      },
    });
  }

  const rows = await env.DB.prepare(
    "SELECT season_id, board_kind, rank, display_name, score FROM season_archives ORDER BY season_id DESC, board_kind ASC, rank ASC LIMIT 120"
  ).all();

  const bySeason = {};
  for (const r of rows.results || []) {
    if (!bySeason[r.season_id]) {
      bySeason[r.season_id] = { season_id: r.season_id, total: [], chain: [] };
    }
    const bucket = r.board_kind === "chain" ? bySeason[r.season_id].chain : bySeason[r.season_id].total;
    bucket.push({ rank: r.rank, display_name: r.display_name, score: r.score });
  }

  const json = JSON.stringify({ seasons: Object.values(bySeason) });
  const etag = `"${(await sha256Hex(json)).slice(0, 16)}"`;
  memCache.archives = { json, etag, expiresAt: now + ARCHIVES_CACHE_TTL_MS };

  return new Response(json, {
    status: 200,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...corsHeaders(request),
      "ETag": etag,
      "Cache-Control": "public, max-age=3600",
    },
  });
}

async function handleRegister(request, env) {
  const rl = checkRateLimit(await ipBucketKey(request, "reg"), 5, 10 * 60_000);
  if (!rl.allowed) {
    return jsonResponse(request, { error: "rate_limited", retry_after: rl.retryAfterSec }, 429, {
      "Retry-After": String(rl.retryAfterSec),
    });
  }

  let body;
  try {
    body = await parseJsonBody(request, 2048);
  } catch (e) {
    return jsonResponse(request, { error: e.message }, 400);
  }

  if (body.age_confirmed !== true) {
    return jsonResponse(request, { error: "age_confirmation_required" }, 400);
  }
  const consentVer = typeof body.consent_ver === "string" && body.consent_ver.length >= 4 && body.consent_ver.length <= 32
    ? body.consent_ver.trim()
    : null;
  if (!consentVer) {
    return jsonResponse(request, { error: "consent_version_required" }, 400);
  }

  const check = validateDisplayName(body.display_name);
  if (!check.ok) {
    return jsonResponse(request, { error: check.error }, 400);
  }

  const modVersion = typeof body.mod_version === "string" ? body.mod_version.slice(0, 24) : "unknown";
  const playerId = crypto.randomUUID();
  const secretToken = generateSecretToken();
  const secretHash = await sha256Hex(secretToken);
  const ts = nowSec();

  try {
    await env.DB.prepare(`
      INSERT INTO players (player_id, secret_hash, display_name, name_lower, opted_in, consent_ver, consent_at, mod_version, banned, created_at, last_seen_at)
      VALUES (?, ?, ?, ?, 1, ?, ?, ?, 0, ?, ?)
    `).bind(playerId, secretHash, check.name, check.lower, consentVer, ts, modVersion, ts, ts).run();
  } catch (e) {
    const msg = String(e?.message || "");
    if (msg.includes("UNIQUE") || msg.includes("name_lower")) {
      return jsonResponse(request, { error: "name_taken" }, 409);
    }
    return jsonResponse(request, { error: "register_failed" }, 500);
  }

  return jsonResponse(request, {
    player_id: playerId,
    secret_token: secretToken,
    display_name: check.name,
    opted_in: true,
    season_id: getSeasonInfo().seasonId,
  }, 201);
}

async function handleSubmitScore(request, env) {
  const player = await authenticatePlayer(request, env);
  if (!player) {
    return jsonResponse(request, { error: "unauthorized" }, 401);
  }
  if (player.banned) {
    return jsonResponse(request, { error: "account_suspended" }, 403);
  }
  if (!player.opted_in) {
    return jsonResponse(request, { error: "opted_out" }, 403);
  }

  const rl = checkRateLimit(`score:${player.player_id}`, 1, 55_000);
  if (!rl.allowed) {
    return jsonResponse(request, { error: "rate_limited", retry_after: rl.retryAfterSec }, 429, {
      "Retry-After": String(rl.retryAfterSec),
    });
  }

  let body;
  try {
    body = await parseJsonBody(request, 4096);
  } catch (e) {
    return jsonResponse(request, { error: e.message }, 400);
  }

  const { seasonId: curSeason, nextReset } = getSeasonInfo();
  const reqSeason = typeof body.season_id === "string" ? body.season_id : curSeason;
  if (reqSeason !== curSeason) {
    return jsonResponse(request, { error: "season_mismatch", current_season: curSeason, resets_at_utc: nextReset }, 409);
  }

  const totalBanked = Math.floor(Number(body.total_banked));
  const bestChain = Math.floor(Number(body.best_chain));
  const bestDrift = Math.floor(Number(body.best_drift || 0));
  const bestJumpM = Number(body.best_jump_m || 0);
  const maxKmh = Number(body.max_kmh || 0);
  const seasonSeq = Math.floor(Number(body.season_seq || 0));
  const seasonSkills = Math.floor(Number(body.season_skills || 0));
  const seasonChainHash = typeof body.season_chain_hash === "string" ? body.season_chain_hash.slice(0, 32) : "0000000000000000";
  const seasonSig = typeof body.season_sig === "string" ? body.season_sig.trim().toLowerCase() : "";
  const modVersion = typeof body.mod_version === "string" ? body.mod_version.slice(0, 24) : player.mod_version;

  if (
    !Number.isFinite(totalBanked) || totalBanked < 0 ||
    !Number.isFinite(bestChain) || bestChain < 0 ||
    !Number.isFinite(bestDrift) || bestDrift < 0 ||
    !Number.isFinite(bestJumpM) || bestJumpM < 0 ||
    !Number.isFinite(maxKmh) || maxKmh < 0 ||
    !Number.isFinite(seasonSeq) || seasonSeq < 0 ||
    !Number.isFinite(seasonSkills) || seasonSkills < 0
  ) {
    return jsonResponse(request, { error: "invalid_metrics" }, 400);
  }

  // Layer 1 anti-tamper: verify mod SHA-256 seasonal integrity seal
  const j10 = Math.floor(bestJumpM * 10 + 0.5);
  const k10 = Math.floor(maxKmh * 10 + 0.5);
  const expectedSigPayload = `FV2|SIG|9f4c2a7e1b8d|${curSeason}|${totalBanked}|${bestChain}|${bestDrift}|${j10}|${k10}|${seasonSeq}|${seasonSkills}|${seasonChainHash}`;
  const expectedSig = (await sha256Hex(expectedSigPayload)).slice(0, 32);
  const sigMatches = seasonSig.length === 32 && seasonSig === expectedSig;
  if ((totalBanked > 0 || bestChain > 0) && !sigMatches) {
    return jsonResponse(request, { error: "integrity_check_failed" }, 400);
  }

  const ts = nowSec();
  const existing = await env.DB.prepare(
    "SELECT total_banked, best_chain, last_seq, flagged, flag_reason, submitted_at FROM season_scores WHERE season_id = ? AND player_id = ?"
  ).bind(curSeason, player.player_id).first();

  // Layer 2 anti-cheat: companion attestation + sequence/skills coherence + velocity sanity
  let flagged = existing?.flagged ? 1 : 0;
  let flagReason = existing?.flag_reason || null;
  const flag = (reason) => {
    flagged = 1;
    flagReason = flagReason ? `${flagReason},${reason}` : reason;
  };

  if (env.COMPANION_PROOF_KEY) {
    const proofHdr = (request.headers.get("X-FV-Proof") || "").trim().toLowerCase();
    const expectedProof = (await sha256Hex(
      `${env.COMPANION_PROOF_KEY}|${player.player_id}|${curSeason}|${totalBanked}|${bestChain}|${seasonSeq}|${seasonSig}`
    )).slice(0, 32);
    if (proofHdr !== expectedProof) {
      flag("unverified_client");
    }
  }

  if (totalBanked > 0 && seasonSeq < 1) flag("missing_seq");
  if (seasonSeq > 0 && seasonSkills < seasonSeq) flag("skills_lt_seq");
  if (seasonSeq > 0 && totalBanked > seasonSeq * 450_000) flag("points_per_chain_cap");
  if (totalBanked > 250_000_000) flag("total_cap");
  if (bestChain > 25_000_000) flag("chain_cap");
  if (bestChain > totalBanked && bestChain > 0) flag("chain_gt_total");
  if (bestDrift > 5_000_000) flag("drift_cap");
  if (bestJumpM > 650) flag("jump_cap");
  if (maxKmh > 680) flag("speed_cap");

  if (existing) {
    const dt = Math.max(60, ts - (existing.submitted_at || ts));
    const delta = totalBanked - (existing.total_banked || 0);
    const maxDelta = Math.max(450_000, dt * 12_000);
    if (delta > maxDelta) {
      flag("velocity_spike");
    }
    if (delta > 0 && seasonSeq <= (existing.last_seq || 0)) {
      flag("non_monotonic_seq");
    }
  } else if (totalBanked > 15_000_000) {
    flag("first_submit_spike");
  }

  const finalTotal = existing ? Math.max(existing.total_banked, totalBanked) : totalBanked;
  const finalChain = existing ? Math.max(existing.best_chain, bestChain) : bestChain;
  const finalSeq = existing ? Math.max(existing.last_seq || 0, seasonSeq) : seasonSeq;

  await env.DB.batch([
    env.DB.prepare(`
      INSERT INTO season_scores (season_id, player_id, total_banked, best_chain, best_drift, best_jump_m, max_kmh, last_seq, last_skills, sig_ok, flagged, flag_reason, submitted_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(season_id, player_id) DO UPDATE SET
        total_banked = excluded.total_banked,
        best_chain = excluded.best_chain,
        best_drift = MAX(season_scores.best_drift, excluded.best_drift),
        best_jump_m = MAX(season_scores.best_jump_m, excluded.best_jump_m),
        max_kmh = MAX(season_scores.max_kmh, excluded.max_kmh),
        last_seq = MAX(season_scores.last_seq, excluded.last_seq),
        last_skills = MAX(season_scores.last_skills, excluded.last_skills),
        sig_ok = excluded.sig_ok,
        flagged = excluded.flagged,
        flag_reason = excluded.flag_reason,
        submitted_at = excluded.submitted_at
    `).bind(curSeason, player.player_id, finalTotal, finalChain, bestDrift, bestJumpM, maxKmh, finalSeq, seasonSkills, sigMatches ? 1 : 0, flagged, flagReason, ts),
    env.DB.prepare("UPDATE players SET last_seen_at = ?, mod_version = ? WHERE player_id = ?")
      .bind(ts, modVersion, player.player_id),
  ]);

  let rankTotal = null;
  let rankChain = null;
  if (!flagged) {
    const [rt, rc] = await env.DB.batch([
      env.DB.prepare(`
        SELECT COUNT(*) + 1 AS r FROM season_scores s
        JOIN players p ON p.player_id = s.player_id
        WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
          AND (s.total_banked > ? OR (s.total_banked = ? AND s.best_chain > ?))
      `).bind(curSeason, finalTotal, finalTotal, finalChain),
      env.DB.prepare(`
        SELECT COUNT(*) + 1 AS r FROM season_scores s
        JOIN players p ON p.player_id = s.player_id
        WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
          AND (s.best_chain > ? OR (s.best_chain = ? AND s.total_banked > ?))
      `).bind(curSeason, finalChain, finalChain, finalTotal),
    ]);
    rankTotal = rt.results?.[0]?.r || null;
    rankChain = rc.results?.[0]?.r || null;
    if ((rankTotal && rankTotal <= TOP_LIMIT) || (rankChain && rankChain <= TOP_LIMIT)) {
      invalidateSeasonCache(curSeason);
    }
  }

  return jsonResponse(request, {
    ok: true,
    season_id: curSeason,
    resets_at_utc: nextReset,
    total_banked: finalTotal,
    best_chain: finalChain,
    rank_total: rankTotal,
    rank_chain: rankChain,
  });
}

async function handleGetMe(request, env) {
  const player = await authenticatePlayer(request, env);
  if (!player) return jsonResponse(request, { error: "unauthorized" }, 401);

  const [scoresRes, archRes] = await env.DB.batch([
    env.DB.prepare(
      "SELECT season_id, total_banked, best_chain, best_drift, best_jump_m, max_kmh, submitted_at FROM season_scores WHERE player_id = ? ORDER BY season_id DESC"
    ).bind(player.player_id),
    env.DB.prepare(
      "SELECT season_id, board_kind, rank, display_name, score, archived_at FROM season_archives WHERE player_id = ? ORDER BY season_id DESC"
    ).bind(player.player_id),
  ]);

  return jsonResponse(request, {
    exported_at_utc: new Date().toISOString(),
    gdpr_notice: "Complete export of all personal/pseudonymous data held by ForzaVICE Leaderboard.",
    player: {
      player_id: player.player_id,
      display_name: player.display_name,
      opted_in: player.opted_in === 1,
      consent_ver: player.consent_ver,
      consent_at: player.consent_at,
      mod_version: player.mod_version,
      created_at: player.created_at,
      last_seen_at: player.last_seen_at,
    },
    season_scores: scoresRes.results || [],
    season_archives: archRes.results || [],
  });
}

async function handlePatchProfile(request, env) {
  const player = await authenticatePlayer(request, env);
  if (!player) return jsonResponse(request, { error: "unauthorized" }, 401);
  if (player.banned) return jsonResponse(request, { error: "account_suspended" }, 403);

  const rl = checkRateLimit(`prof:${player.player_id}`, 5, 5 * 60_000);
  if (!rl.allowed) {
    return jsonResponse(request, { error: "rate_limited", retry_after: rl.retryAfterSec }, 429);
  }

  let body;
  try {
    body = await parseJsonBody(request, 2048);
  } catch (e) {
    return jsonResponse(request, { error: e.message }, 400);
  }

  let newName = player.display_name;
  let newLower = player.display_name.toLowerCase();
  if (body.display_name !== undefined) {
    const check = validateDisplayName(body.display_name);
    if (!check.ok) return jsonResponse(request, { error: check.error }, 400);
    newName = check.name;
    newLower = check.lower;
  }

  const newOptIn = typeof body.opted_in === "boolean" ? (body.opted_in ? 1 : 0) : player.opted_in;
  const ts = nowSec();

  try {
    await env.DB.prepare(
      "UPDATE players SET display_name = ?, name_lower = ?, opted_in = ?, last_seen_at = ? WHERE player_id = ?"
    ).bind(newName, newLower, newOptIn, ts, player.player_id).run();
  } catch (e) {
    if (String(e?.message || "").includes("UNIQUE")) {
      return jsonResponse(request, { error: "name_taken" }, 409);
    }
    return jsonResponse(request, { error: "update_failed" }, 500);
  }

  invalidateSeasonCache(getSeasonInfo().seasonId);
  return jsonResponse(request, {
    ok: true,
    player_id: player.player_id,
    display_name: newName,
    opted_in: newOptIn === 1,
  });
}

async function handleDeleteMe(request, env) {
  const player = await authenticatePlayer(request, env);
  if (!player) return jsonResponse(request, { error: "unauthorized" }, 401);

  await env.DB.batch([
    env.DB.prepare("DELETE FROM season_scores WHERE player_id = ?").bind(player.player_id),
    env.DB.prepare("UPDATE season_archives SET display_name = 'Deleted Driver', player_id = NULL WHERE player_id = ?").bind(player.player_id),
    env.DB.prepare("DELETE FROM players WHERE player_id = ?").bind(player.player_id),
  ]);

  memCache.leaderboard.clear();
  memCache.archives = null;
  return jsonResponse(request, { ok: true, deleted: true });
}

function sanitizeHeaderValue(s, maxLen = 120) {
  return String(s || "")
    .replace(/[\r\n\t]+/g, " ")
    .replace(/[^\x20-\x7E\u00A0-\u024F]/g, "")
    .trim()
    .slice(0, maxLen);
}

function encodeMimeSubjectUtf8(subject) {
  const bytes = new TextEncoder().encode(subject);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return `=?UTF-8?B?${btoa(bin)}?=`;
}

async function handleContact(request, env) {
  const rl = checkRateLimit(await ipBucketKey(request, "contact"), 3, 30 * 60_000);
  if (!rl.allowed) {
    return jsonResponse(request, { error: "rate_limited", retry_after: rl.retryAfterSec }, 429, {
      "Retry-After": String(rl.retryAfterSec),
    });
  }

  let body;
  try {
    body = await parseJsonBody(request, 6144);
  } catch (e) {
    return jsonResponse(request, { error: e.message }, 400);
  }

  // Honeypot field for bots: silently accept without storing or emailing
  if (typeof body.website === "string" && body.website.trim().length > 0) {
    return jsonResponse(request, { ok: true, ticket_id: crypto.randomUUID().slice(0, 8) });
  }

  const allowedCats = new Set(["gdpr", "bug", "report", "feedback", "other"]);
  const category = allowedCats.has(body.category) ? body.category : "other";
  const subjectRaw = sanitizeHeaderValue(body.subject, 100);
  const message = typeof body.message === "string" ? body.message.trim().slice(0, 3000) : "";
  const replyEmailRaw = typeof body.reply_email === "string" ? body.reply_email.trim().slice(0, 120) : "";
  const playerId = typeof body.player_id === "string" ? body.player_id.trim().slice(0, 64) : "";

  if (subjectRaw.length < 3) {
    return jsonResponse(request, { error: "subject_too_short" }, 400);
  }
  if (message.length < 10) {
    return jsonResponse(request, { error: "message_too_short" }, 400);
  }
  if (replyEmailRaw && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(replyEmailRaw)) {
    return jsonResponse(request, { error: "invalid_reply_email" }, 400);
  }

  const ticketId = crypto.randomUUID().slice(0, 8).toUpperCase();
  const fullSubject = `[FORZAVICE] ${subjectRaw}`;
  const ts = nowSec();
  let emailSent = 0;

  if (env.CONTACT_EMAIL && env.CONTACT_FROM && env.CONTACT_TO) {
    try {
      const msgId = `<fv-${ticketId.toLowerCase()}-${ts}@forzavice>`;
      const dateHdr = new Date().toUTCString();
      const lines = [
        `From: ForzaVICE Contact <${env.CONTACT_FROM}>`,
        `To: <${env.CONTACT_TO}>`,
        ...(replyEmailRaw ? [`Reply-To: <${sanitizeHeaderValue(replyEmailRaw, 120)}>`] : []),
        `Subject: ${encodeMimeSubjectUtf8(fullSubject)}`,
        `Date: ${dateHdr}`,
        `Message-ID: ${msgId}`,
        `MIME-Version: 1.0`,
        `Content-Type: text/plain; charset=UTF-8`,
        `Content-Transfer-Encoding: 8bit`,
        ``,
        `Ticket: #${ticketId}`,
        `Category: ${category}`,
        `Reply-To: ${replyEmailRaw || "(not provided)"}`,
        `Player ID: ${playerId || "(not provided)"}`,
        `Date (UTC): ${new Date().toISOString()}`,
        `----------------------------------------`,
        message,
      ];
      const emailMsg = new EmailMessage(env.CONTACT_FROM, env.CONTACT_TO, lines.join("\r\n"));
      await env.CONTACT_EMAIL.send(emailMsg);
      emailSent = 1;
    } catch (e) {
      // Still recorded in D1 so no message is lost
      console.error("contact email send error:", e?.message || e);
    }
  }

  await env.DB.prepare(`
    INSERT INTO contact_messages (id, category, subject, reply_email, player_id, message, email_sent, created_at)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?)
  `).bind(ticketId, category, fullSubject, replyEmailRaw || null, playerId || null, message, emailSent, ts).run();

  return jsonResponse(request, { ok: true, ticket_id: ticketId });
}

async function handleAdmin(request, env, url) {
  const key = request.headers.get("X-Admin-Key") || "";
  if (!env.ADMIN_SECRET || key.length !== env.ADMIN_SECRET.length || key !== env.ADMIN_SECRET) {
    return jsonResponse(request, { error: "forbidden" }, 403);
  }
  const action = url.searchParams.get("action") || "";
  if (request.method === "GET" && action === "flagged") {
    const res = await env.DB.prepare(`
      SELECT s.season_id, s.player_id, p.display_name, s.total_banked, s.best_chain, s.flag_reason, s.submitted_at
      FROM season_scores s JOIN players p ON p.player_id = s.player_id
      WHERE s.flagged = 1 ORDER BY s.submitted_at DESC LIMIT 50
    `).all();
    return jsonResponse(request, { flagged: res.results || [] });
  }
  if (request.method === "GET" && action === "contacts") {
    const res = await env.DB.prepare(
      "SELECT id, category, subject, reply_email, player_id, message, email_sent, created_at FROM contact_messages ORDER BY created_at DESC LIMIT 50"
    ).all();
    return jsonResponse(request, { contacts: res.results || [] });
  }
  if (request.method === "POST") {
    const body = await parseJsonBody(request, 2048);
    if (action === "ban" && body.player_id) {
      await env.DB.prepare("UPDATE players SET banned = 1 WHERE player_id = ?").bind(body.player_id).run();
      memCache.leaderboard.clear();
      return jsonResponse(request, { ok: true });
    }
    if (action === "unflag" && body.player_id && body.season_id) {
      await env.DB.prepare("UPDATE season_scores SET flagged = 0, flag_reason = NULL WHERE player_id = ? AND season_id = ?")
        .bind(body.player_id, body.season_id).run();
      memCache.leaderboard.clear();
      return jsonResponse(request, { ok: true });
    }
    if (action === "delete" && body.player_id) {
      await env.DB.batch([
        env.DB.prepare("DELETE FROM season_scores WHERE player_id = ?").bind(body.player_id),
        env.DB.prepare("DELETE FROM players WHERE player_id = ?").bind(body.player_id),
      ]);
      memCache.leaderboard.clear();
      return jsonResponse(request, { ok: true });
    }
  }
  return jsonResponse(request, { error: "unknown_admin_action" }, 400);
}

async function runMonthlyMaintenance(env) {
  const prevSeason = getPreviousSeasonId();
  const ts = nowSec();

  // 1. Archive Top 3 (total & chain) of previous month
  const [topTotal, topChain] = await env.DB.batch([
    env.DB.prepare(`
      SELECT s.player_id, p.display_name, s.total_banked AS score
      FROM season_scores s JOIN players p ON p.player_id = s.player_id
      WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
      ORDER BY s.total_banked DESC, s.best_chain DESC LIMIT 3
    `).bind(prevSeason),
    env.DB.prepare(`
      SELECT s.player_id, p.display_name, s.best_chain AS score
      FROM season_scores s JOIN players p ON p.player_id = s.player_id
      WHERE s.season_id = ? AND s.flagged = 0 AND p.banned = 0 AND p.opted_in = 1
      ORDER BY s.best_chain DESC, s.total_banked DESC LIMIT 3
    `).bind(prevSeason),
  ]);

  const stmts = [];
  for (const [kind, rows] of [["total", topTotal.results || []], ["chain", topChain.results || []]]) {
    rows.forEach((r, idx) => {
      stmts.push(
        env.DB.prepare(`
          INSERT OR REPLACE INTO season_archives (season_id, board_kind, rank, player_id, display_name, score, archived_at)
          VALUES (?, ?, ?, ?, ?, ?, ?)
        `).bind(prevSeason, kind, idx + 1, r.player_id, r.display_name, r.score, ts)
      );
    });
  }

  // 2. GDPR retention purge: >12 months inactive players & old scores, >90 days contact messages
  const cutoff12m = ts - 365 * 86400;
  const cutoff90d = ts - 90 * 86400;
  stmts.push(env.DB.prepare("DELETE FROM season_scores WHERE submitted_at < ?").bind(cutoff12m));
  stmts.push(env.DB.prepare("DELETE FROM players WHERE last_seen_at < ?").bind(cutoff12m));
  stmts.push(env.DB.prepare("DELETE FROM contact_messages WHERE created_at < ?").bind(cutoff90d));

  if (stmts.length > 0) {
    await env.DB.batch(stmts);
  }
  memCache.leaderboard.clear();
  memCache.archives = null;
}

export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: corsHeaders(request) });
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    try {
      if (request.method === "GET" && (path === "/" || path === "/v1/health")) {
        const { seasonId, nextReset } = getSeasonInfo();
        return jsonResponse(request, {
          service: "ForzaVICE Leaderboard API",
          version: API_VERSION,
          season_id: seasonId,
          resets_at_utc: nextReset,
        });
      }
      if (request.method === "GET" && path === "/v1/leaderboard") {
        return await handleGetLeaderboard(request, env, url);
      }
      if (request.method === "GET" && path === "/v1/archives") {
        return await handleGetArchives(request, env);
      }
      if (request.method === "POST" && path === "/v1/register") {
        return await handleRegister(request, env);
      }
      if (request.method === "POST" && path === "/v1/score") {
        return await handleSubmitScore(request, env);
      }
      if (request.method === "GET" && path === "/v1/me") {
        return await handleGetMe(request, env);
      }
      if (request.method === "PATCH" && path === "/v1/profile") {
        return await handlePatchProfile(request, env);
      }
      if (request.method === "DELETE" && path === "/v1/me") {
        return await handleDeleteMe(request, env);
      }
      if (request.method === "POST" && path === "/v1/contact") {
        return await handleContact(request, env);
      }
      if (path === "/v1/admin") {
        return await handleAdmin(request, env, url);
      }
      return jsonResponse(request, { error: "not_found" }, 404);
    } catch (e) {
      console.error("worker unhandled error:", e?.message || e);
      return jsonResponse(request, { error: "internal_error" }, 500);
    }
  },

  async scheduled(_event, env, ctx) {
    ctx.waitUntil(runMonthlyMaintenance(env));
  },
};
