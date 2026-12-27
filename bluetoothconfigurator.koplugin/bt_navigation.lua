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
    if kind == "menu" then
        add("previous_page", "Previous page", 21)
        add("next_page", "Next page", 22)
    elseif plugins or dialogs then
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
        if not plugins then add("formatting", "Show bottom menu in book", 99) end
        add("previous_tab", "Previous tab", plugins and 21 or 104)
        add("next_tab", "Next tab", plugins and 22 or 105)
        if kind == "menu" then
            add("previous_tab_or_page", "Previous tab or page", 102)
            add("next_tab_or_page", "Next tab or page", 103)
        end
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
    local nextWidget = ui:topdown_widgets_iter()
    for top in nextWidget do
        if not top.toast then
            -- An opt-in hook on the foreground window only. Never traverse
            -- arbitrary children or call an underlying plugin through a dialog.
            if type(top.onGamepadNavigation) == "function" then return top, "plugins" end
            if top.bt_action_picker then return top, "dialogs", "picker" end
            local dialog = Dialogs.kind(top)
            if dialog then return top, "dialogs", dialog end
            -- A modal PathChooser is not the main browser, even when opened
            -- from Files. Do not let Reader or Files shortcuts through.
            local chooser = package.loaded["ui/widget/pathchooser"]
            if chooser and getmetatable(top) == chooser then return top, "dialogs", "path" end
            -- FileManager owns a nested FileChooser.
            local files = top.file_chooser
            if files and files.ui == top and files.name == "filemanager" and files.layout
                and files.item_table and files.selected and files.moveFocusTo and files.onMenuSelect then
                return files, "files"
            end
            local menu = top
            if not isMenu(menu) then
                menu = top[1]
                if not isMenu(menu) or menu.show_parent ~= top then
                    if nextWidget() and Dialogs.canGoBack(top) then return top, "dialogs", "fallback" end
                    return
                end
            end
            if menu.display_mode_type == "mosaic" and not menu.cur_tab then return menu, "menu", "grid" end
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
    return result, selected, chapter
end

local function focus(menu, row)
    if row and menu:moveFocusTo(row.x, row.y, menu.FORCED_FOCUS) then
        focused[menu] = row.widget
    end
end

-- CoverBrowser's native focus is a one-pixel underline. Draw a border
-- inside the focused cell without resizing it or changing any widget class.
local function focusFile(menu, cell)
    if not cell then return end
    local item = cell.widget
    if item.paintTo and not item.bt_file_border then
        local paint = item.paintTo
        item.bt_file_border = true
        function item:paintTo(bb, x, y)
            paint(self, bb, x, y)
            local d = self.dimen
            if focused[self.menu] == self and d and d.w and d.h and bb.paintBorder then
                bb:paintBorder(x, y, d.w, d.h, math.max(2, math.floor(d.w / 300)))
            end
        end
    end
    focus(menu, cell)
end

local function fileRows(menu, browser)
    local result, selected, columns = {}, nil, 1
    for y, line in ipairs(menu.layout) do
        for x, widget in ipairs(line) do
            local entry = widget.entry
            if widget.menu == menu and entry and (not browser or entry.path)
                and (not widget.isEnabled or widget:isEnabled()) then
                local row = result[#result]
                if not row or row[1].y ~= y then
                    row = {}
                    result[#result + 1] = row
                end
                row[#row + 1] = { widget = widget, x = x, y = y }
                columns = math.max(columns, #row)
                if focused[menu] == widget and menu.selected.y == y and menu.selected.x == x then
                    selected = { row = #result, col = #row }
                end
            end
        end
    end
    return result, selected, columns
end

local function fileStart(lines, step, col)
    local row = lines[step > 0 and 1 or #lines]
    if not row then return end
    if col then return row[math.min(col, #row)] end
    if step < 0 then return row[#row] end
    -- Back already goes up. Start on an actual folder or book when possible.
    if row[1].widget.entry.is_go_up then
        return row[2] or (lines[2] and lines[2][1]) or row[1]
    end
    return row[1]
end

local function menuBack(menu)
    if menu.name == "collections" and menu.onReturn and menu.paths and #menu.paths > 0 then
        local manager, name = menu._manager, menu.path
        menu:onReturn()
        -- KOReader rebuilds the parent list and pages to the collection.
        -- Remember its visible highlight for the next controller press.
        local parent = manager and manager.coll_list
        if name and parent and parent.layout then
            for _, row in ipairs(rows(parent)) do
                if row.widget.entry and row.widget.entry.name == name then return focus(parent, row) end
            end
        end
        return
    end
    if menu.cur_tab and menu.onBack then return menu:onBack() end
    return menu:onClose()
end

-- Keep a trail only for folders entered with the controller. A touch
-- jump to an unrelated folder invalidates it. FolderUp honors the home lock.
local function pathTrail(menu)
    local trail = menu.bt_path_trail
    if not trail or (#trail > 0 and trail[#trail].child ~= menu.path) then
        trail = {}
        menu.bt_path_trail = trail
    end
    return trail
end

local function pathBack(menu)
    local visit = table.remove(pathTrail(menu))
    if not visit then return menu:onClose() end
    menu:onFolderUp()
    if menu.path == visit.child then return end
    for _, line in ipairs(fileRows(menu, true)) do
        for _, cell in ipairs(line) do
            local path = cell.widget.entry.path
            if path == visit.entry or path == visit.child then return focusFile(menu, cell) end
        end
    end
end

local function pathSelect(menu, entry, action)
    -- Touch builds ignore taps on files and the current-directory row.
    -- Use KOReader's hold handler to show its native Choose dialog.
    if action == "confirm" or entry.is_file or entry.path:sub(-2) == "/." then
        if entry.is_go_up then return end
        if (entry.is_file and menu.select_file) or (not entry.is_file and menu.select_directory) then
            return menu:onMenuHold(entry)
        end
        return
    end
    local trail, before = pathTrail(menu), menu.path
    if entry.is_go_up and #trail > 0 then return pathBack(menu) end
    menu:onMenuSelect(entry)
    if not entry.is_go_up and menu.path and menu.path ~= before then
        trail[#trail + 1] = {child=menu.path, entry=entry.path}
    end
end

local function navigateFiles(menu, action, code, browser, path)
    if path then
        if action == "left" then action = "previous_page" end
        if action == "right" then action = "next_page" end
    end
    if action == "back" then
        if browser then return menu:onFolderUp() end
        if path then return pathBack(menu) end
        return menuBack(menu)
    end
    if action == "close" then
        if browser then return menu.ui.menu:onShowMenu() end
        return menu:onClose()
    end
    local lines, pos, columns = fileRows(menu, browser or path)
    if action == "select" or (path and action == "confirm") then
        if not pos then return focusFile(menu, fileStart(lines, 1)) end
        local entry = lines[pos.row][pos.col].widget.entry
        if path then return pathSelect(menu, entry, action) end
        if browser then return menu:onMenuSelect(entry) end
        return menu:onMenuSelect(entry, { x = 0.5, y = 0.5 })
    end
    local step = (action == "previous" or action == "previous_page") and -1 or 1
    local col
    if action == "previous" or action == "next" then
        if not pos then return focusFile(menu, fileStart(lines, step)) end
        col = pos.col
        local row = lines[pos.row + step]
        if row then return focusFile(menu, row[math.min(col, #row)]) end
    elseif action == "previous_page" or action == "next_page" then
        -- In a cover grid, D-pad left/right move by cell. Shoulders
        -- always turn a page, including on a short final page.
        if (code == 21 or code == 22) and (columns > 1 or (menu.nb_cols or 1) > 1) then
            if not pos then return focusFile(menu, fileStart(lines, step)) end
            local row = lines[pos.row]
            local next_cell = row[pos.col + step]
            local adjacent = lines[pos.row + step]
            if not next_cell and adjacent then next_cell = adjacent[step > 0 and 1 or #adjacent] end
            if next_cell then return focusFile(menu, next_cell) end
        end
    else
        return
    end
    if (menu.page_num or 1) <= 1 then return end
    if step > 0 then menu:onNextPage() else menu:onPrevPage() end
    focusFile(menu, fileStart(fileRows(menu, browser or path), step, col))
end

local function page(menu, step)
    if not menu.page_num or menu.page_num <= 1 then return end
    if step > 0 then menu:onNextPage() else menu:onPrevPage() end
    local items = rows(menu)
    focus(menu, items[step > 0 and 1 or #items])
end

-- The Menu profile also drives plain lists, cover grids and Files. Resolve
-- only the adaptive actions so explicit page and tab bindings stay literal.
local function menuAction(menu, action)
    if action ~= "previous_tab_or_page" and action ~= "next_tab_or_page" then return action end
    local previous = action == "previous_tab_or_page"
    local bar = menu.bar
    if menu.cur_tab and bar and bar.switchToTab and bar.icon_widgets and #bar.icon_widgets > 1 then
        return previous and "previous_tab" or "next_tab"
    end
    return previous and "previous_page" or "next_page"
end

local function navigate(menu, kind, action)
    if kind == "picker" then
        if action == "back" then return menu:btBack() end
        if action == "close" then return menu:onClose() end
        if action == "left" then action = "previous_page" end
        if action == "right" then action = "next_page" end
    end
    if action == "back" then
        return menuBack(menu)
    elseif action == "close" then
        if menu.onCloseAllMenus then menu:onCloseAllMenus() else menu:onClose() end
    elseif action == "formatting" then
        -- Only transition from ReaderMenu, never from a file or plugin menu.
        local reader = package.loaded["apps/reader/readerui"]
        local book = reader and reader.instance
        if book and book.menu and book.config and book.config.onShowConfigMenu and menu.show_parent
            and book.menu.menu_container == menu.show_parent then
            menu:onClose()
            if not book.config.config_dialog then book.config:onShowConfigMenu() end
        end
    elseif action == "next_tab" or action == "previous_tab" then
        if menu.cur_tab and menu.bar and menu.bar.switchToTab then
            local count = #menu.bar.icon_widgets
            local step = action == "next_tab" and 1 or -1
            if count > 0 then menu.bar:switchToTab((menu.cur_tab - 1 + step) % count + 1) end
        end
    elseif action == "next_page" or action == "previous_page" then
        page(menu, action == "next_page" and 1 or -1)
    else
        local items, selected, chapter = rows(menu, kind)
        local row = items[selected]
        if action == "next" or action == "previous" then
            local step = action == "next" and 1 or -1
            local anchor = selected or chapter
            local target = anchor and anchor + step or (step > 0 and 1 or #items)
            if items[target] then focus(menu, items[target]) else page(menu, step) end
        elseif not row and (action == "select" or (kind == "toc" and action == "toggle")) then
            return focus(menu, items[chapter or 1])
        elseif action == "select" then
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

-- Apply a physical layout only to the intact default controller pair.
-- Captured keyboard keys, custom actions and explicitly empty rows keep
-- their raw Android bindings. Never rewrite a saved profile to switch layouts.
function M.layoutPair(bindings, layout)
    if layout ~= "nintendo" and layout ~= "playstation_xbox" then return end
    local select_row, back_row
    for i, binding in ipairs(bindings) do
        if binding.scope == "controllers" then
            local action = binding.actions and binding.actions.navigation
            if binding.keycode == 96 then
                if select_row or action ~= "select" then return end
                select_row = i
            elseif binding.keycode == 97 then
                if back_row or action ~= "back" then return end
                back_row = i
            end
        end
    end
    if select_row and back_row then
        local right = layout == "nintendo" and select_row or back_row
        local bottom = layout == "nintendo" and back_row or select_row
        return { right = right, bottom = bottom }
    end
end

local function navigationIndex(bindings, layout)
    local index = Bindings.index(bindings)
    local pair = M.layoutPair(bindings, layout)
    if not pair then return index end
    return function(code, info)
        local slot = index(code, info)
        if slot ~= pair.bottom and slot ~= pair.right then return slot end
        -- BOOX reports the Micro in D-input mode as bottom=B and right=A.
        -- Standard Android gamepads report bottom=A and right=B.
        local micro = info.vendor_id == 0x2dc8 and info.product_id == 0x9020
        local bottom_code = micro and 97 or 96
        return code == bottom_code and pair.bottom or pair.right
    end
end

function M.router(ui, base, menus, toc, plugins, dialogs, keyLabel, layout)
    local profiles = { menu = menus, toc = toc, plugins = plugins or {}, dialogs = dialogs or {} }
    local index = {}
    for kind, rows_for_kind in pairs(profiles) do index[kind] = navigationIndex(rows_for_kind, layout) end
    profiles.files, index.files = profiles.menu, index.menu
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
        if kind == "files" then
            -- Files bindings (including Nothing) take priority over Menu defaults.
            local explicit = base(code, info)
            if explicit then return explicit end
        end
        local slot = index[kind](code, info)
        if not slot then return end
        local binding_action = profiles[kind][slot].actions.navigation
        local picker_items = dialog == "picker" and menu.item_table
        local files = kind == "files" or dialog == "grid" or dialog == "path"
        local captured_layout = (files or kind == "toc" or kind == "dialogs") and menu.layout
        -- Run only on a press, outside the native input pump. A second press
        -- queued before Close must never land in the book or a new dialog.
        return function()
            ui:nextTick(function()
                local target, profile, subtype = current(ui)
                if not binding_action or target ~= menu or profile ~= kind or subtype ~= dialog then return end
                if captured_layout and menu.layout ~= captured_layout then return end
                local action = menuAction(menu, binding_action)
                if files then
                    local ok, err = pcall(navigateFiles, menu, action, code, kind == "files", dialog == "path")
                    if not ok then require("logger").warn("File navigation failed:", err) end
                elseif dialog == "picker" then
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
                    local ok, err = pcall(navigate, menu, kind, action)
                    if not ok then require("logger").warn("Menu navigation failed:", err) end
                end
            end)
        end
    end
end

return M
