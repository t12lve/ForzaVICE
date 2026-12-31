--!strict
-- ForzaVICE Pure Read-Only Telemetry Reader (`scripts/lib/telemetry.luau`)
-- Verified against GTA VI 1.0.2.1 disassembly (`natver.md` & `natives.1.0.2.1.json`).
--
-- HARD SAFETY GUARANTEES:
--   * ZERO physics modification (no APPLY_FORCE, no SET_VEHICLE_REDUCE_GRIP, no handling edits).
--   * ZERO native calls outside Telemetry.read(dt) (strictly invoked from vise.on_tick).
--   * All native calls guarded with pcall for offline/mod-test resilience.
--   * Respects GTA VI 1.0.2.1 ABI:
--       - 16-byte entity handles (`h`)
--       - 2-slot `v3` vectors
--       - Radians for GET_ENTITY_HEADING & GET_*_CAM_ROT (0 = +Y, +pi/2 = -X)
--       - Normalized [0.0..1.0] vehicle body health
--       - PED::GET_VEHICLE_PED_IS_USING (`h,b->h`)
--       - ENTITY::GET_ENTITY_VELOCITY (`h,i32->v3`, boneIdx = -1 for root)
--       - ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND (`h,b->f32`, trailing bool)
--       - AUDIO::GET_CURRENT_TRACK_SOUND_NAME (`i32->u32`)
--       - VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL (`u64->u32`)

local ok_cfg, Config = pcall(require, "@/config")
if not ok_cfg then
    Config = require("forzavice/config")
end

local Telemetry = {}

local POOL_VEHICLE = 1
local ROT_ORDER_ZYX = 2
local ZERO_HANDLE = string.rep("\0", 16)
local RAD_TO_DEG = 180.0 / math.pi

export type NearbyVehicle = {
    handle: string,
    x: number,
    y: number,
    z: number,
    vx: number,
    vy: number,
    vz: number,
    speed_mps: number,
    heading_rad: number,
    half_len: number,
    half_wid: number,
}

export type Sample = {
    valid: boolean,
    in_vehicle: boolean,
    screen_faded: boolean,
    vehicle_switched: boolean,
    ped: string?,
    veh: string?,
    veh_name: string,
    is_bike: boolean,
    is_quad: boolean,
    is_plane: boolean,
    is_heli: boolean,
    x: number,
    y: number,
    z: number,
    heading_rad: number,
    vx_local: number,
    vy_local: number,
    vz_local: number,
    vx_world: number,
    vy_world: number,
    vz_world: number,
    delta_v_xy: number,
    speed_mps: number,
    kmh: number,
    est_max_speed_mps: number,
    rot_x: number,
    rot_y: number,
    rot_z: number,
    rot_vel_x: number,
    rot_vel_y: number,
    rot_vel_z: number,
    in_air: boolean,
    on_all_wheels: boolean,
    height_above_ground: number,
    handbrake_on: boolean,
    in_burnout: boolean,
    body_health: number,
    body_hp_drop: number,
    collided: boolean,
    colliding_type: number,
    colliding_handle: string?,
    is_on_road: boolean,
    is_slipstream: boolean,
    time_since_pavement_ms: number,
    radio_track_hash: number,
    radio_changed: boolean,
    half_len: number,
    half_wid: number,
    nearby_vehicles: { NearbyVehicle },
    cam_x: number,
    cam_y: number,
    cam_z: number,
    cam_heading: number,
    clock_str: string,
    phone_state: number,
    ped_phone_active: boolean,
    wanted_level: number,
    in_pursuit: boolean,
    story_chapter: number,
    chapter_latched: boolean,
}

-- Internal cached state (prevents false spikes on vehicle transitions)
local last_veh: string? = nil
local last_vx_world = 0.0
local last_vy_world = 0.0
local last_body_hp = 1.0
local last_track_hash = 0
local has_track_init = false
local pool_accum_s = 1.0 -- force immediate scan on first vehicle tick
local road_accum_s = 1.0
local wanted_accum_s = 1.0
local cached_on_road = true
local cached_wanted_level = 0
local cached_in_pursuit = false
local cached_nearby: { NearbyVehicle } = {}
local dim_cache: { [string]: { half_len: number, half_wid: number } } = {}
local dim_cache_count = 0
local model_name_cache: { [string]: string } = {}
local veh_type_cache: { [string]: { is_bike: boolean, is_quad: boolean, is_plane: boolean, is_heli: boolean } } = {}

-- Reusable scratch buffers for pointer-out natives (zero per-tick allocation)
local buf_col_ent = buffer.create(16)
local buf_col_mat = buffer.create(16)
local buf_dim_min = buffer.create(16)
local buf_dim_max = buffer.create(16)

local function has_natives(): boolean
    return type(vise) == "table"
        and type(vise.native) == "table"
        and type(vise.native.available) == "function"
        and vise.native.available() == true
end

-- Strictly READ-ONLY boot chapter detection (ZERO save writes, ZERO flow mutation)
local node_to_chapter: { [number]: number }? = nil
local boot_chapter_latched = false
local boot_chapter_value = 1
local boot_chapter_elapsed_s = 0.0

local function ensure_mission_chapter_map(): { [number]: number }
    if node_to_chapter ~= nil then
        return node_to_chapter
    end
    local map: { [number]: number } = {}
    if type(vise) == "table" and type(vise.story) == "table" and type(vise.story.list_missions) == "function" then
        local ok, missions = pcall(vise.story.list_missions)
        if ok and type(missions) == "table" then
            for _, m in missions do
                if type(m) == "table" and type(m.chapter) == "number" then
                    local node = if type(m.node) == "number" then m.node elseif type(m.node_id) == "number" then m.node_id else nil
                    if node ~= nil then
                        local ch = math.clamp(math.floor(m.chapter), 1, 5)
                        map[node] = ch
                    end
                end
            end
        end
    end
    node_to_chapter = map
    return map
end

local function read_flow_active_count(): number
    if type(vise) == "table" and type(vise.story) == "table" and type(vise.story.flow_active_count) == "function" then
        local ok, cnt = pcall(vise.story.flow_active_count)
        if ok and type(cnt) == "number" and cnt >= 0 then
            return math.floor(cnt)
        end
    end
    if has_natives() then
        local ok, cnt = pcall(vise.native.call, "0x5649534553544F06", "->i32")
        if ok and type(cnt) == "number" and cnt >= 0 then
            return math.floor(cnt)
        end
    end
    return 0
end

local function read_flow_active_node(idx: number): number
    if type(vise) == "table" and type(vise.story) == "table" and type(vise.story.flow_active_node) == "function" then
        local ok, node = pcall(vise.story.flow_active_node, idx)
        if ok and type(node) == "number" then
            return node
        end
    end
    if has_natives() then
        local ok, node = pcall(vise.native.call, "0x5649534553544F07", "i32->u32", idx)
        if ok and type(node) == "number" then
            return node
        end
    end
    return 0
end

-- Reads active GTA VI story flow nodes strictly READ-ONLY once at boot (12s timeout -> Ch. 1).
local function read_boot_chapter_once(dt: number): (number, boolean)
    if boot_chapter_latched then
        return boot_chapter_value, true
    end
    boot_chapter_elapsed_s += math.max(0.0, dt)
    local cnt = read_flow_active_count()
    if cnt > 0 then
        local map = ensure_mission_chapter_map()
        local best_ch = 0
        local limit = math.min(cnt, 256)
        for i = 0, limit - 1 do
            local node = read_flow_active_node(i)
            local ch = map[node]
            if ch ~= nil and ch > best_ch then
                best_ch = ch
            end
        end
        if best_ch > 0 then
            boot_chapter_value = math.clamp(best_ch, 1, 5)
            boot_chapter_latched = true
            return boot_chapter_value, true
        end
    end
    if boot_chapter_elapsed_s >= Config.TELEMETRY.chapter_boot_timeout_s then
        boot_chapter_value = 1
        boot_chapter_latched = true
        return boot_chapter_value, true
    end
    return boot_chapter_value, false
end

local function has_native_name(name: string): boolean
    if not has_natives() then
        return false
    end
    if type(vise.native.resolve) == "function" then
        local ok, res = pcall(vise.native.resolve, name)
        if not ok or res == nil then
            return false
        end
    end
    return true
end

local function is_valid_handle(h: any): boolean
    if type(h) ~= "string" or #h ~= 16 or h == ZERO_HANDLE then
        return false
    end
    if type(vise) == "table" and type(vise.native) == "table" and type(vise.native.handle_valid) == "function" then
        local ok, valid = pcall(vise.native.handle_valid, h)
        if ok then
            return valid == true
        end
    end
    return true
end

local function call_f32(name: string, sig: string, ...: any): (boolean, number)
    local ok, v = pcall(vise.native.call, name, sig, ...)
    if ok and type(v) == "number" and v == v then
        return true, v
    end
    return false, 0.0
end

local function call_bool(name: string, sig: string, ...: any): (boolean, boolean)
    local ok, v = pcall(vise.native.call, name, sig, ...)
    if ok then
        return true, v == true
    end
    return false, false
end

local function call_v3(name: string, sig: string, ...: any): (boolean, number, number, number)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok and type(a) == "number" and type(b) == "number" and type(c) == "number" then
        if a == a and b == b and c == c then
            return true, a, b, c
        end
    elseif ok and type(a) == "table" then
        local x = a.x or a[1]
        local y = a.y or a[2]
        local z = a.z or a[3]
        if type(x) == "number" and type(y) == "number" and type(z) == "number" then
            if x == x and y == y and z == z then
                return true, x, y, z
            end
        end
    end
    return false, 0.0, 0.0, 0.0
end

local function read_dimensions(veh: string): (number, number)
    local cached = dim_cache[veh]
    if cached ~= nil then
        return cached.half_len, cached.half_wid
    end
    local hl = Config.TELEMETRY.default_half_length_m
    local hw = Config.TELEMETRY.default_half_width_m
    if has_native_name("VEHICLE::_GET_VEHICLE_DIMENSIONS") then
        buffer.fill(buf_dim_min, 0, 0)
        buffer.fill(buf_dim_max, 0, 0)
        local ok = pcall(
            vise.native.call,
            "VEHICLE::_GET_VEHICLE_DIMENSIONS",
            "h,buf,buf->",
            veh,
            buf_dim_min,
            buf_dim_max
        )
        if ok then
            local min_x = buffer.readf32(buf_dim_min, 0)
            local min_y = buffer.readf32(buf_dim_min, 4)
            local max_x = buffer.readf32(buf_dim_max, 0)
            local max_y = buffer.readf32(buf_dim_max, 4)
            local w = (max_x - min_x) * 0.5
            local l = (max_y - min_y) * 0.5
            if w == w and l == l and w >= 0.4 and w <= 4.5 and l >= 0.8 and l <= 10.0 then
                hw = w
                hl = l
            end
        end
    end
    if dim_cache_count >= 128 then
        dim_cache = {}
        dim_cache_count = 0
    end
    dim_cache[veh] = { half_len = hl, half_wid = hw }
    dim_cache_count += 1
    return hl, hw
end

local function read_vehicle_name(veh: string): string
    local ok_m, model_hex = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if not ok_m or type(model_hex) ~= "string" then
        return "VEHICLE"
    end
    local cached = model_name_cache[model_hex]
    if cached ~= nil then
        return cached
    end
    local label = model_hex
    local ok_d, name_hash = pcall(vise.native.call, "VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL", "u64->u32", model_hex)
    if ok_d and type(name_hash) == "number" and name_hash ~= 0 then
        label = string.format("VEH_%08X", name_hash)
    elseif ok_d and type(name_hash) == "string" and #name_hash > 0 then
        label = name_hash
    end
    model_name_cache[model_hex] = label
    return label
end

local function read_vehicle_type(veh: string, ped: string?): (boolean, boolean, boolean, boolean)
    local ok_m, model_hex = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
    if ok_m and type(model_hex) == "string" then
        local cached = veh_type_cache[model_hex]
        if cached ~= nil then
            return cached.is_bike, cached.is_quad, cached.is_plane, cached.is_heli
        end
        local is_bike = false
        local is_quad = false
        local is_plane = false
        local is_heli = false

        local ok_bk, v_bk = call_bool("VEHICLE::IS_THIS_MODEL_A_BIKE", "u64->b", model_hex)
        if ok_bk and v_bk then
            is_bike = true
        else
            local ok_bc, v_bc = call_bool("VEHICLE::IS_THIS_MODEL_A_BICYCLE", "u64->b", model_hex)
            if ok_bc and v_bc then
                is_bike = true
            end
        end
        local ok_q, v_q = call_bool("VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "u64->b", model_hex)
        if ok_q and v_q then
            is_quad = true
        end
        local ok_pl, v_pl = call_bool("VEHICLE::IS_THIS_MODEL_A_PLANE", "u64->b", model_hex)
        if ok_pl and v_pl then
            is_plane = true
        end
        local ok_hl, v_hl = call_bool("VEHICLE::IS_THIS_MODEL_A_HELI", "u64->b", model_hex)
        if ok_hl and v_hl then
            is_heli = true
        end
        veh_type_cache[model_hex] = {
            is_bike = is_bike,
            is_quad = is_quad,
            is_plane = is_plane,
            is_heli = is_heli,
        }
        if is_bike or is_quad or is_plane or is_heli then
            return is_bike, is_quad, is_plane, is_heli
        end
    end
    if ped ~= nil then
        local ok_pb, on_bike = call_bool("PED::IS_PED_ON_ANY_BIKE", "h->b", ped)
        if ok_pb and on_bike then
            return true, false, false, false
        end
    end
    return false, false, false, false
end

local function read_clock_str(): string
    local ok_h, h = pcall(vise.native.call, "CLOCK::GET_CLOCK_HOURS", "->i32")
    local ok_m, m = pcall(vise.native.call, "CLOCK::GET_CLOCK_MINUTES", "->i32")
    if ok_h and type(h) == "number" and ok_m and type(m) == "number" then
        local hh = math.clamp(math.floor(h + 0.5), 0, 23)
        local mm = math.clamp(math.floor(m + 0.5), 0, 59)
        return string.format("%02d:%02d", hh, mm)
    end
    return "16:30"
end

local function read_camera(): (number, number, number, number)
    local cx, cy, cz = 0.0, 0.0, 0.0
    local ok_c, x, y, z = call_v3("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
    if not ok_c then
        ok_c, x, y, z = call_v3("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    end
    if ok_c then
        cx, cy, cz = x, y, z
    end

    local ch = 0.0
    local ok_r, _rx, _ry, rz = call_v3("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", ROT_ORDER_ZYX)
    if not ok_r then
        ok_r, _rx, _ry, rz = call_v3("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", ROT_ORDER_ZYX)
    end
    if ok_r then
        -- GTA VI 1.0.2.1 returns camera Euler angles in radians
        ch = rz
    end
    return cx, cy, cz, ch
end

local function scan_nearby_vehicles(player_veh: string, px: number, py: number, pz: number): { NearbyVehicle }
    local out: { NearbyVehicle } = {}
    if not has_native_name("VISE::_POOL_SNAPSHOT") or not has_native_name("VISE::_POOL_SNAPSHOT_AT") then
        return out
    end
    local ok_cnt, count = pcall(vise.native.call, "VISE::_POOL_SNAPSHOT", "i32->i32", POOL_VEHICLE)
    if not ok_cnt or type(count) ~= "number" or count <= 0 then
        return out
    end

    local max_r = Config.TELEMETRY.pool_scan_radius_m
    local max_r_sq = max_r * max_r
    local max_n = math.min(math.floor(count), Config.TELEMETRY.pool_max_vehicles * 4)
    local kept = 0

    for i = 0, max_n - 1 do
        local ok_at, h = pcall(vise.native.call, "VISE::_POOL_SNAPSHOT_AT", "i32,i32->h", POOL_VEHICLE, i)
        if ok_at and is_valid_handle(h) and h ~= player_veh then
            local ok_pos, x, y, z = call_v3("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            if ok_pos then
                local dx = x - px
                local dy = y - py
                local dz = z - pz
                local dist_sq = dx * dx + dy * dy + dz * dz
                if dist_sq <= max_r_sq then
                    local ok_v, vx, vy, vz = call_v3("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", h, -1)
                    if not ok_v then
                        vx, vy, vz = 0.0, 0.0, 0.0
                    end
                    local ok_h, h_rad = call_f32("ENTITY::GET_ENTITY_HEADING", "h->f32", h)
                    local hl, hw = read_dimensions(h)
                    local spd = math.sqrt(vx * vx + vy * vy)
                    kept += 1
                    out[kept] = {
                        handle = h :: string,
                        x = x,
                        y = y,
                        z = z,
                        vx = vx,
                        vy = vy,
                        vz = vz,
                        speed_mps = spd,
                        heading_rad = if ok_h then h_rad else 0.0,
                        half_len = hl,
                        half_wid = hw,
                    }
                    if kept >= Config.TELEMETRY.pool_max_vehicles then
                        break
                    end
                end
            end
        end
    end
    return out
end

function Telemetry.empty_sample(): Sample
    return {
        valid = false,
        in_vehicle = false,
        screen_faded = false,
        vehicle_switched = false,
        ped = nil,
        veh = nil,
        veh_name = "",
        is_bike = false,
        is_quad = false,
        is_plane = false,
        is_heli = false,
        x = 0.0,
        y = 0.0,
        z = 0.0,
        heading_rad = 0.0,
        vx_local = 0.0,
        vy_local = 0.0,
        vz_local = 0.0,
        vx_world = 0.0,
        vy_world = 0.0,
        vz_world = 0.0,
        delta_v_xy = 0.0,
        speed_mps = 0.0,
        kmh = 0.0,
        est_max_speed_mps = Config.TELEMETRY.default_max_speed_mps,
        rot_x = 0.0,
        rot_y = 0.0,
        rot_z = 0.0,
        rot_vel_x = 0.0,
        rot_vel_y = 0.0,
        rot_vel_z = 0.0,
        in_air = false,
        on_all_wheels = true,
        height_above_ground = 0.0,
        handbrake_on = false,
        in_burnout = false,
        body_health = 1.0,
        body_hp_drop = 0.0,
        collided = false,
        colliding_type = 0,
        colliding_handle = nil,
        is_on_road = false,
        is_slipstream = false,
        time_since_pavement_ms = 99999,
        radio_track_hash = 0,
        radio_changed = false,
        half_len = Config.TELEMETRY.default_half_length_m,
        half_wid = Config.TELEMETRY.default_half_width_m,
        nearby_vehicles = {},
        cam_x = 0.0,
        cam_y = 0.0,
        cam_z = 0.0,
        cam_heading = 0.0,
        clock_str = "16:30",
        phone_state = -1,
        ped_phone_active = false,
        wanted_level = 0,
        in_pursuit = false,
        story_chapter = 1,
        chapter_latched = false,
    }
end

function Telemetry.reset()
    last_veh = nil
    last_vx_world = 0.0
    last_vy_world = 0.0
    last_body_hp = 1.0
    last_track_hash = 0
    has_track_init = false
    pool_accum_s = 1.0
    road_accum_s = 1.0
    wanted_accum_s = 1.0
    cached_on_road = true
    cached_wanted_level = 0
    cached_in_pursuit = false
    cached_nearby = {}
    dim_cache = {}
    dim_cache_count = 0
    model_name_cache = {}
    veh_type_cache = {}
    node_to_chapter = nil
    boot_chapter_latched = false
    boot_chapter_value = 1
    boot_chapter_elapsed_s = 0.0
end

-- Converts a world velocity vector into GTA VI vehicle-local (right, forward) velocity
-- given heading in radians (0 = +Y, +pi/2 = -X). Used as fallback if needed.
function Telemetry.world_to_local_xy(wx: number, wy: number, heading_rad: number): (number, number)
    local sh = math.sin(heading_rad)
    local ch = math.cos(heading_rad)
    -- forward = (-sh, ch), right = (ch, sh)
    local local_x = wx * ch + wy * sh
    local local_y = -wx * sh + wy * ch
    return local_x, local_y
end

-- Normalize an angle difference in degrees to [-180, 180]
function Telemetry.rad_to_deg(r: number): number
    return r * RAD_TO_DEG
end

-- Reads a full read-only telemetry snapshot. MUST be called inside vise.on_tick only.
function Telemetry.read(dt: number): Sample
    local s = Telemetry.empty_sample()
    if not has_natives() then
        return s
    end

    s.valid = true

    local ok_fade, faded = call_bool("CAMERA::IS_SCREEN_FADED_OUT", "->b")
    s.screen_faded = ok_fade and faded

    local ch_val, ch_latched = read_boot_chapter_once(dt)
    s.story_chapter = ch_val
    s.chapter_latched = ch_latched

    local cx, cy, cz, ch = read_camera()
    s.cam_x = cx
    s.cam_y = cy
    s.cam_z = cz
    s.cam_heading = ch
    s.clock_str = read_clock_str()

    local ok_p, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
    if not ok_p or not is_valid_handle(ped) then
        last_veh = nil
        return s
    end
    s.ped = ped :: string

    -- Mobile phone state native (GTA VI 1.0.2.1: -1=away, 0..7=raised/active, 8=putting away)
    local ok_ms, ms = pcall(vise.native.call, "MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "h->i32", ped)
    if ok_ms and type(ms) == "number" then
        s.phone_state = ms
        s.ped_phone_active = (ms >= 0 and ms ~= 8)
    end

    local ok_v, veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if not ok_v or not is_valid_handle(veh) then
        last_veh = nil
        cached_nearby = {}
        return s
    end

    local ok_ex, exists = call_bool("ENTITY::DOES_ENTITY_EXIST", "h->b", veh)
    if not ok_ex or not exists then
        last_veh = nil
        cached_nearby = {}
        return s
    end

    local veh_h = veh :: string
    s.in_vehicle = true
    s.veh = veh_h
    s.veh_name = read_vehicle_name(veh_h)
    s.is_bike, s.is_quad, s.is_plane, s.is_heli = read_vehicle_type(veh_h, s.ped)

    local switched = (last_veh ~= veh_h)
    s.vehicle_switched = switched

    local ok_pos, x, y, z = call_v3("ENTITY::GET_ENTITY_COORDS", "h,b->v3", veh_h, true)
    if ok_pos then
        s.x, s.y, s.z = x, y, z
    end

    local ok_hd, h_rad = call_f32("ENTITY::GET_ENTITY_HEADING", "h->f32", veh_h)
    if ok_hd then
        s.heading_rad = h_rad
    end

    local ok_sv, lvx, lvy, lvz = call_v3("ENTITY::GET_ENTITY_SPEED_VECTOR", "h,b->v3", veh_h, true)
    if ok_sv then
        s.vx_local, s.vy_local, s.vz_local = lvx, lvy, lvz
    end

    -- GTA VI 1.0.2.1 root velocity requires componentIndex = -1
    local ok_wv, wvx, wvy, wvz = call_v3("ENTITY::GET_ENTITY_VELOCITY", "h,i32->v3", veh_h, -1)
    if ok_wv then
        s.vx_world, s.vy_world, s.vz_world = wvx, wvy, wvz
    end

    local ok_spd, spd = call_f32("ENTITY::GET_ENTITY_SPEED", "h->f32", veh_h)
    if ok_spd then
        s.speed_mps = math.max(0.0, spd)
    else
        s.speed_mps = math.sqrt(s.vx_local * s.vx_local + s.vy_local * s.vy_local)
    end
    s.kmh = math.sqrt(s.vx_local * s.vx_local + s.vy_local * s.vy_local) * 3.6
    if s.kmh <= 0.01 and s.speed_mps > 0.01 then
        s.kmh = s.speed_mps * 3.6
    end

    local ok_max, max_spd = call_f32("VEHICLE::GET_VEHICLE_ESTIMATED_MAX_SPEED", "h->f32", veh_h)
    if ok_max and max_spd > 5.0 then
        s.est_max_speed_mps = max_spd
    end

    local ok_rot, rx, ry, rz = call_v3("ENTITY::GET_ENTITY_ROTATION", "h,i32->v3", veh_h, ROT_ORDER_ZYX)
    if ok_rot then
        s.rot_x, s.rot_y, s.rot_z = rx, ry, rz
    end

    local ok_rv, rvx, rvy, rvz = call_v3("ENTITY::GET_ENTITY_ROTATION_VELOCITY", "h->v3", veh_h)
    if ok_rv then
        s.rot_vel_x, s.rot_vel_y, s.rot_vel_z = rvx, rvy, rvz
    end

    local ok_air, in_air = call_bool("ENTITY::IS_ENTITY_IN_AIR", "h->b", veh_h)
    s.in_air = ok_air and in_air

    local ok_whl, all_wheels = call_bool("VEHICLE::IS_VEHICLE_ON_ALL_WHEELS", "h->b", veh_h)
    s.on_all_wheels = if ok_whl then all_wheels else (not s.in_air)

    -- GTA VI 1.0.2.1 GET_ENTITY_HEIGHT_ABOVE_GROUND takes (h, bool)
    local ok_hag, hag = call_f32("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", "h,b->f32", veh_h, true)
    if ok_hag then
        s.height_above_ground = math.max(0.0, hag)
    end

    local ok_hb, hb = call_bool("VEHICLE::_IS_VEHICLE_HANDBRAKE_ON", "h->b", veh_h)
    s.handbrake_on = ok_hb and hb

    local ok_bo, bo = call_bool("VEHICLE::IS_VEHICLE_IN_BURNOUT", "h->b", veh_h)
    s.in_burnout = ok_bo and bo

    -- GTA VI 1.0.2.1 vehicle body health is normalized [0.0..1.0]
    local ok_bh, bh = call_f32("VEHICLE::GET_VEHICLE_BODY_HEALTH", "h->f32", veh_h)
    if ok_bh then
        s.body_health = math.clamp(bh, 0.0, 1.0)
    else
        s.body_health = last_body_hp
    end

    if switched then
        s.delta_v_xy = 0.0
        s.body_hp_drop = 0.0
    else
        local dvx = s.vx_world - last_vx_world
        local dvy = s.vy_world - last_vy_world
        s.delta_v_xy = math.sqrt(dvx * dvx + dvy * dvy)
        s.body_hp_drop = math.max(0.0, last_body_hp - s.body_health)
    end

    local ok_col, col = call_bool("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING", "h->b", veh_h)
    s.collided = ok_col and col

    if s.collided and has_native_name("ENTITY::_GET_ENTITY_COLLIDING_ENTITY") then
        buffer.fill(buf_col_ent, 0, 0)
        buffer.fill(buf_col_mat, 0, 0)
        local ok_ce, got_ce = pcall(
            vise.native.call,
            "ENTITY::_GET_ENTITY_COLLIDING_ENTITY",
            "h,buf,buf->b",
            veh_h,
            buf_col_ent,
            buf_col_mat
        )
        if ok_ce and got_ce == true then
            local other = buffer.readstring(buf_col_ent, 0, 16)
            if is_valid_handle(other) then
                s.colliding_handle = other
                local ok_et, et = pcall(vise.native.call, "ENTITY::GET_ENTITY_TYPE", "h->u32", other)
                if ok_et and type(et) == "number" then
                    s.colliding_type = et
                end
            end
        end
    end

    local hl, hw = read_dimensions(veh_h)
    s.half_len = hl
    s.half_wid = hw

    local safe_dt = math.clamp(dt, 0.0, 0.25)

    road_accum_s += safe_dt
    if switched or road_accum_s >= Config.TELEMETRY.on_road_sample_interval_s then
        road_accum_s = 0.0
        local ok_rd, on_rd = call_bool("PATH::IS_POINT_ON_ROAD", "v3->b", s.x, s.y, s.z)
        if ok_rd then
            cached_on_road = on_rd
        end
    end
    s.is_on_road = cached_on_road

    local ok_slip, slip = call_bool("PED::IS_USING_SLIPSTREAM", "h->b", ped)
    s.is_slipstream = ok_slip and slip

    local ok_pi, p_idx = pcall(vise.native.call, "PLAYER::GET_PLAYER_INDEX", "->i32")
    local player_idx = if ok_pi and type(p_idx) == "number" then p_idx else 0

    -- Police pursuit / wanted level detection throttled at 4 Hz (zero stutter, read-only)
    wanted_accum_s += safe_dt
    if switched or wanted_accum_s >= 0.25 then
        wanted_accum_s = 0.0
        local wl = 0
        local ok_wl, raw_wl = pcall(vise.native.call, "PLAYER::GET_PLAYER_WANTED_LEVEL", "i32->i32", player_idx)
        if ok_wl and type(raw_wl) == "number" and raw_wl > 0 then
            wl = math.floor(raw_wl)
        else
            local ok_wg, is_gt = call_bool("PLAYER::IS_PLAYER_WANTED_LEVEL_GREATER", "i32,i32->b", player_idx, 0)
            if ok_wg and is_gt then
                wl = 1
            else
                local ok_ws, w_score = pcall(vise.native.call, "LAW::GET_WANTED_SCORE", "i32->i32", player_idx)
                if ok_ws and type(w_score) == "number" and w_score > 0 then
                    wl = 1
                end
            end
        end
        cached_wanted_level = wl
        cached_in_pursuit = (wl > 0)
    end
    s.wanted_level = cached_wanted_level
    s.in_pursuit = cached_in_pursuit

    local ok_pav, pav_ms = pcall(vise.native.call, "PLAYER::GET_TIME_SINCE_PLAYER_DROVE_ON_PAVEMENT", "i32->i32", player_idx)
    if ok_pav and type(pav_ms) == "number" and pav_ms >= 0 then
        s.time_since_pavement_ms = pav_ms
    end

    -- Radio track hash (u32 in GTA VI 1.0.2.1)
    local ok_tr, tr_hash = pcall(vise.native.call, "AUDIO::GET_CURRENT_TRACK_SOUND_NAME", "i32->u32", 0)
    if ok_tr and type(tr_hash) == "number" then
        s.radio_track_hash = tr_hash
        if has_track_init and tr_hash ~= 0 and tr_hash ~= last_track_hash then
            s.radio_changed = true
        end
        last_track_hash = tr_hash
        has_track_init = true
    end

    -- 20 Hz vehicle pool scan within 35 m
    pool_accum_s += safe_dt
    if switched or pool_accum_s >= Config.TELEMETRY.pool_scan_interval_s then
        pool_accum_s = 0.0
        cached_nearby = scan_nearby_vehicles(veh_h, s.x, s.y, s.z)
    end
    s.nearby_vehicles = cached_nearby

    last_veh = veh_h
    last_vx_world = s.vx_world
    last_vy_world = s.vy_world
    last_body_hp = s.body_health

    return s
end

return Telemetry
