-- Character creation, in this order: placed in the world, looks (open77_creator), clothes
-- (open77_wardrobe_ui), then "character ready". The role choice belongs after that point.
--
--   AddEventHandler("o77_spawn:characterReady", function(playerId, isNew) ... end)
--       Looks and clothes are done. Fires once per connection. isNew is true only when the player
--       has just finished creating the character, false when they come back with one.
--   exports.o77_spawn:characterStage(playerId)
--       "looks", "clothes", "ready", or nil while the player is still joining.
--
-- server.jsonc turns creation in the world on (open77_appearance_creation = "runtime").

local Config = SpawnConfig
local players = {}   -- [playerId] = { stage, info, clothesOpen, clothesTries }
local schemaReady = false

local function log(message, ...)
    print(("[o77_spawn] " .. message):format(...))
end

local function say(playerId, text)
    Open77.chat.send(playerId, { author = "NIGHT CITY", color = { 0, 229, 255 }, text = text })
end

local function setStage(playerId, state, stage, isNew)
    if players[playerId] ~= state or state.stage == stage then return end
    state.stage = stage
    log("player %d: character stage %s", playerId, stage)
    if stage == "ready" then TriggerEvent("o77_spawn:characterReady", playerId, isNew == true) end
end

-- ------------------------------------------------------------------ what the database knows

local function query(kind, sql, params)
    local ok, result = pcall(function() return Open77.database[kind].await(sql, params) end)
    if not ok then log("database: %s", tostring(result)) end
    return ok, result
end

CreateThread(function()
    schemaReady = query("query", [[
        CREATE TABLE IF NOT EXISTS o77_characters_created (
            user_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
            character_key VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (user_id, character_key)
        ) ENGINE=InnoDB
    ]], {})
end)

-- open77_creator writes this row before it confirms a look, so it proves the look was saved.
-- Closing the creator proves nothing: "Later" closes it too.
local function looksSaved(info)
    local ok, row = query("single",
        "SELECT 1 AS found FROM open77_creator_looks WHERE user_id = ? AND character_key = ? LIMIT 1",
        { info.userId, info.characterKey })
    return ok and row ~= nil and row ~= false
end

local function creationFinished(info)
    local ok, row = query("single",
        "SELECT 1 AS found FROM o77_characters_created WHERE user_id = ? AND character_key = ? LIMIT 1",
        { info.userId, info.characterKey })
    return ok and row ~= nil and row ~= false
end

-- ------------------------------------------------------------------ clothes

local function finishClothes(playerId, state)
    if players[playerId] ~= state or state.stage ~= "clothes" then return end
    query("query", "INSERT IGNORE INTO o77_characters_created (user_id, character_key) VALUES (?, ?)",
        { state.info.userId, state.info.characterKey })
    setStage(playerId, state, "ready", true)
end

-- The wardrobe refuses to open while the new body is still being dressed, so this asks again until
-- the client reports it open. A wardrobe that never opens must not hold the player back.
local function startClothes(playerId, state)
    if state.stage == "clothes" or state.stage == "ready" then return end
    setStage(playerId, state, "clothes")
    say(playerId, "Now choose your clothes. Close the wardrobe when you are done. F2 opens it again at any time.")
    for _ = 1, Config.wardrobeTries do
        Wait(Config.wardrobeRetryMs)
        if players[playerId] ~= state or state.stage ~= "clothes" or state.clothesOpen then return end
        TriggerClientEvent("open77:wardrobe_ui:open", playerId)
    end
    Wait(Config.wardrobeRetryMs)
    if players[playerId] ~= state or state.clothesOpen then return end
    log("player %d: the wardrobe did not open, going on without it", playerId)
    finishClothes(playerId, state)
end

RegisterNetEvent("o77_spawn:wardrobe", function(open)
    local playerId = tonumber(source)
    local state = players[playerId]
    if not state or state.stage ~= "clothes" then return end
    if open == true then
        state.clothesOpen = true
    elseif state.clothesOpen then
        CreateThread(function() finishClothes(playerId, state) end)
    end
end)

-- ------------------------------------------------------------------ looks

-- The client heard "saved". The database decides whether that is true.
RegisterNetEvent("o77_spawn:looksSaved", function()
    local playerId = tonumber(source)
    local state = players[playerId]
    if not state or state.stage ~= "looks" or state.checking then return end
    state.checking = true
    CreateThread(function()
        local saved = looksSaved(state.info)
        state.checking = false
        if saved then startClothes(playerId, state) end
    end)
end)

-- Called by main.lua once the player stands where they will play.
function CreatorPlayerPlaced(playerId)
    local state = {}
    players[playerId] = state
    -- A new character's creator opens a few seconds after this, once the player stands still.
    pcall(function() return exports.open77_creator:playerPlaced(playerId) end)
    CreateThread(function()
        for _ = 1, 120 do
            if players[playerId] ~= state then return end
            local ok, info = pcall(function() return exports.open77_appearance:character(playerId) end)
            if ok and type(info) == "table" and info.userId and schemaReady then
                state.info = { userId = info.userId, characterKey = info.characterKey or "default" }
                break
            end
            Wait(500)
        end
        if not state.info then
            return log("player %d: no character to read, creation is not followed", playerId)
        end
        if not looksSaved(state.info) then
            setStage(playerId, state, "looks")
        elseif creationFinished(state.info) then
            setStage(playerId, state, "ready", false)
        else
            startClothes(playerId, state)
        end
    end)
end

-- ------------------------------------------------------------------ the creator must never trap

-- open77_creator asks for the mouse once, when it opens, and does not check the answer. The game
-- refuses it while another page holds it, and the player is then frozen in a screen that ignores
-- every click. client/creator.lua notices that and asks here to close it, then to open it again.

local function closeCreator(playerId)
    -- The creator's own "your look was saved" message: it closes, unfreezes and saves nothing.
    TriggerClientEvent("open77_creator:saved", playerId, true)
end

RegisterNetEvent("o77_spawn:creatorStuck", function(holder, attempt)
    local playerId = tonumber(source)
    if not players[playerId] then return end
    log("player %d: the character creator has no mouse (held by %s), closing it (attempt %s)", playerId,
        tostring(holder):sub(1, 64):gsub("[^%w_%-%. ]", "?"), tostring(tonumber(attempt)))
    closeCreator(playerId)
end)

RegisterNetEvent("o77_spawn:creatorRetry", function()
    local playerId = tonumber(source)
    if players[playerId] then pcall(function() return exports.open77_creator:open(playerId) end) end
end)

RegisterNetEvent("o77_spawn:creatorGaveUp", function()
    local playerId = tonumber(source)
    if not players[playerId] then return end
    log("player %d: the character creator never got the mouse", playerId)
    say(playerId, "The character creator could not take your mouse, so it was closed. Type /creator to try again.")
end)

-- A second way out that does not depend on the client noticing anything.
RegisterCommand("closecreator", function(playerId)
    if playerId and playerId > 0 then closeCreator(playerId) end
end, false)

-- ------------------------------------------------------------------ lifecycle

exports("characterStage", function(playerId)
    local state = players[tonumber(playerId) or 0]
    return state and state.stage or nil
end)

AddEventHandler("onPlayerDisconnected", function(id)
    local playerId = tonumber(id)
    if playerId then players[playerId] = nil end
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
