-- Android builds the actual KOReader buttons even when native D-pad
-- navigation is off. Only handle known dialog classes, never a generic modal.
local M = {}
local classes = {
    buttondialog = "buttons", textviewer = "text", inputdialog = "input",
    spinwidget = "spin", doublespinwidget = "double",
    confirmbox = "confirm", multiconfirmbox = "confirm",
    virtualkeyboard = "keyboard", infomessage = "message",
}
local focused = setmetatable({}, { __mode = "kv" })

function M.kind(widget)
    if widget.bt_configurator_panel then return "panel" end
    local class = getmetatable(widget)
    if not class then return end
    for name, kind in pairs(classes) do
        if class == package.loaded["ui/widget/" .. name] then
            if kind == "message" and widget.timeout and not widget.bt_confirm then return end
            return kind
        end
    end
end

-- Some widgets only keep their ButtonTable in a local variable. Follow
-- each known widget's layout, stopping at its own footer.
local function footer(w, kind)
    if kind == "panel" then return w.bt_configurator_panel.buttons end
    if kind == "buttons" then return w.buttontable end
    if kind == "text" or kind == "input" then return w.button_table end
    local group
    if kind == "spin" then group = w.vgroup
    elseif kind == "double" then group = w.widget_frame and w.widget_frame[1]
    elseif kind == "confirm" then
        local movable = w[1] and w[1][1]
        group = movable and movable[1] and movable[1][1]
    end
    local last = group and group[#group]
    local t = last and (kind == "confirm" and last or last[1])
    if t and t.show_parent == w then return t end
end

local function enabled(b)
    return b and b.enabled and not b.no_focus and b.callback and b.onFocus and b.onUnfocus
        and (not b.enabled_func or b.enabled_func())
end

local function visible(w, index)
    local crop = w.cropping_widget
    local grid = crop and crop.step_scroll_grid
    if not grid or not crop._crop_h then return true end
    local row = grid[index]
    local top = crop._scroll_offset_y
    return row and (row.content_top or row.top) >= top
        and (row.content_bottom or row.bottom) < top + crop._crop_h
end

local function firstVisible(w, items)
    for i, item in ipairs(items) do
        if visible(w, item.row) then return i end
    end
end

local function choices(w, kind)
    local t = footer(w, kind)
    local items, selected, cancel = {}
    local layout = t and t.buttons_layout or {}
    -- ConfirmBox may place additional rows above Cancel / OK.
    local cancel_row = w.other_buttons_first and #layout or 1
    -- ButtonTable wraps the callback even for labels without an action.
    local source = 0
    for y, row in ipairs(layout) do
        -- Empty separators count in the scroll grid but not in buttons_layout.
        source = source + 1
        while t.buttons and t.buttons[source] and #t.buttons[source] == 0 do source = source + 1 end
        local entries = t.buttons and t.buttons[source]
        for x, b in ipairs(row) do
            if enabled(b) and (not t.buttons or (entries and entries[x] and entries[x].callback)) then
                items[#items + 1] = { button = b, row = source, column = x }
                -- A touch scroll or redraw may have hidden the old highlight.
                if focused[w] == b and (not b.frame or b.frame.invert) and visible(w, source) then
                    selected = #items
                end
                if kind == "confirm" and y == cancel_row and x == 1 then cancel = #items end
            end
        end
    end
    return items, selected, cancel
end

local function scrollRow(w, index)
    local crop = w.cropping_widget
    local grid = crop and crop.step_scroll_grid
    local row = grid and grid[index]
    if not row or not crop._crop_h then return end
    local top = crop._scroll_offset_y
    local bottom = top + crop._crop_h - 1
    if row.top < top then
        crop:_scrollBy(0, row.top - top, not w.bt_configurator_panel)
    elseif row.bottom > bottom then
        crop:_scrollBy(0, row.bottom - bottom, not w.bt_configurator_panel)
    end
end

local function focus(ui, w, item)
    if not item then return end
    if focused[w] then focused[w]:onUnfocus() end
    focused[w] = item.button
    item.button:onFocus()
    scrollRow(w, item.row)
    ui:setDirty(w, "ui")
end

-- The configurator builds its own InputContainers. Only these explicitly
-- registered panels expose their ButtonTable, never arbitrary widget trees.
function M.showPanel(ui, w, panel, position)
    w.bt_configurator_panel = panel
    ui:show(w)
    if not position then return end
    ui:nextTick(function()
        if ui:getNthTopWidget() ~= w then return end
        for _, item in ipairs(choices(w, "panel")) do
            if item.row == position[1] and item.column == position[2] then
                focus(ui, w, item)
                return
            end
        end
    end)
end

-- Keep the key, action and delete controls of each binding in one row.
local function adjacentColumn(items, selected, delta)
    local row = items[selected].row
    for offset = 1, #items do
        local i = (selected - 1 + delta * offset) % #items + 1
        if items[i].row == row then return i end
    end
end

-- Horizontal movement always reaches every button. Vertical movement
-- follows the closest column, falling back to linear travel in a single row.
local function move(items, selected, delta, vertical)
    if not selected then return delta > 0 and 1 or #items end
    if vertical and items[1].row ~= items[#items].row then
        local from, best = items[selected]
        for offset = 1, #items do
            local i = (selected - 1 + delta * offset) % #items + 1
            if best and items[i].row ~= items[best].row then break end
            if items[i].row ~= from.row and (not best or
                math.abs(items[i].column - from.column) < math.abs(items[best].column - from.column)) then
                best = i
            end
        end
        return best
    end
    return (selected - 1 + delta) % #items + 1
end

local function page(ui, w, kind, delta, items)
    if kind == "text" then return w:onScrollOrNavigate(delta) end
    local crop = w.cropping_widget
    if not crop or not crop.step_scroll_grid or not crop._crop_h then return end
    local old = crop._scroll_offset_y
    crop:_scrollBy(0, delta * crop._crop_h, true)
    if old ~= crop._scroll_offset_y then focus(ui, w, items[firstVisible(w, items)]) end
end

local function change(ui, w, kind, delta, shoulder)
    if kind == "spin" then
        w:onSpinButtonPressed{delta, shoulder}
    else
        w:onDoubleSpinButtonPressed{not shoulder, delta, false}
    end
    -- KOReader rebuilds the entire spin widget on every step. Only
    -- highlight the new Apply button when its current value can be saved.
    local t = footer(w, kind)
    local rows = t and t.buttons_layout
    local last = rows and rows[#rows]
    local apply = last and last[#last]
    focused[w] = nil
    if enabled(apply) then focus(ui, w, {button = apply, row = #rows}) end
end

-- Every non-cancel choice in a confirmation box needs a separate command.
-- A real modal provides a visible deadline and a distinct input target:
-- a held key or an event queued for the original box cannot accept it.
local function prompt(ui, w, button, confirm_key, device_id)
    local Info = require("ui/widget/infomessage")
    if not confirm_key then
        ui:show(Info:new{ text = "Use the touch screen or assign Confirm in Dialogs.", timeout = 3 })
        return
    end
    local label = button.text
    local guard = Info:new{
        text = ('Confirm “%s”?\nPress %s within 5 seconds.'):format(label or w.ok_text or "", confirm_key),
        timeout = 5, honor_silent_mode = false,
    }
    guard.bt_confirm = function(id)
        if id ~= device_id then return end
        for top in ui:topdown_widgets_iter() do
            if not top.toast then
                if top ~= w or M.kind(w) ~= "confirm" then return end
                local items, selected, cancel = choices(w, "confirm")
                if selected and selected ~= cancel and items[selected].button == button and button.text == label then
                    button.callback()
                end
                return
            end
        end
    end
    ui:show(guard)
end

function M.handle(ui, w, kind, action, confirm_key, device_id)
    local back = action == "back" or action == "close"
    if kind == "message" then
        if w.bt_confirm then
            if action == "select" then return end
            local run = w.bt_confirm
            w.bt_confirm = nil
            ui:close(w)
            if action == "confirm" then run(device_id) end
        elseif w.dismissable and (back or action == "select") then
            w:onTapClose()
        end
        return
    end
    if kind == "keyboard" then
        if back and not w.lock_visibility then w:hideKeyboard() end
        return
    end
    local panel = w.bt_configurator_panel
    if panel then
        if back then return panel.dismiss(action) end
        if action == "confirm" and panel.info then return panel.info() end
        if panel.tab and (action == "next_page" or action == "previous_page") then
            return panel.tab(action == "next_page" and 1 or -1)
        end
    end
    if back then
        if w.dismissable == false then return end
        if kind == "input" then return w:onCloseDialog() end
        return w:onClose()
    end
    local left, right = action == "left", action == "right"
    local shoulder = action == "previous_page" or action == "next_page"
    local delta = (left or action == "previous_page" or action == "previous") and -1 or 1
    if (kind == "spin" or kind == "double") and (left or right or shoulder) then
        return change(ui, w, kind, delta, shoulder)
    end
    local items, selected, cancel = choices(w, kind)
    if shoulder then return page(ui, w, kind, delta, items) end
    if #items == 0 then return end
    if action == "select" then
        if not selected then return focus(ui, w, items[cancel or firstVisible(w, items) or 1]) end
        local item = items[selected]
        local button = item.button
        if panel then
            local entry = panel.buttons.buttons[item.row][item.column]
            if entry.gamepad_callback then return entry.gamepad_callback() end
        end
        if kind == "confirm" and selected ~= cancel then return prompt(ui, w, button, confirm_key, device_id) end
        button.callback()
    elseif left or right or action == "next" or action == "previous" then
        if panel and selected and (left or right) then
            return focus(ui, w, items[adjacentColumn(items, selected, delta)])
        end
        -- Never land on the delete icon when leaving a five-column tab bar.
        if panel and panel.tab and selected and items[selected].row == 1 and not (left or right) then
            selected = 1
        end
        local i
        if not selected and not cancel and delta > 0 then i = firstVisible(w, items) end
        i = i or move(items, selected or cancel, delta, not (left or right))
        if selected and panel and panel.active_tab and items[i].row == 1 then i = panel.active_tab end
        focus(ui, w, items[i])
    end
end

return M
