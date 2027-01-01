-- The form on screen: name, date of birth and role for a new character, or the role alone.
-- One form at a time. The library (init.lua) opens the first kind, the server asks for the second.

local TEXT = Config.text
local ui
local form          -- the open form
local results = {}  -- [token] = { owner, values, reason } until the library reads it
local serial = 0

local INPUTS = { 'firstname', 'lastname', 'day', 'month', 'year' }
local DIGITS = { day = 2, month = 2, year = 4 } -- these take numbers only, this many

local function sound(name)
    local event = Config.sounds and Config.sounds[name]
    if type(event) == 'string' then pcall(Open77.sfx.play2d, event) end
end

-- Text inside markup: no tags, no data bindings.
local function esc(value)
    return (tostring(value or ''):gsub('[&<>"{}]', {
        ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['"'] = '&quot;', ['{'] = '(', ['}'] = ')',
    }))
end

local function cut(value, max)
    return type(value) == 'string' and utf8.len(value) and #value <= max and value or nil
end

-- "2 x Medkit", from the names the inventory shows.
local KIT_NAMES = {
    weapon_lexington = 'Lexington pistol', weapon_unity = 'Unity pistol', weapon_copperhead = 'Copperhead rifle',
    weapon_carnage = 'Carnage shotgun', weapon_katana = 'Katana', ammo_handgun = 'Handgun ammo',
    ammo_rifle = 'Rifle ammo', ammo_shotgun = 'Shotgun ammo', bandage = 'Bandage', medkit = 'Medkit',
    water = 'Water', soda = 'Soda', coffee = 'Coffee', bread = 'Bread', sandwich = 'Sandwich', noodles = 'Noodles',
}
local function kitText(role)
    local out = {}
    for _, row in ipairs(role.kit or {}) do
        local own = Config.items[row.item]
        local name = own and own.label or KIT_NAMES[row.item] or row.item
        out[#out + 1] = (row.count or 1) > 1 and ('%d x %s'):format(row.count, name) or name
    end
    return table.concat(out, ',  ')
end

-- The date in the three boxes: year, month, day, or nil and what is wrong with it.
local DAYS = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
local function dateIn(values)
    local d, m, y = tonumber(values.day), tonumber(values.month), tonumber(values.year)
    if not d or not m or not y or d < 1 or #values.year < 4 then return nil, TEXT.dateMissing end
    if m < 1 or m > 12 then return nil, TEXT.monthWrong end
    local last = DAYS[m]
    if m == 2 and y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) then last = 29 end
    if d > last then return nil, TEXT.dayWrong:format(TEXT.months[m], y, last) end
    return y, m, d
end

-- View -----------------------------------------------------------------------------------------

local function status(text)
    ui:text('#status', text or '')
end

-- Next to the current year: the date in words once it is complete, so day and month cannot be mixed up.
local function dateNote()
    local y, m, d = dateIn(form.values)
    local text = ''
    if y and y < Config.currentYear then
        text = TEXT.bornOn:format(d, TEXT.months[m], y, Config.currentYear - y)
    elseif form.yearMin and form.yearMax then
        text = TEXT.bornBetween:format(form.yearMin, form.yearMax)
    end
    ui:text('#born', text)
end

-- The panel under the cards: the role under the mouse, else the chosen one, else what to do.
local function detail()
    if not form then return end
    local index = form.hover or form.role
    local role = index and Config.roles[index]
    if form.shown == (index or 0) then
        ui:class('#chosen', 'on', index ~= nil and index == form.role)
        return
    end
    form.shown = index or 0
    for i = 1, #Config.roles do ui:class('#big' .. i, 'on', i == index) end
    ui:class('#about', 'on', role ~= nil)
    ui:class('#hint', 'on', role == nil)
    ui:class('#chosen', 'on', index ~= nil and index == form.role)
    if not role then return end
    ui:text('#about-name', role.name:upper())
    ui:style('#about-name', 'color', role.color)
    ui:text('#about-tag', role.tagline)
    ui:text('#about-text', role.text)
    ui:text('#about-kit', kitText(role))
end

local function choose(index)
    if not form or form.checking or not Config.roles[index] then return end
    if form.role then ui:class('#card' .. form.role, 'on', false) end
    form.role = index
    ui:class('#card' .. index, 'on', true)
    status('')
    sound('press')
    detail()
end

local function hide()
    if not ui then return end
    ui:blur()
    ui:hide()
    ui:rml('#identity', '') -- nothing typed stays behind
end

-- Ends the form. The library reads the result; a role choice made in the world goes to the server.
local function finish(values, reason)
    local f = form
    if not f then return end
    form = nil
    hide()
    if f.owner then
        local result = { owner = f.owner, values = values, reason = reason }
        results[f.token] = result
        SetTimeout(60000, function() if results[f.token] == result then results[f.token] = nil end end)
    elseif values then
        TriggerServerEvent('o77_roles:choose', values.role)
    elseif reason == 'cancelled' then
        TriggerServerEvent('o77_roles:later')
    end
end

local function cancel()
    if not form then return end
    sound('press')
    finish(nil, 'cancelled')
end

local function submit()
    local f = form
    if not f or f.checking or GetGameTimer() - f.openedAt < 300 then return end
    f.checking = true
    CreateThread(function()
        Wait(0) -- the last key typed reaches us first
        if form ~= f then return end
        local role = f.role and Config.roles[f.role]
        if not role then
            f.checking = false
            sound('hover')
            return status(TEXT.missing)
        end
        local values = { role = role.id }
        if not f.owner then
            sound('press')
            return finish(values)
        end
        local y, m, d = dateIn(f.values)
        if not y then
            f.checking = false
            sound('hover')
            return status(m)
        end
        values.firstname, values.lastname = f.values.firstname, f.values.lastname
        values.birthdate = ('%04d-%02d-%02d'):format(y, m, d)
        f.candidate, f.round = values, (f.round or 0) + 1
        status(TEXT.checking)
        local round = f.round
        SetTimeout(10000, function()
            if form == f and f.checking and f.round == round then
                f.checking, f.candidate = false, nil
                status(TEXT.tryAgain)
            end
        end)
    end)
end

-- Tab: the interface engine moves to the next box by itself, just before or after we hear of the key.
-- Moving again would skip a box, so we only step in when nothing moved.
local function tab(step)
    local f = form
    if not f or not f.owner or GetGameTimer() - (f.movedAt or -1000) < 150 then return end
    local from = f.input
    SetTimeout(150, function()
        if form ~= f or f.input ~= from then return end
        f.input = (from - 1 + step) % #INPUTS + 1
        ui:focusElement('#in' .. f.input)
    end)
end

local function focusLost()
    local f = form
    if not f then return end
    CreateThread(function()
        for _ = 1, 20 do
            Wait(300)
            if form ~= f then return end
            if ui:hasFocus() == true or ui:focus({ keyboard = true, cursor = true }) then return end
        end
        if form == f then finish(nil, 'focus_lost') end
    end)
end

local function create()
    if ui then return true end
    if type(Open77.ui) ~= 'table' or type(Open77.ui.create) ~= 'function' then return false, 'nativeui_unavailable' end
    local doc, why = Open77.ui.create({ document = 'ui/form.rml', layer = 'menu', zIndex = 150, visible = false })
    if not doc then return false, tostring(why) end
    ui = doc

    local cards, pictures = {}, {}
    for i, role in ipairs(Config.roles) do
        cards[i] = ('<div class="card" id="card%d" style="border-color: %s55;"><img class="card-img" src="/ui/roles/%s.png"/>'
            .. '<div class="card-bar" style="background-color: %s;"></div><div class="card-name">%s</div></div>')
            :format(i, role.color, role.id, role.color, esc(role.name:upper()))
        pictures[i] = ('<img class="big" id="big%d" src="/ui/roles/%s.png"/>'):format(i, role.id)
    end
    ui:rml('#cards', table.concat(cards))
    ui:rml('#picture', table.concat(pictures))
    ui:text('#role-label', TEXT.role:upper())
    ui:text('#role-note', TEXT.permanent)
    ui:text('#hint', TEXT.hover)
    ui:text('#now', TEXT.now:format(Config.currentYear))
    ui:text('#kit-label', TEXT.startsWith:upper())
    ui:text('#chosen', TEXT.chosen:upper())

    ui:on('mouseover', '.card', function(e)
        local index = tonumber(tostring(e.id or ''):match('^card(%d+)$'))
        if not form or not index or form.hover == index then return end
        form.hover = index
        sound('hover')
        detail()
    end)
    ui:on('mouseout', '#cards', function()
        if not form then return end
        form.hover = nil
        detail()
    end)
    ui:on('click', '.card', function(e)
        local index = tonumber(tostring(e.id or ''):match('^card(%d+)$'))
        if index then choose(index) end
    end)
    ui:on('change', 'input', function(e)
        local index = tonumber(tostring(e.id or ''):match('^in(%d)$'))
        if form and form.owner and index and INPUTS[index] and e.value ~= nil then
            local name, value = INPUTS[index], tostring(e.value):sub(1, 128)
            if DIGITS[name] then
                local clean = value:gsub('%D', ''):sub(1, DIGITS[name])
                if clean ~= value then ui:value('#in' .. index, clean) end
                value = clean
            end
            form.values[name] = value
            if DIGITS[name] then dateNote() end
        end
    end)
    ui:on('focus', 'input', function(e)
        local index = tonumber(tostring(e.id or ''):match('^in(%d)$'))
        if form and index and form.input ~= index then form.input, form.movedAt = index, GetGameTimer() end
    end)
    ui:on('click', '#submit', function() submit() end)
    ui:on('click', '#cancel', function() cancel() end)
    ui:on('keydown', function(e)
        if not form then return end
        local key = tostring(e.key or '')
        if key == 'escape' then cancel()
        elseif key == 'enter' or key == 'numpadenter' then submit()
        elseif key == 'tab' then tab(e.shift_key and -1 or 1) end
    end)
    ui:onEvent('focus', function(name, info)
        if name == 'blur' and type(info) == 'table' and info.reason == 'taken' then focusLost() end
    end)
    ui:onEvent('error', function(name, info)
        print(('[o77_roles] form %s: %s'):format(tostring(name), tostring(info and info.message)))
    end)
    return true
end

-- options.owner = the resource that asked (nil: the server asked for the role alone).
local function open(options)
    if form then return nil, 'busy' end
    local ok, why = create()
    if not ok then return nil, why end
    serial = serial + 1
    local f = {
        token = serial, owner = options.owner, openedAt = GetGameTimer(), input = 1,
        yearMin = options.yearMin, yearMax = options.yearMax,
        values = { firstname = '', lastname = '', day = '', month = '', year = '' },
    }
    form = f
    for i = 1, #Config.roles do ui:class('#card' .. i, 'on', false) end
    ui:text('#title', (cut(options.title, 128) or TEXT.pickTitle):upper())
    ui:text('#subtitle', cut(options.message, 256) or '')
    ui:text('#submit', (cut(options.submitLabel, 64) or TEXT.pickSubmit):upper())
    ui:text('#cancel', (cut(options.cancelLabel, 64) or TEXT.pickCancel):upper())
    status('')
    local markup = {}
    if f.owner then
        local nameMax = math.tointeger(tonumber(options.nameMax)) or 24
        for i = 1, 2 do
            markup[i] = ('<div class="field"><div class="label">%s</div><input type="text" id="in%d" maxlength="%d" value=""/></div>')
                :format(esc((cut(options[INPUTS[i]], 64) or INPUTS[i]):upper()), i, nameMax)
        end
        local boxes = {}
        for i = 3, 5 do
            local name = INPUTS[i]
            boxes[#boxes + 1] = ('<div class="part %s"><input type="text" id="in%d" maxlength="%d" value=""/><div class="note">%s</div></div>')
                :format(name, i, DIGITS[name], esc(TEXT[name]:upper()))
        end
        markup[3] = ('<div class="field"><div class="label">%s</div><div class="date">%s</div></div>')
            :format(esc((cut(options.birthdate, 64) or 'Date of birth'):upper()), table.concat(boxes, '<div class="slash">/</div>'))
    end
    ui:rml('#identity', table.concat(markup))
    ui:class('#identity', 'on', f.owner ~= nil)
    ui:class('#dates', 'on', f.owner ~= nil)
    if f.owner then dateNote() end
    detail()
    ui:show()
    local focused, refused = ui:focus({ keyboard = true, cursor = true })
    if not focused then
        form = nil
        hide()
        return nil, tostring(refused or 'focus_unavailable')
    end
    if f.owner then ui:focusElement('#in1') end
    return f.token
end

-- Library (init.lua) --------------------------------------------------------------------------------

local function owned(token)
    return form and form.token == token and form.owner ~= nil and form.owner == GetInvokingResource()
end

exports('Open', function(options)
    local owner = GetInvokingResource()
    if not owner then return nil, 'no_caller' end
    local copy = {}
    for key, value in pairs(type(options) == 'table' and options or {}) do copy[key] = value end
    copy.owner = owner
    return open(copy)
end)

exports('Poll', function(token)
    local result = results[token]
    if result and result.owner == GetInvokingResource() then
        results[token] = nil
        return 'done', result.values, result.reason
    end
    if not owned(token) then return nil end
    if form.checking and form.candidate then return 'check', form.candidate, form.round end
    return 'pending'
end)

exports('Resolve', function(token, round, accepted, message)
    if not owned(token) or not form.checking or form.round ~= round then return false end
    if accepted == true then
        sound('press')
        finish(form.candidate)
    else
        form.checking, form.candidate = false, nil
        sound('hover')
        status(cut(message, 512) or TEXT.tryAgain)
    end
    return true
end)

exports('Close', function(token)
    if not owned(token) then return false end
    finish(nil, 'closed')
    results[token] = nil
    return true
end)

-- Events --------------------------------------------------------------------------------------------

RegisterNetEvent('o77_roles:ask', function()
    local token, why = open({ message = TEXT.pickHint })
    if not token and why ~= 'busy' then print('[o77_roles] role choice not shown: ' .. tostring(why)) end
end)

-- Back to the character selection, or the character is gone: a role choice no longer makes sense.
RegisterNetEvent('opx:playerUnloaded', function()
    if form and not form.owner then finish(nil, 'closed') end
end)

AddEventHandler('open77:pauseKey', cancel)

AddEventHandler('onClientResourceStop', function(name)
    if form and form.owner == name then finish(nil, 'owner_stopped') end
end)
