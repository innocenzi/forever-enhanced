-- The details pane: the entry shown, top to bottom.
--   Back      the name of the entry opened before, while there is one, after
--             an arrow; a click returns to it.
--   Header    its icon (an item's framed in its quality color, an NPC's
--             round portrait, a quest's mark by the player's progress, a
--             known spell's check), name, an NPC's title or a
--             spell's rank or else the kind, and an NPC's level on the
--             right, colored by difficulty, its rank (Elite) under it.
--   Body      by kind: an item's own lines (itemblock.lua, from the client's
--             tooltip data, laid out here instead of a tooltip), a spell's
--             (spellblock.lua, the same way) and its ranks (ranks.lua); an
--             NPC's model, then its facts (type, reaction, health, roles;
--             npcblock.lua); an object's (what it is, the professions it
--             serves, the skill it needs; objectblock.lua); a quest's facts
--             (completed, in the quest log, or why it can't be taken, now or
--             ever, first, in red; where it sits in its chain last),
--             objectives, rewards (item buttons, as the quest log's) and the
--             spells they teach (the sections drawn in the body, Kinds), then
--             its chain (chain.lua): the quests before it, after it, and what
--             the chain continues with (questpage.lua).
--   Places    every map it is on, or an item's Fished in (places.lua).
--             A dungeon's: its map (dungeons/page.lua), its quests, then its
--             bosses with their loot (dungeons/bosses.lua).
--   Sections  its links by section (kinds.lua, sections.lua): each linked
--             entry a row (ns.EntryRows:CreateEntryRow) with its icon, name,
--             a grey line, and on the right a drop's chance, a reagent's
--             count, what a trainer asks, or a level (a spell's: the level it
--             needs; a quest of the other faction only, its crest); a click
--             opens it.
-- Everything is laid out top to bottom by Layout (layout.lua), from pooled
-- widgets (Blizzard's pools), and the pane scrolls with the mouse wheel.
--
-- Search. A page listing SEARCH_FROM rows or more has a search box over it
-- (SearchBoxTemplate, as the tabs' own over their list), which stays as the
-- page scrolls. What is typed keeps the rows saying it (Layout:Filter: a
-- row's name, its grey line, an NPC's title; ns:ScoreSearch, letters in
-- order aside), under their sections, counted anew; the entry's own lines
-- and facts, and the sections left without a row, go, as do the folds (a
-- chain's And N more, a boss's rare drops: every row found is listed), a boss
-- found by its name keeping its loot as it was. The page is searched on the
-- frame after the last keystroke, from its top, once every linked entry is
-- read (their names: over frames for a chest's hundreds of items,
-- ns:CreateFrameBudget), and until another entry is shown; a tab left keeps
-- it (GetView). The box's keys are the tabs' boxes' (Window:HookSearchBox).
--
-- The item's icon takes modified clicks (link, dressing room) as items do in
-- the saved bank: Blizzard's code then opens the dressing room, not ours.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Layout = Encyclopedia.Layout

local Details = {}
Encyclopedia.Details = Details

-- (layout.lua's)
local PADDING, SCROLL_INSET, LINE_GAP, FACTS_MARGIN =
    Layout.PADDING, Layout.SCROLL_INSET, Layout.LINE_GAP, Layout.FACTS_MARGIN
local ICON_SIZE = 44
-- From the header's icon to its texts.
local HEADER_TEXT_GAP = 14
-- Under the header.
local HEADER_MARGIN = 8
local LEVEL_WIDTH = 56
local WHEEL_STEP = 40
-- Back: its arrow (a square, as tall as the button), the text after it, the
-- room the line takes above the header.
local BACK_ARROW = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"
local BACK_HEIGHT = 18
local BACK_ARROW_X = -4
local BACK_TEXT_GAP = 3
-- The button's width past its text's: the arrow and a margin.
local BACK_EXTRA_WIDTH = 25
local BACK_LINE_HEIGHT = 28
-- The search box, from the pane's top left and right, as the tabs' own over
-- their list (search.lua); the room it takes over the page.
local SEARCH_X, SEARCH_Y, SEARCH_RIGHT = 13, -8, -9
local SEARCH_HEIGHT = 20
local SEARCH_ROOM = 31
-- A page listing fewer rows is read at a glance: no search box.
local SEARCH_FROM = 10

local pane, scroll, content, emptyText, searchBox
local header = {}
-- The entry shown: its record, or nil.
local shown
-- The page's search: what is typed, folded ("": nothing), which the search
-- the page is drawn with (Layout:SetSearch) follows on the next frame, or
-- once the linked entries are read.
local typed = ""
local searchQueued = false
-- The linked entries a search reads first: { record, links, position (the
-- next to read) }, of the entry shown last searched.
local reading
local budget = ns:CreateFrameBudget()
-- { open(kind, id), back(), backName() }: the window's.
local callbacks

-- Header ----------------------------------------------------------------------------

local function OnIconEnter(button)
    if shown then
        Describe:SetEntryTooltip(button, shown.kind, shown.id)
    end
end

local function OnIconClick()
    if shown and shown.kind == "item" then
        local _, link = C_Item.GetItemInfo(shown.id)
        if link then
            HandleModifiedItemClick(link)
        end
    end
end

local function CreateHeader()
    local back = CreateFrame("Button", nil, content)
    back:SetHeight(BACK_HEIGHT)
    back.Arrow = back:CreateTexture(nil, "ARTWORK")
    back.Arrow:SetTexture(BACK_ARROW)
    back.Arrow:SetSize(BACK_HEIGHT, BACK_HEIGHT)
    back.Arrow:SetPoint("LEFT", BACK_ARROW_X, 0)
    back.Text = back:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    back.Text:SetPoint("LEFT", back.Arrow, "RIGHT", BACK_TEXT_GAP, 0)
    back:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    back:SetScript("OnClick", function()
        callbacks.back()
    end)
    header.Back = back
    Details.BackButton = back

    local iconButton = CreateFrame("Button", nil, content)
    iconButton:SetSize(ICON_SIZE, ICON_SIZE)
    iconButton:SetScript("OnEnter", OnIconEnter)
    iconButton:SetScript("OnLeave", GameTooltip_Hide)
    iconButton:SetScript("OnClick", OnIconClick)
    ns.EntryRows:CreateFramedIcon(iconButton, ICON_SIZE)
    header.IconButton = iconButton
    Details.IconButton = iconButton
end

-- Stacks the lines at `x`, the stack centered on the header's icon (whose
-- top is `top`) when shorter than it; returns the stack's bottom.
local function CenterOnIcon(lines, x, top)
    local height = -LINE_GAP
    for _, line in ipairs(lines) do
        height = height + Layout:Height(line) + LINE_GAP
    end
    local lineTop = top + math.max(0, (ICON_SIZE - height) / 2)
    for _, line in ipairs(lines) do
        line:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING + x, -lineTop)
        lineTop = lineTop + Layout:Height(line) + LINE_GAP
    end
    return lineTop
end

local function DrawHeader(record)
    local top = PADDING
    local back = callbacks.backName()
    header.Back:SetShown(back ~= nil)
    if back then
        header.Back:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -top + LINE_GAP)
        header.Back.Text:SetText(back)
        header.Back:SetWidth(header.Back.Text:GetStringWidth() + BACK_EXTRA_WIDTH)
        top = top + BACK_LINE_HEIGHT
    end

    -- A record no source names (Details:Show's stand-in for an entry none
    -- knows) is drawn as an unknown entry of its kind: its kind's icon.
    local named = record.name and record

    header.IconButton:ClearAllPoints()
    header.IconButton:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -top)
    Describe:DrawFramedIcon(header.IconButton, record.kind, named)

    local x = ICON_SIZE + HEADER_TEXT_GAP
    -- An NPC's level on the right; a quest's two are among its facts.
    local levelText, levelColor
    if record.kind ~= "quest" then
        levelText, levelColor = Describe:GetLevel(record)
    end
    local textWidth = Layout:Width() - x - (levelText and LEVEL_WIDTH or 0)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()

    -- The name and one line under it: an NPC's title (as the game shows it),
    -- a spell's rank, else the kind. Where it is goes in its Places section
    -- (or a quest's facts), what it is in its facts.
    local lines = {}
    local name = Layout:Place(Describe:GetName(named), "GameFontNormalLarge", x, top, textWidth)
    name:SetTextColor(Describe:GetColor(record))
    table.insert(lines, name)
    if record.subName then
        table.insert(lines, Layout:Place(("<%s>"):format(record.subName), "GameFontHighlightSmall", x, top, textWidth))
    else
        -- (a raid says so: the kind's own name is a dungeon's)
        local kind = record.spellRank
            or record.kind == "dungeon" and Describe:GetSubtitle(record)
            or Encyclopedia.Kinds:GetName(record.kind)
        table.insert(lines, Layout:Place(kind, "GameFontNormalSmall", x, top, textWidth, r, g, b))
    end
    local textBottom = CenterOnIcon(lines, x, top)

    if levelText then
        local width = Layout:Width() - LEVEL_WIDTH
        local level = Layout:Place(levelText, "GameFontNormalLarge", width, top, LEVEL_WIDTH)
        level:SetJustifyH("RIGHT")
        level:SetTextColor(ns.EntryRows:RGB(levelColor))
        local levelLines = { level }
        local rank = Describe:GetRank(record)
        if rank then
            local rankLine = Layout:Place(rank, "GameFontNormalSmall", width, top, LEVEL_WIDTH, r, g, b)
            rankLine:SetJustifyH("RIGHT")
            table.insert(levelLines, rankLine)
        end
        CenterOnIcon(levelLines, width, top)
    end

    Layout.top = math.max(top + ICON_SIZE, textBottom) + HEADER_MARGIN
end

-- Pane ------------------------------------------------------------------------------

-- The search box's, below (Search).
local OnSearchTextChanged

-- The search box shown or not, the page under it or filling the pane.
local function LayOutSearch(isShown)
    searchBox:SetShown(isShown)
    scroll:SetPoint("TOPLEFT", SCROLL_INSET, isShown and -SEARCH_ROOM or -SCROLL_INSET)
end

-- The page's search is `text` (as typed), drawn with at the next Refresh:
-- nothing queued.
local function SetSearch(text)
    typed = ns:FoldSearchText(text)
    Layout:SetSearch(typed ~= "" and ns:PrepareSearch(typed) or nil)
    if searchBox:GetText() ~= text then
        -- (its OnTextChanged finds nothing changed)
        searchBox:SetText(text)
    end
end

-- Creates the pane in `parent`. callbacks: { open(kind, id): a link was
-- clicked; back(): Back was; backName(): the name of the entry Back returns
-- to, nil for none }.
function Details:Create(parent, paneCallbacks)
    callbacks = paneCallbacks
    pane = parent

    -- Over the page, shown once it lists enough (LayOutSearch).
    searchBox = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
    searchBox:SetHeight(SEARCH_HEIGHT)
    searchBox:SetPoint("TOPLEFT", pane, "TOPLEFT", SEARCH_X, SEARCH_Y)
    searchBox:SetPoint("RIGHT", pane, "RIGHT", SEARCH_RIGHT, 0)
    searchBox:SetAutoFocus(false)
    searchBox.Instructions:SetText(L["interface.encyclopedia.searchPage"])
    searchBox:HookScript("OnTextChanged", OnSearchTextChanged)
    searchBox:Hide()
    Details.SearchBox = searchBox

    scroll = CreateFrame("ScrollFrame", nil, pane)
    scroll:SetPoint("TOPLEFT", SCROLL_INSET, -SCROLL_INSET)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_INSET, SCROLL_INSET)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        local offset = math.max(0, math.min(range, self:GetVerticalScroll() - delta * WHEEL_STEP))
        self:SetVerticalScroll(offset)
    end)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    Details.ScrollFrame = scroll
    Layout:Attach(pane, content)

    emptyText = pane:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyText:SetPoint("CENTER")
    emptyText:SetText(L["interface.encyclopedia.nothingShown"])

    CreateHeader()
end

-- The text the pane says while it shows no entry (a tab's own hint), nil
-- for the default one.
function Details:SetEmptyText(text)
    if emptyText then
        emptyText:SetText(text or L["interface.encyclopedia.nothingShown"])
    end
end

-- The text said while no entry is shown, nil while one is (for tests).
function Details:GetEmptyText()
    return emptyText and emptyText:IsShown() and emptyText:GetText() or nil
end

-- Shows the entry `id` of `kind` (nil: none). `ids`: every ID of a grouped
-- name, shown as one entry (Sources:GetGroup), or nil.
function Details:Show(kind, id, ids)
    -- A spell's page is one rank's: its ranks are a section of it.
    if kind == "spell" and ids and #ids > 1 then
        id, ids = Encyclopedia.Ranks:PickForPlayer(ids), nil
    end
    -- The same entry shown again (its data loaded) keeps its search.
    local same = shown ~= nil and shown.kind == kind and shown.id == id
    shown = kind and (Encyclopedia.Sources:GetGroup(kind, ids or { id }) or { kind = kind, id = id, links = {} }) or nil
    Encyclopedia.QuestPage:SetLeadsExpanded(false)
    Encyclopedia.DungeonBosses:SetLootExpanded({})
    if searchBox and not same then
        SetSearch("")
        Layout:ForgetSearched()
        -- The keyboard back to the game: a link followed, not a search going on.
        searchBox:ClearFocus()
    end
    self:Refresh()
end

-- Follows a link of the page: the window opens the entry `id` of `kind`.
function Details:OpenLink(kind, id)
    callbacks.open(kind, id)
end

-- The entry's own lines and facts, by kind.
local function DrawBody(record)
    if record.kind == "item" then
        Encyclopedia.ItemBlock:Draw(Layout, record)
    elseif record.kind == "spell" then
        Encyclopedia.SpellBlock:Draw(Layout, record)
    elseif record.kind == "npc" then
        Encyclopedia.NPCBlock:Draw(Layout, record)
    elseif record.kind == "object" then
        Encyclopedia.ObjectBlock:Draw(Layout, record)
    elseif record.kind == "dungeon" then
        Encyclopedia.DungeonPage:Draw(Layout, record, callbacks.open)
    end
end

function Details:Refresh()
    if not pane then
        return
    end
    Layout:Clear()
    Details.ChainMoreButton = nil
    emptyText:SetShown(shown == nil)
    content:SetShown(shown ~= nil)
    if not shown then
        LayOutSearch(false)
        return
    end
    local record = shown
    content:SetWidth(pane:GetWidth() - SCROLL_INSET * 2)
    Layout.top = 0
    -- The rows the page lists, and those of them its search found (Layout:Filter).
    Layout.listed, Layout.found = 0, 0
    DrawHeader(record)
    -- Searched, the page is its rows: those found, under their sections.
    local searching = Layout:IsSearching()
    if not searching then
        DrawBody(record)
    end
    if record.kind == "spell" then
        Encyclopedia.Ranks:Draw(record)
    elseif record.kind == "quest" then
        Encyclopedia.QuestPage:Draw(record)
    end
    Encyclopedia.Places:Draw(Layout, record)
    Encyclopedia.Places:DrawFishing(Layout, record)
    Encyclopedia.Sections:Draw(record)
    if record.kind == "dungeon" then
        Encyclopedia.DungeonBosses:Draw(record)
    end
    if searching and Layout.found == 0 then
        Layout:Gap(FACTS_MARGIN)
        Layout:Text(L["interface.encyclopedia.noResults"], "GameFontDisable")
    end
    content:SetHeight(Layout.top + PADDING)
    LayOutSearch(searching or Layout.listed >= SEARCH_FROM)
    scroll:SetVerticalScroll(0)
end

-- Draws the entry shown again, scrolled to `offset` (clamped to its height).
local function RefreshAt(offset)
    Details:Refresh()
    scroll:SetVerticalScroll(math.min(offset, math.max(0, content:GetHeight() - scroll:GetHeight())))
end

-- Search ----------------------------------------------------------------------------

-- Reads the linked entries of the entry shown (the search reads their names),
-- a frame's share of them: one read finds a line in megabytes of text, and a
-- chest holds hundreds. Returns whether all are read (their records are kept:
-- at once from then on).
local function ReadLinked()
    if not reading or reading.record ~= shown then
        local links = {}
        for _, list in pairs(shown.links) do
            for _, link in ipairs(list) do
                links[#links + 1] = link
            end
        end
        reading = { record = shown, links = links, position = 1 }
    end
    budget:Start()
    while reading.position <= #reading.links do
        local link = reading.links[reading.position]
        reading.position = reading.position + 1
        Encyclopedia.Sources:Get(link.kind, link.id)
        if budget:Spent() then
            return false
        end
    end
    return true
end

-- The page drawn with what is typed, from its top, once its linked entries
-- are read: over the next frames until then.
local function Search()
    searchQueued = false
    local applied = Layout:GetSearch()
    if not shown or typed == (applied and applied.text or "") then
        return
    end
    if typed ~= "" and not ReadLinked() then
        searchQueued = true
        C_Timer.After(0, Search)
        return
    end
    Layout:SetSearch(typed ~= "" and ns:PrepareSearch(typed) or nil)
    RefreshAt(0)
end

-- On the frame after the last keystroke.
function OnSearchTextChanged(box)
    local text = ns:FoldSearchText(box:GetText())
    if text == typed then
        return
    end
    typed = text
    if not searchQueued then
        searchQueued = true
        C_Timer.After(0, Search)
    end
end

-- Draws the entry shown again where it was scrolled to: the player's progress
-- changed (progress.lua), or a chain's And N more was clicked.
function Details:Redraw()
    if not pane or not shown then
        return
    end
    RefreshAt(scroll:GetVerticalScroll())
end

-- How the entry shown is seen: where it is scrolled to, whether the quests
-- it leads to, or a dungeon's rare drops, are listed (their line clicked),
-- and what its page is searched for. Kept by a tab left, put back as it shows
-- again (Restore).
function Details:GetView()
    return {
        scroll = scroll and scroll:GetVerticalScroll() or 0,
        leadsExpanded = Encyclopedia.QuestPage:GetLeadsExpanded(),
        lootExpanded = Encyclopedia.DungeonBosses:GetLootExpanded(),
        search = searchBox and searchBox:GetText() or "",
    }
end

-- The entry shown (just shown again) seen as `view` (GetView's) left it;
-- without one (a tab's first page), as any entry first is: the search of
-- another tab showing the same entry isn't this one's.
function Details:Restore(view)
    if not pane or not shown then
        return
    end
    if not view then
        if typed ~= "" then
            SetSearch("")
            self:Refresh()
        end
        return
    end
    Encyclopedia.QuestPage:SetLeadsExpanded(view.leadsExpanded)
    Encyclopedia.DungeonBosses:SetLootExpanded(view.lootExpanded or {})
    -- (its linked entries were read when it was searched: nothing to wait for)
    SetSearch(view.search or "")
    RefreshAt(view.scroll)
end

-- The entry shown: its record, or nil.
function Details:GetShown()
    return shown
end

-- Every text shown, one per line (for tests).
function Details:GetText()
    return Layout:GetText()
end

-- The rows of the links shown, in order (for tests).
function Details:GetLinkRows()
    return Layout:GetRows("link")
end

-- The lines showing and hiding a dungeon's rare drops, in order (for tests).
function Details:GetLootMoreButtons()
    return Layout:GetRows("lootMore")
end

-- The rows of a spell's ranks shown, in order (for tests).
function Details:GetRankRows()
    return Layout:GetRows("rank")
end

-- The rows of a quest's chain shown, in order (for tests).
function Details:GetChainRows()
    return Layout:GetRows("chain")
end
