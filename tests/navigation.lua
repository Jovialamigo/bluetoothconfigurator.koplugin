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
