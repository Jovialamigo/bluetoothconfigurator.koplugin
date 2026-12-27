-- Bindings are plain LuaSettings records. Avoid retaining KOReader windows here.
local bit = require("bit")
local M = {}

local function isController(info)
    if not info or info.is_virtual or info.keyboard_type == 2 then return false end
    local sources = info.sources or 0
    return bit.band(sources, 0x401) == 0x401 -- SOURCE_GAMEPAD
        or bit.band(sources, 0x01000010) == 0x01000010 -- SOURCE_JOYSTICK
        or info.is_external == true -- media remotes and page turners
        or (info.is_external == nil and bit.band(sources, 0x201) == 0x201)
end

local function sameDevice(a, b)
    return a and b and a.name == b.name
        and tonumber(a.vendor_id) == tonumber(b.vendor_id)
        and tonumber(a.product_id) == tonumber(b.product_id)
end

function M.button(code, info)
    local button = { keycode = code }
    if info and not isController(info) then
        button.scope = "device"
        button.device = { name = info.name, vendor_id = info.vendor_id, product_id = info.product_id }
    elseif info then
        button.scope = "controllers"
    end
    return button
end

-- Prefer a specific keyboard, then any non-keyboard controller, then a legacy
-- wildcard. Different keyboards can deliberately share the same Android code.
function M.index(bindings)
    local by_code = {}
    for i, binding in ipairs(bindings) do
        local code = binding.keycode
        if code then
            local slots = by_code[code] or {}
            slots[#slots + 1] = i
            by_code[code] = slots
        end
    end
    return function(code, info)
        local slots = by_code[code]
        if not slots then return end
        local controller, wildcard
        for _, i in ipairs(slots) do
            local b = bindings[i]
            if b.scope == "device" and sameDevice(b.device, info) then return i end
            if b.scope == "controllers" and isController(info) then
                controller = controller or i
            elseif not b.scope then
                wildcard = wildcard or i
            end
        end
        return controller or wildcard
    end
end

function M.conflict(rows, index, button)
    for i, b in ipairs(rows) do
        if i ~= index and b.keycode == button.keycode and
            (not b.scope or not button.scope or (b.scope == button.scope and
             (b.scope ~= "device" or sameDevice(b.device, button.device)))) then
            return i
        end
    end
end

-- Keep actions and their options attached to their rows, including on a swap.
function M.assign(rows, index, button, other)
    local target = rows[index]
    if other then
        local previous = rows[other]
        previous.keycode, previous.scope, previous.device = target.keycode, target.scope, target.device
    end
    target.keycode, target.scope, target.device = button.keycode, button.scope, button.device
end

-- Dispatcher ignores actions omitted from an explicit order. Keep known
-- positions, discard stale entries and append missing actions deterministically.
function M.repairOrder(actions)
    local settings = actions.settings
    if not settings or not settings.order then return end
    local order, seen, missing = {}, {}, {}
    for _, key in ipairs(settings.order) do
        if key ~= "settings" and actions[key] ~= nil and not seen[key] then
            order[#order + 1], seen[key] = key, true
        end
    end
    for key in pairs(actions) do
        if key ~= "settings" and not seen[key] then missing[#missing + 1] = key end
    end
    table.sort(missing)
    for _, key in ipairs(missing) do order[#order + 1] = key end
    if #order < 2 then
        settings.order, settings.execute_one_by_one = nil, nil
    else
        settings.order = order
    end
end

function M.addAction(actions, key, value)
    if actions[key] == nil then
        local order = actions.settings and actions.settings.order
        if not order then
            order = {}
            for k in pairs(actions) do
                if k ~= "settings" then order[#order + 1] = k end
            end
            table.sort(order)
        end
        if #order > 0 then
            actions.settings = actions.settings or {}
            actions.settings.order = order
            order[#order + 1] = key
        end
    end
    actions[key] = value
end

return M
