-- The Quests tab (part "quests"): a zone's quests, those the player can pick
-- up now first, the entry picked shown on the right.
--
-- Its pane, top to bottom: the scope dropdown across it (scope.lua: the
-- zone or category listed, how many quests it lists in parentheses); a row
-- laid out as the Encyclopedia tab's (search.lua): a search box
-- (SearchBoxTemplate) and the filter dropdown (filters.lua); then its list
-- (list.lua): the quests a pass finds (query.lua). Nothing picked, the
-- details pane asks to choose a quest.
--
-- The search box narrows the scope's quests to those whose name or giver's
-- name holds the text typed (query.lua), sections and quest lines kept, the
-- scope's count and the scope menu's following; the search runs on the
-- frame after the last keystroke. It lasts the session (unless the part
-- goes off), the filters' reset button leaving it (as Blizzard's journals'
-- search boxes do). In the box, Up and Down move through the quests and
-- Enter shows the one picked (Window:HookSearchBox).
--
-- A row (Describe:DrawEntryRow): the quest's mark by the player's progress,
-- its name, and its level on the right (a quest of the other faction only,
-- its crest instead). The grey line names its giver (the nearest one of an
-- available quest; an item starting it), or its category for a quest no one
-- standing somewhere gives, a category quest listed in a zone naming it too;
-- for a quest not available yet or never, the reason instead, in red. A
-- chain's first step listed (its next ones folded into it, query.lua) adds
-- how many steps it has from there in parentheses: "Requires level 60 (6
-- steps)", "Ma Stonefield (Mage, 6 steps)", "Requires Blacksmithing (225, 6
-- steps)". A reason's grey line, and a chain head's, show whole in the row's
-- tooltip. An available quest's distance to its giver sits under its level.
--
-- Opened on this tab, or closed there, by its own key
-- (Encyclopedia:OnQuestsBinding) or the palette's Zone quests, the keyboard
-- left to the game (its box takes it only when clicked); from its box, the
-- Encyclopedia key opens the Encyclopedia tab, ready to search.
--
-- Live while the tab shows: what the player does (a quest accepted or turned
-- in, a level, a profession's skill, reputation: Progress:OnChange) lists
-- the quests again on the next frame, a zone change re-scopes Current zone
-- at once, and the distances are measured every second. The catalog is built
-- as the tab first shows (the list says it loads), and freed with the part.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Window = Encyclopedia.Window
local QuestsTab = Encyclopedia.QuestsTab
local Catalog = QuestsTab.Catalog
local Query = QuestsTab.Query
local State = QuestsTab.State
local Scope = QuestsTab.Scope
local Filters = QuestsTab.Filters
local Zones = Encyclopedia.Zones

-- The scope dropdown across the pane's top, its visible art lined up with the
-- search box's on the left and the filter's on the right (measured on a
-- screenshot: WowStyle1DropdownTemplate's art shows 1 px past its frame on
-- the left and 3 on the right, the search box's 8 px past its left, the
-- filter's 4 past its right).
local SCOPE_LEFT, SCOPE_RIGHT, SCOPE_Y = 6, -7, -10
local SCOPE_HEIGHT = 25
-- Under it, the Encyclopedia tab's row (search.lua, ProfessionsRecipeListTemplate's):
-- the search box from the pane's left, the filter from its right, the gap
-- between them; the list under them.
local ROW_Y = SCOPE_Y - SCOPE_HEIGHT - 10
local SEARCH_X, SEARCH_Y = 13, ROW_Y
local SEARCH_HEIGHT = 20
local FILTER_X, FILTER_Y = -8, ROW_Y - 1
local GAP = 4
local LIST_TOP = 23 - ROW_Y
local TICK_SECONDS = 1

local list, scopeDropdown, searchBox, filterDropdown
local searchQueued = false
-- What the passes read of the player (Query:Snapshot), until it changes.
local snapshot
-- The last pass (Query:Collect's), and its scope (Scope:Resolve's).
local found, scope
-- The order the available quests were last listed in: { [questID] = place }.
local previous = {}
-- { [status] = true }: the sections collapsed, this session.
local collapsed = {}
local ticker

local function IsShown()
    return Encyclopedia:IsPartActive("quests") and Window:IsTabShown(QuestsTab.id)
end

-- The search box's text, folded and prepared (ns:PrepareSearch), or nil while empty.
local function SearchText()
    local text = searchBox and ns:FoldSearchText(searchBox:GetText()) or ""
    return text ~= "" and ns:PrepareSearch(text) or nil
end

-- The snapshot of the player for the catalog, read anew once forgotten.
local function GetSnapshot(catalog)
    if not snapshot or snapshot.catalog ~= catalog then
        snapshot = Query:Snapshot(catalog)
    end
    return snapshot
end

local function FilterOptions(state)
    return {
        show = state.show,
        kinds = state.kinds,
        ignore = Scope:GetKeptKind(scope),
        everyStep = state.everyStep,
        text = SearchText(),
    }
end

local function ShowScope(count)
    scopeDropdown:OverrideText(Zones:WithCount(scope.name, count))
end

-- Rows ------------------------------------------------------------------------------

-- A chain's head: "6 steps"; nil for a quest alone.
local function StepsText(entry)
    return entry.steps and L["interface.encyclopedia.questsTab.steps"]:format(entry.steps) or nil
end

-- The grey line: the giver (and a category quest's category, outside its
-- category), else the category outside it, else the quest's zone
-- (DrawEntryRow's, nil); a chain's steps in the parentheses, after the
-- category.
local function GiverLine(catalog, quest, entry)
    local giver = entry.giver and catalog.givers[entry.giver]
    local category = scope.kind ~= "category" and quest.categoryID and catalog.categories[quest.categoryID]
    local name, detail = giver and giver.name, category and category.name
    if not name then
        name, detail = detail, nil
    end
    local steps = StepsText(entry)
    if steps then
        name = name or Describe:GetSubtitle(quest)
        detail = detail and detail .. ", " .. steps or steps
    end
    if name and detail then
        return name .. " " .. PARENS_TEMPLATE:format(detail)
    end
    return name or detail
end

-- A quest not available yet or never: why, and a chain's steps, in the
-- parentheses of a profession's skill (available.lua's reason.skill).
local function ReasonLine(quest, entry)
    local steps = StepsText(entry)
    if not steps then
        return entry.reason
    end
    local skill = quest.skill
    if entry.reasonKind == "skill" and skill and skill.rank > 1 then
        local name = Describe:GetProfessionName(skill.line) or UNKNOWN
        return L["interface.encyclopedia.questsTab.skillSteps"]:format(name, skill.rank, steps)
    end
    return entry.reason .. " " .. PARENS_TEMPLATE:format(steps)
end

-- The grey line, whole: a reason (Describe's tooltip, in red), or a chain's
-- head's, its count cut short on the row. Nothing for another quest.
local function SetRowTooltip(row, entry)
    local catalog = found and found.catalog
    local quest = catalog and catalog.quests[entry.id]
    if not quest then
        return
    elseif entry.reason then
        Describe:SetEntryTooltip(row, "quest", entry.id, ReasonLine(quest, entry))
    elseif entry.steps then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(quest.name, NORMAL_FONT_COLOR:GetRGB())
        GameTooltip_AddHighlightLine(GameTooltip, GiverLine(catalog, quest, entry))
        GameTooltip:Show()
    end
end

local function DrawRow(row, entry)
    local catalog = found.catalog
    local quest = catalog.quests[entry.id]
    local level, color = Describe:GetLevel(quest)
    local note
    if entry.status == "available" and entry.distance then
        note = L["interface.encyclopedia.questsTab.yards"]:format(BreakUpLargeNumbers(math.floor(entry.distance + 0.5)))
    end
    local subtitle = entry.reason and ReasonLine(quest, entry) or GiverLine(catalog, quest, entry)
    -- Its mark by the status the pass found: no record read.
    Describe:DrawEntryRow(row, "quest", quest, level, color, note, subtitle, entry.status)
    local subtitleColor = entry.reason and RED_FONT_COLOR or ns.EntryRows.SUBTITLE_COLOR
    row.Subtitle:SetTextColor(subtitleColor:GetRGB())
    row.Note:SetTextColor(ns.EntryRows.SUBTITLE_COLOR:GetRGB())
end

-- Passes ------------------------------------------------------------------------------

-- The list drawn from the last pass, distances measured anew.
local function Arrange(fromTop)
    local state = State:Get()
    local items, order = Query:Arrange(found, {
        sort = state.sort,
        show = state.show,
        collapsed = collapsed,
        position = ns:GetPlayerWorldPosition(),
        previous = previous,
    })
    previous = order
    list:SetItems(items, fromTop)
    list:SetStatus(found.total == 0 and L["interface.encyclopedia.questsTab.noQuests"] or nil)
    ShowScope(found.total)
end

-- Lists the scope's quests again. `fromTop`: the scope or filters changed
-- (the list scrolled back up, nearest first anew).
local function Refresh(fromTop)
    if not IsShown() then
        return
    end
    local state = State:Get()
    local available = Encyclopedia.Database:IsAvailable()
    local catalog = available and Catalog:Get() or nil
    scope = Scope:Resolve(state, catalog)
    if not catalog then
        found = nil
        list:SetItems({}, true)
        list:SetStatus(available and L["interface.encyclopedia.loading"] or L["interface.encyclopedia.noData"])
        ShowScope(nil)
        return
    end
    if fromTop then
        previous = {}
    end
    found = Query:Collect(catalog, GetSnapshot(catalog), Scope:GetIDs(catalog, scope), FilterOptions(state))
    Arrange(fromTop)
end

-- The filters changed: listed again, the reset button following.
local function FiltersChanged()
    filterDropdown:ValidateResetState()
    Refresh(true)
end

-- The search changed: listed again on the next frame, once for every
-- keystroke of that frame.
local function QueueSearch()
    if not searchQueued then
        searchQueued = true
        C_Timer.After(0, function()
            searchQueued = false
            Refresh(true)
        end)
    end
end

local function Tick()
    if IsShown() and found and #found.groups.available > 0 then
        Arrange(false)
    end
end

local function StartTicker()
    if not ticker then
        ticker = C_Timer.NewTicker(TICK_SECONDS, Tick)
    end
end

local function StopTicker()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

-- The scope menu: counts from a pass over every quest (the search's too),
-- once the catalog is built.
local function GenerateScopeMenu(_, rootDescription)
    local state = State:Get()
    local catalog = found and found.catalog
    local context = {
        state = state,
        catalog = catalog,
        Select = function(kind, id)
            State:SetScope(kind, id)
            Refresh(true)
        end,
    }
    if catalog then
        local zone = Zones:GetCurrentZone()
        context.counts = Query:Count(catalog, GetSnapshot(catalog), FilterOptions(state))
        context.zoneCount = zone and context.counts.zones[zone] or 0
    end
    Scope:Generate(rootDescription, context)
end

local listener = ns:CreateEventListener({
    ZONE_CHANGED_NEW_AREA = function()
        if IsShown() and State:Get().scope == "zone" then
            Refresh(true)
        end
    end,
})

-- The tab ---------------------------------------------------------------------------------

function QuestsTab:title()
    return QUESTS_LABEL
end

function QuestsTab:IsAvailable()
    return Encyclopedia:IsPartActive("quests")
end

function QuestsTab:emptyText()
    return L["interface.encyclopedia.questsTab.pickQuest"]
end

function QuestsTab:Create(pane)
    scopeDropdown = CreateFrame("DropdownButton", nil, pane, "WowStyle1DropdownTemplate")
    scopeDropdown:SetHeight(SCOPE_HEIGHT)
    scopeDropdown:SetPoint("TOPLEFT", pane, "TOPLEFT", SCOPE_LEFT, SCOPE_Y)
    scopeDropdown:SetPoint("TOPRIGHT", pane, "TOPRIGHT", SCOPE_RIGHT, SCOPE_Y)
    scopeDropdown:SetupMenu(GenerateScopeMenu)
    self.ScopeDropdown = scopeDropdown

    filterDropdown = CreateFrame("DropdownButton", nil, pane, "WowStyle1FilterDropdownTemplate")
    filterDropdown:SetPoint("TOPRIGHT", pane, "TOPRIGHT", FILTER_X, FILTER_Y)
    Filters:Setup(filterDropdown, FiltersChanged)
    self.FilterDropdown = filterDropdown

    searchBox = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
    searchBox:SetHeight(SEARCH_HEIGHT)
    searchBox:SetPoint("TOPLEFT", pane, "TOPLEFT", SEARCH_X, SEARCH_Y)
    searchBox:SetPoint("RIGHT", filterDropdown, "LEFT", -GAP, 0)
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
        OnRowEnter = SetRowTooltip,
        OnLabelClick = function(item)
            collapsed[item.status] = not collapsed[item.status] or nil
            if found then
                Arrange(false)
            end
        end,
    })
    self.List = list
end

function QuestsTab:OnShow()
    -- What the player did while it was hidden counts.
    snapshot = nil
    filterDropdown:ValidateResetState()
    StartTicker()
    Refresh(false)
end

function QuestsTab:OnHide()
    StopTicker()
end

function QuestsTab:SetPicked(entry)
    list:SetPicked(entry)
end

-- In its search box: Up and Down move through the quests, Enter shows the one picked.
function QuestsTab:MovePick(step)
    list:MovePick(step)
end

function QuestsTab:PickCurrent()
    list:PickCurrent()
end

function QuestsTab:Redraw(kind, id)
    if found then
        list:Redraw(kind, id)
    end
end

-- The part: the tab shown among the window's, following the player.
function QuestsTab:Enable()
    listener:Start()
    Window:RefreshTabs()
end

function QuestsTab:Disable()
    listener:Stop()
    StopTicker()
    Window:RefreshTabs()
    Catalog:Free()
    snapshot, found = nil, nil
    previous = {}
    if list then
        list:SetItems({}, true)
    end
    -- Its search gone with it.
    if searchBox then
        searchBox:SetText("")
        searchBox:ClearFocus()
    end
end

-- For tests: the list's items, its rows shown, its status text.
function QuestsTab:GetItems()
    return list:GetItems()
end

function QuestsTab:GetRows()
    return list:GetRows()
end

function QuestsTab:GetListStatus()
    return list:GetStatus()
end

-- Its own key: from a tab's search box, it shows the tab or closes the window.
QuestsTab.binding = Encyclopedia.QUESTS_BINDING
Window:RegisterTab(QuestsTab)

-- The palette, like the tab's key: the window opened on the tab (closed
-- there), the keyboard left to the game.
ns:AddCommand(Encyclopedia, {
    id = "quests",
    part = "quests",
    run = function()
        Window:Toggle(false, QuestsTab.id)
    end,
})

-- Built: the quests found while it loaded are listed.
Catalog:OnReady(function()
    if IsShown() then
        Refresh(true)
    end
end)

-- The player's progress changed (a quest, a level, a skill, reputation):
-- the statuses read anew.
Encyclopedia.Progress:OnChange(function(changed)
    if changed.quests or changed.level or changed.skills or changed.reputation then
        snapshot = nil
        if IsShown() then
            Refresh(false)
        end
    end
end)
