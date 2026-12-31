-- rp_identity: client side. Changed for O77, see UPSTREAM.md: there is no registration form.
--
-- Two jobs, neither of them authoritative:
--   1. the ALT+click "Show ID" action on another player (open77_contextmenu), which only
--      asks the server to show the card - range and identity are checked there;
--   2. the name over every remote body (Open77.nameplates.set) from the server's directory.

local RESOURCE = "rp_identity"
local REAPPLY_EVERY_MS = 15000 -- overrides are re-applied for bodies that streamed in late

-- playerId (string) -> label, as the server last told us.
local labels = {}

-- ---------------------------------------------------------------------------------------
-- Nameplates
-- ---------------------------------------------------------------------------------------

local function applyPlate(playerId, label)
    local id = tonumber(playerId)
    if not id then return end
    if id == Open77.players.localId() then return end -- our own body has no remote plate
    if label then
        Open77.nameplates.set(id, { label = label })
    else
        Open77.nameplates.remove(id)
    end
end

RegisterNetEvent("rp_identity:nameplate", function(playerId, label)
    local key = tostring(playerId)
    if type(label) == "string" and label ~= "" then
        labels[key] = label
        applyPlate(playerId, label)
    else
        labels[key] = nil
        applyPlate(playerId, false)
    end
end)

RegisterNetEvent("rp_identity:directory", function(directory)
    if type(directory) ~= "table" then return end
    for key in pairs(labels) do
        if directory[key] == nil then applyPlate(key, false) end
    end
    labels = {}
    for key, label in pairs(directory) do
        if type(label) == "string" and label ~= "" then
            labels[key] = label
            applyPlate(key, label)
        end
    end
end)

CreateThread(function()
    while true do
        Wait(REAPPLY_EVERY_MS)
        for key, label in pairs(labels) do
            applyPlate(key, label)
        end
    end
end)

-- ---------------------------------------------------------------------------------------
-- ALT+click > Show ID on another player
-- ---------------------------------------------------------------------------------------

-- canInteract: a remote player only. UX filter, not an authorization; the server rechecks.
exports("rp_identity_can_show_id", function(ctx)
    local target = ctx and ctx.target
    return (target ~= nil and target.playerId ~= nil and target.isLocalPlayer ~= true) == true
end)

-- onSelect: ask the server; it validates range, identity and registration.
exports("rp_identity_show_id", function(ctx)
    local target = ctx and ctx.target
    if not target or target.playerId == nil or target.isLocalPlayer then return false end
    TriggerServerEvent("rp_identity:showTo", target.playerId)
    return true
end)

local function registerContextAction()
    CreateThread(function()
        local promise, reason = Open77.exports.call("open77_contextmenu", "register", {
            id = "rp_identity_show_id",
            label = "Show ID",
            description = "Show your Night City ID card to this person.",
            group = "Citizen",
            icon = "person",
            types = { "player" },
            networked = true,
            distance = 5.0,
            order = 20,
            canInteract = "rp_identity_can_show_id",
            onSelect = "rp_identity_show_id",
        })
        if not promise then
            print(("[%s] context menu unavailable: %s"):format(RESOURCE, tostring(reason)))
            return
        end
        local token, err = promise:await()
        if not token then
            print(("[%s] context action refused: %s"):format(RESOURCE, tostring(err)))
        end
    end)
end

-- ---------------------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------------------

AddEventHandler("onClientResourceStart", function(name)
    if name == GetCurrentResourceName() then
        TriggerServerEvent("rp_identity:clientReady")
        registerContextAction()
    elseif name == "open77_contextmenu" then
        registerContextAction() -- the menu restarted alone: registrations were dropped
    end
end)
