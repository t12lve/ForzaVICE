--!nocheck
-- ForzaVICE v2.0 Authentic Forza Horizon Skill HUD.
-- 10 idiomatic languages via Words.get (zero hardcoded FR/EN strings).
-- Extended Unicode (> 0x00FF: pl/tr/ru) bypasses Latin-1 custom TTF -> ui.draw_text_px.
-- Authentic palette: #F6DB12 Yellow, #FFFFFF White, #121316 Charcoal, #E62E2D Red (break only).
-- ZERO native calls inside draw(). Scaled proportionally from 1080p.

local ok_rc, RingCanvas = pcall(require, "@/ring_canvas")
if not ok_rc then
    RingCanvas = require("forzavice/ring_canvas")
end

local ok_w, Words = pcall(require, "@/words")
if not ok_w then
    Words = require("forzavice/words")
end

local Hud = {}
local ui = vise.ui

local H0 = 1080.0
local FONT_BOLD = "@/assets/fonts/Archivo-Bold.ttf"
local ICON_DIR = "@/assets/icons/"

local YELLOW = { 0.965, 0.859, 0.071 }    -- #F6DB12
local WHITE = { 1.000, 1.000, 1.000 }     -- #FFFFFF
local CHARCOAL = { 0.071, 0.075, 0.086 }  -- #121316
local SMOKED = { 0.078, 0.086, 0.102 }    -- #14161A @ 0.72
local RED = { 0.902, 0.180, 0.176 }       -- #E62E2D (break ONLY)
local POLICE_RED = { 0.949, 0.141, 0.169 }  -- #F2242B (pursuit siren red)
local POLICE_BLUE = { 0.078, 0.478, 1.000 } -- #147AFF (pursuit siren blue)

-- Zero-alloc color selector: returns (primary, opposite, fg_on_primary, pulse_alpha)
local function active_palette(pursuit: boolean): ({ number }, { number }, { number }, number)
    if not pursuit then
        return YELLOW, YELLOW, CHARCOAL, 1.0
    end
    local is_red, boost = RingCanvas.police_strobe(clock_s)
    if is_red then
        return POLICE_RED, POLICE_BLUE, WHITE, boost
    else
        return POLICE_BLUE, POLICE_RED, WHITE, boost
    end
end

-- Comprehensive lowercase -> uppercase UTF-8 map (FR/ES/DE/IT/PT/NL/PL/TR/RU)
local UTF8_UPPER_MAP = {
    -- Latin-1 accented
    { "é", "É" }, { "è", "È" }, { "ê", "Ê" }, { "ë", "Ë" },
    { "à", "À" }, { "â", "Â" }, { "ä", "Ä" }, { "ã", "Ã" }, { "á", "Á" },
    { "ç", "Ç" }, { "ñ", "Ñ" }, { "ß", "SS" },
    { "î", "Î" }, { "ï", "Ï" }, { "í", "Í" }, { "ì", "Ì" },
    { "ô", "Ô" }, { "ö", "Ö" }, { "õ", "Õ" }, { "ó", "Ó" }, { "ò", "Ò" },
    { "ù", "Ù" }, { "û", "Û" }, { "ü", "Ü" }, { "ú", "Ú" },
    { "ÿ", "Ÿ" }, { "œ", "Œ" }, { "æ", "Æ" },
    -- Polish
    { "ą", "Ą" }, { "ć", "Ć" }, { "ę", "Ę" }, { "ł", "Ł" },
    { "ń", "Ń" }, { "ś", "Ś" }, { "ź", "Ź" }, { "ż", "Ż" },
    -- Turkish
    { "ğ", "Ğ" }, { "ş", "Ş" }, { "ı", "I" },
    -- Russian Cyrillic
    { "а", "А" }, { "б", "Б" }, { "в", "В" }, { "г", "Г" }, { "д", "Д" },
    { "е", "Е" }, { "ё", "Ё" }, { "ж", "Ж" }, { "з", "З" }, { "и", "И" },
    { "й", "Й" }, { "к", "К" }, { "л", "Л" }, { "м", "М" }, { "н", "Н" },
    { "о", "О" }, { "п", "П" }, { "р", "Р" }, { "с", "С" }, { "т", "Т" },
    { "у", "У" }, { "ф", "Ф" }, { "х", "Х" }, { "ц", "Ц" }, { "ч", "Ч" },
    { "ш", "Ш" }, { "щ", "Щ" }, { "ъ", "Ъ" }, { "ы", "Ы" }, { "ь", "Ь" },
    { "э", "Э" }, { "ю", "Ю" }, { "я", "Я" },
}

local function sanitize_glyphs(text: string): string
    local out = string.gsub(text, "—", "-")
    out = string.gsub(out, "–", "-")
    out = string.gsub(out, "…", "...")
    out = string.gsub(out, "’", "'")
    out = string.gsub(out, "‘", "'")
    return out
end

-- Detects any UTF-8 codepoint > 0x00FF (Polish, Turkish, Cyrillic, etc.)
-- so strings outside Latin-1 bypass custom Archivo TTF and use ui.draw_text_px.
function Hud.has_extended_unicode(text: string): boolean
    local len = #text
    local i = 1
    while i <= len do
        local b = string.byte(text, i)
        if b < 0x80 then
            i += 1
        elseif b >= 0xC0 and b <= 0xC3 then
            -- 2-byte UTF-8: U+0080..U+00FF (Latin-1 Supplement)
            i += 2
        else
            -- Any sequence representing U+0100+ (Polish, Turkish, Cyrillic, etc.)
            return true
        end
    end
    return false
end

function Hud.utf8_upper(text: string, lang: string?): string
    local out = sanitize_glyphs(text)
    if lang == "tr" then
        out = string.gsub(out, "i", "İ")
    end
    out = string.upper(out)
    for i = 1, #UTF8_UPPER_MAP do
        local pair = UTF8_UPPER_MAP[i]
        out = string.gsub(out, pair[1], pair[2])
    end
    return out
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

local function format_mmss(sec: number): string
    local total = math.max(0, math.floor((sec or 0) + 0.5))
    local m = math.floor(total / 60)
    local ss = total % 60
    return string.format("%02d:%02d", m, ss)
end

local font_cache: { [number]: number? } = {}
local clock_s = 0.0

type QueuedSkill = {
    id: number,
    icon: string,
    label: string,
    right: string,
}

local fifo: { QueuedSkill } = {}
local seen_toast_ids: { [number]: boolean } = {}
local current_skill: QueuedSkill? = nil
local current_age = 0.0
local outgoing_skill: QueuedSkill? = nil
local outgoing_age = 0.0
local OUTGOING_DUR = 0.18
local was_chain_active = false

function Hud.reset_queue()
    table.clear(fifo)
    table.clear(seen_toast_ids)
    current_skill = nil
    current_age = 0.0
    outgoing_skill = nil
    outgoing_age = 0.0
end

local function get_font(px_1080: number, s: number): number?
    local q = math.clamp(math.floor(px_1080 * s + 0.5), 8, 96)
    local cached = font_cache[q]
    if cached ~= nil then
        return cached
    end
    if type(ui.load_font) ~= "function" then
        return nil
    end
    local ok, handle = pcall(ui.load_font, FONT_BOLD, q)
    if ok and type(handle) == "number" then
        font_cache[q] = handle
        return handle
    end
    return nil
end

local function measure_bold(txt: string, px_1080: number, s: number): (number, number)
    local use_ext = Hud.has_extended_unicode(txt)
    if not use_ext then
        local f = get_font(px_1080, s)
        if f and type(ui.measure_text) == "function" then
            local w, h = ui.measure_text(txt, f)
            if w > 0 then
                return w, h
            end
        end
    end
    if type(ui.measure_text_px) == "function" then
        local w, h = ui.measure_text_px(txt, px_1080 * s, 2)
        if w > 0 then
            return w, h
        end
    end
    return #txt * px_1080 * s * 0.52, px_1080 * s
end

-- Draws text aligned horizontally: 0 = left, 1 = center, 2 = right.
-- Extended Unicode (> 0x00FF) always bypasses custom Latin-1 TTF.
local function draw_bold(x: number, y: number, txt: string, px_1080: number, s: number, col: { number }, a: number, align: number?, shadow: boolean?)
    if txt == "" then
        return
    end
    local alpha = math.clamp(a, 0, 1)
    if alpha <= 0.01 then
        return
    end
    local al = align or 0
    local sz = px_1080 * s
    local tw, _ = measure_bold(txt, px_1080, s)
    local dx = if al == 1 then x - tw * 0.5 elseif al == 2 then x - tw else x

    local used_font = false
    if not Hud.has_extended_unicode(txt) then
        local f = get_font(px_1080, s)
        if f and type(ui.push_font) == "function" then
            used_font = ui.push_font(f)
        end
    end
    if used_font then
        if shadow then
            ui.draw_text(dx + 1.5 * s, y + 2.0 * s, txt, 0, 0, 0, alpha * 0.72)
        end
        ui.draw_text(dx, y, txt, col[1], col[2], col[3], alpha)
        ui.pop_font()
    else
        if shadow then
            ui.draw_text_px(x + 1.5 * s, y + 2.0 * s, txt, sz, 0, 0, 0, alpha * 0.72, 2, al)
        end
        if not ui.draw_text_px(x, y, txt, sz, col[1], col[2], col[3], alpha, 2, al) then
            ui.draw_text(dx, y, txt, col[1], col[2], col[3], alpha)
        end
    end
end

local function draw_icon(name: string, x: number, y: number, size: number, col: { number }, a: number): boolean
    if type(ui.draw_image) ~= "function" then
        return false
    end
    local ok, drawn = pcall(ui.draw_image, ICON_DIR .. name .. ".png", x, y, size, size, col[1], col[2], col[3], math.clamp(a, 0, 1))
    return ok and drawn == true
end

local function ease_out_back(t: number): number
    local x = math.clamp(t, 0, 1)
    local c1 = 1.70158
    local c3 = c1 + 1.0
    local xm = x - 1.0
    return 1.0 + c3 * xm * xm * xm + c1 * xm * xm
end

local function hold_duration_for_queue(q_len: number): number
    if q_len >= 4 then
        return 0.40
    elseif q_len >= 2 then
        return 0.58
    else
        return 1.10
    end
end

function Hud.step_queue(dt: number, snap: any)
    if snap == nil then
        return
    end
    local safe_dt = if type(dt) == "number" and dt > 0 and dt < 0.25 then dt else (1 / 60)
    local lang = snap.lang or "en"

    local active = snap.chain_active == true
    if not active and was_chain_active then
        Hud.reset_queue()
    end
    was_chain_active = active

    local toasts = snap.toasts
    if type(toasts) == "table" then
        for i = 1, #toasts do
            local t = toasts[i]
            local tid = tonumber(t.id) or 0
            if tid > 0 and not seen_toast_ids[tid] then
                seen_toast_ids[tid] = true
                local is_saved = (t.skill_id == "second_chance") or (type(t.badge_text) == "string" and t.badge_text ~= "")
                local right_str = if is_saved
                    then Hud.utf8_upper(tostring(t.badge_text or Words.get(lang, "saved_badge")), lang)
                    else format_int(t.points or 0)
                local entry: QueuedSkill = {
                    id = tid,
                    icon = tostring(t.icon or "combo"),
                    label = Hud.utf8_upper(tostring(t.label or t.skill_id or "SKILL"), lang),
                    right = right_str,
                }
                table.insert(fifo, entry)
            end
        end
    end

    if outgoing_skill ~= nil then
        outgoing_age += safe_dt
        if outgoing_age >= OUTGOING_DUR then
            outgoing_skill = nil
            outgoing_age = 0.0
        end
    end

    if current_skill == nil then
        if #fifo > 0 then
            current_skill = table.remove(fifo, 1)
            current_age = 0.0
        end
    else
        current_age += safe_dt
        local hold_s = hold_duration_for_queue(#fifo)
        if #fifo > 0 and current_age >= hold_s then
            outgoing_skill = current_skill
            outgoing_age = 0.0
            current_skill = table.remove(fifo, 1)
            current_age = 0.0
        elseif #fifo == 0 and current_age >= 1.65 then
            outgoing_skill = current_skill
            outgoing_age = 0.0
            current_skill = nil
            current_age = 0.0
        end
    end
end

local function draw_skill_capsule(cx: number, cy: number, s: number, item: QueuedSkill, alpha: number, scale: number, pursuit: boolean)
    if alpha <= 0.01 then
        return
    end
    local cap_h = 27 * s * scale
    local ico_sz = 16 * s * scale
    local pad_l = 10 * s * scale
    local pad_mid = 10 * s * scale
    local pad_r = 11 * s * scale

    -- Static font sizes (14 & 15) — NEVER multiply by animated `scale`, which would call
    -- ui.load_font() for dozens of sizes and rebuild the DX12 ImGui font atlas mid-gameplay!
    local lw, lh = measure_bold(item.label, 14, s)
    local rw, rh = measure_bold(item.right, 15, s)

    local left_w = pad_l + ico_sz + 6 * s * scale + lw + pad_mid
    local right_w = pad_mid + rw + pad_r
    local total_w = left_w + right_w
    local x0 = cx - total_w * 0.5
    local y0 = cy - cap_h * 0.5

    local pri, opp, fg_pri, pulse = active_palette(pursuit)
    local p_alpha = alpha * (if pursuit then (0.88 + 0.12 * pulse) else 0.98)

    ui.draw_rect(x0 + left_w - 2 * s, y0, right_w + 2 * s, cap_h, SMOKED[1], SMOKED[2], SMOKED[3], 0.76 * alpha, 3 * s)
    ui.draw_rect(x0, y0, left_w, cap_h, pri[1], pri[2], pri[3], p_alpha, 3 * s)
    ui.draw_rect(x0 + left_w - 4 * s, y0, 4 * s, cap_h, pri[1], pri[2], pri[3], p_alpha, 0)
    if pursuit then
        -- Opposite-color police siren accent bar on right tip (Red <-> Blue counter-flash)
        ui.draw_rect(x0 + total_w - 3 * s, y0, 3 * s, cap_h, opp[1], opp[2], opp[3], 0.95 * alpha, 1.5 * s)
    end

    if not draw_icon(item.icon, x0 + pad_l, cy - ico_sz * 0.5, ico_sz, fg_pri, alpha) then
        ui.draw_rect(x0 + pad_l + 3 * s, cy - 4 * s, 8 * s, 8 * s, fg_pri[1], fg_pri[2], fg_pri[3], alpha, 2 * s)
    end
    draw_bold(x0 + pad_l + ico_sz + 6 * s * scale, cy - lh * 0.5, item.label, 14, s, fg_pri, alpha, 0, pursuit)
    draw_bold(x0 + left_w + right_w - pad_r, cy - rh * 0.5, item.right, 15, s, WHITE, alpha, 2, false)
end

local function draw_skill_song_header(cx: number, top_y: number, s: number, snap: any, chain_active: boolean): number
    local lang = snap.lang or "en"
    local pursuit = snap.in_pursuit == true
    local pri, opp, fg_pri, _ = active_palette(pursuit)
    local hb = RingCanvas.heartbeat(clock_s)
    local ico_base = 44 * s
    local ico_sz = ico_base * (1.0 + 0.18 * hb)
    local ico_cy = top_y + ico_base * 0.5

    if hb > 0.35 then
        local ripple_r = (24 + (hb - 0.35) * 14) * s
        ui.draw_rect_outline(
            cx - ripple_r, ico_cy - ripple_r, ripple_r * 2, ripple_r * 2,
            pri[1], pri[2], pri[3], (hb - 0.35) * 0.55, ripple_r, math.max(1.0, 1.4 * s)
        )
    end

    if not draw_icon("skillsong_fh", cx - ico_sz * 0.5, ico_cy - ico_sz * 0.5, ico_sz, if pursuit then opp else WHITE, 1.0) then
        draw_icon("radio", cx - ico_sz * 0.4, ico_cy - ico_sz * 0.4, ico_sz * 0.8, pri, 1.0)
    end

    local lbl = Hud.utf8_upper(Words.get(lang, "skillsong_title"), lang)
    local time_str = format_mmss(snap.skill_song_left_s or 0)
    local lbl_y = top_y + ico_base + 5 * s

    if chain_active then
        local w_lbl, _ = measure_bold(lbl, 14, s)
        local w_gap = 8 * s
        local w_tim, _ = measure_bold(time_str, 14, s)
        local start_x = cx - (w_lbl + w_gap + w_tim) * 0.5
        draw_bold(start_x, lbl_y, lbl, 14, s, WHITE, 1.0, 0, true)
        draw_bold(start_x + w_lbl + w_gap, lbl_y, time_str, 14, s, pri, 1.0, 0, true)
        return lbl_y + 22 * s
    else
        local full = lbl .. "  " .. time_str
        local tw, th = measure_bold(full, 13, s)
        local rw, rh = tw + 22 * s, 22 * s
        local rx, ry = cx - rw * 0.5, lbl_y
        ui.draw_rect(rx, ry, rw, rh, pri[1], pri[2], pri[3], 0.96, 3 * s)
        draw_bold(cx, ry + (rh - th) * 0.5, full, 13, s, fg_pri, 1.0, 1, pursuit)
        return ry + rh + 6 * s
    end
end

local function draw_chain_hud(vw: number, s: number, snap: any, start_y: number)
    local cx = vw * 0.5
    local mult = snap.multiplier or 1
    local pursuit = snap.in_pursuit == true
    local _pri, opp, fg_pri, pulse = active_palette(pursuit)
    local disp_score = math.max(0, snap.display_score or snap.base_score or 0)
    local score_str = format_int(disp_score)
    local mult_str = string.format("x%.1f", mult)

    local badge_h = 46 * s
    local badge_w = badge_h * RingCanvas.aspect()
    local gap = 10 * s
    local score_w, score_h = measure_bold(score_str, 46, s)
    local total_row_w = score_w + gap + badge_w
    local row_cy = start_y + badge_h * 0.5
    local left_x = cx - total_row_w * 0.5

    -- In pursuit: score flashes opposite siren color to badge (Blue <-> Red lightbar effect!)
    local score_col = if pursuit then opp else YELLOW
    draw_bold(left_x, row_cy - score_h * 0.5, score_str, 46, s, score_col, if pursuit then (0.86 + 0.14 * pulse) else 1.0, 0, true)

    local badge_cx = left_x + score_w + gap + badge_w * 0.5
    RingCanvas.draw(ui, badge_cx, row_cy, badge_h, snap)
    local m_px = if mult >= 10 then 23 else 25
    -- Static font size (never multiply by animated RingCanvas.scale() to avoid DX12 font-atlas rebuild stutters!)
    local _, mh = measure_bold(mult_str, m_px, s)
    draw_bold(badge_cx, row_cy - mh * 0.5, mult_str, m_px, s, fg_pri, 1.0, 1, pursuit)

    local cap_cy = start_y + badge_h + 22 * s
    if outgoing_skill ~= nil then
        local p = math.clamp(outgoing_age / OUTGOING_DUR, 0.0, 1.0)
        draw_skill_capsule(cx, cap_cy + p * 20 * s, s, outgoing_skill, 1.0 - p, 1.0 - p * 0.05, pursuit)
    end
    if current_skill ~= nil then
        local in_p = math.min(1.0, current_age / 0.16)
        local pop = 0.92 + 0.08 * ease_out_back(in_p)
        local a = math.clamp(current_age / 0.09, 0.0, 1.0)
        draw_skill_capsule(cx, cap_cy, s, current_skill, a, pop, pursuit)
    end
end

local function draw_banner(vw: number, s: number, snap: any, y_top: number)
    local b = snap.banner
    if type(b) ~= "table" then
        return
    end
    local kind = tostring(b.kind or "")
    if kind == "toggle" then
        return
    end
    local lang = snap.lang or "en"
    local pursuit = snap.in_pursuit == true
    local pri, _opp, _fg, _ = active_palette(pursuit)
    local age = b.age_s or 0.0
    local max_dur = if kind == "break" then 1.0 elseif kind == "bank" or kind == "record" then 1.6 else (b.duration_s or 1.6)
    local dur = math.min(max_dur, b.duration_s or max_dur)
    if age >= dur then
        return
    end

    local _in_p = ease_out_back(math.min(1.0, age / 0.18))
    local out_p = math.clamp((dur - age) / 0.25, 0.0, 1.0)
    local alpha = math.clamp(age / 0.08, 0.0, 1.0) * out_p
    local cx = vw * 0.5

    if kind == "break" then
        local shake = math.sin(age * 62.0) * math.exp(-age * 9.0) * 14.0 * s
        local title = Hud.utf8_upper(Words.get(lang, "break_title"), lang)
        draw_bold(cx + shake, y_top + 12 * s, title, 34, s, RED, alpha, 1, true)
    elseif kind == "bank" or kind == "record" then
        local pts = tonumber(b.points) or 0
        local lbl = Hud.utf8_upper(Words.get(lang, if kind == "record" then "record_title" else "bank_title"), lang)
        if pts > 0 then
            draw_bold(cx, y_top + 4 * s, format_int(pts), 52, s, pri, alpha, 1, true)
            draw_bold(cx, y_top + 56 * s, lbl, 15, s, WHITE, alpha, 1, true)
        else
            draw_bold(cx, y_top + 18 * s, lbl, 28, s, pri, alpha, 1, true)
        end
    else
        local title = Hud.utf8_upper(sanitize_glyphs(tostring(b.title or "")), lang)
        local sub = sanitize_glyphs(tostring(b.subtitle or ""))
        if title ~= "" then
            draw_bold(cx, y_top + 10 * s, title, 22, s, pri, alpha, 1, true)
        end
        if sub ~= "" then
            draw_bold(cx, y_top + 36 * s, sub, 13, s, WHITE, alpha * 0.95, 1, true)
        end
    end
end

local function draw_toggle_toast(vw: number, s: number, snap: any)
    local b = snap.banner
    if type(b) ~= "table" or b.kind ~= "toggle" then
        return
    end
    local lang = snap.lang or "en"
    local age = b.age_s or 0.0
    local dur = math.min(1.4, b.duration_s or 1.4)
    if age >= dur then
        return
    end
    local alpha = math.clamp(age / 0.08, 0.0, 1.0) * math.clamp((dur - age) / 0.25, 0.0, 1.0)
    local on = snap.enabled == true
    local l_txt = "FORZAVICE"
    local r_txt = Hud.utf8_upper(Words.get(lang, if on then "toggle_on" else "toggle_off"), lang)

    local lw, lh = measure_bold(l_txt, 12, s)
    local rw, _ = measure_bold(r_txt, 12, s)
    local ph = 24 * s
    local left_w = lw + 18 * s
    local right_w = rw + 18 * s
    local total_w = left_w + right_w
    local px = vw - total_w - 28 * s
    local py = 26 * s

    ui.draw_rect(px + left_w - 2 * s, py, right_w + 2 * s, ph, SMOKED[1], SMOKED[2], SMOKED[3], 0.78 * alpha, 3 * s)
    local lc = if on then YELLOW else { 0.30, 0.32, 0.37 }
    ui.draw_rect(px, py, left_w, ph, lc[1], lc[2], lc[3], 0.96 * alpha, 3 * s)
    ui.draw_rect(px + left_w - 3 * s, py, 3 * s, ph, lc[1], lc[2], lc[3], 0.96 * alpha, 0)
    draw_bold(px + left_w * 0.5, py + (ph - lh) * 0.5, l_txt, 12, s, if on then CHARCOAL else WHITE, alpha, 1, false)
    draw_bold(px + left_w + right_w * 0.5, py + (ph - lh) * 0.5, r_txt, 12, s, WHITE, alpha, 1, false)
end

-- Native GTA VI bottom-right vertical phone navigation prompts (zero background box).
-- Called ONLY while Horizon phone app is open. Zero native calls inside draw!
function Hud.draw_phone_prompts(snap: any, prompt_state: any)
    if type(prompt_state) ~= "table" or prompt_state.open ~= true then
        return
    end
    if not ui or not ui.viewport_size then
        return
    end
    local vw, vh = ui.viewport_size()
    if vw < 640 or vh < 360 then
        return
    end
    local s = vh / H0
    local lang = snap and snap.lang or "en"
    local pad = prompt_state.using_pad == true

    local items: { { label: string, key: string } } = {
        { label = Hud.utf8_upper(Words.get(lang, "prompt_tabs"), lang), key = if pad then "LB / RB" else "Q / E" },
        { label = Hud.utf8_upper(Words.get(lang, "prompt_nav"), lang), key = if pad then "D-PAD" else "UP / DOWN" },
    }
    if prompt_state.has_adjust then
        table.insert(items, { label = Hud.utf8_upper(Words.get(lang, "prompt_adjust"), lang), key = if pad then "D-PAD L/R" else "< / >" })
    elseif prompt_state.has_select then
        table.insert(items, { label = Hud.utf8_upper(Words.get(lang, "prompt_select"), lang), key = if pad then "A" else "ENTER" })
    end
    table.insert(items, { label = Hud.utf8_upper(Words.get(lang, "prompt_back"), lang), key = if pad then "B" else "BKSP" })

    local right_x = vw * 0.979
    local bottom_y = vh * (if prompt_state.home_active then 0.820 else 0.945)
    local row_h = 26 * s
    local row_gap = 8 * s
    local pill_h = 22 * s
    local pad_x = 9 * s

    for i = #items, 1, -1 do
        local it = items[i]
        local idx_from_bot = #items - i
        local cy = bottom_y - idx_from_bot * (row_h + row_gap) - row_h * 0.5
        local kw, kh = measure_bold(it.key, 12, s)
        local pill_w = math.max(24 * s, kw + pad_x * 2)
        local pill_x = right_x - pill_w
        local pill_y = cy - pill_h * 0.5

        -- Crisp white rounded keycap badge + charcoal key label
        ui.draw_rect(pill_x + 1 * s, pill_y + 1.5 * s, pill_w, pill_h, 0, 0, 0, 0.35, 5 * s)
        ui.draw_rect(pill_x, pill_y, pill_w, pill_h, WHITE[1], WHITE[2], WHITE[3], 0.96, 5 * s)
        draw_bold(pill_x + pill_w * 0.5, cy - kh * 0.5 - 0.5 * s, it.key, 12, s, CHARCOAL, 1.0, 1, false)

        -- Right-aligned uppercase prompt label with crisp drop shadow (zero background box)
        local _, lh = measure_bold(it.label, 13, s)
        draw_bold(pill_x - 10 * s, cy - lh * 0.5 - 0.5 * s, it.label, 13, s, WHITE, 0.96, 2, true)
    end
end

-- Safe for DX12 render thread: ZERO native calls.
function Hud.draw(snap: any)
    if snap == nil or not ui or not ui.viewport_size then
        return
    end
    local vw, vh = ui.viewport_size()
    if vw < 640 or vh < 360 then
        return
    end
    clock_s += (1 / 60)
    local s = vh / H0

    if snap.screen_faded == true then
        return
    end

    if type(snap.banner) == "table" and snap.banner.kind == "toggle" then
        draw_toggle_toast(vw, s, snap)
    end

    if snap.enabled ~= true then
        return
    end

    local in_veh = snap.in_vehicle == true
    local chain = snap.chain_active == true and in_veh
    local song = snap.skill_song_active == true and in_veh
    local y = 46 * s

    if song then
        y = draw_skill_song_header(vw * 0.5, y, s, snap, chain) + 8 * s
    end

    if chain then
        draw_chain_hud(vw, s, snap, y)
    elseif type(snap.banner) == "table" and snap.banner.kind ~= "toggle" then
        local k = snap.banner.kind
        if in_veh or k == "bank" or k == "record" or k == "rival" or k == "skillsong" then
            draw_banner(vw, s, snap, y)
        end
    end
end

return Hud
