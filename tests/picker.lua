-- Exercise the plugin's actual menu callbacks. Dispatcher numeric actions write
-- to the shared table only when the separate SpinWidget is confirmed.
return function(test)
    local plugin = require("main")
    local ui = require("ui/uimanager")
    local device = require("device")
    local dispatcher = require("dispatcher")
    local instance = setmetatable({
        ui = { document = {}, menu = {registerToMainMenu=function() end} },
        _bindings_by_context = {},
    }, { __index = plugin })
    local buttons
    function ui:show(w) table.insert(self._window_stack, { widget = w }) end
    function ui:getNthTopWidget() return self._window_stack[#self._window_stack].widget end
    function ui:close(w)
        assert(table.remove(self._window_stack).widget == w)
    end
    function ui:scheduleIn(delay, fn) if delay == 0 then fn() end end
    function ui:nextTick(fn) fn() end
    function ui:topdown_widgets_iter()
        local i = #self._window_stack + 1
        return function()
            i = i - 1
            if i > 0 then return self._window_stack[i].widget end
        end
    end
    function ui:setDirty(w) assert(w == self:getNthTopWidget()) end
    local function new(class, t)
        t.getSize = function() return { h = 100 } end
        t.updateItems = function() end
        if t.buttons then
            buttons = t.buttons
            t.buttons_layout = {}
            if class == package.loaded["ui/widget/buttondialog"] then
                t.buttontable = {buttons=t.buttons, buttons_layout=t.buttons_layout}
                function t:onClose() ui:close(self) end
            end
            for y, row in ipairs(buttons) do
                t.buttons_layout[y] = {}
                for x, entry in ipairs(row) do
                    t.buttons_layout[y][x] = {
                        enabled = entry.enabled ~= false, callback = entry.callback,
                        onFocus = function(b) b.highlight = true end,
                        onUnfocus = function(b) b.highlight = false end,
                    }
                end
            end
        end
        if t.bt_action_picker then
            t.item_table_stack = {}
            function t:switchItemTable(title, items)
                self.title, self.item_table = title, items
                self.layout, self.selected = {}, {x=1,y=1}
                for i, entry in ipairs(items) do self.layout[i] = {{menu=self, entry=entry}} end
            end
            function t:moveFocusTo(x, y)
                self.selected = {x=x, y=y}
                return true
            end
            t:switchItemTable(t.title, t.item_table)
        end
        return setmetatable(t, class)
    end
    for _, name in ipairs{ "titlebar", "buttontable", "container/centercontainer", "container/framecontainer",
        "container/movablecontainer", "container/scrollablecontainer", "verticalgroup", "infomessage", "menu", "buttondialog", "confirmbox" } do
        package.loaded["ui/widget/" .. name] = { new = new }
    end
    require("ui/widget/container/inputcontainer").new = new
    package.loaded["ui/gesturerange"] = { new = new }
    package.loaded["ui/geometry"] = { new = new }
    package.loaded["ui/size"] = { border = { window = 1 }, padding = { button = 1 }, line = { medium = 1 }, radius = { window = 0 } }
    package.loaded["ffi/blitbuffer"] = {}
    package.loaded.gettext = function(v) return v end
    package.loaded.util = { stringLower = string.lower }
    device.screen = { getWidth = function() return 1200 end, getHeight = function() return 1600 end }
    function dispatcher:menuTextFunc() return "action" end
    function dispatcher:addSubMenu(caller, menu, location, settings)
        local k = "increase_frontlight"
        local item = {
            checked_func = function() return location[settings][k] ~= nil end,
            callback = function(menu_instance)
                ui:show{ callback = function(spin)
                    local actions = location[settings]
                    actions[k] = spin.value
                    if actions.page_jmp then actions.settings = { order = { "page_jmp", k } } end
                    caller.updated = true
                    menu_instance:updateItems()
                end }
            end,
            hold_callback = function(menu_instance)
                location[settings][k] = nil
                caller.updated = true
                menu_instance:updateItems()
            end,
        }
        menu[1] = { text = "Nothing" }
        menu[2] = { text = "Screen", sub_item_table = {item} }
    end
    local function picker(actions)
        ui._window_stack = {}
        local store = require("luasettings"):open()
        store.bindings_reader = {{ keycode = 19, actions = actions }}
        instance:showSettings()
        buttons[2][2].callback()
        local menu = ui:getNthTopWidget()
        return menu, store.bindings_reader[1], menu.item_table[4].sub_item_table[1], menu.item_table[3].sub_item_table[1]
    end
    local function confirm(value)
        local spin = ui:getNthTopWidget()
        spin.value = value
        spin.callback(spin)
        ui:close(spin)
    end
    test("confirming brightness replaces a page action even when the value is unchanged", function()
        for _, old in ipairs{ { page_jmp = 1 }, { page_jmp = 1, increase_frontlight = 3 } } do
            local menu, row, brightness = picker(old)
            menu:onMenuSelect(brightness)
            confirm(3)
            menu:onClose()
            assert(row.actions.increase_frontlight == 3 and not row.actions.page_jmp)
            assert(not (row.actions.settings and row.actions.settings.order))
        end
    end)
    test("cancelling a number dialog leaves the selection unchanged", function()
        local menu, row, brightness = picker{ page_jmp = -1 }
        menu:onMenuSelect(brightness)
        ui:close(ui:getNthTopWidget())
        menu:onClose()
        assert(row.actions.page_jmp == -1 and not row.actions.increase_frontlight)
    end)
    test("adding and removing common actions preserves execution order", function()
        local menu, row, _, page = picker{
            night_mode = true, toggle_bookmark = true, settings = { order = {"night_mode", "toggle_bookmark"} },
        }
        menu:onMenuHold(page)
        assert(table.concat(row.actions.settings.order, ",") == "night_mode,toggle_bookmark,page_jmp")
        menu:onMenuHold(page)
        assert(not row.actions.page_jmp and #row.actions.settings.order == 2)
    end)
    test("tapping a common shortcut keeps only the chosen action", function()
        local menu, row, _, page = picker{ page_jmp = 1, night_mode = true }
        menu:onMenuSelect(page)
        assert(row.actions.page_jmp == 1 and not row.actions.night_mode)
    end)
    test("holding an unselected numeric action adds it to the set", function()
        local menu, row, brightness = picker{ page_jmp = 1 }
        menu:onMenuHold(brightness)
        confirm(3)
        menu:onClose()
        assert(row.actions.page_jmp == 1 and row.actions.increase_frontlight == 3)
    end)
    test("Menu shows adaptive shoulders and lets a saved profile opt in without a reset", function()
        local store = require("luasettings"):open()
        local saved = store.bindings_menu
        local function openMenu()
            ui._window_stack = {}
            instance:showSettings("menu")
        end
        local function find(text)
            for _, row in ipairs(buttons) do
                if row[1].text == text then return row end
            end
            error("Missing control: " .. text)
        end
        store.bindings_menu = nil
        openMenu()
        assert(find("L1 (102)")[2].text == "Previous tab or page")
        assert(find("R1 (103)")[2].text == "Next tab or page")
        assert(not store.bindings_menu)
        store.bindings_menu = {
            {keycode=102, scope="controllers", actions={}},
            {keycode=103, scope="controllers", actions={navigation="next_page"}},
        }
        openMenu()
        assert(find("R1 (103)")[2].text == "Next page")
        find("R1 (103)")[2].callback()
        find("Next tab or page")[1].callback()
        openMenu()
        assert(find("L1 (102)")[2].text == "Nothing")
        assert(find("R1 (103)")[2].text == "Next tab or page")
        assert(store.bindings_menu[2].actions.navigation == "next_tab_or_page")
        store.bindings_menu = saved
    end)
    test("editing and resetting a navigation tab preserves other profiles and reading context", function()
        local store = require("luasettings"):open()
        local reader, fm = store.bindings_reader, store.bindings_filemanager
        ui._window_stack = {}
        instance:showSettings()
        buttons[1][3].callback()
        assert(buttons[1][3].text == "✓ Contents" and buttons[2][2].text == "Previous item")
        buttons[2][2].callback()
        buttons[4][1].callback()
        assert(buttons[1][3].text == "✓ Contents" and buttons[2][2].text == "Next page")
        assert(store.bindings_toc[1].actions.navigation == "next_page" and not store.bindings_menu)
        buttons[1][2].callback()
        assert(buttons[1][2].text == "✓ Menu" and buttons[2][2].text == "Previous item")
        buttons[2][3].callback()
        assert(buttons[2][2].text == "Next item")
        local menu = store.bindings_menu
        buttons[1][3].callback()
        assert(buttons[2][2].text == "Next page")
        buttons[#buttons - 1][1].callback()
        local reset_dialog = ui:getNthTopWidget()
        ui:close(reset_dialog)
        reset_dialog.ok_callback()
        assert(store.bindings_toc[1].actions.navigation == "previous")
        assert(store.bindings_menu == menu and store.bindings_menu[1].keycode == 20)
        assert(reader == store.bindings_reader and fm == store.bindings_filemanager)
        assert(instance._active_context == "reader" and plugin._runtime_context == "reader")
    end)
    test("the Plugins tab has its own defaults and saves independently of Menu and Contents", function()
        local store = require("luasettings"):open()
        local menu, toc = store.bindings_menu, store.bindings_toc
        ui._window_stack = {}
        instance:showSettings()
        buttons[1][4].callback()
        assert(buttons[1][4].text == "✓ Plugins")
        assert(buttons[4][1].text == "L1 (102)" and buttons[4][2].text == "Previous page")
        buttons[2][2].callback()
        buttons[7][1].callback()
        assert(store.bindings_plugins[1].actions.navigation == "close")
        buttons[1][2].callback()
        assert(store.bindings_menu == menu and store.bindings_toc == toc)
        buttons[1][4].callback()
        assert(buttons[2][2].text == "Close")
    end)
    test("Dialogs edits persist separately and reset without changing plugin bindings", function()
        local store = require("luasettings"):open()
        local plugins = store.bindings_plugins
        ui._window_stack = {}
        instance:showSettings()
        buttons[1][5].callback()
        assert(buttons[1][5].text == "✓ Dialogs")
        assert(buttons[11][1].text == "Button X (99)" and buttons[11][2].text == "Confirm")
        buttons[11][2].callback()
        buttons[#buttons][1].callback()
        buttons[1][4].callback()
        buttons[1][5].callback()
        assert(buttons[11][2].text == "Nothing" and store.bindings_plugins == plugins)
        buttons[#buttons - 1][1].callback()
        local reset_dialog = ui:getNthTopWidget()
        ui:close(reset_dialog)
        reset_dialog.ok_callback()
        assert(store.bindings_dialogs[10].actions.navigation == "confirm")
        assert(store.bindings_plugins == plugins and buttons[1][5].text == "✓ Dialogs")
    end)
    test("new button capture stays in the navigation tab and works from the file manager", function()
        local store = require("luasettings"):open()
        ui._window_stack = {}
        instance.ui.document = nil
        instance:showSettings()
        buttons[1][2].callback()
        buttons[#buttons][1].callback()
        buttons[#buttons - 2][1].callback()
        local bridge = device.input.input.bt_configurator
        local capture = bridge.capture_callback
        bridge.capture_callback = nil
        capture(108, { sources = 0x401 })
        local last = store.bindings_menu[#store.bindings_menu]
        assert(last.keycode == 108 and last.scope == "controllers")
        assert(buttons[1][2].text == "✓ Menu" and instance._active_context == "filemanager")
        buttons[#buttons - 2][2].callback()
        buttons[6][1].callback()
        assert(last.actions.navigation == "back")
        assert(not bridge.lookup(108, { sources = 0x401 }))
        assert(#store.bindings_filemanager == 0)
    end)

    local pad = {sources=0x401, id=7}
    local bridge = device.input.input.bt_configurator
    local function send(...)
        for _, code in ipairs{...} do
            local dispatch = bridge.lookup(code, pad)
            assert(type(dispatch) == "function", "unexpected reader action for " .. code)
            dispatch()
        end
    end
    local function start()
        local store = require("luasettings"):open()
        store.bindings_dialogs = nil
        store.bindings_reader = {{ keycode=22, actions={page_jmp=1} }}
        ui._window_stack = {}
        instance.ui.document = {}
        instance:showSettings()
        return store
    end
    local function highlighted(row, col)
        return ui:getNthTopWidget().bt_configurator_panel.buttons.buttons_layout[row][col].highlight
    end
    test("Micro sequence opens Dialogs, tabs wrap and Back closes without touching bindings", function()
        local store = start()
        local original = store.bindings_reader
        send(20,22,22,22,22,96)
        assert(buttons[1][5].text == "✓ Dialogs" and highlighted(1,5))
        send(20); assert(highlighted(2,1))
        send(21); assert(highlighted(2,3))
        send(22,19); assert(highlighted(1,5))
        send(103); assert(buttons[1][1].text == "✓ Reader" and highlighted(1,1))
        send(102); assert(buttons[1][5].text == "✓ Dialogs")
        send(97)
        assert(#ui._window_stack == 0 and original == store.bindings_reader and not store.bindings_dialogs)
    end)
    test("controller delete requires confirmation and stale presses cannot edit a replaced panel", function()
        local store = start()
        send(20,20,22,22)
        local stale = bridge.lookup(96,pad)
        send(96)
        local confirm_box = ui:getNthTopWidget()
        assert(confirm_box.ok_text == "Remove" and #store.bindings_reader == 1)
        ui:close(confirm_box)
        send(103); stale()
        assert(#ui._window_stack == 1 and buttons[1][2].text == "✓ Menu" and #store.bindings_reader == 1)
    end)
    test("picker handles category back, toggling, selection and return to the action cell", function()
        local store = start()
        send(20,20,22,96,20,20,20,96)
        local picker_menu = ui:getNthTopWidget()
        assert(picker_menu.title == "Common Actions")
        send(97); assert(picker_menu.title == "Select Action")
        send(20,20,20,96,20,20,99)
        assert(not store.bindings_reader[1].actions.page_jmp)
        send(96)
        assert(store.bindings_reader[1].actions.page_jmp == 1 and highlighted(2,2))
        send(96,20,20,20,96,100)
        assert(highlighted(2,2) and #ui._window_stack == 1)
    end)
    test("queued picker actions cannot select a row after changing categories", function()
        local store = start()
        send(20,20,22,96,20,20,20)
        local menu = ui:getNthTopWidget()
        local old_back = bridge.lookup(97,pad)
        send(96); old_back()
        assert(menu.title == "Common Actions" and #menu.item_table_stack == 1)
        assert(store.bindings_reader[1].actions.page_jmp == 1)
    end)
    test("controller add and capture restore focus to the key without firing its old command", function()
        local store = start()
        send(19,21,96)
        assert(#store.bindings_reader == 2 and highlighted(3,1))
        send(96)
        local capture = assert(bridge.capture_callback)
        bridge.capture_callback = nil
        capture(97, pad)
        assert(store.bindings_reader[2].keycode == 97 and highlighted(3,1))
        send(100)
        assert(#ui._window_stack == 0)
    end)
    test("the info panel returns to the edited tab and closes independently", function()
        local saved = G_reader_settings
        G_reader_settings = {isFalse=function() return false end}
        start()
        send(102,99)
        assert(buttons[1][1].text:find("Version", 1, true))
        send(97)
        assert(buttons[1][5].text == "✓ Dialogs")
        send(99,100)
        assert(#ui._window_stack == 0)
        G_reader_settings = saved
    end)
    test("switching layouts from the pad updates Dialogs immediately and preserves the underlying profiles", function()
        local saved = G_reader_settings
        G_reader_settings = {isFalse=function() return false end}
        local store = start()
        local originals = {}
        for key, value in pairs(store) do originals[key] = value end
        local function open()
            send(99,20,20,96)
            assert(ui:getNthTopWidget().title == "Select / Back in navigation")
        end
        open()
        assert(buttons[3][1].text:find("✓ Original",1,true))
        send(97)
        assert(not store.navigation_layout)
        send(96,20,20,96)
        assert(store.navigation_layout == "nintendo" and highlighted(2,1))
        send(96) -- standard Android A is now Back
        assert(buttons[1][1].text == "✓ Reader")
        send(102)
        assert(buttons[8][1].text == "Right button" and buttons[8][2].text == "Select")
        assert(buttons[9][1].text == "Bottom button" and buttons[9][2].text == "Back")
        send(99,20,20,97,20,97)
        assert(store.navigation_layout == "playstation_xbox")
        send(97)
        assert(buttons[8][1].text == "Bottom button" and buttons[9][1].text == "Right button")
        send(100)
        ui._window_stack = {}
        instance:init()
        instance:showSettings()
        open()
        assert(buttons[1][1].text:find("✓ PlayStation/Xbox",1,true))
        send(19,96,97)
        assert(store.navigation_layout == "original")
        for key, value in pairs(originals) do assert(store[key] == value, key) end
        assert(not store.bindings_dialogs)
        store.navigation_layout = nil
        G_reader_settings = saved
    end)
    test("diagnostics stop only on a sustained B release from the same controller", function()
        local previous_viewer = package.loaded["ui/widget/textviewer"]
        local previous_notification = package.loaded["ui/widget/notification"]
        package.loaded["ui/widget/textviewer"] = {new=new}
        package.loaded["ui/widget/notification"] = {new=new}
        start()
        instance:showInputDiagnostics()
        local viewer = ui:getNthTopWidget()
        local function key(id, action, time_ns, repeats)
            bridge.debug_callback{ kind="key", keycode=97, action=action, device_id=id,
                time_ns=time_ns, repeat_count=repeats or 0 }
        end
        key(1,0,0); key(1,1,100000000)
        key(1,0,200000000); key(2,1,1900000000)
        key(1,0,2000000000,4)
        assert(bridge.debug_callback)
        key(1,1,2100000000)
        assert(not bridge.debug_callback and ui:getNthTopWidget() == viewer)
        ui:close(viewer)
        package.loaded["ui/widget/textviewer"] = previous_viewer
        package.loaded["ui/widget/notification"] = previous_notification
    end)
    test("settings follow remapped Dialogs keys and leave explicit empty bindings alone", function()
        local store = start()
        store.bindings_dialogs = { { keycode=108, scope="controllers", actions={navigation="back"} } }
        ui._window_stack = {}
        instance:showSettings()
        assert(not bridge.lookup(97,pad) and not bridge.lookup(22,pad))
        send(108); assert(#ui._window_stack == 0)
        store.bindings_dialogs = {}
        instance:showSettings()
        assert(not bridge.lookup(108,pad) and not bridge.lookup(22,pad))
    end)
end
