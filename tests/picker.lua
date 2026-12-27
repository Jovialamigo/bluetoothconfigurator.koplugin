-- Exercise the plugin's actual menu callbacks. Dispatcher numeric actions write
-- to the shared table only when the separate SpinWidget is confirmed.
return function(test)
    local plugin = require("main")
    local ui = require("ui/uimanager")
    local device = require("device")
    local dispatcher = require("dispatcher")
    local instance = setmetatable({ ui = { document = {} }, _bindings_by_context = {} }, { __index = plugin })
    local buttons
    function ui:show(w) table.insert(self._window_stack, { widget = w }) end
    function ui:getNthTopWidget() return self._window_stack[#self._window_stack].widget end
    function ui:close(w)
        assert(table.remove(self._window_stack).widget == w)
    end
    function ui:scheduleIn() end
    local function new(_, t)
        t.getSize = function() return { h = 100 } end
        t.updateItems = function() end
        if t.buttons then buttons = t.buttons end
        return t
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
        function ui:nextTick(fn) fn() end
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
end
