-- The details pane's layout (details.lua): the page's lines placed one
-- under the other from the top of its content, from pooled widgets: texts,
-- facts in a grid, sections' titles over a divider, rows; and what the
-- page's search finds, every list of rows going through it. The pane, its
-- blocks and its sections draw through it; it notes what is shown, for tests.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local Layout = {}
Encyclopedia.Layout = Layout

-- From the content's edges to what it shows.
local PADDING = 12
-- The scroll frame's inset in the pane, on each side.
local SCROLL_INSET = 4
-- Between facts side by side, and reward buttons.
local GAP = 10
-- Between two lines of text.
local LINE_GAP = 2
-- Room above the facts, setting them apart from what comes before; under each row of them.
local FACTS_MARGIN = 10
local FACT_ROW_GAP = 8
local FACT_COLUMNS = 3
-- Room above each section, so sections read apart; under its title; under its divider.
local SECTION_GAP = 12
local SECTION_TITLE_GAP = 3
local DIVIDER_GAP = 5

-- The pane's, its blocks' and its sections'.
Layout.PADDING = PADDING
Layout.SCROLL_INSET = SCROLL_INSET
Layout.GAP = GAP
Layout.LINE_GAP = LINE_GAP
Layout.FACTS_MARGIN = FACTS_MARGIN
Layout.SECTION_GAP = SECTION_GAP
Layout.SECTION_TITLE_GAP = SECTION_TITLE_GAP

-- The pane (its width), and its scroll frame's content, drawn in (Attach).
local pane, content
-- The search the page is drawn with (ns:PrepareSearch's; nil: none).
local applied
-- The texts searched, folded, until another entry is shown.
local folded = {}
-- Text of every line shown, in order (for tests).
local shownText = {}
-- The rows shown, by list, in order (for tests).
local rows = { link = {}, rank = {}, chain = {}, lootMore = {} }

-- Pools ----------------------------------------------------------------------------
-- Widgets of a kind, reused from one entry to the next: Blizzard's pools,
-- whose ReleaseAll hides them all and clears their anchors.

local pools = {}

local function Acquire(pool)
    local object = pool:Acquire()
    object:Show()
    return object
end

-- A frame of the pool `name`, created by `create(content)` when none is free.
local function AcquireRow(name, create)
    local pool = pools[name]
    if not pool then
        pool = CreateObjectPool(function()
            return create(content)
        end, Pool_HideAndClearAnchors)
        pools[name] = pool
    end
    return Acquire(pool)
end

local function ReleaseAll()
    for _, pool in pairs(pools) do
        pool:ReleaseAll()
    end
end

-- Draws in `scrollChild`, the content of `parent`'s scroll frame (Details:Create).
function Layout:Attach(parent, scrollChild)
    pane, content = parent, scrollChild
    pools.text = CreateFontStringPool(content, "ARTWORK", 0, "GameFontHighlight")
    pools.divider = CreateTexturePool(content, "ARTWORK", 0)
end

-- The page drawn anew: every widget released, nothing noted shown.
function Layout:Clear()
    ReleaseAll()
    wipe(shownText)
    for _, list in pairs(rows) do
        wipe(list)
    end
end

-- Layout ----------------------------------------------------------------------------
-- Places lines one under the other from the top of the pane's content.

function Layout:Width()
    return math.max(1, pane:GetWidth() - SCROLL_INSET * 2 - PADDING * 2)
end

-- Notes a text shown (for tests).
function Layout:Record(text)
    table.insert(shownText, text)
end

-- A text at `x` (from the left margin), `width` wide (the rest of the line by
-- default), wrapped; returns it. Doesn't move down: see Text.
function Layout:Place(text, font, x, top, width, r, g, b)
    local line = Acquire(pools.text)
    line:SetFontObject(font or "GameFontHighlight")
    -- Reused lines keep what they were given before: a right column's alignment.
    line:SetJustifyH("LEFT")
    line:SetWidth(width or (self:Width() - (x or 0)))
    line:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING + (x or 0), -top)
    line:SetText(text)
    line:SetTextColor(r or 1, g or 1, b or 1)
    self:Record(text)
    return line
end

-- Notes a row shown in the list `name` ("link", "rank", "chain", "lootMore";
-- for tests).
function Layout:RecordRow(name, row)
    table.insert(rows[name], row)
end

function Layout:Height(line)
    return math.max(line:GetStringHeight(), 1)
end

-- A line of text, then down.
function Layout:Text(text, font, r, g, b)
    local line = self:Place(text, font, 0, self.top, nil, r, g, b)
    self.top = self.top + self:Height(line) + LINE_GAP
    return line
end

-- Facts ({ label, value, color }) in a grid, FACT_COLUMNS a row, centered:
-- each its label small and gold, its value under it, a row of fewer facts
-- sharing the width between them. Facts without a value are left out.
function Layout:Facts(facts)
    local listed = {}
    for _, fact in ipairs(facts) do
        if fact.value and fact.value ~= "" then
            listed[#listed + 1] = fact
        end
    end
    if #listed == 0 then
        return
    end
    self:Gap(FACTS_MARGIN)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    for first = 1, #listed, FACT_COLUMNS do
        local columns = math.min(FACT_COLUMNS, #listed - first + 1)
        local width = (self:Width() - GAP * (columns - 1)) / columns
        local rowHeight = 0
        for column = 0, columns - 1 do
            local fact = listed[first + column]
            local x = column * (width + GAP)
            local label = self:Place(fact.label, "GameFontNormalSmall", x, self.top, width, r, g, b)
            label:SetJustifyH("CENTER")
            local valueTop = self.top + self:Height(label) + LINE_GAP
            local value = self:Place(fact.value, "GameFontHighlight", x, valueTop, width, ns.EntryRows:RGB(fact.color))
            value:SetJustifyH("CENTER")
            rowHeight = math.max(rowHeight, self:Height(label) + LINE_GAP + self:Height(value))
        end
        self.top = self.top + rowHeight + FACT_ROW_GAP
    end
end

-- Left and right texts on one line (a stat and its value, damage and speed).
function Layout:Columns(left, right, leftColor, rightColor)
    local width = self:Width()
    local r, g, b = ns.EntryRows:RGB(leftColor)
    local line = self:Place(left or "", "GameFontHighlight", 0, self.top, width, r, g, b)
    if right and right ~= "" then
        r, g, b = ns.EntryRows:RGB(rightColor)
        local rightLine = self:Place(right, "GameFontHighlight", 0, self.top, width, r, g, b)
        rightLine:SetJustifyH("RIGHT")
    end
    self.top = self.top + self:Height(line) + LINE_GAP
end

function Layout:Gap(height)
    self.top = self.top + (height or GAP)
end

function Layout:Divider()
    local divider = Acquire(pools.divider)
    divider:SetHeight(1)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    divider:SetColorTexture(r, g, b, 0.25)
    divider:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -self.top)
    divider:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PADDING, -self.top)
    self.top = self.top + DIVIDER_GAP
end

-- A section's title ("Dropped by (12)"), over a divider.
function Layout:Section(title, count)
    self:Gap(SECTION_GAP)
    local text = count and L["interface.encyclopedia.sectionCount"]:format(title, count) or title
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    local line = self:Place(text, "GameFontNormal", 0, self.top, nil, r, g, b)
    self.top = self.top + self:Height(line) + SECTION_TITLE_GAP
    self:Divider()
end

-- A pooled frame of `name` (created by `create(content)`), placed at the
-- current line, `height` tall, full width; then down.
function Layout:Row(name, create, height)
    local row = AcquireRow(name, create)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -self.top)
    row:SetSize(self:Width(), height)
    self.top = self.top + height
    return row
end

-- A pooled frame of `name` (created by `create(content)`) at `x` (from the
-- left margin), `width` wide and `height` tall, on the current line;
-- returns it. Doesn't move down: see Row.
function Layout:PlaceRow(name, create, x, width, height)
    local row = AcquireRow(name, create)
    row:SetSize(width, height)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING + x, -self.top)
    return row
end

-- The page's search (ns:PrepareSearch's; nil: none), drawn with from the
-- page's next draw.
function Layout:SetSearch(search)
    applied = search
end

function Layout:GetSearch()
    return applied
end

-- Forgets the texts searched: another entry is shown.
function Layout:ForgetSearched()
    wipe(folded)
end

-- Whether the page is drawn searched: its rows only, those found.
function Layout:IsSearching()
    return applied ~= nil
end

-- Whether the page's search finds one of the texts (nil or empty: skipped);
-- any, without a search.
function Layout:Finds(...)
    if not applied then
        return true
    end
    for index = 1, select("#", ...) do
        local text = select(index, ...)
        if text and text ~= "" then
            local fold = folded[text]
            if not fold then
                fold = ns:FoldSearchText(text)
                folded[text] = fold
            end
            if ns:ScoreSearch(applied, fold, false) > 0 then
                return true
            end
        end
    end
    return false
end

-- Of the rows a section is about to list, those the page's search keeps
-- (IsFound(entry), from Layout:Finds), in their order; all of them without a
-- search. Every list of rows goes through it: the page counts what it lists
-- (the search box shows from details.lua's SEARCH_FROM) and what a search found.
function Layout:Filter(list, IsFound)
    self.listed = self.listed + #list
    if not applied then
        return list
    end
    local found = {}
    for _, entry in ipairs(list) do
        if IsFound(entry) then
            found[#found + 1] = entry
        end
    end
    self.found = self.found + #found
    return found
end

-- Whether the page's search finds the entry `id` of `kind`, by what its row
-- says: its name, its grey line, an NPC's title.
local function IsEntryFound(kind, id)
    local linked = Encyclopedia.Sources:Get(kind, id)
    return linked ~= nil and Layout:Finds(linked.name, linked.subName, Describe:GetSubtitle(linked))
end

-- A link's ({ kind, id }).
local function IsLinkFound(link)
    return IsEntryFound(link.kind, link.id)
end

-- Handed to Layout:Filter by the sections listing links.
Layout.IsEntryFound = IsEntryFound
Layout.IsLinkFound = IsLinkFound

-- Every text shown, one per line (for tests).
function Layout:GetText()
    return table.concat(shownText, "\n")
end

-- The rows shown in the list `name` (RecordRow), in order (for tests).
function Layout:GetRows(name)
    return { unpack(rows[name]) }
end
