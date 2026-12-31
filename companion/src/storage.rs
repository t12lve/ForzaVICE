use crate::model::{ForzaState, Identity, OnlineCacheForGame};
use directories::BaseDirs;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};
use sysinfo::{ProcessRefreshKind, RefreshKind, System};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct CompanionConfig {
    #[serde(default)]
    pub launcher_dir: String,
    #[serde(default)]
    pub game_dir: String,
    #[serde(default)]
    pub engine: String,
    #[serde(default)]
    pub storage_path: String,
}

#[derive(Debug, Clone)]
pub struct DetectedStorage {
    pub path: PathBuf,
    pub engine_label: String,
    pub game_dir: Option<String>,
    pub source_label: String,
}

fn companion_config_path() -> PathBuf {
    companion_data_dir().join("companion-config.json")
}

pub fn load_companion_config() -> Option<CompanionConfig> {
    let raw = fs::read_to_string(companion_config_path()).ok()?;
    serde_json::from_str(&raw).ok()
}

pub fn save_companion_config(cfg: &CompanionConfig) -> Result<(), String> {
    let json = serde_json::to_string_pretty(cfg).map_err(|e| format!("encode config: {e}"))?;
    fs::write(companion_config_path(), json).map_err(|e| format!("write config: {e}"))
}

pub fn clear_companion_config() {
    let _ = fs::remove_file(companion_config_path());
}

/// Resolves a user-entered path (either launcher dir, engine dir, or direct `forzavice.json`).
pub fn resolve_manual_input(input: &str) -> Result<DetectedStorage, String> {
    let trimmed = input.trim().trim_matches('"');
    if trimmed.is_empty() {
        return Err("Chemin vide".into());
    }
    let p = PathBuf::from(trimmed);
    if p.file_name().and_then(|n| n.to_str()).map(|s| s.eq_ignore_ascii_case("forzavice.json")).unwrap_or(false) {
        let eng = if p.to_string_lossy().to_ascii_lowercase().contains("\\native\\") { "Native" } else { "Classic" };
        return Ok(DetectedStorage { path: p, engine_label: eng.into(), game_dir: None, source_label: "Manuel".into() });
    }
    // User supplied launcher dir or native dir
    let native_pkg = p.join("native").join("packages").join("forzavice").join("vise.mod.json");
    let direct_pkg = p.join("packages").join("forzavice").join("vise.mod.json");
    if native_pkg.exists() {
        return Ok(DetectedStorage {
            path: p.join("native").join("scripts").join(".data").join("forzavice.json"),
            engine_label: "Native".into(),
            game_dir: None,
            source_label: "Manuel".into(),
        });
    }
    if direct_pkg.exists() {
        let eng = if p.file_name().and_then(|n| n.to_str()).map(|s| s.eq_ignore_ascii_case("native")).unwrap_or(false) { "Native" } else { "Classic" };
        return Ok(DetectedStorage {
            path: p.join("scripts").join(".data").join("forzavice.json"),
            engine_label: eng.into(),
            game_dir: None,
            source_label: "Manuel".into(),
        });
    }
    // Still allow pointing to launcher folder even before first run if tequila.exe or vise_core.dll exists
    if p.join("native").join("vise_core.dll").exists() {
        return Ok(DetectedStorage {
            path: p.join("native").join("scripts").join(".data").join("forzavice.json"),
            engine_label: "Native".into(),
            game_dir: None,
            source_label: "Manuel".into(),
        });
    }
    if p.join("vise_core.dll").exists() || p.join("tequila.exe").exists() {
        return Ok(DetectedStorage {
            path: p.join("scripts").join(".data").join("forzavice.json"),
            engine_label: "Classic".into(),
            game_dir: None,
            source_label: "Manuel".into(),
        });
    }
    Err("Dossier VISE / ForzaVICE introuvable à cet emplacement.".into())
}

/// Anti-cheat path check: ensures `forzavice.json` lives inside a genuine VISE engine folder
/// (`<engine>/scripts/.data/forzavice.json` with `<engine>/packages/forzavice/vise.mod.json` present).
pub fn is_verified_vise_storage(path: &Path) -> bool {
    let Some(data_dir) = path.parent() else { return false };
    if !data_dir.file_name().and_then(|n| n.to_str()).map(|s| s.eq_ignore_ascii_case(".data")).unwrap_or(false) {
        return false;
    }
    let Some(scripts_dir) = data_dir.parent() else { return false };
    if !scripts_dir.file_name().and_then(|n| n.to_str()).map(|s| s.eq_ignore_ascii_case("scripts")).unwrap_or(false) {
        return false;
    }
    let Some(engine_dir) = scripts_dir.parent() else { return false };
    engine_dir.join("packages").join("forzavice").join("vise.mod.json").exists()
}

/// Detects VISE `scripts\.data\forzavice.json`:
/// 1) Installer / manual `companion-config.json` in `%APPDATA%\ForzaVICE`
/// 2) Tequila launcher auto-detection (`launcher-config.json`)
pub fn detect_storage_path() -> Option<DetectedStorage> {
    if let Some(cfg) = load_companion_config() {
        if !cfg.storage_path.trim().is_empty() {
            let p = PathBuf::from(cfg.storage_path.trim());
            let eng = if cfg.engine.eq_ignore_ascii_case("classic") { "Classic" } else { "Native" };
            let gd = if cfg.game_dir.trim().is_empty() { None } else { Some(cfg.game_dir) };
            return Some(DetectedStorage { path: p, engine_label: eng.into(), game_dir: gd, source_label: "Config".into() });
        }
    }

    let base = BaseDirs::new()?;
    let roaming = base.config_dir();
    let cfg_path = roaming.join("app.tequila.launcher").join("launcher-config.json");
    let raw = fs::read_to_string(&cfg_path).ok()?;
    let v: Value = serde_json::from_str(&raw).ok()?;

    let larp_exe = v
        .get("paths")
        .and_then(|p| p.get("larpExe"))
        .and_then(|s| s.as_str())
        .or_else(|| v.get("larpExe").and_then(|s| s.as_str()))?;
    let game_dir = v
        .get("paths")
        .and_then(|p| p.get("gameDir"))
        .and_then(|s| s.as_str())
        .map(|s| s.to_string());

    let launcher_dir = Path::new(larp_exe).parent()?;
    let engine = v
        .get("launch")
        .and_then(|l| l.get("engine"))
        .and_then(|s| s.as_str())
        .unwrap_or("native");

    let native_path = launcher_dir.join("native").join("scripts").join(".data").join("forzavice.json");
    let classic_path = launcher_dir.join("scripts").join(".data").join("forzavice.json");

    if engine == "native" && (native_path.exists() || launcher_dir.join("native").exists()) {
        return Some(DetectedStorage { path: native_path, engine_label: "Native".into(), game_dir, source_label: "Tequila".into() });
    }
    if classic_path.exists() {
        return Some(DetectedStorage { path: classic_path, engine_label: "Classic".into(), game_dir, source_label: "Tequila".into() });
    }
    if native_path.exists() {
        return Some(DetectedStorage { path: native_path, engine_label: "Native".into(), game_dir, source_label: "Tequila".into() });
    }
    Some(DetectedStorage {
        path: if engine == "native" { native_path } else { classic_path },
        engine_label: if engine == "native" { "Native".into() } else { "Classic".into() },
        game_dir,
        source_label: "Tequila".into(),
    })
}

/// Checks whether GTA VI is currently running so we NEVER write to `forzavice.json` concurrently with VISE.
pub fn is_game_running() -> bool {
    let mut sys = System::new_with_specifics(
        RefreshKind::new().with_processes(ProcessRefreshKind::new()),
    );
    sys.refresh_processes_specifics(sysinfo::ProcessesToUpdate::All, true, ProcessRefreshKind::new());
    sys.processes().values().any(|p| {
        let name = p.name().to_string_lossy().to_ascii_lowercase();
        name.contains("game_scarlett") || name == "gta6.exe"
    })
}

pub fn read_forza_state(path: &Path) -> Result<ForzaState, String> {
    if !path.exists() {
        return Ok(ForzaState::default());
    }
    let raw = fs::read_to_string(path).map_err(|e| format!("read error: {e}"))?;
    let root: Value = serde_json::from_str(&raw).map_err(|e| format!("json error: {e}"))?;
    if let Some(st) = root.get("forzavice_state") {
        serde_json::from_value(st.clone()).map_err(|e| format!("state parse: {e}"))
    } else {
        Ok(ForzaState::default())
    }
}

/// Atomically injects `forzavice_online_cache` into `forzavice.json` ONLY when the game is closed.
pub fn write_online_cache_if_safe(path: &Path, cache: &OnlineCacheForGame) -> Result<bool, String> {
    if is_game_running() {
        return Ok(false);
    }
    if let Some(parent) = path.parent() {
        let _ = fs::create_dir_all(parent);
    }
    let mut root = if path.exists() {
        let raw = fs::read_to_string(path).map_err(|e| format!("read error: {e}"))?;
        serde_json::from_str::<Value>(&raw).unwrap_or_else(|_| serde_json::json!({}))
    } else {
        serde_json::json!({})
    };
    let obj = root.as_object_mut().ok_or("root json is not object")?;
    let cache_val = serde_json::to_value(cache).map_err(|e| format!("encode cache: {e}"))?;
    obj.insert("forzavice_online_cache".into(), cache_val);

    let serialized = serde_json::to_string(&root).map_err(|e| format!("serialize: {e}"))?;
    let tmp = path.with_extension("json.tmp");
    fs::write(&tmp, serialized.as_bytes()).map_err(|e| format!("tmp write: {e}"))?;
    fs::rename(&tmp, path).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("atomic rename: {e}")
    })?;
    Ok(true)
}

/// Atomically updates mod settings inside `forzavice_state` ONLY when the game is closed.
pub fn write_mod_settings_if_safe(path: &Path, st: &ForzaState) -> Result<bool, String> {
    if is_game_running() {
        return Ok(false);
    }
    if !path.exists() {
        return Ok(false);
    }
    let raw = fs::read_to_string(path).map_err(|e| format!("read error: {e}"))?;
    let mut root: Value = serde_json::from_str(&raw).map_err(|e| format!("json error: {e}"))?;
    if let Some(obj) = root.get_mut("forzavice_state").and_then(|v| v.as_object_mut()) {
        obj.insert("enabled".into(), Value::Bool(st.enabled));
        obj.insert("lang".into(), Value::String(st.lang.clone()));
        obj.insert("sfx_vol".into(), Value::from(st.sfx_vol));
        obj.insert("subtle_sfx".into(), Value::Bool(st.subtle_sfx));
        obj.insert("rumble".into(), Value::Bool(st.rumble));
        obj.insert("toggle_key".into(), Value::String(st.toggle_key.clone()));
        if let Ok(pe) = serde_json::to_value(&st.perks_enabled) {
            obj.insert("perks_enabled".into(), pe);
        }
    }
    let serialized = serde_json::to_string(&root).map_err(|e| format!("serialize: {e}"))?;
    let tmp = path.with_extension("json.tmp");
    fs::write(&tmp, serialized.as_bytes()).map_err(|e| format!("tmp write: {e}"))?;
    fs::rename(&tmp, path).map_err(|e| {
        let _ = fs::remove_file(&tmp);
        format!("atomic rename: {e}")
    })?;
    Ok(true)
}

pub fn companion_data_dir() -> PathBuf {
    if let Some(base) = BaseDirs::new() {
        let dir = base.config_dir().join("ForzaVICE");
        let _ = fs::create_dir_all(&dir);
        return dir;
    }
    PathBuf::from(".")
}

fn identity_path() -> PathBuf {
    companion_data_dir().join("identity.dpapi")
}

#[cfg(windows)]
fn dpapi_protect(plain: &[u8]) -> Result<Vec<u8>, String> {
    use windows_sys::Win32::Security::Cryptography::{CryptProtectData, CRYPT_INTEGER_BLOB};
    use windows_sys::Win32::Foundation::LocalFree;

    let mut in_blob = CRYPT_INTEGER_BLOB {
        cbData: plain.len() as u32,
        pbData: plain.as_ptr() as *mut u8,
    };
    let mut out_blob = CRYPT_INTEGER_BLOB {
        cbData: 0,
        pbData: std::ptr::null_mut(),
    };
    let ok = unsafe {
        CryptProtectData(
            &mut in_blob,
            std::ptr::null(),
            std::ptr::null(),
            std::ptr::null_mut(),
            std::ptr::null(),
            0x01, // CRYPTPROTECT_UI_FORBIDDEN
            &mut out_blob,
        )
    };
    if ok == 0 {
        return Err("DPAPI CryptProtectData failed".into());
    }
    let out = unsafe {
        let slice = std::slice::from_raw_parts(out_blob.pbData, out_blob.cbData as usize);
        let v = slice.to_vec();
        LocalFree(out_blob.pbData as _);
        v
    };
    Ok(out)
}

#[cfg(windows)]
fn dpapi_unprotect(cipher: &[u8]) -> Result<Vec<u8>, String> {
    use windows_sys::Win32::Security::Cryptography::{CryptUnprotectData, CRYPT_INTEGER_BLOB};
    use windows_sys::Win32::Foundation::LocalFree;

    let mut in_blob = CRYPT_INTEGER_BLOB {
        cbData: cipher.len() as u32,
        pbData: cipher.as_ptr() as *mut u8,
    };
    let mut out_blob = CRYPT_INTEGER_BLOB {
        cbData: 0,
        pbData: std::ptr::null_mut(),
    };
    let ok = unsafe {
        CryptUnprotectData(
            &mut in_blob,
            std::ptr::null_mut(),
            std::ptr::null(),
            std::ptr::null_mut(),
            std::ptr::null(),
            0x01,
            &mut out_blob,
        )
    };
    if ok == 0 {
        return Err("DPAPI CryptUnprotectData failed".into());
    }
    let out = unsafe {
        let slice = std::slice::from_raw_parts(out_blob.pbData, out_blob.cbData as usize);
        let v = slice.to_vec();
        LocalFree(out_blob.pbData as _);
        v
    };
    Ok(out)
}

#[cfg(not(windows))]
fn dpapi_protect(plain: &[u8]) -> Result<Vec<u8>, String> { Ok(plain.to_vec()) }
#[cfg(not(windows))]
fn dpapi_unprotect(cipher: &[u8]) -> Result<Vec<u8>, String> { Ok(cipher.to_vec()) }

pub fn save_identity(id: &Identity) -> Result<(), String> {
    let json = serde_json::to_vec(id).map_err(|e| format!("encode id: {e}"))?;
    let enc = dpapi_protect(&json)?;
    fs::write(identity_path(), enc).map_err(|e| format!("write id: {e}"))
}

pub fn load_identity() -> Option<Identity> {
    let bytes = fs::read(identity_path()).ok()?;
    let dec = dpapi_unprotect(&bytes).ok()?;
    serde_json::from_slice(&dec).ok()
}

pub fn delete_identity_file() {
    let _ = fs::remove_file(identity_path());
}
