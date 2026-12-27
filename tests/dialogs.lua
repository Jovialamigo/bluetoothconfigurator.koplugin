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
        "spinwidget", "doublespinwidget", "virtualkeyboard", "inputdialog" } do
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
    for path, class in pairs(saved) do package.loaded[path] = class or nil end
end
