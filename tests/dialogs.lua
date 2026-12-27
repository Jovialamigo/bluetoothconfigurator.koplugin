-- Real router, simulated KOReader class identities and Android button layouts.
local Nav = require("bt_navigation")
local pad = { id = 4, sources = 0x401 }
local function button(text, enabled)
    local b = { text = text, enabled = enabled ~= false, presses = 0 }
    function b:onFocus() self.highlight = true end
    function b:onUnfocus() self.highlight = false end
    function b.callback() b.presses = b.presses + 1 end
    return b
end

local function fixture(name, bindings)
    local ui = { stack = {}, tasks = {} }
    function ui:topdown_widgets_iter()
        local i = #self.stack + 1
        return function() i = i - 1; return self.stack[i] end
    end
    function ui:nextTick(fn) table.insert(self.tasks, fn) end
    function ui:run()
        while self.tasks[1] do table.remove(self.tasks, 1)() end
    end
    function ui:show(w) table.insert(self.stack, w) end
    function ui:close(w) assert(table.remove(self.stack) == w) end
    function ui:setDirty(w) assert(self.stack[#self.stack] == w) end
    local window = package.loaded["ui/widget/" .. name]:new{}
    function window:onClose() ui:close(self) end
    ui:show(window)
    local lookup = Nav.router(ui, function() return 7 end, {}, {}, Nav.context("plugins").default_bindings,
        bindings or Nav.context("dialogs").default_bindings, function(key) return "Test key " .. key end)
    local function press(...)
        for _, key in ipairs{...} do
            local dispatch = lookup(key, pad)
            assert(type(dispatch) == "function", tostring(key))
            dispatch()
            ui:run()
        end
    end
    return window, ui, press, lookup
end

local function confirmation(name, bindings)
    local w, ui, press, lookup = fixture(name or "confirmbox", bindings)
    local cancel, ok = button("Cancel"), button("Discard")
    local t = { show_parent = w, buttons_layout = {{cancel, ok}} }
    w[1] = { { { { {}, {}, t } } } }
    return w, ui, press, cancel, ok, lookup, t
end

return function(test)
    local saved = {}
    for _, name in ipairs{ "confirmbox", "multiconfirmbox", "buttondialog", "textviewer", "infomessage",
        "spinwidget", "doublespinwidget", "virtualkeyboard", "inputdialog",
        "configdialog", "keyvaluepage", "bookmapwidget", "pagebrowserwidget", "bookstatuswidget", "skimtowidget" } do
        local path = "ui/widget/" .. name
        saved[path] = package.loaded[path] or false
        package.loaded[path] = { new = function(class, o) return setmetatable(o, class) end }
    end
    test("dialog focus is visible, skips disabled controls, follows columns and rechecks the target", function()
        local w, ui, press, lookup = fixture("buttondialog")
        local a, b, c, d = button("A"), button("B", false), button("C"), button("D")
        w.buttontable = { buttons_layout = { { a, b, c }, { button("E"), d } } }
        assert(not lookup(96, { keyboard_type = 2 }))
        press(96); assert(a.highlight and a.presses == 0)
        press(22); assert(not a.highlight and c.highlight)
        press(20, 96); assert(d.highlight and d.presses == 1)
        d.enabled_func = function() return false end
        press(96); assert(d.presses == 1 and a.highlight)
        lookup(96, pad)()
        ui:show({})
        ui:run()
        assert(a.presses == 0)
        ui:close(ui.stack[2])
        w.dismissable = false
        press(97, 100); assert(ui.stack[1] == w)
        w.dismissable = true
        press(97); assert(not ui.stack[1])
    end)
    test("touch scrolling, lost focus and inert button labels cannot trigger a hidden action", function()
        local w, _, press = fixture("buttondialog")
        local a, b, label = button("First"), button("Second"), button("Heading")
        w.buttontable = { buttons_layout = {{label, a}, {b}},
            buttons = { { {}, { callback = a.callback } }, {}, { { callback = b.callback } } } }
        w.cropping_widget = { _crop_h = 10, _scroll_offset_y = 0, step_scroll_grid = {
            {top=0, bottom=9}, {top=10, bottom=11}, {top=12, bottom=21},
        } }
        press(96); assert(a.highlight and not label.highlight)
        w.cropping_widget._scroll_offset_y = 12
        press(96); assert(a.presses == 0 and b.highlight and b.presses == 0)
        b.frame = { invert = false }
        press(96); assert(b.presses == 0)
        b.frame.invert = true
        press(96); assert(b.presses == 1)
    end)
    test("Micro bottom selects, right cancels and X remains a separate confirmation in PlayStation/Xbox layout", function()
        local _, ui, _, _, ok = confirmation()
        local micro = {id=43, vendor_id=0x2dc8, product_id=0x9020, sources=0x01000511}
        local lookup = Nav.router(ui, function() end, {}, {}, {},
            Nav.context("dialogs").default_bindings, nil, "playstation_xbox")
        local function press(...)
            for _, code in ipairs{...} do lookup(code,micro)(); ui:run() end
        end
        press(22,97)
        assert(ui.stack[2].text:find("99") and ok.presses == 0)
        press(96)
        assert(#ui.stack == 1 and ok.presses == 0)
        press(97,99)
        assert(ok.presses == 1)
    end)
    test("a second controller cannot confirm the first controller's selection", function()
        local _, ui, press, _, ok, lookup = confirmation()
        press(22, 96)
        lookup(99, {id = 5, sources = pad.sources})()
        ui:run()
        assert(ok.presses == 0)
    end)
    test("confirm defaults to Cancel, requires a new command and rejects queued or repeated presses", function()
        local _, ui, press, cancel, ok, lookup = confirmation()
        press(96); assert(cancel.highlight and ok.presses == 0)
        press(22, 99); assert(ok.highlight and ok.presses == 0)
        lookup(96, pad)()
        lookup(99, pad)()
        ui:run()
        local prompt = ui.stack[2]
        assert(prompt.timeout == 5 and prompt.text:find("Test key 99") and ok.presses == 0)
        press(96, 96)
        assert(ok.presses == 0 and ui.stack[2] == prompt)
        press(99); assert(ok.presses == 1 and not ui.stack[2])
        press(99); assert(ok.presses == 1)
    end)
    test("timeout, back, changed button and replaced confirmation cannot authorize a choice", function()
        local _, ui, press, _, ok = confirmation()
        press(22, 96)
        ui:close(ui.stack[2]) -- InfoMessage timeout
        press(99, 96, 97, 99); assert(ok.presses == 0)
        press(96); ok.text = "Different action"; press(99)
        press(96); ok.enabled = false; press(99)
        ok.enabled = true
        press(96); ui.stack[1] = {}; press(99)
        assert(ok.presses == 0)
    end)
    test("extra confirmation rows, disabled choices, remapped and missing Confirm are safe", function()
        local bindings = Nav.context("dialogs").default_bindings
        bindings[#bindings].keycode = 108
        local w, ui, press, cancel, ok, _, t = confirmation("confirmbox", bindings)
        w.other_buttons_first = true
        local extra = button("Extra")
        table.insert(t.buttons_layout, 1, {extra})
        press(96); assert(cancel.highlight)
        press(19, 96); assert(ui.stack[2].text:find("Test key 108"))
        press(108); assert(extra.presses == 1 and ok.presses == 0)
        table.remove(bindings)
        local _, other, send, _, choice, _, buttons = confirmation("multiconfirmbox", bindings)
        table.insert(buttons.buttons_layout[1], 2, button("Off", false))
        send(22, 96)
        assert(choice.highlight and other.stack[2].text:find("touch screen") and choice.presses == 0)
    end)
    test("single and double spin use native steps and the rebuilt Apply button", function()
        for _, name in ipairs{ "spinwidget", "doublespinwidget" } do
            local w, _, press = fixture(name)
            local apply, previous
            local a, b = 0, 0
            local function rebuild()
                previous, apply = apply, button("Apply")
                local t = { buttons_layout = { { button("Close"), apply } }, show_parent = w }
                w.vgroup = { {}, {t} }
                w.widget_frame = { w.vgroup }
            end
            function w:onSpinButtonPressed(args)
                a = a + args[1] * (args[2] and 5 or 1)
                rebuild()
            end
            function w:onDoubleSpinButtonPressed(args)
                if args[1] then a = a + args[2] else b = b + args[2] end
                rebuild()
            end
            rebuild()
            press(22, 103, 103, 102)
            assert(apply.highlight and apply.presses == 0 and previous.presses == 0)
            assert((name == "spinwidget" and a == 6 and b == 0) or (a == 1 and b == 1))
            press(96); assert(apply.presses == 1)
        end
    end)
    test("long button lists and text viewers scroll inside the dialog", function()
        local w, _, press = fixture("buttondialog")
        local rows = { {button("1")}, {button("2")}, {button("3")} }
        w.buttontable = { buttons_layout = rows }
        w.cropping_widget = { _crop_h = 10, _scroll_offset_y = 0, step_scroll_grid = {
            {top=0, bottom=9}, {top=10, bottom=19}, {top=20, bottom=29},
        }, _scrollBy = function(self, _, dy) self._scroll_offset_y = self._scroll_offset_y + dy end }
        press(20, 20); assert(w.cropping_widget._scroll_offset_y == 10)
        press(103); assert(rows[3][1].highlight)
        press(102); assert(rows[2][1].highlight)
        local viewer, ui, send = fixture("textviewer")
        local pages = 0
        function viewer:onScrollOrNavigate(delta) pages = pages + delta end
        send(103, 103, 102, 100)
        assert(pages == 1 and not ui.stack[1])
    end)
    test("keyboards hide first, input dialogs use their close handler, plugins take priority", function()
        local w, ui, press = fixture("inputdialog")
        function w:onCloseDialog() self.dismissed = true end
        local kb = require("ui/widget/virtualkeyboard"):new{ lock_visibility = true }
        function kb:hideKeyboard() ui:close(self) end
        ui:show(kb)
        press(97, 96)
        assert(ui.stack[2] == kb and not w.dismissed)
        kb.lock_visibility = false
        press(97); assert(ui.stack[1] == w and not w.dismissed)
        press(100); assert(w.dismissed)
        function w:onGamepadNavigation(action) self.action = action end
        press(21); assert(w.action == "previous_tab")
    end)
    test("bottom menu focuses before applying, skips disabled controls, wraps tabs and rejects old layouts", function()
        local w, ui, press, lookup = fixture("configdialog")
        local function item() return {dimen = {x=0, y=12, w=8, h=10}} end
        function w:onShowConfigPanel(i)
            self.panel_index = i
            self.selected = {x=i, y=3}
            self.layout = {{item(), {enabled=false}, item()}, {item(), item()}, {item(), item()}}
        end
        w.FORCED_FOCUS = 4
        function w:moveFocusTo(x, y, flag)
            assert(flag == 4)
            self.selected = {x=x, y=y}
            return true
        end
        function w:onPress() self.pressed = self.layout[self.selected.y][self.selected.x] end
        w:onShowConfigPanel(1)
        press(96); assert(not w.pressed and w.selected.y == 1)
        press(22); assert(w.selected.x == 3)
        press(20,96); assert(w.pressed == w.layout[2][2])
        w.pressed = nil
        lookup(96, pad)()
        w:onShowConfigPanel(2)
        ui:run()
        assert(not w.pressed and w.selected.y == 3)
        press(103); assert(w.panel_index == 1)
        press(102); assert(w.panel_index == 2)
        press(20)
        w.layout[1][1].dimen = nil
        press(96); assert(not w.pressed)
        w.skip_paint = true
        press(103,97); assert(w.panel_index == 2 and not ui.stack[1])
    end)
    local function layout(w, rows)
        w.layout, w.selected, w.FORCED_FOCUS = rows, {x=1,y=1}, 4
        function w:moveFocusTo(x, y, flag)
            assert(flag == 4 and self.layout[y][x])
            self.selected = {x=x, y=y}
            return true
        end
        function w:onPress() self.pressed = self.layout[self.selected.y][self.selected.x] end
    end
    test("details and statistics skip labels, activate only visible rows and reject queued selections", function()
        local w, ui, press, lookup = fixture("keyvaluepage")
        local active, truncated = {callback=function() end}, {is_truncated=true}
        function active:onTap() self.opened = true end
        function truncated:onTap() self.opened = true end
        layout(w, {{{}}, {active}, {truncated}})
        press(96); assert(w.selected.y == 2 and not active.opened)
        press(96); assert(active.opened)
        press(20,96); assert(truncated.opened)
        lookup(96, pad)()
        layout(w, {{active}})
        active.opened = false
        ui:run(); assert(not active.opened)
        press(96); assert(not active.opened)
    end)
    test("calendar skips future dates, handles a partial week and changes months", function()
        local w, ui, press = fixture("keyvaluepage")
        local old = package.loaded.calendarview
        package.loaded.calendarview = {}
        setmetatable(w, package.loaded.calendarview)
        local function date(day)
            return {daynum=day, callback=function() end, onTap=function() w.opened=day end}
        end
        layout(w, {{date(1),date(2)}, {date(3),date(4),date(5),date(6),date(7),date(8),date(9)},
            {date(10), {is_future=true}}})
        function w:onPrevMonth() self.prev = true end
        function w:onNextMonth() self.forward = true end
        press(96); assert(not w.opened)
        press(20,96); assert(w.opened == 8)
        press(20,22,96); assert(w.opened == 1)
        press(102,103,97); assert(w.prev and w.forward and not ui.stack[1])
        package.loaded.calendarview = old
    end)
    test("statistics timeline opens a book or toggles its chart, without firing hold actions", function()
        local w, _, press = fixture("keyvaluepage")
        setmetatable(w, {})
        w.reader_statistics, w.day_ts, w.book_items = {}, 123, {}
        function w:refreshTimeline() end
        function w:onNextPage() self.next_day = true end
        function w:onPrevPage() self.prev_day = true end
        local row = {item={callback=function() w.opened=true end, check_cb=function() end},
            checkmark_widget={dimen={x=10,y=7}}}
        function row:onTap(_, ges) assert(ges.pos.x == 10); w.checked = true end
        layout(w, {{row}})
        press(96,96); assert(w.opened and not w.checked)
        press(99); assert(w.checked)
        press(102,103); assert(w.prev_day and w.next_day)
    end)
    test("book status highlights before editing and never edits a read-only view", function()
        local w, ui, press = fixture("bookstatuswidget")
        local star = {dimen={x=1,y=1,w=20,h=20}}
        layout(w, {{star}})
        w.readonly = true
        press(96,96); assert(not w.pressed)
        w.readonly = false
        press(96); assert(not w.pressed)
        press(96,97); assert(w.pressed == star and not ui.stack[1])
    end)
    test("skim controls work without a hardware D-pad, ignoring spacers and disabled buttons", function()
        local w, _, press = fixture("skimtowidget")
        local a, b = button("Page"), button("+1")
        w.skimto_frame = {{{a, {}, button("disabled", false)}, {}, {}, {}, {b}}}
        press(96); assert(a.highlight and a.presses == 0)
        press(20,96); assert(b.presses == 1)
    end)
    test("book details, map and page browser respect Back, Close and their own paging methods", function()
        local w, ui, press = fixture("keyvaluepage")
        function w:onCloseWithKey() self.returned = true end
        function w:onPrevPage() self.prev = true end
        function w:onNextPage() self.forward = true end
        press(21,103,97)
        assert(w.prev and w.forward and w.returned)
        press(100); assert(not ui.stack[1])
        for _, name in ipairs{"bookmapwidget", "pagebrowserwidget"} do
            local map, _, send = fixture(name)
            function map:onScrollRowDown() self.down = true end
            function map:onScrollPageUp() self.up = true end
            function map:onClose(all) self.all = all end
            send(20,102,97); assert(map.down and map.up and map.all == false)
            send(100); assert(map.all)
        end
    end)
    local function pageView(name)
        local w, ui, press = fixture(name)
        function w:paintTo() end
        function w:onTap(_, ges) self.tap = ges.pos end
        function w:onScrollPageDown() self.scrolled = true end
        function w:draw()
            local rect
            self:paintTo({paintBorder = function(_, x, y, width, height)
                rect = {x=x, y=y, w=width, h=height}
            end}, 0, 0)
            return rect
        end
        local old = package.loaded["ui/geometry"]
        package.loaded["ui/geometry"] = {new=function(_, d) return d end}
        return w, ui, press, function() package.loaded["ui/geometry"] = old end
    end
    test("page browser skips blank thumbnails, validates recycled tiles and clears focus on paging", function()
        local w, _, press, restore = pageView("pagebrowserwidget")
        w.nb_cols, w.nb_grid_items, w.focus_page = 3, 6, 2
        w.grid = {}
        for i=1,6 do
            local page
            if i>=2 and i<=5 then page=i-1 end
            w.grid[i] = {page_idx=page, dimen={x=(i-1)%3*40, y=math.floor((i-1)/3)*50,w=40,h=50}}
        end
        press(96); assert(not w.tap and w:draw().x == 80)
        press(20); assert(w:draw().x == 40 and w:draw().y == 50)
        press(21,96); assert(w.tap.x == 20 and w.tap.y == 75)
        w.tap, w.grid[4].page_idx = nil, 33
        assert(not w:draw())
        press(96); assert(not w.tap)
        press(103); assert(w.scrolled and not w:draw())
        restore()
    end)
    test("book map selects only a visible page and drops focus after a touch scroll", function()
        local w, _, press, restore = pageView("bookmapwidget")
        w.focus_page, w.crop_height, w.title_bar_h = 5, 80, 10
        w.cropping_widget = {_scroll_offset_y=40, dimen={x=0,y=10}}
        w.vgroup = {}
        for i=1,4 do
            w.vgroup[i] = {start_page=i*3-2,end_page=i*3,pages_frame_offset_x=10,
                getPageX=function(row,page,right) return (page-row.start_page+(right and 1 or 0))*20 end}
        end
        function w:getVGroupRowAtY(y)
            local n = math.floor((y+self.cropping_widget._scroll_offset_y)/40)
            return self.vgroup[n+1],n+1,n*40,40
        end
        press(96); assert(not w.tap and w:draw().x == 30)
        press(22,20,96); assert(w.tap.x == 60 and w.tap.y == 70)
        w.tap, w.cropping_widget._scroll_offset_y = nil, 80
        assert(not w:draw())
        press(96); assert(not w.tap)
        restore()
    end)
    test("a partial first thumbnail row keeps its physical column and ignores replaced cells", function()
        local w, _, press, restore = pageView("pagebrowserwidget")
        w.nb_cols, w.nb_grid_items, w.focus_page = 3, 6, 1
        w.grid = {{}, {}}
        for i = 3, 6 do
            w.grid[i] = {page_idx=i-2, dimen={x=(i-1)%3*40, y=math.floor((i-1)/3)*50,w=40,h=50}}
        end
        press(96,20)
        assert(w:draw().x == 80 and w:draw().y == 50)
        w.grid[6] = {page_idx=4, dimen=w.grid[6].dimen}
        press(96)
        assert(not w.tap and w:draw().y == 0)
        restore()
    end)
    test("fallback closes only a dismissible foreground overlay, never the reader or a locked screen", function()
        local _, ui, press, lookup = fixture("textviewer")
        local w = {modal=true, dismissable=false}
        function w:onClose() self.closed = true end
        ui:show(w)
        press(97,100); assert(not w.closed)
        w.dismissable = true
        press(96,20); assert(not w.closed)
        lookup(100,pad)()
        ui:show({})
        ui:run()
        assert(not w.closed)
        ui:close(ui.stack[3])
        press(97); assert(w.closed)
        w.closed = nil
        w.name = "ScreenSaverLock"
        assert(lookup(97,pad) == 7)
        w.name = "ReaderUI"
        assert(lookup(100,pad) == 7)
        w.name = nil
        ui.stack = {w}
        assert(lookup(97,pad) == 7 and not w.closed)
    end)
    test("fallback respects a window's own Back command and custom Dialogs bindings", function()
        local _, ui, press, lookup = fixture("textviewer",
            {{keycode=103, scope="controllers", actions={navigation="back"}}})
        local path = "device/key"
        local old = package.loaded[path]
        package.loaded[path] = { new = function(_, k)
            return { key=k, match=function(_, chord) return chord[1][1]==k end }
        end }
        local w = {key_events={Dismiss={{{"Back"}}}}}
        function w:onKeyPress(key) self.key = key.key end
        function w:onClose() self.closed = true end
        ui:show(w)
        assert(not lookup(97,pad))
        press(103)
        assert(w.key=="Back" and not w.closed)
        package.loaded[path] = old
    end)
    for path, class in pairs(saved) do package.loaded[path] = class or nil end
end
