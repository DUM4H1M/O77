-- The character form as a library: local Form = require('@o77_roles').
-- Runs in the calling resource, so its `validate` function never crosses to another one.
-- Form.open(options) yields and returns { firstname, lastname, birthdate, role }, or nil and a reason.
local Form = {}
local active -- the number of the open form, or the library that opened a plain one instead

local function call(name, ...)
    local ok, a, b, c = pcall(Open77.exports.callSync, 'o77_roles', name, ...)
    if not ok then return nil, 'unavailable' end
    return a, b, c
end

local function label(field) return type(field) == 'table' and field.label or nil end

-- The year of a limit such as '1987-01-01'.
local function yearOf(field, limit)
    return type(field) == 'table' and tonumber(tostring(field[limit]):match('^(%d%d%d%d)%-')) or nil
end

-- Without our form the standard one still creates the character; the role is then asked for in the world.
local function plainForm(options, why)
    print(('[o77_roles] role form not available (%s): standard form used'):format(tostring(why)))
    local found, Dialog = pcall(require, '@opx_dialog')
    if not found or type(Dialog) ~= 'table' then return nil, why end
    active = Dialog
    local values, reason = Dialog.open(options)
    if active == Dialog then active = nil end
    return values, reason
end

function Form.open(options)
    if active then return nil, 'busy' end
    options = type(options) == 'table' and options or {}
    local fields = type(options.fields) == 'table' and options.fields or {}
    local token, why = call('Open', {
        title = options.title, message = options.message,
        submitLabel = options.submitLabel, cancelLabel = options.cancelLabel,
        firstname = label(fields[1]), lastname = label(fields[2]), birthdate = label(fields[3]),
        nameMax = type(fields[1]) == 'table' and fields[1].max or nil,
        yearMin = yearOf(fields[3], 'min'), yearMax = yearOf(fields[3], 'max'),
    })
    if not token then return plainForm(options, why) end
    active = token
    local checked
    while active == token do
        local state, values, round = call('Poll', token)
        if state == 'done' then
            active = nil
            return values, round
        elseif state == 'check' then
            if checked ~= round then
                checked = round
                local ok, accepted, message = true, true, nil
                if type(options.validate) == 'function' then ok, accepted, message = pcall(options.validate, values) end
                call('Resolve', token, round, ok and accepted ~= false, type(message) == 'string' and message or nil)
            end
        elseif state ~= 'pending' then
            active = nil
            return nil, 'closed'
        end
        Wait(0)
    end
    return nil, 'closed'
end

function Form.isOpen() return active ~= nil end

function Form.closeInputDialog()
    local form = active
    if not form then return false end
    active = nil
    if type(form) == 'table' then return form.closeInputDialog() end
    call('Close', form)
    return true
end

AddEventHandler('onClientResourceStop', function(name)
    if name == 'o77_roles' and type(active) ~= 'table' then active = nil end
end)

return Form
