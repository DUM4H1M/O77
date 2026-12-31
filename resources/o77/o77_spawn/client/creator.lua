-- Client half of server/creator.lua: reports a saved look and a closed wardrobe, and makes sure the
-- character creator never keeps a player it cannot listen to.

local CREATOR = "open77_creator"
local POLL_MS = 500
local STUCK_MS = 3000      -- the creator has this long to get the mouse
local TRIES = 3            -- openings before giving up; /creator starts again
local FREE_WAIT_MS = 30000 -- how long to wait for the other page to let go of the mouse

local open = false      -- the creator is on screen
local reopening = false -- this opening is a retry of ours
local attempt = 0

-- "creator", "other" or "nobody" holds the mouse; nil when this client cannot tell. The second
-- value names the holder.
local function mouse()
    if Open77.cursor and Open77.cursor.isCaptured then
        local ok, captured, owner = pcall(Open77.cursor.isCaptured)
        if not ok or type(captured) ~= "boolean" then return nil end
        if not captured then return "nobody", "nobody" end
        if type(owner) ~= "string" or owner == "" then return nil end
        return owner:find(CREATOR, 1, true) and "creator" or "other", owner
    end
    -- Older clients say only that something holds the input: enough to see that nothing does.
    local ok, captured = pcall(Open77.input.isCaptured)
    if ok and captured == false then return "nobody", "nobody" end
    return nil
end

local function retryWhenFree()
    local waited, free = 0, 0
    while waited < FREE_WAIT_MS do
        Wait(POLL_MS)
        waited = waited + POLL_MS
        if open then return end -- opened by somebody else meanwhile
        free = mouse() == "other" and 0 or free + 1
        if free >= 3 then
            reopening = true
            TriggerServerEvent("o77_spawn:creatorRetry")
            return
        end
    end
    TriggerServerEvent("o77_spawn:creatorGaveUp")
end

local function watch()
    local badSince, had = nil, false
    while open do
        Wait(POLL_MS)
        if not open then return end
        local who, holder = mouse()
        if who == "creator" then
            badSince, had = nil, true
        elseif who == nil or (who == "nobody" and had) then
            -- Cannot tell, or the player switched to another window: the creator gets the mouse
            -- back by itself then, and closing it would lose their edits.
            badSince = nil
        else
            badSince = badSince or GetGameTimer()
            if GetGameTimer() - badSince >= STUCK_MS then
                TriggerServerEvent("o77_spawn:creatorStuck", holder, attempt)
                -- The server closes it; "open" turns false when that arrives.
                for _ = 1, 20 do
                    if not open then break end
                    Wait(POLL_MS)
                end
                if open then return end
                if attempt >= TRIES then
                    TriggerServerEvent("o77_spawn:creatorGaveUp")
                else
                    retryWhenFree()
                end
                return
            end
        end
    end
end

AddEventHandler("open77_creator:visibility", function(visible)
    visible = visible == true
    if visible == open then return end
    open = visible
    if not open then return end
    attempt = reopening and attempt + 1 or 1
    reopening = false
    CreateThread(watch)
end)

-- The creator's answer to "Save". The server checks it before it believes it.
RegisterNetEvent("open77_creator:saved", function(ok)
    if ok == true then TriggerServerEvent("o77_spawn:looksSaved") end
end)

AddEventHandler("open77:wardrobe:visibility", function(visible)
    TriggerServerEvent("o77_spawn:wardrobe", visible == true)
end)
