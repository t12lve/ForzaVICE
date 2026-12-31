--!nocheck
-- ForzaVICE v1.1 skewed Forza Multiplier Badge Canvas (168x64 RGBA8).
-- Renders an anti-aliased 11-degree sheared Forza Yellow (#F6DB12) parallelogram
-- with a clockwise perimeter countdown trace (#FFFFFF tip over smoked charcoal track),
-- spring pop (1.0 -> 1.14 -> 1.0) on mult-up, and subtle warning blink when urgent (< 1.2 s).
-- Updated on tick thread (~30 Hz) via precomputed LUTs (zero per-pixel trig).
-- Render thread only calls canvas_draw (or clean offline fallback).

local RingCanvas = {}

local W = 168
local H = 64
local HALF_W = W * 0.5
local HALF_H = H * 0.5
local BOX_HALF_W = 68.0
local BOX_HALF_H = 22.0
local SKEW = 0.19438 -- tan(11 deg): authentic Forza Horizon italic badge slant
local BORDER_IN = 0.0
local BORDER_OUT = 4.0

-- Authentic Forza Horizon palette + Police Pursuit red/blue strobe palette
local YEL_R, YEL_G, YEL_B = 246.0, 219.0, 18.0   -- #F6DB12
local CHAR_R, CHAR_G, CHAR_B = 18.0, 19.0, 22.0  -- #121316
local RED_R, RED_G, RED_B = 230.0, 46.0, 45.0    -- #E62E2D
local POL_R_R, POL_R_G, POL_R_B = 242.0, 36.0, 43.0  -- #F2242B siren red
local POL_B_R, POL_B_G, POL_B_B = 20.0, 122.0, 255.0 -- #147AFF siren blue

local canvas_id: number? = nil
local pixels: buffer = buffer.create(W * H * 4)
local sdf_lut: buffer = buffer.create(W * H * 2)   -- signed dist * 16 + 32768 (u16)
local perim_lut: buffer = buffer.create(W * H * 2) -- perimeter u in 0..65535 clockwise from top-left

local built_lut = false
local fill_indices: { number } = {}
local border_indices: { number } = {}
local last_fill_key = -1
local last_pursuit = false
local accum_s = 0.0
local anim_t = 0.0
local bounce_val = 0.0
local bounce_vel = 0.0
local last_mult = 0
local last_ratio = -1.0
local last_urgent = false
local dirty = true

local function pack_rgba(r: number, g: number, b: number, a: number): number
    local cr = math.clamp(math.floor(r + 0.5), 0, 255)
    local cg = math.clamp(math.floor(g + 0.5), 0, 255)
    local cb = math.clamp(math.floor(b + 0.5), 0, 255)
    local ca = math.clamp(math.floor(a + 0.5), 0, 255)
    return bit32.bor(cr, bit32.lshift(cg, 8), bit32.lshift(cb, 16), bit32.lshift(ca, 24))
end

-- Clockwise perimeter progress u in [0, 1) starting at top-left corner of local unskewed rect.
local function rect_perimeter_u(lx: number, ly: number): number
    local hw = BOX_HALF_W
    local hh = BOX_HALF_H
    local top_w = hw * 2
    local side_h = hh * 2
    local total = (top_w + side_h) * 2

    -- Distance to each edge to snap cleanly to nearest side
    local d_top = math.abs(ly + hh)
    local d_bot = math.abs(ly - hh)
    local d_left = math.abs(lx + hw)
    local d_right = math.abs(lx - hw)
    local d_min = math.min(d_top, d_bot, d_left, d_right)

    local s = 0.0
    if d_min == d_top then
        s = math.clamp(lx + hw, 0, top_w)
    elseif d_min == d_right then
        s = top_w + math.clamp(ly + hh, 0, side_h)
    elseif d_min == d_bot then
        s = top_w + side_h + math.clamp(hw - lx, 0, top_w)
    else
        s = top_w * 2 + side_h + math.clamp(hh - ly, 0, side_h)
    end
    return s / total
end

local function build_lut()
    if built_lut then
        return
    end
    built_lut = true
    local corner_r = 4.0
    local ihw = BOX_HALF_W - corner_r
    local ihh = BOX_HALF_H - corner_r

    for py = 0, H - 1 do
        local dy = (py + 0.5) - HALF_H
        for px = 0, W - 1 do
            local dx = (px + 0.5) - HALF_W
            -- Unskew: top edge shifts right (+), bottom shifts left (-)
            local lx = dx + dy * SKEW
            local ly = dy

            -- Signed distance to rounded rectangle
            local qx = math.abs(lx) - ihw
            local qy = math.abs(ly) - ihh
            local ox = if qx > 0 then qx else 0
            local oy = if qy > 0 then qy else 0
            local out_d = math.sqrt(ox * ox + oy * oy)
            local in_d = math.min(math.max(qx, qy), 0)
            local sd = out_d + in_d - corner_r

            local idx = py * W + px
            local sd_q = math.clamp(math.floor(sd * 16.0 + 32768.5), 0, 65535)
            buffer.writeu16(sdf_lut, idx * 2, sd_q)

            local u = rect_perimeter_u(lx, ly)
            buffer.writeu16(perim_lut, idx * 2, math.clamp(math.floor(u * 65535.0 + 0.5), 0, 65535))
            buffer.writeu32(pixels, idx * 4, 0)

            -- Partition active pixels once so rasterize() skips ~45% transparent pixels
            -- and only repaints inner fill when urgent blink state actually changes.
            if sd >= BORDER_IN + 0.2 and sd <= BORDER_OUT + 1.0 then
                table.insert(border_indices, idx)
            elseif sd <= 1.0 then
                table.insert(fill_indices, idx)
            end
        end
    end
end

-- Authentic Forza palette color helper (yellow normal, warning blink when urgent).
function RingCanvas.color_for(_mult: number?, _song: boolean?, _t: number?): (number, number, number)
    return 246, 219, 18
end

-- Smooth cardiac lub-dub heartbeat curve @ ~108 BPM for Skill Song emblem.
function RingCanvas.heartbeat(t: number?): number
    local period = 60.0 / 108.0 -- ~0.556 s per cycle
    local p = ((t or anim_t) % period) / period
    if p < 0.14 then
        -- First strong beat ("lub"): 1.00 -> 1.18
        return math.sin((p / 0.14) * math.pi) * 1.0
    elseif p >= 0.14 and p < 0.24 then
        -- Slight valley: -> 1.03
        return 0.16 * (1.0 - (p - 0.14) / 0.10)
    elseif p >= 0.24 and p < 0.39 then
        -- Second beat ("dub"): -> 1.13
        return math.sin(((p - 0.24) / 0.15) * math.pi) * 0.72
    else
        return 0.0
    end
end

-- Exported alias for tests/hud compatibility.
function RingCanvas.beat_kick(t: number?): number
    return RingCanvas.heartbeat(t)
end

function RingCanvas.init()
    build_lut()
    if canvas_id == nil and vise.ui and vise.ui.available and vise.ui.available() then
        local ok, id = pcall(vise.ui.canvas_create, W, H)
        if ok and type(id) == "number" then
            canvas_id = id
            dirty = true
        end
    end
end

function RingCanvas.trigger_pop(strength: number?)
    local st = math.clamp(strength or 1.0, 0.35, 1.5)
    bounce_vel = math.max(bounce_vel, 2.35 * st)
    dirty = true
end

function RingCanvas.scale(): number
    return math.clamp(1.0 + bounce_val, 0.96, 1.16)
end

function RingCanvas.has_canvas(): boolean
    return canvas_id ~= nil
end

function RingCanvas.aspect(): number
    return W / H
end

-- Shared police LED strobe phase: returns (is_red: boolean, flash_boost: number [0..1])
-- Crisp double-flash per side (0.68 s full cycle): Red-Red -> Blue-Blue.
function RingCanvas.police_strobe(t: number?): (boolean, number)
    local period = 0.68
    local p = ((t or anim_t) % period) / period
    local is_red = p < 0.5
    local half_p = if is_red then (p * 2.0) else ((p - 0.5) * 2.0)
    -- Double LED pulse within each half-cycle (crisp, readable, zero blur)
    local boost = if (half_p < 0.22) or (half_p >= 0.36 and half_p < 0.62) then 1.0 else 0.72
    return is_red, boost
end

local function rasterize(ratio: number, urgent: boolean, pursuit: boolean, t: number)
    local clamped = math.clamp(ratio, 0.0, 1.0)
    local tip_u = math.floor(clamped * 65535.0 + 0.5)

    local fill_r, fill_g, fill_b = YEL_R, YEL_G, YEL_B
    local trace_r, trace_g, trace_b = YEL_R, YEL_G, YEL_B
    local fill_key = 0

    if pursuit then
        local is_red, _ = RingCanvas.police_strobe(t)
        if is_red then
            -- Siren red fill + opposite electric blue countdown perimeter
            fill_r, fill_g, fill_b = POL_R_R, POL_R_G, POL_R_B
            trace_r, trace_g, trace_b = POL_B_R, POL_B_G, POL_B_B
            fill_key = 10
        else
            -- Siren blue fill + opposite siren red countdown perimeter
            fill_r, fill_g, fill_b = POL_B_R, POL_B_G, POL_B_B
            trace_r, trace_g, trace_b = POL_R_R, POL_R_G, POL_R_B
            fill_key = 11
        end
    else
        -- Rapid warning blink in final 1.2 s (subtle yellow -> motorsport red pulse)
        local blink = 0.0
        if urgent and clamped > 0.001 then
            blink = if math.sin(t * 22.0) > 0.0 then 1.0 else 0.0
        end
        fill_r = YEL_R + (RED_R - YEL_R) * blink * 0.85
        fill_g = YEL_G + (RED_G - YEL_G) * blink * 0.85
        fill_b = YEL_B + (RED_B - YEL_B) * blink * 0.85
        fill_key = if blink > 0.5 then 1 else 0
    end

    local sl = sdf_lut
    local pl = perim_lut
    local p_buf = pixels

    -- 1) Inner solid skewed fill: only repaint when discrete color key changes (~3 Hz in pursuit, 0 Hz normally!)
    if fill_key ~= last_fill_key then
        last_fill_key = fill_key
        for i = 1, #fill_indices do
            local idx = fill_indices[i]
            local sd = (buffer.readu16(sl, idx * 2) - 32768) * 0.0625
            local fill_cov = math.clamp(0.75 - sd, 0.0, 1.0)
            if fill_cov > 0.0 then
                buffer.writeu32(p_buf, idx * 4, pack_rgba(fill_r, fill_g, fill_b, 250.0 * fill_cov))
            else
                buffer.writeu32(p_buf, idx * 4, 0)
            end
        end
    end

    -- 2) Perimeter countdown trace: only iterate the ~1,400 border pixels (~8x faster than full 10,752-px sweep!)
    for i = 1, #border_indices do
        local idx = border_indices[i]
        local sd = (buffer.readu16(sl, idx * 2) - 32768) * 0.0625
        local out_r, out_g, out_b, out_a = 0.0, 0.0, 0.0, 0.0

        if sd <= 1.0 then
            local fill_cov = math.clamp(0.75 - sd, 0.0, 1.0)
            if fill_cov > 0.0 then
                out_r = fill_r
                out_g = fill_g
                out_b = fill_b
                out_a = 250.0 * fill_cov
            end
        end

        local cov_in = math.clamp((sd - (BORDER_IN + 0.2)) / 0.8, 0.0, 1.0)
        local cov_out = math.clamp((BORDER_OUT + 0.8 - sd) / 0.9, 0.0, 1.0)
        local bc = if cov_in < cov_out then cov_in else cov_out
        if bc > 0.0 then
            local pu = buffer.readu16(pl, idx * 2)
            local tr_r, tr_g, tr_b, tr_a = CHAR_R, CHAR_G, CHAR_B, 140.0 * bc

            local fg_r, fg_g, fg_b, fg_a = tr_r, tr_g, tr_b, tr_a
            if pu <= tip_u and tip_u > 0 then
                local dist_tip = tip_u - pu
                local tip_glow = math.clamp(1.0 - dist_tip / 2800.0, 0.0, 1.0)
                local head_aa = math.clamp(dist_tip / 450.0, 0.0, 1.0)
                local ar = trace_r + (255.0 - trace_r) * tip_glow
                local ag = trace_g + (255.0 - trace_g) * tip_glow
                local ab = trace_b + (255.0 - trace_b) * tip_glow
                local aa = 255.0 * bc * (0.45 + 0.55 * head_aa)
                local sa = aa / 255.0
                local da = tr_a / 255.0
                local oa = sa + da * (1.0 - sa)
                if oa > 0.001 then
                    fg_r = (ar * sa + tr_r * da * (1.0 - sa)) / oa
                    fg_g = (ag * sa + tr_g * da * (1.0 - sa)) / oa
                    fg_b = (ab * sa + tr_b * da * (1.0 - sa)) / oa
                    fg_a = oa * 255.0
                end
            end

            local sa = fg_a / 255.0
            local da = out_a / 255.0
            local oa = sa + da * (1.0 - sa)
            if oa > 0.001 then
                out_r = (fg_r * sa + out_r * da * (1.0 - sa)) / oa
                out_g = (fg_g * sa + out_g * da * (1.0 - sa)) / oa
                out_b = (fg_b * sa + out_b * da * (1.0 - sa)) / oa
                out_a = oa * 255.0
            end
        end

        buffer.writeu32(p_buf, idx * 4, pack_rgba(out_r, out_g, out_b, out_a))
    end
end

function RingCanvas.step(dt: number, snap: any)
    if snap == nil then
        return
    end
    local safe_dt = if type(dt) == "number" and dt > 0 and dt < 0.25 then dt else (1 / 60)
    anim_t += safe_dt

    -- Spring pop (1.0 -> 1.14 -> 1.0) on multiplier-up
    local accel = -220.0 * bounce_val - 17.0 * bounce_vel
    bounce_vel += accel * safe_dt
    bounce_val += bounce_vel * safe_dt
    if math.abs(bounce_val) < 0.0005 and math.abs(bounce_vel) < 0.005 then
        bounce_val = 0.0
        bounce_vel = 0.0
    end

    local mult = snap.multiplier or 1
    if snap.chain_active then
        if mult > last_mult and last_mult > 0 then
            RingCanvas.trigger_pop(1.0)
        end
    end
    last_mult = mult

    if canvas_id == nil then
        RingCanvas.init()
    end
    if canvas_id == nil or not snap.chain_active or not snap.enabled then
        return
    end

    accum_s += safe_dt
    if accum_s < (1.0 / 20.0) then
        return
    end
    accum_s = 0.0

    local ratio = snap.timer_ratio or 0.0
    local urgent = snap.timer_urgent == true
    local pursuit = snap.in_pursuit == true

    local need = dirty
        or math.abs(ratio - last_ratio) > 0.004
        or urgent ~= last_urgent
        or pursuit ~= last_pursuit
        or urgent
        or pursuit
    if not need then
        return
    end
    dirty = false
    last_ratio = ratio
    last_urgent = urgent
    last_pursuit = pursuit

    rasterize(ratio, urgent, pursuit, anim_t)
    pcall(vise.ui.canvas_update, canvas_id, pixels)
end

-- Crisp geometric fallback drawn when canvas_create is unavailable (offline tests).
local function draw_fallback(ui: any, cx: number, cy: number, w: number, h: number, snap: any)
    local x = cx - w * 0.5
    local y = cy - h * 0.5
    local ratio = math.clamp(snap.timer_ratio or 0, 0, 1)
    local urgent = snap.timer_urgent == true
    local pursuit = snap.in_pursuit == true
    local r, g, b = 0.96, 0.86, 0.07
    if pursuit then
        local is_red, _ = RingCanvas.police_strobe(anim_t)
        if is_red then r, g, b = 0.95, 0.14, 0.17 else r, g, b = 0.08, 0.48, 1.00 end
    elseif urgent then
        r, g, b = 0.90, 0.18, 0.18
    end
    ui.draw_rect(x, y, w, h, r, g, b, 0.98, 4)
    ui.draw_rect(x, y + h - 3, w, 3, 0.07, 0.07, 0.09, 0.55, 0)
    ui.draw_rect(x, y + h - 3, w * ratio, 3, 1.0, 1.0, 1.0, 0.95, 0)
end

-- Safe for DX12 render thread: zero native calls.
-- Draws skewed Forza badge centered at (cx, cy) with height `base_h`.
function RingCanvas.draw(ui: any, cx: number, cy: number, base_h: number, snap: any)
    local sc = RingCanvas.scale()
    local draw_h = base_h * sc
    local draw_w = draw_h * (W / H)
    if canvas_id ~= nil then
        local ok, drawn = pcall(ui.canvas_draw, canvas_id, cx - draw_w * 0.5, cy - draw_h * 0.5, draw_w, draw_h, 1, 1, 1, 1)
        if ok and drawn then
            return
        end
    end
    draw_fallback(ui, cx, cy, draw_w, draw_h, snap)
end

function RingCanvas.destroy()
    if canvas_id ~= nil then
        local id = canvas_id
        canvas_id = nil
        pcall(vise.ui.canvas_destroy, id)
    end
end

return RingCanvas
