-- Android omits the non-touch focus layout for these two widgets. Derive
-- discrete page targets from the same painted cells KOReader uses for taps.
local M = {}

-- Keep one range per visible row, even in a dense full-book overview.
local function visibleRows(w)
    local rows = {}
    if w.grid then
        local line
        for i = 1, w.nb_grid_items do
            if (i - 1) % w.nb_cols == 0 then line = nil end
            local tile = w.grid[i]
            if tile.page_idx and tile.dimen then
                if not line then
                    line = {first = tile.page_idx, index = i, column = (i - 1) % w.nb_cols}
                    rows[#rows + 1] = line
                end
                line.last = tile.page_idx
            end
        end
        return rows
    end
    local offset = w.cropping_widget._scroll_offset_y
    local y = 0
    while y < w.crop_height do
        local row, _, top, height = w:getVGroupRowAtY(y)
        if not row or top + height - offset <= y then break end
        local bottom = math.min(w.crop_height, top + height - offset)
        if row.start_page and bottom - y >= 4 then
            rows[#rows + 1] = {
                first = row.start_page, last = row.end_page, column = 0,
                source = row, y = w.title_bar_h + y, h = bottom - y,
            }
        end
        y = top + height - offset
    end
    return rows
end

local function bounds(w, line, page)
    if w.grid then
        local index = line.index + page - line.first
        local tile = w.grid[index]
        if not tile or tile.page_idx ~= page then return end
        local d = tile.dimen
        if d and d.x and d.y and d.w > 0 and d.h > 0 then
            return {page=page, source=tile, index=index, x=d.x, y=d.y, w=d.w, h=d.h}
        end
        return
    end
    local row = line.source
    local x = row:getPageX(page)
    local width = row:getPageX(page, true) - x
    if width <= 0 then return end
    local crop = w.cropping_widget
    return {
        page = page, source = row, x = crop.dimen.x + (crop._crop_dx or 0) + row.pages_frame_offset_x + x,
        y = line.y, w = width, h = line.h, offset = crop._scroll_offset_y,
    }
end

local function valid(w, cell)
    if not cell or cell.view ~= (w.grid or w.vgroup) then return false end
    if w.grid then
        local d = cell.source.dimen
        return w.grid[cell.index] == cell.source and cell.source.page_idx == cell.page
            and d and d.x == cell.x and d.y == cell.y
            and d.w == cell.w and d.h == cell.h
    end
    return cell.offset == w.cropping_widget._scroll_offset_y
        and w:getVGroupRowAtY(cell.y - w.title_bar_h) == cell.source
end

local function highlight(ui, w, cell)
    if not cell then return end
    if not w.bt_page_paint then
        local paint = w.paintTo
        w.bt_page_paint = true
        function w:paintTo(bb, x, y)
            paint(self, bb, x, y)
            local target = self.bt_page_focus
            if valid(self, target) then
                local width = math.max(1, math.min(4, math.floor(target.w / 3), math.floor(target.h / 3)))
                bb:paintBorder(target.x, target.y, target.w, target.h, width)
            else
                self.bt_page_focus = nil
            end
        end
    end
    cell.view = w.grid or w.vgroup
    w.bt_page_focus = cell
    ui:setDirty(w, "ui")
end

function M.handle(ui, w, action, delta, shoulder)
    local focus = w.bt_page_focus
    if not valid(w, focus) then focus = nil end
    local horizontal = action == "left" or action == "right"
    if shoulder or (not focus and horizontal) then
        if focus then w.bt_page_focus = nil; ui:setDirty(w, "ui") end
        if delta < 0 then return w:onScrollPageUp() end
        return w:onScrollPageDown()
    end
    if not focus and action == "previous" then return w:onScrollRowUp() end
    if not focus and action == "next" then return w:onScrollRowDown() end
    if action == "select" and focus then
        local pos = require("ui/geometry"):new{
            x=focus.x + math.floor(focus.w / 2), y=focus.y + math.floor(focus.h / 2), w=0, h=0,
        }
        return w:onTap(nil, {pos=pos, ges="tap"})
    end
    if action ~= "select" and not horizontal and action ~= "previous" and action ~= "next" then return end
    local rows = visibleRows(w)
    if not rows[1] then return end
    local page = focus and focus.page or w.focus_page or w.cur_page or rows[1].first
    for y, line in ipairs(rows) do
        if page >= line.first and page <= line.last then
            if not focus then return highlight(ui, w, bounds(w, line, page)) end
            local other = rows[y + delta]
            if horizontal then
                local target = page + delta
                if target >= line.first and target <= line.last then
                    return highlight(ui, w, bounds(w, line, target))
                elseif other then
                    return highlight(ui, w, bounds(w, other, delta > 0 and other.first or other.last))
                end
            elseif other then
                local col = line.column + page - line.first
                local target = other.first + math.max(0, col - other.column)
                return highlight(ui, w, bounds(w, other, math.min(target, other.last)))
            end
            return
        end
    end
    return highlight(ui, w, bounds(w, rows[1], rows[1].first))
end

return M
