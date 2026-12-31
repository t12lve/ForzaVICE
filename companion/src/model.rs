use serde::{Deserialize, Serialize};
use std::collections::HashMap;

pub const API_BASE_URL: &str = "https://forzavice-api.2hellv.workers.dev";
pub const PRIVACY_URL_FR: &str = "https://t12lve.github.io/ForzaVICE/fr/PRIVACY.html";
pub const PRIVACY_URL_EN: &str = "https://t12lve.github.io/ForzaVICE/PRIVACY.html";
pub const TERMS_URL_FR: &str = "https://t12lve.github.io/ForzaVICE/fr/TERMS.html";
pub const TERMS_URL_EN: &str = "https://t12lve.github.io/ForzaVICE/TERMS.html";
pub const CONSENT_VERSION: &str = "2026-12-v1";
pub const MOD_VERSION: &str = "2.2.0";

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct NpcSaved {
    pub id: String,
    #[serde(default)]
    pub best_chain: u64,
    #[serde(default)]
    pub total_score: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ForzaState {
    #[serde(default = "default_true")]
    pub enabled: bool,
    #[serde(default = "default_lang")]
    pub lang: String,
    #[serde(default = "default_sfx")]
    pub sfx_vol: f64,
    #[serde(default = "default_true")]
    pub subtle_sfx: bool,
    #[serde(default = "default_true")]
    pub sfx_v2: bool,
    #[serde(default = "default_true")]
    pub rumble: bool,
    #[serde(default = "default_key")]
    pub toggle_key: String,
    #[serde(default)]
    pub total_banked: u64,
    #[serde(default)]
    pub best_chain: u64,
    #[serde(default)]
    pub best_drift: u64,
    #[serde(default)]
    pub best_jump_m: f64,
    #[serde(default)]
    pub max_kmh: f64,
    #[serde(default)]
    pub season_id: String,
    #[serde(default)]
    pub season_banked: u64,
    #[serde(default)]
    pub season_best_chain: u64,
    #[serde(default)]
    pub season_best_drift: u64,
    #[serde(default)]
    pub season_best_jump_m: f64,
    #[serde(default)]
    pub season_max_kmh: f64,
    #[serde(default)]
    pub season_seq: u64,
    #[serde(default)]
    pub season_skills: u64,
    #[serde(default = "default_chain_hash")]
    pub season_chain_hash: String,
    #[serde(default)]
    pub season_sig: String,
    #[serde(default)]
    pub skills_count: HashMap<String, u64>,
    #[serde(default)]
    pub perks_unlocked: HashMap<String, bool>,
    #[serde(default)]
    pub perks_enabled: HashMap<String, bool>,
    #[serde(default)]
    pub npcs: Vec<NpcSaved>,
}

fn default_true() -> bool { true }
fn default_lang() -> String { "fr".to_string() }
fn default_sfx() -> f64 { 0.16 }
fn default_key() -> String { "O".to_string() }
fn default_chain_hash() -> String { "0000000000000000".to_string() }

impl Default for ForzaState {
    fn default() -> Self {
        Self {
            enabled: true,
            lang: "fr".into(),
            sfx_vol: 0.16,
            subtle_sfx: true,
            sfx_v2: true,
            rumble: true,
            toggle_key: "O".into(),
            total_banked: 0,
            best_chain: 0,
            best_drift: 0,
            best_jump_m: 0.0,
            max_kmh: 0.0,
            season_id: current_utc_season(),
            season_banked: 0,
            season_best_chain: 0,
            season_best_drift: 0,
            season_best_jump_m: 0.0,
            season_max_kmh: 0.0,
            season_seq: 0,
            season_skills: 0,
            season_chain_hash: "0000000000000000".into(),
            season_sig: String::new(),
            skills_count: HashMap::new(),
            perks_unlocked: HashMap::new(),
            perks_enabled: HashMap::new(),
            npcs: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OnlineBoardEntry {
    pub rank: u32,
    pub display_name: String,
    pub score: u64,
    #[serde(default)]
    pub total_banked: u64,
    #[serde(default)]
    pub best_chain: u64,
    #[serde(default)]
    pub best_drift: u64,
    #[serde(default)]
    pub max_kmh: u64,
    #[serde(default)]
    pub is_vip: bool,
    #[serde(default)]
    pub always_last: bool,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct LeaderboardResponse {
    #[serde(default)]
    pub api_version: String,
    #[serde(default)]
    pub season_id: String,
    #[serde(default)]
    pub is_current: bool,
    #[serde(default)]
    pub resets_at_utc: i64,
    #[serde(default)]
    pub updated_at: i64,
    #[serde(default)]
    pub player_count: u64,
    #[serde(default)]
    pub total: Vec<OnlineBoardEntry>,
    #[serde(default)]
    pub chain: Vec<OnlineBoardEntry>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ArchiveEntry {
    pub rank: u32,
    pub display_name: String,
    pub score: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct SeasonArchive {
    pub season_id: String,
    #[serde(default)]
    pub total: Vec<ArchiveEntry>,
    #[serde(default)]
    pub chain: Vec<ArchiveEntry>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ArchivesResponse {
    #[serde(default)]
    pub seasons: Vec<SeasonArchive>,
}

/// Written into `forzavice.json` under key `"forzavice_online_cache"` ONLY when GTA VI is closed.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OnlineCacheForGame {
    pub opted_in: bool,
    pub season_id: String,
    pub updated_at: i64,
    pub player_name: String,
    pub rank_total: Option<u32>,
    pub rank_chain: Option<u32>,
    pub total: Vec<OnlineCacheRow>,
    pub chain: Vec<OnlineCacheRow>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct OnlineCacheRow {
    pub rank: u32,
    pub display_name: String,
    pub score: u64,
    pub is_vip: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Identity {
    pub player_id: String,
    pub secret_token: String,
    pub display_name: String,
    pub opted_in: bool,
    pub consent_ver: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SubmitScoreResponse {
    pub ok: bool,
    pub season_id: String,
    pub resets_at_utc: i64,
    pub total_banked: u64,
    pub best_chain: u64,
    pub rank_total: Option<u32>,
    pub rank_chain: Option<u32>,
}

pub struct PerkDef {
    pub id: &'static str,
    pub name_fr: &'static str,
    pub name_en: &'static str,
    pub desc_fr: &'static str,
    pub desc_en: &'static str,
    pub unlock_pts: u64,
    pub unlock_chain: u64,
}

pub const PERKS: &[PerkDef] = &[
    PerkDef {
        id: "sang_froid",
        name_fr: "Sang-froid",
        name_en: "Cool Head",
        desc_fr: "Délai de chaîne porté à 6,5 s avant validation.",
        desc_en: "Chain grace window extended to 6.5 s before banking.",
        unlock_pts: 150_000,
        unlock_chain: 25_000,
    },
    PerkDef {
        id: "surcharge_x6",
        name_fr: "Surcharge ×6",
        name_en: "Overdrive ×6",
        desc_fr: "Multiplicateur de base max porté à ×6 (×12 en Chanson).",
        desc_en: "Max base multiplier raised to ×6 (×12 during Skill Song).",
        unlock_pts: 450_000,
        unlock_chain: 50_000,
    },
    PerkDef {
        id: "maitre_glisse",
        name_fr: "Maître de Glisse",
        name_en: "Drift Master",
        desc_fr: "+20 % sur Dérapage, Frein à main et Frôlement.",
        desc_en: "+20% points on Drift, E-Drift and Near Miss.",
        unlock_pts: 1_000_000,
        unlock_chain: 85_000,
    },
    PerkDef {
        id: "seconde_chance",
        name_fr: "2e Chance",
        name_en: "Second Chance",
        desc_fr: "Absorbe 1 choc fatal par chaîne sans la briser.",
        desc_en: "Absorbs 1 fatal crash per chain without breaking it.",
        unlock_pts: 2_000_000,
        unlock_chain: 130_000,
    },
    PerkDef {
        id: "chanson_prouesse",
        name_fr: "Chanson de Prouesse",
        name_en: "Skill Song",
        desc_fr: "Double le multiplicateur (×10 / ×12) pendant 3 min.",
        desc_en: "Doubles multiplier (×10 / ×12) for 3 minutes.",
        unlock_pts: 3_500_000,
        unlock_chain: 180_000,
    },
    PerkDef {
        id: "legende_vice",
        name_fr: "Légende de Vice",
        name_en: "Vice Legend",
        desc_fr: "+25 % sur les prouesses Ultimes et validation rapide à l'arrêt.",
        desc_en: "+25% on Ultimate skills and faster banking on clean stop.",
        unlock_pts: 6_000_000,
        unlock_chain: 250_000,
    },
];

pub struct LocalPilotSeed {
    pub id: &'static str,
    pub name: &'static str,
    pub is_vip: bool,
    pub total_score: u64,
    pub best_chain: u64,
    pub always_last: bool,
}

pub const LOCAL_PILOTS: &[LocalPilotSeed] = &[
    LocalPilotSeed { id: "t12lve", name: "t12lve", is_vip: true, total_score: 5_400_000, best_chain: 265_000, always_last: false },
    LocalPilotSeed { id: "vakco", name: "Vakco", is_vip: true, total_score: 3_200_000, best_chain: 195_000, always_last: false },
    LocalPilotSeed { id: "sw3tch", name: "Sw3tch", is_vip: true, total_score: 2_150_000, best_chain: 155_000, always_last: false },
    LocalPilotSeed { id: "pink_rabbit", name: "Pink Rabbit", is_vip: true, total_score: 1_750_000, best_chain: 140_000, always_last: false },
    LocalPilotSeed { id: "amnesia", name: "Amnesia", is_vip: true, total_score: 1_520_000, best_chain: 128_000, always_last: false },
    LocalPilotSeed { id: "octet", name: "Octet", is_vip: true, total_score: 1_350_000, best_chain: 120_000, always_last: false },
    LocalPilotSeed { id: "lucia_caminos", name: "Lucia Caminos", is_vip: false, total_score: 1_850_000, best_chain: 142_000, always_last: false },
    LocalPilotSeed { id: "jason_duval", name: "Jason Duval", is_vip: false, total_score: 980_000, best_chain: 112_000, always_last: false },
    LocalPilotSeed { id: "brian_heder", name: "Brian Heder", is_vip: false, total_score: 420_000, best_chain: 68_000, always_last: false },
    LocalPilotSeed { id: "cal_hampton", name: "Cal Hampton", is_vip: false, total_score: 195_000, best_chain: 42_000, always_last: false },
    LocalPilotSeed { id: "drequan_priest", name: "Dre'Quan Priest", is_vip: false, total_score: 760_000, best_chain: 94_000, always_last: false },
    LocalPilotSeed { id: "lori_heder", name: "Lori Heder", is_vip: false, total_score: 310_000, best_chain: 54_000, always_last: false },
    LocalPilotSeed { id: "raul_bautista", name: "Raul Bautista", is_vip: false, total_score: 4_350_000, best_chain: 235_000, always_last: false },
    LocalPilotSeed { id: "boobie_ike", name: "Boobie Ike", is_vip: false, total_score: 2_650_000, best_chain: 172_000, always_last: false },
    LocalPilotSeed { id: "roxy", name: "Roxy", is_vip: false, total_score: 1_620_000, best_chain: 134_000, always_last: false },
    LocalPilotSeed { id: "bae_luxe", name: "Bae-Luxe", is_vip: false, total_score: 610_000, best_chain: 82_000, always_last: false },
    LocalPilotSeed { id: "shanese", name: "Shanese", is_vip: false, total_score: 890_000, best_chain: 104_000, always_last: false },
    LocalPilotSeed { id: "kushamne", name: "Kushamne", is_vip: true, total_score: 12, best_chain: 12, always_last: true },
];

pub fn current_utc_season() -> String {
    let now = chrono::Utc::now();
    now.format("%Y-%m").to_string()
}

pub fn format_int(n: u64) -> String {
    let s = n.to_string();
    let mut out = String::with_capacity(s.len() + s.len() / 3);
    for (i, ch) in s.chars().rev().enumerate() {
        if i > 0 && i % 3 == 0 {
            out.push(' ');
        }
        out.push(ch);
    }
    out.chars().rev().collect()
}

/// Pure-Rust SHA-256 (zero external crate) matching Luau `scoring.luau` and Cloudflare Worker `worker.mjs`.
pub fn sha256_hex(msg: &[u8]) -> String {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];
    let mut padded = msg.to_vec();
    let bit_len = (msg.len() as u64) * 8;
    padded.push(0x80);
    while (padded.len() % 64) != 56 {
        padded.push(0);
    }
    padded.extend_from_slice(&bit_len.to_be_bytes());

    let mut h: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
    ];

    for chunk in padded.chunks_exact(64) {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes([chunk[i * 4], chunk[i * 4 + 1], chunk[i * 4 + 2], chunk[i * 4 + 3]]);
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16].wrapping_add(s0).wrapping_add(w[i - 7]).wrapping_add(s1);
        }
        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut hh] = h;
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let t1 = hh.wrapping_add(s1).wrapping_add(ch).wrapping_add(K[i]).wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let t2 = s0.wrapping_add(maj);
            hh = g; g = f; f = e; e = d.wrapping_add(t1);
            d = c; c = b; b = a; a = t1.wrapping_add(t2);
        }
        h[0] = h[0].wrapping_add(a); h[1] = h[1].wrapping_add(b);
        h[2] = h[2].wrapping_add(c); h[3] = h[3].wrapping_add(d);
        h[4] = h[4].wrapping_add(e); h[5] = h[5].wrapping_add(f);
        h[6] = h[6].wrapping_add(g); h[7] = h[7].wrapping_add(hh);
    }

    let mut out = String::with_capacity(64);
    for word in h {
        use std::fmt::Write;
        let _ = write!(&mut out, "{word:08x}");
    }
    out
}

/// Verifies the Luau mod's SHA-256 seasonal integrity seal to block manual JSON editing.
pub fn verify_season_integrity(st: &ForzaState, expected_season: &str) -> bool {
    if st.season_id != expected_season {
        return true; // fresh season (0 pts)
    }
    if st.season_banked == 0 && st.season_best_chain == 0 {
        return true;
    }
    let j10 = (st.season_best_jump_m.max(0.0) * 10.0 + 0.5).floor() as u64;
    let k10 = (st.season_max_kmh.max(0.0) * 10.0 + 0.5).floor() as u64;
    let payload = format!(
        "FV2|SIG|9f4c2a7e1b8d|{}|{}|{}|{}|{}|{}|{}|{}|{}",
        st.season_id,
        st.season_banked,
        st.season_best_chain,
        st.season_best_drift,
        j10,
        k10,
        st.season_seq,
        st.season_skills,
        st.season_chain_hash
    );
    let expected = &sha256_hex(payload.as_bytes())[..32];
    st.season_sig.eq_ignore_ascii_case(expected)
}
