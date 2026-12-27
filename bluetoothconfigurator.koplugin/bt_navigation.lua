-- Give each navigation press to the foreground window only.
local Dialogs = require("bt_dialogs")
local Bindings = require("bt_bindings")
local M = {}

function M.context(kind)
    local toc, plugins, dialogs = kind == "toc", kind == "plugins", kind == "dialogs"
    local cfg = {
        label = toc and "Table of Contents" or plugins and "Plugins" or dialogs and "Dialogs" or "Menu",
        file_setting = "bindings_" .. kind,
        navigation = true,
        default_bindings = {},
        common_actions = {},
    }
    local function add(id, text, ...)
        local actions = { navigation = id }
        table.insert(cfg.common_actions, { text = text, actions = actions })
        for _, code in ipairs{...} do
            table.insert(cfg.default_bindings, { keycode = code, scope = "controllers", actions = actions })
        end
    end
    add("previous", "Previous item", 19)
    add("next", "Next item", 20)
    if dialogs then
        add("left", "Left / decrease", 21)
        add("right", "Right / increase", 22)
    end
    if plugins or dialogs then
        add("previous_page", "Previous page", 102)
        add("next_page", "Next page", 103)
    else
        add("previous_page", "Previous page", 21, 102)
        add("next_page", "Next page", 22, 103)
    end
    add("select", "Select", 96)
    add("back", "Back", 97)
    add("close", "Close", 100)
    if dialogs then
        add("confirm", "Confirm", 99)
    elseif toc then
        add("toggle", "Expand / collapse", 99)
    else
        add("previous_tab", "Previous tab", plugins and 21 or 104)
        add("next_tab", "Next tab", plugins and 22 or 105)
    end
    return cfg
end

local function isMenu(widget)
    return type(widget) == "table" and not widget.path_items
        and widget.layout and widget.selected and widget.item_table
        and widget.moveFocusTo and widget.onMenuSelect and widget.onClose
        and widget.onNextPage and widget.onPrevPage
end

local function current(ui)
    if not ui.topdown_widgets_iter then return end
    for top in ui:topdown_widgets_iter() do
        if not top.toast then
            -- An opt-in hook on the foreground window only. Never traverse
            -- arbitrary children or call an underlying plugin through a dialog.
            if type(top.onGamepadNavigation) == "function" then return top, "plugins" end
            if top.bt_action_picker then return top, "dialogs", "picker" end
            local dialog = Dialogs.kind(top)
            if dialog then return top, "dialogs", dialog end
            local menu = top
            if not isMenu(menu) then
                menu = top[1]
                if not isMenu(menu) or menu.show_parent ~= top then return end
            end
            local toc = menu.ui and menu.ui.toc
            return menu, toc and toc.toc_menu == menu and "toc" or "menu"
        end
    end
end

-- TouchMenu uses a sparse column under the current tab. Skip headers,
-- footers and disabled entries, including on devices without a native D-pad.
-- Android can leave selected.y pointing at an unhighlighted row after
-- rebuilding a layout. Only trust focus we actually drew on this layout.
local focused = setmetatable({}, { __mode = "kv" })
local function rows(menu, kind)
    local result, selected, chapter = {}
    local current_entry = kind == "toc" and menu.item_table[menu.item_table.current]
    local x = menu.cur_tab or 1
    for y, line in ipairs(menu.layout) do
        local row = line[x]
        if row and row.menu == menu and (row.entry or row.item)
            and (not row.isEnabled or row:isEnabled()) then
            result[#result + 1] = { widget = row, x = x, y = y }
            if row == focused[menu] and menu.selected.y == y and menu.selected.x == x then
                selected = #result
            elseif current_entry and row.entry == current_entry then
                chapter = #result
            end
        end
    end
    return result, selected or chapter
end

local function focus(menu, row)
    if row and menu:moveFocusTo(row.x, row.y, menu.FORCED_FOCUS) then
        focused[menu] = row.widget
    end
end

local function page(menu, step)
    if not menu.page_num or menu.page_num <= 1 then return end
    if step > 0 then menu:onNextPage() else menu:onPrevPage() end
    local items = rows(menu)
    focus(menu, items[step > 0 and 1 or #items])
end

local function navigate(menu, kind, action)
    if kind == "picker" then
        if action == "back" then return menu:btBack() end
        if action == "close" then return menu:onClose() end
        if action == "left" then action = "previous_page" end
        if action == "right" then action = "next_page" end
    end
    if action == "back" then
        if menu.cur_tab and menu.onBack then menu:onBack() else menu:onClose() end
    elseif action == "close" then
        if menu.onCloseAllMenus then menu:onCloseAllMenus() else menu:onClose() end
    elseif action == "next_tab" or action == "previous_tab" then
        if menu.cur_tab and menu.bar and menu.bar.switchToTab then
            local count = #menu.bar.icon_widgets
            local step = action == "next_tab" and 1 or -1
            if count > 0 then menu.bar:switchToTab((menu.cur_tab - 1 + step) % count + 1) end
        end
    elseif action == "next_page" or action == "previous_page" then
        page(menu, action == "next_page" and 1 or -1)
    else
        local items, selected = rows(menu, kind)
        local row = items[selected]
        if action == "next" or action == "previous" then
            local step = action == "next" and 1 or -1
            local target = selected and selected + step or (step > 0 and 1 or #items)
            if items[target] then focus(menu, items[target]) else page(menu, step) end
        elseif action == "select" then
            if not row then return focus(menu, items[1]) end
            local widget = row.widget
            if widget.entry then
                menu:onMenuSelect(widget.entry, { x = 0.5, y = 0.5 })
            elseif widget.item.enabled ~= false and (not widget.item.enabled_func or widget.item.enabled_func()) then
                menu:onMenuSelect(widget.item, false)
            end
        elseif action == "confirm" and kind == "picker" and row then
            local entry = row.widget.entry
            if entry and not entry.keep_menu_open and not entry.sub_item_table and not entry.sub_item_table_func then
                menu:onMenuHold(entry)
                -- Dispatcher refreshes the menu after toggling an action.
                for _, target in ipairs(rows(menu)) do
                    if target.widget.entry == entry then return focus(menu, target) end
                end
            end
        elseif action == "toggle" and kind == "toc" and row then
            local entry = row.widget.entry
            if entry and entry.state and entry.state.callback then
                entry.state.callback(entry.index)
                for _, target in ipairs(rows(menu)) do
                    if target.widget.entry == entry then return focus(menu, target) end
                end
            end
        end
    end
end

function M.router(ui, base, menus, toc, plugins, dialogs, keyLabel)
    local profiles = { menu = menus, toc = toc, plugins = plugins or {}, dialogs = dialogs or {} }
    local index = {}
    for kind, rows_for_kind in pairs(profiles) do index[kind] = Bindings.index(rows_for_kind) end
    local function confirmLabel(info)
        for i, binding in ipairs(profiles.dialogs) do
            local code = binding.keycode
            if code and binding.actions and binding.actions.navigation == "confirm"
                and index.dialogs(code, info) == i then
                return (keyLabel or tostring)(code)
            end
        end
    end
    return function(code, info)
        local menu, kind, dialog = current(ui)
        if not menu then return base(code, info) end
        local slot = index[kind](code, info)
        if not slot then return end
        local action = profiles[kind][slot].actions.navigation
        local picker_items = dialog == "picker" and menu.item_table
        -- Run only on a press, outside the native input pump. A second press
        -- queued before Close must never land in the book or a new dialog.
        return function()
            ui:nextTick(function()
                local target, profile, subtype = current(ui)
                if not action or target ~= menu or profile ~= kind or subtype ~= dialog then return end
                if dialog == "picker" then
                    if menu.item_table ~= picker_items then return end
                    local ok, err = pcall(navigate, menu, dialog, action)
                    if not ok then require("logger").warn("Action picker navigation failed:", err) end
                elseif dialog then
                    local label
                    if dialog == "confirm" and action == "select" then label = confirmLabel(info) end
                    local ok, err = pcall(Dialogs.handle, ui, menu, dialog, action, label, info and info.id)
                    if not ok then require("logger").warn("Dialog navigation failed:", err) end
                elseif kind == "plugins" then
                    local ok, err = pcall(menu.onGamepadNavigation, menu, action)
                    if not ok then require("logger").warn("Gamepad navigation failed:", err) end
                else
                    navigate(menu, kind, action)
                end
            end)
        end
    end
end

return M
