-- The encyclopedia's list, shared by the tabs (each its own, in its pane):
-- a column of entries (ns.EntryRows:CreateEntryRow's rows, drawn by its owner)
-- and section labels, scrolled with the mouse wheel, a thin thumb along its
-- right edge saying where the rows shown sit among the items, and a status
-- text centered in it (why nothing is listed).
--
-- A label is the quest log's header (QuestLogHeaderTemplate's own templates,
-- ListHeaderVisualTemplate and ListHeaderCodeTemplate, on our own frame):
-- Blizzard's header bar, its title and count (whole in a tooltip when cut),
-- and with a click handler the minus or plus of a section that collapses.
-- Collapsing is the tab's business: it lists the section's entries again or
-- leaves them out.
--
-- One entry is picked (the one the window shows, `SameEntry`: its kind and
-- ID): its row is marked, Up and Down move from it to the next entry (labels
-- skipped), Enter takes it again (the first entry when none is). The pick and
-- the scroll stay across SetItems (clamped to the items left), unless the
-- tab asks to start from the top (a new search).
--
-- Virtual: only the rows shown exist, reused as the list scrolls, so a list
-- of thousands costs what twelve rows do.
--
--   local list = Encyclopedia.List:Create(parent, {
--       DrawRow = function(row, entry) end,      -- draws an entry on its row
--       OnPick = function(entry) end,            -- a click, Up, Down or Enter on an entry
--       OnLabelClick = function(item) end,       -- optional: a label's click (collapse)
--       OnRowEnter = function(row, entry) end,   -- optional: its tooltip
--   })
--   list:SetItems(items, fromTop)  -- entries { kind, id, ids, ... } and
--                                  -- labels { label = true, text, count, collapsed }
--   list:SetStatus(text)           -- nil hides it
--   list:SetPicked(entry)
--   list:MovePick(step), list:PickCurrent()
--   list:Redraw(kind, id)          -- all rows, or those showing the entry
--   list:GetItems(), list:GetRows(), list:GetStatus()  -- for tests

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local List = {}
Encyclopedia.List = List

local ListMixin = {}
ListMixin.__index = ListMixin

local ROW_HEIGHT = 36
-- QuestLogHeaderTemplate's.
local LABEL_HEIGHT = 22
local LABEL_TEMPLATES = "ListHeaderVisualTemplate, ListHeaderCodeTemplate"
local ROW_ICON_SIZE = 26
-- The icon, centered on the row's left this far in.
local ROW_ICON_X = 8
local LEVEL_WIDTH = 44
-- From the list's edges to its rows; the thumb's room on the right.
local INSET = 4
local SCROLL_WIDTH = 6
local SCROLL_THUMB_MIN_HEIGHT = 16
-- The status text's margins.
local STATUS_MARGIN = 20

local function SameEntry(a, b)
    return a ~= nil and b ~= nil and a.kind == b.kind and a.id == b.id
end

local function HeightOf(item)
    return item.label and LABEL_HEIGHT or ROW_HEIGHT
end

-- The height the rows have: the list's, inside its insets.
local function RowsHeight(list)
    return list.frame:GetHeight() - INSET * 2
end

-- The largest offset: the last items fill the list.
local function MaxOffset(list)
    local height, used = RowsHeight(list), 0
    local index = #list.items
    while index >= 1 do
        used = used + HeightOf(list.items[index])
        if used > height then
            break
        end
        index = index - 1
    end
    return index
end

local function ClampOffset(list)
    list.offset = math.max(0, math.min(MaxOffset(list), list.offset))
end

-- Rows ------------------------------------------------------------------------

local function OnEntryClick(row)
    if row.entry then
        row.list:Pick(row.entry)
    end
end

local function OnEntryEnter(row)
    if row.entry and row.list.options.OnRowEnter then
        row.list.options.OnRowEnter(row, row.entry)
    end
end

local function CreateEntryRow(list)
    local row = ns.EntryRows:CreateEntryRow(list.frame, ROW_ICON_SIZE, ROW_ICON_X, LEVEL_WIDTH)
    row:SetHeight(ROW_HEIGHT)
    ns.EntryRows:AddSelectedTexture(row)
    row.list = list
    row:SetScript("OnClick", OnEntryClick)
    row:SetScript("OnEnter", OnEntryEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- As QuestLogHeaderCodeMixin's click handler.
local function OnLabelClick(row)
    local list, item = row.list, row.item
    if item and list.options.OnLabelClick then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        list.options.OnLabelClick(item)
    end
end

-- The templates' own scripts color the title (grey, white under the mouse),
-- press it and show it whole in a tooltip when it's cut.
local function CreateLabelRow(list)
    local row = CreateFrame("Button", nil, list.frame, LABEL_TEMPLATES)
    row:SetHeight(LABEL_HEIGHT)
    row.list = list
    row:SetClickHandler(OnLabelClick)
    return row
end

local function DrawLabel(list, row, item)
    row.item = item
    local text = item.text or ""
    if item.count then
        text = text .. " " .. PARENS_TEMPLATE:format(item.count)
    end
    row:SetHeaderText(text)
    local collapsible = list.options.OnLabelClick ~= nil
    if collapsible then
        row:UpdateCollapsedState(item.collapsed)
    end
    row.CollapseButton:SetShown(collapsible)
end

-- Where the rows shown sit among the items, along the list's right edge.
local function DrawScrollThumb(list)
    local maxOffset = MaxOffset(list)
    local count = #list.items
    if maxOffset <= 0 or count == 0 then
        list.thumb:Hide()
        return
    end
    local track = RowsHeight(list)
    local height = math.max(SCROLL_THUMB_MIN_HEIGHT, track * (count - maxOffset) / count)
    local top = (track - height) * list.offset / maxOffset
    list.thumb:SetHeight(height)
    list.thumb:ClearAllPoints()
    list.thumb:SetPoint("TOPRIGHT", list.frame, "TOPRIGHT", -INSET, -INSET - top)
    list.thumb:Show()
end

local function Place(list, row, y)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", list.frame, "TOPLEFT", INSET, -INSET - y)
    row:SetPoint("TOPRIGHT", list.frame, "TOPRIGHT", -INSET - SCROLL_WIDTH, -INSET - y)
    row:Show()
end

-- Draws the items from the offset down, as many as fit.
local function Draw(list)
    ClampOffset(list)
    local height = RowsHeight(list)
    local y, entries, labels = 0, 0, 0
    wipe(list.shown)
    local index = list.offset + 1
    while list.items[index] do
        local item = list.items[index]
        local itemHeight = HeightOf(item)
        if y + itemHeight > height then
            break
        end
        local row
        if item.label then
            labels = labels + 1
            list.labelRows[labels] = list.labelRows[labels] or CreateLabelRow(list)
            row = list.labelRows[labels]
            DrawLabel(list, row, item)
        else
            entries = entries + 1
            list.entryRows[entries] = list.entryRows[entries] or CreateEntryRow(list)
            row = list.entryRows[entries]
            row.entry = item
            list.options.DrawRow(row, item)
            row.Selected:SetShown(SameEntry(item, list.picked))
        end
        Place(list, row, y)
        table.insert(list.shown, row)
        y = y + itemHeight
        index = index + 1
    end
    for unused = entries + 1, #list.entryRows do
        list.entryRows[unused].entry = nil
        list.entryRows[unused]:Hide()
    end
    for unused = labels + 1, #list.labelRows do
        list.labelRows[unused].item = nil
        list.labelRows[unused]:Hide()
    end
    DrawScrollThumb(list)
end

-- Picking -----------------------------------------------------------------------

local function PickedIndex(list)
    if not list.picked then
        return nil
    end
    for index, item in ipairs(list.items) do
        if not item.label and SameEntry(item, list.picked) then
            return index
        end
    end
end

-- The first entry from `index` on, going `step` (1 or -1).
local function NextEntry(list, index, step)
    while list.items[index] do
        if not list.items[index].label then
            return index
        end
        index = index + step
    end
end

-- Keeps the item at `index` among the rows shown, with its section's label
-- when it's the section's first entry.
local function ScrollTo(list, index)
    local top = index
    local above = list.items[index - 1]
    if above and above.label then
        top = index - 1
    end
    if top <= list.offset then
        list.offset = top - 1
        return
    end
    local height, used = RowsHeight(list), 0
    for shown = list.offset + 1, index do
        used = used + HeightOf(list.items[shown])
    end
    if used <= height then
        return
    end
    -- Scrolled down: `index` the last row shown.
    used = 0
    local first = index
    while first >= 1 do
        used = used + HeightOf(list.items[first])
        if used > height then
            break
        end
        first = first - 1
    end
    list.offset = first
end

-- Public ------------------------------------------------------------------------

function List:Create(parent, options)
    local list = setmetatable(
        { options = options, items = {}, offset = 0, entryRows = {}, labelRows = {}, shown = {} },
        ListMixin
    )
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT")
    frame:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT")
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        list:Scroll(delta)
    end)
    -- Laid out late: as many rows as now fit.
    frame:SetScript("OnSizeChanged", function()
        Draw(list)
    end)
    list.frame = frame
    list.thumb = frame:CreateTexture(nil, "OVERLAY")
    list.thumb:SetWidth(SCROLL_WIDTH - 2)
    list.thumb:SetColorTexture(1, 0.82, 0, 0.35)
    list.thumb:Hide()
    list.status = frame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    list.status:SetPoint("LEFT", frame, "LEFT", STATUS_MARGIN, 0)
    list.status:SetPoint("RIGHT", frame, "RIGHT", -STATUS_MARGIN, 0)
    list.status:Hide()
    return list
end

-- `fromTop`: scrolled back to the first item (a new search), else the
-- offset stays, clamped.
function ListMixin:SetItems(items, fromTop)
    self.items = items
    if fromTop then
        self.offset = 0
    end
    Draw(self)
end

function ListMixin:GetItems()
    return self.items
end

function ListMixin:SetStatus(text)
    self.status:SetText(text or "")
    self.status:SetShown(text ~= nil)
end

function ListMixin:GetStatus()
    return self.status:IsShown() and self.status:GetText() or nil
end

-- Marks the entry's row (none: nil), kept while the items change.
function ListMixin:SetPicked(entry)
    self.picked = entry
    Draw(self)
end

-- Picks `entry` as a click does: marked, then the tab told.
function ListMixin:Pick(entry)
    self:SetPicked(entry)
    self.options.OnPick(entry)
end

-- Up (-1) and Down (1): the entry `step` entries from the one picked, else
-- the first.
function ListMixin:MovePick(step)
    local index = PickedIndex(self)
    local target
    if not index then
        target = NextEntry(self, 1, 1)
    else
        local direction = step > 0 and 1 or -1
        target = index
        for _ = 1, math.abs(step) do
            local found = NextEntry(self, target + direction, direction)
            if not found then
                break
            end
            target = found
        end
    end
    if target then
        ScrollTo(self, target)
        self:Pick(self.items[target])
    end
end

-- Enter: the entry picked again, else the first.
function ListMixin:PickCurrent()
    local index = PickedIndex(self) or NextEntry(self, 1, 1)
    if index then
        ScrollTo(self, index)
        self:Pick(self.items[index])
    end
end

-- The wheel: `delta` items up (positive) or down.
function ListMixin:Scroll(delta)
    self.offset = self.offset - delta
    Draw(self)
end

-- The rows are drawn again (the player's progress changed).
-- The rows are drawn again: with `kind`, only while one shows the entry `id`
-- of `kind` (its data loaded).
function ListMixin:Redraw(kind, id)
    if not kind then
        Draw(self)
        return
    end
    for _, row in ipairs(self.shown) do
        if row.entry and row.entry.kind == kind and row.entry.id == id then
            Draw(self)
            return
        end
    end
end

-- The rows shown, top to bottom, labels included (row.entry, row.item).
function ListMixin:GetRows()
    local rows = {}
    for index, row in ipairs(self.shown) do
        rows[index] = row
    end
    return rows
end
