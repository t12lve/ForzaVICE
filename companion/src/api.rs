use crate::model::{
    ArchivesResponse, ForzaState, Identity, LeaderboardResponse, SubmitScoreResponse, API_BASE_URL,
    CONSENT_VERSION, MOD_VERSION,
};
use serde_json::{json, Value};
use std::time::Duration;

fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new()
        .timeout_connect(Duration::from_secs(6))
        .timeout_read(Duration::from_secs(12))
        .user_agent(&format!("ForzaVICE-Companion/{MOD_VERSION}"))
        .build()
}

fn parse_err(err: ureq::Error) -> String {
    match err {
        ureq::Error::Status(code, resp) => {
            if let Ok(v) = resp.into_json::<Value>() {
                if let Some(e) = v.get("error").and_then(|s| s.as_str()) {
                    return format!("{e} (HTTP {code})");
                }
            }
            format!("HTTP {code}")
        }
        ureq::Error::Transport(t) => format!("network: {t}"),
    }
}

pub fn fetch_leaderboard(prev_etag: Option<&str>) -> Result<Option<(LeaderboardResponse, Option<String>)>, String> {
    let mut req = agent().get(&format!("{API_BASE_URL}/v1/leaderboard?season=current"));
    if let Some(et) = prev_etag {
        req = req.set("If-None-Match", et);
    }
    let resp = req.call().map_err(parse_err)?;
    if resp.status() == 304 {
        return Ok(None);
    }
    let etag = resp.header("ETag").map(|s| s.to_string());
    let data: LeaderboardResponse = resp.into_json().map_err(|e| format!("parse board: {e}"))?;
    Ok(Some((data, etag)))
}

pub fn fetch_archives() -> Result<ArchivesResponse, String> {
    let resp = agent()
        .get(&format!("{API_BASE_URL}/v1/archives"))
        .call()
        .map_err(parse_err)?;
    resp.into_json().map_err(|e| format!("parse archives: {e}"))
}

pub fn register_player(display_name: &str) -> Result<Identity, String> {
    let resp = agent()
        .post(&format!("{API_BASE_URL}/v1/register"))
        .send_json(json!({
            "display_name": display_name,
            "consent_ver": CONSENT_VERSION,
            "age_confirmed": true,
            "mod_version": MOD_VERSION,
        }))
        .map_err(parse_err)?;
    let v: Value = resp.into_json().map_err(|e| format!("parse reg: {e}"))?;
    Ok(Identity {
        player_id: v["player_id"].as_str().ok_or("missing player_id")?.into(),
        secret_token: v["secret_token"].as_str().ok_or("missing secret_token")?.into(),
        display_name: v["display_name"].as_str().unwrap_or(display_name).into(),
        opted_in: true,
        consent_ver: CONSENT_VERSION.into(),
    })
}

const PROOF_KEY: &str = match option_env!("FV_PROOF_KEY") {
    Some(k) => k,
    None => "fv2-horizon-native-attest-7c91e3a4",
};

pub fn submit_score(id: &Identity, state: &ForzaState, season_id: &str) -> Result<SubmitScoreResponse, String> {
    if !crate::model::verify_season_integrity(state, season_id) {
        return Err("integrity_check_failed".into());
    }
    // Use seasonal counters (if state matches current UTC season, else 0)
    let matches = state.season_id == season_id;
    let total_banked = if matches { state.season_banked } else { 0 };
    let best_chain = if matches { state.season_best_chain } else { 0 };
    let best_drift = if matches { state.season_best_drift } else { 0 };
    let best_jump_m = if matches { state.season_best_jump_m } else { 0.0 };
    let max_kmh = if matches { state.season_max_kmh } else { 0.0 };
    let season_seq = if matches { state.season_seq } else { 0 };
    let season_skills = if matches { state.season_skills } else { 0 };
    let season_chain_hash = if matches { state.season_chain_hash.as_str() } else { "0000000000000000" };
    let season_sig = if matches { state.season_sig.as_str() } else { "" };

    let proof_input = format!(
        "{PROOF_KEY}|{}|{season_id}|{total_banked}|{best_chain}|{season_seq}|{season_sig}",
        id.player_id
    );
    let proof = crate::model::sha256_hex(proof_input.as_bytes())[..32].to_string();

    let resp = agent()
        .post(&format!("{API_BASE_URL}/v1/score"))
        .set("Authorization", &format!("Bearer {}", id.secret_token))
        .set("X-FV-Proof", &proof)
        .send_json(json!({
            "season_id": season_id,
            "total_banked": total_banked,
            "best_chain": best_chain,
            "best_drift": best_drift,
            "best_jump_m": best_jump_m,
            "max_kmh": max_kmh,
            "season_seq": season_seq,
            "season_skills": season_skills,
            "season_chain_hash": season_chain_hash,
            "season_sig": season_sig,
            "mod_version": MOD_VERSION,
        }))
        .map_err(parse_err)?;
    resp.into_json().map_err(|e| format!("parse submit: {e}"))
}

pub fn patch_profile(id: &Identity, new_name: Option<&str>, opted_in: Option<bool>) -> Result<(String, bool), String> {
    let mut payload = serde_json::Map::new();
    if let Some(n) = new_name {
        payload.insert("display_name".into(), Value::String(n.into()));
    }
    if let Some(o) = opted_in {
        payload.insert("opted_in".into(), Value::Bool(o));
    }
    let resp = agent()
        .request("PATCH", &format!("{API_BASE_URL}/v1/profile"))
        .set("Authorization", &format!("Bearer {}", id.secret_token))
        .send_json(Value::Object(payload))
        .map_err(parse_err)?;
    let v: Value = resp.into_json().map_err(|e| format!("parse profile: {e}"))?;
    Ok((
        v["display_name"].as_str().unwrap_or(&id.display_name).into(),
        v["opted_in"].as_bool().unwrap_or(id.opted_in),
    ))
}

pub fn export_gdpr_data(id: &Identity) -> Result<String, String> {
    let resp = agent()
        .get(&format!("{API_BASE_URL}/v1/me"))
        .set("Authorization", &format!("Bearer {}", id.secret_token))
        .call()
        .map_err(parse_err)?;
    let v: Value = resp.into_json().map_err(|e| format!("parse export: {e}"))?;
    serde_json::to_string_pretty(&v).map_err(|e| format!("format export: {e}"))
}

pub fn delete_account(id: &Identity) -> Result<(), String> {
    agent()
        .delete(&format!("{API_BASE_URL}/v1/me"))
        .set("Authorization", &format!("Bearer {}", id.secret_token))
        .call()
        .map_err(parse_err)?;
    Ok(())
}

pub fn send_contact(
    category: &str,
    subject: &str,
    reply_email: &str,
    player_id: Option<&str>,
    message: &str,
) -> Result<String, String> {
    let resp = agent()
        .post(&format!("{API_BASE_URL}/v1/contact"))
        .send_json(json!({
            "category": category,
            "subject": subject,
            "reply_email": reply_email,
            "player_id": player_id.unwrap_or(""),
            "message": message,
        }))
        .map_err(parse_err)?;
    let v: Value = resp.into_json().map_err(|e| format!("parse contact: {e}"))?;
    Ok(v["ticket_id"].as_str().unwrap_or("OK").into())
}
