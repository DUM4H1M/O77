-- The role of a character: saved by opx_core with the character (metadata `role`), its starting items
-- (metadata `roleKit` remembers what was given), and the moderator reset.

local TEXT = Config.text
local reserved = {} -- [player] = { citizenId, role } between the form and the loading of the new character
local giving = {}   -- [player] = true while starting items are being handed out
local asked = {}    -- [player] = time of the last role choice received
local ADMIN_ROW = 'role.reset'

local function log(text, ...) print(('[o77_roles] ' .. text):format(...)) end

local function playerId(value)
    local id = math.tointeger(tonumber(value))
    return id and id >= 1 and id or nil
end

local function core(name, ...)
    local ok, a, b = pcall(Open77.exports.callSync, 'opx_core', name, ...)
    if not ok then return nil, tostring(a) end
    return a, b
end

-- opx_inventory, or whatever opx_core is set to use for the inventory.
local function inventory(name, ...)
    local ok, a, b = pcall(Open77.exports.callSync, core('GetProvider', 'inventory') or 'opx_inventory', name, ...)
    if not ok then return nil, tostring(a) end
    return a, b
end

local function notify(src, text, kind) core('Notify', src, text, kind or 'info') end

local function citizenOf(src)
    local data = core('GetPlayer', src)
    return type(data) == 'table' and data.citizenId or nil
end

local function save(src) pcall(Open77.exports.call, 'opx_core', 'SaveCharacter', src) end

local function roleOf(src) return Config.roleOf((core('GetMetadata', src, 'role'))) end

-- "90 x Rifle ammo", with the name the inventory shows.
local function itemText(row)
    local def = inventory('GetItemDefinition', row.item)
    local name = type(def) == 'table' and def.label or nil
    if type(name) == 'table' then name = name.en end
    if type(name) ~= 'string' then name = row.item end
    return (row.count or 1) > 1 and ('%d x %s'):format(row.count, name) or name
end

-- Starting items ------------------------------------------------------------------------------------

-- Hands out what the character has not had yet. Runs again at every spawn, and at /role, until the kit is complete.
-- Each item is marked as soon as it is given, so nothing is ever given twice. Coroutine only.
local function giveKit(src)
    local role, citizenId = roleOf(src), citizenOf(src)
    if not role or not citizenId or giving[src] then return end
    local kit = core('GetMetadata', src, 'roleKit')
    if type(kit) ~= 'table' or kit.role ~= role.id then kit = { role = role.id, given = {} } end
    if kit.done then return end
    if type(kit.given) ~= 'table' then kit.given = {} end

    giving[src] = true
    local received, full, failed = {}, {}, {}
    for _, row in ipairs(role.kit or {}) do
        if not kit.given[row.item] then
            local ok, why
            for _ = 1, 30 do -- the pockets may still be loading
                if citizenOf(src) ~= citizenId then giving[src] = nil return end
                ok, why = inventory('AddItem', src, row.item, row.count or 1)
                if ok == true or why == 'too_heavy' or why == 'no_slot' or why == 'max_stack' then break end
                Wait(500) -- anything else may pass: try again
            end
            if ok == true then
                kit.given[row.item] = true
                received[#received + 1] = itemText(row)
                core('SetMetadata', src, 'roleKit', kit)
            else
                local list = (why == 'too_heavy' or why == 'no_slot' or why == 'max_stack') and full or failed
                list[#list + 1] = itemText(row)
                log('starting item %s not given to %s: %s', row.item, citizenId, tostring(why))
            end
        end
    end
    giving[src] = nil
    if #full == 0 and #failed == 0 then
        kit.done = true
        core('SetMetadata', src, 'roleKit', kit)
        log('%s starting items given to %s', role.id, citizenId)
    end
    if #received > 0 then notify(src, TEXT.kit:format(table.concat(received, ', ')), 'success') end
    if #full > 0 then notify(src, TEXT.kitFull:format(table.concat(full, ', ')), 'warning') end
    if #failed > 0 then notify(src, TEXT.kitFailed:format(table.concat(failed, ', ')), 'error') end
    save(src)
end

local function setRole(src, role)
    local ok, why = core('SetMetadata', src, 'role', role.id)
    if ok ~= true then
        log('role %s of player %d not saved: %s', role.id, src, tostring(why))
        return false
    end
    log('%s is now a %s', tostring(citizenOf(src)), role.id)
    return true
end

-- The role chosen in the form ------------------------------------------------------------------------

-- Called by opx_character between creating the character and loading it.
exports('Reserve', function(src, citizenId, roleId)
    src = playerId(src)
    local role = Config.roleOf(roleId)
    if GetInvokingResource() ~= 'opx_character' or not src or type(citizenId) ~= 'string' or not role then return false end
    reserved[src] = { citizenId = citizenId, role = role }
    return true
end)

AddEventHandler('opx:playerLoaded', function(source, data)
    local src = playerId(source)
    local r = src and reserved[src]
    if not r then return end
    reserved[src] = nil
    if type(data) == 'table' and data.citizenId == r.citizenId and not roleOf(src) and setRole(src, r.role) then save(src) end
end)

-- In the world ----------------------------------------------------------------------------------------

-- A character in the world that has no role: a new one whose choice was lost, one from before the roles,
-- or one a moderator reset. In the creation and the selection nothing is loaded or it is still `isNew`.
local function mayChoose(src)
    local data = core('GetPlayer', src)
    return type(data) == 'table' and data.isNew ~= true and not Config.roleOf((core('GetMetadata', src, 'role')))
end

AddEventHandler('opx:character:spawned', function(source)
    local src = playerId(source)
    if not src then return end
    CreateThread(function()
        Wait(3000) -- the screen is uncovered by then
        local citizenId = citizenOf(src)
        if not citizenId then return end
        if roleOf(src) then return giveKit(src) end
        if mayChoose(src) then TriggerClientEvent('o77_roles:ask', src) end
    end)
end)

RegisterNetEvent('o77_roles:choose', function(roleId)
    local src = playerId(source)
    local role = Config.roleOf(roleId)
    if not src or not role then return end
    local now = GetGameTimer()
    if asked[src] and now - asked[src] < 1000 then return end
    asked[src] = now
    if not mayChoose(src) or not setRole(src, role) then return end
    notify(src, TEXT.picked:format(role.name), 'success')
    CreateThread(function() giveKit(src) end)
end)

RegisterNetEvent('o77_roles:later', function()
    local src = playerId(source)
    if src and mayChoose(src) then notify(src, TEXT.later, 'info') end
end)

AddEventHandler('onPlayerDisconnected', function(rawId)
    local src = playerId(rawId)
    if src then reserved[src], asked[src], giving[src] = nil, nil, nil end
end)

RegisterCommand(Config.command, function(source)
    local src = playerId(source)
    if not src then return end
    local role = roleOf(src)
    if role then
        notify(src, TEXT.yourRole:format(role.name), 'info')
        CreateThread(function() giveKit(src) end) -- what did not fit before
        return
    end
    if mayChoose(src) then TriggerClientEvent('o77_roles:ask', src) end
end, false)

-- Moderators ----------------------------------------------------------------------------------------

-- Money, belongings and looks stay. The items of the next role are given when it is chosen.
local function reset(staff, target, reason)
    local citizenId = citizenOf(target)
    if not citizenId then return false, 'That player is not playing a character.' end
    if giving[target] then return false, 'That player is receiving items. Try again in a moment.' end
    local old = core('GetMetadata', target, 'role')
    if old == nil then return false, 'That character has no role to reset.' end
    local ok, why = core('SetMetadata', target, 'role', nil)
    if ok ~= true then return false, 'Not reset: ' .. tostring(why) end
    core('SetMetadata', target, 'roleKit', nil)
    save(target)
    log('role of %s (player %d) reset by %s: was %s, reason: %s', citizenId, target,
        staff and ('%s (player %d)'):format(tostring(GetPlayerName(staff)), staff) or 'the server console',
        tostring(old), reason ~= '' and reason or 'none given')
    notify(target, TEXT.wasReset, 'info')
    TriggerClientEvent('o77_roles:ask', target)
    return true, ('Role reset. It was %s.'):format(tostring(old))
end

-- Restricted: only who holds the right command.resetrole (owners do) can run it.
RegisterCommand(Config.resetCommand, function(source, args)
    local staff = playerId(source)
    args = type(args) == 'table' and args or {}
    local function reply(ok, text)
        if staff then notify(staff, text, ok and 'success' or 'error') else log('%s', text) end
    end
    local target = args[1] == 'me' and staff or playerId(args[1])
    if not target then return reply(false, ('Use: /%s <player id|me> [reason]'):format(Config.resetCommand)) end
    local reason = table.concat(args, ' ', 2):gsub('%c', ' '):sub(1, 200)
    reply(reset(staff, target, reason))
end, true)

-- The same reset as a row on a player's page in the staff menu (F10).
AddEventHandler('o77_roles:adminReset', function(source, id, targetId)
    local staff, target = playerId(source), playerId(targetId)
    if id ~= ADMIN_ROW or not staff or not target then return end
    local ok, allowed = pcall(Open77.exports.callSync, 'opx_admin', 'CanUse', staff, ADMIN_ROW)
    if not ok or allowed ~= true then return end
    local done, text = reset(staff, target, 'staff menu')
    notify(staff, text, done and 'success' or 'error')
end)

-- What other resources know about us ------------------------------------------------------------------

exports('GetRole', function(src)
    src = playerId(src)
    local role = src and roleOf(src)
    return role and role.id or nil
end)

local function registerItems()
    for item, def in pairs(Config.items) do
        local ok, why = inventory('RegisterItem', item, { label = def.label, description = def.description, weightG = def.weightG })
        if ok ~= true then log('item %s not registered: %s', item, tostring(why)) end
    end
end

local function addAdminRow()
    if GetResourceState('opx_admin') ~= 'running' then return end
    local ok, added, why = pcall(Open77.exports.callSync, 'opx_admin', 'AddAction', {
        id = ADMIN_ROW, event = 'o77_roles:adminReset', right = 'command.' .. Config.resetCommand, target = true,
        label = 'Reset role', description = 'The player can choose a role again. Money, belongings and looks stay.',
    })
    if not ok or added ~= true then log('staff menu row not added: %s', tostring(ok and why or added)) end
end

local function addHelp()
    if GetResourceState('opx_chat') ~= 'running' then return end
    pcall(Open77.exports.callSync, 'opx_chat', 'SetCommandHelp', Config.command, { en = 'Your role, or the choice when you have none.' })
    pcall(Open77.exports.callSync, 'opx_chat', 'SetCommandHelp', Config.resetCommand,
        { en = 'Let a player choose a role again.' }, { { name = 'player id' }, { name = 'reason', optional = true } })
end

AddEventHandler('onResourceStart', function(name)
    local own = name == GetCurrentResourceName()
    if own or name == (core('GetProvider', 'inventory') or 'opx_inventory') then registerItems() end
    if own or name == 'opx_admin' then addAdminRow() end
    if own or name == 'opx_chat' then addHelp() end
end)
