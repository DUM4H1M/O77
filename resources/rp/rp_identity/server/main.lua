-- rp_identity: the citizen registry (server side). Changed for O77, see UPSTREAM.md.
--
-- A character's name is the player's Open//77 login name. Nobody fills in anything in game: a new
-- player gets a citizen record on arrival. The record's id is the NCID number, and rp_phone uses it
-- as the phone number. The columns birth, sex and origin of the original table are left empty.
--
-- The exports answer from a per-session cache so they never yield (synchronous export calls from
-- other resources fail with export_yielded if the callee touches the database).

local RESOURCE = "rp_identity"
local TABLE = "rp_identity_citizens"

local NAME_COLUMN_MAX = 24              -- characters the first_name column holds
local SHOW_RANGE = 5.0                  -- metres, showing a card to another player

local NCID_COLOR = { 0, 229, 255 }
local WARN_COLOR = { 255, 170, 0 }

-- Session cache: playerId (number) -> record { id, identifier, name }.
local citizens = {}
-- playerId -> true while the record is being read or created.
local admitting = {}

local SUGGESTIONS = {
    { command = "/carte", help = "Show your Night City ID card" },
    { command = "/montrercarte", help = "Show your ID card to a player within 5 m (ALT+click > Show ID works too)",
      parameters = { { name = "playerId", help = "The player who will see your card" } } },
}

-- ---------------------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------------------

local function log(text)
    print(("[%s] %s"):format(RESOURCE, text))
end

local function say(playerId, text)
    if type(playerId) ~= "number" or playerId < 1 then return end
    Open77.chat.send(playerId, { author = "NCID", color = NCID_COLOR, text = text })
end

local function warn(playerId, text)
    if type(playerId) ~= "number" or playerId < 1 then return end
    Open77.chat.send(playerId, { author = "NCID", color = WARN_COLOR, text = text })
end

-- ---------------------------------------------------------------------------------------
-- Storage
-- ---------------------------------------------------------------------------------------

local DB_TIMEOUT_S = 15 -- a query that never answers must not hang a handler forever

-- Runs one Open77.database method in its callback form and waits for the answer on this
-- resource's scheduler (the callback resumes there, never on the database worker). Every
-- database card documents a `.await` sugar for the same thing; the static validator of the
-- devkit does not know that spelling, so the wait is written out.
local function dbAwait(method, sql, params)
    local done, value = false, nil
    method(sql, params, function(result)
        done = true
        value = result
    end)
    local deadline = Open77.time.monotonic() + DB_TIMEOUT_S
    while not done do
        Wait(0)
        if Open77.time.monotonic() > deadline then
            log("database call timed out: " .. sql:sub(1, 48))
            return nil, "database_timeout"
        end
    end
    return value
end

-- The column is short and the login name is not: cut on a character, never inside one.
local function columnName(name)
    local out, count = {}, 0
    for char in name:gmatch("[\0-\x7F\xC2-\xF4][\x80-\xBF]*") do
        count = count + 1
        if count > NAME_COLUMN_MAX then break end
        out[count] = char
    end
    return table.concat(out)
end

local schemaReady = false
local schemaQueued, schemaReason = Open77.database.ready(function()
    dbAwait(Open77.database.query, [[
        CREATE TABLE IF NOT EXISTS rp_identity_citizens (
            id INT UNSIGNED NOT NULL AUTO_INCREMENT,
            identifier VARCHAR(64) NOT NULL,
            first_name VARCHAR(24) NOT NULL,
            last_name VARCHAR(24) NOT NULL,
            birth CHAR(10) NOT NULL,
            sex CHAR(1) NOT NULL,
            origin VARCHAR(16) NOT NULL,
            created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (id),
            UNIQUE KEY uq_rp_identity_identifier (identifier)
        )
    ]])
    schemaReady = true
    log("schema ready: " .. TABLE)
end)
if not schemaQueued then
    log(("Open77.database.ready refused (%s): there are no citizen records"):format(tostring(schemaReason)))
end

-- Returns the record of this identity (created when it has none) and whether it is new or renamed;
-- or nil, reason.
local function storeAdmit(identifier, name)
    for _ = 1, 120 do   -- at boot the table is created a moment after the first player can arrive
        if schemaReady then break end
        Wait(250)
    end
    if not schemaReady then return nil, "database_not_ready" end
    local stored, changed = columnName(name), false
    local select = "SELECT id, first_name, last_name FROM " .. TABLE .. " WHERE identifier = ?"
    local row, err = dbAwait(Open77.database.single, select, { identifier })
    if err then return nil, err end
    if type(row) ~= "table" then
        -- IGNORE: the same identity may have been registered by another session meanwhile.
        dbAwait(Open77.database.query, "INSERT IGNORE INTO " .. TABLE ..
            " (identifier, first_name, last_name, birth, sex, origin) VALUES (?, ?, '', '', '', '')",
            { identifier, stored })
        row, err = dbAwait(Open77.database.single, select, { identifier })
        if type(row) ~= "table" then return nil, err or "insert_failed" end
        changed = true
        log(('citizen #%s registered, name "%s"'):format(tostring(row.id), name))
    elseif row.first_name ~= stored or row.last_name ~= "" then
        dbAwait(Open77.database.query, "UPDATE " .. TABLE .. " SET first_name = ?, last_name = '' WHERE id = ?",
            { stored, row.id })
        changed = true
    end
    return { id = tonumber(row.id) or 0, identifier = identifier, name = name }, changed
end

-- ---------------------------------------------------------------------------------------
-- Nameplates and the ID card
-- ---------------------------------------------------------------------------------------

-- Every client applies (or drops) the override for that remote player.
local function pushNameplate(playerId, record)
    TriggerClientEvent("rp_identity:nameplate", -1, playerId, record and record.name or false)
end

-- One client gets the whole directory (its own resource just started).
local function sendDirectory(playerId)
    local directory = {}
    for id, record in pairs(citizens) do
        directory[tostring(id)] = record.name
    end
    TriggerClientEvent("rp_identity:directory", playerId, directory)
end

local function cardLines(record)
    return { ("NCID #%d - %s"):format(record.id, record.name) }
end

-- Shows a citizen's card to one player: a toast plus the same lines in chat.
local function showCard(toPlayerId, record, heading)
    local lines = cardLines(record)
    local id, reason = Open77.notifications.send(toPlayerId, {
        type = "info",
        title = heading,
        icon = "NCID",
        message = table.concat(lines, "  |  "),
        durationMs = 12000,
        position = "middle_left",
    })
    if not id then
        log(("notification to player %d refused: %s"):format(toPlayerId, tostring(reason)))
    end
    say(toPlayerId, heading)
    for _, line in ipairs(lines) do
        Wait(0) -- two sends in one tick arrive reversed; one tick per line keeps the order
        Open77.chat.send(toPlayerId, line)
    end
end

-- ---------------------------------------------------------------------------------------
-- Arrival
-- ---------------------------------------------------------------------------------------

-- Reads, or creates, the record of one connected player. Idempotent: safe on a second world-ready.
local function admit(playerId)
    if citizens[playerId] or admitting[playerId] then return end
    local identifier = Open77.players.identifier(playerId)
    local name = Open77.players.name(playerId)
    if not identifier or not name then
        log(("player %d has no identifier or name; registry skipped"):format(playerId))
        return
    end
    admitting[playerId] = true
    local record, changed = storeAdmit(identifier, name)
    admitting[playerId] = nil
    if Open77.players.identifier(playerId) ~= identifier then return end -- left meanwhile
    if not record then
        log(("no record for player %d: %s"):format(playerId, tostring(changed)))
        return
    end
    citizens[playerId] = record
    pushNameplate(playerId, record)
    if changed then TriggerEvent("rp_identity:changed", playerId) end
end

AddEventHandler("onPlayerReady", function(rawId)
    local playerId = tonumber(rawId)
    if playerId then admit(playerId) end
end)

AddEventHandler("onPlayerDisconnected", function(rawId)
    local playerId = tonumber(rawId)
    if not playerId then return end
    citizens[playerId] = nil
    admitting[playerId] = nil
    TriggerClientEvent("rp_identity:nameplate", -1, playerId, false)
end)

RegisterNetEvent("rp_identity:clientReady", function()
    local playerId = source
    if type(playerId) ~= "number" or playerId < 1 then return end
    sendDirectory(playerId)
end)

-- ---------------------------------------------------------------------------------------
-- Showing the card to another player (context menu action and /montrercarte)
-- ---------------------------------------------------------------------------------------

local function showCardTo(callerId, targetId)
    local record = citizens[callerId]
    if not record then
        warn(callerId, "Your ID card is not ready yet. Try again in a moment.")
        return
    end
    if not targetId or targetId < 1 or targetId == callerId then
        warn(callerId, "Pick another player to show your card to.")
        return
    end
    if not Open77.players.name(targetId) then
        warn(callerId, "Nobody with that id in the city.")
        return
    end
    local metres, reason = Open77.players.distance(callerId, targetId)
    if not metres then
        warn(callerId, "Cannot tell how far that player is (" .. tostring(reason) .. ").")
        return
    end
    if metres > SHOW_RANGE then
        warn(callerId, ("Too far away (%.1f m). Get within %d m to show your ID."):format(metres, SHOW_RANGE))
        return
    end
    local targetRecord = citizens[targetId]
    local targetName = targetRecord and targetRecord.name or (Open77.players.name(targetId) or ("player " .. targetId))
    showCard(targetId, record, ("%s shows you their ID"):format(record.name))
    say(callerId, ("You showed your ID to %s."):format(targetName))
end

RegisterNetEvent("rp_identity:showTo", function(target)
    local callerId = source
    if type(callerId) ~= "number" or callerId < 1 then return end
    showCardTo(callerId, tonumber(target))
end)

-- ---------------------------------------------------------------------------------------
-- Commands
-- ---------------------------------------------------------------------------------------

RegisterCommand("carte", function(source)
    if source == 0 then
        log("/carte: run it from the game, the console has no ID card")
        return
    end
    local record = citizens[source]
    if not record then
        warn(source, "The registry has no record of you yet. Try again in a moment.")
        CreateThread(function() admit(source) end)
        return
    end
    showCard(source, record, "Your Night City ID")
end, false)

RegisterCommand("montrercarte", function(source, args)
    if source == 0 then
        log("/montrercarte: run it from the game, the console has no ID card")
        return
    end
    local target = tonumber(args[1])
    if not target then
        warn(source, "Usage: /montrercarte <playerId> (or ALT+click a player > Show ID)")
        return
    end
    showCardTo(source, target)
end, false)

-- ---------------------------------------------------------------------------------------
-- Exports (phase 1 contract) - synchronous-safe, they never yield
-- ---------------------------------------------------------------------------------------

exports("get", function(playerId)
    local record = citizens[tonumber(playerId) or -1]
    if not record then return nil end
    return { id = record.id, firstName = record.name, lastName = "" }
end)

exports("fullName", function(playerId)
    local id = tonumber(playerId)
    local record = id and citizens[id]
    if record then return record.name end
    -- Open77.players.name throws for id <= 0 or a non-integer (console actors arrive
    -- as id 0), and that throw crosses the C boundary and kills this VM before the
    -- caller's pcall can catch it: only look up a real, positive, integer session id.
    if type(id) == "number" and id >= 1 and id % 1 == 0 then
        local name = Open77.players.name(id)
        if name then return name end
    end
    return "Unknown citizen"
end)

exports("isRegistered", function(playerId)
    return citizens[tonumber(playerId) or -1] ~= nil
end)

-- ---------------------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------------------

RegisterNetEvent("chat:ready", function()
    local playerId = source
    if type(playerId) ~= "number" or playerId < 1 then return end
    Open77.chat.addSuggestions(playerId, SUGGESTIONS)
end)

AddEventHandler("onResourceStart", function(name)
    if name ~= GetCurrentResourceName() then return end
    local ok, reason = Open77.chat.addSuggestions(-1, SUGGESTIONS)
    if not ok then log("chat suggestions refused: " .. tostring(reason)) end
    -- Players already in the world when the resource (re)starts never fire onPlayerReady again.
    for _, playerId in ipairs(Open77.players.all()) do
        local id = tonumber(playerId)
        if id then admit(id) end
    end
    log("civil registry online")
end)
