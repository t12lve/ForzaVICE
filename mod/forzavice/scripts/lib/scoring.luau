--!strict
-- ForzaVICE Core Scoring, Perks, Dynamic Leaderboard & State Machine (`scripts/lib/scoring.luau`)
-- Exports `Engine` matching the shared contract with HUD, Juice, and Phone App.
-- Pure scoring only: ZERO GTA money calls, ZERO .sav touches. Persisted via vise.storage.

local function req_mod(name: string): any
    local ok, mod = pcall(require, "@/" .. name)
    if ok then
        return mod
    end
    return require("forzavice/" .. name)
end

local Config = req_mod("config")
local Words = req_mod("words")
local Telemetry = req_mod("telemetry")
local Skills = req_mod("skills")

local Engine = {}

export type Toast = {
    id: number,
    skill_id: string,
    icon: string,
    label: string,
    points: number,
    tier: number,
    age_s: number,
    duration_s: number,
    badge_text: string?,
}

export type Banner = {
    kind: string, -- "bank" | "record" | "break" | "rival" | "skillsong" | "toggle" | "shield"
    title: string,
    subtitle: string,
    points: number,
    age_s: number,
    duration_s: number,
}

export type PerkView = {
    id: string,
    name: string,
    desc: string,
    unlock_pts: number,
    unlock_chain: number,
    req_banked: number,
    req_chain: number,
    unlocked: boolean,
    enabled: boolean,
}

export type LeaderboardEntry = {
    rank: number,
    name: string,
    tag: string,
    best_chain: number,
    total_score: number,
    score: number,
    specialty: string,
    is_player: boolean,
    is_vip: boolean,
    min_chapter: number,
}

export type JuiceEvent = {
    kind: string,
    tier: number,
    strength: number,
}

-- Persisted state
local state = {
    enabled = Config.DEFAULTS.enabled,
    lang = Config.DEFAULTS.lang,
    sfx_vol = Config.DEFAULTS.sfx_vol,
    subtle_sfx = Config.DEFAULTS.subtle_sfx,
    sfx_v2 = true,
    rumble = Config.DEFAULTS.rumble,
    toggle_key = Config.DEFAULTS.toggle_key,
    total_banked = 0,
    best_chain = 0,
    best_drift = 0,
    best_jump_m = 0.0,
    max_kmh = 0.0,
    skills_count = {} :: { [string]: number },
    perks_unlocked = {} :: { [string]: boolean },
    perks_enabled = {} :: { [string]: boolean },
    npc_pilots = {} :: { { id: string, name: string, tag: string, min_chapter: number, is_vip: boolean, best_chain: number, total_score: number, specialty: string, max_total: number } },
}

-- Live chain state
local initialized = false
local chain_active = false
local base_score = 0
local display_score = 0.0
local multiplier = 1
local grace_left_s = 0.0
local grace_max_s = Config.CHAIN.grace_base_s
local distinct_skills: { [string]: boolean } = {}
local distinct_count = 0
local shield_used_this_chain = false
local stop_hold_s = 0.0
local landing_grace_t = 0.0
local drift_tick_accum = 0.0
local drift_active = false
local drift_angle_deg = 0.0
local drift_score_live = 0
local is_edrift = false

-- Skill Song state
local skill_song_active = false
local skill_song_left_s = 0.0
local skill_song_cd_s = 0.0
local radio_check_cd_s = 0.0

-- UI transient state
local toasts: { Toast } = {}
local next_toast_id = 1
local banner: Banner? = nil
local juice_queue: { JuiceEvent } = {}
local ui_sfx_queue: { string } = {}

-- Dynamic leaderboard & story chapter state (strictly read-only!)
local story_chapter = 1
local chapter_override = false
local sim_accum_s = 0.0
local last_player_rank = 16
local dirty_save = false
local dirty_board = true
local dirty_perks = true
local cached_board: { LeaderboardEntry } = {}
local cached_perks: { PerkView } = {}
local save_accum_s = 0.0
local last_in_vehicle = false
local last_screen_faded = false
local last_veh_name = ""
local last_speed_kmh = 0.0
local last_clock_str = "16:30"
local last_ped_phone_active = false
local last_phone_state = -1
local last_cam = { x = 0.0, y = 0.0, z = 0.0, heading = 0.0 }
local rng_state = 133742

-- Deterministic lightweight PRNG (avoids global math.random pollution)
local function rand01(): number
    rng_state = (rng_state * 1103515245 + 12345) % 2147483648
    return rng_state / 2147483648
end

local function clamp(v: number, lo: number, hi: number): number
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function find_toggle_key_idx(key: string): number
    local list = Config.TOGGLE_KEYS
    for i, k in list do
        if k == key then
            return i
        end
    end
    return 0
end

local function find_lang_idx(code: string): number
    for i, l in Config.LANGS do
        if l.code == code then
            return i
        end
    end
    return 0
end

local function find_sfx_vol_idx(vol: number): number
    local best_i = 1
    local best_d = 999.0
    for i, s in Config.SFX_VOL_STEPS do
        local d = math.abs(vol - s)
        if d < best_d then
            best_d = d
            best_i = i
        end
    end
    return best_i
end

local function has_storage(): boolean
    return type(vise) == "table" and type(vise.storage) == "table"
        and type(vise.storage.get) == "function"
        and type(vise.storage.set) == "function"
end

local function init_npcs()
    state.npc_pilots = {}
    for _, seed in Config.LEADERBOARD.npc_seed_pilots do
        table.insert(state.npc_pilots, {
            id = seed.id,
            name = seed.name,
            tag = seed.tag,
            min_chapter = seed.min_chapter or 0,
            is_vip = seed.is_vip == true,
            best_chain = seed.best_chain,
            total_score = seed.total_score,
            specialty = seed.specialty,
            max_total = seed.max_total,
        })
    end
end

local function save_state(force: boolean?)
    if not has_storage() then
        return
    end
    if not force and not dirty_save then
        return
    end
    local npc_save = {}
    for _, p in state.npc_pilots do
        table.insert(npc_save, {
            id = p.id,
            best_chain = p.best_chain,
            total_score = p.total_score,
        })
    end
    local ok = pcall(vise.storage.set, Config.STORAGE_KEY, {
        enabled = state.enabled,
        lang = state.lang,
        sfx_vol = state.sfx_vol,
        subtle_sfx = state.subtle_sfx,
        sfx_v2 = true,
        rumble = state.rumble,
        toggle_key = state.toggle_key,
        total_banked = state.total_banked,
        best_chain = state.best_chain,
        best_drift = state.best_drift,
        best_jump_m = state.best_jump_m,
        max_kmh = state.max_kmh,
        skills_count = state.skills_count,
        perks_unlocked = state.perks_unlocked,
        perks_enabled = state.perks_enabled,
        npcs = npc_save,
    })
    if ok then
        dirty_save = false
    end
end

local function load_state()
    state.enabled = Config.DEFAULTS.enabled
    state.lang = Config.DEFAULTS.lang
    state.sfx_vol = Config.DEFAULTS.sfx_vol
    state.subtle_sfx = Config.DEFAULTS.subtle_sfx
    state.sfx_v2 = true
    state.rumble = Config.DEFAULTS.rumble
    state.toggle_key = Config.DEFAULTS.toggle_key
    state.total_banked = 0
    state.best_chain = 0
    state.best_drift = 0
    state.best_jump_m = 0.0
    state.max_kmh = 0.0
    state.skills_count = {}
    state.perks_unlocked = {}
    state.perks_enabled = {}
    init_npcs()

    if not has_storage() then
        return
    end
    local ok, raw = pcall(vise.storage.get, Config.STORAGE_KEY)
    if not ok or type(raw) ~= "table" then
        return
    end
    if type(raw.enabled) == "boolean" then state.enabled = raw.enabled end
    if type(raw.lang) == "string" and find_lang_idx(raw.lang) > 0 then state.lang = raw.lang end
    if raw.sfx_v2 == true then
        if type(raw.sfx_vol) == "number" then state.sfx_vol = clamp(raw.sfx_vol, 0.0, 1.0) end
        if type(raw.subtle_sfx) == "boolean" then state.subtle_sfx = raw.subtle_sfx end
    else
        -- One-time sfx_v2 migration: lower legacy loud volume to balanced 16% Lumina default
        state.sfx_vol = Config.DEFAULTS.sfx_vol
        state.subtle_sfx = Config.DEFAULTS.subtle_sfx
        state.sfx_v2 = true
        dirty_save = true
    end
    if type(raw.rumble) == "boolean" then state.rumble = raw.rumble end
    if type(raw.toggle_key) == "string" and find_toggle_key_idx(raw.toggle_key) > 0 then
        state.toggle_key = raw.toggle_key
    end
    if type(raw.total_banked) == "number" then state.total_banked = math.max(0, math.floor(raw.total_banked)) end
    if type(raw.best_chain) == "number" then state.best_chain = math.max(0, math.floor(raw.best_chain)) end
    if type(raw.best_drift) == "number" then state.best_drift = math.max(0, math.floor(raw.best_drift)) end
    if type(raw.best_jump_m) == "number" then state.best_jump_m = math.max(0.0, raw.best_jump_m) end
    if type(raw.max_kmh) == "number" then state.max_kmh = math.max(0.0, raw.max_kmh) end
    if type(raw.skills_count) == "table" then
        for k, v in raw.skills_count do
            if type(k) == "string" and type(v) == "number" then
                state.skills_count[k] = math.max(0, math.floor(v))
            end
        end
    end
    if type(raw.perks_unlocked) == "table" then
        for k, v in raw.perks_unlocked do
            if type(k) == "string" then
                state.perks_unlocked[k] = (v == true)
            end
        end
    end
    if type(raw.perks_enabled) == "table" then
        for k, v in raw.perks_enabled do
            if type(k) == "string" then
                state.perks_enabled[k] = (v == true)
            end
        end
    end
    if type(raw.npcs) == "table" then
        local by_id = {}
        for _, row in raw.npcs do
            if type(row) == "table" and type(row.id) == "string" then
                by_id[row.id] = row
            end
        end
        for _, p in state.npc_pilots do
            local saved_p = by_id[p.id]
            if saved_p ~= nil then
                if type(saved_p.best_chain) == "number" then
                    p.best_chain = math.max(p.best_chain, math.floor(saved_p.best_chain))
                end
                if type(saved_p.total_score) == "number" then
                    p.total_score = math.clamp(math.floor(saved_p.total_score), 0, p.max_total)
                end
            end
        end
    end
end

local function perk_active(id: string): boolean
    return state.perks_unlocked[id] == true and state.perks_enabled[id] ~= false
end

local function check_perk_unlocks(): { string }
    local newly = {}
    for _, def in Config.PERKS do
        if not state.perks_unlocked[def.id] then
            -- Strict AND gate: BOTH total_banked AND best_chain required
            local by_pts = state.total_banked >= def.unlock_pts
            local by_chain = state.best_chain >= def.unlock_chain
            if by_pts and by_chain then
                state.perks_unlocked[def.id] = true
                state.perks_enabled[def.id] = true
                dirty_save = true
                dirty_perks = true
                table.insert(newly, def.id)
            end
        end
    end
    return newly
end

local function base_max_multiplier(): number
    return if perk_active("surcharge_x6") then Config.CHAIN.surcharge_max_mult else Config.CHAIN.base_max_mult
end

local function effective_max_multiplier(): number
    local m = base_max_multiplier()
    return if skill_song_active then m * 2 else m
end

local function compute_grace_s(): number
    return if perk_active("sang_froid") then Config.CHAIN.grace_sang_froid_s else Config.CHAIN.grace_base_s
end

local function compute_multiplier(score: number): number
    local max_base = base_max_multiplier()
    local thresholds = Config.CHAIN.mult_thresholds
    local m = 1
    for i = 2, max_base do
        if score >= (thresholds[i] or 999999999) then
            m = i
        else
            break
        end
    end
    return if skill_song_active then m * 2 else m
end

local function push_juice(kind: string, tier: number?, strength: number?)
    table.insert(juice_queue, {
        kind = kind,
        tier = tier or 1,
        strength = clamp(strength or 1.0, 0.0, 1.5),
    })
end

local function show_banner(kind: string, title: string, subtitle: string, points: number, duration_s: number)
    banner = {
        kind = kind,
        title = title,
        subtitle = subtitle,
        points = math.floor(points),
        age_s = 0.0,
        duration_s = duration_s,
    }
end

local function push_toast(skill_id: string, points: number, tier: number, badge_text: string?)
    local label = Words.skill_label(state.lang, skill_id, tier)
    -- Merge identical skill_id if still very fresh (< 0.45 s) to keep stack readable
    if badge_text == nil then
        for _, existing in toasts do
            if existing.skill_id == skill_id and existing.tier == tier and existing.badge_text == nil and existing.age_s < 0.45 then
                existing.points += points
                existing.age_s = 0.0
                return
            end
        end
    end
    local entry: Toast = {
        id = next_toast_id,
        skill_id = skill_id,
        icon = Words.icon_for(skill_id),
        label = label,
        points = math.floor(points),
        tier = clamp(tier, 1, 4),
        age_s = 0.0,
        duration_s = Config.CHAIN.toast_duration_s,
        badge_text = badge_text,
    }
    next_toast_id += 1
    table.insert(toasts, 1, entry)
    while #toasts > Config.CHAIN.max_toasts do
        table.remove(toasts)
    end
end

local function build_leaderboard(): ({ LeaderboardEntry }, number)
    local list: { LeaderboardEntry } = {}
    for _, p in state.npc_pilots do
        -- Spoiler-free chapter gate: VIPs (min_chapter=0) always visible; campaign chars gated by story_chapter
        if p.min_chapter <= story_chapter then
            table.insert(list, {
                rank = 0,
                name = p.name,
                tag = p.tag,
                best_chain = p.best_chain,
                total_score = p.total_score,
                score = p.total_score,
                specialty = p.specialty,
                is_player = false,
                is_vip = p.is_vip,
                min_chapter = p.min_chapter,
            })
        end
    end
    table.insert(list, {
        rank = 0,
        name = Words.get(state.lang, "player_name"),
        tag = Words.get(state.lang, "player_tag"),
        best_chain = state.best_chain,
        total_score = state.total_banked,
        score = state.total_banked,
        specialty = "all",
        is_player = true,
        is_vip = false,
        min_chapter = 0,
    })
    table.sort(list, function(a, b)
        if a.total_score ~= b.total_score then
            return a.total_score > b.total_score
        end
        if a.best_chain ~= b.best_chain then
            return a.best_chain > b.best_chain
        end
        return a.name < b.name
    end)
    local p_rank = #list
    for i, entry in list do
        entry.rank = i
        if entry.is_player then
            p_rank = i
        end
    end
    return list, p_rank
end

local function build_perks_view(): { PerkView }
    local out: { PerkView } = {}
    for _, def in Config.PERKS do
        local name, desc = Words.perk_text(state.lang, def.id)
        local unlocked = state.perks_unlocked[def.id] == true
        local enabled = unlocked and (state.perks_enabled[def.id] ~= false)
        table.insert(out, {
            id = def.id,
            name = name,
            desc = desc,
            unlock_pts = def.unlock_pts,
            unlock_chain = def.unlock_chain,
            req_banked = def.unlock_pts,
            req_chain = def.unlock_chain,
            unlocked = unlocked,
            enabled = enabled,
        })
    end
    return out
end

local function clear_chain_state()
    chain_active = false
    base_score = 0
    display_score = 0.0
    multiplier = 1
    grace_left_s = 0.0
    grace_max_s = compute_grace_s()
    distinct_skills = {}
    distinct_count = 0
    shield_used_this_chain = false
    stop_hold_s = 0.0
    drift_active = false
    drift_angle_deg = 0.0
    drift_score_live = 0
    is_edrift = false
    Skills.notify_chain_broken()
end

local function add_skill_award(skill_id: string, raw_points: number, tier: number, is_stream: boolean, value: number?)
    if raw_points <= 0 then
        return
    end
    local pts = raw_points

    -- Perk: Maître de Glisse (+20% on Drift / E-Drift / Near Miss)
    if perk_active("maitre_glisse") and (skill_id == "drift" or skill_id == "edrift" or skill_id == "nearmiss") then
        pts = math.floor(pts * 1.20 + 0.5)
    end
    -- Perk: Légende de Vice (+25% on all Ultimate skills)
    if perk_active("legende_vice") and tier >= 4 then
        pts = math.floor(pts * 1.25 + 0.5)
    end

    if not chain_active then
        chain_active = true
        base_score = 0
        display_score = 0.0
        multiplier = if skill_song_active then 2 else 1
        distinct_skills = {}
        distinct_count = 0
        shield_used_this_chain = false
    end

    local prev_mult = multiplier
    base_score += pts
    grace_max_s = compute_grace_s()
    grace_left_s = grace_max_s
    stop_hold_s = 0.0

    if not is_stream then
        if not distinct_skills[skill_id] then
            distinct_skills[skill_id] = true
            distinct_count += 1
        end
        state.skills_count[skill_id] = (state.skills_count[skill_id] or 0) + 1
        dirty_save = true
        if skill_id == "air" and type(value) == "number" and value > state.best_jump_m then
            state.best_jump_m = value
        end
        push_toast(skill_id, pts, tier)
        if skill_id == "nearmiss" then
            push_juice("nearmiss", tier, 0.7 + tier * 0.15)
        else
            push_juice("skill", tier, 0.65 + tier * 0.15)
        end
    end

    if (skill_id == "drift" or skill_id == "edrift") and type(value) == "number" and value > state.best_drift then
        state.best_drift = math.floor(value)
        dirty_save = true
    end

    multiplier = compute_multiplier(base_score)
    if multiplier > prev_mult then
        push_juice("mult_up", math.min(multiplier, 4), 1.0)
    end
end

local function bank_chain()
    if not chain_active then
        return
    end
    local variety_bonus = math.max(0, distinct_count - 1) * Config.CHAIN.variety_bonus_per_kind
    local total = math.floor((base_score + variety_bonus) * multiplier)
    clear_chain_state()
    if total < Config.CHAIN.min_chain_to_bank then
        return
    end

    local old_board, old_rank = build_leaderboard()
    local prev_best = state.best_chain

    state.total_banked += total
    local is_record = total > prev_best
    if is_record then
        state.best_chain = total
    end
    dirty_save = true
    dirty_board = true

    check_perk_unlocks()

    local new_board, new_rank = build_leaderboard()
    local overtaken_rival: string? = nil
    if new_rank < old_rank and new_rank < #new_board then
        local passed_entry = new_board[new_rank + 1]
        if passed_entry ~= nil and not passed_entry.is_player then
            overtaken_rival = passed_entry.name
        end
    end
    last_player_rank = new_rank

    if is_record and prev_best > 0 then
        show_banner("record", Words.get(state.lang, "record_title"), Words.get(state.lang, "skill_chain"), total, Config.CHAIN.banner_record_s)
        push_juice("record", 4, 1.2)
    elseif overtaken_rival ~= nil then
        show_banner("rival", Words.get(state.lang, "rival_title"), overtaken_rival, total, Config.CHAIN.banner_rival_s)
        push_juice("bank", 3, 1.1)
    else
        local sub = if variety_bonus > 0 then Words.get(state.lang, "variety_sub") else Words.get(state.lang, "skill_chain")
        show_banner("bank", Words.get(state.lang, "bank_title"), sub, total, Config.CHAIN.banner_bank_s)
        push_juice("bank", 3, 1.0)
    end
    save_state(true)
end

local function handle_fatal_crash()
    if not chain_active then
        return
    end
    -- Perk: 2e Chance absorbs 1 fatal crash per chain (clean skill toast, no giant banner)
    if perk_active("seconde_chance") and not shield_used_this_chain then
        shield_used_this_chain = true
        grace_max_s = compute_grace_s()
        grace_left_s = grace_max_s
        push_toast("second_chance", 0, 4, Words.get(state.lang, "saved_badge"))
        push_juice("shield_save", 4, 1.15)
        return
    end

    local lost_total = math.floor(base_score * multiplier)
    clear_chain_state()
    toasts = {}
    show_banner("break", Words.get(state.lang, "break_title"), Words.get(state.lang, "break_sub"), lost_total, Config.CHAIN.banner_break_s)
    push_juice("break", 4, 1.1)
end

local function simulate_npcs()
    local cfg = Config.LEADERBOARD
    for _, p in state.npc_pilots do
        if p.min_chapter <= story_chapter and p.total_score < p.max_total then
            local gain = math.floor(cfg.min_growth_pts + rand01() * (cfg.max_growth_pts - cfg.min_growth_pts))
            p.total_score = math.min(p.max_total, p.total_score + gain)
            local maybe_chain = math.floor(gain * (2.5 + rand01() * 3.0))
            if maybe_chain > p.best_chain and rand01() > 0.72 then
                p.best_chain = maybe_chain
            end
        end
    end
    dirty_save = true
    dirty_board = true
end

local function sync_snapshot()
    if dirty_board then
        cached_board, last_player_rank = build_leaderboard()
        dirty_board = false
    end
    if dirty_perks then
        cached_perks = build_perks_view()
        dirty_perks = false
    end
    local board = cached_board
    local shield_ready = perk_active("seconde_chance") and (not shield_used_this_chain)
    local timer_ratio = if chain_active and grace_max_s > 0 then clamp(grace_left_s / grace_max_s, 0.0, 1.0) else 0.0
    local timer_urgent = chain_active and grace_left_s <= Config.CHAIN.urgent_s

    local toasts_copy: { Toast } = {}
    for i, t in toasts do
        toasts_copy[i] = {
            id = t.id,
            skill_id = t.skill_id,
            icon = t.icon,
            label = t.label,
            points = t.points,
            tier = t.tier,
            age_s = t.age_s,
            duration_s = t.duration_s,
            badge_text = t.badge_text,
        }
    end

    local banner_copy: Banner? = nil
    if banner ~= nil then
        banner_copy = {
            kind = banner.kind,
            title = banner.title,
            subtitle = banner.subtitle,
            points = banner.points,
            age_s = banner.age_s,
            duration_s = banner.duration_s,
        }
    end

    local counts_copy: { [string]: number } = {}
    for k, v in state.skills_count do
        counts_copy[k] = v
    end

    local lang_idx = math.max(1, find_lang_idx(state.lang))
    local lang_entry = Config.LANGS[lang_idx] or Config.LANGS[1]
    Engine.snapshot = {
        enabled = state.enabled,
        in_vehicle = last_in_vehicle,
        screen_faded = last_screen_faded,
        chain_active = chain_active,
        base_score = base_score,
        display_score = math.floor(display_score + 0.5),
        multiplier = multiplier,
        max_multiplier = effective_max_multiplier(),
        timer_ratio = timer_ratio,
        timer_urgent = timer_urgent,
        skill_song_active = skill_song_active,
        skill_song_left_s = skill_song_left_s,
        skill_song_cd_s = skill_song_cd_s,
        shield_ready = shield_ready,
        drift_active = drift_active,
        drift_angle_deg = drift_angle_deg,
        drift_score_live = drift_score_live,
        is_edrift = is_edrift,
        toasts = toasts_copy,
        banner = banner_copy,
        stats = {
            total_banked = state.total_banked,
            best_chain = state.best_chain,
            best_drift = state.best_drift,
            best_jump_m = state.best_jump_m,
            max_kmh = state.max_kmh,
            skills_count = counts_copy,
        },
        perks = cached_perks,
        leaderboard = board,
        lang = state.lang,
        langs = Config.LANGS,
        lang_idx = lang_idx,
        lang_label = lang_entry.label,
        sfx_vol = state.sfx_vol,
        sfx_vol_steps = Config.SFX_VOL_STEPS,
        sfx_vol_idx = find_sfx_vol_idx(state.sfx_vol),
        subtle_sfx = state.subtle_sfx,
        rumble = state.rumble,
        toggle_key = state.toggle_key,
        toggle_keys = Config.TOGGLE_KEYS,
        toggle_key_idx = math.max(1, find_toggle_key_idx(state.toggle_key)),
        toggle_key_label = Words.key_label(state.lang, state.toggle_key),
        app_key = Config.DEFAULTS.app_key,
        cam = {
            x = last_cam.x,
            y = last_cam.y,
            z = last_cam.z,
            heading = last_cam.heading,
        },
        vehicle_name = last_veh_name,
        speed_kmh = last_speed_kmh,
        player_rank = last_player_rank,
        story_chapter = story_chapter,
        clock_str = last_clock_str,
        ped_phone_active = last_ped_phone_active,
        phone_state = last_phone_state,
    }
end

local function activate_skill_song(bypass_cd: boolean?): boolean
    if not perk_active("chanson_prouesse") then
        return false
    end
    if skill_song_active then
        return false
    end
    if not bypass_cd and skill_song_cd_s > 0.0 then
        return false
    end
    skill_song_active = true
    skill_song_left_s = Config.SKILL_SONG.duration_s
    skill_song_cd_s = Config.SKILL_SONG.cooldown_s
    if chain_active then
        multiplier = compute_multiplier(base_score)
    end
    show_banner("skillsong", Words.get(state.lang, "skillsong_title"), Words.get(state.lang, "skillsong_sub"), 0, Config.CHAIN.banner_skillsong_s)
    push_juice("skillsong", 4, 1.25)
    return true
end

function Engine.init()
    load_state()
    Skills.reset()
    Telemetry.reset()
    clear_chain_state()
    skill_song_active = false
    skill_song_left_s = 0.0
    skill_song_cd_s = 0.0
    radio_check_cd_s = 0.0
    toasts = {}
    banner = nil
    juice_queue = {}
    ui_sfx_queue = {}
    story_chapter = 1
    chapter_override = false
    sim_accum_s = 0.0
    save_accum_s = 0.0
    landing_grace_t = 0.0
    drift_tick_accum = 0.0
    initialized = true
    dirty_board = true
    dirty_perks = true
    check_perk_unlocks()
    sync_snapshot()
end

-- Advances timers, skill detectors, scoring, perks, and dynamic NPCs from a provided sample.
function Engine.step_sample(sample: any, dt: number)
    if not initialized then
        Engine.init()
    end

    local safe_dt = clamp(dt, 0.0, 0.25)
    last_in_vehicle = sample.in_vehicle == true
    last_screen_faded = sample.screen_faded == true
    last_veh_name = sample.veh_name or ""
    last_speed_kmh = sample.kmh or 0.0
    if type(sample.clock_str) == "string" and #sample.clock_str >= 4 then
        last_clock_str = sample.clock_str
    end
    last_ped_phone_active = (sample.ped_phone_active == true)
    last_phone_state = if type(sample.phone_state) == "number" then sample.phone_state else -1
    if not chapter_override and sample.chapter_latched == true and type(sample.story_chapter) == "number" then
        local ch = math.clamp(math.floor(sample.story_chapter), 0, 5)
        if ch ~= story_chapter then
            story_chapter = ch
            dirty_board = true
        end
    end
    last_cam.x = sample.cam_x or 0.0
    last_cam.y = sample.cam_y or 0.0
    last_cam.z = sample.cam_z or 0.0
    last_cam.heading = sample.cam_heading or 0.0

    -- Advance UI transient ages even when paused/disabled so banners fade out cleanly
    local keep_toasts: { Toast } = {}
    for _, t in toasts do
        t.age_s += safe_dt
        if t.age_s < t.duration_s then
            table.insert(keep_toasts, t)
        end
    end
    toasts = keep_toasts

    if banner ~= nil then
        banner.age_s += safe_dt
        if banner.age_s >= banner.duration_s then
            banner = nil
        end
    end

    -- Skill Song countdown & cooldown
    if skill_song_active then
        skill_song_left_s -= safe_dt
        if skill_song_left_s <= 0.0 then
            skill_song_active = false
            skill_song_left_s = 0.0
            if chain_active then
                multiplier = compute_multiplier(base_score)
            end
        end
    end
    if skill_song_cd_s > 0.0 then
        skill_song_cd_s = math.max(0.0, skill_song_cd_s - safe_dt)
    end
    if radio_check_cd_s > 0.0 then
        radio_check_cd_s = math.max(0.0, radio_check_cd_s - safe_dt)
    end

    -- Disabled mod: freeze gameplay logic cleanly
    if not state.enabled then
        sync_snapshot()
        return
    end

    -- Radio track change auto-chance for Skill Song x2
    if sample.in_vehicle and sample.radio_changed and radio_check_cd_s <= 0.0 then
        radio_check_cd_s = Config.SKILL_SONG.radio_check_cooldown_s
        if perk_active("chanson_prouesse") and not skill_song_active and skill_song_cd_s <= 0.0 then
            if rand01() <= Config.SKILL_SONG.radio_trigger_chance then
                activate_skill_song(false)
            end
        end
    end

    -- Dynamic NPC leaderboard background simulation every ~2.5 min of active driving
    if sample.in_vehicle and not sample.screen_faded then
        sim_accum_s += safe_dt
        if sim_accum_s >= Config.LEADERBOARD.sim_interval_s then
            sim_accum_s = 0.0
            simulate_npcs()
        end
    end

    -- Track top speed
    if sample.in_vehicle and (sample.kmh or 0.0) > state.max_kmh then
        state.max_kmh = sample.kmh
        dirty_save = true
    end

    -- Post-landing crash immunity timer
    if landing_grace_t > 0.0 then
        landing_grace_t = math.max(0.0, landing_grace_t - safe_dt)
    end

    -- Skill detectors
    local out = Skills.step(sample, safe_dt)
    if out.just_landed then
        landing_grace_t = Config.CHAIN.landing_grace_s
    end

    drift_active = out.drift_active
    drift_angle_deg = out.drift_angle_deg
    drift_score_live = out.drift_score_live
    is_edrift = out.is_edrift

    -- Fatal crash detection (ignores wreckage and 400 ms post-landing window)
    local is_fatal_crash = false
    if sample.in_vehicle and not sample.vehicle_switched and sample.collided and not out.wreckage_this_tick and landing_grace_t <= 0.0 then
        local dv_hit = (sample.delta_v_xy or 0.0) > Config.CHAIN.crash_dv_mps
        local hp_hit = (sample.body_hp_drop or 0.0) > Config.CHAIN.crash_hp_drop
        if dv_hit or hp_hit then
            is_fatal_crash = true
        end
    end

    if is_fatal_crash then
        handle_fatal_crash()
    else
        for _, aw in out.awards do
            add_skill_award(aw.skill_id, aw.points, aw.tier, aw.is_stream, aw.value)
        end
    end

    -- Subtle drift tick cue for audio/juice
    if drift_active and chain_active then
        drift_tick_accum += safe_dt
        if drift_tick_accum >= Config.CHAIN.drift_tick_interval_s then
            drift_tick_accum = 0.0
            local str = clamp(drift_angle_deg / 65.0, 0.25, 1.0)
            push_juice("drift_tick", 1, str)
        end
    else
        drift_tick_accum = 0.0
    end

    -- Smooth display_score roll-up
    if display_score < base_score then
        local diff = base_score - display_score
        local rate = math.max(Config.CHAIN.rollup_min_rate, diff * Config.CHAIN.rollup_factor)
        display_score = math.min(base_score, display_score + rate * safe_dt)
    else
        display_score = base_score
    end

    -- Chain grace & clean-stop bank timers
    if chain_active then
        if not sample.in_vehicle then
            bank_chain()
        else
            grace_left_s -= safe_dt
            if (sample.kmh or 0.0) < Config.CHAIN.stop_speed_kmh and not sample.in_air then
                stop_hold_s += safe_dt
                local stop_limit = if perk_active("legende_vice") then Config.CHAIN.stop_bank_legende_s else Config.CHAIN.stop_bank_base_s
                if stop_hold_s >= stop_limit then
                    bank_chain()
                end
            else
                stop_hold_s = 0.0
            end
            if chain_active and grace_left_s <= 0.0 then
                bank_chain()
            end
        end
    end

    -- Periodic throttled persistence save
    if dirty_save then
        save_accum_s += safe_dt
        if save_accum_s >= 10.0 then
            save_accum_s = 0.0
            save_state(false)
        end
    end

    sync_snapshot()
end

-- Live tick entrypoint: reads GTA VI 1.0.2.1 telemetry strictly inside vise.on_tick.
function Engine.step(dt: number)
    local sample = Telemetry.read(dt)
    Engine.step_sample(sample, dt)
end

function Engine.drain_events(): { JuiceEvent }
    local out = juice_queue
    juice_queue = {}
    return out
end

function Engine.push_ui_sfx(cue: string)
    if not state.subtle_sfx or type(cue) ~= "string" or cue == "" then
        return
    end
    if #ui_sfx_queue < 12 then
        table.insert(ui_sfx_queue, cue)
    end
end

function Engine.drain_ui_sfx(): { string }
    local out = ui_sfx_queue
    ui_sfx_queue = {}
    return out
end

-- Controls ------------------------------------------------------------------

function Engine.toggle_enabled(): boolean
    state.enabled = not state.enabled
    dirty_save = true
    local sub = Words.toggle_sub(state.lang, state.toggle_key)
    if not state.enabled then
        clear_chain_state()
        toasts = {}
        show_banner("toggle", Words.get(state.lang, "toggle_off"), sub, 0, Config.CHAIN.banner_toggle_s)
        push_juice("toggle_off", 1, 0.9)
    else
        show_banner("toggle", Words.get(state.lang, "toggle_on"), sub, 0, Config.CHAIN.banner_toggle_s)
        push_juice("toggle_on", 2, 0.9)
    end
    save_state(true)
    sync_snapshot()
    return state.enabled
end

function Engine.set_toggle_key(key: string): string
    if type(key) == "string" and find_toggle_key_idx(key) > 0 then
        state.toggle_key = key
        dirty_save = true
        Engine.push_ui_sfx("ui_step")
        save_state(true)
        sync_snapshot()
    end
    return state.toggle_key
end

function Engine.cycle_toggle_key(delta: number): string
    local list = Config.TOGGLE_KEYS
    local n = #list
    local idx = find_toggle_key_idx(state.toggle_key)
    if idx <= 0 then
        idx = 1
    end
    local step = if type(delta) == "number" then math.floor(delta) else 1
    local next_idx = ((idx - 1 + step) % n) + 1
    return Engine.set_toggle_key(list[next_idx])
end

function Engine.set_chapter(ch: number): number
    local safe = math.clamp(math.floor(ch or 1), 0, 5)
    chapter_override = true
    if safe ~= story_chapter then
        story_chapter = safe
        dirty_board = true
        sync_snapshot()
    end
    return story_chapter
end

function Engine.toggle_perk(id: string): boolean
    if not state.perks_unlocked[id] then
        return false
    end
    local cur = (state.perks_enabled[id] ~= false)
    state.perks_enabled[id] = not cur
    dirty_save = true
    dirty_perks = true
    grace_max_s = compute_grace_s()
    if chain_active then
        multiplier = compute_multiplier(base_score)
    end
    Engine.push_ui_sfx(if state.perks_enabled[id] then "ui_toggle_on" else "ui_toggle_off")
    save_state(true)
    sync_snapshot()
    return state.perks_enabled[id]
end

function Engine.trigger_skill_song(): boolean
    local ok = activate_skill_song(false)
    if ok then
        sync_snapshot()
    end
    return ok
end

function Engine.set_lang(lang: string): string
    if type(lang) == "string" and find_lang_idx(lang) > 0 then
        state.lang = lang
        dirty_save = true
        dirty_board = true
        dirty_perks = true
        Engine.push_ui_sfx("ui_step")
        save_state(true)
        sync_snapshot()
    end
    return state.lang
end

function Engine.cycle_lang(delta: number): string
    local list = Config.LANGS
    local n = #list
    local idx = find_lang_idx(state.lang)
    if idx <= 0 then
        idx = 1
    end
    local step = if type(delta) == "number" then math.floor(delta) else 1
    local next_idx = ((idx - 1 + step) % n) + 1
    return Engine.set_lang(list[next_idx].code)
end

function Engine.set_sfx_vol(v: number)
    local next_v = clamp(v, 0.0, 1.0)
    if math.abs(next_v - state.sfx_vol) <= 1e-4 then
        return
    end
    state.sfx_vol = next_v
    dirty_save = true
    Engine.push_ui_sfx("ui_step")
    save_state(true)
    sync_snapshot()
end

function Engine.cycle_sfx_vol(delta: number, wrap: boolean?): number
    local steps = Config.SFX_VOL_STEPS
    local n = #steps
    local idx = find_sfx_vol_idx(state.sfx_vol)
    local step = if type(delta) == "number" then math.floor(delta) else 1
    local next_idx = if wrap == true then (((idx - 1 + step) % n) + 1) else clamp(idx + step, 1, n)
    if next_idx ~= idx then
        Engine.set_sfx_vol(steps[next_idx])
    end
    return state.sfx_vol
end

function Engine.set_subtle_sfx(on: boolean): boolean
    local next_on = (on == true)
    local prev_on = state.subtle_sfx
    state.subtle_sfx = next_on
    dirty_save = true
    if next_on and not prev_on then
        Engine.push_ui_sfx("ui_toggle_on")
    elseif (not next_on) and prev_on then
        -- Always emit crisp cork-off feedback once on true -> false transition before muting
        if #ui_sfx_queue < 12 then
            table.insert(ui_sfx_queue, "ui_toggle_off")
        end
    end
    save_state(true)
    sync_snapshot()
    return state.subtle_sfx
end

function Engine.toggle_subtle_sfx(): boolean
    return Engine.set_subtle_sfx(not state.subtle_sfx)
end

function Engine.set_rumble(on: boolean)
    state.rumble = (on == true)
    dirty_save = true
    save_state(true)
    sync_snapshot()
end

function Engine.reset_records()
    state.total_banked = 0
    state.best_chain = 0
    state.best_drift = 0
    state.best_jump_m = 0.0
    state.max_kmh = 0.0
    state.skills_count = {}
    state.perks_unlocked = {}
    state.perks_enabled = {}
    init_npcs()
    clear_chain_state()
    skill_song_active = false
    skill_song_left_s = 0.0
    skill_song_cd_s = 0.0
    toasts = {}
    banner = nil
    dirty_save = true
    dirty_board = true
    dirty_perks = true
    save_state(true)
    sync_snapshot()
end

-- QA / showcase helper to stage realistic scenes cleanly without modifying game physics.
function Engine.debug_inject_event(kind: string, payload: any)
    local p = if type(payload) == "table" then payload else {}
    if kind == "skill" then
        local sid = tostring(p.skill_id or "drift")
        local pts = tonumber(p.points) or 750
        local tier = tonumber(p.tier) or 3
        add_skill_award(sid, pts, tier, false, tonumber(p.value))
        display_score = base_score
    elseif kind == "drift" then
        drift_active = true
        drift_angle_deg = tonumber(p.angle) or 42.0
        drift_score_live = tonumber(p.live) or 1240
        is_edrift = (p.edrift == true)
        add_skill_award(if is_edrift then "edrift" else "drift", tonumber(p.points) or 1250, tonumber(p.tier) or 4, false, drift_score_live)
        display_score = base_score
    elseif kind == "nearmiss" then
        add_skill_award("nearmiss", tonumber(p.points) or 700, tonumber(p.tier) or 3, false, 0.72)
        display_score = base_score
    elseif kind == "overtake" then
        add_skill_award("overtake", tonumber(p.points) or 650, tonumber(p.tier) or 3, false)
        display_score = base_score
    elseif kind == "speed" then
        add_skill_award("speed", tonumber(p.points) or 1000, tonumber(p.tier) or 4, false, 248.0)
        display_score = base_score
    elseif kind == "air" then
        add_skill_award("air", tonumber(p.points) or 800, tonumber(p.tier) or 3, false, tonumber(p.height_m) or 4.2)
        display_score = base_score
    elseif kind == "combo" then
        local sid = tostring(p.skill_id or "lucky_escape")
        add_skill_award(sid, tonumber(p.points) or 1000, tonumber(p.tier) or 3, false)
        display_score = base_score
    elseif kind == "chain_boost" then
        local add_pts = tonumber(p.points) or 5000
        if not chain_active then
            chain_active = true
            grace_max_s = compute_grace_s()
        end
        base_score += add_pts
        display_score = base_score
        grace_left_s = grace_max_s * (tonumber(p.timer_ratio) or 0.78)
        multiplier = compute_multiplier(base_score)
    elseif kind == "bank" then
        if not chain_active then
            add_skill_award("air", 1200, 4, false, 5.4)
            base_score = tonumber(p.base_score) or 6400
            multiplier = compute_multiplier(base_score)
        end
        bank_chain()
    elseif kind == "crash" then
        handle_fatal_crash()
    elseif kind == "skillsong" then
        state.perks_unlocked["chanson_prouesse"] = true
        state.perks_enabled["chanson_prouesse"] = true
        dirty_perks = true
        activate_skill_song(true)
    elseif kind == "unlock_all_perks" then
        for _, def in Config.PERKS do
            state.perks_unlocked[def.id] = true
            state.perks_enabled[def.id] = true
        end
        state.total_banked = math.max(state.total_banked, tonumber(p.total_banked) or 6000000)
        state.best_chain = math.max(state.best_chain, tonumber(p.best_chain) or 250000)
        state.best_drift = math.max(state.best_drift, tonumber(p.best_drift) or 6850)
        state.best_jump_m = math.max(state.best_jump_m, tonumber(p.best_jump_m) or 7.4)
        state.max_kmh = math.max(state.max_kmh, tonumber(p.max_kmh) or 286.0)
        dirty_save = true
        dirty_board = true
        dirty_perks = true
        save_state(true)
    elseif kind == "mid_progress" then
        state.perks_unlocked = {}
        state.perks_enabled = {}
        state.total_banked = tonumber(p.total_banked) or 520000
        state.best_chain = tonumber(p.best_chain) or 54000
        state.best_drift = tonumber(p.best_drift) or 18400
        state.best_jump_m = tonumber(p.best_jump_m) or 42.6
        state.max_kmh = tonumber(p.max_kmh) or 286.0
        check_perk_unlocks()
        dirty_save = true
        dirty_board = true
        dirty_perks = true
        save_state(true)
    elseif kind == "set_in_vehicle" then
        last_in_vehicle = (p.in_vehicle ~= false)
    elseif kind == "sim_npcs" then
        simulate_npcs()
    elseif kind == "clear" then
        clear_chain_state()
        toasts = {}
        banner = nil
    end
    sync_snapshot()
end

-- Exposed helper for deterministic offline unit tests (does not touch storage unless asked)
function Engine.test_reset(clear_storage: boolean?)
    if clear_storage and has_storage() and type(vise.storage.remove) == "function" then
        pcall(vise.storage.remove, Config.STORAGE_KEY)
    end
    Engine.init()
end

-- Initialize empty snapshot immediately so render callbacks never see nil
Engine.snapshot = {} :: any
sync_snapshot()

return Engine
