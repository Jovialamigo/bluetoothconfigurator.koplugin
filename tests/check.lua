-- Run from the repository root with LuaJIT. No network or Android dependencies.
package.path = "./bluetoothconfigurator.koplugin/?.lua;" .. package.path
local B = require("bt_bindings")
local R = require("bt_release")
local meta = require("_meta")
local passed = 0
local function test(name, fn)
    fn()
    passed = passed + 1
    print("ok", name)
end

local keyboard = { keyboard_type = 2, name = "Keyboard", vendor_id = 1, product_id = 2 }
local second = { keyboard_type = 2, name = "Other", vendor_id = 1, product_id = 2 }
local pad = { keyboard_type = 1, sources = 0x01000411 }
test("specific device and controller scopes beat the legacy wildcard", function()
    local lookup = B.index{ B.button(29), B.button(29, pad), B.button(29, keyboard) }
    assert(lookup(29, keyboard) == 3 and lookup(29, pad) == 2)
    assert(lookup(29, second) == 1 and lookup(29, nil) == 1)
    assert(not lookup(30, pad))
end)

test("built-in keys cannot match external controller bindings", function()
    local builtin = { keyboard_type = 1, name = "gpio-keys", sources = 0x101, is_external = false }
    local remote = { keyboard_type = 1, sources = 0x101, is_external = true }
    local lookup = B.index{ B.button(24, pad) }
    assert(not lookup(24, builtin))
    assert(lookup(24, remote) == 1 and lookup(24, pad) == 1)
    assert(not lookup(24, { keyboard_type = 1, is_virtual = true, sources = 0x401 }))
    assert(not lookup(24, { keyboard_type = 2, is_external = true, sources = 0x101 }))
    assert(B.button(24, builtin).scope == "device")
    assert(B.index{ B.button(24, builtin) }(24, builtin) == 1)
    assert(B.index{ B.button(24) }(24, builtin) == 1)
end)

test("common shortcuts keep their insertion order and repair older partial lists", function()
    local actions = { night_mode = true }
    B.addAction(actions, "page_jmp", 1)
    B.addAction(actions, "page_jmp", -1)
    assert(table.concat(actions.settings.order, ",") == "night_mode,page_jmp")
    actions.settings.order = {"page_jmp", "removed", "page_jmp"}
    B.repairOrder(actions)
    assert(table.concat(actions.settings.order, ",") == "page_jmp,night_mode")
end)

test("swap retains actions and moves device identity with the key", function()
    local rows = { B.button(29, keyboard), B.button(96, pad) }
    rows[1].actions, rows[2].actions = { page_jmp = 1 }, { page_jmp = -1 }
    assert(not B.conflict(rows, 2, B.button(29, second)))
    local target = B.button(29, keyboard)
    assert(B.conflict(rows, 2, target) == 1 and rows[2].keycode == 96)
    B.assign(rows, 2, target, 1)
    assert(B.index(rows)(96, pad) == 1 and B.index(rows)(29, keyboard) == 2)
    assert(rows[1].actions.page_jmp == 1 and rows[2].actions.page_jmp == -1)
end)

test("moving to a blank row leaves no duplicate", function()
    local rows = { B.button(22, pad), {} }
    local target = B.button(22, pad)
    B.assign(rows, 2, target, B.conflict(rows, 2, target))
    assert(rows[1].keycode == nil and B.index(rows)(22, pad) == 2)
end)

-- Give the adapter a native-shaped Lua event pump with real named upvalues.
local ffi = require("ffi")
ffi.cdef[[ enum { EV_KEY=1, AKEY_EVENT_ACTION_DOWN=0, AMOTION_EVENT_ACTION_CANCEL=3 }; ]]
local function field(name)
    return function(e) return e[name] or 0 end
end
package.loaded.android = {
    lib = {
        AInputEvent_getDeviceId = field("id"), AInputEvent_getSource = field("source"),
        AKeyEvent_getAction = field("action"), AKeyEvent_getKeyCode = field("code"),
        AKeyEvent_getRepeatCount = field("repeats"), AKeyEvent_getEventTime = field("time"),
        AMotionEvent_getEventTime = field("time"), AMotionEvent_getAction = field("action"),
        AMotionEvent_getAxisValue = function(e, index) return e[index] or 0 end,
    },
}
local adapter = require("input_android_patched")
local events, touches, keys = {}, 0, 0
local function genEmuEvent(_, code, value)
    events[#events + 1] = { code, value }
end
local function keyEventHandler(e)
    keys = keys + 1
    genEmuEvent(1, e.code, e.action)
    return 0
end
local function motionEventHandler() touches = touches + 1 end
local function wait(e)
    if e.source then return motionEventHandler(e) end
    return keyEventHandler(e)
end
local backend = { waitForEvent = wait }
test("unsupported input pumps remain intact", function()
    local unknown = { waitForEvent = function() return 7 end }
    assert(not pcall(adapter.attach, unknown, 32767))
    assert(not unknown.bt_configurator and unknown.waitForEvent() == 7)
end)
test("mapped keys fire once, unbound keys and touch go to stock handlers", function()
    adapter.attach(backend, 32767)
    adapter.attach(backend, 32767)
    backend.bt_configurator.lookup = function(code) if code == 96 then return 3 end end
    assert(wait{ code = 96 } == 1)
    wait{ code = 96, repeats = 1 }
    wait{ code = 96, action = 1 }
    assert(#events == 1 and events[1][1] == 32767 and events[1][2] == 3 and keys == 0)
    assert(wait{ code = 24 } == 0 and keys == 1)
    wait{ source = 0x1002 }
    assert(touches == 1 and #events == 2)
end)
test("axis hysteresis, per-controller state and independent right stick", function()
    events = {}
    backend.bt_configurator.lookup = function(code) return code end
    local function move(id, x, z)
        wait{ id = id, source = 0x01000010, [15] = x, [11] = z }
    end
    move(1, 1); move(1, .48); move(1, .75); move(2, 1)
    move(1, 0); move(1, -1); move(1, 0, 1)
    assert(#events == 4 and events[1][2] == 22 and events[2][2] == 22)
    assert(events[3][2] == 21 and events[4][2] == 902)
end)
test("four separate D-pad taps fire four times, a held axis only once", function()
    events = {}
    adapter.reset()
    backend.bt_configurator.lookup = function(code) return code end
    for _ = 1, 4 do
        for _, v in ipairs{ -1, -1, 0 } do wait{ id = 2, source = 0x01000010, [16] = v } end
    end
    assert(#events == 4 and events[4][2] == 19)
end)

test("trigger axis and key merge in either order without throttling new taps", function()
    adapter.reset()
    local br = backend.bt_configurator
    br.lookup = function(code) return code end
    for code = 104, 105 do
        local function axis(id, v)
            wait{ source = 0x01000010, id = id, [code - 87] = v }
        end
        local function key(id, action) wait{ code = code, id = id, action = action } end
        events = {}
        axis(3, .9); key(3, 0); axis(3, 0)
        assert(#events == 1 and events[1][2] == code)
        key(3, 1)
        key(3, 0); axis(3, 1); key(3, 1); axis(3, 0)
        assert(#events == 2)
        key(3, 0); key(3, 1); key(3, 0); key(3, 1)
        assert(#events == 4)
        axis(3, 1); key(4, 0); axis(3, 0); key(4, 1)
        assert(#events == 6)
        local captured
        br.capture_callback = function(c) captured = c end
        axis(3, 1); key(3, 0); key(3, 1); axis(3, 0)
        assert(captured == code and #events == 7 and events[7][2] == 0)
    end
end)

test("losing a controller resets only its own axis state", function()
    adapter.reset()
    local br = backend.bt_configurator
    br.lookup = function(code) return code end
    events = {}
    local function move(id) wait{ id = id, source = 0x01000010, [16] = -1 } end
    move(1); move(2)
    local second_hold = br.held[2]
    adapter.reset(1)
    assert(not br.held[1] and second_hold and br.held[2] == second_hold)
    move(1); move(2)
    assert(#events == 3)
    adapter.reset()
end)

test("release during diagnostics leaves the next press usable", function()
    adapter.reset()
    local br = backend.bt_configurator
    local function move(x) wait{ id = 6, source = 0x01000010, [15] = x } end
    events = {}
    br.lookup = function(code) return code end
    move(1)
    br.debug_callback = function() end
    move(0)
    br.debug_callback = nil
    events = {}
    move(1)
    assert(#events == 1 and events[1][2] == 22)
    adapter.reset()
end)

test("Go 7 brightness writes retain focus, replace the toast and restore the stock setter", function()
    local onyx = require("bt_onyx")
    local android = require("android")
    local native, stock, pending = {}, {}, false
    local function original(value) stock[#stock + 1] = value end
    android.setScreenBrightness = original
    android.prop = { manufacturer = "ONYX", model = "Go7" }
    local api = {
        FindClass = function() return 1 end,
        GetStaticMethodID = function(_, _, name, sig)
            assert(name == "setLightValue" and sig == "(III)V")
            return 2
        end,
        CallStaticVoidMethod = function(_, _, _, channel, value, flags)
            assert(tonumber(channel) == 7 and tonumber(flags) == 0)
            native[#native + 1] = tonumber(value)
        end,
        ExceptionCheck = function() return pending and 1 or 0 end,
        ExceptionClear = function() pending = false end,
        DeleteLocalRef = function() end,
    }
    android.app = { activity = {} }
    android.jni = { context = function(_, _, fn) return fn{ env = { [0] = api } } end }
    local power = { bright_diff = 32, fl_max = 100, fl_min = 0, fl_intensity = 50 }
    function power:frontlightIntensity() return self.fl_intensity end
    local device = { getPowerDevice = function() return power end }
    local other = { toast = true }
    local stack = { other }
    local ui = {
        getNthTopWidget = function() return stack[#stack] end,
        close = function(_, item) assert(table.remove(stack) == item and item ~= other) end,
    }
    local dispatcher = {}
    function dispatcher:execute(actions)
        local next_level = power.fl_intensity + (actions.increase_frontlight or -actions.decrease_frontlight)
        if next_level > 0 then power.fl_intensity = next_level end
        android.setScreenBrightness(math.max(0, math.floor(next_level * 32 / 100)))
        stack[#stack + 1] = { toast = true }
    end
    local function step(delta)
        local actions = delta > 0 and { increase_frontlight = delta } or { decrease_frontlight = -delta }
        onyx.execute(dispatcher, actions, device, ui)
        assert(android.setScreenBrightness == original)
    end
    for _ = 1, 4 do step(3) end
    for _ = 1, 4 do step(-3) end
    assert(table.concat(native, ",") == "17,18,19,20,19,18,17,16" and #stock == 0)
    assert(#stack == 2 and stack[1] == other)
    power.fl_intensity = 0
    step(3)
    step(-3)
    assert(native[9] == 1 and native[10] == 0)
    pending = true
    step(3)
    assert(not pending and #stock == 1)
    assert(not pcall(onyx.execute, { execute = function() error("dispatcher error") end }, {}, device, ui))
    assert(android.setScreenBrightness == original)
    android.prop.model = "other"
    step(3)
    assert(#native == 10 and #stock == 2)
end)

test("capture consumes the press and does not execute the old assignment", function()
    events = {}
    local captured
    backend.bt_configurator.capture_callback = function(code) captured = code end
    wait{ code = 97 }
    assert(captured == 97 and #events == 1 and events[1][2] == 0)
    backend.bt_configurator.capture_callback = function(code) captured = code end
    wait{ source = 0x01000010, [15] = 1, [16] = -1 }
    assert(captured == 22 and #events == 2 and events[2][2] == 0)
end)

test("first load keeps all D-pad rows, legacy actions, system keys and UI dispatch", function()
    local rows = {}
    for i = 19, 22 do rows[#rows + 1] = { keycode = i, action = "next_page" } end
    local store = { bindings_reader = rows, bindings_filemanager = {} }
    function store:readSetting(k) return self[k] end
    function store:saveSetting(k, value) self[k] = value end
    function store:flush() end
    local ui = { sendEvent = function() end }
    local original = ui.sendEvent
    local input = { input = backend, event_map = { [10001] = "OutOfSS" }, event_map_adapter = {} }
    package.loaded["ui/widget/container/inputcontainer"] = { extend = function(_, t) return t end }
    package.loaded["ui/uimanager"] = ui
    package.loaded["ui/event"] = { new = function(_, ...) return {...} end }
    package.loaded.device = { isAndroid = function() return true end, input = input }
    package.loaded.datastorage = { getSettingsDir = function() return "." end }
    package.loaded.luasettings = { open = function() return store end }
    package.loaded.bluetooth_updater = { getInstalledVersion = function() return meta.version end }
    package.loaded.logger = {}
    package.loaded.dispatcher = { registerAction = function() end }
    local plugin = require("main")
    local instance = setmetatable({ ui = { document = {}, menu = { registerToMainMenu = function() end } } },
        { __index = plugin })
    instance:init()
    assert(#store.bindings_reader == 4 and rows[4].actions.page_jmp == 1)
    assert(backend.bt_configurator.lookup(22, pad) == 4)
    assert(not backend.bt_configurator.lookup(99, pad))
    assert(input.input == backend and ui.sendEvent == original and input.event_map[10001] == "OutOfSS")
    instance:onCloseDocument()
    assert(not backend.bt_configurator.lookup(22, pad))
    store.bindings_reader = nil
    local old_settings = G_reader_settings
    G_reader_settings = store
    instance:init()
    G_reader_settings = old_settings
    local index = backend.bt_configurator.lookup(99, pad)
    assert(instance._bindings_by_context.reader[index].actions.show_menu)
    assert(not backend.bt_configurator.lookup(99, keyboard))
    store.bindings_reader = {{ keycode = 99, scope = "controllers", actions = {} }}
    instance:init()
    assert(not next(instance._bindings_by_context.reader[1].actions))
    instance:onCloseDocument()
end)

test("only a clean installation defaults to PlayStation/Xbox, older profiles keep Android codes", function()
    local store = require("luasettings"):open()
    local saved, previous = G_reader_settings, {}
    for k,v in pairs(store) do
        if type(v) ~= "function" then previous[k],store[k] = v,nil end
    end
    local plugin = require("main")
    local instance = setmetatable({ ui = { document = {}, menu = { registerToMainMenu = function() end } } },
        { __index = plugin })
    G_reader_settings = {readSetting=function() end}
    store.bindings_toc = {}
    instance:init()
    assert(not store.navigation_layout)
    store.bindings_toc = nil
    instance:init()
    assert(store.navigation_layout == "playstation_xbox")
    store.navigation_layout = "nintendo"
    instance:init()
    assert(store.navigation_layout == "nintendo")
    store.navigation_layout = nil
    for k,v in pairs(previous) do store[k] = v end
    G_reader_settings = saved
    instance:onCloseDocument()
end)

test("brightness holds repeat through the UI until release, cancel, limit or focus loss", function()
    local plugin = require("main")
    local ui = require("ui/uimanager")
    local device = require("device")
    local android = require("android")
    local dispatcher = require("dispatcher")
    local rows = {
        { keycode = 19, actions = { increase_frontlight = 3 } },
        { keycode = 20, actions = { decrease_frontlight = 3 } },
        { keycode = 103, actions = { page_jmp = 1 } },
        { keycode = 96, actions = { increase_frontlight = 3, page_jmp = 1 } },
    }
    local instance = setmetatable({ ui = { document = {} },
        _bindings_by_context = { reader = rows, filemanager = {} },
        backgroundUpdateCheck = function() end }, { __index = plugin })
    local power = { fl_max = 100, level = 50, frontlightIntensity = function(self) return self.level end }
    device.getPowerDevice = function() return power end
    local focused, connected, modal = true, true, false
    android.jni.context = function(_, _, fn)
        return fn{
            callBooleanMethod = function() return focused end,
            callStaticObjectMethod = function() if connected then return 42 end end,
            env = { [0] = { DeleteLocalRef = function() end } },
        }
    end
    local timers, turns = {}, 0
    function ui:scheduleIn(delay, fn, ...)
        local args = {...}
        timers[#timers + 1] = { delay, function() fn(unpack(args)) end }
    end
    local function tick(delay)
        local job = table.remove(timers, 1)
        assert(job and job[1] == delay)
        job[2]()
    end
    function ui:sendEvent(event)
        if not modal then instance:onBluetoothControllerAction(unpack(event, 2)) end
    end
    function dispatcher:init() end
    function dispatcher:execute(a)
        power.level = math.min(100, math.max(0, power.level + (a.increase_frontlight or 0) - (a.decrease_frontlight or 0)))
        turns = turns + (a.page_jmp or 0)
    end
    local function send(e)
        events = {}
        wait(e)
        for _, ev in ipairs(events) do
            ui:sendEvent(device.input.event_map_adapter.BluetoothControllerAction{ value = ev[2] })
        end
    end
    local function axis(y, action)
        send{ id = 5, source = 0x01000010, [16] = y, action = action }
    end
    adapter.reset()
    instance:onReaderReady()
    axis(-1); tick(.45); tick(.18); axis(0); tick(.18)
    assert(power.level == 59 and #timers == 0)
    axis(1); axis(0); axis(1); tick(.45)
    assert(power.level == 53)
    tick(.45); axis(0, 3); tick(.18)
    assert(power.level == 50 and #timers == 0)
    send{ id = 1, code = 19 }; send{ id = 1, code = 19, repeats = 1 }
    send{ id = 2, code = 19, action = 1 }; tick(.45)
    send{ id = 1, code = 19, action = 1 }; tick(.18)
    assert(power.level == 56 and #timers == 0)
    send{ id = 1, code = 103 }; send{ id = 1, code = 103, repeats = 1 }
    send{ id = 1, code = 96 }
    assert(turns == 2 and #timers == 0)
    axis(-1)
    send{ id = 7, code = 103 }; send{ id = 7, code = 103, action = 1 }
    tick(.45); axis(0); tick(.18)
    assert(turns == 3 and power.level == 65 and #timers == 0)
    power.level = 96
    axis(-1); tick(.45); axis(0)
    assert(power.level == 100 and #timers == 0)
    axis(1); focused = false; tick(.45); focused = true
    axis(1); connected = false; tick(.45); connected = true
    axis(1); modal = true; tick(.45); modal = false; axis(0)
    axis(1); instance:onRequestSuspend(); tick(.45)
    axis(1); instance:onCloseDocument(); tick(.45)
    assert(power.level == 85 and #timers == 0)
end)

require("tests.picker")(test)
require("tests.navigation")(test, backend.bt_configurator, wait)
require("tests.dialogs")(test)

test("version comparison and release selection", function()
    assert(R.newer("v2.10.0", "2.9.9") and R.newer("v2.2.7", "2.2.7") == false)
    assert(R.newer("v2.2.8-rc1", "2.2.7") == nil and not R.newer("v2.1.1", "2.2.0"))
    local tag = "v3.0.0"
    local name = R.directory .. "-" .. tag .. ".zip"
    local a = { name = name, digest = "sha256:" .. string.rep("a", 64),
        browser_download_url = "https://github.com/x/y/releases/download/" .. tag .. "/" .. name }
    local release = { tag_name = tag, assets = { { name = "wrong.zip" }, a } }
    assert(R.describe(release, "2.2.7", "x/y").url == a.browser_download_url)
    release.prerelease = true
    assert(not R.describe(release, "2.2.7", "x/y"))
    release.prerelease = false
    release.assets[3] = a
    assert(not R.describe(release, "2.2.7", "x/y"))
    release.assets[3], a.digest = nil, nil
    assert(not R.describe(release, "2.2.7", "x/y"))
end)

local function archive(extra, omit)
    local content, entries = {}, {}
    for _, name in ipairs{ "_meta", "main", "bt_onyx", "bt_release", "bt_http", "bt_bindings", "bt_navigation", "bt_dialogs", "bt_pages",
        "bluetooth_updater", "input_android_patched" } do
        local path = R.directory .. "/" .. name .. ".lua"
        local file = assert(io.open(path))
        local bytes = file:read("*a")
        file:close()
        content[#content + 1] = bytes
        if name ~= omit then
            entries[#entries + 1] = { path = path, mode = "file", size = #bytes, index = #content }
        end
    end
    entries[#entries + 1] = extra
    return {
        iterate = function()
            local i = 0
            return function() i = i + 1; return entries[i] end
        end,
        extractToMemory = function(_, index) return content[index] end,
    }
end
test("updates must include the menu and dialog navigation modules", function()
    for _, name in ipairs{ "bt_navigation", "bt_dialogs", "bt_pages" } do
        local files, err = R.readArchive(archive(nil, name), meta.version)
        assert(not files and err == "Missing " .. name .. ".lua")
    end
end)
test("release validation rejects links, traversal, duplicates and mismatched versions", function()
    assert(R.readArchive(archive(), meta.version))
    assert(not R.readArchive(archive(), "9.0.0"))
    for _, name in ipairs{ "main.lua", "../other.lua", "nested/main.lua", "/abs.lua", "x.txt" } do
        assert(not R.readArchive(archive{ path = R.directory .. "/" .. name, mode = "file", size = 1 }, meta.version))
    end
    assert(not R.readArchive(archive{ path = R.directory .. "/other.lua", mode = "link", size = 1 }, meta.version))
end)
require("tests.install")(test)
if os.getenv("KOREADER_BASE") then
    package.path = os.getenv("KOREADER_BASE") .. "/?.lua;" .. package.path
    test("SHA-256 of a changed ZIP fails verification", function()
        local hash = require("ffi/sha2").sha256("archive")
        assert(R.verify("archive", hash) and not R.verify("changed", hash))
    end)
end
print(passed .. " tests passed")
