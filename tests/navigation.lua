local Nav = require("bt_navigation")
local pad = { sources = 0x401 }
local function fixture(toc, menu_rows, toc_rows)
    local ui = { stack = {}, tasks = {} }
    function ui:topdown_widgets_iter()
        local i = #self.stack + 1
        return function() i = i - 1; return self.stack[i] end
    end
    function ui:nextTick(fn) table.insert(self.tasks, fn) end
    function ui:run()
        while self.tasks[1] do table.remove(self.tasks, 1)() end
    end
    local menu = {
        FORCED_FOCUS = 4, page = 1, page_num = 2, selected = { x = 1, y = 4 },
        item_table = { {}, {}, {}, {}, current = 1 },
    }
    function menu:moveFocusTo(x, y, flags)
        assert(flags == 4 and self.layout[y][x].menu == self)
        self.selected = { x = x, y = y }
        return true
    end
    function menu:rebuild(page)
        self.page = page
        self.layout = { {{}}, {{}} }
        for i = 2 * page - 1, 2 * page do
            table.insert(self.layout, {{ menu = self, entry = self.item_table[i] }})
        end
    end
    function menu:onNextPage() self:rebuild(2) end
    function menu:onPrevPage() self:rebuild(1) end
    function menu:onMenuSelect(item, pos) self.chosen, self.pos = item, pos end
    function menu:onClose() self.closed = true end
    function menu:onCloseAllMenus() self.all = true end
    menu:rebuild(1)
    if toc then menu.ui = { toc = { toc_menu = menu } } end
    menu.show_parent = { menu }
    ui.stack[1] = menu.show_parent
    local lookup = Nav.router(ui, function() return 7 end,
        menu_rows or Nav.context("menu").default_bindings, toc_rows or Nav.context("toc").default_bindings)
    local function press(code)
        local dispatch = lookup(code, pad)
        assert(type(dispatch) == "function")
        dispatch()
        ui:run()
    end
    return menu, ui, lookup, press
end

return function(test, bridge, wait)
    local micro = {id=43, vendor_id=0x2dc8, product_id=0x9020, sources=0x01000511, keyboard_type=1}
    local function layoutRouter(ui, layout, base, bindings)
        local function profile(kind) return bindings or Nav.context(kind).default_bindings end
        return Nav.router(ui, base or function() return 7 end, profile("menu"), profile("toc"),
            profile("plugins"), profile("dialogs"), nil, layout)
    end
    test("physical Select and Back work on the Micro and standard Android pads in the same session", function()
        local _, ui = fixture(false)
        local panel = { actions={} }
        function panel:onGamepadNavigation(action) self.actions[#self.actions+1] = action end
        ui.stack = {panel}
        for _, layout in ipairs{"playstation_xbox","nintendo","original","unknown"} do
            local lookup = layoutRouter(ui, layout)
            for _, device in ipairs{micro, pad, {sources=0x401,vendor_id=0x2dc8,product_id=1}} do
                local bottom = device == micro and 97 or 96
                local select_code = 96
                if layout == "playstation_xbox" then select_code = bottom end
                if layout == "nintendo" then select_code = 193 - bottom end
                panel.actions = {}
                for _, code in ipairs{select_code, 193-select_code, 100} do lookup(code,device)() end
                ui:run()
                assert(table.concat(panel.actions,",") == "select,back,close")
            end
        end
    end)
    test("Menu, Contents and inherited file controls switch together while explicit Files and Reader win", function()
        local m, ui = fixture(true)
        local function base(code) if code == 97 then return 42 end end
        local lookup = layoutRouter(ui, "playstation_xbox", base)
        local function press(code) lookup(code,micro)(); ui:run() end
        press(20); press(97)
        assert(m.chosen == m.item_table[2])
        m.ui = nil
        press(96); assert(m.closed)
        m.name = "filemanager"
        m.ui = { file_chooser=m }
        function m:onFolderUp() self.up = true end
        ui.stack = {m.ui}
        assert(lookup(97,micro) == 42)
        press(96); assert(m.up)
        ui.stack = {}
        assert(lookup(97,micro) == 42 and not lookup(96,micro))
    end)
    test("layout changes preserve custom pairs, removed keys, Nothing, and keyboard mappings", function()
        local _, ui = fixture(false)
        local panel = {}
        function panel:onGamepadNavigation(action) self.action = action end
        ui.stack = {panel}
        local keyboard = {keyboard_type=2,name="Keys",vendor_id=10,product_id=11}
        local a = {keycode=96,scope="controllers",actions={navigation="select"}}
        local b = {keycode=97,scope="controllers",actions={navigation="back"}}
        local specific = {keycode=96,scope="device",device=keyboard,actions={navigation="close"}}
        local function send(rows, code, device)
            local lookup = layoutRouter(ui, "playstation_xbox", nil, rows)
            panel.action = nil
            local dispatch = lookup(code,device or micro)
            if dispatch then dispatch(); ui:run() end
            return panel.action
        end
        assert(send({a,b,specific},96,keyboard) == "close")
        assert(send({a,b,specific},96) == "back")
        assert(send({a},96) == "select" and not send({},97))
        b.actions = {}
        assert(send({a,b},96) == "select" and not send({a,b},97))
        b.actions.navigation = "previous_tab"
        assert(send({a,b},97) == "previous_tab" and send({a,b},96) == "select")
        a.actions.navigation, b.actions.navigation = "back","select"
        assert(send({a,b},97,pad) == "select" and send({a,b},96,pad) == "back")
    end)
    test("Micro Select first highlights the current chapter without jumping, even after a redraw", function()
        local m, ui = fixture(true)
        m.item_table.current = 2
        local lookup = layoutRouter(ui, "playstation_xbox")
        local function press() lookup(97, micro)(); ui:run() end
        press()
        assert(not m.chosen and m.selected.y == 4)
        m:rebuild(1)
        press()
        assert(not m.chosen and m.selected.y == 4)
        press()
        assert(m.chosen == m.item_table[2])
    end)
    test("TOC Toggle needs visible focus, and off-screen chapters fall back to the first row", function()
        local m, _, _, press = fixture(true)
        local calls = 0
        m.item_table[1].state = { callback = function() calls = calls + 1 end }
        press(99); assert(calls == 0 and m.selected.y == 3)
        press(99); assert(calls == 1)
        m:rebuild(2)
        press(96); assert(not m.chosen and m.selected.y == 3)
        press(96); assert(m.chosen == m.item_table[3])
    end)
    test("Back from a collection uses Return in both views, while Close and History dismiss", function()
        for _, mode in ipairs{"list", "mosaic"} do
            local m, _, _, press = fixture(false)
            m.display_mode_type, m.name, m.paths = mode, "collections", {true}
            function m:onReturn() self.returns = (self.returns or 0) + 1 end
            press(97)
            assert(m.returns == 1 and not m.closed)
            press(100)
            assert(m.returns == 1 and (m.closed or m.all))
            m.closed, m.name = false, "history"
            press(97); assert(m.closed and m.returns == 1)
        end
    end)
    test("return from a collection restores controller focus to the matching item", function()
        local m, ui, _, press = fixture(false)
        local parent = fixture(false)
        parent.item_table[2].name = "favorites"
        m.name, m.path, m.paths, m._manager = "collections", "favorites", {true}, {}
        function m:onReturn()
            self._manager.coll_list = parent
            ui.stack = {parent}
        end
        press(97); press(96)
        assert(parent.chosen == parent.item_table[2])
    end)
    test("a queued TOC choice cannot activate a row rebuilt during a touch page change", function()
        local m, ui, lookup, press = fixture(true)
        press(96)
        lookup(96, pad)()
        m:rebuild(2)
        ui:run()
        assert(not m.chosen)
        press(96)
        assert(not m.chosen and m.selected.y == 3)
    end)
    test("TOC starts at the current chapter, crosses pages and selects the highlighted chapter", function()
        local m, _, _, press = fixture(true)
        press(20)
        assert(m.page == 1 and m.selected.y == 4)
        press(20)
        assert(m.page == 2 and m.selected.y == 3)
        press(19)
        assert(m.page == 1 and m.selected.y == 4)
        press(103); press(96)
        assert(m.chosen == m.item_table[3] and m.pos.x == 0.5)
        press(21); press(96)
        assert(m.chosen == m.item_table[2])
    end)
    test("TOC expansion keeps focus on the same entry in the rebuilt layout", function()
        local m, _, _, press = fixture(true)
        local entry = m.item_table[2]
        entry.index = 48
        entry.state = { callback = function(i)
            assert(i == 48)
            m:rebuild(1)
        end }
        press(20); press(99); press(96)
        assert(m.chosen == entry)
    end)
    local function tabbed(menu)
        menu.cur_tab = 1
        menu.bar = { icon_widgets = {{}, {}, {}} }
        function menu.bar:switchToTab(i)
            menu.cur_tab = i
            menu.switches = (menu.switches or 0) + 1
        end
    end
    test("upper menu shoulders wrap tabs while arrows page inside the tab", function()
        local m, ui = fixture(false)
        tabbed(m)
        for _, device in ipairs{micro, pad} do
            local lookup = layoutRouter(ui, "playstation_xbox")
            local function press(code) lookup(code, device)(); ui:run() end
            press(102); assert(m.cur_tab == 3 and m.page == 1)
            press(103); assert(m.cur_tab == 1 and m.page == 1)
            press(22); assert(m.cur_tab == 1 and m.page == 2)
            press(21); assert(m.cur_tab == 1 and m.page == 1)
            press(103); assert(m.cur_tab == 2 and m.page == 1)
            press(102); assert(m.cur_tab == 1 and m.page == 1)
        end
        assert(m.switches == 8)
    end)
    test("file manager upper menu uses tabs even with a Files override and ignores covered presses", function()
        local m, ui = fixture(false)
        tabbed(m)
        local container = m.show_parent
        ui.stack = { {file_chooser={}}, container }
        local lookup = layoutRouter(ui, "nintendo", function() return 7 end)
        lookup(103, pad)(); ui:run()
        assert(m.cur_tab == 2 and m.page == 1)
        lookup(102, pad)()
        ui.stack[3] = { modal=true, onClose=function() end }
        ui:run()
        assert(m.cur_tab == 2 and m.switches == 1)
    end)
    test("shoulders page in ordinary lists and single-tab menus, while triggers stay tab-only", function()
        local m, _, _, press = fixture(false)
        press(103); assert(m.page == 2)
        press(104); assert(m.page == 2)
        press(102); assert(m.page == 1)
        tabbed(m)
        m.bar.icon_widgets = {{}}
        press(103); assert(m.page == 2 and not m.switches)
        press(102); assert(m.page == 1 and not m.switches)
    end)
    test("saved page actions, Nothing and remapped tab controls take priority over shoulder defaults", function()
        local m, _, _, press = fixture(false, {
            {keycode=102, scope="controllers", actions={}},
            {keycode=103, scope="controllers", actions={navigation="next_page"}},
            {keycode=108, scope="controllers", actions={navigation="previous_tab_or_page"}},
        })
        tabbed(m)
        press(103); press(102)
        assert(m.page == 2 and m.cur_tab == 1)
        press(108); assert(m.cur_tab == 3 and m.page == 2)
        m.cur_tab, m.bar = nil, nil
        press(108); assert(m.page == 1)
    end)
    test("TouchMenu uses the active tab and ignores header and disabled rows", function()
        local m, _, _, press = fixture(false)
        m.cur_tab = 3
        m.bar = { icon_widgets = { {}, {}, {} }, switchToTab = function(_, i) m.cur_tab = i end }
        m.layout = { {[3] = {}}, {[3] = { menu = m, item = {}, isEnabled = function() return false end }},
            {[3] = { menu = m, item = m.item_table[2] }} }
        function m:onBack() self.parent = true end
        m.onCloseAllMenus = nil
        press(20)
        assert(m.selected.x == 3 and m.selected.y == 3)
        press(96)
        assert(m.chosen == m.item_table[2] and m.pos == false)
        press(105); assert(m.cur_tab == 1)
        press(104); assert(m.cur_tab == 3)
        press(97); assert(m.parent and not m.closed)
        press(100); assert(m.closed)
    end)
    test("a plain menu requires visible focus, and Back and Close are distinct", function()
        local m, ui, _, press = fixture(false)
        ui.stack = { m, { toast = true } }
        press(96)
        assert(not m.chosen and m.selected.y == 3)
        press(96); assert(m.chosen == m.item_table[1])
        press(97); assert(m.closed and not m.all)
        press(100); assert(m.all)
    end)
    test("custom and empty profiles are independent of book and keyboard bindings", function()
        local menu, _, lookup, press = fixture(true, {}, {
            { keycode = 97, scope = "controllers", actions = { navigation = "next_page" } },
        })
        assert(not lookup(97, { keyboard_type = 2 }) and not lookup(19, pad))
        press(97); assert(menu.page == 2)
        menu.ui = nil
        assert(not lookup(97, pad))
        menu.path_items = {}
        assert(lookup(97, pad) == 7)
    end)
    test("a dialog or a replacement menu cancels pending navigation", function()
        local m, ui, lookup = fixture(true)
        lookup(97, pad)()
        table.insert(ui.stack, {})
        assert(lookup(97, pad) == 7) -- normal KOReader event routing, modal owns focus
        ui:run()
        assert(not m.closed)
        table.remove(ui.stack)
        lookup(97, pad)()
        local other = fixture(true)
        ui.stack = { other.show_parent }
        ui:run()
        assert(not m.closed and not other.closed)
    end)
    test("plugin profiles are opt-in, configurable and confined to the same foreground window", function()
        local _, ui = fixture(false)
        local panel = { actions = {} }
        function panel:onGamepadNavigation(action) table.insert(self.actions, action) end
        local bindings = Nav.context("plugins").default_bindings
        local function base() return 7 end
        local lookup = Nav.router(ui, base, {}, {}, bindings)
        ui.stack = { panel, { toast = true } }
        for _, code in ipairs{ 19, 20, 21, 22, 102, 103, 96, 97, 100 } do lookup(code, pad)() end
        assert(#panel.actions == 0)
        ui:run()
        assert(table.concat(panel.actions, ",") ==
            "previous,next,previous_tab,next_tab,previous_page,next_page,select,back,close")
        assert(not lookup(19, {keyboard_type = 2}) and not lookup(99, pad))
        lookup(97, pad)()
        ui.stack = { panel, {} }
        assert(lookup(97, pad) == 7)
        ui:run()
        assert(#panel.actions == 9)
        ui.stack = {panel}
        lookup = Nav.router(ui, base, {}, {}, {{keycode = 99, actions = {navigation = "close"}}})
        assert(not lookup(97, pad))
        lookup(99, pad)(); ui:run()
        assert(panel.actions[10] == "close")
        lookup(99, pad)()
        ui.stack = { { onGamepadNavigation = panel.onGamepadNavigation } }
        ui:run()
        assert(#panel.actions == 10)
    end)
    local function browser(grid, custom)
        local m, ui = fixture(false)
        local fm = {file_chooser=m, menu={}}
        function fm.menu:onShowMenu() self.opened = true end
        m.name, m.ui, m.path_items = "filemanager", fm, {}
        ui.stack = {fm}
        function m:onFolderUp() self.up = true end
        function m:rebuild(page)
            self.page = page
            self.layout = {{{}}} -- title bar
            local entries = page == 1 and {"..", "A", "B", "C", "D"} or {"E", "F"}
            self.item_table = {}
            for i, name in ipairs(entries) do
                local entry = {path=name, is_go_up=name==".."}
                self.item_table[i] = entry
                if not grid or i % 2 == 1 then self.layout[#self.layout + 1] = {} end
                table.insert(self.layout[#self.layout], {menu=self, entry=entry})
            end
        end
        m:rebuild(1)
        local lookup = Nav.router(ui, require("bt_bindings").index(custom or {}),
            Nav.context("menu").default_bindings, {}, {}, Nav.context("dialogs").default_bindings)
        local function press(...)
            for _, code in ipairs{...} do lookup(code,pad)(); ui:run() end
        end
        return m, ui, lookup, press
    end
    local function pathChooser()
        local m, ui = browser()
        local path = "ui/widget/pathchooser"
        local old = package.loaded[path]
        local class = {}
        package.loaded[path] = class
        setmetatable(m, class)
        m.name, m.select_file, m.select_directory = nil, true, true
        m.item_table[2].path = "/books/."
        m.item_table[3].is_file = true
        function m:onMenuHold(item) self.held = item end
        ui.stack[2] = m
        local lookup = layoutRouter(ui, "playstation_xbox", function() error("leaked to Reader or Files") end)
        local function press(...)
            for _, code in ipairs{...} do lookup(code, micro)(); ui:run() end
        end
        return m, ui, lookup, press, function() package.loaded[path] = old end
    end
    test("PathChooser uses Dialogs, separates browsing from choosing, and never invokes Reader bindings", function()
        local m, _, lookup, press, restore = pathChooser()
        assert(not lookup(105, micro))
        press(97); assert(not m.chosen and not m.held)
        press(97); assert(m.held == m.item_table[2])
        press(20,97); assert(m.held == m.item_table[3])
        press(20,97); assert(m.chosen == m.item_table[4])
        press(99); assert(m.held == m.item_table[4])
        press(103,97); assert(m.chosen.path == "E")
        press(96); assert(m.closed and not m.up)
        m.closed = false
        press(100); assert(m.closed and not m.ui.menu.opened)
        restore()
    end)
    test("PathChooser respects type restrictions, blocked parents, changed folders and modal overlays", function()
        local m, ui, lookup, press, restore = pathChooser()
        m.select_file, m.select_directory = false, false
        press(99,99,20,97,99)
        assert(not m.held and not m.chosen)
        press(19,19,99); assert(not m.held)
        press(97); assert(m.chosen.is_go_up)
        m.chosen = nil
        lookup(97,micro)()
        m:rebuild(2)
        ui:run(); assert(not m.chosen)
        press(20)
        lookup(97,micro)()
        ui.stack[3] = { modal=true, onClose=function() end }
        ui:run(); assert(not m.chosen)
        restore()
    end)
    test("PathChooser Back retraces a subfolder, restores focus and dismisses at the start", function()
        local m, _, _, press, restore = pathChooser()
        m.path = "/books"
        function m:onMenuSelect(entry)
            self.path = entry.path
            self:rebuild(2)
        end
        function m:onFolderUp()
            self.path = "/books"
            self:rebuild(1)
        end
        press(20,20,20,97)
        assert(m.path == "C")
        press(96)
        assert(not m.closed and m.path == "/books")
        press(97)
        assert(m.path == "C")
        press(96,96)
        assert(m.closed)
        restore()
    end)
    test("PathChooser uses custom Dialogs bindings and preserves Nothing and Nintendo layout", function()
        local m, ui, _, _, restore = pathChooser()
        local rows = Nav.context("dialogs").default_bindings
        table.insert(rows, {keycode=104,scope="controllers",actions={}})
        local lookup = Nav.router(ui, function() error("leak") end, {}, {}, {}, rows, nil, "nintendo")
        local function press(code) lookup(code,micro)(); ui:run() end
        press(104); press(96); assert(not m.held)
        press(96); assert(m.held == m.item_table[2])
        press(97); assert(m.closed)
        restore()
    end)
    test("touch navigation to an unrelated folder discards the picker trail", function()
        local m, _, _, press, restore = pathChooser()
        m.path = "/books"
        function m:onMenuSelect(entry) self.path = entry.path end
        press(20,20,20,97)
        assert(m.path == "C")
        m.path = "/elsewhere"
        press(96)
        assert(m.closed and not m.up)
        restore()
    end)
    test("Files with no overrides navigates the root list, opens the focused entry and never closes KOReader", function()
        local m, _, lookup, press = browser()
        assert(not lookup(20, {keyboard_type=2}))
        press(96); assert(not m.chosen and m.selected.y == 3)
        press(20,96); assert(m.chosen.path == "B")
        press(103,96); assert(m.page == 2 and m.chosen.path == "E")
        press(21,96); assert(m.page == 1 and m.chosen.path == "D")
        press(97,100); assert(m.up and m.ui.menu.opened and not m.closed)
    end)
    test("Files respects explicit assignments and rejects a replaced view or a covered file list", function()
        local m, ui, lookup, press = browser(false, {{keycode=22,scope="controllers",actions={}}})
        assert(lookup(22,pad) == 1)
        press(20)
        local choose = lookup(96,pad)
        m:rebuild(1)
        choose(); ui:run(); assert(not m.chosen)
        press(20)
        lookup(96,pad)()
        ui.stack[2] = {}
        ui:run()
        assert(not m.chosen and not lookup(96,pad))
        ui.stack = {m}
        assert(not lookup(20,pad))
    end)
    test("cover grid uses both columns, handles short rows and keeps shoulders for paging", function()
        local m, _, _, press = browser(true)
        press(20,20,96); assert(m.chosen.path == "C")
        press(21,96); assert(m.chosen.path == "B")
        press(22,20,96); assert(m.chosen.path == "D")
        press(103,96); assert(m.page == 2 and m.chosen.path == "E")
        press(22,96); assert(m.chosen.path == "F")
    end)
    test("History and collection mosaics navigate file entries across columns, short rows and pages", function()
        local m, ui, lookup, press = fixture(false)
        m.display_mode_type, m.nb_cols = "mosaic", 3
        function m:rebuild(page)
            self.page = page
            self.layout = { {{}} }
            for i = 1, (page == 1 and 5 or 1) do
                if i % 3 == 1 then self.layout[#self.layout + 1] = {} end
                table.insert(self.layout[#self.layout], {menu=self, entry={file=(page-1)*5+i}})
            end
        end
        m:rebuild(1)
        press(20); press(22); press(96)
        assert(m.chosen.file == 2 and m.pos.x == 0.5)
        press(22); press(20); press(96)
        assert(m.chosen.file == 5)
        press(103); press(96)
        assert(m.chosen.file == 6)
        press(102); press(21); press(96)
        assert(m.chosen.file == 4)
        lookup(96, pad)()
        m:rebuild(2)
        ui:run()
        assert(m.chosen.file == 4)
        press(97); assert(m.closed)
        m.closed = false
        press(100); assert(m.closed)
    end)
    test("Menu X switches only the active reader menu to a single formatting panel", function()
        local m, _, _, press = fixture(false)
        local path = "apps/reader/readerui"
        local saved = package.loaded[path]
        local config = {}
        function config:onShowConfigMenu()
            assert(m.closed and not self.config_dialog)
            self.config_dialog = {}
        end
        local book = {menu = {}, config = config}
        package.loaded[path] = { instance = book }
        press(99); assert(not m.closed and not config.config_dialog)
        book.menu.menu_container = m.show_parent
        press(99); assert(m.closed and config.config_dialog)
        press(99)
        package.loaded[path] = saved
    end)
    test("Android shoulder repeats cannot skip tabs and separate rapid presses still work", function()
        local m, ui, lookup = fixture(false)
        tabbed(m)
        local previous = bridge.lookup
        bridge.lookup = function(code) return lookup(code, micro) end
        for _, code in ipairs{103, 103, 102} do
            wait{ id = 8, code = code }
            wait{ id = 8, code = code, repeats = 1 }
            wait{ id = 8, code = code, action = 1 }
        end
        bridge.lookup = previous
        assert(#ui.tasks == 3)
        ui:run()
        assert(m.switches == 3 and m.cur_tab == 2 and m.page == 1)
    end)
    test("the Android pump queues one menu action per key or axis press and cancels holds", function()
        local m, ui, lookup = fixture(true)
        local previous = bridge.lookup
        bridge.lookup = function(code) return lookup(code, pad) end
        bridge.held[8] = { slot = 1 }
        wait{ id = 8, source = 0x01000010, [16] = 1 }
        wait{ id = 8, source = 0x01000010, [16] = 1 }
        wait{ id = 8, source = 0x01000010, [16] = 0 }
        wait{ id = 8, code = 96 }
        wait{ id = 8, code = 96, repeats = 1 }
        wait{ id = 8, code = 96, action = 1 }
        assert(not bridge.held[8] and not m.chosen and #ui.tasks == 2)
        ui:run()
        assert(m.chosen == m.item_table[2])
        bridge.lookup = previous
    end)
end
