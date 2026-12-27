-- Install two small filters into KOReader's existing Android event pump.
-- No private copy of the poll loop, lifecycle, keyboard or touch implementation.
local ffi = require("ffi")
local bit = require("bit")
local C = ffi.C
local android = require("android")
local M = {}
local input = { supports_input_debug = true, held = {} }
local emit, virtual_key
local function wake(slot, timestamp)
    emit(C.EV_KEY, virtual_key, slot or 0, nil, timestamp)
end

-- Gamepad D-pad axis support.
pcall(ffi.cdef, [[ float AMotionEvent_getAxisValue(const void* motion_event, int axis, unsigned int pointer_index); ]])
pcall(ffi.cdef, [[ int AInputEvent_getSource(const void* event); ]])
pcall(ffi.cdef, [[ int AInputEvent_getDeviceId(const void* event); ]])
pcall(ffi.cdef, [[ int AKeyEvent_getScanCode(const void* key_event); ]])
pcall(ffi.cdef, [[ int AKeyEvent_getRepeatCount(const void* key_event); ]])

local function nativeNumber(function_name, event, fallback)
    local ok, value = pcall(function()
        return android.lib[function_name](event)
    end)
    if ok and value ~= nil then return tonumber(value) end
    return fallback
end

local deviceInfoCache = {}

local function getDeviceInfo(device_id)
    if deviceInfoCache[device_id] ~= nil then
        return deviceInfoCache[device_id] or nil
    end

    local ok, info = pcall(function()
        return android.jni:context(android.app.activity.vm, function(jni)
            local device = jni:callStaticObjectMethod(
                "android/view/InputDevice", "getDevice",
                "(I)Landroid/view/InputDevice;", ffi.new("int", device_id))
            if device == nil then return nil end

            local name = jni:callObjectMethod(device, "getName", "()Ljava/lang/String;")
            local descriptor = jni:callObjectMethod(device, "getDescriptor", "()Ljava/lang/String;")
            local result = {
                id = device_id,
                name = name ~= nil and jni:to_string(name) or "unknown",
                descriptor = descriptor ~= nil and jni:to_string(descriptor) or "unknown",
                vendor_id = tonumber(jni:callIntMethod(device, "getVendorId", "()I")),
                product_id = tonumber(jni:callIntMethod(device, "getProductId", "()I")),
                sources = tonumber(jni:callIntMethod(device, "getSources", "()I")),
                keyboard_type = tonumber(jni:callIntMethod(device, "getKeyboardType", "()I")),
                is_virtual = jni:callBooleanMethod(device, "isVirtual", "()Z"),
            }
            if (tonumber(android.app.activity.sdkVersion) or 0) >= 29 then
                result.is_external = jni:callBooleanMethod(device, "isExternal", "()Z")
            end
            if name ~= nil then jni.env[0].DeleteLocalRef(jni.env, name) end
            if descriptor ~= nil then jni.env[0].DeleteLocalRef(jni.env, descriptor) end
            jni.env[0].DeleteLocalRef(jni.env, device)
            return result
        end)
    end)

    -- Cache failures too: identity is supplemental and should never interfere
    -- with capturing the controller event itself.
    deviceInfoCache[device_id] = ok and info or false
    return ok and info or nil
end

local function emitDebug(event)
    if input.debug_callback then
        -- Diagnostics must never be able to interrupt normal input handling.
        pcall(input.debug_callback, event)
        -- The controller event itself is consumed below so it cannot operate
        -- the diagnostic UI. Leave a private event in KOReader's input
        -- queue to wake its UI loop and run the scheduled report refresh now,
        -- instead of waiting for the normal long poll timeout.
        wake()
    end
end

local function debugMotionEvent(motion_event)
    if not input.debug_callback then return end

    local source = nativeNumber("AInputEvent_getSource", motion_event, 0)
    -- Touchscreen input belongs to the diagnostic UI itself, not the
    -- controller report, and must remain usable for Copy/Back/Close.
    if bit.band(source, 0x1002) == 0x1002 then return end

    local axes = {}
    -- Android currently defines standard controller axes below 48. Reporting
    -- every active one lets us discover controllers that use an unexpected
    -- axis instead of only logging the mappings we already support.
    for axis = 0, 47 do
        local ok, value = pcall(android.lib.AMotionEvent_getAxisValue, motion_event, axis, 0)
        value = ok and tonumber(value) or 0
        if value and math.abs(value) > 0.001 then
            axes[#axes + 1] = { axis = axis, value = value }
        end
    end

    local device_id = nativeNumber("AInputEvent_getDeviceId", motion_event, -1)
    emitDebug{
        kind = "motion",
        action = nativeNumber("AMotionEvent_getAction", motion_event, -1),
        source = source,
        device_id = device_id,
        device_info = getDeviceInfo(device_id),
        axes = axes,
    }
end

-- D-pad and left stick share directions. Do not mix the right stick (Z/RZ
-- or RX/RY) with analog triggers. Hysteresis avoids double turns from jitter.
local axes = {
    { 0, 15, 21, 22 }, { 1, 16, 19, 20 },
    { 11, 12, 901, 902 }, { 14, 13, 903, 904 },
    { 17, 23, nil, 104 }, { 18, 22, nil, 105 },
}
local states, triggers = {}, {}

function M.reset(id)
    if id then
        states[id], triggers[id], deviceInfoCache[id], input.held[id] = nil, nil, nil, nil
    else
        states, triggers, deviceInfoCache, input.held = {}, {}, {}, {}
    end
end

-- Some controllers deliver L2/R2 both as analog motion and as a key.
-- Emit only the first down edge and wait for both sources to release.
local function triggerEdge(id, code, source, pressed)
    if code ~= 104 and code ~= 105 then return true end
    local device = triggers[id] or {}
    triggers[id] = device
    local active = device[code] or {}
    local was_down = next(active) ~= nil
    active[source] = pressed or nil
    local is_down = next(active) ~= nil
    device[code] = is_down and active or nil
    if not is_down and input.held[id] and input.held[id].code == code then
        input.held[id] = nil
    end
    return is_down and not was_down
end

-- A joystick can remain silent until release. Check the live device, not
-- the identity cache, in case Bluetooth disconnected without a release.
function input.canRepeat(id)
    if input.debug_callback or input.capture_callback or id < 0 then return false end
    local ok, active = pcall(function()
        return android.jni:context(android.app.activity.vm, function(jni)
            if not jni:callBooleanMethod(android.app.activity.clazz, "hasWindowFocus", "()Z") then
                return false
            end
            local device = jni:callStaticObjectMethod("android/view/InputDevice", "getDevice",
                "(I)Landroid/view/InputDevice;", ffi.new("int", id))
            if device == nil then return false end
            jni.env[0].DeleteLocalRef(jni.env, device)
            return true
        end)
    end)
    return ok and active
end

-- A fresh token on every press invalidates earlier timers, even if the
-- same button is released and pressed again between two UI frames.
local function press(slot, id, code, axis, timestamp)
    if type(slot) == "function" then
        -- Menu callbacks queue a single action on the UI thread, never a hold.
        input.held[id] = nil
        slot()
        wake()
        return
    end
    input.held[id] = { slot = slot, id = id, code = code, axis = axis }
    wake(slot, timestamp)
end

local function capture(code, info)
    local callback = input.capture_callback
    input.capture_callback = nil
    callback(code, info)
    wake()
end

local function motion(event)
    local source = nativeNumber("AInputEvent_getSource", event, 0)
    if bit.band(source, 0x01000010) ~= 0x01000010 and bit.band(source, 0x401) ~= 0x401 then
        return false
    end
    local id = nativeNumber("AInputEvent_getDeviceId", event, -1)
    if input.debug_callback then
        states[id], triggers[id], input.held[id] = nil, nil, nil
        debugMotionEvent(event)
        return true
    end
    if android.lib.AMotionEvent_getAction(event) == C.AMOTION_EVENT_ACTION_CANCEL then
        M.reset(id)
        return true
    end
    local down = states[id] or {}
    states[id] = down
    local capturing = input.capture_callback
    for i, spec in ipairs(axes) do
        local a = tonumber(android.lib.AMotionEvent_getAxisValue(event, spec[1], 0))
        local b = tonumber(android.lib.AMotionEvent_getAxisValue(event, spec[2], 0))
        local value = math.abs(a) > math.abs(b) and a or b
        local threshold = down[i] and 0.35 or 0.60
        local code
        if value >= threshold then code = spec[4]
        elseif value <= -threshold then code = spec[3] end
        if code ~= down[i] then
            local held = input.held[id]
            if down[i] == 104 or down[i] == 105 then
                triggerEdge(id, down[i], "axis", false)
            elseif held and held.axis == i then
                input.held[id] = nil
            end
            down[i] = code
            if code and triggerEdge(id, code, "axis", true) then
                local info = getDeviceInfo(id)
                if capturing then
                    if input.capture_callback then capture(code, info) end
                else
                    local slot = input.lookup and input.lookup(code, info)
                    if slot then press(slot, id, code, i, android.lib.AMotionEvent_getEventTime(event)) end
                end
            end
        end
    end
    return true
end

local function key(event)
    local code = tonumber(android.lib.AKeyEvent_getKeyCode(event))
    local action = tonumber(android.lib.AKeyEvent_getAction(event))
    local id = nativeNumber("AInputEvent_getDeviceId", event, -1)
    local repeats = nativeNumber("AKeyEvent_getRepeatCount", event, 0)
    local held = input.held[id]
    local pressed = action == C.AKEY_EVENT_ACTION_DOWN
    local edge = triggerEdge(id, code, "key", pressed)
    if not pressed and code ~= 104 and code ~= 105 and held and not held.axis and held.code == code then
        input.held[id] = nil
    end
    if input.debug_callback then
        emitDebug{
            kind = "key", action = action, keycode = code,
            time_ns = nativeNumber("AKeyEvent_getEventTime", event, 0),
            scancode = nativeNumber("AKeyEvent_getScanCode", event, -1),
            source = nativeNumber("AInputEvent_getSource", event, 0),
            device_id = id, device_info = getDeviceInfo(id), repeat_count = repeats,
        }
        return true
    end
    if input.capture_callback and action == C.AKEY_EVENT_ACTION_DOWN then
        if edge and repeats == 0 and code > 0 then capture(code, getDeviceInfo(id)) end
        return true
    end
    local slot = input.lookup and input.lookup(code, getDeviceInfo(id))
    if not slot then return false end
    if pressed and edge and repeats == 0 then
        press(slot, id, code, nil, android.lib.AKeyEvent_getEventTime(event))
    end
    return true
end

-- KOReader has no public hook for native device IDs or joystick axes.
-- Probe every dependency before touching the pump. Unsupported versions
-- must keep working, including volume keys, typing and screen gestures.
local function find(fn, name)
    for i = 1, math.huge do
        local field, value = debug.getupvalue(fn, i)
        if not field then break end
        if field == name and type(value) == "function" then return value, i end
    end
    error("Incompatible Android input: missing " .. name)
end

function M.attach(backend, code)
    if backend.bt_configurator then return end
    local wait = backend.waitForEvent
    local original_key, ki = find(wait, "keyEventHandler")
    local original_motion, mi = find(wait, "motionEventHandler")
    emit = find(original_key, "genEmuEvent")
    virtual_key = code
    local function filterKey(event)
        local ok, handled = pcall(key, event)
        if ok and handled then return 1 end
        return original_key(event)
    end
    local function filterMotion(event)
        local ok, handled = pcall(motion, event)
        if ok and handled then return end
        return original_motion(event)
    end
    assert(debug.setupvalue(wait, ki, filterKey))
    if not debug.setupvalue(wait, mi, filterMotion) then
        debug.setupvalue(wait, ki, original_key)
        error("Unable to install Android motion filter")
    end
    backend.bt_configurator = input
end

return M
