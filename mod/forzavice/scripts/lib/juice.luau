--!nocheck
-- ForzaVICE v2.0 XAudio2 polyphonic SFX (LuminaBench/lumina-sfx MIT) + controller rumble.
-- Default SFX volume = 0.16 (16%). Supports subtle_sfx gate for 7 tactile UI/drift cues:
--   ui_focus, ui_step, ui_tab, ui_toggle_on, ui_toggle_off, ui_back, drift_tick
-- Strictly called from vise.on_tick (never inside vise.ui.on_hud).

local Juice = {}

local SFX_DIR = "@/assets/sfx/"
local DEFAULT_VOL = 0.16

local SUBTLE_CUES = {
    ui_focus = true,
    ui_step = true,
    ui_tab = true,
    ui_toggle_on = true,
    ui_toggle_off = true,
    ui_back = true,
    drift_tick = true,
}

Juice.ALL_CUES = {
    "tier1", "tier2", "tier3", "tier4",
    "nearmiss", "mult_up", "bank", "record", "break",
    "shield_save", "skillsong", "toggle_on", "toggle_off",
    "ui_focus", "ui_step", "ui_tab", "ui_toggle_on", "ui_toggle_off", "ui_back", "drift_tick",
}

local active_ids: { number } = {}
local last_rumble_at = -1.0
local elapsed_s = 0.0
local preloaded_once = false

local function prune_voices()
    if type(vise.audio) ~= "table" or type(vise.audio.playing) ~= "function" then
        table.clear(active_ids)
        return
    end
    local write_i = 1
    for i = 1, #active_ids do
        local id = active_ids[i]
        local ok, is_on = pcall(vise.audio.playing, id)
        if ok and is_on then
            active_ids[write_i] = id
            write_i += 1
        end
    end
    for i = write_i, #active_ids do
        active_ids[i] = nil
    end
end

function Juice.init()
    table.clear(active_ids)
    elapsed_s = 0.0
    last_rumble_at = -1.0
    preloaded_once = false
end

-- Warms up XAudio2 (xaudio2_9.dll), audio device, and OS WAV page cache at mod load
-- to eliminate first-play stuttering in gameplay.
function Juice.preload(snap: any?): number
    if preloaded_once then
        return 0
    end
    preloaded_once = true
    if type(vise) ~= "table" or type(vise.audio) ~= "table" then
        return 0
    end
    local cx = if type(snap) == "table" and type(snap.cam) == "table" then (snap.cam.x or 0) else 0
    local cy = if type(snap) == "table" and type(snap.cam) == "table" then (snap.cam.y or 0) else 0
    local cz = if type(snap) == "table" and type(snap.cam) == "table" then (snap.cam.z or 0) else 0
    local warmed = 0
    for i = 1, #Juice.ALL_CUES do
        local path = SFX_DIR .. Juice.ALL_CUES[i] .. ".wav"
        if type(vise.audio.preload) == "function" then
            local ok = pcall(vise.audio.preload, path)
            if ok then
                warmed += 1
            end
        elseif type(vise.audio.play_at) == "function" then
            -- Use near-zero non-zero volume so spatial_audio.cpp initializes XAudio2 & reads/parses the WAV,
            -- then immediately stop the silent voice.
            local ok, id = pcall(vise.audio.play_at, path, cx, cy, cz, {
                near = 5.0,
                far = 60.0,
                volume = 0.0001,
            })
            if ok and type(id) == "number" and id ~= 0 then
                if type(vise.audio.stop) == "function" then
                    pcall(vise.audio.stop, id)
                end
                warmed += 1
            end
        end
    end
    return warmed
end

function Juice.default_volume(): number
    return DEFAULT_VOL
end

function Juice.is_subtle_cue(name: string): boolean
    return SUBTLE_CUES[name] == true
end

function Juice.update_listener(cam: any)
    if type(vise.audio) ~= "table" or type(vise.audio.listener) ~= "function" then
        return
    end
    if type(cam) ~= "table" then
        return
    end
    local cx = cam.x or 0
    local cy = cam.y or 0
    local cz = cam.z or 0
    local heading = cam.heading or 0
    pcall(vise.audio.listener, cx, cy, cz, heading)
end

local function play_sfx(name: string, cam: any, vol: number): boolean
    local gain = math.clamp(vol, 0.0, 2.5)
    if gain <= 0.005 then
        return false
    end
    if type(vise.audio) ~= "table" then
        return false
    end
    local path = SFX_DIR .. name .. ".wav"
    if type(vise.audio.play_at) == "function" then
        local cx = if type(cam) == "table" then (cam.x or 0) else 0
        local cy = if type(cam) == "table" then (cam.y or 0) else 0
        local cz = if type(cam) == "table" then (cam.z or 0) else 0
        local ok, id = pcall(vise.audio.play_at, path, cx, cy, cz, {
            near = 5.0,
            far = 60.0,
            volume = gain,
        })
        if ok and type(id) == "number" then
            if #active_ids >= 24 then
                prune_voices()
            end
            table.insert(active_ids, id)
            return true
        end
    end
    if type(vise.audio.play) == "function" then
        local ok = pcall(vise.audio.play, path)
        return ok
    end
    return false
end

local function rumble(duration_ms: number, freq: number, enabled: boolean)
    if not enabled then
        return
    end
    if elapsed_s - last_rumble_at < 0.08 then
        return
    end
    if not vise.native or not vise.native.available or not vise.native.available() then
        return
    end
    last_rumble_at = elapsed_s
    local ms = math.clamp(math.floor(duration_ms + 0.5), 40, 650)
    local f = math.clamp(math.floor(freq + 0.5), 10, 255)
    pcall(vise.native.call, "PAD::SET_CONTROL_SHAKE", "i32,i32,i32->", 0, ms, f)
end

-- Plays a subtle tactile Lumina UI cue (respects snap.subtle_sfx and snap.sfx_vol).
-- Always allows ui_toggle_off so muting UI sounds still plays its tactile off click.
function Juice.play_ui(cue: string, snap: any): boolean
    if not SUBTLE_CUES[cue] then
        return false
    end
    if snap and snap.subtle_sfx == false and cue ~= "ui_toggle_off" then
        return false
    end
    local base_vol = if snap and type(snap.sfx_vol) == "number" then math.clamp(snap.sfx_vol, 0.0, 1.5) else DEFAULT_VOL
    local scale = if cue == "ui_focus" then 0.55 elseif cue == "ui_tab" then 0.72 elseif cue == "drift_tick" then 0.42 else 0.78
    return play_sfx(cue, snap and snap.cam or nil, base_vol * scale)
end

function Juice.play_events(events: any, snap: any, dt: number?)
    elapsed_s += (if type(dt) == "number" and dt > 0 and dt < 0.5 then dt else (1 / 60))
    if type(events) ~= "table" or #events == 0 then
        return
    end
    local base_vol = if snap and type(snap.sfx_vol) == "number" then math.clamp(snap.sfx_vol, 0.0, 1.5) else DEFAULT_VOL
    local subtle_on = if snap and snap.subtle_sfx == false then false else true
    local can_rumble = if snap then snap.rumble == true else true
    local cam = snap and snap.cam or nil

    for i = 1, #events do
        local ev = events[i]
        if type(ev) == "table" then
            local kind = tostring(ev.kind or "")
            local tier = math.clamp(ev.tier or 1, 1, 4)
            local st = math.clamp(ev.strength or 1.0, 0.25, 1.8)

            if SUBTLE_CUES[kind] then
                if subtle_on or kind == "ui_toggle_off" then
                    local gain = if kind == "drift_tick" then (0.35 * st) elseif kind == "ui_focus" then 0.55 elseif kind == "ui_tab" then 0.72 else 0.78
                    play_sfx(kind, cam, base_vol * gain)
                end
                if kind == "drift_tick" and st >= 1.1 then
                    rumble(55, 45, can_rumble)
                end
            elseif kind == "skill" then
                play_sfx("tier" .. tostring(tier), cam, base_vol * (0.62 + tier * 0.12))
                if tier >= 3 then
                    rumble(70 + tier * 28, 70 + tier * 35, can_rumble)
                end
            elseif kind == "nearmiss" then
                play_sfx("nearmiss", cam, base_vol * 0.92)
                rumble(85, 110, can_rumble)
            elseif kind == "mult_up" then
                play_sfx("mult_up", cam, base_vol * 0.95)
                rumble(95, 130, can_rumble)
            elseif kind == "bank" then
                play_sfx("bank", cam, base_vol * 1.05)
                rumble(160, 140, can_rumble)
            elseif kind == "record" then
                play_sfx("record", cam, base_vol * 1.10)
                rumble(220, 165, can_rumble)
            elseif kind == "break" then
                play_sfx("break", cam, base_vol * 1.00)
                rumble(280, 220, can_rumble)
            elseif kind == "shield_save" then
                play_sfx("shield_save", cam, base_vol * 1.05)
                rumble(220, 195, can_rumble)
            elseif kind == "skillsong" then
                play_sfx("skillsong", cam, base_vol * 1.10)
                rumble(240, 150, can_rumble)
            elseif kind == "toggle_on" then
                play_sfx("toggle_on", cam, base_vol * 0.85)
            elseif kind == "toggle_off" then
                play_sfx("toggle_off", cam, base_vol * 0.80)
            end
        end
    end
end

function Juice.stop_all()
    if type(vise.audio) == "table" and type(vise.audio.stop) == "function" then
        for i = 1, #active_ids do
            pcall(vise.audio.stop, active_ids[i])
        end
    end
    table.clear(active_ids)
end

return Juice
