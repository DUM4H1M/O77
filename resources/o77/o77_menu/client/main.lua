-- The character menu: what the player looks up now and then, instead of having it on screen.
-- It shows the last snapshot rp_hud's server sent to this player and decides nothing.

local MENU = "character"
local state       -- the last rp_hud snapshot
local showing = false

RegisterNetEvent("rp_hud:state", function(value)
    if type(value) == "table" then state = value end
end)

local function kit(name, ...)
    local promise, reason = Open77.exports.call("open77_uikit", name, ...)
    if not promise then return nil, reason end
    return promise:await()
end

local function money(value, wallet)
    if type(value) ~= "number" then
        return wallet and wallet.state == "store_unavailable" and "unavailable" or "loading"
    end
    local digits = tostring(math.floor(math.abs(value) + 0.5))
    local grouped = digits:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
    return (value < 0 and "-" or "") .. grouped .. " €$"
end

local function jobText(s)
    if type(s.job) ~= "table" or not s.job.label then
        return s.jobState and s.jobState ~= "ok" and "unavailable" or "none"
    end
    local text = tostring(s.job.label)
    if s.job.gradeLabel then text = text .. ", " .. tostring(s.job.gradeLabel) end
    return text .. (s.job.onDuty and " (on duty)" or " (off duty)")
end

local function rows(s)
    local wallet = type(s.wallet) == "table" and s.wallet or nil
    return {
        { id = "cash", label = "Cash: " .. money(s.cash, wallet) },
        { id = "bank", label = "Bank account: " .. money(s.account, wallet) },
        { id = "job", label = "Job: " .. jobText(s) },
        { id = "id", label = "Player ID: " .. tostring(s.id or "?"), description = "Commands such as /pay ask for it." },
    }
end

local function show()
    if showing then return end
    showing = true
    CreateThread(function()
        local ok, err = pcall(function()
            Wait(100)   -- a command typed in the chat runs before the chat lets go of the keyboard
            if Open77.input.isCaptured() == true then return end   -- never over another screen
            TriggerServerEvent("rp_hud:request")
            Wait(300)
            if not state then
                Open77.hud.notify("Your character is still loading.", { replace = true })
                return
            end
            local made, reason = kit("context", {
                id = MENU,
                title = tostring(state.rpName or state.name or "Character"):sub(1, 90),
                options = rows(state),
            })
            local answer
            if made then answer, reason = kit("showContext", MENU, { timeoutMs = 60000 }) end
            if not answer then print("[o77_menu] not shown: " .. tostring(reason)) end
        end)
        if not ok then print("[o77_menu] failed: " .. tostring(err)) end
        showing = false
    end)
end

RegisterCommand("character", show, false, { help = "Your name, money and job" })

AddEventHandler("onClientResourceStart", function(name)
    if name ~= GetCurrentResourceName() then return end
    local ok, reason = RegisterKeyMapping("o77.character", "Character menu", "F3", show)
    if not ok then print("[o77_menu] no key: " .. tostring(reason)) end
end)
