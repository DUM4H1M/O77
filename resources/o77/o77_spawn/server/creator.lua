-- New players build their character in the world with open77_creator, not in the game's main menu.
-- server.jsonc turns that on (open77_appearance_creation = "runtime").
--
-- The creator waits until this file says the player is ready for it: placed at their spawn, and
-- registered as a citizen. The registration form (rp_identity) opens at the same moment as the
-- creator would, and only one of them can have the screen.

local waiting = {}   -- [playerId] = true: placed, not registered yet

local function registered(playerId)
    local ok, answer = pcall(function() return exports.rp_identity:isRegistered(playerId) end)
    return not ok or answer == true   -- without rp_identity there is no form to wait for
end

local function release(playerId)
    waiting[playerId] = nil
    pcall(function() return exports.open77_creator:playerPlaced(playerId) end)
end

-- Called by main.lua once the player stands where they will play.
function CreatorPlayerPlaced(playerId)
    if registered(playerId) then release(playerId) else waiting[playerId] = true end
end

-- rp_identity: this player registered, or staff edited their record. A returning citizen's record
-- can also finish loading after the placement, which sends no event: hence the check below.
AddEventHandler("rp_identity:changed", function(id)
    local playerId = tonumber(id)
    if playerId and waiting[playerId] then release(playerId) end
end)

CreateThread(function()
    while true do
        Wait(2000)
        for playerId in pairs(waiting) do
            if registered(playerId) then release(playerId) end
        end
    end
end)

AddEventHandler("onPlayerDisconnected", function(id)
    local playerId = tonumber(id)
    if playerId then waiting[playerId] = nil end
end)

CreateThread(function()
    -- Exports answer once every resource of the start has finished loading.
    for _ = 1, 200 do
        local ok, done = pcall(function() return exports.open77_creator:expectPlacement(true) end)
        if ok and done then
            print("[o77_spawn] character creator ready")
            return
        end
        Wait(50)
    end
    print("[o77_spawn] open77_creator does not answer: new players cannot build their character")
end)
