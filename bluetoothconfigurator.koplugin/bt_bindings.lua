-- Bindings are plain LuaSettings records. Avoid retaining KOReader windows here.
local M = {}

local function sameDevice(a, b)
    return a and b and a.name == b.name
        and tonumber(a.vendor_id) == tonumber(b.vendor_id)
        and tonumber(a.product_id) == tonumber(b.product_id)
end

function M.button(code, info)
    local button = { keycode = code }
    if info and info.keyboard_type == 2 then -- KEYBOARD_TYPE_ALPHABETIC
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
            if b.scope == "controllers" and info and info.keyboard_type ~= 2 then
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

return M
