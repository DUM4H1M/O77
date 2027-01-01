-- Items on the ground. They leave the pockets through opx_inventory (its action `ground`, added in
-- opx/patches.json) and come back with its AddItem, so weights, slots and weapon data stay its business.

local GROUND = Config.ground
local drops = {}  -- [id] = { item, count, meta, x, y, z, bucket, prop, untilMs }
local near = {}   -- [player] = the id this player is offered
local asked = {}  -- [player] = time of the last pick up request
local total, serial = 0, 0

local function log(text, ...) print(('[o77_inventory] ' .. text):format(...)) end

local function playerId(value)
    local id = math.tointeger(tonumber(value))
    return id and id >= 1 and id or nil
end

local function call(resource, name, ...)
    local ok, a, b = pcall(Open77.exports.callSync, resource, name, ...)
    if not ok then return nil, tostring(a) end
    return a, b
end

local function inventory(name, ...)
    return call(call('opx_core', 'GetProvider', 'inventory') or 'opx_inventory', name, ...)
end

local function who(src)
    local data = call('opx_core', 'GetPlayer', src)
    return type(data) == 'table' and data.citizenId or ('player ' .. src)
end

local function distance2(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return dx * dx + dy * dy + dz * dz
end

local function reachable(drop, pos, radius)
    return pos and pos.bucket == drop.bucket and distance2(pos, drop) <= radius * radius
end

local function forget(id)
    local drop = drops[id]
    drops[id], total, drop.gone = nil, total - 1, true
    if drop.prop then Open77.props.remove(drop.prop) end
end

-- The object is only the picture: without it the item can still be picked up.
local function draw(drop)
    local def = inventory('GetItemDefinition', drop.item)
    local model = GROUND.models[Config.categoryOf(drop.item, type(def) == 'table' and def or nil)] or GROUND.models.default
    local prop, why = Open77.props.create({
        model = model, position = { x = drop.x, y = drop.y, z = drop.z }, yaw = math.random(0, 359) + 0.0,
        bucket = drop.bucket, collision = false, streamingRadius = 60.0,
    })
    if not prop then log('no object for %s on the ground (%s): %s', drop.item, model, tostring(why)) end
    return prop
end

-- Called by opx_inventory just before the item leaves the pockets. Never waits. true | false, reason.
exports('Place', function(src, item, count, meta)
    src, count = playerId(src), math.tointeger(tonumber(count))
    if GetInvokingResource() ~= 'opx_inventory' or not src or type(item) ~= 'string' or not count or count < 1 then
        return false, 'invalid_drop'
    end
    local pos = Open77.players.position(src)
    if not pos then return false, 'no_position' end
    if total >= GROUND.max then return false, 'ground_full' end
    serial, total = serial + 1, total + 1
    -- Around the feet, each a little further round, so several items do not sit in one another.
    local angle = serial * 2.4
    local drop = {
        item = item, count = count, meta = type(meta) == 'table' and meta or nil, bucket = pos.bucket or 0,
        x = pos.x + math.cos(angle) * 0.5, y = pos.y + math.sin(angle) * 0.5, z = pos.z,
        untilMs = GetGameTimer() + GROUND.keepMinutes * 60000,
    }
    drops[serial] = drop
    -- Later: opx_inventory is waiting for this answer and cannot be asked anything until it has it.
    CreateThread(function()
        log('%s dropped %d x %s%s', who(src), count, item, drop.meta and drop.meta.serial and (' #' .. tostring(drop.meta.serial)) or '')
        local prop = draw(drop)
        if drop.gone then
            if prop then Open77.props.remove(prop) end
        else
            drop.prop = prop
        end
    end)
    return true
end)

local REASONS = { too_heavy = 'tooHeavy', no_slot = 'noRoom', max_stack = 'noRoom' }

RegisterNetEvent('o77_inventory:pickup', function(id)
    local src = playerId(source)
    id = math.tointeger(tonumber(id))
    if not src or not id then return end
    local now = GetGameTimer()
    if asked[src] and now - asked[src] < 300 then return end
    asked[src] = now
    local drop = drops[id]
    -- A little more than what is offered: the player may still be moving.
    if not drop or not reachable(drop, Open77.players.position(src), GROUND.distance + 1.0) then return end
    if Open77.players.isDead(src) == true then return end
    -- No wait between the two, so one item cannot go to two players.
    local ok, why = inventory('AddItem', src, drop.item, drop.count, drop.meta)
    if ok ~= true then
        return TriggerClientEvent('o77_inventory:message', src, REASONS[why] or 'notNow', nil, nil, 'error')
    end
    forget(id)
    log('%s picked up %d x %s', who(src), drop.count, drop.item)
    TriggerClientEvent('o77_inventory:message', src, 'pickedUp', drop.item, drop.count, 'success')
end)

-- Tells each player which item they can pick up, when it changes.
CreateThread(function()
    while true do
        Wait(400)
        if total > 0 or next(near) then
            local now = GetGameTimer()
            for id, drop in pairs(drops) do
                if now >= drop.untilMs then
                    log('%d x %s on the ground expired', drop.count, drop.item)
                    forget(id)
                end
            end
            local seen = {}
            for rawId, pos in pairs(Open77.players.positions()) do
                local src = playerId(rawId)
                local best, bestD
                for id, drop in pairs(drops) do
                    if reachable(drop, pos, GROUND.distance) then
                        local d = distance2(pos, drop)
                        if not best or d < bestD or (d == bestD and id < best) then best, bestD = id, d end
                    end
                end
                if src then
                    seen[src] = true
                    if near[src] ~= best then
                        near[src] = best
                        local drop = best and drops[best]
                        TriggerClientEvent('o77_inventory:near', src, best, drop and drop.item, drop and drop.count)
                    end
                end
            end
            for src in pairs(near) do
                if not seen[src] then
                    near[src] = nil
                    TriggerClientEvent('o77_inventory:near', src)
                end
            end
        end
    end
end)

AddEventHandler('onPlayerDisconnected', function(rawId)
    local src = playerId(rawId)
    if src then near[src], asked[src] = nil, nil end
end)

AddEventHandler('onResourceStart', function(name)
    if name ~= GetCurrentResourceName() and name ~= 'open77_props' then return end
    SetTimeout(5000, function()
        if GetResourceState('open77_props') ~= 'running' then
            log('open77_props is not running: items on the ground cannot be seen')
        end
    end)
end)
