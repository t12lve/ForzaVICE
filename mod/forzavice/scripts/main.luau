--!nocheck
-- ForzaVICE v2.0 entrypoint: wires Engine, Juice (Lumina SFX, 16% default), RingCanvas, Hud,
-- and native dark-mode AppPhone ("Horizon"). Zero save writes anywhere.
-- Controls:
--   O   (rebindable in Horizon -> Settings, or RB + DPAD_DOWN) : Toggle ForzaVICE ON / OFF
--   In-game Smartphone : Open phone -> tap "Horizon" tile (NO standalone hotkey!)

local Engine = require("@/scoring")
local RingCanvas = require("@/ring_canvas")
local Hud = require("@/hud")
local Juice = require("@/juice")
local AppPhone = require("@/app_phone")

local VERSION = if vise.mod then vise.mod.version else "2.0.0"

Engine.init()
RingCanvas.init()
Juice.init()
local preloaded_sfx = Juice.preload(Engine.snapshot)
AppPhone.init()
AppPhone.set_sfx_handler(function(cue: string)
    Juice.play_ui(cue, Engine.snapshot)
end)

local last_cmd_session: string? = nil
local last_cmd_seq: number = -1
local qa_poll_accum = 0.0
local qa_hold_s = 0.0
local qa_hold_in_vehicle = false

local function parse_str(json: string, key: string): string?
    local pat = '"' .. key .. '"%s*:%s*"([^"]*)"'
    return string.match(json, pat)
end

local function parse_num(json: string, key: string): number?
    local pat = '"' .. key .. '"%s*:%s*(-?%d+%.?%d*)'
    local raw = string.match(json, pat)
    return if raw then tonumber(raw) else nil
end

-- Deterministic English showcase sequence for 1:1 promo video capture.
local function apply_video_seq_step(step_n: number)
    local step = math.floor(step_n or 0)
    qa_hold_s = 5.0
    qa_hold_in_vehicle = true
    if Engine.set_lang then
        pcall(Engine.set_lang, "en")
    end
    if step == 0 then
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "chain_boost", { points = 1200, timer_ratio = 0.90 })
        pcall(Engine.debug_inject_event, "drift", { angle = 38, live = 650, edrift = false, points = 650, tier = 2 })
        RingCanvas.trigger_pop(1.0)
    elseif step == 1 then
        pcall(Engine.debug_inject_event, "chain_boost", { points = 2400, timer_ratio = 0.85 })
        pcall(Engine.debug_inject_event, "nearmiss", { points = 700, tier = 3 })
        RingCanvas.trigger_pop(1.0)
    elseif step == 2 then
        pcall(Engine.debug_inject_event, "skillsong")
        pcall(Engine.debug_inject_event, "chain_boost", { points = 4200, timer_ratio = 0.88 })
        pcall(Engine.debug_inject_event, "overtake", { points = 650, tier = 3 })
        RingCanvas.trigger_pop(1.2)
    elseif step == 3 then
        pcall(Engine.debug_inject_event, "chain_boost", { points = 7600, timer_ratio = 0.86 })
        pcall(Engine.debug_inject_event, "drift", { angle = 46, live = 1500, edrift = false, points = 1500, tier = 4 })
        RingCanvas.trigger_pop(1.25)
    elseif step == 4 then
        pcall(Engine.debug_inject_event, "chain_boost", { points = 12800, timer_ratio = 0.84 })
        pcall(Engine.debug_inject_event, "air", { points = 1200, tier = 4, height_m = 5.6 })
        RingCanvas.trigger_pop(1.3)
    else
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "bank", { base_score = 14000 })
    end
end

local function run_qa_action(act: string, tab: string?, raw_json: string?)
    if act == "drift_demo" then
        qa_hold_s = 6.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "chain_boost", { points = 4200, timer_ratio = 0.82 })
        pcall(Engine.debug_inject_event, "drift", { angle = 42, live = 1240, edrift = false, points = 1250, tier = 4 })
        RingCanvas.trigger_pop(1.0)
    elseif act == "nearmiss_demo" or act == "seq_demo" then
        qa_hold_s = 7.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "chain_boost", { points = 3200, timer_ratio = 0.80 })
        pcall(Engine.debug_inject_event, "speed", { points = 1000, tier = 4 })
        pcall(Engine.debug_inject_event, "overtake", { points = 650, tier = 3 })
        pcall(Engine.debug_inject_event, "nearmiss", { points = 700, tier = 3 })
        RingCanvas.trigger_pop(1.0)
    elseif act == "air_demo" then
        qa_hold_s = 6.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "chain_boost", { points = 3200, timer_ratio = 0.74 })
        pcall(Engine.debug_inject_event, "air", { points = 1200, tier = 4, height_m = 5.4 })
        RingCanvas.trigger_pop(1.0)
    elseif act == "bank_demo" then
        qa_hold_s = 3.5
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "bank", { base_score = 7200 })
    elseif act == "break_demo" then
        qa_hold_s = 3.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "chain_boost", { points = 3600, timer_ratio = 0.55 })
        pcall(Engine.debug_inject_event, "crash")
    elseif act == "shield_demo" then
        qa_hold_s = 5.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "unlock_all_perks")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "chain_boost", { points = 4800, timer_ratio = 0.65 })
        pcall(Engine.debug_inject_event, "crash")
    elseif act == "skillsong" then
        qa_hold_s = 7.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "skillsong")
        pcall(Engine.debug_inject_event, "chain_boost", { points = 7450, timer_ratio = 0.88 })
        pcall(Engine.debug_inject_event, "drift", { angle = 44, live = 1440, edrift = false, points = 1440, tier = 4 })
        RingCanvas.trigger_pop(1.0)
    elseif act == "skillsong_cruise" then
        qa_hold_s = 6.0
        qa_hold_in_vehicle = true
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
        pcall(Engine.debug_inject_event, "set_in_vehicle", { in_vehicle = true })
        pcall(Engine.debug_inject_event, "skillsong")
    elseif act == "unlock_perks" then
        pcall(Engine.debug_inject_event, "unlock_all_perks")
    elseif act == "mid_progress" then
        pcall(Engine.debug_inject_event, "mid_progress", {
            total_banked = 520000,
            best_chain = 54000,
            best_drift = 18400,
            best_jump_m = 42.6,
            max_kmh = 286.0,
        })
    elseif act == "clear_demo" then
        qa_hold_s = 0.0
        qa_hold_in_vehicle = false
        Hud.reset_queue()
        pcall(Engine.debug_inject_event, "clear")
    elseif act == "toggle_on" then
        if Engine.snapshot and Engine.snapshot.enabled == false then
            Engine.toggle_enabled()
        end
    elseif act == "toggle_off" then
        qa_hold_s = 0.0
        qa_hold_in_vehicle = false
        if Engine.snapshot and Engine.snapshot.enabled == true then
            Engine.toggle_enabled()
        end
    elseif act == "open_app_in_phone" then
        AppPhone.set_visible(true, false, Engine.snapshot)
    elseif act == "close_app" then
        AppPhone.set_visible(false)
    elseif act == "cycle_key_next" then
        if Engine.cycle_toggle_key then Engine.cycle_toggle_key(1) end
    elseif act == "cycle_key_prev" then
        if Engine.cycle_toggle_key then Engine.cycle_toggle_key(-1) end
    elseif act == "set_lang" and type(raw_json) == "string" then
        local code = parse_str(raw_json, "lang") or parse_str(raw_json, "value")
        if code and Engine.set_lang then Engine.set_lang(code) end
    elseif act == "toggle_subtle_sfx" then
        if Engine.toggle_subtle_sfx then Engine.toggle_subtle_sfx() end
    elseif act == "set_chapter" and type(raw_json) == "string" then
        local ch = parse_num(raw_json, "chapter") or parse_num(raw_json, "value")
        if ch and Engine.set_chapter then Engine.set_chapter(ch) end
    elseif act == "video_seq_step" and type(raw_json) == "string" then
        local st = parse_num(raw_json, "step") or parse_num(raw_json, "value") or 0
        apply_video_seq_step(st)
    elseif act == "select_row" and type(raw_json) == "string" then
        local ridx = parse_num(raw_json, "row_idx") or parse_num(raw_json, "row")
        if ridx then AppPhone.set_selected_row(ridx) end
    elseif act == "calib_rect" and type(raw_json) == "string" then
        local rx = parse_num(raw_json, "x")
        local ry = parse_num(raw_json, "y")
        local rw = parse_num(raw_json, "w")
        local rh = parse_num(raw_json, "h")
        if rx and ry and rw and rh then
            AppPhone.set_screen_rect(rx, ry, rw, rh)
            vise.log(string.format("forzavice: calibrated phone rect (%.3f, %.3f, %.3f, %.3f)", rx, ry, rw, rh))
        end
    elseif act ~= "" then
        pcall(Engine.debug_inject_event, act)
    end

    if tab ~= nil and tab ~= "" then
        AppPhone.set_tab(tab)
    end
end

local function poll_qa_mailbox()
    if type(vise.menu) ~= "table" or type(vise.menu.poll_cmd) ~= "function" then
        return
    end
    local ok, raw = pcall(vise.menu.poll_cmd)
    if not ok or type(raw) ~= "string" or raw == "" then
        return
    end
    if parse_str(raw, "menu_id") ~= "forzavice" then
        return
    end
    local sess = parse_str(raw, "session") or "default"
    local seq = parse_num(raw, "seq") or 0
    if sess == last_cmd_session and seq <= last_cmd_seq then
        return
    end
    last_cmd_session = sess
    last_cmd_seq = seq

    local item = parse_str(raw, "item_id") or parse_str(raw, "act") or ""
    local tab = parse_str(raw, "tab")
    local val = parse_str(raw, "value")
    if tab == nil and val ~= nil and (val == "overview" or val == "perks" or val == "board" or val == "records") then
        tab = val
    end
    run_qa_action(item, tab, raw)
    vise.log("forzavice: qa cmd " .. item .. (if tab then (" tab=" .. tab) else ""))
end

local function is_toggle_hotkey(): boolean
    local key = (Engine.snapshot and Engine.snapshot.toggle_key) or "O"
    if key ~= "" and key ~= "NONE" and vise.input.just_pressed(key) then
        return true
    end
    return vise.input.pad_is_down("RB") and vise.input.pad_just_pressed("DPAD_DOWN")
end

vise.on_tick(function(dt: number)
    local safe_dt = if type(dt) == "number" and dt > 0 and dt < 0.5 then dt else (1 / 60)

    if is_toggle_hotkey() then
        qa_hold_s = 0.0
        qa_hold_in_vehicle = false
        Engine.toggle_enabled()
        vise.log("forzavice: toggled " .. (if Engine.snapshot.enabled then "ON" else "OFF"))
    end

    qa_poll_accum += safe_dt
    if qa_poll_accum >= 0.15 then
        qa_poll_accum = 0.0
        poll_qa_mailbox()
    end

    local snap = Engine.snapshot
    if qa_hold_s > 0.0 then
        qa_hold_s -= safe_dt
        if type(snap.banner) == "table" then
            snap.banner.age_s = math.min((snap.banner.duration_s or 2.0) - 0.5, (snap.banner.age_s or 0.0) + safe_dt)
        end
        if qa_hold_in_vehicle and snap.enabled then
            snap.in_vehicle = true
        end
        if qa_hold_s <= 0.0 then
            qa_hold_s = 0.0
            qa_hold_in_vehicle = false
        end
    else
        Engine.step(safe_dt)
        snap = Engine.snapshot
    end

    Juice.update_listener(snap and snap.cam)
    local events = Engine.drain_events()
    Juice.play_events(events, snap, safe_dt)
    if type(Engine.drain_ui_sfx) == "function" then
        local ui_cues = Engine.drain_ui_sfx()
        if type(ui_cues) == "table" then
            for i = 1, #ui_cues do
                Juice.play_ui(tostring(ui_cues[i]), snap)
            end
        end
    end

    Hud.step_queue(safe_dt, snap)
    RingCanvas.step(safe_dt, snap)
    AppPhone.step(safe_dt, snap, Engine)
end)

-- DX12 render callback: strictly zero native calls (Horizon renders on 3D handset RT, NOT 2D overlay!).
if vise.ui and vise.ui.available and vise.ui.available() then
    vise.ui.on_hud(function()
        Hud.draw(Engine.snapshot)
        Hud.draw_phone_prompts(Engine.snapshot, AppPhone.get_prompt_state())
    end)
end

vise.on_unload(function(_reason: string)
    Juice.stop_all()
    RingCanvas.destroy()
    AppPhone.unload()
end)

local init_key = (Engine.snapshot and Engine.snapshot.toggle_key) or "O"
vise.log("ForzaVICE " .. VERSION .. " loaded (" .. init_key .. " toggle, Horizon app in phone, " .. tostring(preloaded_sfx) .. " SFX preloaded)")
