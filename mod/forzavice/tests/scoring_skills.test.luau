--!nocheck
-- ForzaVICE Offline Core Unit Tests (`tests/scoring_skills.test.luau`)
-- Tests config, bilingual dictionary, telemetry ABI, all 10 skills + 6 combos,
-- scoring/multiplier/chain state machine, 6 perks, 15 dynamic NPC leaderboard,
-- persistence, ON/OFF toggle, and debug_inject_event.

local T = require("vise_test")
local Config = require("forzavice/config")
local Words = require("forzavice/words")
local Telemetry = require("forzavice/telemetry")
local Skills = require("forzavice/skills")
local Engine = require("forzavice/scoring")

local function make_sample(overrides)
    local s = Telemetry.empty_sample()
    s.valid = true
    s.in_vehicle = true
    s.veh = "VEH_PLAYER_00001"
    s.veh_name = "CHEETAH"
    s.ped = "PED_PLAYER_00001"
    s.on_all_wheels = true
    s.height_above_ground = 0.0
    s.body_health = 1.0
    s.est_max_speed_mps = 65.0 -- 234 km/h
    s.is_on_road = true
    s.time_since_pavement_ms = 5000
    s.half_len = 2.3
    s.half_wid = 1.0
    if overrides then
        for k, v in overrides do
            s[k] = v
        end
    end
    return s
end

local function step_many(sample_or_fn, total_s, dt)
    local step_dt = dt or 0.05
    local n = math.floor(total_s / step_dt + 0.5)
    for i = 1, n do
        local s = if type(sample_or_fn) == "function" then sample_or_fn(i, step_dt) else sample_or_fn
        Engine.step_sample(s, step_dt)
    end
end

local function has_toast(skill_id, min_tier)
    for _, t in Engine.snapshot.toasts do
        if t.skill_id == skill_id and (min_tier == nil or t.tier >= min_tier) then
            return t
        end
    end
    return nil
end

local function has_event(events, kind)
    for _, e in events do
        if e.kind == kind then
            return e
        end
    end
    return nil
end

local function find_perk(id)
    for _, p in Engine.snapshot.perks do
        if p.id == id then
            return p
        end
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- 1. Dictionary & Config checks (all 10 languages complete!)
-- ---------------------------------------------------------------------------
T.test("bilingual + 10-language dictionary contains all required strings with zero missing keys", function()
    T.equal(Config.DEFAULTS.toggle_key, "O")
    T.equal(Config.DEFAULTS.app_key, "")
    T.equal(Config.DEFAULTS.sfx_vol, 0.16)
    T.equal(Config.DEFAULTS.subtle_sfx, true)
    T.equal(#Config.TOGGLE_KEYS, 8)
    T.equal(#Config.LANGS, 10)
    T.equal(#Config.SFX_VOL_STEPS, 7)

    local langs = Words.supported_langs()
    T.equal(#langs, 10)
    local ui_keys = Words.all_ui_keys()
    local skill_ids = Words.all_skill_ids()
    local perk_ids = Words.all_perk_ids()
    for _, l in langs do
        for _, k in ui_keys do
            local v = Words.get(l, k)
            T.truthy(type(v) == "string" and #v > 0 and v ~= k, "missing UI key " .. l .. "." .. k)
        end
        for _, sid in skill_ids do
            local v = Words.skill_name(l, sid)
            T.truthy(type(v) == "string" and #v > 0 and v ~= sid, "missing skill " .. l .. "." .. sid)
        end
        for _, pid in perk_ids do
            local n, d = Words.perk_text(l, pid)
            T.truthy(type(n) == "string" and #n > 0 and type(d) == "string" and #d > 0, "missing perk " .. l .. "." .. pid)
        end
        for t = 1, 4 do
            T.truthy(#Words.tier_name(l, t) > 0)
        end
        for _, pk in { "prompt_tabs", "prompt_nav", "prompt_adjust", "prompt_select", "prompt_back" } do
            local pv = Words.get(l, pk)
            T.truthy(type(pv) == "string" and #pv > 0 and pv ~= pk, "missing prompt " .. l .. "." .. pk)
        end
    end

    T.equal(Words.key_label("fr", "NUMPAD7"), "NUM 7")
    T.equal(Words.key_label("en", "NUMPAD8"), "NUM 8")
    T.equal(Words.key_label("fr", "NUMPAD9"), "NUM 9")
    T.equal(Words.key_label("fr", "NONE"), "AUCUNE")
    T.equal(Words.key_label("en", "NONE"), "NONE")
    T.equal(Words.key_label("fr", "O"), "O")
    T.equal(Words.toggle_sub("fr", "NONE"), "Via Horizon · RB + Bas")
    T.equal(Words.toggle_sub("en", "NONE"), "Via Horizon · RB + Down")
    T.equal(Words.toggle_sub("fr", "O"), "O pour basculer")
    T.equal(Words.toggle_sub("en", "NUMPAD7"), "Press NUM 7 to toggle")
    T.equal(Words.skill_name("fr", "second_chance"), "2e Chance")
    T.equal(Words.skill_name("en", "second_chance"), "Second Chance")
    T.equal(Words.get("fr", "saved_badge"), "SAUVÉ")
    T.equal(Words.get("en", "saved_badge"), "SAVED")
    -- Idiomatic inflected tiered skill labels (no masculine-prefix template slop)
    T.equal(Words.skill_label("fr", "speed", 3), "Vitesse géniale")
    T.equal(Words.skill_label("fr", "drafting", 4), "Aspiration ultime")
    T.equal(Words.skill_label("es", "speed", 4), "Velocidad definitiva")
    T.equal(Words.skill_label("es", "nearmiss", 2), "Buen roce")
    T.equal(Words.skill_label("de", "drift", 2), "Starker Drift")
    T.equal(Words.skill_label("de", "speed", 4), "Ultimatives Tempo")
    T.equal(Words.skill_label("it", "drift", 4), "Derapata assoluta")
    T.equal(Words.skill_label("it", "speed", 3), "Velocità favolosa")
    T.equal(Words.skill_label("pt", "speed", 2), "Ótima velocidade")
    T.equal(Words.skill_label("pt", "overtake", 4), "Ultrapassagem suprema")
    T.equal(Words.skill_label("nl", "drift", 3), "Geweldige drift")
    T.equal(Words.skill_label("nl", "speed", 4), "Ultieme snelheid")
    T.equal(Words.skill_label("pl", "speed", 2), "Świetna prędkość")
    T.equal(Words.skill_label("pl", "overtake", 4), "Absolutne wyprzedzanie")
    T.equal(Words.skill_label("ru", "speed", 4), "Ультимативная скорость")
    T.equal(Words.skill_label("ru", "nearmiss", 2), "Отличный разъезд")
    T.equal(Engine.snapshot.clock_str, "16:30")

    T.equal(Words.get("en", "skill_chain"), "Skill Chain")
    T.equal(Words.get("fr", "skill_chain"), "Chaîne de prouesses")
    T.equal(Words.skill_name("fr", "drift"), "Dérapage")
    T.equal(Words.skill_name("en", "drift"), "Drift")
    T.equal(Words.skill_name("fr", "edrift"), "Dérapage au frein à main")
    T.equal(Words.skill_name("en", "edrift"), "E-Drift")
    T.equal(Words.skill_name("fr", "nearmiss"), "Frôlement")
    T.equal(Words.skill_name("fr", "wreckage"), "Carambolage")
    T.equal(Words.skill_name("fr", "air"), "Saut")
    T.equal(Words.skill_name("fr", "speed"), "Vitesse")
    T.equal(Words.skill_name("fr", "drafting"), "Aspiration")
    T.equal(Words.skill_name("fr", "clean"), "Pilotage propre")
    T.equal(Words.skill_name("fr", "overtake"), "Dépassement")
    T.equal(Words.skill_name("fr", "barrel"), "Vrille")

    T.equal(Words.skill_name("fr", "lucky_escape"), "Coup de chance")
    T.equal(Words.skill_name("en", "lucky_escape"), "Lucky Escape")
    T.equal(Words.skill_name("fr", "sideswipe"), "Coup de côté")
    T.equal(Words.skill_name("en", "sideswipe"), "Sideswipe")
    T.equal(Words.skill_name("fr", "daredevil"), "Casse-cou")
    T.equal(Words.skill_name("en", "daredevil"), "Daredevil")
    T.equal(Words.skill_name("fr", "needle"), "Trou de souris")
    T.equal(Words.skill_name("en", "needle"), "Threading the Needle")
    T.equal(Words.skill_name("fr", "kangaroo"), "Kangourou")
    T.equal(Words.skill_name("en", "kangaroo"), "Kangaroo")
    T.equal(Words.skill_name("fr", "burnout"), "Burnout")
    T.equal(Words.skill_name("en", "burnout"), "Burnout")

    T.equal(Words.tier_name("fr", 1), "Normal")
    T.equal(Words.tier_name("fr", 2), "Super")
    T.equal(Words.tier_name("fr", 3), "Génial")
    T.equal(Words.tier_name("fr", 4), "Ultime")
end)

-- ---------------------------------------------------------------------------
-- 2. Drift dose, milestones, hysteresis & manji grace
-- ---------------------------------------------------------------------------
T.test("drift enters at >=38 km/h & 14..78 deg, streams dose, hits milestones, holds manji grace", function()
    Engine.test_reset(true)
    Engine.drain_events()

    -- Below entry threshold: 34 km/h
    local slow = make_sample({ vx_local = 4.0, vy_local = 8.5, kmh = 34.0 })
    step_many(slow, 0.5, 0.05)
    T.equal(Engine.snapshot.drift_active, false)
    T.equal(Engine.snapshot.chain_active, false)

    -- Good drift: vy=20 m/s, vx=16 m/s -> kmh=92.2, beta=38.7 deg
    local drifting = make_sample({ vx_local = 16.0, vy_local = 20.0, kmh = 92.2 })
    step_many(drifting, 1.0, 0.05)
    T.equal(Engine.snapshot.drift_active, true)
    T.equal(Engine.snapshot.is_edrift, false)
    T.equal(Engine.snapshot.chain_active, true)
    T.truthy(Engine.snapshot.base_score > 200, "drift streamed + milestone points")
    T.truthy(Engine.snapshot.drift_angle_deg > 35 and Engine.snapshot.drift_angle_deg < 42, "angle ~38.7 deg")
    T.truthy(has_toast("drift", 1) ~= nil, "drift milestone popup fired")

    -- Brief straight manji transition (0.20 s < 0.30 s grace) keeps drift alive!
    local straight = make_sample({ vx_local = 0.2, vy_local = 20.0, kmh = 72.0 })
    step_many(straight, 0.20, 0.05)
    T.equal(Engine.snapshot.drift_active, true)

    -- Flip direction (left drift) and hold into higher milestones (5.2 s exceeds 5.30 dose)
    local drift_left = make_sample({ vx_local = -18.0, vy_local = 22.0, kmh = 102.3 })
    step_many(drift_left, 5.2, 0.05)
    T.equal(Engine.snapshot.drift_active, true)
    T.truthy(has_toast("drift", 4) ~= nil, "ultimate drift milestone reached")
    T.truthy(Engine.snapshot.multiplier >= 3, "multiplier ramped up from drift")

    -- Drop well below hold threshold for >0.30 s ends drift cleanly
    step_many(make_sample({ vx_local = 0.0, vy_local = 5.0, kmh = 18.0 }), 0.5, 0.05)
    T.equal(Engine.snapshot.drift_active, false)
end)

-- ---------------------------------------------------------------------------
-- 3. E-Drift classification
-- ---------------------------------------------------------------------------
T.test("E-Drift triggers when handbrake is pulled in first 0.4 s", function()
    Engine.test_reset(true)
    local ed = make_sample({ vx_local = 14.0, vy_local = 18.0, kmh = 82.0, handbrake_on = true })
    step_many(ed, 0.2, 0.05)
    T.equal(Engine.snapshot.drift_active, true)
    T.equal(Engine.snapshot.is_edrift, true)
    step_many(make_sample({ vx_local = 14.0, vy_local = 18.0, kmh = 82.0, handbrake_on = false }), 1.0, 0.05)
    T.truthy(has_toast("edrift", 1) ~= nil, "edrift toast fired")

    -- Late handbrake (>0.4 s into normal drift) must NOT reclassify to E-Drift
    Engine.test_reset(true)
    step_many(make_sample({ vx_local = 14.0, vy_local = 18.0, kmh = 82.0, handbrake_on = false }), 0.6, 0.05)
    T.equal(Engine.snapshot.is_edrift, false)
    step_many(make_sample({ vx_local = 14.0, vy_local = 18.0, kmh = 82.0, handbrake_on = true }), 0.3, 0.05)
    T.equal(Engine.snapshot.is_edrift, false)
end)

-- ---------------------------------------------------------------------------
-- 4. Near Miss + Lucky Escape + Threading the Needle + Daredevil
-- ---------------------------------------------------------------------------
T.test("near miss bbox clearance, cooldown, oncoming bonus, and traffic combos", function()
    Engine.test_reset(true)

    -- Active drift first so first near miss triggers Lucky Escape
    step_many(make_sample({ vx_local = 15.0, vy_local = 20.0, kmh = 90.0 }), 0.2, 0.05)

    -- Oncoming car passing tightly on RIGHT side (x_lat = +2.45 -> clearance = 2.45 - 2.0 = 0.45 m)
    local car_r = {
        handle = "VEH_NPC_RIGHT_01",
        x = 2.45, y = 0.0, z = 0.0,
        vx = 0.0, vy = -20.0, vz = 0.0,
        speed_mps = 20.0, heading_rad = math.pi,
        half_len = 2.2, half_wid = 1.0,
    }
    local s1 = make_sample({
        x = 0.0, y = 0.0, heading_rad = 0.0,
        vx_local = 15.0, vy_local = 20.0, vx_world = 0.0, vy_world = 25.0,
        kmh = 90.0, nearby_vehicles = { car_r },
    })
    Engine.step_sample(s1, 0.05)
    T.truthy(has_toast("nearmiss") ~= nil, "near miss fired")
    T.truthy(has_toast("lucky_escape") ~= nil, "Lucky Escape combo fired")

    -- Same target within 3.0 s cooldown must NOT re-trigger
    local count_before = Engine.snapshot.stats.skills_count.nearmiss or 0
    Engine.step_sample(s1, 0.05)
    T.equal(Engine.snapshot.stats.skills_count.nearmiss or 0, count_before)

    -- Opposite LEFT side within 1.5 s -> Threading the Needle
    local car_l = {
        handle = "VEH_NPC_LEFT__02",
        x = -2.4, y = 0.0, z = 0.0,
        vx = 0.0, vy = -18.0, vz = 0.0,
        speed_mps = 18.0, heading_rad = math.pi,
        half_len = 2.2, half_wid = 1.0,
    }
    local s2 = make_sample({
        x = 0.0, y = 0.0, heading_rad = 0.0,
        vx_world = 0.0, vy_world = 28.0, kmh = 100.8,
        nearby_vehicles = { car_l },
    })
    Engine.step_sample(s2, 0.05)
    T.truthy(has_toast("needle") ~= nil, "Threading the Needle combo fired")

    -- Third near miss within 4.0 s -> Daredevil
    local car_3 = {
        handle = "VEH_NPC_THIRD_03",
        x = 2.5, y = 0.0, z = 0.0,
        vx = 0.0, vy = -15.0, vz = 0.0,
        speed_mps = 15.0, heading_rad = math.pi,
        half_len = 2.2, half_wid = 1.0,
    }
    local s3 = make_sample({
        x = 0.0, y = 0.0, heading_rad = 0.0,
        vx_world = 0.0, vy_world = 28.0, kmh = 100.8,
        nearby_vehicles = { car_3 },
    })
    Engine.step_sample(s3, 0.05)
    T.truthy(has_toast("daredevil") ~= nil, "Daredevil combo fired")
end)

-- ---------------------------------------------------------------------------
-- 5. Wreckage vs Fatal Crash + Sideswipe
-- ---------------------------------------------------------------------------
T.test("wreckage never breaks chain; sideswipe triggers with drift; heavy crash breaks chain", function()
    Engine.test_reset(true)

    -- Start drifting
    step_many(make_sample({ vx_local = 14.0, vy_local = 18.0, kmh = 82.0 }), 0.3, 0.05)
    local score_before = Engine.snapshot.base_score
    T.truthy(score_before > 0)

    -- Hit an OBJECT (type 3) even with big delta_v -> Wreckage, chain intact + Sideswipe
    local obj_hit = make_sample({
        vx_local = 14.0, vy_local = 18.0, kmh = 82.0,
        collided = true, colliding_type = 3, delta_v_xy = 6.0, body_hp_drop = 0.01,
    })
    Engine.step_sample(obj_hit, 0.05)
    T.equal(Engine.snapshot.chain_active, true)
    T.truthy(Engine.snapshot.base_score > score_before)
    T.truthy(has_toast("wreckage") ~= nil, "wreckage fired on object")
    T.truthy(has_toast("sideswipe") ~= nil, "Sideswipe combo fired")

    -- Light high-speed impact (type 0, dv < 4.5, hp drop < 0.008) -> Wreckage, chain intact
    step_many(make_sample({ vx_local = 0.0, vy_local = 22.0, kmh = 79.2 }), 0.8, 0.05)
    local light_hit = make_sample({
        vx_local = 0.0, vy_local = 22.0, kmh = 79.2,
        collided = true, colliding_type = 0, delta_v_xy = 2.0, body_hp_drop = 0.002,
    })
    Engine.step_sample(light_hit, 0.05)
    T.equal(Engine.snapshot.chain_active, true)

    -- Heavy crash (dv > 11.5) -> breaks chain!
    local heavy_crash = make_sample({
        vx_local = 0.0, vy_local = 8.0, kmh = 28.8,
        collided = true, colliding_type = 2, delta_v_xy = 15.5, body_hp_drop = 0.05,
    })
    Engine.step_sample(heavy_crash, 0.05)
    T.equal(Engine.snapshot.chain_active, false)
    T.truthy(Engine.snapshot.banner ~= nil and Engine.snapshot.banner.kind == "break", "break banner shown")
end)

-- ---------------------------------------------------------------------------
-- 6. Air, Barrel Roll, Kangaroo & 400 ms post-landing crash immunity
-- ---------------------------------------------------------------------------
T.test("air, barrel roll, kangaroo combo, and post-landing crash immunity", function()
    Engine.test_reset(true)

    -- Jump 1 with full 360 deg barrel roll (rot_vel_y = 2*pi rad/s for 1.0 s)
    local airborne = make_sample({
        in_air = true, on_all_wheels = false, height_above_ground = 3.2,
        rot_x = 0.0, rot_y = 0.0, rot_vel_y = 6.283185, kmh = 110.0,
    })
    step_many(airborne, 1.0, 0.05)

    -- Upright landing WITH heavy bump -> must be immune to crash during 400 ms grace!
    local landing_bump = make_sample({
        in_air = false, on_all_wheels = true, height_above_ground = 0.0,
        rot_x = 0.0, rot_y = 0.0, collided = true, colliding_type = 0,
        delta_v_xy = 14.0, body_hp_drop = 0.05, kmh = 95.0,
    })
    Engine.step_sample(landing_bump, 0.05)
    T.equal(Engine.snapshot.chain_active, true)
    T.truthy(has_toast("air") ~= nil, "air awarded on upright landing")
    T.truthy(has_toast("barrel") ~= nil, "barrel roll awarded (+2500)")

    -- Second jump shortly after -> Kangaroo combo!
    step_many(make_sample({ kmh = 95.0 }), 0.6, 0.05)
    step_many(make_sample({
        in_air = true, on_all_wheels = false, height_above_ground = 1.5,
        rot_x = 0.0, rot_y = 0.0, kmh = 95.0,
    }), 0.6, 0.05)
    Engine.step_sample(make_sample({ in_air = false, height_above_ground = 0.0, kmh = 95.0 }), 0.05)
    T.truthy(has_toast("kangaroo") ~= nil, "Kangaroo combo fired")
end)

-- ---------------------------------------------------------------------------
-- 7. Speed, Drafting, Clean Racing, Overtake, Burnout
-- ---------------------------------------------------------------------------
T.test("speed, drafting, clean racing, overtake, and burnout skills", function()
    Engine.test_reset(true)

    -- Speed (2.5 s at 240 km/h -> tier 3)
    step_many(make_sample({ kmh = 240.0, vx_local = 0.0, vy_local = 66.7, est_max_speed_mps = 70.0 }), 2.6, 0.05)
    T.truthy(has_toast("speed", 3) ~= nil, "speed tier 3 awarded")

    -- Drafting via slipstream flag for 1.5 s
    step_many(make_sample({ kmh = 110.0, is_slipstream = true }), 1.5, 0.05)
    T.truthy(has_toast("drafting") ~= nil, "drafting awarded via slipstream")

    -- Drafting via geometric cone behind moving car (10 m ahead)
    local ahead = {
        handle = "VEH_DRAFT_AHEAD1",
        x = 0.5, y = 10.0, z = 0.0,
        vx = 0.0, vy = 25.0, vz = 0.0,
        speed_mps = 25.0, heading_rad = 0.0,
        half_len = 2.2, half_wid = 1.0,
    }
    step_many(make_sample({ kmh = 110.0, is_slipstream = false, nearby_vehicles = { ahead } }), 3.0, 0.05)
    T.truthy((Engine.snapshot.stats.skills_count.drafting or 0) >= 2, "drafting awarded via cone")

    -- Clean racing (10.2 s on road >=85 km/h) - reset first so prior speed/drafting ticks don't pre-trigger
    Engine.test_reset(true)
    step_many(make_sample({ kmh = 100.0, is_on_road = true, time_since_pavement_ms = 5000 }), 10.2, 0.05)
    T.truthy(has_toast("clean", 1) ~= nil, "clean racing tier 1 awarded")

    -- Overtake: target moves from ahead (+6 m) to behind (-4 m)
    local target_base = {
        handle = "VEH_OT_TARGET_01",
        x = 3.2, y = 6.0, z = 0.0,
        vx = 0.0, vy = 10.0, vz = 0.0,
        speed_mps = 10.0, heading_rad = 0.0,
        half_len = 2.2, half_wid = 1.0,
    }
    Engine.step_sample(make_sample({ x = 0.0, y = 0.0, kmh = 100.0, vx_world = 0.0, vy_world = 27.8, nearby_vehicles = { target_base } }), 0.05)
    local target_behind = {
        handle = "VEH_OT_TARGET_01",
        x = 3.2, y = -4.0, z = 0.0,
        vx = 0.0, vy = 10.0, vz = 0.0,
        speed_mps = 10.0, heading_rad = 0.0,
        half_len = 2.2, half_wid = 1.0,
    }
    Engine.step_sample(make_sample({ x = 0.0, y = 0.0, kmh = 100.0, vx_world = 0.0, vy_world = 27.8, nearby_vehicles = { target_behind } }), 0.05)
    T.truthy(has_toast("overtake") ~= nil, "overtake awarded")

    -- Burnout (1.1 s sustained)
    step_many(make_sample({ kmh = 2.0, in_burnout = true }), 1.2, 0.05)
    T.truthy(has_toast("burnout") ~= nil, "burnout awarded")
end)

-- ---------------------------------------------------------------------------
-- 8. All 6 Harder AND-Gated Perks: unlocks, toggles, 2e Chance, Skill Song x12
-- ---------------------------------------------------------------------------
T.test("perks enforce AND gates, toggle, seconde_chance shields crash, skill song doubles multiplier to x12", function()
    Engine.test_reset(true)

    -- Initially locked
    T.equal(find_perk("sang_froid").unlocked, false)
    T.equal(Engine.toggle_perk("sang_froid"), false)

    -- Verify strict AND gate: high best_chain alone does NOT unlock sang_froid (needs 150k banked AND 25k chain)
    Engine.debug_inject_event("chain_boost", { points = 15000 })
    T.equal(Engine.snapshot.multiplier, 5)
    Engine.debug_inject_event("bank", {}) -- 75,000 banked & 75,000 best_chain (< 150k banked!)
    T.equal(find_perk("sang_froid").unlocked, false)

    -- Second bank pushes total_banked >= 150k AND best_chain >= 25k -> unlocks sang_froid ONLY!
    Engine.debug_inject_event("chain_boost", { points = 16000 })
    Engine.debug_inject_event("bank", {}) -- 155,000 banked, 80,000 best_chain
    T.equal(find_perk("sang_froid").unlocked, true)
    T.equal(find_perk("surcharge_x6").unlocked, false) -- needs 450k banked AND 50k chain

    -- Unlock remaining perks via helper (6M banked / 250k chain)
    Engine.debug_inject_event("unlock_all_perks", {})
    T.equal(find_perk("legende_vice").unlocked, true)
    T.equal(Engine.snapshot.max_multiplier, 6)

    -- Manual Skill Song activation from app
    T.equal(Engine.trigger_skill_song(), true)
    T.equal(Engine.snapshot.skill_song_active, true)
    T.equal(Engine.snapshot.max_multiplier, 12)
    T.truthy(Engine.snapshot.skill_song_cd_s >= 359.0)
    -- Cannot re-trigger while active
    T.equal(Engine.trigger_skill_song(), false)

    -- Start a chain at x12!
    Engine.debug_inject_event("chain_boost", { points = 15000 })
    T.equal(Engine.snapshot.multiplier, 12)
    T.equal(Engine.snapshot.shield_ready, true)

    -- First fatal crash absorbed by 2e Chance shield (clean skill toast, no giant banner)
    Engine.drain_events()
    Engine.debug_inject_event("crash", {})
    T.equal(Engine.snapshot.chain_active, true)
    T.equal(Engine.snapshot.shield_ready, false)
    local sc_toast = has_toast("second_chance")
    T.truthy(sc_toast ~= nil, "second_chance skill toast emitted")
    T.equal(sc_toast.icon, "shield")
    T.equal(sc_toast.points, 0)
    T.equal(sc_toast.badge_text, "SAUVÉ")
    T.truthy(has_event(Engine.drain_events(), "shield_save") ~= nil)

    -- Second fatal crash in SAME chain breaks it
    Engine.debug_inject_event("crash", {})
    T.equal(Engine.snapshot.chain_active, false)
    T.truthy(Engine.snapshot.banner ~= nil and Engine.snapshot.banner.kind == "break")

    -- Toggle surcharge_x6 OFF -> max mult drops back to x10 (during Skill Song)
    Engine.toggle_perk("surcharge_x6")
    T.equal(Engine.snapshot.max_multiplier, 10)
    Engine.toggle_perk("surcharge_x6")
    T.equal(Engine.snapshot.max_multiplier, 12)

    -- Légende de Vice fast bank on 2.5 s clean brake stop
    Engine.debug_inject_event("chain_boost", { points = 2000 })
    step_many(make_sample({ kmh = 0.0, vx_local = 0.0, vy_local = 0.0 }), 2.6, 0.05)
    T.equal(Engine.snapshot.chain_active, false)
    T.truthy(Engine.snapshot.banner ~= nil and (Engine.snapshot.banner.kind == "bank" or Engine.snapshot.banner.kind == "record" or Engine.snapshot.banner.kind == "rival"))
end)

-- ---------------------------------------------------------------------------
-- 9. Spoiler-free real GTA VI campaign leaderboard + VIPs + persistence + ON/OFF
-- ---------------------------------------------------------------------------
T.test("spoiler-free chapter-gated leaderboard, always-visible VIPs, persistence, and toggle", function()
    Engine.test_reset(true)

    local function has_driver(name)
        for _, e in Engine.snapshot.leaderboard do
            if e.name == name then return e end
        end
        return nil
    end

    -- Default Ch.1: VIPs + Ch.1 visible, Ch.2/3/4 hidden (zero spoilers!)
    T.equal(#Engine.snapshot.leaderboard, 12) -- 7 VIP + 4 Ch.1 + player
    T.truthy(has_driver("t12lve") ~= nil and has_driver("t12lve").is_vip)
    T.truthy(has_driver("Vakco") ~= nil and has_driver("Vakco").is_vip)
    T.truthy(has_driver("Sw3tch") ~= nil and has_driver("Sw3tch").is_vip)
    T.truthy(has_driver("Pink Rabbit") ~= nil and has_driver("Pink Rabbit").is_vip)
    T.truthy(has_driver("Amnesia") ~= nil and has_driver("Amnesia").is_vip)
    T.truthy(has_driver("Octet") ~= nil and has_driver("Octet").is_vip)
    T.truthy(has_driver("Kushamne") ~= nil and has_driver("Kushamne").is_vip)
    -- Kushamne is ALWAYS last with score 12, even when player has 0
    local board_ch1 = Engine.snapshot.leaderboard
    T.equal(board_ch1[#board_ch1].name, "Kushamne")
    T.equal(board_ch1[#board_ch1].total_score, 12)
    T.equal(board_ch1[#board_ch1].best_chain, 12)
    T.truthy(has_driver("Lucia Caminos") ~= nil)
    T.truthy(has_driver("Jason Duval") ~= nil)
    T.truthy(has_driver("Brian Heder") ~= nil)
    T.truthy(has_driver("Cal Hampton") ~= nil)
    T.equal(has_driver("Dre'Quan Priest"), nil)
    T.equal(has_driver("Boobie Ike"), nil)
    T.equal(has_driver("Shanese"), nil)

    -- Advance to Ch.2 -> Dre'Quan Priest & Lori Heder appear, Ch.3+ still hidden
    Engine.set_chapter(2)
    T.equal(#Engine.snapshot.leaderboard, 14)
    T.truthy(has_driver("Dre'Quan Priest") ~= nil)
    T.truthy(has_driver("Lori Heder") ~= nil)
    T.equal(has_driver("Raul Bautista"), nil)

    -- Ch.4 -> all 18 real GTA VI / VIP drivers + player = 19
    Engine.set_chapter(4)
    T.equal(#Engine.snapshot.leaderboard, 19)
    T.truthy(has_driver("Boobie Ike") ~= nil)
    T.truthy(has_driver("Bae-Luxe") ~= nil)
    T.truthy(has_driver("Roxy") ~= nil)
    T.truthy(has_driver("Raul Bautista") ~= nil)
    T.truthy(has_driver("Shanese") ~= nil)

    local cal_before = has_driver("Cal Hampton").total_score
    Engine.debug_inject_event("sim_npcs", {})
    T.truthy(has_driver("Cal Hampton").total_score > cal_before, "rival score simulated upward")
    -- Kushamne stays pinned last at 12 even after NPC simulation
    local board_after = Engine.snapshot.leaderboard
    T.equal(board_after[#board_after].name, "Kushamne")
    T.equal(board_after[#board_after].total_score, 12)

    -- Verify player persists across Engine.init()
    Engine.debug_inject_event("chain_boost", { points = 1000 })
    Engine.debug_inject_event("bank", {})
    local saved_total = Engine.snapshot.stats.total_banked
    T.truthy(saved_total > 0)
    Engine.set_lang("pl")
    Engine.set_sfx_vol(0.30)
    Engine.set_subtle_sfx(false)
    Engine.set_rumble(false)

    Engine.init()
    T.equal(Engine.snapshot.stats.total_banked, saved_total)
    T.equal(Engine.snapshot.lang, "pl")
    T.near(Engine.snapshot.sfx_vol, 0.30, 0.001)
    T.equal(Engine.snapshot.subtle_sfx, false)
    T.equal(Engine.snapshot.rumble, false)

    -- Toggle OFF disables gameplay & clears chain
    Engine.debug_inject_event("chain_boost", { points = 2000 })
    T.equal(Engine.toggle_enabled(), false)
    T.equal(Engine.snapshot.enabled, false)
    T.equal(Engine.snapshot.chain_active, false)
    T.truthy(has_event(Engine.drain_events(), "toggle_off") ~= nil)

    -- While disabled, step_sample does not start a new chain
    step_many(make_sample({ vx_local = 16.0, vy_local = 20.0, kmh = 92.2 }), 1.0, 0.05)
    T.equal(Engine.snapshot.chain_active, false)

    -- Toggle back ON
    T.equal(Engine.toggle_enabled(), true)
    T.truthy(has_event(Engine.drain_events(), "toggle_on") ~= nil)
end)

-- ---------------------------------------------------------------------------
-- 10. End-to-end Telemetry.read() with faked GTA VI 1.0.2.1 natives
-- ---------------------------------------------------------------------------
T.test("Telemetry.read() handles GTA VI 1.0.2.1 native ABI cleanly", function()
    Engine.test_reset(true)

    T.fake("PLAYER::PLAYER_PED_ID", "h", 10)
    T.fake("PED::GET_VEHICLE_PED_IS_USING", "h", 20)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 100.0, 200.0, 15.0)
    T.fake("ENTITY::GET_ENTITY_HEADING", "f32", 0.5)
    T.fake("ENTITY::GET_ENTITY_SPEED_VECTOR", "v3", 15.0, 20.0, 0.0)
    T.fake("ENTITY::GET_ENTITY_VELOCITY", "v3", 10.0, 22.0, 0.0)
    T.fake("ENTITY::GET_ENTITY_SPEED", "f32", 25.0)
    T.fake("VEHICLE::GET_VEHICLE_ESTIMATED_MAX_SPEED", "f32", 65.0)
    T.fake("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "b", true)
    T.fake("ENTITY::IS_ENTITY_IN_AIR", "b", false)
    T.fake("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", "f32", 0.1)
    T.fake("VEHICLE::GET_VEHICLE_BODY_HEALTH", "f32", 0.95)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "v3", 95.0, 192.0, 17.5)
    T.fake("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "v3", -0.1, 0.0, 0.45)
    T.fake("PATH::IS_POINT_ON_ROAD", "b", true)
    T.fake("AUDIO::GET_CURRENT_TRACK_SOUND_NAME", "u32", 0x12345678)
    T.fake("CLOCK::GET_CLOCK_HOURS", "i32", 18)
    T.fake("CLOCK::GET_CLOCK_MINUTES", "i32", 5)
    T.fake("MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "i32", 2)

    Engine.step(0.05)
    T.equal(Engine.snapshot.in_vehicle, true)
    T.equal(Engine.snapshot.drift_active, true)
    T.near(Engine.snapshot.cam.x, 95.0, 0.01)
    T.near(Engine.snapshot.cam.heading, 0.45, 0.01)
    T.truthy(Engine.snapshot.speed_kmh > 85.0)
    T.equal(Engine.snapshot.clock_str, "18:05")
    T.equal(Engine.snapshot.phone_state, 2)
    T.equal(Engine.snapshot.ped_phone_active, true)

    -- Phone putting away (8) or away (-1) must read ped_phone_active = false
    T.fake("MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "i32", 8)
    Engine.step(0.05)
    T.equal(Engine.snapshot.phone_state, 8)
    T.equal(Engine.snapshot.ped_phone_active, false)

    T.fake("MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "i32", -1)
    Engine.step(0.05)
    T.equal(Engine.snapshot.phone_state, -1)
    T.equal(Engine.snapshot.ped_phone_active, false)
end)

-- ---------------------------------------------------------------------------
-- 11. Stepped toggle key rebind, wraparound, persistence & legacy F3 migration
-- ---------------------------------------------------------------------------
T.test("cycle_toggle_key wraps all 8 stops, persists, survives reset_records, and migrates legacy F3", function()
    Engine.test_reset(true)
    T.equal(Engine.snapshot.toggle_key, "O")
    T.equal(Engine.snapshot.toggle_key_idx, 1)
    T.equal(Engine.snapshot.toggle_key_label, "O")

    -- Forward wrap across all 8 stops
    local expected = Config.TOGGLE_KEYS
    for i = 2, #expected do
        Engine.drain_ui_sfx()
        local k = Engine.cycle_toggle_key(1)
        T.equal(k, expected[i])
        T.equal(Engine.snapshot.toggle_key, expected[i])
        T.equal(Engine.snapshot.toggle_key_idx, i)
        T.equal(Engine.drain_ui_sfx()[1], "ui_step")
    end
    T.equal(Engine.cycle_toggle_key(1), "O")
    T.equal(Engine.snapshot.toggle_key_idx, 1)

    -- Backward wrap
    T.equal(Engine.cycle_toggle_key(-1), "NONE")
    T.equal(Engine.snapshot.toggle_key_idx, 8)
    T.equal(Engine.snapshot.toggle_key_label, "AUCUNE")

    -- Banner subtitle reflects NONE key
    Engine.toggle_enabled()
    T.equal(Engine.snapshot.banner.subtitle, "Via Horizon · RB + Bas")
    Engine.toggle_enabled()

    -- Persists across Engine.init() and survives reset_records()
    Engine.set_toggle_key("NUMPAD8")
    T.equal(Engine.snapshot.toggle_key_label, "NUM 8")
    Engine.init()
    T.equal(Engine.snapshot.toggle_key, "NUMPAD8")
    Engine.reset_records()
    T.equal(Engine.snapshot.toggle_key, "NUMPAD8")

    -- Invalid key is rejected
    T.equal(Engine.set_toggle_key("F3"), "NUMPAD8")

    -- Legacy stored "F3" auto-migrates to default "O", legacy missing sfx_v2 migrates volume to 16%
    vise.storage.set(Config.STORAGE_KEY, { toggle_key = "F3", lang = "en", sfx_vol = 0.75 })
    Engine.init()
    T.equal(Engine.snapshot.toggle_key, "O")
    T.equal(Engine.snapshot.toggle_key_idx, 1)
    T.equal(Engine.snapshot.lang, "en")
    T.near(Engine.snapshot.sfx_vol, 0.16, 0.001)
    T.equal(Engine.snapshot.sfx_vol_idx, 3)
    T.equal(Engine.snapshot.subtle_sfx, true)
end)

-- ---------------------------------------------------------------------------
-- 12. cycle_lang, cycle_sfx_vol, subtle_sfx toggle & ui_sfx queue
-- ---------------------------------------------------------------------------
T.test("cycle_lang wraps all 10 langs, cycle_sfx_vol steps 7 crans, subtle_sfx gates ui_sfx queue", function()
    Engine.test_reset(true)
    T.equal(Engine.snapshot.lang_idx, 1)
    T.equal(Engine.cycle_lang(-1), "ru")
    T.equal(Engine.snapshot.lang_idx, 10)
    T.equal(Engine.cycle_lang(1), "fr")
    T.equal(Engine.snapshot.lang_idx, 1)

    T.near(Engine.snapshot.sfx_vol, 0.16, 0.001)
    T.equal(Engine.snapshot.sfx_vol_idx, 3)
    T.near(Engine.cycle_sfx_vol(1), 0.30, 0.001)
    T.near(Engine.cycle_sfx_vol(-2), 0.08, 0.001)
    T.near(Engine.cycle_sfx_vol(-5), 0.0, 0.001)
    Engine.drain_ui_sfx()
    T.near(Engine.cycle_sfx_vol(-1), 0.0, 0.001) -- clamped: no extra ui_step
    T.equal(#Engine.drain_ui_sfx(), 0)
    T.near(Engine.cycle_sfx_vol(10), 1.0, 0.001)
    Engine.drain_ui_sfx()
    T.near(Engine.cycle_sfx_vol(1, true), 0.0, 0.001) -- wrap=true loops 100% -> 0%
    T.equal(Engine.drain_ui_sfx()[1], "ui_step")

    Engine.drain_ui_sfx()
    Engine.push_ui_sfx("ui_focus")
    T.equal(Engine.drain_ui_sfx()[1], "ui_focus")
    T.equal(Engine.toggle_subtle_sfx(), false)
    T.equal(Engine.drain_ui_sfx()[1], "ui_toggle_off") -- plays once on true -> false
    Engine.push_ui_sfx("ui_focus")
    T.equal(#Engine.drain_ui_sfx(), 0)
    T.equal(Engine.toggle_subtle_sfx(), true)
    T.equal(Engine.drain_ui_sfx()[1], "ui_toggle_on")
end)

-- ---------------------------------------------------------------------------
-- 13. Wheelie (2-wheelers & ATV) and Aerobatics (Looping & Vortex)
-- ---------------------------------------------------------------------------
T.test("Wheelie awards on bike and ATV only; not on standard cars", function()
    Engine.test_reset(true)
    local function wheelie_sample(is_bike: boolean, is_quad: boolean)
        local s = Telemetry.empty_sample()
        s.valid = true
        s.in_vehicle = true
        s.is_bike = is_bike
        s.is_quad = is_quad
        s.kmh = 72.0
        s.vy_local = 20.0
        s.rot_x = 0.52 -- ~30 deg nose up
        s.height_above_ground = 0.35
        s.on_all_wheels = false
        return s
    end

    -- Standard car: never triggers wheelie
    for _ = 1, 25 do
        Engine.step_sample(wheelie_sample(false, false), 0.1)
    end
    T.equal(Engine.snapshot.stats.skills_count["wheelie"] or 0, 0)

    -- 2-wheeler bike: triggers wheelie milestones
    Engine.test_reset(true)
    for _ = 1, 20 do
        Engine.step_sample(wheelie_sample(true, false), 0.1)
    end
    T.truthy((Engine.snapshot.stats.skills_count["wheelie"] or 0) >= 1)

    -- ATV / Quadbike: triggers wheelie milestones
    Engine.test_reset(true)
    for _ = 1, 20 do
        Engine.step_sample(wheelie_sample(false, true), 0.1)
    end
    T.truthy((Engine.snapshot.stats.skills_count["wheelie"] or 0) >= 1)

    -- Front wheelie / Stoppie (nose down, pitch < 0) on bike and ATV
    Engine.test_reset(true)
    for _ = 1, 20 do
        local s = wheelie_sample(true, false)
        s.rot_x = -0.52 -- ~-30 deg nose down (braking stoppie)
        Engine.step_sample(s, 0.1)
    end
    T.truthy((Engine.snapshot.stats.skills_count["stoppie"] or 0) >= 1)
    T.equal(Engine.snapshot.stats.skills_count["wheelie"] or 0, 0)
end)

T.test("Looping and Vortex award on plane/heli; planes skip ground-jump air", function()
    Engine.test_reset(true)

    -- Plane full pitch loop (360 deg over 2.0 s) + no fake ground-jump air on landing
    for _ = 1, 40 do
        local s = Telemetry.empty_sample()
        s.valid = true
        s.in_vehicle = true
        s.is_plane = true
        s.in_air = true
        s.height_above_ground = 45.0
        s.kmh = 220.0
        s.rot_vel_x = math.pi -- 180 deg/s
        Engine.step_sample(s, 0.055)
    end
    T.truthy((Engine.snapshot.stats.skills_count["looping"] or 0) >= 1)

    -- Landing plane must NOT trigger fake ground-jump air
    local land = Telemetry.empty_sample()
    land.valid = true
    land.in_vehicle = true
    land.is_plane = true
    land.in_air = false
    land.height_above_ground = 0.0
    land.kmh = 160.0
    Engine.step_sample(land, 0.05)
    T.equal(Engine.snapshot.stats.skills_count["air"] or 0, 0)

    -- Plane corkscrew vortex (roll + yaw)
    Engine.test_reset(true)
    for _ = 1, 50 do
        local s = Telemetry.empty_sample()
        s.valid = true
        s.in_vehicle = true
        s.is_plane = true
        s.in_air = true
        s.height_above_ground = 60.0
        s.kmh = 240.0
        s.rot_vel_y = 2.6 -- ~149 deg/s roll
        s.rot_vel_z = 2.2 -- ~126 deg/s yaw
        Engine.step_sample(s, 0.05)
    end
    T.truthy((Engine.snapshot.stats.skills_count["vortex"] or 0) >= 1)

    -- Helicopter tornado vortex (rapid yaw spin)
    Engine.test_reset(true)
    for _ = 1, 60 do
        local s = Telemetry.empty_sample()
        s.valid = true
        s.in_vehicle = true
        s.is_heli = true
        s.in_air = true
        s.height_above_ground = 50.0
        s.kmh = 55.0
        s.rot_vel_z = 3.0 -- ~172 deg/s yaw
        Engine.step_sample(s, 0.05)
    end
    T.truthy((Engine.snapshot.stats.skills_count["vortex"] or 0) >= 1)

    -- Plane aerial Barrel Roll (pure roll >= 310 deg, low yaw)
    Engine.test_reset(true)
    for _ = 1, 45 do
        local s = Telemetry.empty_sample()
        s.valid = true
        s.in_vehicle = true
        s.is_plane = true
        s.in_air = true
        s.height_above_ground = 55.0
        s.kmh = 230.0
        s.rot_vel_y = math.pi -- 180 deg/s roll
        s.rot_vel_z = 0.0
        Engine.step_sample(s, 0.05)
    end
    T.truthy((Engine.snapshot.stats.skills_count["barrel"] or 0) >= 1)

    -- Verify 10 languages have non-empty labels for all new stunts
    for _, lang in Words.supported_langs() do
        for _, sk in { "wheelie", "stoppie", "looping", "vortex", "backflip", "frontflip", "spin360", "power_dive" } do
            local lbl = Words.skill_name(lang, sk)
            T.truthy(type(lbl) == "string" and #lbl > 0, lang .. "." .. sk)
        end
    end
end)

-- ---------------------------------------------------------------------------
-- 14. Bike/ATV Backflip, Frontflip, 360 Spin & Aircraft Power Dive
-- ---------------------------------------------------------------------------
T.test("Backflip, Frontflip and 360 Spin award on bike/ATV landings; Power Dive awards in flight", function()
    local function run_bike_flip(rvx: number, rvz: number)
        Engine.test_reset(true)
        for _ = 1, 22 do
            local s = Telemetry.empty_sample()
            s.valid = true
            s.in_vehicle = true
            s.is_bike = true
            s.in_air = true
            s.height_above_ground = 4.0
            s.kmh = 80.0
            s.rot_vel_x = rvx
            s.rot_vel_z = rvz
            Engine.step_sample(s, 0.1)
        end
        local land = Telemetry.empty_sample()
        land.valid = true
        land.in_vehicle = true
        land.is_bike = true
        land.in_air = false
        land.height_above_ground = 0.1
        land.kmh = 75.0
        Engine.step_sample(land, 0.05)
    end

    -- Backflip (+pitch)
    run_bike_flip(math.pi, 0.0)
    T.truthy((Engine.snapshot.stats.skills_count["backflip"] or 0) >= 1)

    -- Frontflip (-pitch)
    run_bike_flip(-math.pi, 0.0)
    T.truthy((Engine.snapshot.stats.skills_count["frontflip"] or 0) >= 1)

    -- 360 Spin (yaw)
    run_bike_flip(0.0, math.pi)
    T.truthy((Engine.snapshot.stats.skills_count["spin360"] or 0) >= 1)

    -- Plane steep Power Dive
    Engine.test_reset(true)
    for _ = 1, 25 do
        local s = Telemetry.empty_sample()
        s.valid = true
        s.in_vehicle = true
        s.is_plane = true
        s.in_air = true
        s.height_above_ground = 80.0
        s.kmh = 260.0
        s.rot_x = -0.85 -- ~-49 deg nose down
        s.vz_world = -32.0
        Engine.step_sample(s, 0.05)
    end
    T.truthy((Engine.snapshot.stats.skills_count["power_dive"] or 0) >= 1)
end)
