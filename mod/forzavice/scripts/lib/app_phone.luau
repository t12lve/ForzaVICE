--!nocheck
-- ForzaVICE v2.0 TRUE Native 3D Handset Render-Target Phone App ("Horizon").
-- Renders 100% ON THE ATTACHED 3D PHONE ENTITY RENDER TARGET (690x1206, RT_FORMAT=28)
-- via GRAPHICS::_ALLOCATE_RENDER_TARGET + HUD::SET_TEXT_RENDER_ID + GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV
-- + GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY.
-- ZERO 2D vise.ui phone overlay! Exact 3D perspective, bezel clipping, thumb occlusion & reflections.
-- Strict sprite budget: <= 320 sprites/frame (safely under GTA VI's 400 script-sprite cap).

local ok_w, Words = pcall(require, "@/words")
if not ok_w then
    Words = require("forzavice/words")
end

local ok_cp, ClonePool = pcall(require, "@/phone_clone_pool")
if not ok_cp then
    ClonePool = require("forzavice/phone_clone_pool")
end

local ok_pg, Glyphs = pcall(require, "@/phone_glyphs")
if not ok_pg then
    Glyphs = require("forzavice/phone_glyphs")
end

local AppPhone = {
    visible = false,
    tab = 1, -- 1 = Overview, 2 = Perks, 3 = Drivers, 4 = Settings
}

-- 3D Handset render-target dimensions & format
local RT_W = 690
local RT_H = 1206
local RT_FORMAT = 28
local MAX_SPRITES = 320

-- Verified GTA VI 1.0.2.1 native hashes & signatures
local N_PLAYER_PED = "0x6471F11FF69D8A77"          -- PLAYER::PLAYER_PED_ID (->h)
local N_PHONE_MODEL = "0xC9C4698B309482AE"         -- MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED (h->u64)
local N_ATTACH_R = "0x562E4C2A72A20A2F"            -- ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND (h->h)
local N_ATTACH_L = "0xECDA45FE2912BC38"            -- ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND (h->h)
local N_ALLOC_RT = "0x1C97BB4B57671734"            -- GRAPHICS::_ALLOCATE_RENDER_TARGET (i32,i32,i32,b->i32)
local N_FREE_RT = "0xB349B42239365CDF"             -- GRAPHICS::_DEALLOCATE_RENDER_TARGET (i32->)
local N_SET_RT = "0xD72A98A81AAF321E"              -- HUD::SET_TEXT_RENDER_ID (i32->)
local N_GET_ENT_RT = "0x05DB53CE80F94EE6"          -- HUD::_GET_ENTITY_RENDER_TARGET_ID (h,i32->i32)
local N_UPD_ENT_RT = "0x8322B5196D98C143"          -- GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY (h,i32,i32->i32)
local N_SPRITE_UV = "0x9F47B86CD5A28148"           -- GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV
local N_UI_PENDING = "0x9C0D08DD9812A586"          -- UIEVENTS::EVENTS_UI_IS_PENDING (u32->b)
local N_UI_PEEK = "0x0D8086C86FDC8EFC"             -- UIEVENTS::EVENTS_UI_PEEK_MESSAGE (u32,buf->b)
local N_UI_POP = "0x0B7137C67175DC96"              -- UIEVENTS::EVENTS_UI_POP_MESSAGE (u32->)
local N_DISABLE_CTRL = "0xF863094301664992"        -- PAD::DISABLE_CONTROL_ACTION (i32,u32,b->)

local SPRITE_SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"

-- UIEVENTS constants (GTA VI 1.0.2.1 cellphone channel)
local PHONE_CHANNEL = 0xC44A10D7
local MSG_FOCUS = 0x984750E7
local MSG_ACTION = 0xB841988C
local ACTION_OPEN = 0xE15DE0A1
local ACTION_CLOSE = 0xDE4D21CB
local ACTION_BACK = 0x728E4B44

-- 18 frontend/phone controls disabled while inside Horizon so stock screen stays inert
local HOLD_CONTROLS = {
    0x4CF871D0, -- INPUT_PHONE
    0x911CB09E, 0x0DC15ADD, 0x6319DB71, -- UP
    0x4403F97F, 0xB1DA5574, 0x05CA7C52, -- DOWN
    0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4, -- LEFT
    0x65F9EC5B, 0x82A9B758, 0xDEB34313, -- RIGHT
    0x43DBF61F, 0x37933367, 0xC7B5340A, -- ACCEPT
    0xCBD5B26E, 0x110AD1D2,             -- TAB L/R
}

local APP_KEY = "forzavice_horizon"
local APP_NAME = "forzavice_horizon"
local APP_LABEL = "Horizon"
local OVERLAY_TOKEN = 846532
local TABS = { "overview", "perks", "board", "records" }
local DEFAULT_TOGGLE_KEYS = { "O", "U", "Y", "NUMPAD7", "NUMPAD8", "NUMPAD9", "PAUSE", "NONE" }
local DEFAULT_SFX_STEPS = { 0.0, 0.08, 0.16, 0.30, 0.50, 0.75, 1.0 }

-- Asset descriptors (preloaded via vise.gameui.picture_load)
local ASSET_DEFS = {
    icon   = { path = "@/assets/icons/app_icon.png",       name = "forzavice_icon" },
    px     = { path = "@/assets/icons/phone_px.png",       name = "forzavice_px" },
    grad   = { path = "@/assets/icons/phone_grad.png",     name = "forzavice_grad" },
    logo   = { path = "@/assets/icons/forzavice_logo.png", name = "forzavice_logo" },
    glyphs = { path = "@/assets/icons/phone_glyphs.png",   name = "forzavice_glyphs" },
}

-- Linear-light-calibrated dark mode palette for GTA VI 3D handset screen
local C_BG      = { 8, 9, 12 }
local C_CARD    = { 17, 19, 25 }
local C_SEL     = { 28, 31, 40 }
local C_STEP    = { 24, 27, 35 }
local C_PIP_OFF = { 54, 58, 68 }
local C_LINE    = { 38, 42, 52 }
local C_YELLOW  = { 236, 202, 12 }
local C_WHITE   = { 226, 228, 234 }
local C_MUTED   = { 128, 134, 148 }
local C_GREEN   = { 38, 196, 68 }
local C_TOG_OFF = { 44, 47, 56 }
local C_SEG_ACT = { 44, 48, 60 }

local loaded_pics: { [string]: { key: string, hash: number } } = {}
local pics_attempted = false
local claim: any = nil
local claim_attempted = false
local reg_warned = false
local reg_retry_accum = 0.0
local overlay_claimed = false
local offline_override = false
local last_home_clear_gen = -1
local in_ours = false
local open_guard_ticks = 0

-- Active 3D handset render-target state
type RtState = {
    id: number,
    entity: string,
    was: number?,
}
local rt: RtState? = nil

-- Reusable UIEVENTS peek buffer (32 bytes = 4 x 8-byte RAGE slots)
local evt_buf = buffer.create(32)

-- UI state
local tab_selected = { 1, 1, 1, 1 }
local tab_scroll = { 0, 0, 0, 0 }
local board_subtab = 1 -- 1 = Total Score, 2 = Best Chain
local board_use_online = true -- prefers synced online Top 100 + #101 Kushamne when available
local rows_cache: { any } = {}
local last_sig = ""
local anim_t = 0.0
local last_sprite_count = 0
local last_input_pad = false
local ui_sfx_handler: ((cue: string) -> ())? = nil

local function emit_ui_sfx(cue: string, engine: any?)
    if engine and type(engine.push_ui_sfx) == "function" then
        pcall(engine.push_ui_sfx, cue)
    elseif ui_sfx_handler ~= nil then
        pcall(ui_sfx_handler, cue)
    end
end

function AppPhone.set_sfx_handler(fn: ((cue: string) -> ())?)
    ui_sfx_handler = fn
end

function AppPhone.last_sprite_count(): number
    return last_sprite_count
end

function AppPhone.rt_state(): RtState?
    return rt
end

function AppPhone.claim_info(): any
    return claim
end

function AppPhone.get_rows_for_test(): { any }
    return rows_cache
end

local function has_natives(): boolean
    return vise and vise.native and type(vise.native.available) == "function" and vise.native.available()
end

local function has_gameui(): boolean
    return vise and type(vise.gameui) == "table" and type(vise.gameui.available) == "function" and vise.gameui.available()
end

local function format_int(n: number): string
    local v = math.floor(math.abs(n or 0) + 0.5)
    local out = tostring(v)
    while true do
        local next_s, count = string.gsub(out, "^(%d+)(%d%d%d)", "%1 %2")
        out = next_s
        if count == 0 then
            break
        end
    end
    return if (n or 0) < 0 then "-" .. out else out
end

local function format_compact(n: number): string
    local v = math.max(0, math.floor((n or 0) + 0.5))
    if v >= 1000000 then
        local m = v / 1000000
        if math.abs(m - math.floor(m + 0.5)) < 0.05 then
            return string.format("%dM", math.floor(m + 0.5))
        end
        return string.format("%.1fM", m)
    elseif v >= 1000 then
        return string.format("%dk", math.floor(v / 1000 + 0.5))
    end
    return tostring(v)
end

local function format_perk_req(p: any): string
    local req_bank = tonumber(p.req_banked or p.unlock_pts) or 0
    local req_chain = tonumber(p.req_chain or p.unlock_chain) or 0
    if req_chain > 0 then
        return format_compact(req_bank) .. " · " .. format_compact(req_chain)
    end
    return format_compact(req_bank)
end

local function tab_label(idx: number, lang: string): string
    if idx == 1 then return Words.get(lang, "tab_home")
    elseif idx == 2 then return Words.get(lang, "tab_perks")
    elseif idx == 3 then return Words.get(lang, "tab_board")
    else return Words.get(lang, "tab_records") end
end

local function find_player_rank(board: any): number
    if type(board) ~= "table" then
        return 1
    end
    for i = 1, #board do
        if board[i].is_player then
            return board[i].rank or i
        end
    end
    return #board
end

local function find_perk(perks: any, id: string): any
    if type(perks) ~= "table" then
        return nil
    end
    for i = 1, #perks do
        if perks[i].id == id then
            return perks[i]
        end
    end
    return nil
end

local function find_sfx_step_idx(vol: number, steps: { number }): number
    local best_i = 1
    local best_d = math.huge
    for i = 1, #steps do
        local d = math.abs(vol - steps[i])
        if d < best_d then
            best_d = d
            best_i = i
        end
    end
    return best_i
end

-- ---------------------------------------------------------------------------
-- Picture preload and dedicated custom tile registration (3-arg app_add, NO stock clone!)
-- ---------------------------------------------------------------------------

local function preload_pictures()
    if pics_attempted or not has_gameui() or type(vise.gameui.picture_load) ~= "function" then
        return
    end
    pics_attempted = true
    for slot, def in ASSET_DEFS do
        local ok, key = pcall(vise.gameui.picture_load, def.path, def.name)
        if ok and type(key) == "string" and key ~= "" then
            loaded_pics[slot] = {
                key = key,
                hash = vise.joaat(def.name),
            }
        end
    end
end

local function ensure_registered()
    if claim ~= nil or claim_attempted or not has_gameui() then
        return
    end
    preload_pictures()
    if type(vise.gameui.phone) ~= "table" or type(vise.gameui.phone.app_add) ~= "function" then
        return
    end
    local icon_key = loaded_pics.icon and loaded_pics.icon.key or nil
    if icon_key == nil then
        return
    end
    claim_attempted = true
    -- 3-arg custom tile: VISE isolates focus/launch from all stock apps (NEVER clones Messages!).
    local ok_add, id, err = pcall(vise.gameui.phone.app_add, APP_NAME, APP_LABEL, icon_key)
    if ok_add and type(id) == "number" and id ~= 0 then
        claim = {
            key = APP_KEY,
            name = APP_NAME,
            app_id = id,
            stock_id = nil,
            label_hash = 0,
            adopted = false,
        }
        vise.log(string.format("forzavice: native 3D handset custom tile registered (app_id=%d)", id))
    else
        claim_attempted = false
        if not reg_warned then
            reg_warned = true
            vise.log("forzavice: custom phone tile deferred: " .. tostring(err or id))
        end
    end
end

-- ---------------------------------------------------------------------------
-- 3D Handset entity lookup & Render Target lifecycle (690x1206, format 28)
-- ---------------------------------------------------------------------------

local function handle_ok(h: any): boolean
    return vise and vise.native and type(vise.native.handle_valid) == "function" and vise.native.handle_valid(h)
end

local function locate_handset(): string?
    if not has_natives() then
        return nil
    end
    local ok_p, ped = pcall(vise.native.call, N_PLAYER_PED, "->h")
    if not ok_p or not handle_ok(ped) then
        return nil
    end
    local ok_m, phone_model = pcall(vise.native.call, N_PHONE_MODEL, "h->u64", ped)
    local have_model = ok_m and type(phone_model) == "string" and phone_model ~= "0x0000000000000000"

    local fallback_ent: string? = nil
    for _, attach_native in { N_ATTACH_R, N_ATTACH_L } do
        local ok_e, ent = pcall(vise.native.call, attach_native, "h->h", ped)
        if ok_e and handle_ok(ent) then
            if fallback_ent == nil then
                fallback_ent = ent
            end
            if have_model then
                local ok_em, em = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", ent)
                if ok_em and em == phone_model then
                    return ent
                end
            else
                return ent
            end
        end
    end
    return fallback_ent
end

local function release_rt()
    local cur = rt
    if cur == nil then
        return
    end
    rt = nil
    if has_natives() then
        if handle_ok(cur.entity) then
            pcall(vise.native.call, N_UPD_ENT_RT, "h,i32,i32->i32", cur.entity, 0, cur.was or 0)
        end
        pcall(vise.native.call, N_FREE_RT, "i32->", cur.id)
    end
end

local function ensure_rt(entity: string?): boolean
    if entity == nil or not handle_ok(entity) or not has_natives() then
        return false
    end
    if rt ~= nil then
        if rt.entity ~= entity then
            release_rt()
        else
            -- Re-link if displaced by game script
            local ok_c, cur_id = pcall(vise.native.call, N_GET_ENT_RT, "h,i32->i32", entity, 0)
            if ok_c and cur_id ~= rt.id then
                pcall(vise.native.call, N_UPD_ENT_RT, "h,i32,i32->i32", entity, 0, rt.id)
            end
            return true
        end
    end
    local ok_a, id = pcall(vise.native.call, N_ALLOC_RT, "i32,i32,i32,b->i32", RT_W, RT_H, RT_FORMAT, false)
    if not ok_a or type(id) ~= "number" or id < 0 then
        return false
    end
    local ok_w, was = pcall(vise.native.call, N_GET_ENT_RT, "h,i32->i32", entity, 0)
    local prev_id = if ok_w and type(was) == "number" then was else 0
    rt = { id = id, entity = entity, was = prev_id }
    pcall(vise.native.call, N_UPD_ENT_RT, "h,i32,i32->i32", entity, 0, id)
    return true
end

-- ---------------------------------------------------------------------------
-- UIEVENTS peek/containment & control disabling
-- ---------------------------------------------------------------------------

local function hold_navigation()
    if not has_natives() then
        return
    end
    for i = 1, #HOLD_CONTROLS do
        pcall(vise.native.call, N_DISABLE_CTRL, "i32,u32,b->", 0, HOLD_CONTROLS[i], true)
    end
end

local function phone_is_open(snap: any?): boolean
    if type(snap) == "table" and snap.ped_phone_active == true then
        return true
    end
    if vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.is_open) == "function" then
        local ok, open = pcall(vise.gameui.phone.is_open)
        return ok and open == true
    end
    return false
end

local function set_overlay(active: boolean)
    if overlay_claimed == active then
        return
    end
    if vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.overlay_set) == "function" then
        pcall(vise.gameui.phone.overlay_set, OVERLAY_TOKEN, active, if active then APP_LABEL else nil)
    end
    overlay_claimed = active
end

local function count_launches(): number
    if claim == nil or claim.app_id == nil then
        return 0
    end
    if not (vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.app_poll) == "function") then
        return 0
    end
    local n = 0
    for _ = 1, 8 do
        local ok_p, opened = pcall(vise.gameui.phone.app_poll, claim.app_id)
        local hit = ok_p and ((type(opened) == "number" and opened ~= 0) or opened == true)
        if not hit then
            break
        end
        n += 1
    end
    return n
end

-- Strictly used ONLY while Horizon owns the handset (`in_ours == true`) to catch Back/Close
-- and suppress stray stock actions. NEVER peeks or intercepts stock app opens (e.g. Messages)!
local function poll_uievents_while_open(): string?
    if not in_ours or offline_override or not has_natives() then
        return nil
    end
    local ok_p, pending = pcall(vise.native.call, N_UI_PENDING, "u32->b", PHONE_CHANNEL)
    if not ok_p or not pending then
        return nil
    end
    local ok_m, got = pcall(vise.native.call, N_UI_PEEK, "u32,buf->b", PHONE_CHANNEL, evt_buf)
    if not ok_m or not got then
        return nil
    end
    -- GTA VI 1.0.2.1 phone event record: type at +0x00, index at +0x04, hash/arg at +0x08
    local msg_type = buffer.readu32(evt_buf, 0)
    local arg = buffer.readu32(evt_buf, 8)

    if msg_type == MSG_ACTION and arg == ACTION_CLOSE then
        return "closed"
    elseif msg_type == MSG_ACTION and arg == ACTION_BACK then
        return "back"
    elseif msg_type == MSG_ACTION then
        -- Pop non-BACK/CLOSE stock actions while Horizon owns the handset
        pcall(vise.native.call, N_UI_POP, "u32->", PHONE_CHANNEL)
    end
    return nil
end

local function enter_screen(reason: string?)
    if in_ours then
        return
    end
    in_ours = true
    AppPhone.visible = true
    open_guard_ticks = 4
    set_overlay(true)
    last_sig = ""
    local ent = locate_handset()
    if ent ~= nil then
        ensure_rt(ent)
    end
    if reason ~= nil and vise and type(vise.log) == "function" then
        vise.log("forzavice: Horizon opened (" .. reason .. ")")
    end
end

local function leave_screen(reason: string?)
    local was_open = in_ours or AppPhone.visible
    in_ours = false
    AppPhone.visible = false
    offline_override = false
    release_rt()
    set_overlay(false)
    if was_open and reason ~= nil and vise and type(vise.log) == "function" then
        vise.log("forzavice: Horizon closed (" .. reason .. ")")
    end
end

-- ---------------------------------------------------------------------------
-- Render-Target Sprite Emitter (strictly <= 320 sprites/frame)
-- ---------------------------------------------------------------------------

local function emit_sprite(pic_slot: string, x: number, y: number, w: number, h: number, col: { number }, a: number, u0: number, v0: number, u1: number, v1: number, rt_active: boolean)
    if w <= 0 or h <= 0 or a <= 0 then
        return
    end
    if last_sprite_count >= MAX_SPRITES then
        return
    end
    last_sprite_count += 1
    if not rt_active then
        return
    end
    local pic = loaded_pics[pic_slot]
    if pic == nil then
        return
    end
    local nw = w / RT_W
    local nh = h / RT_H
    local nx = x / RT_W + nw * 0.5
    local ny = y / RT_H + nh * 0.5
    local ai = math.clamp(math.floor(a * 255 + 0.5), 0, 255)
    pcall(vise.native.call, N_SPRITE_UV, SPRITE_SIG,
        pic.key, pic.hash, nx, ny, nw, nh, 0.0,
        col[1], col[2], col[3], ai,
        u0, v0, u1, v1)
end

local function rt_rect(x: number, y: number, w: number, h: number, col: { number }, a: number?, rt_active: boolean)
    emit_sprite("px", x, y, w, h, col, a or 1.0, 0.0, 0.0, 1.0, 1.0, rt_active)
end

local function rt_rect_outline(x: number, y: number, w: number, h: number, col: { number }, t: number, a: number?, rt_active: boolean)
    local alpha = a or 1.0
    rt_rect(x, y, w, t, col, alpha, rt_active)
    rt_rect(x, y + h - t, w, t, col, alpha, rt_active)
    rt_rect(x, y + t, t, h - t * 2, col, alpha, rt_active)
    rt_rect(x + w - t, y + t, t, h - t * 2, col, alpha, rt_active)
end

local function face_data(bold: boolean): any
    if type(Glyphs) ~= "table" or type(Glyphs.faces) ~= "table" then
        return nil
    end
    return if bold then Glyphs.faces.bold else Glyphs.faces.regular
end

-- Pure-Luau UTF-8 codepoint decoder (sandbox-safe: does not require global `utf8` library).
local function decode_utf8(s: string): ({ number }, { string })
    local cps = {}
    local slices = {}
    local len = #s
    local i = 1
    while i <= len do
        local b1 = string.byte(s, i)
        if b1 < 0x80 then
            table.insert(cps, b1)
            table.insert(slices, string.sub(s, i, i))
            i += 1
        elseif b1 >= 0xC0 and b1 < 0xE0 and i + 1 <= len then
            local b2 = string.byte(s, i + 1)
            local cp = (b1 - 0xC0) * 64 + (b2 - 0x80)
            table.insert(cps, cp)
            table.insert(slices, string.sub(s, i, i + 1))
            i += 2
        elseif b1 >= 0xE0 and b1 < 0xF0 and i + 2 <= len then
            local b2 = string.byte(s, i + 1)
            local b3 = string.byte(s, i + 2)
            local cp = (b1 - 0xE0) * 4096 + (b2 - 0x80) * 64 + (b3 - 0x80)
            table.insert(cps, cp)
            table.insert(slices, string.sub(s, i, i + 2))
            i += 3
        elseif b1 >= 0xF0 and i + 3 <= len then
            local b2 = string.byte(s, i + 1)
            local b3 = string.byte(s, i + 2)
            local b4 = string.byte(s, i + 3)
            local cp = (b1 - 0xF0) * 262144 + (b2 - 0x80) * 4096 + (b3 - 0x80) * 64 + (b4 - 0x80)
            table.insert(cps, cp)
            table.insert(slices, string.sub(s, i, i + 3))
            i += 4
        else
            table.insert(cps, 63) -- '?'
            table.insert(slices, "?")
            i += 1
        end
    end
    return cps, slices
end

local function measure_glyph_text(txt: string, px_size: number, bold: boolean): number
    local face = face_data(bold)
    if face == nil or type(face.glyphs) ~= "table" then
        return #txt * px_size * 0.52
    end
    local scale = px_size / (face.px or Glyphs.px or 34)
    local w = 0.0
    local glyphs = face.glyphs
    local fallback = glyphs[63] -- '?'
    local cps = decode_utf8(txt)
    for i = 1, #cps do
        local g = glyphs[cps[i]] or fallback
        if g ~= nil then
            w += (g.adv or 0) * scale
        end
    end
    return w
end

-- Renders UTF-8 text via phone_glyphs.png atlas (1 sprite per visible glyph, skips spaces).
local function rt_text(x: number, y: number, txt: string, px_size: number, col: { number }, a: number, bold: boolean, align: number?, max_w: number?, rt_active: boolean)
    if txt == "" or a <= 0.01 then
        return
    end
    local face = face_data(bold)
    if face == nil or type(face.glyphs) ~= "table" then
        return
    end
    local scale = px_size / (face.px or Glyphs.px or 34)
    local glyphs = face.glyphs
    local fallback = glyphs[63]

    local cps, _ = decode_utf8(txt)
    local total_w = 0.0
    for i = 1, #cps do
        local g = glyphs[cps[i]] or fallback
        if g ~= nil then
            total_w += (g.adv or 0) * scale
        end
    end

    local draw_cps = cps
    if max_w ~= nil and total_w > max_w and max_w > 12 then
        local ell_g = glyphs[0x2026] or fallback -- '…'
        local ell_w = if ell_g then (ell_g.adv or 0) * scale else 0
        local acc = 0.0
        local trimmed = {}
        for i = 1, #cps do
            local g = glyphs[cps[i]] or fallback
            local adv = if g then (g.adv or 0) * scale else 0
            if acc + adv + ell_w > max_w then
                break
            end
            acc += adv
            table.insert(trimmed, cps[i])
        end
        if ell_g ~= nil then
            table.insert(trimmed, 0x2026)
        end
        draw_cps = trimmed
        total_w = acc + ell_w
    end

    local al = align or 0
    local pen_x = if al == 1 then x - total_w * 0.5 elseif al == 2 then x - total_w else x
    for i = 1, #draw_cps do
        local g = glyphs[draw_cps[i]] or fallback
        if g ~= nil then
            if g.w and g.w > 0 and g.h and g.h > 0 then
                emit_sprite("glyphs",
                    pen_x + (g.ox or 0) * scale,
                    y + (g.oy or 0) * scale,
                    g.w * scale,
                    g.h * scale,
                    col, a,
                    g.u0, g.v0, g.u1, g.v1,
                    rt_active)
            end
            pen_x += (g.adv or 0) * scale
        end
    end
end

-- Rounded pill toggle switch (3 flat rectangles = 3 sprites!)
local function rt_toggle(rx: number, cy: number, is_on: boolean, use_yellow: boolean?, rt_active: boolean)
    local pw, ph = 68, 36
    local x0 = rx - pw
    local y0 = cy - ph * 0.5
    local bg = if is_on then (if use_yellow then C_YELLOW else C_GREEN) else C_TOG_OFF
    rt_rect(x0, y0, pw, ph, bg, 1.0, rt_active)
    local knob = 28
    local kx = if is_on then (x0 + pw - knob - 4) else (x0 + 4)
    rt_rect(kx, cy - knob * 0.5, knob, knob, C_WHITE, 1.0, rt_active)
end

-- Adaptive menu cranté stepped control (< VALUE > + notched cran rail)
local function rt_stepped_control(rx: number, cy: number, detail: string, step_idx: number, step_count: number, is_sel: boolean, rt_active: boolean)
    local pw, ph = 204, 48
    local x0 = rx - pw
    local y0 = cy - ph * 0.5
    rt_rect(x0, y0, pw, ph, C_STEP, 1.0, rt_active)
    if is_sel then
        rt_rect_outline(x0, y0, pw, ph, C_YELLOW, 2, 0.72, rt_active)
    end
    local ac = if is_sel then C_YELLOW else C_MUTED
    local tc = if is_sel then C_YELLOW else C_WHITE
    rt_text(x0 + 18, y0 + 5, "<", 22, ac, 1.0, true, 1, nil, rt_active)
    rt_text(x0 + pw - 18, y0 + 5, ">", 22, ac, 1.0, true, 1, nil, rt_active)
    rt_text(x0 + pw * 0.5, y0 + 5, detail, 21, tc, 1.0, true, 1, pw - 52, rt_active)

    local count = math.max(2, math.floor(step_count))
    local cur = math.clamp(math.floor(step_idx), 1, count)
    local compact = count > 8
    local act_w = if compact then 11 else 14
    local pip_w = if compact then 5 else 6
    local gap = if compact then 4 else 6
    local rail_w = act_w + (count - 1) * pip_w + (count - 1) * gap
    local px = x0 + (pw - rail_w) * 0.5
    local ny = y0 + ph - 9
    for k = 1, count do
        local kw = if k == cur then act_w else pip_w
        local kc = if k == cur then C_YELLOW else C_PIP_OFF
        rt_rect(px, ny, kw, 4, kc, 1.0, rt_active)
        px += kw + gap
    end
end

-- ---------------------------------------------------------------------------
-- Row builder (4 localized tabs, real GTA VI chars + VIPs, AND-gated perks)
-- ---------------------------------------------------------------------------

local function build_rows(snap: any, engine: any): { any }
    local lang = snap and snap.lang or "en"
    local stats = snap and snap.stats or {}
    local board = snap and snap.leaderboard or {}
    local out = {}

    if AppPhone.tab == 1 then
        table.insert(out, {
            kind = "toggle",
            label = Words.get(lang, "skill_system"),
            value = snap.enabled == true,
            yellow_toggle = true,
            on_select = function()
                if engine and engine.toggle_enabled then
                    engine.toggle_enabled()
                    emit_ui_sfx(if engine.snapshot and engine.snapshot.enabled then "ui_toggle_on" else "ui_toggle_off", engine)
                end
            end,
        })
        table.insert(out, { kind = "info", label = Words.get(lang, "driver_rank"), detail = string.format("#%d/%d", find_player_rank(board), math.max(1, #board)) })
        table.insert(out, { kind = "info", label = Words.get(lang, "best_chain"), detail = format_int(stats.best_chain or 0) })
        table.insert(out, { kind = "info", label = Words.get(lang, "total_banked"), detail = format_int(stats.total_banked or 0) })
        table.insert(out, { kind = "info", label = Words.get(lang, "best_drift"), detail = format_int(stats.best_drift or 0) })
        table.insert(out, { kind = "info", label = Words.get(lang, "top_speed"), detail = string.format("%d km/h", math.floor((stats.max_kmh or 0) + 0.5)) })
        local song_perk = find_perk(snap.perks, "chanson_prouesse")
        local cd = math.max(0, math.floor((snap.skill_song_cd_s or 0) + 0.5))
        local sd = if snap.skill_song_active then "×2"
            elseif not (song_perk and song_perk.unlocked) then Words.get(lang, "locked")
            elseif cd > 0 then string.format("%ds", cd)
            else Words.get(lang, "song_start")
        table.insert(out, {
            kind = "action",
            label = Words.get(lang, "row_song_action"),
            detail = sd,
            accent_detail = (song_perk and song_perk.unlocked == true) and cd == 0,
            on_select = function()
                if engine and engine.trigger_skill_song then
                    engine.trigger_skill_song()
                    emit_ui_sfx("ui_step", engine)
                end
            end,
        })
    elseif AppPhone.tab == 2 then
        local perks = snap.perks or {}
        for i = 1, #perks do
            local p = perks[i]
            local unlocked = p.unlocked == true
            local pid = p.id
            table.insert(out, {
                kind = if unlocked then "toggle" else "locked",
                label = tostring(p.name or pid),
                detail = if not unlocked then format_perk_req(p) else nil,
                value = p.enabled == true,
                yellow_toggle = true,
                on_select = function()
                    if unlocked and engine and engine.toggle_perk then
                        engine.toggle_perk(pid)
                    end
                end,
            })
        end
    elseif AppPhone.tab == 3 then
        local online = snap and snap.online_board
        local has_online = type(online) == "table" and type(online.total) == "table" and type(online.chain) == "table"
        local show_online = has_online and board_use_online
        local mode_lbl = if board_subtab == 2 then Words.get(lang, "board_chain") else Words.get(lang, "board_total")
        table.insert(out, {
            kind = "choice",
            label = Words.get(lang, "board_mode"),
            detail = mode_lbl,
            step_idx = board_subtab,
            step_count = 2,
            on_select = function()
                board_subtab = if board_subtab == 1 then 2 else 1
                last_sig = ""
                emit_ui_sfx("ui_step", engine)
            end,
            on_adjust = function(d: number)
                if d ~= 0 then
                    board_subtab = if board_subtab == 1 then 2 else 1
                    last_sig = ""
                    emit_ui_sfx("ui_step", engine)
                end
            end,
        })
        if has_online then
            local src_lbl = if show_online
                then (Words.get(lang, "board_online") .. " " .. tostring(online.season_id or ""))
                else Words.get(lang, "board_local")
            table.insert(out, {
                kind = "choice",
                label = Words.get(lang, "tab_board"),
                detail = src_lbl,
                step_idx = if show_online then 1 else 2,
                step_count = 2,
                on_select = function()
                    board_use_online = not board_use_online
                    last_sig = ""
                    emit_ui_sfx("ui_step", engine)
                end,
                on_adjust = function(d: number)
                    if d ~= 0 then
                        board_use_online = not board_use_online
                        last_sig = ""
                        emit_ui_sfx("ui_step", engine)
                    end
                end,
            })
        end

        if show_online then
            local list = if board_subtab == 2 then online.chain else online.total
            local my_name = type(online.player_name) == "string" and string.lower(online.player_name) or ""
            for i = 1, #list do
                local e = list[i]
                local dname = tostring(e.display_name or e.name or "Driver")
                local is_me = my_name ~= "" and string.lower(dname) == my_name
                table.insert(out, {
                    kind = "rank",
                    label = string.format("%d. %s", tonumber(e.rank) or i, dname),
                    detail = format_int(tonumber(e.score) or 0),
                    is_player = is_me,
                    is_vip = e.is_vip == true,
                })
            end
        else
            local local_list = if board_subtab == 2 and type(snap.leaderboard_chain) == "table" then snap.leaderboard_chain else board
            for i = 1, #local_list do
                local e = local_list[i]
                local val = if board_subtab == 2 then (e.best_chain or e.score or 0) else (e.total_score or e.score or 0)
                table.insert(out, {
                    kind = "rank",
                    label = string.format("%d. %s", e.rank or i, tostring(e.name or e.tag or "Driver")),
                    detail = format_int(val),
                    is_player = e.is_player == true,
                    is_vip = e.is_vip == true,
                })
            end
        end
    else
        local key_list = if snap and type(snap.toggle_keys) == "table" then snap.toggle_keys else DEFAULT_TOGGLE_KEYS
        local key_lbl = if snap and type(snap.toggle_key_label) == "string" and snap.toggle_key_label ~= ""
            then snap.toggle_key_label
            else Words.key_label(lang, snap and snap.toggle_key or "O")
        local key_idx = math.clamp(math.floor(tonumber(snap and snap.toggle_key_idx) or 1), 1, math.max(1, #key_list))
        table.insert(out, {
            kind = "choice",
            label = Words.get(lang, "toggle_key_label"),
            detail = key_lbl,
            step_idx = key_idx,
            step_count = #key_list,
            on_select = function()
                if engine and engine.cycle_toggle_key then engine.cycle_toggle_key(1) end
            end,
            on_adjust = function(d: number)
                if engine and engine.cycle_toggle_key then engine.cycle_toggle_key(d) end
            end,
        })

        local langs = if snap and type(snap.langs) == "table" and #snap.langs > 0 then snap.langs else { { code = "fr", short = "FR" }, { code = "en", short = "EN" } }
        local l_idx = math.clamp(math.floor(tonumber(snap and snap.lang_idx) or 1), 1, #langs)
        local l_lbl = if snap and type(snap.lang_label) == "string" and snap.lang_label ~= ""
            then snap.lang_label
            else string.upper(lang)
        table.insert(out, {
            kind = "choice",
            label = Words.get(lang, "language_label"),
            detail = l_lbl,
            step_idx = l_idx,
            step_count = #langs,
            on_select = function()
                if engine and engine.cycle_lang then
                    engine.cycle_lang(1)
                elseif engine and engine.set_lang then
                    engine.set_lang(if lang == "en" then "fr" else "en")
                end
            end,
            on_adjust = function(d: number)
                if engine and engine.cycle_lang then
                    engine.cycle_lang(d)
                elseif engine and engine.set_lang then
                    engine.set_lang(if lang == "en" then "fr" else "en")
                end
            end,
        })

        local sfx_steps = if snap and type(snap.sfx_vol_steps) == "table" and #snap.sfx_vol_steps > 0 then snap.sfx_vol_steps else DEFAULT_SFX_STEPS
        local cur_vol = if snap and type(snap.sfx_vol) == "number" then snap.sfx_vol else 0.16
        local vol_idx = if snap and type(snap.sfx_vol_idx) == "number"
            then math.clamp(math.floor(snap.sfx_vol_idx), 1, #sfx_steps)
            else find_sfx_step_idx(cur_vol, sfx_steps)
        local vol_pct = math.floor(cur_vol * 100 + 0.5)
        table.insert(out, {
            kind = "choice",
            label = Words.get(lang, "sfx_vol_label"),
            detail = string.format("%d%%", vol_pct),
            step_idx = vol_idx,
            step_count = #sfx_steps,
            on_select = function()
                if engine and engine.cycle_sfx_vol then
                    if vol_idx >= #sfx_steps and engine.set_sfx_vol then
                        engine.set_sfx_vol(sfx_steps[1])
                    else
                        engine.cycle_sfx_vol(1, true)
                    end
                elseif engine and engine.set_sfx_vol then
                    engine.set_sfx_vol(sfx_steps[(vol_idx % #sfx_steps) + 1])
                end
            end,
            on_adjust = function(d: number)
                if (d < 0 and vol_idx <= 1) or (d > 0 and vol_idx >= #sfx_steps) then
                    return
                end
                if engine and engine.cycle_sfx_vol then
                    engine.cycle_sfx_vol(d)
                elseif engine and engine.set_sfx_vol then
                    engine.set_sfx_vol(sfx_steps[math.clamp(vol_idx + d, 1, #sfx_steps)])
                end
            end,
        })

        local subtle_on = if snap and snap.subtle_sfx == false then false else true
        table.insert(out, {
            kind = "toggle",
            label = Words.get(lang, "subtle_sfx_label"),
            value = subtle_on,
            yellow_toggle = true,
            on_select = function()
                if engine and engine.toggle_subtle_sfx then
                    engine.toggle_subtle_sfx()
                elseif engine and engine.set_subtle_sfx then
                    engine.set_subtle_sfx(not subtle_on)
                end
            end,
        })

        table.insert(out, {
            kind = "toggle",
            label = Words.get(lang, "rumble_label"),
            value = snap.rumble == true,
            on_select = function()
                if engine and engine.set_rumble then
                    engine.set_rumble(not (snap.rumble == true))
                    emit_ui_sfx(if not (snap.rumble == true) then "ui_toggle_on" else "ui_toggle_off", engine)
                end
            end,
        })
        table.insert(out, { kind = "info", label = Words.get(lang, "best_jump"), detail = string.format("%.1f m", stats.best_jump_m or 0) })
        table.insert(out, {
            kind = "action",
            label = Words.get(lang, "reset_records"),
            detail = Words.get(lang, "reset_action"),
            on_select = function()
                if engine and engine.reset_records then
                    engine.reset_records()
                    emit_ui_sfx("ui_back", engine)
                end
            end,
        })
    end
    return out
end

local function make_sig(snap: any): string
    local stats = snap and snap.stats or {}
    local ps = ""
    if snap and type(snap.perks) == "table" then
        for i = 1, #snap.perks do
            local p = snap.perks[i]
            ps ..= (if p.unlocked then "1" else "0") .. (if p.enabled then "1" else "0")
        end
    end
    return string.format("%d:%d:%d:%s:%s:%s:%s:%d:%s:%d:%d:%d:%d:%s:%d:%s",
        AppPhone.tab,
        board_subtab,
        if board_use_online then 1 else 0,
        tostring(snap and snap.enabled),
        tostring(snap and snap.lang),
        tostring(snap and snap.toggle_key),
        tostring(snap and snap.skill_song_active),
        math.floor((snap and snap.skill_song_cd_s or 0) + 0.5),
        tostring(snap and snap.subtle_sfx),
        math.floor(stats.total_banked or 0),
        math.floor((snap and snap.sfx_vol or 0.16) * 100),
        if snap and snap.rumble then 1 else 0,
        tonumber(snap and snap.story_chapter) or 1,
        ps,
        snap and snap.leaderboard and #snap.leaderboard or 0,
        tostring(snap and snap.online_board and snap.online_board.updated_at or 0)
    )
end

-- ---------------------------------------------------------------------------
-- Render entire Horizon UI into the 690x1206 3D handset render target
-- ---------------------------------------------------------------------------

function AppPhone.render_frame(snap: any)
    last_sprite_count = 0
    local rt_active = (rt ~= nil and has_natives())
    if rt_active then
        pcall(vise.native.call, N_SET_RT, "i32->", (rt :: RtState).id)
    end

    local lang = snap and snap.lang or "en"

    -- 1. Full-screen animated dark gradient (1 sprite)
    local wave = 0.5 + 0.5 * math.sin(anim_t * 0.85)
    local gt = {
        math.floor(235 + 20 * wave),
        math.floor(235 + 15 * wave),
        math.floor(245 - 10 * wave),
    }
    if loaded_pics.grad ~= nil then
        emit_sprite("grad", 0, 0, RT_W, RT_H, gt, 1.0, 0, 0, 1, 1, rt_active)
    else
        rt_rect(0, 0, RT_W, RT_H, C_BG, 1.0, rt_active)
    end

    -- 2. Status bar (clock + battery)
    local clock_txt = tostring(snap and snap.clock_str or "16:30")
    rt_text(44, 62, clock_txt, 25, C_WHITE, 0.94, true, 0, 160, rt_active)
    rt_rect_outline(602, 70, 42, 22, C_WHITE, 2, 0.65, rt_active)
    rt_rect(606, 74, 28, 14, C_WHITE, 0.92, rt_active)

    -- 3. Header: "< Home" + animated ForzaVICE logo + gleam + single yellow underline
    local back_txt = Words.get(lang, "back_home")
    rt_text(44, 114, back_txt, 23, C_YELLOW, 0.96, false, 0, 260, rt_active)

    local breath = 0.5 + 0.5 * math.sin(anim_t * 2.1)
    local l_scale = 0.985 + 0.03 * breath
    local lw = 286 * l_scale
    local lh = 61 * l_scale
    local lx = 44
    local ly = 148
    if loaded_pics.logo ~= nil then
        emit_sprite("logo", lx, ly, lw, lh, C_WHITE, 0.92 + 0.08 * breath, 0, 0, 1, 1, rt_active)
    else
        rt_text(lx, ly + 8, "FORZAVICE", 44, C_YELLOW, 0.98, true, 0, 320, rt_active)
    end
    local cycle = (anim_t % 4.2) / 4.2
    if cycle < 0.28 then
        local sp = cycle / 0.28
        local gx = lx + (lw + 32) * sp - 24
        if gx >= lx and gx <= lx + lw - 10 then
            rt_rect(gx, ly + 4, 20, lh - 8, C_WHITE, math.sin(sp * math.pi) * 0.22, rt_active)
        end
    end
    rt_rect(lx, ly + lh + 6, 72 + 44 * breath, 5, C_YELLOW, 0.78 + 0.22 * breath, rt_active)

    -- 4. 4-tab segmented pill bar (y=234..298)
    local pad_x = 34
    local seg_w = RT_W - pad_x * 2
    local seg_y = 234
    local seg_h = 64
    rt_rect(pad_x, seg_y, seg_w, seg_h, C_CARD, 1.0, rt_active)
    local cell_w = (seg_w - 8) / 4
    for i = 1, 4 do
        local cx0 = pad_x + 4 + (i - 1) * cell_w
        local active = (i == AppPhone.tab)
        if active then
            rt_rect(cx0, seg_y + 4, cell_w, seg_h - 8, C_SEG_ACT, 1.0, rt_active)
        end
        local col = if active then C_WHITE else C_MUTED
        rt_text(cx0 + cell_w * 0.5, seg_y + 18, tab_label(i, lang), 21, col, 1.0, active, 1, cell_w - 10, rt_active)
    end

    -- 5. Inset grouped card (y=320..1130) — capped to 7 visible rows so sprites <= 320!
    local card_x = pad_x
    local card_y = 320
    local card_w = seg_w
    local card_h = 810
    rt_rect(card_x, card_y, card_w, card_h, C_CARD, 1.0, rt_active)

    local n = #rows_cache
    local vis = 7
    local row_h = math.floor(card_h / vis)
    local sel = math.clamp(tab_selected[AppPhone.tab] or 1, 1, math.max(1, n))
    local scr = tab_scroll[AppPhone.tab] or 0
    if sel <= scr then
        scr = math.max(0, sel - 1)
    elseif sel > scr + vis then
        scr = sel - vis
    end
    tab_scroll[AppPhone.tab] = scr

    local last_i = math.min(n, scr + vis)
    local ry = card_y
    for i = scr + 1, last_i do
        local row = rows_cache[i]
        local is_sel = (i == sel) and (row.kind ~= "info")
        local is_player = row.is_player == true

        if is_sel then
            rt_rect(card_x + 8, ry + 6, card_w - 16, row_h - 12, C_SEL, 1.0, rt_active)
        elseif is_player then
            rt_rect(card_x + 8, ry + 6, card_w - 16, row_h - 12, { 42, 36, 14 }, 1.0, rt_active)
            rt_rect(card_x + 8, ry + 18, 6, row_h - 36, C_YELLOW, 1.0, rt_active)
        end

        local cy = ry + row_h * 0.5
        local lbl_col = if is_player then C_YELLOW elseif row.kind == "locked" then C_MUTED else C_WHITE
        local max_lbl_w = if row.kind == "choice" then 340 elseif row.kind == "toggle" then 470 else 380
        local lbl_y = cy - 17
        rt_text(card_x + 28, lbl_y, tostring(row.label or ""), 24, lbl_col, 1.0, is_player or is_sel, 0, max_lbl_w, rt_active)

        local rx = card_x + card_w - 28
        if row.kind == "toggle" then
            rt_toggle(rx, cy, row.value == true, row.yellow_toggle, rt_active)
        elseif row.kind == "choice" and type(row.step_count) == "number" and row.step_count > 1 then
            rt_stepped_control(rx, cy, tostring(row.detail or ""), row.step_idx or 1, row.step_count, is_sel, rt_active)
        elseif type(row.detail) == "string" and row.detail ~= "" then
            local dc = if row.accent_detail or is_player then C_YELLOW elseif row.kind == "choice" then C_WHITE else C_MUTED
            rt_text(rx, cy - 16, row.detail, 22, dc, 0.96, is_player or row.accent_detail == true, 2, 200, rt_active)
        end

        if i < last_i then
            rt_rect(card_x + 28, ry + row_h - 1, card_w - 56, 1, C_LINE, 0.8, rt_active)
        end
        ry += row_h
    end

    -- Minimal scroll indicator for 16-driver leaderboard
    if n > vis then
        local sh = card_h * (vis / n)
        local sy = card_y + card_h * (scr / n)
        rt_rect(card_x + card_w - 8, sy, 4, math.max(36, sh), C_WHITE, 0.35, rt_active)
    end

    -- 6. Native home bar pill
    rt_rect((RT_W - 220) * 0.5, 1164, 220, 8, C_WHITE, 0.42, rt_active)

    if rt_active then
        pcall(vise.native.call, N_SET_RT, "i32->", 0)
    end
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

function AppPhone.init()
    in_ours = false
    AppPhone.visible = false
    overlay_claimed = false
    offline_override = false
    anim_t = 0.0
    last_sprite_count = 0
end

function AppPhone.set_screen_rect(_rx: number, _ry: number, _rw: number, _rh: number)
    -- Kept as harmless no-op for QA mailbox compatibility (3D handset RT has exact UV mesh).
end

function AppPhone.set_selected_row(idx: number)
    local n = #rows_cache
    if n > 0 then
        tab_selected[AppPhone.tab] = math.clamp(math.floor(idx), 1, n)
    else
        tab_selected[AppPhone.tab] = math.max(1, math.floor(idx))
    end
end

function AppPhone.set_visible(on: boolean, allow_offline: boolean?, snap: any?)
    local want = on == true
    if want then
        if allow_offline == true then
            offline_override = true
            in_ours = true
            AppPhone.visible = true
            last_sig = ""
        elseif phone_is_open(snap) then
            offline_override = false
            enter_screen()
        else
            leave_screen()
        end
    else
        leave_screen()
    end
end

function AppPhone.toggle(allow_offline: boolean?, snap: any?)
    AppPhone.set_visible(not AppPhone.visible, allow_offline, snap)
end

function AppPhone.set_tab(tab_name_or_idx: string | number)
    local idx = AppPhone.tab
    if type(tab_name_or_idx) == "number" then
        idx = math.clamp(math.floor(tab_name_or_idx), 1, #TABS)
    elseif type(tab_name_or_idx) == "string" then
        local lower = string.lower(tab_name_or_idx)
        for i = 1, #TABS do
            if TABS[i] == lower then
                idx = i
                break
            end
        end
    end
    if idx ~= AppPhone.tab then
        AppPhone.tab = idx
        last_sig = ""
    end
end

function AppPhone.step_tab(delta: number, engine: any?)
    AppPhone.set_tab(((AppPhone.tab - 1 + delta) % #TABS) + 1)
    emit_ui_sfx("ui_tab", engine)
end

function AppPhone.is_registered(): boolean
    return claim ~= nil and claim.app_id ~= nil
end

function AppPhone.is_open(): boolean
    return AppPhone.visible == true and (in_ours == true or offline_override == true)
end

-- Returns prompt state for native bottom-right HUD prompts (zero native calls inside render thread!).
local cached_home_active = false
function AppPhone.get_prompt_state(): { open: boolean, using_pad: boolean, has_adjust: boolean, has_select: boolean, home_active: boolean }
    local open = AppPhone.is_open()
    local has_adjust = false
    local has_select = false
    if open and #rows_cache > 0 then
        local sel = math.clamp(tab_selected[AppPhone.tab] or 1, 1, #rows_cache)
        local row = rows_cache[sel]
        if row ~= nil then
            has_adjust = type(row.on_adjust) == "function"
            has_select = type(row.on_select) == "function"
        end
    end
    return {
        open = open,
        using_pad = last_input_pad,
        has_adjust = has_adjust,
        has_select = has_select,
        home_active = cached_home_active,
    }
end

function AppPhone.step(dt: number, snap: any, engine: any)
    local safe_dt = if type(dt) == "number" and dt > 0 and dt < 0.25 then dt else (1 / 60)
    anim_t += safe_dt

    if claim == nil then
        reg_retry_accum += safe_dt
        if not reg_warned or reg_retry_accum >= 2.0 then
            reg_retry_accum = 0.0
            ensure_registered()
        end
    end

    -- Monitor home_active & home_clear_generation
    if vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" then
        if type(vise.gameui.phone.screen_state) == "function" then
            local ok_s, st = pcall(vise.gameui.phone.screen_state)
            if ok_s and type(st) == "table" then
                cached_home_active = (st.home_active == true)
                local cg = tonumber(st.home_clear_generation) or -1
                if last_home_clear_gen >= 0 and cg ~= last_home_clear_gen and in_ours and not offline_override then
                    leave_screen("home returned")
                end
                last_home_clear_gen = cg
            end
        end
    end

    -- Dedicated custom tile launch detection strictly via app_poll(app_id) (NEVER collides with Messages!)
    if not in_ours and claim ~= nil and claim.app_id ~= nil then
        if count_launches() > 0 and phone_is_open(snap) then
            enter_screen("app_poll")
            emit_ui_sfx("ui_tab", engine)
        end
    elseif in_ours and not offline_override then
        local ev_res = poll_uievents_while_open()
        if ev_res ~= nil then
            emit_ui_sfx("ui_back", engine)
            leave_screen(ev_res)
            return
        end
    end

    if in_ours and not offline_override then
        if not phone_is_open(snap) and has_gameui() then
            leave_screen("phone closed")
            return
        end
        hold_navigation()
        local ent = locate_handset()
        if ent ~= nil then
            ensure_rt(ent)
        end
    end

    if not AppPhone.visible then
        return
    end

    -- Sync row list
    local sig = make_sig(snap)
    if sig ~= last_sig then
        last_sig = sig
        rows_cache = build_rows(snap, engine)
        local cur = tab_selected[AppPhone.tab] or 1
        tab_selected[AppPhone.tab] = math.clamp(cur, 1, math.max(1, #rows_cache))
    end

    -- Input navigation (tracks keyboard vs gamepad for native bottom-right prompts)
    if open_guard_ticks > 0 then
        open_guard_ticks -= 1
        AppPhone.render_frame(snap)
        return
    end
    local k_back = vise.input.just_pressed("BACKSPACE") or vise.input.just_pressed("R")
    local p_back = vise.input.pad_just_pressed("B")
    if k_back or p_back then
        last_input_pad = p_back and not k_back
        emit_ui_sfx("ui_back", engine)
        leave_screen("key back")
        return
    end
    local k_ql, p_lb = vise.input.just_pressed("Q"), vise.input.pad_just_pressed("LB")
    local k_er, p_rb = vise.input.just_pressed("E"), vise.input.pad_just_pressed("RB")
    if k_ql or p_lb then
        last_input_pad = p_lb and not k_ql
        AppPhone.step_tab(-1, engine)
    elseif k_er or p_rb then
        last_input_pad = p_rb and not k_er
        AppPhone.step_tab(1, engine)
    end

    local n = #rows_cache
    if n > 0 then
        local sel = math.clamp(tab_selected[AppPhone.tab] or 1, 1, n)
        local k_up, p_up = vise.input.just_pressed("UP"), vise.input.pad_just_pressed("DPAD_UP")
        local k_dn, p_dn = vise.input.just_pressed("DOWN"), vise.input.pad_just_pressed("DPAD_DOWN")
        local k_lt, p_lt = vise.input.just_pressed("LEFT"), vise.input.pad_just_pressed("DPAD_LEFT")
        local k_rt, p_rt = vise.input.just_pressed("RIGHT"), vise.input.pad_just_pressed("DPAD_RIGHT")
        local k_ok, p_ok = vise.input.just_pressed("ENTER"), vise.input.pad_just_pressed("A")
        if k_up or p_up then
            last_input_pad = p_up and not k_up
            sel = if sel > 1 then sel - 1 else n
            emit_ui_sfx("ui_focus", engine)
        elseif k_dn or p_dn then
            last_input_pad = p_dn and not k_dn
            sel = if sel < n then sel + 1 else 1
            emit_ui_sfx("ui_focus", engine)
        elseif k_lt or p_lt then
            last_input_pad = p_lt and not k_lt
            local r = rows_cache[sel]
            if r and r.on_adjust then r.on_adjust(-1) end
        elseif k_rt or p_rt then
            last_input_pad = p_rt and not k_rt
            local r = rows_cache[sel]
            if r and r.on_adjust then r.on_adjust(1) end
        elseif k_ok or p_ok then
            last_input_pad = p_ok and not k_ok
            local r = rows_cache[sel]
            if r and r.on_select then r.on_select() end
        end
        tab_selected[AppPhone.tab] = sel
    end

    -- Draw directly onto 3D handset render target (690x1206)
    AppPhone.render_frame(snap)
end

-- 2D overlay draw intentionally removed: Horizon renders 100% on the 3D handset RT!
function AppPhone.draw(_snap: any)
    -- no-op
end

function AppPhone.unload()
    leave_screen()
    if claim ~= nil then
        if claim.app_id ~= nil and vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.app_remove) == "function" then
            pcall(vise.gameui.phone.app_remove, claim.app_id)
        end
        if claim.stock_id ~= nil then
            ClonePool.release(claim.key)
        end
        claim = nil
    end
    if vise and type(vise.gameui) == "table" and type(vise.gameui.picture_release) == "function" then
        for _, pic in loaded_pics do
            pcall(vise.gameui.picture_release, pic.key)
        end
    end
    table.clear(loaded_pics)
    pics_attempted = false
    claim_attempted = false
    reg_warned = false
    reg_retry_accum = 0.0
end

function AppPhone.destroy()
    AppPhone.unload()
end

return AppPhone
