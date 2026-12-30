--!strict
-- ForzaVICE Skill Detectors (`scripts/lib/skills.luau`)
-- Pure Luau (ZERO native calls): detects all 10 core skills + 6 compound combos
-- from a Telemetry.Sample table.

local ok_cfg, Config = pcall(require, "@/config")
if not ok_cfg then
    Config = require("forzavice/config")
end

local Skills = {}

local RAD_TO_DEG = 180.0 / math.pi

export type SkillAward = {
    skill_id: string,
    points: number,
    tier: number,
    is_stream: boolean,
    value: number?, -- optional metric (e.g. peak height m, drift score)
}

export type SkillOutput = {
    awards: { SkillAward },
    drift_active: boolean,
    drift_angle_deg: number,
    drift_score_live: number,
    is_edrift: boolean,
    just_landed: boolean,
    wreckage_this_tick: boolean,
    max_kmh_seen: number,
    jump_height_m: number,
}

type OvertakeTrack = {
    last_y_rel: number,
    last_seen: number,
    started_behind: boolean,
}

local function clamp(v: number, lo: number, hi: number): number
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function forward_from_heading(heading_rad: number): (number, number)
    -- GTA VI 1.0.2.1: 0 faces +Y, +pi/2 faces -X
    return -math.sin(heading_rad), math.cos(heading_rad)
end

local function world_to_local_vec(dx: number, dy: number, heading_rad: number): (number, number)
    local sh = math.sin(heading_rad)
    local ch = math.cos(heading_rad)
    local x_lat = dx * ch + dy * sh
    local y_fwd = -dx * sh + dy * ch
    return x_lat, y_fwd
end

-- Internal detector state
local sim_time = 0.0

-- Drift / E-Drift state
local drift_active = false
local drift_grace_t = 0.0
local drift_elapsed_s = 0.0
local drift_dose = 0.0
local drift_score_live = 0
local drift_is_edrift = false
local drift_next_milestone = 1
local drift_next_repeat_dose = 0.0
local drift_last_angle = 0.0
local drift_sign = 0 -- +1 right, -1 left

-- Near Miss state
local nm_cooldowns: { [string]: number } = {}
local nm_recent: { { t: number, side: number } } = {}

-- Wreckage state
local wreck_cd = 0.0
local wreck_streak = 0
local wreck_last_t = -999.0

-- Air, Barrel Roll & Bike/ATV Flips state
local air_active = false
local air_time_s = 0.0
local air_peak_h = 0.0
local air_roll_accum_deg = 0.0
local air_pitch_accum_deg = 0.0
local air_yaw_accum_deg = 0.0
local last_roll_sample: number? = nil
local last_pitch_sample: number? = nil
local last_yaw_sample: number? = nil
local last_air_award_t = -999.0
local last_air_t = -999.0

-- Speed state
local speed_tier_hold = { 0.0, 0.0, 0.0, 0.0 }
local speed_cd = 0.0

-- Drafting state
local draft_hold_s = 0.0
local draft_tier_idx = 0
local draft_cd = 0.0

-- Clean Racing state
local clean_hold_s = 0.0
local clean_next_tier = 1

-- Overtake state
local overtake_tracks: { [string]: OvertakeTrack } = {}
local overtake_cooldowns: { [string]: number } = {}
local overtake_streak = 0
local overtake_last_t = -999.0

-- Burnout state
local burnout_hold_s = 0.0
local burnout_cd = 0.0

-- Wheelie / Stoppie state (2-wheelers & ATV / quadbikes)
local wheelie_active = false
local wheelie_is_stoppie = false
local wheelie_grace_t = 0.0
local wheelie_dose = 0.0
local wheelie_score_live = 0
local wheelie_next_milestone = 1
local wheelie_next_repeat_dose = 0.0

-- Flying vehicle aerobatics state (Looping, Barrel Roll & Vortex)
local aero_active = false
local aero_pitch_accum_deg = 0.0
local aero_roll_accum_deg = 0.0
local aero_yaw_accum_deg = 0.0
local aero_last_pitch: number? = nil
local aero_last_roll: number? = nil
local aero_last_yaw: number? = nil
local aero_loop_cd = 0.0
local aero_barrel_cd = 0.0
local aero_vortex_cd = 0.0
local aero_dive_hold_s = 0.0
local aero_dive_cd = 0.0

-- Compound combo timestamps & cooldowns
local last_drift_activity_t = -999.0
local last_nm_t = -999.0
local last_wreck_t = -999.0
local combo_cd: { [string]: number } = {}

function Skills.reset()
    sim_time = 0.0
    drift_active = false
    drift_grace_t = 0.0
    drift_elapsed_s = 0.0
    drift_dose = 0.0
    drift_score_live = 0
    drift_is_edrift = false
    drift_next_milestone = 1
    drift_next_repeat_dose = Config.DRIFT.milestones[#Config.DRIFT.milestones].dose + Config.DRIFT.repeat_dose_step
    drift_last_angle = 0.0
    drift_sign = 0

    nm_cooldowns = {}
    nm_recent = {}

    wreck_cd = 0.0
    wreck_streak = 0
    wreck_last_t = -999.0

    air_active = false
    air_time_s = 0.0
    air_peak_h = 0.0
    air_roll_accum_deg = 0.0
    air_pitch_accum_deg = 0.0
    air_yaw_accum_deg = 0.0
    last_roll_sample = nil
    last_pitch_sample = nil
    last_yaw_sample = nil
    last_air_award_t = -999.0
    last_air_t = -999.0

    speed_tier_hold = { 0.0, 0.0, 0.0, 0.0 }
    speed_cd = 0.0

    draft_hold_s = 0.0
    draft_tier_idx = 0
    draft_cd = 0.0

    clean_hold_s = 0.0
    clean_next_tier = 1

    overtake_tracks = {}
    overtake_cooldowns = {}
    overtake_streak = 0
    overtake_last_t = -999.0

    burnout_hold_s = 0.0
    burnout_cd = 0.0

    wheelie_active = false
    wheelie_is_stoppie = false
    wheelie_grace_t = 0.0
    wheelie_dose = 0.0
    wheelie_score_live = 0
    wheelie_next_milestone = 1
    wheelie_next_repeat_dose = Config.WHEELIE.milestones[#Config.WHEELIE.milestones].dose + Config.WHEELIE.repeat_dose_step

    aero_active = false
    aero_pitch_accum_deg = 0.0
    aero_roll_accum_deg = 0.0
    aero_yaw_accum_deg = 0.0
    aero_last_pitch = nil
    aero_last_roll = nil
    aero_last_yaw = nil
    aero_loop_cd = 0.0
    aero_barrel_cd = 0.0
    aero_vortex_cd = 0.0
    aero_dive_hold_s = 0.0
    aero_dive_cd = 0.0

    last_drift_activity_t = -999.0
    last_nm_t = -999.0
    last_wreck_t = -999.0
    combo_cd = {}
end

local function end_wheelie()
    wheelie_active = false
    wheelie_is_stoppie = false
    wheelie_grace_t = 0.0
    wheelie_dose = 0.0
    wheelie_score_live = 0
    wheelie_next_milestone = 1
    wheelie_next_repeat_dose = Config.WHEELIE.milestones[#Config.WHEELIE.milestones].dose + Config.WHEELIE.repeat_dose_step
end

local function reset_aerobatics()
    aero_active = false
    aero_pitch_accum_deg = 0.0
    aero_roll_accum_deg = 0.0
    aero_yaw_accum_deg = 0.0
    aero_last_pitch = nil
    aero_last_roll = nil
    aero_last_yaw = nil
    aero_dive_hold_s = 0.0
end

local function angle_to_deg(val: number): number
    -- Handle both radians and degrees defensively (GTA VI 1.0.2.1 returns radians)
    if math.abs(val) <= math.pi + 0.25 then
        return val * RAD_TO_DEG
    end
    return val
end

local function delta_angle_deg(cur: number, prev: number): number
    local d = cur - prev
    if math.abs(cur) <= math.pi + 0.25 and math.abs(prev) <= math.pi + 0.25 then
        if d > math.pi then d -= 2.0 * math.pi end
        if d < -math.pi then d += 2.0 * math.pi end
        return d * RAD_TO_DEG
    end
    if d > 180.0 then d -= 360.0 end
    if d < -180.0 then d += 360.0 end
    return d
end

local function end_drift()
    drift_active = false
    drift_grace_t = 0.0
    drift_elapsed_s = 0.0
    drift_dose = 0.0
    drift_score_live = 0
    drift_is_edrift = false
    drift_next_milestone = 1
    drift_next_repeat_dose = Config.DRIFT.milestones[#Config.DRIFT.milestones].dose + Config.DRIFT.repeat_dose_step
    drift_last_angle = 0.0
    drift_sign = 0
end

local function can_fire_combo(id: string, cd_s: number): boolean
    local last = combo_cd[id]
    if last ~= nil and (sim_time - last) < cd_s then
        return false
    end
    combo_cd[id] = sim_time
    return true
end

local function push_award(awards: { SkillAward }, skill_id: string, points: number, tier: number, is_stream: boolean?, value: number?)
    if points <= 0 then
        return
    end
    table.insert(awards, {
        skill_id = skill_id,
        points = math.floor(points),
        tier = clamp(math.floor(tier), 1, 4),
        is_stream = is_stream == true,
        value = value,
    })
end

local function check_upright(rot_x: number, rot_y: number): boolean
    -- Handle both radians and degrees defensively
    local ax = math.abs(rot_x)
    local ay = math.abs(rot_y)
    local max_rad = Config.AIR.upright_max_tilt_deg / RAD_TO_DEG
    if ax <= math.pi + 0.2 and ay <= math.pi + 0.2 then
        -- Values look like radians (typical GTA VI camera/Euler)
        -- If already clearly small degrees (< 3.3 deg), it's upright either way!
        return ax <= max_rad and ay <= max_rad
    end
    return ax <= Config.AIR.upright_max_tilt_deg and ay <= Config.AIR.upright_max_tilt_deg
end

function Skills.notify_chain_broken()
    end_drift()
    end_wheelie()
    reset_aerobatics()
    clean_hold_s = 0.0
    clean_next_tier = 1
    draft_hold_s = 0.0
    draft_tier_idx = 0
    speed_tier_hold = { 0.0, 0.0, 0.0, 0.0 }
    burnout_hold_s = 0.0
    overtake_streak = 0
    wreck_streak = 0
    nm_recent = {}
end

local function detect_drift(sample: any, dt: number, awards: { SkillAward }): (boolean, number, number, boolean)
    local cfg = Config.DRIFT
    local vx = sample.vx_local
    local vy = sample.vy_local
    local kmh = math.sqrt(vx * vx + vy * vy) * 3.6
    local beta = math.atan2(math.abs(vx), math.max(0.01, vy)) * RAD_TO_DEG
    local grounded = (not sample.in_air) and (sample.height_above_ground < 0.85 or sample.on_all_wheels)
    local moving_fwd = vy > cfg.min_vy_mps

    local meets_enter = grounded and moving_fwd and kmh >= cfg.enter_kmh and beta >= cfg.enter_angle_min and beta <= cfg.enter_angle_max
    local meets_hold = grounded and moving_fwd and kmh >= cfg.hold_kmh and beta >= cfg.hold_angle_min and beta <= cfg.hold_angle_max

    if not drift_active then
        if meets_enter then
            drift_active = true
            drift_grace_t = 0.0
            drift_elapsed_s = 0.0
            drift_dose = 0.0
            drift_score_live = 0
            drift_is_edrift = (sample.handbrake_on == true)
            drift_next_milestone = 1
            drift_next_repeat_dose = cfg.milestones[#cfg.milestones].dose + cfg.repeat_dose_step
            drift_sign = if vx >= 0 then 1 else -1
        else
            return false, 0.0, 0, false
        end
    end

    if meets_hold then
        drift_grace_t = 0.0
        drift_elapsed_s += dt
        -- Manji direction switch keeps drift alive smoothly
        if math.abs(vx) > 0.5 then
            drift_sign = if vx >= 0 then 1 else -1
        end
        -- E-Drift classification if handbrake is pulled during the first 0.4 s
        if not drift_is_edrift and drift_elapsed_s <= cfg.edrift_window_s and sample.handbrake_on == true then
            drift_is_edrift = true
        end

        local dose_rate = clamp(kmh / cfg.dose_speed_ref, cfg.dose_speed_min, cfg.dose_speed_max)
            * clamp((beta - cfg.dose_angle_offset) / cfg.dose_angle_ref, cfg.dose_angle_min, cfg.dose_angle_max)

        drift_dose += dose_rate * dt
        local stream_pts = math.floor(cfg.stream_rate * dose_rate * dt)
        local skill_id = if drift_is_edrift then "edrift" else "drift"
        if stream_pts > 0 then
            drift_score_live += stream_pts
            push_award(awards, skill_id, stream_pts, 1, true, drift_score_live)
        end

        -- Milestone popups: 0.55 (+200), 1.65 (+400), 3.30 (+750), 5.30 (+1250), repeatable every +4.0 dose
        local milestones = cfg.milestones
        while drift_next_milestone <= #milestones and drift_dose >= milestones[drift_next_milestone].dose do
            local m = milestones[drift_next_milestone]
            drift_score_live += m.points
            push_award(awards, skill_id, m.points, m.tier, false, drift_score_live)
            drift_next_milestone += 1
        end
        if drift_next_milestone > #milestones and drift_dose >= drift_next_repeat_dose then
            drift_score_live += cfg.repeat_points
            push_award(awards, skill_id, cfg.repeat_points, 4, false, drift_score_live)
            drift_next_repeat_dose += cfg.repeat_dose_step
        end

        drift_last_angle = beta
        last_drift_activity_t = sim_time
        return true, drift_last_angle, drift_score_live, drift_is_edrift
    else
        drift_grace_t += dt
        if drift_grace_t <= cfg.manji_grace_s and grounded and moving_fwd then
            -- Hold alive during manji transition flick
            last_drift_activity_t = sim_time
            return true, drift_last_angle, drift_score_live, drift_is_edrift
        end
        end_drift()
        return false, 0.0, 0, false
    end
end

local function detect_wreckage(sample: any, dt: number, awards: { SkillAward }): boolean
    wreck_cd = math.max(0.0, wreck_cd - dt)
    if not sample.collided then
        return false
    end

    local cfg = Config.WRECKAGE
    local is_object_hit = (sample.colliding_type == cfg.entity_type_object)
    local is_light_hit = (sample.kmh > cfg.min_kmh)
        and (sample.delta_v_xy < cfg.light_max_dv_mps)
        and (sample.body_hp_drop < cfg.light_max_hp_drop)

    if not (is_object_hit or is_light_hit) then
        return false
    end

    if wreck_cd > 0.0 then
        return true -- still counts as non-fatal wreckage this tick
    end

    if (sim_time - wreck_last_t) <= cfg.streak_window_s then
        wreck_streak = math.min(wreck_streak + 1, 4)
    else
        wreck_streak = 1
    end
    wreck_last_t = sim_time
    wreck_cd = cfg.cooldown_s
    last_wreck_t = sim_time

    local tier = wreck_streak
    push_award(awards, "wreckage", cfg.tier_points[tier], tier, false)

    -- Compound combo: Sideswipe (Drift + Wreckage)
    if (sim_time - last_drift_activity_t) <= Config.COMBOS.sideswipe_window_s then
        if can_fire_combo("sideswipe", Config.COMBOS.sideswipe_cd_s) then
            push_award(awards, "sideswipe", Config.COMBOS.sideswipe_points, 3, false)
        end
    end

    return true
end

local function detect_near_miss_and_overtake(sample: any, dt: number, awards: { SkillAward })
    local nearby = sample.nearby_vehicles
    if #nearby == 0 then
        return
    end

    local pfx, pfy = forward_from_heading(sample.heading_rad)
    local p_hl = sample.half_len
    local p_hw = sample.half_wid
    local nm_cfg = Config.NEAR_MISS
    local ot_cfg = Config.OVERTAKE

    -- Clean stale cooldowns / overtake tracks
    for h, until_t in nm_cooldowns do
        if sim_time >= until_t then
            nm_cooldowns[h] = nil
        end
    end
    for h, until_t in overtake_cooldowns do
        if sim_time >= until_t then
            overtake_cooldowns[h] = nil
        end
    end
    for h, tr in overtake_tracks do
        if (sim_time - tr.last_seen) > 3.5 then
            overtake_tracks[h] = nil
        end
    end

    -- Prune recent near misses
    local keep_nm = {}
    for _, ev in nm_recent do
        if (sim_time - ev.t) <= Config.COMBOS.daredevil_nm_window_s then
            table.insert(keep_nm, ev)
        end
    end
    nm_recent = keep_nm

    for _, other in nearby do
        local dx = other.x - sample.x
        local dy = other.y - sample.y
        local x_lat, y_fwd = world_to_local_vec(dx, dy, sample.heading_rad)

        local ofx, ofy = forward_from_heading(other.heading_rad)
        local dir_cos = pfx * ofx + pfy * ofy

        -- 1. Near Miss detection (bbox clearance in player-local frame)
        if not sample.collided and sample.kmh >= nm_cfg.player_min_kmh and nm_cooldowns[other.handle] == nil then
            local dx_gap = math.max(0.0, math.abs(x_lat) - (p_hw + other.half_wid))
            local dy_gap = math.max(0.0, math.abs(y_fwd) - (p_hl + other.half_len))
            local clearance = math.sqrt(dx_gap * dx_gap + dy_gap * dy_gap)

            local rvx = sample.vx_world - other.vx
            local rvy = sample.vy_world - other.vy
            local rel_kmh = math.sqrt(rvx * rvx + rvy * rvy) * 3.6

            if clearance < nm_cfg.clearance_max_m and rel_kmh >= nm_cfg.rel_min_kmh then
                nm_cooldowns[other.handle] = sim_time + nm_cfg.target_cooldown_s
                local oncoming = (dir_cos < nm_cfg.oncoming_cos_max)
                local tier = 1
                if clearance < 0.45 and rel_kmh >= 150.0 then
                    tier = 4
                elseif clearance < 0.85 and rel_kmh >= 115.0 then
                    tier = 3
                elseif clearance < 1.25 or oncoming then
                    tier = 2
                end
                local pts = nm_cfg.tier_points[tier] + (if oncoming then nm_cfg.oncoming_bonus_pts else 0)
                if oncoming and tier < 4 then
                    pts = math.min(pts, nm_cfg.tier_points[4])
                end
                push_award(awards, "nearmiss", pts, tier, false, clearance)

                local side = if x_lat >= 0 then 1 else -1
                table.insert(nm_recent, { t = sim_time, side = side })
                last_nm_t = sim_time

                -- Compound: Lucky Escape (Drift + Near Miss)
                if (sim_time - last_drift_activity_t) <= Config.COMBOS.lucky_escape_window_s then
                    if can_fire_combo("lucky_escape", Config.COMBOS.lucky_escape_cd_s) then
                        push_award(awards, "lucky_escape", Config.COMBOS.lucky_escape_points, 3, false)
                    end
                end

                -- Compound: Threading the Needle (2 opposite-side near misses within 1.5 s)
                if #nm_recent >= 2 then
                    local found_opp = false
                    for i = #nm_recent - 1, 1, -1 do
                        local prev = nm_recent[i]
                        if (sim_time - prev.t) <= Config.COMBOS.needle_window_s and prev.side ~= side then
                            found_opp = true
                            break
                        end
                    end
                    if found_opp and can_fire_combo("needle", Config.COMBOS.needle_cd_s) then
                        push_award(awards, "needle", Config.COMBOS.needle_points, 4, false)
                    end
                end

                -- Compound: Daredevil (3+ near misses in 4 s OR Near Miss right after Air)
                if (#nm_recent >= Config.COMBOS.daredevil_nm_count
                    or (sim_time - last_air_t) <= Config.COMBOS.daredevil_air_window_s) then
                    if can_fire_combo("daredevil", Config.COMBOS.daredevil_cd_s) then
                        push_award(awards, "daredevil", Config.COMBOS.daredevil_points, 4, false)
                    end
                end
            end
        end

        -- 2. Overtake detection (same direction moving vehicle passed from y_rel < -2 to > +2)
        local other_kmh = other.speed_mps * 3.6
        if not sample.collided
            and sample.kmh >= ot_cfg.min_player_kmh
            and other_kmh >= ot_cfg.min_target_kmh
            and dir_cos > ot_cfg.min_cos
            and math.abs(x_lat) < ot_cfg.max_lateral_m
            and overtake_cooldowns[other.handle] == nil then
            -- Relative position of OTHER in player's forward axis:
            -- Before passing, OTHER is ahead (y_fwd > +2). After passing, OTHER is behind (y_fwd < -2).
            -- Equivalently, player's y_rel relative to OTHER moves from < -2 to > +2!
            local player_y_rel = -y_fwd
            local tr = overtake_tracks[other.handle]
            if tr == nil then
                overtake_tracks[other.handle] = {
                    last_y_rel = player_y_rel,
                    last_seen = sim_time,
                    started_behind = (player_y_rel < ot_cfg.pass_back_m),
                }
            else
                tr.last_seen = sim_time
                if player_y_rel < ot_cfg.pass_back_m then
                    tr.started_behind = true
                end
                if tr.started_behind and player_y_rel > ot_cfg.pass_front_m then
                    overtake_cooldowns[other.handle] = sim_time + ot_cfg.target_cooldown_s
                    overtake_tracks[other.handle] = nil
                    if (sim_time - overtake_last_t) <= ot_cfg.streak_window_s then
                        overtake_streak = math.min(overtake_streak + 1, 4)
                    else
                        overtake_streak = 1
                    end
                    overtake_last_t = sim_time
                    push_award(awards, "overtake", ot_cfg.tier_points[overtake_streak], overtake_streak, false)
                else
                    tr.last_y_rel = player_y_rel
                end
            end
        end
    end
end

local function detect_air_and_barrel(sample: any, dt: number, awards: { SkillAward }): (boolean, number)
    -- Flying vehicles use aerobatics (looping/barrel/vortex/power_dive), not ground-jump Air awards
    if sample.is_plane == true or sample.is_heli == true then
        air_active = false
        air_time_s = 0.0
        air_peak_h = 0.0
        air_roll_accum_deg = 0.0
        air_pitch_accum_deg = 0.0
        air_yaw_accum_deg = 0.0
        last_roll_sample = nil
        last_pitch_sample = nil
        last_yaw_sample = nil
        return false, 0.0
    end
    local cfg = Config.AIR
    local airborne = sample.in_air and (sample.height_above_ground >= cfg.min_height_m)
    local landed = false
    local awarded_height = 0.0

    if airborne then
        if not air_active then
            air_active = true
            air_time_s = dt
            air_peak_h = sample.height_above_ground
            air_roll_accum_deg = 0.0
            air_pitch_accum_deg = 0.0
            air_yaw_accum_deg = 0.0
            last_roll_sample = sample.rot_y
            last_pitch_sample = sample.rot_x
            last_yaw_sample = sample.rot_z
        else
            air_time_s += dt
            if sample.height_above_ground > air_peak_h then
                air_peak_h = sample.height_above_ground
            end
            -- Integrate angular velocities (rad/s -> deg/s) with fallback to wrapped Euler deltas
            local roll_rate_deg = (sample.rot_vel_y or 0.0) * RAD_TO_DEG
            if math.abs(roll_rate_deg) > 1.0 then
                air_roll_accum_deg += roll_rate_deg * dt
            elseif last_roll_sample ~= nil then
                air_roll_accum_deg += delta_angle_deg(sample.rot_y or 0.0, last_roll_sample)
            end
            local pitch_rate_deg = (sample.rot_vel_x or 0.0) * RAD_TO_DEG
            if math.abs(pitch_rate_deg) > 1.0 then
                air_pitch_accum_deg += pitch_rate_deg * dt
            elseif last_pitch_sample ~= nil then
                air_pitch_accum_deg += delta_angle_deg(sample.rot_x or 0.0, last_pitch_sample)
            end
            local yaw_rate_deg = (sample.rot_vel_z or 0.0) * RAD_TO_DEG
            if math.abs(yaw_rate_deg) > 1.0 then
                air_yaw_accum_deg += yaw_rate_deg * dt
            elseif last_yaw_sample ~= nil then
                air_yaw_accum_deg += delta_angle_deg(sample.rot_z or 0.0, last_yaw_sample)
            end
            last_roll_sample = sample.rot_y
            last_pitch_sample = sample.rot_x
            last_yaw_sample = sample.rot_z
        end
    elseif air_active then
        landed = true
        local upright = check_upright(sample.rot_x, sample.rot_y)
        if upright and air_time_s >= cfg.min_air_s then
            awarded_height = air_peak_h
            local tier = 1
            for i = 4, 1, -1 do
                if air_time_s >= cfg.tier_air_s[i] then
                    tier = i
                    break
                end
            end
            push_award(awards, "air", cfg.tier_points[tier], tier, false, air_peak_h)

            if math.abs(air_roll_accum_deg) >= Config.BARREL_ROLL.min_deg then
                push_award(awards, "barrel", Config.BARREL_ROLL.points, 4, false, math.abs(air_roll_accum_deg))
            end

            -- 2-wheelers & ATVs (bikes/bicycles/quadbikes): Backflip, Frontflip, 360° Spin
            if sample.is_bike == true or sample.is_quad == true then
                local fcfg = Config.FLIPS
                if air_pitch_accum_deg >= fcfg.min_deg then
                    push_award(awards, "backflip", fcfg.backflip_points, 4, false, air_pitch_accum_deg)
                elseif air_pitch_accum_deg <= -fcfg.min_deg then
                    push_award(awards, "frontflip", fcfg.frontflip_points, 4, false, math.abs(air_pitch_accum_deg))
                end
                if math.abs(air_yaw_accum_deg) >= fcfg.min_deg then
                    push_award(awards, "spin360", fcfg.spin360_points, 3, false, math.abs(air_yaw_accum_deg))
                end
            end

            -- Compound: Kangaroo (2 Air landings within 6.0 s)
            if (sim_time - last_air_award_t) <= Config.COMBOS.kangaroo_window_s then
                if can_fire_combo("kangaroo", Config.COMBOS.kangaroo_cd_s) then
                    push_award(awards, "kangaroo", Config.COMBOS.kangaroo_points, 3, false)
                end
            end
            last_air_award_t = sim_time
            last_air_t = sim_time
        end

        air_active = false
        air_time_s = 0.0
        air_peak_h = 0.0
        air_roll_accum_deg = 0.0
        air_pitch_accum_deg = 0.0
        air_yaw_accum_deg = 0.0
        last_roll_sample = nil
        last_pitch_sample = nil
        last_yaw_sample = nil
    end

    return landed, awarded_height
end

local function detect_speed(sample: any, dt: number, awards: { SkillAward })
    local cfg = Config.SPEED
    speed_cd = math.max(0.0, speed_cd - dt)
    if sample.collided then
        speed_tier_hold = { 0.0, 0.0, 0.0, 0.0 }
        return
    end

    local ratio = sample.kmh / math.max(10.0, sample.est_max_speed_mps * 3.6)
    local best_ready = 0
    for tier = 1, 4 do
        local meets = (sample.kmh >= cfg.abs_kmh[tier]) or (ratio >= cfg.rel_max_pct[tier])
        if meets then
            speed_tier_hold[tier] += dt
            if speed_tier_hold[tier] >= cfg.sustain_s then
                best_ready = tier
            end
        else
            speed_tier_hold[tier] = 0.0
        end
    end

    if best_ready > 0 and speed_cd <= 0.0 then
        push_award(awards, "speed", cfg.tier_points[best_ready], best_ready, false, sample.kmh)
        speed_cd = cfg.cooldown_s
        for tier = 1, best_ready do
            speed_tier_hold[tier] = 0.0
        end
    end
end

local function detect_drafting(sample: any, dt: number, awards: { SkillAward })
    local cfg = Config.DRAFTING
    draft_cd = math.max(0.0, draft_cd - dt)

    local drafting_now = sample.is_slipstream == true
    if not drafting_now and sample.kmh >= cfg.min_kmh then
        local pfx, pfy = forward_from_heading(sample.heading_rad)
        for _, other in sample.nearby_vehicles do
            if other.speed_mps * 3.6 >= cfg.min_target_kmh then
                local dx = other.x - sample.x
                local dy = other.y - sample.y
                local x_lat, y_fwd = world_to_local_vec(dx, dy, sample.heading_rad)
                if y_fwd >= cfg.min_dist_m and y_fwd <= cfg.max_dist_m and math.abs(x_lat) < cfg.max_lateral_m then
                    local ofx, ofy = forward_from_heading(other.heading_rad)
                    local dir_cos = pfx * ofx + pfy * ofy
                    if dir_cos > cfg.min_cos then
                        drafting_now = true
                        break
                    end
                end
            end
        end
    end

    if drafting_now and sample.kmh >= cfg.min_kmh then
        draft_hold_s += dt
        if draft_hold_s >= cfg.sustain_s and draft_cd <= 0.0 then
            draft_tier_idx = math.min(draft_tier_idx + 1, 4)
            push_award(awards, "drafting", cfg.tier_points[draft_tier_idx], draft_tier_idx, false)
            draft_cd = cfg.cooldown_s
            draft_hold_s = 0.0
        end
    else
        draft_hold_s = math.max(0.0, draft_hold_s - dt * 2.0)
        if draft_hold_s == 0.0 then
            draft_tier_idx = 0
        end
    end
end

local function detect_clean_racing(sample: any, dt: number, awards: { SkillAward })
    local cfg = Config.CLEAN_RACING
    local on_pavement_recently = sample.time_since_pavement_ms < cfg.pavement_grace_ms
    if sample.is_on_road and sample.kmh >= cfg.min_kmh and not sample.collided and not on_pavement_recently then
        clean_hold_s += dt
        while clean_next_tier <= 4 and clean_hold_s >= cfg.tier_s[clean_next_tier] do
            push_award(awards, "clean", cfg.tier_points[clean_next_tier], clean_next_tier, false, clean_hold_s)
            clean_next_tier += 1
        end
    elseif sample.collided or on_pavement_recently or not sample.is_on_road then
        clean_hold_s = 0.0
        clean_next_tier = 1
    end
end

local function detect_burnout(sample: any, dt: number, awards: { SkillAward })
    local cfg = Config.BURNOUT
    burnout_cd = math.max(0.0, burnout_cd - dt)
    if sample.in_burnout and not sample.in_air then
        burnout_hold_s += dt
        if burnout_hold_s >= cfg.sustain_s and burnout_cd <= 0.0 then
            push_award(awards, "burnout", cfg.points, 2, false)
            burnout_cd = cfg.cooldown_s
            burnout_hold_s = 0.0
        end
    else
        burnout_hold_s = 0.0
    end
end

-- Wheelies (rear wheel, pitch > 0) & Stoppies (front wheel, pitch < 0) on 2-wheelers & ATVs
local function detect_wheelie(sample: any, dt: number, awards: { SkillAward })
    if not (sample.is_bike == true or sample.is_quad == true) then
        if wheelie_active then
            end_wheelie()
        end
        return
    end
    local cfg = Config.WHEELIE
    local pitch_deg = angle_to_deg(sample.rot_x or 0.0)
    local abs_pitch = math.abs(pitch_deg)
    local is_front = pitch_deg < 0.0
    local grounded = (not sample.in_air) and ((sample.height_above_ground or 0.0) < cfg.max_ground_h)
    local moving_fwd = ((sample.kmh or 0.0) >= cfg.min_kmh) and ((sample.vy_local or 0.0) > cfg.min_vy_mps)
    local wheel_lifted = (sample.on_all_wheels == false) or (abs_pitch >= 22.0)

    local meets_enter = grounded and moving_fwd and wheel_lifted
        and abs_pitch >= cfg.enter_pitch_deg and abs_pitch <= cfg.max_pitch_deg
    local meets_hold = grounded and moving_fwd and wheel_lifted
        and abs_pitch >= cfg.hold_pitch_deg and abs_pitch <= cfg.max_pitch_deg

    if not wheelie_active then
        if meets_enter then
            wheelie_active = true
            wheelie_is_stoppie = is_front
            wheelie_grace_t = 0.0
            wheelie_dose = 0.0
            wheelie_score_live = 0
            wheelie_next_milestone = 1
            wheelie_next_repeat_dose = cfg.milestones[#cfg.milestones].dose + cfg.repeat_dose_step
        else
            return
        end
    elseif meets_hold and (is_front ~= wheelie_is_stoppie) and abs_pitch >= cfg.enter_pitch_deg then
        -- Clean transition between wheelie and stoppie starts the new stunt cleanly
        wheelie_is_stoppie = is_front
        wheelie_grace_t = 0.0
        wheelie_dose = 0.0
        wheelie_score_live = 0
        wheelie_next_milestone = 1
        wheelie_next_repeat_dose = cfg.milestones[#cfg.milestones].dose + cfg.repeat_dose_step
    end

    if meets_hold then
        wheelie_grace_t = 0.0
        local skill_id = if wheelie_is_stoppie then "stoppie" else "wheelie"
        local dose_rate = clamp((sample.kmh or 0.0) / cfg.dose_speed_ref, cfg.dose_speed_min, cfg.dose_speed_max)
            * clamp((abs_pitch - cfg.dose_pitch_offset) / cfg.dose_pitch_ref, cfg.dose_pitch_min, cfg.dose_pitch_max)
        wheelie_dose += dose_rate * dt
        local stream_pts = math.floor(cfg.stream_rate * dose_rate * dt)
        if stream_pts > 0 then
            wheelie_score_live += stream_pts
            push_award(awards, skill_id, stream_pts, 1, true, wheelie_score_live)
        end
        local milestones = cfg.milestones
        while wheelie_next_milestone <= #milestones and wheelie_dose >= milestones[wheelie_next_milestone].dose do
            local m = milestones[wheelie_next_milestone]
            wheelie_score_live += m.points
            push_award(awards, skill_id, m.points, m.tier, false, wheelie_score_live)
            wheelie_next_milestone += 1
        end
        if wheelie_next_milestone > #milestones and wheelie_dose >= wheelie_next_repeat_dose then
            wheelie_score_live += cfg.repeat_points
            push_award(awards, skill_id, cfg.repeat_points, 4, false, wheelie_score_live)
            wheelie_next_repeat_dose += cfg.repeat_dose_step
        end
    else
        wheelie_grace_t += dt
        if wheelie_grace_t > cfg.grace_s or not grounded or not moving_fwd then
            end_wheelie()
        end
    end
end

-- Aerobatics (Looping, Barrel Roll, Vortex & Power Dive) for flying vehicles (planes & helicopters)
local function detect_aerobatics(sample: any, dt: number, awards: { SkillAward })
    aero_loop_cd = math.max(0.0, aero_loop_cd - dt)
    aero_barrel_cd = math.max(0.0, aero_barrel_cd - dt)
    aero_vortex_cd = math.max(0.0, aero_vortex_cd - dt)
    aero_dive_cd = math.max(0.0, aero_dive_cd - dt)

    local is_plane = sample.is_plane == true
    local is_heli = sample.is_heli == true
    if not (is_plane or is_heli) then
        if aero_active then
            reset_aerobatics()
        end
        return
    end

    local cfg = Config.AEROBATICS
    local min_kmh = if is_plane then cfg.plane_min_kmh else cfg.heli_min_kmh
    local flying = (sample.in_air == true)
        and ((sample.height_above_ground or 0.0) >= cfg.min_height_m)
        and ((sample.kmh or 0.0) >= min_kmh)

    if not flying then
        if aero_active then
            reset_aerobatics()
        end
        return
    end

    local rx = sample.rot_x or 0.0
    local ry = sample.rot_y or 0.0
    local rz = sample.rot_z or 0.0
    local rvx_deg = (sample.rot_vel_x or 0.0) * RAD_TO_DEG
    local rvy_deg = (sample.rot_vel_y or 0.0) * RAD_TO_DEG
    local rvz_deg = (sample.rot_vel_z or 0.0) * RAD_TO_DEG

    if not aero_active then
        aero_active = true
        aero_pitch_accum_deg = 0.0
        aero_roll_accum_deg = 0.0
        aero_yaw_accum_deg = 0.0
        aero_last_pitch = rx
        aero_last_roll = ry
        aero_last_yaw = rz
        return
    end

    local dp = if math.abs(rvx_deg) > 1.0 then (rvx_deg * dt) elseif aero_last_pitch ~= nil then delta_angle_deg(rx, aero_last_pitch) else 0.0
    local dr = if math.abs(rvy_deg) > 1.0 then (rvy_deg * dt) elseif aero_last_roll ~= nil then delta_angle_deg(ry, aero_last_roll) else 0.0
    local dy = if math.abs(rvz_deg) > 1.0 then (rvz_deg * dt) elseif aero_last_yaw ~= nil then delta_angle_deg(rz, aero_last_yaw) else 0.0

    aero_last_pitch = rx
    aero_last_roll = ry
    aero_last_yaw = rz

    aero_pitch_accum_deg += dp
    aero_roll_accum_deg += dr
    aero_yaw_accum_deg += dy

    -- Looping: full pitch loop (>= 320 deg)
    if aero_loop_cd <= 0.0 and math.abs(aero_pitch_accum_deg) >= cfg.loop_min_deg then
        push_award(awards, "looping", cfg.loop_points, 4, false, math.abs(aero_pitch_accum_deg))
        aero_pitch_accum_deg = 0.0
        aero_loop_cd = cfg.loop_cd_s
    end

    -- Vortex: plane corkscrew (roll + yaw) or helicopter tornado spin (rapid yaw)
    local vortex_hit = false
    if aero_vortex_cd <= 0.0 then
        if is_plane then
            local cork_rate = math.abs(rvy_deg) >= cfg.vortex_plane_roll_rate and math.abs(rvz_deg) >= cfg.vortex_plane_yaw_rate
            if cork_rate and math.abs(aero_roll_accum_deg) >= cfg.vortex_plane_roll_deg and math.abs(aero_yaw_accum_deg) >= cfg.vortex_plane_yaw_deg then
                vortex_hit = true
            end
        elseif is_heli then
            if math.abs(rvz_deg) >= cfg.vortex_heli_yaw_rate and math.abs(aero_yaw_accum_deg) >= cfg.vortex_heli_yaw_deg then
                vortex_hit = true
            end
        end
    end
    if vortex_hit then
        push_award(awards, "vortex", cfg.vortex_points, 4, false, math.abs(aero_yaw_accum_deg))
        aero_roll_accum_deg = 0.0
        aero_yaw_accum_deg = 0.0
        aero_vortex_cd = cfg.vortex_cd_s
    elseif aero_barrel_cd <= 0.0 and math.abs(aero_roll_accum_deg) >= cfg.barrel_min_deg then
        -- Aerial Barrel Roll: full roll (>= 310 deg) in flight
        push_award(awards, "barrel", cfg.barrel_points, 4, false, math.abs(aero_roll_accum_deg))
        aero_roll_accum_deg = 0.0
        aero_barrel_cd = cfg.barrel_cd_s
    end

    -- Gentle decay when flying straight so partial drift doesn't trigger accidentally later
    if math.abs(rvx_deg) < 12.0 then
        aero_pitch_accum_deg *= math.max(0.0, 1.0 - dt * 1.5)
    end
    if math.abs(rvy_deg) < 15.0 and math.abs(rvz_deg) < 15.0 then
        aero_roll_accum_deg *= math.max(0.0, 1.0 - dt * 1.5)
        aero_yaw_accum_deg *= math.max(0.0, 1.0 - dt * 1.5)
    end

    -- Power Dive: fast steep nose-down aerobatic dive toward the ground
    local pitch_deg = angle_to_deg(rx)
    local vz = sample.vz_world or 0.0
    local h_m = sample.height_above_ground or 0.0
    local kmh = sample.kmh or 0.0
    local is_diving = false
    if h_m >= cfg.dive_min_height_m then
        if is_plane then
            is_diving = (kmh >= cfg.dive_plane_min_kmh)
                and (pitch_deg <= cfg.dive_plane_pitch_deg or vz <= cfg.dive_plane_vz_mps)
        elseif is_heli then
            is_diving = (kmh >= cfg.dive_heli_min_kmh)
                and (pitch_deg <= cfg.dive_heli_pitch_deg or vz <= cfg.dive_heli_vz_mps)
        end
    end
    if is_diving then
        aero_dive_hold_s += dt
        if aero_dive_hold_s >= cfg.dive_sustain_s and aero_dive_cd <= 0.0 then
            push_award(awards, "power_dive", cfg.dive_points, 3, false, math.abs(vz))
            aero_dive_cd = cfg.dive_cd_s
            aero_dive_hold_s = 0.0
        end
    else
        aero_dive_hold_s = math.max(0.0, aero_dive_hold_s - dt * 2.0)
    end
end

function Skills.step(sample: any, dt: number): SkillOutput
    local out: SkillOutput = {
        awards = {},
        drift_active = false,
        drift_angle_deg = 0.0,
        drift_score_live = 0,
        is_edrift = false,
        just_landed = false,
        wreckage_this_tick = false,
        max_kmh_seen = 0.0,
        jump_height_m = 0.0,
    }

    if not sample.in_vehicle or sample.vehicle_switched then
        if sample.vehicle_switched then
            end_drift()
            end_wheelie()
            reset_aerobatics()
            air_active = false
            air_time_s = 0.0
            air_peak_h = 0.0
            air_roll_accum_deg = 0.0
            air_pitch_accum_deg = 0.0
            air_yaw_accum_deg = 0.0
            last_roll_sample = nil
            last_pitch_sample = nil
            last_yaw_sample = nil
            clean_hold_s = 0.0
            clean_next_tier = 1
            speed_tier_hold = { 0.0, 0.0, 0.0, 0.0 }
            draft_hold_s = 0.0
            draft_tier_idx = 0
            burnout_hold_s = 0.0
        end
        if not sample.in_vehicle then
            return out
        end
    end

    local safe_dt = clamp(dt, 0.0, 0.25)
    sim_time += safe_dt
    out.max_kmh_seen = sample.kmh

    out.drift_active, out.drift_angle_deg, out.drift_score_live, out.is_edrift = detect_drift(sample, safe_dt, out.awards)
    out.wreckage_this_tick = detect_wreckage(sample, safe_dt, out.awards)
    detect_near_miss_and_overtake(sample, safe_dt, out.awards)
    out.just_landed, out.jump_height_m = detect_air_and_barrel(sample, safe_dt, out.awards)
    detect_speed(sample, safe_dt, out.awards)
    detect_drafting(sample, safe_dt, out.awards)
    detect_clean_racing(sample, safe_dt, out.awards)
    detect_burnout(sample, safe_dt, out.awards)
    detect_wheelie(sample, safe_dt, out.awards)
    detect_aerobatics(sample, safe_dt, out.awards)

    return out
end

return Skills
