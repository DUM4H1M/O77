-- The inventory screen. It shows what opx_inventory sends (the same events its own menu uses) and sends the
-- same requests back, so the server checks everything exactly as before. The `ground` request is ours
-- (opx/patches.json). opx_inventory opens this screen with its key through the export Toggle.

local TEXT = Config.text
local ui
local open = false
local wantedAt           -- time of a request to open that has no answer yet
local closeKey           -- the key that opened the screen closes it too
local closedAt = -1000
local view               -- the pockets as last sent: { weightG, capacityG, slots, used, rows }
local items, usables, building = {}, {}, nil -- what each item is (opx_inventory:items)
local category = 'all'
local shown = {}         -- the rows of the grid, in order
local selected           -- key of the selected row
local details            -- { key, facts } after Inspect
local ask                -- the open question: { kind, key?, max?, value?, people?, run }
local drag               -- { key, x, y, moving, out }
local accounts
local nearby             -- { id, item, count } on the ground

-- Small line drawings on a 24 x 24 grid.
local ICONS = {
    grid = 'M4 4 H10 V10 H4 Z M14 4 H20 V10 H14 Z M4 14 H10 V20 H4 Z M14 14 H20 V20 H14 Z',
    gun = 'M2.5 7 H21.5 V11.5 H13.5 V14.5 H10 L8.5 19 H4 L6 11.5 H2.5 Z M10 11.5 V14.5',
    ammo = 'M5 20 V9 L7 4.5 L9 9 V20 Z M10.5 20 V9 L12.5 4.5 L14.5 9 V20 Z M16 20 V9 L18 4.5 L20 9 V20 Z M5 16.5 H9 M10.5 16.5 H14.5 M16 16.5 H20',
    blade = 'M20.5 3.5 L10 14 M20.5 3.5 L18.5 8 L11.5 15.5 M7.5 11.5 L12.5 16.5 M9.5 14.5 L4 20',
    cup = 'M6 8 H18 L16.5 21 H7.5 Z M5 8 H19 M13 8 L15 2.5 H18 M6.8 13 H17.2',
    food = 'M3.5 11 H20.5 C20.5 16 17.5 19.5 14.5 20.5 H9.5 C6.5 19.5 3.5 16 3.5 11 Z M8 8 V4 M12 8 V3 M16 8 V4',
    medical = 'M3.5 7.5 H20.5 V20 H3.5 Z M8.5 7.5 V4 H15.5 V7.5 M12 10.5 V17 M8.8 13.8 H15.2',
    deck = 'M3 6 H21 V18 H3 Z M6 9 H14 V15 H6 Z M17 9 H18.5 M17 12 H18.5 M17 15 H18.5 M7 18 V20.5 M12 18 V20.5 M17 18 V20.5',
    chip = 'M12 3 C7 3 4.5 6.5 4.5 10.5 C4.5 13.5 6 15 7.5 16.5 V21 H14 V18 H17 V14 H19.5 L17.5 10 C17.5 6 16 3 12 3 Z M8.5 10.5 H11 L12.5 8 M11 10.5 L13 13',
    shirt = 'M8.5 3.5 L3 6.5 L4.5 11.5 L7 10.5 V20.5 H17 V10.5 L19.5 11.5 L21 6.5 L15.5 3.5 C14.5 6 9.5 6 8.5 3.5 Z',
    box = 'M4 8 L12 4 L20 8 V16 L12 20 L4 16 Z M4 8 L12 12 L20 8 M12 12 V20',
    card = 'M3 5.5 H21 V18.5 H3 Z M6 9 H11 V14.5 H6 Z M14 9.5 H18 M14 12 H18 M14 14.5 H16.5',
    tool = 'M4 9 H20 V19.5 H4 Z M9 9 V5.5 H15 V9 M4 13.5 H20 M12 12 V15',
    camera = 'M3 8 H8 L9.5 5 H14.5 L16 8 H21 V19 H3 Z M15.5 13.3 A3.5 3.5 0 1 1 8.5 13.3 A3.5 3.5 0 1 1 15.5 13.3 Z',
}

local function sound(name)
    local event = Config.sounds and Config.sounds[name]
    if type(event) == 'string' then pcall(Open77.sfx.play2d, event) end
end

local function core(name, ...)
    local ok, a = pcall(Open77.exports.callSync, 'opx_core', name, ...)
    return ok and a or nil
end

local function notify(text, kind) core('Notify', text, kind or 'info', 3500) end

-- Text inside markup: no tags, no data bindings.
local function esc(value)
    return (tostring(value == nil and '' or value):gsub('[&<>"{}]', {
        ['&'] = '&amp;', ['<'] = '&lt;', ['>'] = '&gt;', ['"'] = '&quot;', ['{'] = '(', ['}'] = ')',
    }))
end

local function send(action, data) TriggerServerEvent('opx_inventory:action', action, data) end

-- Items -----------------------------------------------------------------------------------------

local language
local function pick(text) -- a string, or { en = ..., fr = ... }
    if type(text) ~= 'table' then return text end
    language = language or core('GetLocale') or 'en'
    return text[language] or text.en or select(2, next(text))
end

local function label(item)
    local def = items[item]
    return def and pick(def.label) or tostring(item)
end

local function amountOf(item, count)
    return (count or 1) > 1 and ('%d x %s'):format(count, label(item)) or label(item)
end

local function categoryOf(item)
    local def = items[item] or {}
    return Config.categoryOf(item, { weapon = def.weapon == true, usable = def.usable == true or usables[item] == true })
end

local function categoryRow(id)
    for index, row in ipairs(Config.categories) do if row.id == id then return row, index end end
    return Config.categories[#Config.categories], #Config.categories
end

local function icon(name, big)
    return ('<div class="ic%s"><path view-box="0 0 24 24" d="%s"/></div>'):format(big and ' big' or '', ICONS[name] or ICONS.box)
end

local function iconOf(item) return Config.icons[item] or categoryRow(categoryOf(item)).icon end

local function weight(grams)
    grams = tonumber(grams) or 0
    return grams < 1000 and ('%d g'):format(math.floor(grams + 0.5)) or ('%.1f kg'):format(grams / 1000)
end

local function keyOf(row) return row.instance or ('stack:' .. tostring(row.item)) end

local function rowOf(key)
    for _, row in ipairs(key and view and view.rows or {}) do
        if keyOf(row) == key then return row end
    end
    return nil
end

local function isWeapon(row) return row.instance ~= nil and items[row.item] ~= nil and items[row.item].weapon == true end
local function isEquipped(row) return type(row.info) == 'table' and row.info.equipped ~= nil end

local function money(amount) return core('FormatMoney', amount) or tostring(amount) end
local function cash()
    if not accounts then
        local data = core('GetPlayerData')
        accounts = type(data) == 'table' and type(data.accounts) == 'table' and data.accounts or nil
    end
    return math.max(0, math.floor(tonumber(accounts and accounts.money) or 0))
end

-- Left side: tabs and items ------------------------------------------------------------------------

local function sorted()
    local out = {}
    for _, row in ipairs(view and view.rows or {}) do
        local id = categoryOf(row.item)
        if category == 'all' or id == category then
            local _, order = categoryRow(id)
            out[#out + 1] = { row = row, order = order, name = label(row.item):lower(), key = keyOf(row) }
        end
    end
    table.sort(out, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.name ~= b.name then return a.name < b.name end
        return a.key < b.key
    end)
    for i, entry in ipairs(out) do out[i] = entry.row end
    return out
end

local function drawTabs()
    local counts = { all = 0 }
    for _, row in ipairs(view.rows) do
        local id = categoryOf(row.item)
        counts[id], counts.all = (counts[id] or 0) + 1, counts.all + 1
    end
    local out = {}
    for i, tab in ipairs(Config.categories) do
        out[i] = ('<div class="tab%s" id="tab%d">%s<div class="tab-name">%s</div><div class="tab-count">%d</div></div>')
            :format(tab.id == category and ' on' or '', i, icon(tab.icon), esc(tab.label), counts[tab.id] or 0)
    end
    ui:rml('#tabs', table.concat(out))
end

local function drawGrid()
    shown = sorted()
    local out = {}
    for i, row in ipairs(shown) do
        local equipped = isEquipped(row)
        out[i] = ('<div class="tile%s%s" id="tile%d">%s%s%s<div class="tile-name">%s</div></div>'):format(
            keyOf(row) == selected and ' on' or '', equipped and ' worn' or '', i, icon(iconOf(row.item), true),
            row.count > 1 and ('<div class="tile-count">x%d</div>'):format(row.count) or '',
            equipped and ('<div class="tile-worn">%s</div>'):format(esc(TEXT.equipped:upper())) or '',
            esc(label(row.item)))
    end
    ui:rml('#grid', table.concat(out))
    ui:class('#empty', 'on', #shown == 0)
    ui:text('#empty', categoryRow(category).empty)
end

local function drawLoad()
    local capacity = math.max(1, tonumber(view.capacityG) or 1)
    local share = math.min(1, (tonumber(view.weightG) or 0) / capacity)
    ui:text('#weight', TEXT.carried:format(weight(view.weightG), weight(view.capacityG)))
    ui:text('#slots', TEXT.slots:format(view.used or 0, view.slots or 0))
    ui:style('#fill', 'width', ('%d%%'):format(math.floor(share * 100 + 0.5)))
    ui:class('#bar', 'full', share >= 0.95)
end

local function drawCash() ui:text('#cash', money(cash())) end

-- Right side: the selected item ----------------------------------------------------------------------

local ACTIONS -- [id] = function(row)

local function actionsOf(row)
    local def = items[row.item] or {}
    local out = {}
    if def.usable or usables[row.item] then out[#out + 1] = 'use' end
    if isWeapon(row) then out[#out + 1] = isEquipped(row) and 'unequip' or 'equip' end
    out[#out + 1] = 'give'
    if def.showable then out[#out + 1] = 'show' end
    out[#out + 1] = 'inspect'
    out[#out + 1] = 'ground'
    out[#out + 1] = 'drop'
    return out
end

local function fact(name, value)
    return ('<div class="fact"><div class="fact-name">%s</div><div>%s</div></div>'):format(esc(name), esc(value))
end

local function drawSide()
    local row = rowOf(selected)
    ui:class('#ask', 'on', ask ~= nil)
    ui:class('#item', 'on', ask == nil and row ~= nil)
    ui:class('#pick', 'on', ask == nil and row == nil)
    if ask or not row then return end
    local def = items[row.item] or {}
    local tag = categoryRow(categoryOf(row.item)).label
    if isEquipped(row) then tag = ('%s / %s'):format(tag, TEXT.equipped) end
    ui:rml('#item-icon', icon(iconOf(row.item), true))
    ui:text('#item-name', label(row.item))
    ui:text('#item-tag', tag:upper())
    ui:text('#item-text', pick(def.description) or '')
    local facts = {}
    if row.count > 1 then facts[1] = fact(TEXT.quantity, row.count) end
    facts[#facts + 1] = fact(TEXT.weight, weight((def.weightG or 0) * row.count))
    if row.info and row.info.serial then facts[#facts + 1] = fact(TEXT.meta.serial, row.info.serial) end
    if row.info and row.info.ammo and isWeapon(row) then facts[#facts + 1] = fact(TEXT.meta.ammo, TEXT.rounds:format(row.info.ammo)) end
    if details and details.key == selected then facts[#facts + 1] = details.facts end
    ui:rml('#item-facts', table.concat(facts))
    local out = {}
    for i, id in ipairs(actionsOf(row)) do
        out[i] = ('<div class="act%s" id="act-%s">%s</div>'):format(id == 'drop' and ' danger' or '', id, esc(TEXT[id]))
    end
    ui:rml('#actions', table.concat(out))
end

local function select(key)
    for i, row in ipairs(shown) do
        local k = keyOf(row)
        if k == selected or k == key then ui:class('#tile' .. i, 'on', k == key) end
    end
    if selected ~= key then details = nil end
    selected = key
    drawSide()
end

local function draw()
    if not open then return end
    if selected and not rowOf(selected) then selected, details = nil, nil end
    drawTabs()
    drawGrid()
    drawLoad()
    drawCash()
    drawSide()
end

-- Questions (in the right side) -----------------------------------------------------------------------

local function endAsk()
    if not ask then return end
    ask = nil
    ui:rml('#ask-body', '')
    drawSide()
end

local function showAsk(question, title, body, hasOk)
    ask = question
    ui:text('#ask-title', title)
    ui:text('#ask-error', '')
    ui:rml('#ask-body', body)
    ui:rml('#ask-foot', (hasOk and ('<div id="ask-ok">%s</div>'):format(esc(TEXT.ok)) or '')
        .. ('<div id="ask-cancel">%s</div>'):format(esc(TEXT.cancel)))
    drawSide()
end

local function setValue(n)
    if not ask or ask.kind ~= 'amount' then return end
    ask.value = tostring(math.max(1, math.min(ask.max, n)))
    ui:value('#amount', ask.value)
end

-- run(n). Asks nothing when there is only one.
local function askAmount(key, title, max, value, run)
    if max <= 1 then return run(1) end
    local steps = {}
    for _, step in ipairs({ -10, -1, 1, 10 }) do
        steps[#steps + 1] = ('<div class="small" id="step%d">%s%d</div>'):format(step, step > 0 and '+' or '', step)
    end
    showAsk({ kind = 'amount', key = key, max = max, value = tostring(value), run = run }, title,
        ('<input type="text" id="amount" maxlength="9" value="%d"/><div class="steps">%s<div class="small" id="stepall">%s</div></div>')
            :format(value, table.concat(steps), esc(TEXT.all)), true)
    ui:focusElement('#amount')
end

local function askConfirm(key, title, run)
    showAsk({ kind = 'confirm', key = key, run = run }, title, '', true)
end

-- The people close enough, from the server. run(playerId)
local serial = 1000000000 -- opx_inventory counts its own questions from 1
local function askPerson(key, title, run)
    serial = serial + 1
    local question = { kind = 'people', key = key, token = serial, run = run }
    showAsk(question, title, ('<div class="note">%s</div>'):format(esc(TEXT.searching)), false)
    TriggerServerEvent('opx_inventory:nearby', serial)
    SetTimeout(5000, function()
        if ask == question and not question.people then ui:rml('#ask-body', ('<div class="note">%s</div>'):format(esc(TEXT.nobody))) end
    end)
end

RegisterNetEvent('opx_inventory:nearby', function(token, list)
    if not open or not ask or ask.kind ~= 'people' or ask.token ~= token then return end
    ask.people = {}
    local out = {}
    for _, person in ipairs(type(list) == 'table' and list or {}) do
        local id = math.tointeger(tonumber(person.id))
        if id then
            ask.people[id] = true
            out[#out + 1] = ('<div class="choice" id="person%d">%s, %.1f m</div>')
                :format(id, esc(TEXT.person:format(id)), (tonumber(person.dm) or 0) / 10)
        end
    end
    ui:rml('#ask-body', #out > 0 and table.concat(out) or ('<div class="note">%s</div>'):format(esc(TEXT.nobody)))
end)

local function answerAsk()
    local question = ask
    if not question or question.kind == 'people' then return end
    local n
    if question.kind == 'amount' then
        n = math.tointeger(tonumber(question.value))
        if not n or n < 1 or n > question.max then
            return ui:text('#ask-error', TEXT.badAmount:format(question.max))
        end
    end
    sound('press')
    endAsk()
    question.run(n)
end

-- What can be done with an item ------------------------------------------------------------------------

local function request(row, count, target)
    return { item = row.item, count = count, instance = row.instance, target = target }
end

-- Asks how many of the row, then run(n).
local function askRow(row, title, value, run)
    return askAmount(keyOf(row), title, row.instance and 1 or row.count, value or 1, run)
end

ACTIONS = {
    use = function(row) send('use', request(row, 1)) end,
    equip = function(row) send('equip', request(row)) end,
    unequip = function(row) send('unequip', request(row)) end,
    give = function(row)
        askPerson(keyOf(row), TEXT.who, function(target)
            askRow(row, TEXT.howMany, 1, function(n) send('give', request(row, n, target)) end)
        end)
    end,
    show = function(row)
        askPerson(keyOf(row), TEXT.who, function(target) send('show', request(row, nil, target)) end)
    end,
    inspect = function(row)
        if not row.instance then
            details = { key = keyOf(row), facts = ('<div class="fact"><div class="fact-name">%s</div></div>'):format(esc(TEXT.noDetails)) }
            return drawSide()
        end
        serial = serial + 1
        details = { key = keyOf(row), token = serial, facts = '' }
        TriggerServerEvent('opx_inventory:inspect', serial, row.instance)
    end,
    ground = function(row)
        askRow(row, TEXT.howMany, row.count, function(n) send('ground', request(row, n)) end)
    end,
    drop = function(row)
        askRow(row, TEXT.howMany, 1, function(n)
            askConfirm(keyOf(row), TEXT.destroy:format(amountOf(row.item, n)), function() send('drop', request(row, n)) end)
        end)
    end,
}

RegisterNetEvent('opx_inventory:inspect', function(token, _, item, meta)
    if not open or not details or details.token ~= token then return end
    local keys = {}
    for key, value in pairs(type(meta) == 'table' and meta or {}) do
        local kind = type(value)
        -- The serial number and the magazine are always shown.
        if type(key) == 'string' and key ~= 'serial' and key ~= 'ammo' and (kind == 'string' or kind == 'number') then keys[#keys + 1] = key end
    end
    table.sort(keys)
    local out = {}
    for i, key in ipairs(keys) do out[i] = fact(TEXT.meta[key] or key, tostring(meta[key]):sub(1, 60)) end
    if #out == 0 then out[1] = ('<div class="fact"><div class="fact-name">%s</div></div>'):format(esc(TEXT.noDetails)) end
    details.facts = table.concat(out)
    drawSide()
end)

local function giveCash()
    local max = math.min(cash(), 1000000)
    if max < 1 then return notify(TEXT.noCash, 'error') end
    askPerson(nil, TEXT.who, function(target)
        askAmount(nil, TEXT.howMuch:format(money(cash())), math.min(cash(), 1000000), 1, function(n)
            send('givecash', { target = target, amount = n })
        end)
    end)
end

-- Dragging ------------------------------------------------------------------------------------------------

local function dragClass(name, on) ui:class('#screen', name, on) end

local function endDrag()
    if not drag then return end
    if drag.moving then
        ui:class('#ghost', 'on', false)
        if #shown > 0 then ui:class('.tile', 'held', false) end
        dragClass('out', false)
    end
    drag = nil
end

local function isOutside(x, y)
    local r = ui:rect('#panel')
    if type(r) ~= 'table' or (tonumber(r.width) or 0) <= 0 then return false end
    return x < r.x or y < r.y or x > r.x + r.width or y > r.y + r.height
end

local function dragMove(x, y)
    if not drag then return end
    if not drag.moving then
        if math.abs(x - drag.x) + math.abs(y - drag.y) < 10 then return end
        local row = rowOf(drag.key)
        if not row then return endDrag() end
        drag.moving = true
        ui:rml('#ghost', icon(iconOf(row.item), true))
        ui:class('#ghost', 'on', true)
        for i, other in ipairs(shown) do
            if keyOf(other) == drag.key then ui:class('#tile' .. i, 'held', true) end
        end
    end
    ui:style('#ghost', { left = ('%dpx'):format(math.floor(x) + 8), top = ('%dpx'):format(math.floor(y) + 8) })
    local out = isOutside(x, y)
    if out ~= drag.out then
        drag.out = out
        dragClass('out', out)
    end
end

local function dragEnd(x, y)
    local d = drag
    if not d then return end
    endDrag()
    if not d.moving or not x or not isOutside(x, y) then return end
    local row = rowOf(d.key)
    if not row then return end
    select(d.key)
    sound('press')
    ACTIONS.ground(row)
end

-- The screen ------------------------------------------------------------------------------------------------

local function hide()
    if not open then return end
    endDrag()
    open, ask, selected, details, closedAt = false, nil, nil, nil, GetGameTimer()
    ui:unwatch('#panel')
    ui:blur()
    ui:hide()
    TriggerServerEvent('opx_inventory:close')
end

local escapedAt = -1000
local function onKey(e)
    if not open then return end
    local key = tostring(e.key or '')
    if key == 'escape' then
        -- One press can arrive twice: as a key and as open77:pauseKey.
        if GetGameTimer() - escapedAt < 200 then return end
        escapedAt = GetGameTimer()
        if ask then endAsk() else hide() end
    elseif key == 'enter' or key == 'numpadenter' then
        answerAsk()
    elseif closeKey and key == closeKey and not ask then
        hide()
    end
end

local function create()
    if ui then return true end
    if type(Open77.ui) ~= 'table' or type(Open77.ui.create) ~= 'function' then return false end
    local doc, why = Open77.ui.create({ document = 'ui/inventory.rml', layer = 'menu', zIndex = 80, visible = false })
    if not doc then
        print('[o77_inventory] screen not available: ' .. tostring(why))
        return false
    end
    ui = doc
    ui:text('#title', TEXT.title:upper())
    ui:text('#pick', TEXT.pick)
    ui:text('#outside', TEXT.outside:upper())
    ui:text('#hints', TEXT.hints)
    ui:text('#cash-label', TEXT.cash:upper())
    ui:text('#give-cash', TEXT.giveCash)

    local function index(e, pattern) return math.tointeger(tonumber(tostring(e.id or ''):match(pattern))) end
    local function button(id, fn)
        ui:on('click', id, function(e) if open then fn(e) end end)
    end

    button('.tab', function(e)
        local tab = Config.categories[index(e, '^tab(%d+)$')]
        if not tab then return end
        sound('press')
        ask, category = nil, tab.id
        if selected then
            local row = rowOf(selected)
            if row and category ~= 'all' and categoryOf(row.item) ~= category then selected, details = nil, nil end
        end
        draw()
        if #shown > 0 then ui:scrollTo('#tile1', true) end
    end)
    button('.tile', function(e)
        local row = shown[index(e, '^tile(%d+)$')]
        if not row then return end
        if ask then endAsk() end
        if keyOf(row) ~= selected then sound('press') end
        select(keyOf(row))
    end)
    ui:on('dblclick', '.tile', function(e)
        local row = open and shown[index(e, '^tile(%d+)$')]
        if not row then return end
        endDrag()
        if not isWeapon(row) then return notify(TEXT.notEquip, 'info') end
        ACTIONS[isEquipped(row) and 'unequip' or 'equip'](row)
    end)
    button('.act', function(e)
        local row, run = rowOf(selected), ACTIONS[tostring(e.id or ''):match('^act%-(%a+)$')]
        if not row or not run then return end
        sound('press')
        run(row)
    end)
    button('.choice', function(e)
        local question, id = ask, index(e, '^person(%d+)$')
        if not question or question.kind ~= 'people' or not id or not question.people or not question.people[id] then return end
        sound('press')
        endAsk()
        question.run(id)
    end)
    button('.small', function(e)
        local id = tostring(e.id or '')
        if id == 'give-cash' then return giveCash() end
        if not ask or ask.kind ~= 'amount' then return end
        if id == 'stepall' then return setValue(ask.max) end
        local step = math.tointeger(tonumber(id:match('^step(%-?%d+)$')))
        if step then setValue((math.tointeger(tonumber(ask.value)) or 1) + step) end
    end)
    button('#ask-ok', answerAsk)
    button('#ask-cancel', endAsk)
    ui:on('change', '#amount', function(e)
        if ask and ask.kind == 'amount' and e.value ~= nil then ask.value = tostring(e.value):sub(1, 12) end
    end)
    ui:on('keydown', onKey)

    -- Plain mouse events: the drag follows the mouse anywhere until the button is released.
    ui:on('mousedown', '.tile', function(e)
        local row = open and (tonumber(e.button) or 0) == 0 and shown[index(e, '^tile(%d+)$')]
        local x, y = tonumber(e.mouse_x), tonumber(e.mouse_y)
        if row and x and y then drag = { key = keyOf(row), x = x, y = y, out = false } end
    end)
    ui:on('mousemove', function(e)
        local x, y = tonumber(e.mouse_x), tonumber(e.mouse_y)
        if drag and x and y then dragMove(x, y) end
    end)
    ui:on('mouseup', function(e) dragEnd(tonumber(e.mouse_x), tonumber(e.mouse_y)) end)

    ui:onEvent('focus', function(name, info)
        if name ~= 'blur' or not open or type(info) ~= 'table' then return end
        if info.reason == 'taken' then hide() else endDrag() end
    end)
    ui:onEvent('error', function(name, info)
        print(('[o77_inventory] screen %s: %s'):format(tostring(name), tostring(info and info.message)))
    end)
    return true
end

local function show()
    open, category, selected, ask, details = true, 'all', nil, nil, nil
    accounts = nil
    ui:show()
    draw()
    ui:watch('#panel')
    local focused, why = ui:focus({ keyboard = true, cursor = true })
    if not focused then
        print('[o77_inventory] screen not opened: ' .. tostring(why))
        hide()
    end
end

-- opx_inventory's key. Returns true when this screen takes care of it, else its own menu opens.
exports('Toggle', function(key)
    if GetInvokingResource() ~= 'opx_inventory' then return false end
    if open then hide() return true end
    -- The same key press may also have closed the screen a moment ago.
    if GetGameTimer() - closedAt < 250 then return true end
    if not create() then return false end
    closeKey = type(key) == 'string' and key:lower() or nil
    wantedAt = GetGameTimer()
    TriggerServerEvent('opx_inventory:open')
    return true
end)

RegisterNetEvent('opx_inventory:view', function(fresh, first)
    if type(fresh) ~= 'table' or type(fresh.rows) ~= 'table' then return end
    view = fresh
    if open then
        if ask and ask.key then
            local row = rowOf(ask.key)
            if not row then endAsk() elseif ask.kind == 'amount' then ask.max = row.count end
        end
        if drag and not rowOf(drag.key) then endDrag() end
        draw()
    elseif first == true and wantedAt and GetGameTimer() - wantedAt < 5000 then
        wantedAt = nil
        show()
    end
end)

-- What every item is, in pieces.
RegisterNetEvent('opx_inventory:items', function(list, piece, pieces, rev, uses)
    piece, pieces = math.tointeger(tonumber(piece)), math.tointeger(tonumber(pieces))
    if type(list) ~= 'table' or not piece or not pieces or piece < 1 or piece > pieces then return end
    rev = tostring(rev)
    if not building or building.rev ~= rev or building.pieces ~= pieces then
        building = { rev = rev, pieces = pieces, got = {}, left = pieces, items = {}, usables = {} }
    end
    if building.got[piece] then return end
    building.got[piece], building.left = true, building.left - 1
    for _, def in ipairs(list) do
        if type(def) == 'table' and type(def.item) == 'string' then building.items[def.item] = def end
    end
    for _, item in ipairs(type(uses) == 'table' and uses or {}) do building.usables[item] = true end
    if building.left > 0 then return end
    items, usables, building = building.items, building.usables, nil
    draw()
end)

-- The list above is sent when opx_inventory starts, which may be before us: ask until it is here.
CreateThread(function()
    for _ = 1, 20 do
        if next(items) then return end
        TriggerServerEvent('opx_inventory:hello')
        Wait(4000)
    end
end)

-- The other answers are announced by opx_inventory itself.
RegisterNetEvent('opx_inventory:notify', function(key, params)
    if key == 'done_ground' and type(params) == 'table' and type(params.item) == 'string' then
        notify(TEXT.dropped:format(amountOf(params.item, params.count)), 'success')
    end
end)

RegisterNetEvent('opx:setPlayerData', function(key, value)
    if key ~= 'accounts' or type(value) ~= 'table' then return end
    accounts = value
    if open then drawCash() end
end)

AddEventHandler('open77:pauseKey', function()
    if open then onKey({ key = 'escape' }) end
end)

AddEventHandler('onClientResourceStop', function(name)
    if name == 'opx_inventory' then
        hide()
        items, usables = {}, {}
    end
end)

-- On the ground ---------------------------------------------------------------------------------------------------

local MAPPING = 'o77_inventory.pickup'

local function hud(name, ...)
    local provider = core('GetProvider', 'hud')
    if provider then pcall(Open77.exports.callSync, provider, name, ...) end
end

RegisterNetEvent('o77_inventory:near', function(id, item, count)
    if id and type(item) == 'string' then
        nearby = id
        hud('ShowHelp', TEXT.pickUp:format(amountOf(item, count)), Open77.input.keyFor(MAPPING) or Config.ground.key)
    elseif nearby then
        nearby = nil
        hud('HideHelp')
    end
end)

RegisterNetEvent('o77_inventory:message', function(key, item, count, kind)
    local text = TEXT[key]
    if type(text) ~= 'string' then return end
    notify(item and text:format(amountOf(item, count)) or text, kind)
end)

RegisterNetEvent('opx:playerUnloaded', function()
    hide()
    view, wantedAt, accounts = nil, nil, nil
end)

CreateThread(function()
    local ok, why = RegisterKeyMapping(MAPPING, TEXT.pickUpKey, Config.ground.key, function()
        if nearby and not open then TriggerServerEvent('o77_inventory:pickup', nearby) end
    end)
    if not ok then print('[o77_inventory] pick up key not registered: ' .. tostring(why)) end
end)
