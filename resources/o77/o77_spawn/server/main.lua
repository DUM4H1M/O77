-- o77_spawn: places players when they join and respawns them after a death.
--
-- The roleplay pack expects a game mode to do this. The stock one, freeroam, also hands every
-- player free vehicles, weapons and teleports, so this server runs only the part it needs.
-- The join and respawn sequence follows gamemodes/freeroam in Open2077/open77-resources (MIT).

local Config = SpawnConfig
local joins = {}   -- [playerId] = "waiting" | "pending" | "done"
local notes = {}   -- [playerId] = the note the readiness gate opened with

local function log(message, ...)
    print(("[o77_spawn] " .. message):format(...))
end

-- Another resource still holds this player (character creation, restoring a position...).
-- Placing a player before the gate opens can crash their client.
local function held(playerId)
    return not Open77.ready.isReady(playerId)
end

local function respawn(playerId, bucket)
    return Open77.players.respawn(playerId, {
        position = Config.point,
        heading = Config.heading,
        bucket = bucket or 0,
        health = Config.health,
        graceMs = Config.graceMs,
    })
end

local function place(playerId)
    local life = Open77.players.getLifeState(playerId)
    if not life then return false, "player_not_found" end
    if life.phase == "alive" or life.phase == "recovering" then
        local ok, reason = Open77.players.kill(playerId, { cause = "script", weapon = "o77_spawn:join" })
        if not ok then return false, reason end
    elseif life.phase ~= "dead" then
        return false, "transition_in_progress"
    end
    return respawn(playerId, life.bucket)
end

local function join(playerId)
    if joins[playerId] then return end
    if held(playerId) then
        joins[playerId] = "waiting"
        return
    end
    if (notes[playerId] or ""):sub(1, #Config.placedNote) == Config.placedNote then
        joins[playerId] = "done"
        log("player %d is back at their saved position", playerId)
        CreatorPlayerPlaced(playerId)
        return
    end

    joins[playerId] = "pending"
    local waited = 0
    local function attempt()
        if joins[playerId] ~= "pending" then return end
        local ok, reason = place(playerId)
        if ok then
            joins[playerId] = "done"
            log("player %d placed at the spawn point", playerId)
            CreatorPlayerPlaced(playerId)
        elseif (reason == "player_not_found" or reason == "transition_in_progress")
            and waited < Config.joinTimeoutMs then
            waited = waited + Config.joinRetryMs
            SetTimeout(Config.joinRetryMs, attempt)
        else
            joins[playerId] = nil
            log("player %d could not be placed: %s", playerId, tostring(reason))
        end
    end
    attempt()
end

-- The player's world is up.
RegisterNetEvent("open77:session:gameplayReady", function()
    local playerId = tonumber(source)
    if playerId and playerId > 0 then join(playerId) end
end)

-- Nobody holds the player any more. This can come before or after gameplayReady.
AddEventHandler("onPlayerReady", function(id, note)
    local playerId = tonumber(id)
    if not playerId then return end
    notes[playerId] = type(note) == "string" and note or ""
    if joins[playerId] == "waiting" then
        joins[playerId] = nil
        join(playerId)
    end
end)

AddEventHandler("onPlayerLifeStateChanged", function(id, _, phase)
    local playerId = tonumber(id)
    if phase ~= "dead" or not playerId or held(playerId) then return end
    SetTimeout(Config.respawnDelayMs, function()
        if held(playerId) then return end
        local life = Open77.players.getLifeState(playerId)
        -- Somebody else (an admin, a medic, the join placement) already brought them back.
        if not life or life.phase ~= "dead" then return end
        local ok, reason = respawn(playerId, life.bucket)
        if not ok then log("player %d could not be respawned: %s", playerId, tostring(reason)) end
    end)
end)

AddEventHandler("onPlayerDisconnected", function(id)
    local playerId = tonumber(id)
    if not playerId then return end
    joins[playerId] = nil
    notes[playerId] = nil
end)
