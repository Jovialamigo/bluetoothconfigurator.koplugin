--[[
MIT License

Copyright (c) 2026 TitanDrive

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

]]

local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local Device = require("device")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local logger = require("logger")

if not Device:isAndroid() then return { disabled = true } end
local Bindings = require("bt_bindings")
local Navigation = require("bt_navigation")
local Dialogs = require("bt_dialogs")
local Event = require("ui/event")
local Updater = require("bluetooth_updater")
local PLUGIN_VERSION = Updater.getInstalledVersion()
local GITHUB_REPO = Updater.repository
local SETTINGS_FILE  = DataStorage:getSettingsDir() .. "/bluetoothconfigurator.lua"


local BluetoothTurner = InputContainer:extend{
    name = "bluetoothconfigurator",
    is_doc_only = false,
}

local Dispatcher
local function getDispatcher()
    if not Dispatcher then
        Dispatcher = require("dispatcher")
    end
    return Dispatcher
end

local LEGACY_DISPATCHER_ACTIONS = {
    next_page               = { page_jmp = 1 },
    prev_page               = { page_jmp = -1 },
    next_chapter            = { next_chapter = true },
    prev_chapter            = { prev_chapter = true },
    first_page              = { first_page = true },
    last_page               = { last_page = true },
    go_to                   = { go_to = true },
    skim                    = { skim = true },
    random_page             = { random_page = true },
    back                    = { back = true },
    prev_location           = { previous_location = true },
    next_location           = { next_location = true },
    add_location            = { add_location_to_history = true },
    clear_location_history  = { clear_location_history = true },
    pin_page                = { pin_current_page = true },
    go_to_pinned            = { go_to_pinned_page = true },
    toggle_bookmark         = { toggle_bookmark = true },
    bookmarks               = { bookmarks = true },
    bookmark_browser        = { bookmark_browser = true },
    bookmark_search         = { bookmark_search = true },
    prev_bookmark           = { prev_bookmark = true },
    next_bookmark           = { next_bookmark = true },
    first_bookmark          = { first_bookmark = true },
    last_bookmark           = { last_bookmark = true },
    latest_bookmark         = { latest_bookmark = true },
    night_mode              = { night_mode = true },
    font_increase           = { increase_font = 1 },
    font_decrease           = { decrease_font = 1 },
    frontlight              = { show_frontlight_dialog = true },
    toggle_frontlight       = { toggle_frontlight = true },
    increase_frontlight     = { increase_frontlight = 1 },
    decrease_frontlight     = { decrease_frontlight = 1 },
    toggle_status_bar       = { toggle_status_bar = true },
    toggle_chapter_progress = { toggle_chapter_progress_bar = true },
    full_refresh            = { full_refresh = true },
    toc                     = { toc = true },
    book_map                = { book_map = true },
    page_browser            = { page_browser = true },
    show_menu               = { show_menu = true },
    menu_search             = { menu_search = true },
    show_config_menu        = { show_config_menu = true },
    fulltext_search         = { fulltext_search = true },
    fulltext_search_results = { fulltext_search_findall_results = true },
    book_status             = { book_status = true },
    book_info               = { book_info = true },
    book_description        = { book_description = true },
    book_cover              = { book_cover = true },
    translate_page          = { translate_page = true },
    toggle_style_tweaks     = { toggle_style_tweaks = true },
    cycle_highlight_action  = { cycle_highlight_action = true },
    cycle_highlight_style   = { cycle_highlight_style = true },
    toggle_page_turn_dir    = { toggle_inverse_reading_order = true },
    flush_settings          = { flush_settings = true },
    export_annotations      = { export_annotations = true },
    screenshot              = { screenshot = true },
    filemanager             = { filemanager = true },
    history                 = { history = true },
    history_search          = { history_search = true },
    favorites               = { favorites = true },
    collections             = { collections = true },
    collections_search      = { collections_search = true },
    open_previous           = { open_previous_document = true },
    open_next_in_folder     = { open_next_document_in_folder = true },
    open_prev_in_folder     = { open_previous_document_in_folder = true },
    notebook_file           = { notebook_file = true },
    dictionary_lookup       = { dictionary_lookup = true },
    wikipedia_lookup        = { wikipedia_lookup = true },
    wifi_toggle             = { toggle_wifi = true },
    toggle_rotation         = { toggle_rotation = true },
    invert_rotation         = { invert_rotation = true },
    rotate_cw               = { iterate_rotation = true },
    rotate_ccw              = { iterate_rotation_ccw = true },
    suspend                 = { suspend = true },
    none                    = {},
}

local function copyTable(t)
    local copy = {}
    for k, v in pairs(t or {}) do
        copy[k] = type(v) == "table" and copyTable(v) or v
    end
    return copy
end

local function legacyActionToDispatcher(action_id)
    return copyTable(LEGACY_DISPATCHER_ACTIONS[action_id] or {})
end

local function normalizeBinding(binding)
    local changed = false
    if not binding.actions then
        binding.actions = legacyActionToDispatcher(binding.action)
        changed = true
    end
    if binding.action ~= nil then
        binding.action = nil
        changed = true
    end
    return changed
end

local function executeBinding(binding)
    if binding.actions and next(binding.actions) then
        local dispatcher = getDispatcher()
        dispatcher:init()
        if binding.actions.increase_frontlight or binding.actions.decrease_frontlight then
            return require("bt_onyx").execute(dispatcher, binding.actions, Device, UIManager)
        end
        dispatcher:execute(binding.actions)
    end
end

-- Curated shortcuts for the actions a page-turner button is most likely to be
-- bound to, surfaced as their own category at the top of the action picker
-- instead of making people hunt through General/Device/Reader for them.
local READER_COMMON_ACTIONS = {
    { text = "Next Page",           actions = { page_jmp = 1 } },
    { text = "Previous Page",       actions = { page_jmp = -1 } },
    { text = "Next Chapter",        actions = { next_chapter = true } },
    { text = "Previous Chapter",    actions = { prev_chapter = true } },
    { text = "Toggle Bookmark",     actions = { toggle_bookmark = true } },
    { text = "Toggle Night Mode",   actions = { night_mode = true } },
    { text = "Table of Contents",   actions = { toc = true } },
    { text = "Back",                actions = { back = true } },
    { text = "Toggle Frontlight",   actions = { toggle_frontlight = true } },
    { text = "Show Menu",           actions = { show_menu = true } },
    { text = "Show Bottom Menu",    actions = { show_config_menu = true } },
}

local FILE_MANAGER_COMMON_ACTIONS = {
    { text = "Back",                actions = { back = true } },
    { text = "Show Menu",           actions = { show_menu = true } },
    { text = "File Browser",        actions = { filemanager = true } },
    { text = "History",             actions = { history = true } },
    { text = "Search History",      actions = { history_search = true } },
    { text = "Favorites",           actions = { favorites = true } },
    { text = "Collections",         actions = { collections = true } },
    { text = "Search Collections",  actions = { collections_search = true } },
    { text = "Open Previous Book",  actions = { open_previous_document = true } },
    { text = "Toggle Night Mode",   actions = { night_mode = true } },
}

local CONTEXTS = {
    menu = Navigation.context("menu"),
    toc = Navigation.context("toc"),
    plugins = Navigation.context("plugins"),
    dialogs = Navigation.context("dialogs"),
    reader = {
        label = "Reader",
        setting = "bt_configurator_bindings_reader",
        file_setting = "bindings_reader",
        legacy_setting = "bt_configurator_bindings",
        common_actions = READER_COMMON_ACTIONS,
        default_bindings = {
            { keycode = 85, actions = { page_jmp = 1 } },
            { keycode = 87, actions = { page_jmp = -1 } },
            { keycode = 88, actions = { night_mode = true } },
            { keycode = 99, scope = "controllers", actions = { show_menu = true } },
        },
    },
    filemanager = {
        label = "File Manager",
        setting = "bt_configurator_bindings_filemanager",
        file_setting = "bindings_filemanager",
        common_actions = FILE_MANAGER_COMMON_ACTIONS,
        default_bindings = {},
    },
}

local function sameActions(a, b)
    if a == nil or b == nil then return a == b end
    for k, v in pairs(a) do
        if b[k] ~= v then return false end
    end
    for k, v in pairs(b) do
        if a[k] ~= v then return false end
    end
    return true
end

local function containsActions(actions, subset)
    if actions == nil or subset == nil then return false end
    for k, v in pairs(subset) do
        if actions[k] ~= v then return false end
    end
    return true
end

local function removeActions(actions, subset)
    if actions == nil or subset == nil then return end
    for k, _ in pairs(subset) do
        actions[k] = nil
    end
    if actions.settings and actions.settings.order then
        local filtered_order = {}
        for _, item in ipairs(actions.settings.order) do
            if subset[item] == nil then
                filtered_order[#filtered_order + 1] = item
            end
        end
        actions.settings.order = #filtered_order > 0 and filtered_order or nil
    end
end

local function keepOnlyAction(actions, item)
    if actions == nil or item == nil then return end
    for k, _ in pairs(actions) do
        if k ~= item and k ~= "settings" then
            actions[k] = nil
        end
    end
    if actions.settings then
        actions.settings.order = nil
        actions.settings.execute_one_by_one = nil
    end
end

local function changedActionKey(before, after, fallback_key)
    if fallback_key then return fallback_key end
    for k, v in pairs(after or {}) do
        if k ~= "settings" and (before == nil or before[k] ~= v) then
            return k
        end
    end
    for k, _ in pairs(before or {}) do
        if k ~= "settings" and (after == nil or after[k] == nil) then
            return k
        end
    end
end

local function actionLabel(binding, cfg)
    if binding.actions then
        for _, common in ipairs(cfg.common_actions) do
            if sameActions(binding.actions, common.actions) then
                return common.text
            end
        end
        if cfg.navigation then return "Nothing" end
        local dispatcher = getDispatcher()
        dispatcher:init()
        return dispatcher:menuTextFunc(binding.actions)
    end
    return "Nothing"
end

local VIRTUAL_KEY = 0x7fff -- KOReader reserves 10000 and up for system events.
local ACTION = "BluetoothControllerAction"
local bt_settings

local function getSettings()
    if not bt_settings then
        bt_settings = LuaSettings:open(SETTINGS_FILE)
    end
    return bt_settings
end

local LAYOUTS = {
    playstation_xbox = "PlayStation/Xbox",
    nintendo = "Nintendo",
    original = "Original A/B",
}

local function navigationLayout()
    local layout = getSettings():readSetting("navigation_layout")
    return LAYOUTS[layout] and layout or "original"
end

local function copyBindings(bindings)
    local copy = {}
    for _, b in ipairs(bindings or {}) do
        copy[#copy + 1] = {
            keycode = b.keycode,
            actions = copyTable(b.actions),
            scope = b.scope,
            device = b.device and copyTable(b.device) or nil,
        }
    end
    return copy
end

local function saveBindings(context, bindings)
    local cfg = CONTEXTS[context] or CONTEXTS.reader
    local settings = getSettings()
    settings:saveSetting("dpad_cleaned", true) -- also safe if returning to 2.2.7
    settings:saveSetting(cfg.file_setting, bindings)
    settings:flush()
end

local function migrateSettings()
    local settings = getSettings()
    local migrated = false

    for context, cfg in pairs(CONTEXTS) do
        if cfg.setting and not settings:readSetting(cfg.file_setting) then
            local saved = G_reader_settings:readSetting(cfg.setting)
            if not saved and cfg.legacy_setting then
                saved = G_reader_settings:readSetting(cfg.legacy_setting)
            end
            if saved then
                settings:saveSetting(cfg.file_setting, saved)
                migrated = true
            end
        end
    end

    -- Preserve the Android A/B behaviour of every existing installation.
    -- A new install starts with the bottom button for Select.
    if not settings:readSetting("navigation_layout") and not settings:readSetting("dpad_cleaned") then
        local fresh = true
        for _, cfg in pairs(CONTEXTS) do
            if settings:readSetting(cfg.file_setting) then fresh = false; break end
        end
        if fresh then
            settings:saveSetting("navigation_layout", "playstation_xbox")
            migrated = true
        end
    end
    if migrated then
        settings:saveSetting("dpad_cleaned", true)
        settings:flush()
    end
end

local function loadBindings(context)
    local cfg = CONTEXTS[context] or CONTEXTS.reader
    local settings = getSettings()
    local saved = settings:readSetting(cfg.file_setting)

    if saved then
        -- D-pad rows have no reliable origin marker. Keep all user data,
        -- including bindings first saved on an unconfigured installation.
        local changed = false
        for _, b in ipairs(saved) do
            changed = normalizeBinding(b) or changed
            Bindings.repairOrder(b.actions)
        end
        if changed then
            saveBindings(context, saved)
        end
        return saved
    end
    return copyBindings(cfg.default_bindings)
end

local function getCurrentContext(plugin)
    return plugin.ui and plugin.ui.document and "reader" or "filemanager"
end

local function setActiveContext(plugin, context)
    plugin._active_context = context
    BluetoothTurner._runtime_context = context
end

local function isPluginContextActive(plugin)
    return plugin._active_context == nil
        or BluetoothTurner._runtime_context == nil
        or plugin._active_context == BluetoothTurner._runtime_context
end

local KEY_NAMES = {
    [19]  = "D-Pad Up",   [20]  = "D-Pad Down", [21] = "D-Pad Left",
    [22]  = "D-Pad Right",[23]  = "D-Pad Center",
    [85]  = "Play/Pause", [86]  = "Pause",       [87] = "Next Track",
    [88]  = "Prev Track", [89]  = "Rewind",       [90] = "Fast Fwd",
    [91]  = "Mute",       [92]  = "Page Up",      [93] = "Page Down",
    [96]  = "Button A",   [97]  = "Button B",     [99] = "Button X",
    [100] = "Button Y",   [102] = "L1",           [103] = "R1",
    [104] = "L2", [105] = "R2", [106] = "L3", [107] = "R3",
    [108] = "Start", [109] = "Select", [110] = "Mode",
    [901] = "Right stick left", [902] = "Right stick right",
    [903] = "Right stick up", [904] = "Right stick down",
}

local function keycodeLabel(code)
    if not code then return "Tap to set..." end
    local name = KEY_NAMES[code]
    return name and (name .. " (" .. code .. ")") or ("Key " .. code)
end

-- Route a private event through the normal widget tree in both contexts.
-- Modal windows retain focus. No UIManager method or hardware key is replaced.
local function applyBindings(plugin)
    if not isPluginContextActive(plugin) then return end
    local bridge = Device.input.input.bt_configurator
    if not bridge then return end
    bridge.held = {}
    local context = plugin._active_context
    local base = Bindings.index(plugin._bindings_by_context[context] or {})
    bridge.lookup = Navigation.router(UIManager, base, loadBindings("menu"), loadBindings("toc"),
        loadBindings("plugins"), loadBindings("dialogs"), keycodeLabel, navigationLayout())
    Device.input.event_map_adapter[ACTION] = function(ev)
        if ev.value > 0 then return Event:new(ACTION, context, ev.value) end
    end
end

local function brightnessDirection(actions)
    if not actions or (actions.settings and actions.settings.show_as_quickmenu) then return end
    local name = actions.increase_frontlight and "increase_frontlight" or "decrease_frontlight"
    if type(actions[name]) ~= "number" or actions[name] <= 0 then return end
    -- Never repeat a macro that also turns pages or performs another action.
    for key in pairs(actions) do
        if key ~= name and key ~= "settings" then return end
    end
    return name == "increase_frontlight" and 1 or -1
end

local function repeatBrightness(bridge, held, context)
    if bridge.held[held.id] ~= held then return end
    if not bridge.canRepeat(held.id) then
        require("input_android_patched").reset(held.id)
        return
    end
    -- Only a delivered event may schedule the next tick. A modal stops the chain.
    UIManager:sendEvent(Event:new(ACTION, context, held.slot, held))
end

function BluetoothTurner:onBluetoothControllerAction(context, slot, repeating)
    if context ~= getCurrentContext(self) or context ~= BluetoothTurner._runtime_context then return end
    local binding = self._bindings_by_context[context][slot]
    if not binding then return end
    local bridge = Device.input.input.bt_configurator
    local direction = brightnessDirection(binding.actions)
    if repeating and (not direction or not bridge or bridge.held[repeating.id] ~= repeating) then return end
    local power = direction and Device:getPowerDevice()
    local before = power and power:frontlightIntensity()
    executeBinding(binding)
    if power and bridge then
        local level = power:frontlightIntensity()
        if level ~= before and ((direction > 0 and level < power.fl_max) or (direction < 0 and level > 0)) then
            for _, held in pairs(bridge.held) do
                if held.slot == slot and (held == repeating or not held.started) then
                    held.started = true
                    UIManager:scheduleIn(repeating and 0.18 or 0.45, repeatBrightness, bridge, held, context)
                end
            end
        end
    end
    return true
end

-- A button tied to one keyboard-mode device also names that device, since the same key from another
-- device does something else.
local function bindingLabel(binding)
    local label = keycodeLabel(binding.keycode)
    if binding.keycode and binding.scope == "device" and binding.device and binding.device.name then
        local name = binding.device.name
        if #name > 24 then name = require("util").fixUtf8(name:sub(1, 23), "") .. "…" end
        label = label .. " · " .. name
    end
    return label
end

function BluetoothTurner:init()
    local input = Device.input
    if not input.input.bt_configurator then
        local ok, err = pcall(function()
            assert(not input.event_map[VIRTUAL_KEY] and not input.event_map_adapter[ACTION],
                "controller event slot already used")
            require("input_android_patched").attach(input.input, VIRTUAL_KEY)
            input.event_map[VIRTUAL_KEY] = ACTION
        end)
        if not ok then logger.warn("Bluetooth Configurator input unavailable:", err) end
    end
    setActiveContext(self, getCurrentContext(self))
    migrateSettings()
    self._bindings_by_context = {
        reader = loadBindings("reader"),
        filemanager = loadBindings("filemanager"),
    }
    applyBindings(self)
    self:onDispatcherRegisterActions()
    self.ui.menu:registerToMainMenu(self)
end

function BluetoothTurner:onReaderReady()
    setActiveContext(self, "reader")
    applyBindings(self)
    self:backgroundUpdateCheck()
end

function BluetoothTurner:onCloseDocument()
    setActiveContext(self, "filemanager")
    applyBindings(self)
end

function BluetoothTurner:onRequestSuspend()
    if Device.input.input.bt_configurator then require("input_android_patched").reset() end
end

function BluetoothTurner:onResume()
    if Device.input.input.bt_configurator then require("input_android_patched").reset() end
    local context = getCurrentContext(self)
    if not (context == "filemanager" and BluetoothTurner._runtime_context == "reader") then
        setActiveContext(self, context)
    end
    applyBindings(self)
    self:backgroundUpdateCheck()
end

function BluetoothTurner:backgroundUpdateCheck()
    if G_reader_settings:isFalse("bt_configurator_auto_update") then return end
    Updater.checkBackground(function(ver)
        local Notification = require("ui/widget/notification")
        Notification:notify("Bluetooth Configurator update available: v" .. ver,
            Notification.SOURCE_ALWAYS_SHOW)
    end)
end

function BluetoothTurner:addToMainMenu(menu_items)
    menu_items.bluetooth_configurator = {
        sorting_hint = "tools",
        text = "Bluetooth Configurator",
        callback = function() self:showSettings() end,
    }
end

function BluetoothTurner:onDispatcherRegisterActions()
    local dispatcher = getDispatcher()
    dispatcher:registerAction("bluetooth_configurator_open", {
        category = "none",
        event = "BluetoothConfiguratorOpen",
        title = "Open Bluetooth Configurator",
        general = true,
    })
end

function BluetoothTurner:onBluetoothConfiguratorOpen()
    self:showSettings()
    return true
end

function BluetoothTurner:showInputDiagnostics(edit_context)
    local InfoMessage = require("ui/widget/infomessage")
    local Notification = require("ui/widget/notification")
    local TextViewer = require("ui/widget/textviewer")
    local input = Device.input.input.bt_configurator

    if not input or not input.supports_input_debug then
        UIManager:show(InfoMessage:new{
            text = "Input diagnostics are unavailable because the Bluetooth Configurator input backend did not load. Restart KOReader and try again.",
        })
        return
    end

    local events = {}
    local devices = {}
    local last_signature
    local viewer
    local active, listening = true, true
    local back_down = {}
    local refresh_scheduled = false

    local function formatSource(source)
        return string.format("0x%08X", source or 0)
    end

    local axis_names = {
        [0] = "X", [1] = "Y", [2] = "PRESSURE", [3] = "SIZE",
        [4] = "TOUCH_MAJOR", [5] = "TOUCH_MINOR", [6] = "TOOL_MAJOR",
        [7] = "TOOL_MINOR", [8] = "ORIENTATION", [9] = "VSCROLL",
        [10] = "HSCROLL", [11] = "Z", [12] = "RX", [13] = "RY",
        [14] = "RZ", [15] = "HAT_X", [16] = "HAT_Y",
        [17] = "LTRIGGER", [18] = "RTRIGGER", [19] = "THROTTLE",
        [20] = "RUDDER", [21] = "WHEEL", [22] = "GAS", [23] = "BRAKE",
        [24] = "DISTANCE", [25] = "TILT", [26] = "SCROLL",
        [27] = "RELATIVE_X", [28] = "RELATIVE_Y",
    }
    for axis = 32, 47 do
        axis_names[axis] = "GENERIC_" .. (axis - 31)
    end

    local function buildReport()
        local status = listening and "LISTENING" or "STOPPED"
        local hint = listening and "Hold Android B (97) for 1.5 s and release to review." or "Use the Dialogs controls to review the report."
        local report = "Plugin version: " .. PLUGIN_VERSION
            .. "\nStatus: " .. status .. " (" .. #events .. " event samples)\n" .. hint .. "\n\n"
            .. "CONTROLLER / DEVICE\n"
        local device_lines = {}
        for _, info in pairs(devices) do
            device_lines[#device_lines + 1] = string.format(
                "Device %d: %s\nVendor/Product: %d (0x%04X) / %d (0x%04X)\n"
                    .. "Descriptor: %s\nSources: %s  Keyboard type: %d  Virtual: %s",
                info.id or -1,
                info.name or "unknown",
                info.vendor_id or 0, info.vendor_id or 0,
                info.product_id or 0, info.product_id or 0,
                info.descriptor or "unknown",
                formatSource(info.sources),
                info.keyboard_type or 0,
                info.is_virtual and "yes" or "no")
        end
        if #device_lines == 0 then
            report = report .. "Waiting for the first controller event...\n"
        else
            table.sort(device_lines)
            report = report .. table.concat(device_lines, "\n\n") .. "\n"
        end
        report = report .. "\nBUTTON / AXIS EVENTS\n"
        if #events == 0 then
            return report .. "Waiting for controller input..."
        end
        return report .. table.concat(events, "\n\n")
    end

    local function stopDiagnostics(return_to_settings)
        if not active then return end
        active = false
        input.debug_callback = nil
        require("input_android_patched").reset()
        if viewer then UIManager:close(viewer) end
        if return_to_settings then self:showInfoPanel(edit_context) end
    end

    local function scheduleRefresh()
        if refresh_scheduled or not active then return end
        refresh_scheduled = true
        UIManager:scheduleIn(0.2, function()
            refresh_scheduled = false
            if active and viewer then
                viewer.text = buildReport()
                viewer:reinit()
                UIManager:setDirty(viewer, "full")
            end
        end)
    end

    local action_names = { [0] = "DOWN", [1] = "UP", [2] = "MOVE", [3] = "CANCEL" }
    require("input_android_patched").reset()
    input.debug_callback = function(event)
        if event.device_info then
            devices[event.device_info.id or event.device_id or -1] = event.device_info
        end
        local line
        if event.kind == "key" then
            -- During capture even B is a sample. Only switch to report
            -- navigation on release, so a held key cannot dismiss the viewer.
            if event.keycode == 97 and event.repeat_count == 0 then
                local id = event.device_id
                local start = back_down[id]
                if event.action == 0 then
                    back_down[id] = event.time_ns
                elseif event.action == 1 then
                    back_down[id] = nil
                    if start and event.time_ns - start >= 1500000000 then
                        UIManager:nextTick(function()
                            if not active or UIManager:getNthTopWidget() ~= viewer then return end
                            listening = false
                            input.debug_callback = nil
                            require("input_android_patched").reset()
                            scheduleRefresh()
                        end)
                    end
                end
            end
            line = string.format(
                "KEY %-4s  keycode=%d  scan=%d\nsource=%s  device=%d  repeat=%d",
                action_names[event.action] or tostring(event.action),
                event.keycode or -1,
                event.scancode or -1,
                formatSource(event.source),
                event.device_id or -1,
                event.repeat_count or 0)
        elseif event.kind == "motion" then
            local axes = {}
            for _, axis in ipairs(event.axes or {}) do
                axes[#axes + 1] = string.format("%d(%s)=%.3f",
                    axis.axis, axis_names[axis.axis] or "UNKNOWN", axis.value)
            end
            line = string.format(
                "MOTION %-6s  source=%s  device=%d\naxes: %s",
                action_names[event.action] or tostring(event.action),
                formatSource(event.source),
                event.device_id or -1,
                #axes > 0 and table.concat(axes, ", ") or "none")
        end

        -- Motion devices can send many identical samples. One copy contains
        -- everything needed for a support screenshot.
        if line and line ~= last_signature then
            last_signature = line
            table.insert(events, 1, line)
            if #events > 50 then table.remove(events) end
            scheduleRefresh()
        end
    end

    viewer = TextViewer:new{
        title = "Controller Input Report",
        text = buildReport(),
        text_type = "code",
        show_menu = false,
        add_default_buttons = false,
        buttons_table = {
            {
                {
                    text = "Copy",
                    callback = function()
                        Device.input.setClipboardText(buildReport())
                        UIManager:show(Notification:new{
                            text = "Report copied to clipboard.",
                        })
                    end,
                },
                {
                    text = "Clear",
                    callback = function()
                        events = {}
                        devices = {}
                        last_signature = nil
                        scheduleRefresh()
                    end,
                },
            },
            {
                {
                    text = "Back",
                    callback = function() stopDiagnostics(true) end,
                },
                {
                    text = "Close",
                    callback = function() stopDiagnostics(false) end,
                },
            },
        },
    }
    local textViewerOnClose = viewer.onClose
    viewer.onClose = function(self_viewer)
        if active then
            active = false
            input.debug_callback = nil
            require("input_android_patched").reset()
        end
        return textViewerOnClose(self_viewer)
    end
    UIManager:show(viewer)
end

function BluetoothTurner:showInfoPanel(edit_context, position)
    local TitleBar = require("ui/widget/titlebar")
    local ButtonTable = require("ui/widget/buttontable")
    local CenterContainer = require("ui/widget/container/centercontainer")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local MovableContainer = require("ui/widget/container/movablecontainer")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local GestureRange = require("ui/gesturerange")
    local Blitbuffer = require("ffi/blitbuffer")
    local Size = require("ui/size")
    local Geom = require("ui/geometry")

    local screen_w = Device.screen:getWidth()
    local screen_h = Device.screen:getHeight()
    local sw = screen_w - 2 * Size.border.window
    local sh = screen_h - 2 * Size.border.window
    local panel_w = sw - 2 * Size.padding.button
    local debug_button_w = math.floor(panel_w * 0.18)
    local back_button_w = panel_w - Size.line.medium - debug_button_w

    local panel

    local title_bar = TitleBar:new{
        width = panel_w,
        align = "center",
        with_bottom_line = true,
        title = "Bluetooth Configurator",
    }

    local layout = navigationLayout()
    local function chooseLayout()
        local picker
        local function choice(id, hint)
            return {{
                text = (layout == id and "✓ " or "") .. LAYOUTS[id] .. " · " .. hint,
                callback = function()
                    UIManager:close(picker)
                    if id == layout then return end
                    local settings = getSettings()
                    settings:saveSetting("navigation_layout", id)
                    settings:flush()
                    applyBindings(self)
                    UIManager:close(panel)
                    self:showInfoPanel(edit_context, {2, 1})
                end,
            }}
        end
        picker = require("ui/widget/buttondialog"):new{
            title = "Select / Back in navigation",
            buttons = {
                choice("playstation_xbox", "Bottom / Right"),
                choice("nintendo", "Right / Bottom"),
                choice("original", "Android A / B"),
            },
        }
        UIManager:show(picker)
    end

    local button_table = ButtonTable:new{
        width = panel_w,
        buttons = {
            {{ text = "Version: " .. PLUGIN_VERSION .. " (fork)", callback = function() end }},
            {{ text = "Button layout · " .. LAYOUTS[layout], callback = chooseLayout }},
            {{ text = "Check for Updates", callback = function() self:checkForUpdates() end }},
            {{ text = "Check for updates on wake: " .. (G_reader_settings:isFalse("bt_configurator_auto_update") and "Off" or "On"),
               callback = function()
                if G_reader_settings:isFalse("bt_configurator_auto_update") then
                    G_reader_settings:delSetting("bt_configurator_auto_update")
                else
                    G_reader_settings:saveSetting("bt_configurator_auto_update", false)
                end
                UIManager:close(panel)
                self:showInfoPanel(edit_context)
            end }},
            {{ text = "GitHub Page",       callback = function()
                local url = "https://github.com/" .. GITHUB_REPO
                if Device:canOpenLink() then
                    Device:openLink(url)
                else
                    local InfoMessage = require("ui/widget/infomessage")
                    UIManager:show(InfoMessage:new{ text = url })
                end
            end }},
            {
                {
                    -- Font Awesome's bug/debug symbol.
                    text = "\xEF\x86\x88",
                    width = debug_button_w,
                    callback = function()
                        UIManager:close(panel)
                        self:showInputDiagnostics(edit_context)
                    end,
                },
                {
                    text = "Back",
                    width = back_button_w,
                    callback = function()
                        UIManager:close(panel)
                        self:showSettings(edit_context)
                    end,
                },
            },
        },
        zero_sep = false,
    }

    local frame = FrameContainer:new{
        radius = Size.radius.window,
        padding = 0,
        padding_top = 0,
        padding_bottom = 0,
        margin = 0,
        bordersize = Size.border.window,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            title_bar,
            button_table,
        },
    }

    local movable = MovableContainer:new{ frame }

    panel = InputContainer:new{
        ges_events = {
            TapClose = {
                GestureRange:new{
                    ges = "tap",
                    range = Geom:new{ x = 0, y = 0, w = screen_w, h = sh },
                }
            }
        },
        CenterContainer:new{
            dimen = Geom:new{ x = 0, y = 0, w = screen_w, h = sh },
            movable,
        }
    }

    function panel:onTapClose(_, ges)
        if ges.pos:notIntersectWith(movable.dimen) then
            UIManager:close(self)
        end
        return true
    end

    Dialogs.showPanel(UIManager, panel, {
        buttons = button_table,
        dismiss = function(action)
            UIManager:close(panel)
            if action == "back" then self:showSettings(edit_context) end
        end,
    }, position)
end

function BluetoothTurner:checkForUpdates()
    Updater.check()
end

function BluetoothTurner:showSettings(edit_context, position)
    local TitleBar = require("ui/widget/titlebar")
    local ButtonTable = require("ui/widget/buttontable")
    local CenterContainer = require("ui/widget/container/centercontainer")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local MovableContainer = require("ui/widget/container/movablecontainer")
    local ScrollableContainer = require("ui/widget/container/scrollablecontainer")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local GestureRange = require("ui/gesturerange")
    local Blitbuffer = require("ffi/blitbuffer")
    local Size = require("ui/size")
    local Geom = require("ui/geometry")
    local InfoMessage = require("ui/widget/infomessage")
    local Menu = require("ui/widget/menu")

    local screen_w = Device.screen:getWidth()
    local screen_h = Device.screen:getHeight()
    local sw = screen_w - 2 * Size.border.window
    local sh = screen_h - 2 * Size.border.window
    local sep_w = Size.line.medium
    local btn_w = sw - 2 * Size.padding.button
    local col_key = math.floor((btn_w - 2 * sep_w) * 0.44)
    local col_act = math.floor((btn_w - 2 * sep_w) * 0.44)
    local col_del = btn_w - 2 * sep_w - col_key - col_act
    setActiveContext(self, getCurrentContext(self))
    self._bindings_by_context.reader = loadBindings("reader")
    self._bindings_by_context.filemanager = loadBindings("filemanager")
    applyBindings(self)

    edit_context = edit_context or self._active_context
    local context_cfg = CONTEXTS[edit_context]
    local bindings = context_cfg.navigation and loadBindings(edit_context) or self._bindings_by_context[edit_context]
    local common_actions = context_cfg.common_actions
    local pair = context_cfg.navigation and Navigation.layoutPair(bindings, navigationLayout())
    local function keyLabel(i)
        if pair and i == pair.bottom then return "Bottom button" end
        if pair and i == pair.right then return "Right button" end
        return bindingLabel(bindings[i])
    end

    local dialog

    local function refresh(target)
        UIManager:close(dialog)
        self:showSettings(edit_context, target)
    end

    local function saveCurrentBindings()
        saveBindings(edit_context, bindings)
    end

    local function chooseNavigation(binding, row_index)
        local picker
        local choices = {}
        local function add(text, actions)
            choices[#choices + 1] = {{
                text = (sameActions(binding.actions, actions) and "✓ " or "") .. text,
                callback = function()
                    UIManager:close(picker)
                    binding.actions = copyTable(actions)
                    saveCurrentBindings()
                    refresh({row_index + 1, 2})
                end,
            }}
        end
        for _, option in ipairs(common_actions) do add(option.text, option.actions) end
        add("Nothing", {})
        picker = require("ui/widget/buttondialog"):new{
            title = context_cfg.label .. " · " .. keyLabel(row_index),
            buttons = choices,
        }
        UIManager:show(picker)
    end

    local function showActionPicker(row_index)
        local gettext = require("gettext")
        local lower = require("util").stringLower
        local dispatcher = getDispatcher()
        dispatcher:init()
        local picker_state = { updated = false }
        local binding = bindings[row_index]
        binding.actions = binding.actions or legacyActionToDispatcher(binding.action)
        binding.action = nil
        local picker_binding = { actions = copyTable(binding.actions) }
        local function saveSelection()
            Bindings.repairOrder(picker_binding.actions)
            binding.actions = copyTable(picker_binding.actions)
            saveCurrentBindings()
            applyBindings(self)
        end

        local item_table = {}
        dispatcher:addSubMenu(picker_state, item_table, picker_binding, "actions")

        -- Match the localized dispatcher titles in KOReader's active language.
        local function isExcludedCategory(text)
            return edit_context == "filemanager" and (text == gettext("Reader")
                or text == gettext("Reflowable documents (epub, fb2, txt…)")
                or text == gettext("Fixed layout documents (pdf, djvu, pics…)"))
        end
        local filtered_item_table = {}
        for i, entry in ipairs(item_table) do
            if item_table.max_per_page and i > item_table.max_per_page then break end
            if (i == 1 or entry.sub_item_table) and not isExcludedCategory(entry.text) then
                filtered_item_table[#filtered_item_table + 1] = entry
            end
        end
        item_table = filtered_item_table

        table.insert(item_table, 1, {
            text = "Clear Selected Action(s)",
            keep_menu_open = true,
            callback = function(touchmenu_instance)
                picker_binding.actions = {}
                picker_state.updated = true
                if touchmenu_instance then touchmenu_instance:updateItems() end
            end,
        })

        -- One-tap shortcuts for the actions people are most likely to bind a
        -- button to, so they don't have to hunt through General/Device/Reader
        -- (also covers page turning, which dispatcher only exposes as a single
        -- "Turn pages" action with a numeric arg requiring a value picker).
        local function makeCommonActionItem(common)
            return {
                text = common.text,
                bt_common = true,
                checked_func = function()
                    return containsActions(picker_binding.actions, common.actions)
                end,
                callback = function(touchmenu_instance)
                    picker_binding.actions = copyTable(common.actions)
                    picker_state.updated = true
                    if touchmenu_instance then touchmenu_instance:updateItems() end
                end,
                hold_callback = function(touchmenu_instance)
                    local actions = picker_binding.actions
                    if containsActions(actions, common.actions) then
                        removeActions(actions, common.actions)
                    else
                        for k, v in pairs(common.actions) do
                            Bindings.addAction(actions, k, v)
                        end
                    end
                    picker_state.updated = true
                    if touchmenu_instance then touchmenu_instance:updateItems() end
                end,
            }
        end
        local common_sub_items = {}
        for _, common in ipairs(common_actions) do
            common_sub_items[#common_sub_items + 1] = makeCommonActionItem(common)
        end
        table.insert(item_table, 3, {
            text = "Common Actions",
            sub_item_table = common_sub_items,
        })

        -- Next/Previous Page also get a spot inside Reader, since that's where
        -- people familiar with dispatcher's own categories would look for them.
        if edit_context == "reader" then
            for _, entry in ipairs(item_table) do
                if entry.text == gettext("Reader") and entry.sub_item_table then
                    table.insert(entry.sub_item_table, 1, makeCommonActionItem(READER_COMMON_ACTIONS[2]))
                    table.insert(entry.sub_item_table, 1, makeCommonActionItem(READER_COMMON_ACTIONS[1]))
                    break
                end
            end
        end

        -- The plain Menu widget (unlike TouchMenu) doesn't render checked_func
        -- at all, so nothing marked which category -- or which action inside
        -- it -- is currently selected. Surface it as a checkmark on the right.
        local function addCheckmark(entry)
            if entry.checked_func and entry.mandatory == nil and entry.mandatory_func == nil then
                entry.mandatory_func = function()
                    return entry.checked_func() and "✓" or ""
                end
            end
        end

        local flat_items = {}
        for _, entry in ipairs(item_table) do
            addCheckmark(entry)
            if entry.sub_item_table then
                for _, sub in ipairs(entry.sub_item_table) do
                    addCheckmark(sub)
                    flat_items[#flat_items + 1] = sub
                end
            end
        end

        local picker
        local function addBackItem(sub_item_table)
            if sub_item_table[1] and sub_item_table[1].bt_configurator_back_item then return end
            table.insert(sub_item_table, 1, {
                text = "← Back",
                keep_menu_open = true,
                bt_configurator_back_item = true,
                callback = function() picker:btBack() end,
            })
        end

        local function doSearch(query)
            picker.item_table_stack = {}
            query = lower(query or "")
            if query == "" then
                picker:switchItemTable("Select Action", item_table)
                return
            end
            local results = {}
            for _, item in ipairs(flat_items) do
                local text = item.text or (item.text_func and item.text_func()) or ""
                if lower(tostring(text)):find(query, 1, true) then
                    results[#results + 1] = item
                end
            end
            if #results == 0 then
                results = {{ text = "No actions found" }}
            end
            table.insert(results, 1, {
                text = "← Back to categories",
                keep_menu_open = true,
                callback = function() doSearch("") end,
            })
            picker:switchItemTable('Search: "' .. query .. '"', results)
        end

        item_table[#item_table + 1] = {
            text = "Search actions…",
            keep_menu_open = true,
            callback = function() picker:onLeftButtonTap() end,
        }
        picker = Menu:new{
            bt_action_picker = true,
            title = "Select Action",
            item_table = item_table,
            width = screen_w,
            height = screen_h,
            is_popout = false,
            is_borderless = true,
            covers_fullscreen = true,
            title_bar_left_icon = "appbar.search",
        }
        -- Dispatcher's item callbacks are written for TouchMenu, which invokes
        -- callback(touchmenu_instance) and expands sub_item_table_func for
        -- variant pickers (e.g. "Set highlight action"). The plain Menu widget
        -- calls item.callback() with no argument and ignores sub_item_table_func
        -- entirely, so selecting most actions silently did nothing. Mirror
        -- TouchMenu:onMenuSelect's logic here instead.
        picker.onMenuSelect = function(self_menu, item)
            local sub_item_table = item.sub_item_table_func and item.sub_item_table_func() or item.sub_item_table
            if sub_item_table then
                for _, sub in ipairs(sub_item_table) do
                    addCheckmark(sub)
                end
                addBackItem(sub_item_table)
                self_menu.item_table.title = self_menu.title
                table.insert(self_menu.item_table_stack, self_menu.item_table)
                self_menu:switchItemTable(item.text, sub_item_table)
                return true
            end
            if item.callback then
                if item.keep_menu_open then
                    item.callback(self_menu)
                    self_menu:updateItems()
                    return true
                end
                -- Dispatcher calls updateItems on confirmation, including when
                -- the number picker completes after onMenuSelect has returned.
                -- A cancelled dialog never commits its pending replacement.
                local before = {}
                for k, v in pairs(picker_binding.actions) do before[k] = v end
                local committed = false
                local function replaceSelection()
                    if committed or item.bt_common or not next(picker_binding.actions) then return end
                    committed = true
                    local actions = picker_binding.actions
                    local key = changedActionKey(before, actions, item.key)
                    if not key and item.checked_func then
                        -- Reapplying the same numeric value has no diff. Ask
                        -- the dispatcher's predicate which action was selected.
                        for k, v in pairs(actions) do
                            if k ~= "settings" then
                                picker_binding.actions = { [k] = v }
                                if item.checked_func() then key = k; break end
                            end
                        end
                        picker_binding.actions = actions
                    end
                    if key and actions[key] == nil then actions[key] = before[key] end
                    keepOnlyAction(actions, key)
                end
                local depth = #UIManager._window_stack
                item.callback({ updateItems = function()
                    replaceSelection()
                    self_menu:updateItems()
                end })
                if #UIManager._window_stack == depth then
                    replaceSelection()
                    self_menu:onClose()
                end
            end
            return true
        end
        picker.onMenuHold = function(self_menu, item)
            if item.callback and not (item.sub_item_table_func or item.sub_item_table) then
                -- Numeric hold_callback only removes. Open its value picker
                -- when adding the action and leave the existing set intact.
                if item.hold_callback and (not item.checked_func or item.checked_func() or item.bt_common) then
                    item.hold_callback(self_menu)
                else
                    item.callback(self_menu)
                end
                saveSelection()
                picker_state.updated = true
                self_menu:updateItems()
            end
            return true
        end
        picker.onLeftButtonTap = function()
            local InputDialog = require("ui/widget/inputdialog")
            local search_dialog
            local function updateLiveSearch()
                if search_dialog then
                    doSearch(search_dialog:getInputText())
                end
            end
            search_dialog = InputDialog:new{
                title = "Search actions",
                input_hint = "Type to filter...",
                edited_callback = updateLiveSearch,
                buttons = {{
                    {
                        id = "close",
                        text = "Close",
                        callback = function() UIManager:close(search_dialog) end,
                    },
                    {
                        text = "Clear",
                        callback = function()
                            search_dialog:setInputText("", true, false)
                            doSearch("")
                        end,
                    },
                }},
            }
            function search_dialog:onTap(_, ges)
                if ges.pos:notIntersectWith(self.dialog_frame.dimen) then
                    UIManager:close(self)
                    return true
                end
                return InputDialog.onTap(self, nil, ges)
            end
            UIManager:show(search_dialog)
            search_dialog:onShowKeyboard()
            updateLiveSearch()
        end
        function picker:btBack()
            if #self.item_table_stack > 0 then
                local parent = table.remove(self.item_table_stack)
                self:switchItemTable(parent.title or "Select Action", parent)
            elseif self.item_table ~= item_table then
                doSearch("")
            else
                self:onClose()
            end
        end
        picker.onClose = function(self_menu)
            UIManager:close(picker)
            if picker_state.updated then saveSelection() end
            UIManager:scheduleIn(0, function()
                self:showSettings(edit_context, {row_index + 1, 2})
            end)
            return true
        end
        picker.onCloseAllMenus = picker.onClose
        UIManager:show(picker)
    end

    local function startCapture(row_index)
        local bridge = Device.input.input.bt_configurator
        if not bridge then
            UIManager:show(InfoMessage:new{ text = "Controller input unavailable on this KOReader build." })
            return
        end
        local msg, captured
        local function returnToKey()
            self:showSettings(edit_context, {row_index + 1, 1})
        end
        local hint = "Press a button on your Bluetooth device..."
        if pair and (row_index == pair.bottom or row_index == pair.right) then
            hint = hint .. "\nCustom bindings use Android button codes in this tab."
        end
        msg = InfoMessage:new{
            text = hint,
            timeout = 10,
            dismiss_callback = function()
                bridge.capture_callback = nil
                if not captured and isPluginContextActive(self) then
                    UIManager:nextTick(returnToKey)
                end
            end,
        }
        UIManager:show(msg)
        bridge.held = {}
        bridge.capture_callback = function(code, info)
            -- Rebuild widgets only after Android has finished dispatching this event.
            captured = true
            UIManager:nextTick(function()
                UIManager:close(msg)
                if not isPluginContextActive(self) then return end
                local button = Bindings.button(code, info)
                local other = Bindings.conflict(bindings, row_index, button)
                local function assign()
                    Bindings.assign(bindings, row_index, button, other)
                    saveCurrentBindings()
                    returnToKey()
                end
                if not other then return assign() end
                local swapping = bindings[row_index].keycode ~= nil
                UIManager:show(require("ui/widget/confirmbox"):new{
                    text = bindingLabel(button) .. " is already assigned to "
                        .. actionLabel(bindings[other], context_cfg) .. ". "
                        .. (swapping and "Swap buttons?" or "Move this button to the new row?"),
                    ok_text = swapping and "Swap" or "Move",
                    ok_callback = assign,
                    cancel_callback = returnToKey,
                })
            end)
        end
    end

    local tabs, active_tab = {}, 1
    for tab, context in ipairs{ self._active_context, "menu", "toc", "plugins", "dialogs" } do
        if context == edit_context then active_tab = tab end
        local label = context == "toc" and "Contents" or context == "filemanager" and "Files" or CONTEXTS[context].label
        tabs[#tabs + 1] = {
            text = (edit_context == context and "✓ " or "") .. label,
            callback = function()
                if context == edit_context then return end
                UIManager:close(dialog)
                self:showSettings(context, {1, tab})
            end,
        }
    end
    local buttons = { tabs }
    if not Device.input.input.bt_configurator then
        buttons[#buttons + 1] = {{ text = "Controller input unavailable on this build", enabled = false }}
    end

    for i, binding in ipairs(bindings) do
        local idx = i
        local function removeBinding()
            table.remove(bindings, idx)
            saveCurrentBindings()
            refresh({math.min(idx, #bindings) + 1, 1})
        end
        buttons[#buttons + 1] = {
            {
                text = keyLabel(idx),
                width = col_key,
                callback = function()
                    UIManager:close(dialog)
                    startCapture(idx)
                end,
            },
            {
                text = actionLabel(binding, context_cfg),
                width = col_act,
                callback = function()
                    if context_cfg.navigation then return chooseNavigation(binding, idx) end
                    UIManager:close(dialog)
                    showActionPicker(idx)
                end,
            },
            {
                text = "\xEF\x87\xB8",
                width = col_del,
                callback = removeBinding,
                gamepad_callback = function()
                    UIManager:show(require("ui/widget/confirmbox"):new{
                        text = "Remove " .. keyLabel(idx) .. " from " .. context_cfg.label .. "?",
                        ok_text = "Remove",
                        ok_callback = removeBinding,
                    })
                end,
            },
        }
    end

    if edit_context == "filemanager" then
        buttons[#buttons + 1] = {{
            text = "File navigation · Menu bindings",
            callback = function()
                UIManager:close(dialog)
                self:showSettings("menu", {1, 2})
            end,
        }}
    end
    if context_cfg.navigation then
        buttons[#buttons + 1] = {{
            text = "Reset " .. context_cfg.label .. " bindings",
            callback = function()
                UIManager:show(require("ui/widget/confirmbox"):new{
                    text = "Replace " .. context_cfg.label .. " bindings with the defaults?",
                    ok_text = "Reset",
                    ok_callback = function()
                        bindings = copyBindings(context_cfg.default_bindings)
                        saveCurrentBindings()
                        refresh()
                    end,
                })
            end,
        }}
    end

    buttons[#buttons + 1] = {
        {
            text = "+ Add Binding",
            callback = function()
                bindings[#bindings + 1] = { keycode = nil, actions = {} }
                saveCurrentBindings()
                refresh({#bindings + 1, 1})
            end,
        },
        {
            text = "Close",
            callback = function() UIManager:close(dialog) end,
        },
    }

    local function showInfo()
        UIManager:close(dialog)
        self:showInfoPanel(edit_context)
    end
    local title_bar = TitleBar:new{
        width = sw - 2 * Size.padding.button,
        align = "center",
        with_bottom_line = true,
        title = "Bluetooth Configurator",
        right_icon = "appbar.settings",
        right_icon_tap_callback = showInfo,
    }

    local button_table = ButtonTable:new{
        width = sw - 2 * Size.padding.button,
        buttons = buttons,
        zero_sep = false,
    }

    local title_h = title_bar:getSize().h
    local btn_h = button_table:getSize().h
    local content
    local scrollable
    if btn_h > sh - title_h then
        -- The scrollbar takes its width from the list: narrow the button and
        -- action columns to match, so the delete column stays fully visible.
        local bar_w = ScrollableContainer:getScrollbarWidth()
        for _, row in ipairs(buttons) do
            if row ~= tabs and #row == 3 then
                row[1].width = col_key - math.floor(bar_w / 2)
                row[2].width = col_act - (bar_w - math.floor(bar_w / 2))
            end
        end
        button_table:free()
        button_table = ButtonTable:new{
            width = btn_w - bar_w,
            buttons = buttons,
            zero_sep = false,
        }
        button_table:setupGridScrollBehaviour()
        scrollable = ScrollableContainer:new{
            step_scroll_grid = button_table:getStepScrollGrid(),
            dimen = Geom:new{ w = btn_w, h = sh - title_h },
            button_table,
        }
        content = scrollable
    else
        content = button_table
    end

    local frame = FrameContainer:new{
        radius = Size.radius.window,
        padding = 0,
        padding_top = 0,
        padding_bottom = 0,
        margin = 0,
        bordersize = Size.border.window,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            title_bar,
            content,
        },
    }

    local movable = MovableContainer:new{ frame }

    dialog = InputContainer:new{
        ges_events = {
            TapClose = {
                GestureRange:new{
                    ges = "tap",
                    range = Geom:new{ x = 0, y = 0, w = screen_w, h = sh },
                }
            }
        },
        CenterContainer:new{
            dimen = Geom:new{ x = 0, y = 0, w = screen_w, h = sh },
            movable,
        }
    }

    function dialog:onTapClose(_, ges)
        if ges.pos:notIntersectWith(movable.dimen) then
            UIManager:close(self)
        end
        return true
    end

    if scrollable then
        -- ScrollableContainer needs both to repaint when scrolled
        scrollable.show_parent = dialog
        dialog.cropping_widget = scrollable
    end
    Dialogs.showPanel(UIManager, dialog, {
        buttons = button_table,
        dismiss = function() UIManager:close(dialog) end,
        info = showInfo,
        active_tab = active_tab,
        tab = function(delta) tabs[(active_tab - 1 + delta) % #tabs + 1].callback() end,
    }, position)
end

return BluetoothTurner
