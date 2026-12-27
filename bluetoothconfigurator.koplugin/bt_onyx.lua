-- GO 7's two-argument setLightValue shows a SystemUI slider. It takes
-- focus for three seconds, including the D-pad release. The flags overload
-- can leave the reader in focus, with KOReader's own notification intact.
local android = require("android")
local ffi = require("ffi")
local M = {}

local function writeBrightness(jni, value)
    local env = jni.env
    local api = env[0]
    local function failed()
        if api.ExceptionCheck(env) ~= 0 then
            api.ExceptionClear(env)
            return true
        end
    end
    local class = api.FindClass(env, "android/onyx/hardware/DeviceController")
    if failed() or class == nil then return false end
    local method = api.GetStaticMethodID(env, class, "setLightValue", "(III)V")
    local ok = not failed() and method ~= nil
    if ok then
        -- CTM brightness channel 7, native level, no SHOW_UI flag.
        api.CallStaticVoidMethod(env, class, method,
            ffi.new("int", 7), ffi.new("int", value), ffi.new("int", 0))
        ok = not failed()
    end
    api.DeleteLocalRef(env, class)
    return ok
end

function M.execute(dispatcher, actions, device, ui)
    local props = android.prop or {}
    if (props.manufacturer or ""):lower() ~= "onyx"
        or (props.model or ""):lower() ~= "go7" then
        return dispatcher:execute(actions)
    end
    local power = device:getPowerDevice()
    if power.bright_diff ~= 32 or power.fl_max ~= 100 or power.fl_min ~= 0 then
        return dispatcher:execute(actions)
    end

    -- Our private event does not trigger Notification:onKeyPress. Replace
    -- only the previous brightness toast during a run of button presses.
    local previous = ui.getNthTopWidget and ui:getNthTopWidget()
    if previous and previous.toast and previous._bt_brightness then ui:close(previous) end
    local before = ui.getNthTopWidget and ui:getNthTopWidget()

    -- Keep KOReader in charge of the logical level, limits, and notifications.
    -- Change only the synchronous hardware write during this controller action.
    local initial = power:frontlightIntensity()
    local original = android.setScreenBrightness
    android.setScreenBrightness = function(value)
        local level = value
        -- Round to the nearest hardware step. KOReader floors 53% to
        -- the same level as 50%. Off keeps the last cached intensity.
        if power.fl_intensity and (value > 0 or power.fl_intensity ~= initial) then
            level = math.floor(power.fl_intensity * power.bright_diff / power.fl_max + 0.5)
        end
        local ok, written = pcall(function()
            return android.jni:context(android.app.activity.vm, function(jni)
                return writeBrightness(jni, level)
            end)
        end)
        if not ok or not written then return original(value) end
    end
    local ok, err = pcall(dispatcher.execute, dispatcher, actions)
    android.setScreenBrightness = original
    if not ok then error(err, 0) end
    local after = ui.getNthTopWidget and ui:getNthTopWidget()
    if after and after ~= before and after.toast then after._bt_brightness = true end
end

return M
