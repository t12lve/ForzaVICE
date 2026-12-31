--!strict
-- ForzaVICE v2.0 Configuration & Balanced Tuning Constants (`scripts/lib/config.luau`)
-- Pure Luau: safe on both tick and render threads.

local Config = {}

Config.MOD_ID = "forzavice"
Config.VERSION = "2.2.0"
Config.STORAGE_KEY = "forzavice_state"
Config.ONLINE_CACHE_KEY = "forzavice_online_cache"

Config.TOGGLE_KEYS = { "O", "U", "Y", "NUMPAD7", "NUMPAD8", "NUMPAD9", "PAUSE", "NONE" }

-- 10 idiomatic Forza/motorsport languages
Config.LANGS = {
    { code = "fr", label = "Français", short = "FR" },
    { code = "en", label = "English", short = "EN" },
    { code = "es", label = "Español", short = "ES" },
    { code = "de", label = "Deutsch", short = "DE" },
    { code = "it", label = "Italiano", short = "IT" },
    { code = "pt", label = "Português", short = "PT" },
    { code = "nl", label = "Nederlands", short = "NL" },
    { code = "pl", label = "Polski", short = "PL" },
    { code = "tr", label = "Türkçe", short = "TR" },
    { code = "ru", label = "Русский", short = "RU" },
}

-- 7-step Lumina SFX volume rail (default 16% sits cleanly under GTA VI audio)
Config.SFX_VOL_STEPS = { 0.0, 0.08, 0.16, 0.30, 0.50, 0.75, 1.0 }

Config.DEFAULTS = {
    enabled = true,
    lang = "fr",
    sfx_vol = 0.16,
    subtle_sfx = true,
    rumble = true,
    toggle_key = "O",
    app_key = "",
}

-- Chain & Multiplier State Machine
Config.CHAIN = {
    grace_base_s = 5.0,
    grace_sang_froid_s = 6.5,
    urgent_s = 1.3,
    base_max_mult = 5,
    surcharge_max_mult = 6,
    pursuit_mult_factor = 1.5,
    mult_thresholds = { 0, 750, 2200, 4600, 8200, 13000 },
    rollup_min_rate = 1200,
    rollup_factor = 7.5,
    variety_bonus_per_kind = 150,
    stop_speed_kmh = 4.0,
    stop_bank_base_s = 3.6,
    stop_bank_legende_s = 2.5,
    landing_grace_s = 0.40,
    crash_dv_mps = 11.5,
    crash_hp_drop = 0.035,
    max_toasts = 4,
    toast_duration_s = 3.4,
    banner_bank_s = 3.2,
    banner_record_s = 4.2,
    banner_break_s = 2.8,
    banner_rival_s = 3.8,
    banner_skillsong_s = 4.0,
    banner_toggle_s = 2.0,
    banner_shield_s = 2.8,
    min_chain_to_bank = 100,
    drift_tick_interval_s = 0.28,
}

-- Skill Song (Chanson de Prouesse x2)
Config.SKILL_SONG = {
    duration_s = 180.0,
    cooldown_s = 360.0,
    radio_trigger_chance = 0.22,
    radio_check_cooldown_s = 15.0,
}

-- Telemetry Pool Scanning (read-only)
Config.TELEMETRY = {
    pool_scan_interval_s = 0.05, -- 20 Hz
    pool_scan_radius_m = 35.0,
    pool_max_vehicles = 32,
    default_half_length_m = 2.35,
    default_half_width_m = 1.05,
    default_max_speed_mps = 58.0,
    on_road_sample_interval_s = 0.10,
    chapter_boot_timeout_s = 12.0,
}

-- Balanced Skill Detection Tuning
Config.DRIFT = {
    min_vy_mps = 2.0,
    enter_kmh = 38.0,
    enter_angle_min = 14.0,
    enter_angle_max = 78.0,
    hold_kmh = 30.0,
    hold_angle_min = 10.0,
    hold_angle_max = 80.0,
    manji_grace_s = 0.30,
    edrift_window_s = 0.40,
    stream_rate = 140.0,
    dose_speed_ref = 90.0,
    dose_speed_min = 0.45,
    dose_speed_max = 2.2,
    dose_angle_offset = 10.0,
    dose_angle_ref = 35.0,
    dose_angle_min = 0.25,
    dose_angle_max = 2.0,
    milestones = {
        { dose = 0.55, points = 200, tier = 1 },
        { dose = 1.65, points = 400, tier = 2 },
        { dose = 3.30, points = 750, tier = 3 },
        { dose = 5.30, points = 1250, tier = 4 },
    },
    repeat_dose_step = 4.0,
    repeat_points = 1250,
}

Config.NEAR_MISS = {
    clearance_max_m = 1.65,
    player_min_kmh = 65.0,
    rel_min_kmh = 75.0,
    target_cooldown_s = 3.0,
    oncoming_cos_max = -0.35,
    oncoming_bonus_pts = 200,
    tier_points = { 250, 450, 700, 1000 },
}

Config.WRECKAGE = {
    min_kmh = 45.0,
    light_max_dv_mps = 4.5,
    light_max_hp_drop = 0.008,
    cooldown_s = 0.65,
    streak_window_s = 4.0,
    tier_points = { 150, 300, 500, 800 },
    entity_type_object = 3,
}

Config.AIR = {
    min_height_m = 0.65,
    min_air_s = 0.42,
    upright_max_tilt_deg = 62.0,
    tier_air_s = { 0.42, 0.85, 1.40, 2.10 },
    tier_points = { 200, 450, 800, 1200 },
}

Config.BARREL_ROLL = {
    min_deg = 310.0,
    points = 2500,
}

Config.FLIPS = {
    min_deg = 300.0,
    backflip_points = 2000,
    frontflip_points = 2000,
    spin360_points = 1500,
}

Config.WHEELIE = {
    min_kmh = 25.0,
    min_vy_mps = 4.0,
    enter_pitch_deg = 18.0,
    hold_pitch_deg = 12.0,
    max_pitch_deg = 78.0,
    max_ground_h = 1.25,
    grace_s = 0.25,
    stream_rate = 125.0,
    dose_speed_ref = 70.0,
    dose_speed_min = 0.45,
    dose_speed_max = 2.0,
    dose_pitch_offset = 10.0,
    dose_pitch_ref = 28.0,
    dose_pitch_min = 0.30,
    dose_pitch_max = 2.0,
    milestones = {
        { dose = 0.55, points = 200, tier = 1 },
        { dose = 1.60, points = 450, tier = 2 },
        { dose = 3.10, points = 800, tier = 3 },
        { dose = 5.00, points = 1300, tier = 4 },
    },
    repeat_dose_step = 4.0,
    repeat_points = 1300,
}

Config.AEROBATICS = {
    min_height_m = 8.0,
    plane_min_kmh = 90.0,
    heli_min_kmh = 20.0,
    loop_min_deg = 320.0,
    loop_points = 2000,
    loop_cd_s = 3.0,
    vortex_plane_roll_rate = 95.0,
    vortex_plane_yaw_rate = 25.0,
    vortex_plane_roll_deg = 270.0,
    vortex_plane_yaw_deg = 240.0,
    vortex_heli_yaw_rate = 110.0,
    vortex_heli_yaw_deg = 360.0,
    vortex_points = 2500,
    vortex_cd_s = 4.0,
    barrel_min_deg = 310.0,
    barrel_points = 2500,
    barrel_cd_s = 3.0,
    dive_min_height_m = 12.0,
    dive_plane_pitch_deg = -38.0,
    dive_plane_vz_mps = -24.0,
    dive_plane_min_kmh = 140.0,
    dive_heli_pitch_deg = -25.0,
    dive_heli_vz_mps = -16.0,
    dive_heli_min_kmh = 75.0,
    dive_sustain_s = 0.9,
    dive_points = 1500,
    dive_cd_s = 4.5,
}

Config.SPEED = {
    sustain_s = 2.5,
    cooldown_s = 3.2,
    abs_kmh = { 155.0, 195.0, 235.0, 275.0 },
    rel_max_pct = { 0.78, 0.88, 0.96, 1.04 },
    tier_points = { 200, 400, 650, 1000 },
}

Config.DRAFTING = {
    min_dist_m = 3.0,
    max_dist_m = 19.0,
    min_cos = 0.88,
    max_lateral_m = 2.3,
    min_kmh = 80.0,
    min_target_kmh = 25.0,
    sustain_s = 1.4,
    cooldown_s = 2.8,
    tier_points = { 200, 375, 575, 800 },
}

Config.CLEAN_RACING = {
    min_kmh = 85.0,
    tier_s = { 10.0, 20.0, 35.0, 50.0 },
    tier_points = { 300, 550, 850, 1200 },
    pavement_grace_ms = 250,
}

Config.OVERTAKE = {
    min_target_kmh = 22.0,
    min_cos = 0.72,
    max_lateral_m = 7.5,
    min_player_kmh = 70.0,
    pass_back_m = -2.0,
    pass_front_m = 2.0,
    target_cooldown_s = 4.0,
    streak_window_s = 6.0,
    tier_points = { 250, 425, 650, 900 },
}

Config.BURNOUT = {
    sustain_s = 1.0,
    cooldown_s = 4.0,
    points = 300,
}

Config.COMBOS = {
    lucky_escape_window_s = 2.5,
    lucky_escape_points = 1000,
    lucky_escape_cd_s = 5.0,

    sideswipe_window_s = 2.0,
    sideswipe_points = 750,
    sideswipe_cd_s = 4.5,

    daredevil_nm_count = 3,
    daredevil_nm_window_s = 4.0,
    daredevil_air_window_s = 2.5,
    daredevil_points = 1500,
    daredevil_cd_s = 6.0,

    needle_window_s = 1.5,
    needle_points = 2000,
    needle_cd_s = 6.0,

    kangaroo_window_s = 6.0,
    kangaroo_points = 1000,
    kangaroo_cd_s = 6.5,
}

-- 6 Harder AND-Gated Perks (BOTH total_banked AND best_chain required)
Config.PERKS = {
    { id = "sang_froid", unlock_pts = 150000, unlock_chain = 25000 },
    { id = "surcharge_x6", unlock_pts = 450000, unlock_chain = 50000 },
    { id = "maitre_glisse", unlock_pts = 1000000, unlock_chain = 85000 },
    { id = "seconde_chance", unlock_pts = 2000000, unlock_chain = 130000 },
    { id = "chanson_prouesse", unlock_pts = 3500000, unlock_chain = 180000 },
    { id = "legende_vice", unlock_pts = 6000000, unlock_chain = 250000 },
}

-- Spoiler-free Leaderboard: real GTA VI campaign characters (chapter-gated) + always-visible VIPs
Config.LEADERBOARD = {
    sim_interval_s = 150.0,
    min_growth_pts = 1200,
    max_growth_pts = 6500,
    npc_seed_pilots = {
        -- Always visible VIPs (min_chapter = 0)
        { id = "t12lve", name = "t12lve", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 265000, total_score = 5400000, specialty = "all", max_total = 9500000 },
        { id = "vakco", name = "Vakco", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 195000, total_score = 3200000, specialty = "drift", max_total = 6500000 },
        { id = "sw3tch", name = "Sw3tch", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 155000, total_score = 2150000, specialty = "speed", max_total = 5200000 },
        { id = "pink_rabbit", name = "Pink Rabbit", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 140000, total_score = 1750000, specialty = "air", max_total = 4600000 },
        { id = "amnesia", name = "Amnesia", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 128000, total_score = 1520000, specialty = "drift", max_total = 4300000 },
        { id = "octet", name = "Octet", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 120000, total_score = 1350000, specialty = "nearmiss", max_total = 4000000 },
        { id = "kushamne", name = "Kushamne", tag = "VIP", min_chapter = 0, is_vip = true, best_chain = 12, total_score = 12, specialty = "clean", max_total = 12, always_last = true },

        -- Chapter 1
        { id = "lucia_caminos", name = "Lucia Caminos", tag = "CH1", min_chapter = 1, is_vip = false, best_chain = 142000, total_score = 1850000, specialty = "drift", max_total = 4800000 },
        { id = "jason_duval", name = "Jason Duval", tag = "CH1", min_chapter = 1, is_vip = false, best_chain = 112000, total_score = 980000, specialty = "speed", max_total = 3200000 },
        { id = "brian_heder", name = "Brian Heder", tag = "CH1", min_chapter = 1, is_vip = false, best_chain = 68000, total_score = 420000, specialty = "clean", max_total = 1600000 },
        { id = "cal_hampton", name = "Cal Hampton", tag = "CH1", min_chapter = 1, is_vip = false, best_chain = 42000, total_score = 195000, specialty = "air", max_total = 950000 },

        -- Chapter 2
        { id = "drequan_priest", name = "Dre'Quan Priest", tag = "CH2", min_chapter = 2, is_vip = false, best_chain = 94000, total_score = 760000, specialty = "clean", max_total = 2400000 },
        { id = "lori_heder", name = "Lori Heder", tag = "CH2", min_chapter = 2, is_vip = false, best_chain = 54000, total_score = 310000, specialty = "drafting", max_total = 1250000 },

        -- Chapter 3
        { id = "raul_bautista", name = "Raul Bautista", tag = "CH3", min_chapter = 3, is_vip = false, best_chain = 235000, total_score = 4350000, specialty = "wreckage", max_total = 7800000 },
        { id = "boobie_ike", name = "Boobie Ike", tag = "CH3", min_chapter = 3, is_vip = false, best_chain = 172000, total_score = 2650000, specialty = "overtake", max_total = 5600000 },
        { id = "roxy", name = "Roxy", tag = "CH3", min_chapter = 3, is_vip = false, best_chain = 134000, total_score = 1620000, specialty = "drift", max_total = 4200000 },
        { id = "bae_luxe", name = "Bae-Luxe", tag = "CH3", min_chapter = 3, is_vip = false, best_chain = 82000, total_score = 610000, specialty = "speed", max_total = 2100000 },

        -- Chapter 4
        { id = "shanese", name = "Shanese", tag = "CH4", min_chapter = 4, is_vip = false, best_chain = 104000, total_score = 890000, specialty = "nearmiss", max_total = 2850000 },
    },
}

return Config
