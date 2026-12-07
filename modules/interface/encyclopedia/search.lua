-- The Encyclopedia tab (window.lua's first tab, the book): a search over
-- every entry. Its pane, laid out as Blizzard's Professions recipe list: a
-- search box (SearchBoxTemplate) and the Filter dropdown
-- (WowStyle1FilterDropdownTemplate: a radio per kind, All types first; its
-- reset button, shown while a kind is picked, puts All types back), then
-- the results in the list (list.lua), best first. Until a name is typed,
-- the list holds the entries last shown in the tab (Recently viewed, saved
-- per character, of the kind filtered), else asks for a name.
--
-- A result row (ns.EntryRows:CreateEntryRow): the entry's icon (its shape says
-- the kind: an NPC's round portrait, an item's square icon), its name, a grey
-- line saying what or where it is, and on the right an NPC's or a quest's
-- level colored by difficulty, an NPC's rank under it; a quest of the other
-- faction only bears its crest instead of its level, listed after the
-- player's. A quest's mark and a spell's check say the player's progress
-- (progress.lua; a spell's when a rank is known). The row of the result the
-- shown entry was opened from stays marked while links lead on.
--
-- Keys, in the search box (Window:HookSearchBox): Up and Down move through
-- the results, showing each; Enter shows the one picked (the first by
-- default). The window's key is this tab's: opened by it (or the palette's
-- Encyclopedia), the keyboard goes to the box, the last search kept and
-- selected (Window:FocusSearchBox); from the box, it closes the window.
--
-- Results come from the search index (index.lua), built as the tab first
-- shows; a search runs on the frame after the last keystroke, from the top
-- of the results. Left for another tab, the tab keeps its search and its
-- results.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Window = Encyclopedia.Window

local SearchTab = {
    id = "search",
    order = 1,
    icon = "Interface\\Icons\\INV_Misc_Book_09",
    -- Its key is the window's.
    binding = Encyclopedia.BINDING,
}
Encyclopedia.SearchTab = SearchTab

-- ProfessionsRecipeListTemplate's: the search box from the pane's top left,
-- the filter from its top right, the gap between them; the list under them.
local SEARCH_X, SEARCH_Y = 13, -8
local SEARCH_HEIGHT = 20
local FILTER_X, FILTER_Y = -8, -9
local SEARCH_GAP = 4
local LIST_TOP = 31
-- How many entries Recently viewed keeps.
local RECENT_COUNT = 10

local list, searchBox, filterDropdown
local kindFilter -- nil: every kind
local results, total = {}, 0
-- The text and kind the results listed were found for.
local searchedText, searchedKind
local searchQueued = false

local function IsShown()
    return Window:IsTabShown(SearchTab.id)
end

-- `Subtitle(subtitle)`: the grey line drawn instead of the entry's own (""
-- for none), if given.
local function DrawRow(row, entry, Subtitle)
    local record, subtitle
    if entry.kind == "spell" then
        -- Every rank in one entry: the first's record, under its skill line, not a rank.
        record = Encyclopedia.Sources:Get(entry.kind, entry.id)
        subtitle = record and (record.skillName or "")
    else
        record = Encyclopedia.Sources:GetGroup(entry.kind, entry.ids or { entry.id })
    end
    if Subtitle then
        subtitle = Subtitle(subtitle or (record and Describe:GetSubtitle(record)) or "")
    end
    local level, color, rank
    if record and (entry.kind == "npc" or entry.kind == "quest") then
        level, color = Describe:GetLevel(record)
    end
    if record and entry.kind == "npc" then
        rank = Describe:GetRank(record)
    end
    Describe:DrawEntryRow(row, entry.kind, record, level, color, rank, subtitle)
    if record and entry.kind == "spell" then
        ns.EntryRows:ShowKnown(row, Encyclopedia.Progress:IsAnyRankKnown(record))
    end
end

-- The entries last shown, latest first ({ kind, id, ids }), saved per
-- character.
local function GetRecent()
    local store = Encyclopedia:GetCharacterStore()
    if type(store.recent) ~= "table" then
        store.recent = {}
    end
    return store.recent
end

local function IsValidEntry(entry)
    return type(entry) == "table"
        and type(entry.kind) == "string"
        and Encyclopedia.Kinds:Get(entry.kind) ~= nil
        and type(entry.id) == "number"
        and (entry.ids == nil or type(entry.ids) == "table")
end

-- The latest first, once, as many as kept.
local function Remember(entry)
    local recent = GetRecent()
    for index = #recent, 1, -1 do
        local old = recent[index]
        if not IsValidEntry(old) or (old.kind == entry.kind and old.id == entry.id) then
            table.remove(recent, index)
        end
    end
    local ids = entry.ids and { unpack(entry.ids) } or nil
    table.insert(recent, 1, { kind = entry.kind, id = entry.id, ids = ids })
    for index = #recent, RECENT_COUNT + 1, -1 do
        recent[index] = nil
    end
end

-- Recently viewed under its label, the kind filtered, once the data is
-- loaded (their records drawn); entries no longer found left out.
local function RecentItems()
    local items = {}
    if not Encyclopedia.Index:IsReady() then
        return items
    end
    for _, entry in ipairs(GetRecent()) do
        if
            IsValidEntry(entry)
            and (kindFilter == nil or entry.kind == kindFilter)
            and Encyclopedia.Sources:Get(entry.kind, entry.id)
        then
            items[#items + 1] = { kind = entry.kind, id = entry.id, ids = entry.ids }
        end
    end
    if #items > 0 then
        table.insert(items, 1, { label = true, text = L["interface.encyclopedia.recent"] })
    end
    return items
end

local function ListStatus()
    -- Without our data addon (missing), nothing is named: nothing to find.
    if not Encyclopedia.Database:IsAvailable() then
        return L["interface.encyclopedia.noData"]
    elseif ns:FoldSearchText(searchBox:GetText()) == "" then
        return #results == 0 and L["interface.encyclopedia.typeToSearch"] or nil
    elseif total == 0 then
        return Encyclopedia.Index:IsReady() and L["interface.encyclopedia.noResults"]
            or L["interface.encyclopedia.loading"]
    end
end

-- From the top of the results when the search changed, else (the same one
-- found again: the tab shown again, the index built) where they were.
local function Search()
    searchQueued = false
    if not IsShown() then
        return
    end
    local text = searchBox:GetText()
    local found, count = Encyclopedia.Index:Search(text, kindFilter)
    if not found then
        return -- searching over frames: the list stays until it's done (OnSearched)
    end
    local fromTop = text ~= searchedText or kindFilter ~= searchedKind
    searchedText, searchedKind = text, kindFilter
    results, total = found, count
    if ns:FoldSearchText(text) == "" then
        results = RecentItems()
    end
    list:SetItems(results, fromTop)
    list:SetStatus(ListStatus())
end

-- On the frame after the last keystroke.
local function QueueSearch()
    if not searchQueued then
        searchQueued = true
        C_Timer.After(0, Search)
    end
end

-- The Filter menu: All types, then each kind sources name.
local function GenerateFilterMenu(_, rootDescription)
    rootDescription:CreateRadio(L["interface.encyclopedia.allKinds"], function()
        return kindFilter == nil
    end, function()
        SearchTab:SetKindFilter(nil)
    end)
    for _, kind in ipairs(Encyclopedia.Kinds:List()) do
        if Encyclopedia.Sources:HasNames(kind.id) then
            rootDescription:CreateRadio(Encyclopedia.Kinds:GetName(kind.id), function()
                return kindFilter == kind.id
            end, function()
                SearchTab:SetKindFilter(kind.id)
            end)
        end
    end
end

-- The tab ---------------------------------------------------------------------------

function SearchTab:title()
    return L["interface.encyclopedia.title"]
end

function SearchTab:Create(pane)
    filterDropdown = CreateFrame("DropdownButton", nil, pane, "WowStyle1FilterDropdownTemplate")
    filterDropdown:SetPoint("TOPRIGHT", pane, "TOPRIGHT", FILTER_X, FILTER_Y)
    filterDropdown:SetupMenu(GenerateFilterMenu)
    filterDropdown:SetDefaultCallback(function()
        SearchTab:SetKindFilter(nil)
    end)
    filterDropdown:SetIsDefaultCallback(function()
        return kindFilter == nil
    end)
    self.FilterDropdown = filterDropdown

    searchBox = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
    searchBox:SetHeight(SEARCH_HEIGHT)
    searchBox:SetPoint("TOPLEFT", pane, "TOPLEFT", SEARCH_X, SEARCH_Y)
    searchBox:SetPoint("RIGHT", filterDropdown, "LEFT", -SEARCH_GAP, 0)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", QueueSearch)
    Window:HookSearchBox(self, searchBox)
    self.SearchBox = searchBox

    local listFrame = CreateFrame("Frame", nil, pane)
    listFrame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -LIST_TOP)
    listFrame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT")
    list = Encyclopedia.List:Create(listFrame, {
        DrawRow = DrawRow,
        OnPick = function(entry)
            Window:Pick(entry)
        end,
        OnRowEnter = function(row, entry)
            Describe:SetEntryTooltip(row, entry.kind, entry.id)
        end,
    })
    self.List = list
end

-- Draws a search result ({ kind, id, ids }) on an EntryRows row, as the tab
-- lists it (the command palette's Encyclopedia plugin). `Subtitle(subtitle)`:
-- its grey line instead, from the entry's own ("" for none), if given.
function SearchTab:DrawRow(row, entry, Subtitle)
    DrawRow(row, entry, Subtitle)
end

-- The entries viewed lately, latest first ({ kind, id, ids }), for the
-- command palette's Encyclopedia plugin. Shared: read them, don't change them.
function SearchTab:GetRecentEntries()
    local entries = {}
    for _, entry in ipairs(GetRecent()) do
        if IsValidEntry(entry) then
            table.insert(entries, entry)
        end
    end
    return entries
end

function SearchTab:OnShow()
    Encyclopedia.Index:Build()
    filterDropdown:ValidateResetState()
    QueueSearch()
end

-- The keyboard in the box, its search kept and selected.
function SearchTab:FocusSearch()
    Window:FocusSearchBox(searchBox)
end

function SearchTab:MovePick(step)
    list:MovePick(step)
end

function SearchTab:PickCurrent()
    list:PickCurrent()
end

-- Every entry the tab shows is remembered. The list isn't drawn again
-- (the row clicked stays where it is) until the tab searches again.
function SearchTab:OnEntryShown(entry)
    if entry then
        Remember(entry)
    end
end

function SearchTab:SetPicked(entry)
    list:SetPicked(entry)
end

function SearchTab:Redraw(kind, id)
    list:Redraw(kind, id)
end

function SearchTab:SetKindFilter(kind)
    kindFilter = kind
    if filterDropdown then
        filterDropdown:GenerateMenu()
        filterDropdown:ValidateResetState()
    end
    Search()
end

-- The entries listed, best first, and how many match (for tests).
function SearchTab:GetResults()
    return results, total
end

-- The rows shown, in order (for tests).
function SearchTab:GetRows()
    return list:GetRows()
end

function SearchTab:GetListStatus()
    return list:GetStatus()
end

Window:RegisterTab(SearchTab)

-- Built (results found while it loaded now find everything), or a search
-- done over frames.
local function OnIndexChanged()
    if IsShown() then
        QueueSearch()
    end
end
Encyclopedia.Index:OnReady(OnIndexChanged)
Encyclopedia.Index:OnSearched(OnIndexChanged)
