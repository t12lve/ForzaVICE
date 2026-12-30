--!nocheck
-- ForzaVICE v2.0 session-only FIFO stock-screen clone allocator (`scripts/lib/phone_clone_pool.luau`).
-- Interoperates with other mods via vise.events ("vise.phone_clone.claimed" / ".released" / ".catalog").
-- NEVER persisted to vise.storage. Adopts existing tiles on hot reload; Settings (0xA4FEB6F7) is last resort.

local ClonePool = {}

export type StockSlot = {
    stock_id: number,
    label_hash: number,
    tag: string,
    last_resort: boolean?,
}

export type Claim = {
    key: string,
    name: string,
    stock_id: number,
    label_hash: number,
    app_id: number?,
    owner: string,
    adopted: boolean,
}

-- 10 real GTA VI 1.0.2.1 stock home-screen app IDs & label hashes (from live home grid).
-- Settings (2768156407 / 0xA4FEB6F7) is strictly last resort.
local STOCK_SLOTS: { StockSlot } = {
    { stock_id = 3729526791, label_hash = 648983013,  tag = "slot_1" },
    { stock_id = 3668920656, label_hash = 3031388077, tag = "slot_2" },
    { stock_id = 626544054,  label_hash = 1304043647, tag = "slot_3" },
    { stock_id = 9722584,    label_hash = 868892441,  tag = "slot_4" },
    { stock_id = 444471228,  label_hash = 2196639155, tag = "slot_5" },
    { stock_id = 1493973799, label_hash = 884319044,  tag = "slot_6" },
    { stock_id = 1856990077, label_hash = 1358065026, tag = "slot_7" },
    { stock_id = 1578688043, label_hash = 1829365085, tag = "slot_8" },
    { stock_id = 3311376024, label_hash = 58535824,   tag = "slot_9" },
    { stock_id = 2768156407, label_hash = 1598778991, tag = "settings", last_resort = true },
}
local SETTINGS_STOCK_ID = 2768156407 -- 0xA4FEB6F7

local OWNER = (vise and vise.mod and vise.mod.id) or "forzavice"
local EVT_CLAIMED = "vise.phone_clone.claimed"
local EVT_RELEASED = "vise.phone_clone.released"
local EVT_CATALOG = "vise.phone_clone.catalog"

local claims_by_key: { [string]: Claim } = {}
local claims_by_stock: { [number]: Claim } = {}
local listeners_bound = false

local function emit(name: string, payload: any)
    if vise and vise.events and type(vise.events.emit) == "function" then
        pcall(vise.events.emit, name, payload)
    end
end

local function bind_events()
    if listeners_bound or not (vise and vise.events and type(vise.events.on) == "function") then
        return
    end
    listeners_bound = true
    pcall(vise.events.on, EVT_CLAIMED, function(p: any)
        if type(p) ~= "table" or type(p.key) ~= "string" or type(p.stock_id) ~= "number" then
            return
        end
        if p.owner == OWNER then
            return
        end
        local c: Claim = {
            key = p.key,
            name = tostring(p.name or p.key),
            stock_id = p.stock_id,
            label_hash = tonumber(p.label_hash) or 0,
            app_id = tonumber(p.app_id),
            owner = tostring(p.owner or "other"),
            adopted = false,
        }
        claims_by_key[p.key] = c
        claims_by_stock[p.stock_id] = c
    end)
    pcall(vise.events.on, EVT_RELEASED, function(p: any)
        if type(p) ~= "table" then
            return
        end
        if p.owner == OWNER then
            return
        end
        local sid = tonumber(p.stock_id)
        if sid and claims_by_stock[sid] and (p.key == nil or claims_by_stock[sid].key == p.key) then
            local k = claims_by_stock[sid].key
            claims_by_stock[sid] = nil
            claims_by_key[k] = nil
        end
    end)
    pcall(vise.events.on, EVT_CATALOG, function()
        for _, c in claims_by_key do
            if c.owner == OWNER then
                emit(EVT_CLAIMED, {
                    key = c.key,
                    name = c.name,
                    stock_id = c.stock_id,
                    label_hash = c.label_hash,
                    app_id = c.app_id,
                    owner = c.owner,
                })
            end
        end
    end)
end

local function read_home_apps(): { any }?
    if not (vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table") then
        return nil
    end
    local combined: { any } = {}
    local any_ok = false
    for _, fn_name in { "home_apps", "unlocked_apps" } do
        local fn = vise.gameui.phone[fn_name]
        if type(fn) == "function" then
            local ok, list = pcall(fn)
            if ok and type(list) == "table" then
                any_ok = true
                for i = 1, #list do
                    table.insert(combined, list[i])
                end
            end
        end
    end
    if not any_ok or #combined == 0 then
        return nil
    end
    return combined
end

local function carried_stock_id(entry: any): number?
    local tid = tonumber(entry.tile_id)
    if tid ~= nil and tid ~= 0 then
        return tid
    end
    local id = tonumber(entry.id)
    if id ~= nil and id ~= 0 then
        return id
    end
    return nil
end

local function find_slot(stock_id: number): StockSlot?
    for i = 1, #STOCK_SLOTS do
        if STOCK_SLOTS[i].stock_id == stock_id then
            return STOCK_SLOTS[i]
        end
    end
    return nil
end

local function build_present_map(apps: { any }?): { [number]: any }?
    if apps == nil then
        return nil
    end
    local map: { [number]: any } = {}
    for i = 1, #apps do
        local a = apps[i]
        if type(a) == "table" and type(a.id) == "number" then
            map[a.id] = a
        end
    end
    return map
end

function ClonePool.stock_slots(): { StockSlot }
    return STOCK_SLOTS
end

-- Claims a stock screen slot (FIFO,Settings strictly last resort).
-- Adopts an existing matching tile across hot reloads when possible.
function ClonePool.request(opts: {
    key: string,
    name: string,
    label: string?,
    icon_key: any?,
    preferred_stock_id: number?,
}): (Claim?, string?)
    bind_events()
    local key = tostring(opts.key or "")
    local name = tostring(opts.name or key)
    if key == "" then
        return nil, "invalid_key"
    end

    -- Already claimed by this VM
    if claims_by_key[key] ~= nil then
        return claims_by_key[key], nil
    end

    local apps = read_home_apps()
    local present = build_present_map(apps)

    -- 1. Adopt an existing matching tile across hot reload & mark other custom tiles occupied
    local live_taken: { [number]: boolean } = {}
    if apps ~= nil then
        for i = 1, #apps do
            local a = apps[i]
            if type(a) == "table" then
                local sid = carried_stock_id(a)
                if a.custom == true or a.display_name ~= nil then
                    local dn = tostring(a.display_name or "")
                    local is_ours = (dn ~= "" and (dn == tostring(opts.label or "") or dn == name))
                    if is_ours and sid ~= nil and claims_by_stock[sid] == nil then
                        local slot = find_slot(sid)
                        local adopted: Claim = {
                            key = key,
                            name = name,
                            stock_id = sid,
                            label_hash = tonumber(a.label_hash) or (if slot then slot.label_hash else 0),
                            app_id = tonumber(a.id) or sid,
                            owner = OWNER,
                            adopted = true,
                        }
                        claims_by_key[key] = adopted
                        claims_by_stock[sid] = adopted
                        emit(EVT_CLAIMED, {
                            key = adopted.key,
                            name = adopted.name,
                            stock_id = adopted.stock_id,
                            label_hash = adopted.label_hash,
                            app_id = adopted.app_id,
                            owner = adopted.owner,
                        })
                        return adopted, nil
                    elseif not is_ours and sid ~= nil then
                        live_taken[sid] = true
                    end
                elseif sid ~= nil and find_slot(sid) == nil then
                    -- Learn any additional live stock slot dynamically
                    table.insert(STOCK_SLOTS, #STOCK_SLOTS, {
                        stock_id = sid,
                        label_hash = tonumber(a.label_hash) or 0,
                        tag = "learned",
                        last_resort = (sid == SETTINGS_STOCK_ID),
                    })
                end
            end
        end
    end

    -- 2. Try caller-preferred stock ID if free
    local chosen: StockSlot? = nil
    if type(opts.preferred_stock_id) == "number" and claims_by_stock[opts.preferred_stock_id] == nil and not live_taken[opts.preferred_stock_id] then
        local pref = find_slot(opts.preferred_stock_id)
        if pref ~= nil and (present == nil or present[pref.stock_id] ~= nil) then
            chosen = pref
        end
    end

    -- 3. FIFO over non-last-resort slots present on home grid (or all non-last-resort offline)
    if chosen == nil then
        for i = 1, #STOCK_SLOTS do
            local s = STOCK_SLOTS[i]
            if not s.last_resort and claims_by_stock[s.stock_id] == nil and not live_taken[s.stock_id] then
                if present == nil or present[s.stock_id] ~= nil then
                    chosen = s
                    break
                end
            end
        end
    end

    -- 4. Fallback: allow Settings (0xA4FEB6F7) strictly as last resort
    if chosen == nil then
        for i = 1, #STOCK_SLOTS do
            local s = STOCK_SLOTS[i]
            if s.last_resort and claims_by_stock[s.stock_id] == nil and not live_taken[s.stock_id] then
                if present == nil or present[s.stock_id] ~= nil then
                    chosen = s
                    break
                end
            end
        end
    end

    if chosen == nil then
        return nil, "no_free_stock_slot"
    end

    local live_label = chosen.label_hash
    if present ~= nil and present[chosen.stock_id] and type(present[chosen.stock_id].label_hash) == "number" then
        live_label = present[chosen.stock_id].label_hash
    end

    local app_id: number? = nil
    if vise and type(vise.gameui) == "table" and type(vise.gameui.phone) == "table" and type(vise.gameui.phone.app_add) == "function" then
        local ok_add, id = pcall(vise.gameui.phone.app_add, name, opts.label or name, opts.icon_key, chosen.stock_id)
        if ok_add and type(id) == "number" then
            app_id = id
        end
    end

    local claim: Claim = {
        key = key,
        name = name,
        stock_id = chosen.stock_id,
        label_hash = live_label,
        app_id = app_id,
        owner = OWNER,
        adopted = false,
    }
    claims_by_key[key] = claim
    claims_by_stock[chosen.stock_id] = claim
    emit(EVT_CLAIMED, {
        key = claim.key,
        name = claim.name,
        stock_id = claim.stock_id,
        label_hash = claim.label_hash,
        app_id = claim.app_id,
        owner = claim.owner,
    })
    return claim, nil
end

function ClonePool.release(key_or_stock: string | number): boolean
    local c: Claim? = nil
    if type(key_or_stock) == "string" then
        c = claims_by_key[key_or_stock]
    elseif type(key_or_stock) == "number" then
        c = claims_by_stock[key_or_stock]
    end
    if c == nil then
        return false
    end
    claims_by_key[c.key] = nil
    claims_by_stock[c.stock_id] = nil
    emit(EVT_RELEASED, {
        key = c.key,
        stock_id = c.stock_id,
        owner = OWNER,
    })
    return true
end

function ClonePool.claimed(): { [string]: Claim }
    local out: { [string]: Claim } = {}
    for k, v in claims_by_key do
        out[k] = v
    end
    return out
end

function ClonePool.reset()
    table.clear(claims_by_key)
    table.clear(claims_by_stock)
end

bind_events()

return ClonePool
