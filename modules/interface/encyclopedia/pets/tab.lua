-- The Pets tab (part "pets"), on hunters only: the beasts a hunter tames in a zone, by
-- family, the one picked shown on the right (its page is the NPC's own: what it teaches
-- once tamed, its family's abilities and diet, pets/source.lua).
--
-- Its pane, laid out as the Quests tab's (quests/tab.lua), top to bottom: the scope
-- dropdown across it (Current zone, following the player, Everywhere, then a submenu per
-- continent listing the zones with beasts: zones.lua; each with how many beasts it lists
-- in parentheses); a search box (SearchBoxTemplate) and the filter dropdown
-- (filters.lua); then its list (list.lua): on top, a collapsible Wishlist section, the
-- beasts on the hunter's wishlist (wishlist.lua) wherever they are, and a Your pets one,
-- the beasts the hunter has a pet of (owned.lua, a beast owned there alone), then a
-- collapsible label per family (the client's name of it, by name) with its beasts of the
-- scope (but those on top), each section in the order picked in the filter dropdown's Sort By
-- (state.lua's sort: by level, by name, fastest first, or nearest first, the families
-- then by their nearest beast; measured from where the player is as the list is drawn,
-- not as they move).
--
-- A row (Describe:DrawEntryRow): the beast's name, its level on the right with its rank
-- under it (Rare, Elite), and on its grey line the pet's attack speed and the pet
-- abilities it teaches once tamed ("Speed 1.50, Bite (Rank 2), Dash (Rank 1)", whole in
-- the row's tooltip), else where it is; in its portrait's corner, a check while the hunter
-- has a pet of it, else a star while it is on their wishlist (Describe:DrawFramedIcon,
-- its page's too).
--
-- The search box narrows the scope's beasts to those whose name, family or one of the
-- abilities they teach holds the text typed (ns:ScoreSearch), a folded family searched
-- too; the search runs on the frame after the last keystroke and lasts the session. In
-- the box, Up and Down move through the beasts and Enter shows the one picked
-- (Window:HookSearchBox).
--
-- Opened on this tab, or closed there, by its own key (Encyclopedia:OnPetsBinding) or
-- the palette's Hunter pets, the keyboard left to the game.
--
-- Live while the tab shows: a zone change re-scopes Current zone at once, a level gained
-- colors the levels again (and lists again while the level filter is on). The catalog is
-- built as the tab first shows (the list says it loads), and freed with the part.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Window = Encyclopedia.Window
local Zones = Encyclopedia.Zones
local PetData = Encyclopedia.PetData
local PetsTab = Encyclopedia.PetsTab
local Catalog = PetsTab.Catalog
local State = PetsTab.State
local Filters = PetsTab.Filters
local Wishlist = Encyclopedia.Wishlist
local OwnedPets = Encyclopedia.OwnedPets

-- The Quests tab's layout (quests/tab.lua, where it was measured).
local SCOPE_LEFT, SCOPE_RIGHT, SCOPE_Y = 6, -7, -10
local SCOPE_HEIGHT = 25
local ROW_Y = SCOPE_Y - SCOPE_HEIGHT - 10
local SEARCH_X, SEARCH_Y = 13, ROW_Y
local SEARCH_HEIGHT = 20
local FILTER_X, FILTER_Y = -8, ROW_Y - 1
local GAP = 4
local LIST_TOP = 23 - ROW_Y

-- NPCS' ranks: a rare elite and a rare.
local RARE_RANKS = { [2] = true, [4] = true }

local list, scopeDropdown, searchBox, filterDropdown
local searchQueued = false
-- The catalog the list was last drawn from, or nil while it builds.
local shown

local function IsShown()
    return Encyclopedia:IsPartActive("pets") and Window:IsTabShown(PetsTab.id)
end

-- The search box's text, folded and prepared (ns:PrepareSearch), or nil while empty.
local function SearchText()
    local text = searchBox and ns:FoldSearchText(strtrim(searchBox:GetText())) or ""
    return text ~= "" and ns:PrepareSearch(text) or nil
end

-- Passes --------------------------------------------------------------------------------

-- Whether the filters and the search (`text`: SearchText's) keep the beast.
local function Keeps(beast, state, text, level)
    local filters = state.filters
    if state.hidden[beast.family] then
        return false
    elseif filters.level and beast.minLevel > level then
        return false
    elseif filters.teaches and #beast.teaches == 0 then
        return false
    elseif filters.rare and not RARE_RANKS[beast.rank] then
        return false
    elseif filters.wishlist and not Wishlist:IsWished(beast.id) then
        return false
    elseif text then
        for _, name in ipairs(beast.names) do
            if ns:ScoreSearch(text, name, false) > 0 then
                return true
            end
        end
        return false
    end
    return true
end

-- The scope of the state (state.lua's): { kind ("zone", "everywhere", "map"), id (the
-- zone's map), name }.
local function ResolveScope(state)
    local kind, id = state.scope, state.id
    if kind == "zone" then
        id = Zones:GetCurrentZone()
    end
    local name
    if kind == "everywhere" then
        name = L["interface.encyclopedia.scope.everywhere"]
    elseif id then
        name = Zones:GetMapName(id)
    else
        name = L["interface.encyclopedia.scope.zone"]
    end
    return { kind = kind, id = id, name = name }
end

-- Orders a family's beasts (catalog.lua's, by level) other than by level. "proximity" is
-- built for each pass (ProximitySort): it measures from where the player is.
local SORTS = {
    name = function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        elseif a.minLevel ~= b.minLevel then
            return a.minLevel < b.minLevel
        end
        return a.id < b.id
    end,
    -- Fastest first, those of an unknown speed last, then by level.
    speed = function(a, b)
        local aSpeed, bSpeed = a.speed or math.huge, b.speed or math.huge
        if aSpeed ~= bSpeed then
            return aSpeed < bSpeed
        elseif a.minLevel ~= b.minLevel then
            return a.minLevel < b.minLevel
        elseif a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end,
}

-- Nearest first: the squared distance from where the player is to each beast's nearest
-- spawn (its catalog's points), those with none on the player's continent (or in an
-- instance, where the game gives no position) last, then by level. Returns the order, and
-- how far a beast is (each measured once a pass), for the families' order.
local function ProximitySort()
    local position = ns:GetPlayerWorldPosition()
    local distances = {}
    local function Distance(beast)
        local distance = distances[beast]
        if distance == nil then
            distance = Encyclopedia.Places:GetNearestPoint(beast.points, position) or math.huge
            distances[beast] = distance
        end
        return distance
    end
    return function(a, b)
        local aDistance, bDistance = Distance(a), Distance(b)
        if aDistance ~= bDistance then
            return aDistance < bDistance
        elseif a.minLevel ~= b.minLevel then
            return a.minLevel < b.minLevel
        elseif a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end,
        Distance
end

-- The beasts of a scope, by level.
local function ScopeIDs(catalog, scope)
    if scope.kind == "everywhere" then
        return catalog.ids
    end
    return scope.id and catalog.byZone[scope.id] or {}
end

-- The wishlist's and the pets owned's sections: their labels' fold keys in state.folded
-- (families' are their IDs, all above 0).
local WISHLIST_SECTION, OWNED_SECTION = 0, -1

-- The items of a section (a family, or the wishlist): its label, then its beasts unless
-- it is folded (a search looks into a folded one).
local function AddSection(items, section, state, text)
    local isFolded = text == nil and state.folded[section.id] == true
    items[#items + 1] = {
        label = true,
        text = section.name,
        count = #section.entries,
        collapsed = isFolded,
        family = section.id,
    }
    for _, beast in ipairs(isFolded and {} or section.entries) do
        items[#items + 1] = { kind = "npc", id = beast.id }
    end
end

-- Its section on top of the list, if any: the wishlist's, then the pets owned's.
local function TopSection(npcID)
    if OwnedPets:IsOwned(npcID) then
        return OWNED_SECTION
    elseif Wishlist:IsWished(npcID) then
        return WISHLIST_SECTION
    end
end

-- The beasts on the wishlist and those the hunter has a pet of (those kept), wherever they
-- are, in sections on top (a beast owned in its own alone); then a label per family and
-- its beasts (those of the scope kept, but those on top; a family without any is left
-- out); and how many beasts the scope keeps.
local function Items(catalog, scope, state)
    local text, level = SearchText(), UnitLevel("player")
    local wished = { id = WISHLIST_SECTION, name = L["interface.encyclopedia.petsTab.wishlist"], entries = {} }
    local owned = { id = OWNED_SECTION, name = L["interface.encyclopedia.petsTab.owned"], entries = {} }
    local top = { [WISHLIST_SECTION] = wished, [OWNED_SECTION] = owned }
    for _, npcID in ipairs(catalog.ids) do
        local beast = catalog.beasts[npcID]
        local section = top[TopSection(npcID)]
        if section and Keeps(beast, state, text, level) then
            section.entries[#section.entries + 1] = beast
        end
    end
    local byFamily, families = {}, {}
    local found = 0
    for _, npcID in ipairs(ScopeIDs(catalog, scope)) do
        local beast = catalog.beasts[npcID]
        if Keeps(beast, state, text, level) then
            found = found + 1
            if not TopSection(npcID) then
                local family = byFamily[beast.family]
                if not family then
                    family = { id = beast.family, name = beast.familyName, entries = {} }
                    byFamily[beast.family] = family
                    families[#families + 1] = family
                end
                family.entries[#family.entries + 1] = beast
            end
        end
    end
    local Before, Distance = SORTS[state.sort], nil
    if state.sort == "proximity" then
        Before, Distance = ProximitySort()
    end
    if Before then
        table.sort(wished.entries, Before)
        table.sort(owned.entries, Before)
        for _, family in ipairs(families) do
            table.sort(family.entries, Before)
        end
    end
    table.sort(families, function(a, b)
        -- By proximity, the family of the nearest beast first (its first, once sorted).
        if Distance then
            local aDistance, bDistance = Distance(a.entries[1]), Distance(b.entries[1])
            if aDistance ~= bDistance then
                return aDistance < bDistance
            end
        end
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)
    local items = {}
    for _, section in ipairs({ wished, owned }) do
        if #section.entries > 0 then
            AddSection(items, section, state, text)
        end
    end
    for _, family in ipairs(families) do
        AddSection(items, family, state, text)
    end
    return items, found
end

-- How many beasts each zone lists, and all of them: { zones = { [mapID] = count },
-- everywhere }.
local function Count(catalog, state)
    local text, level = SearchText(), UnitLevel("player")
    local counts = { zones = {}, everywhere = 0 }
    for _, npcID in ipairs(catalog.ids) do
        local beast = catalog.beasts[npcID]
        if Keeps(beast, state, text, level) then
            counts.everywhere = counts.everywhere + 1
            for _, mapID in ipairs(beast.zones) do
                counts.zones[mapID] = (counts.zones[mapID] or 0) + 1
            end
        end
    end
    return counts
end

-- Rows ----------------------------------------------------------------------------------

-- "Speed 1.50, Bite (Rank 2), Dash (Rank 1)": the pet's attack speed and the pet
-- abilities a beast teaches; nil for neither.
local function BeastLine(beast)
    local abilities = {}
    local speed = beast and Describe:FormatPetSpeed(beast.speed)
    if speed then
        abilities[1] = L["interface.encyclopedia.petsTab.speed"]:format(speed)
    end
    for _, spellID in ipairs(beast and beast.teaches or {}) do
        local name = C_Spell.GetSpellName(spellID)
        local rank = C_Spell.GetSpellSubtext(spellID)
        if name then
            abilities[#abilities + 1] = rank and rank ~= "" and name .. " " .. PARENS_TEMPLATE:format(rank) or name
        end
    end
    return #abilities > 0 and table.concat(abilities, ", ") or nil
end

local function DrawRow(row, entry)
    local record = Encyclopedia.Sources:Get(entry.kind, entry.id)
    local level, color
    if record then
        level, color = Describe:GetLevel(record)
    end
    local rank = record and Describe:GetRank(record)
    Describe:DrawEntryRow(row, entry.kind, record, level, color, rank, BeastLine(PetData:GetBeast(entry.id)))
end

-- Its speed and what the beast teaches, whole: its grey line may be cut short on the row.
local function SetRowTooltip(row, entry)
    local abilities = BeastLine(PetData:GetBeast(entry.id))
    local record = abilities and Encyclopedia.Sources:Get(entry.kind, entry.id)
    if not record then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(Describe:GetName(record), NORMAL_FONT_COLOR:GetRGB())
    GameTooltip_AddHighlightLine(GameTooltip, abilities)
    GameTooltip:Show()
end

-- The list ------------------------------------------------------------------------------

-- Lists the scope's beasts again. `fromTop`: the scope, the filters or the search
-- changed (the list scrolled back up).
local function Refresh(fromTop)
    if not IsShown() then
        return
    end
    local state = State:Get()
    local scope = ResolveScope(state)
    local available = PetData:IsAvailable()
    shown = available and Catalog:Get() or nil
    if not shown then
        list:SetItems({}, true)
        list:SetStatus(available and L["interface.encyclopedia.loading"] or L["interface.encyclopedia.noData"])
        scopeDropdown:OverrideText(scope.name)
        return
    end
    local items, found = Items(shown, scope, state)
    list:SetItems(items, fromTop)
    list:SetStatus(#items == 0 and L["interface.encyclopedia.petsTab.noBeasts"] or nil)
    scopeDropdown:OverrideText(Zones:WithCount(scope.name, found))
end

-- The filters changed: listed again, the reset button following.
local function FiltersChanged()
    filterDropdown:ValidateResetState()
    Refresh(true)
end

-- The search changed: listed again on the next frame, once for every keystroke of
-- that frame.
local function QueueSearch()
    if not searchQueued then
        searchQueued = true
        C_Timer.After(0, function()
            searchQueued = false
            Refresh(true)
        end)
    end
end

-- The scope menu: its counts from a pass over every beast, once the catalog is built.
local function GenerateScopeMenu(_, rootDescription)
    local state = State:Get()
    local context = {
        state = state,
        Select = function(kind, id)
            State:SetScope(kind, id)
            Refresh(true)
        end,
    }
    local counts = shown and Count(shown, state)
    local zone = Zones:GetCurrentZone()
    local zoneCount = counts and (zone and counts.zones[zone] or 0)
    Zones:AddScope(rootDescription, context, "zone", nil, L["interface.encyclopedia.scope.zone"], zoneCount, true)
    Zones:AddScope(
        rootDescription,
        context,
        "everywhere",
        nil,
        L["interface.encyclopedia.scope.everywhere"],
        counts and counts.everywhere,
        true
    )
    if shown then
        rootDescription:CreateDivider()
        Zones:AddContinents(rootDescription, context, shown.byZone, counts.zones)
    end
end

local listener = ns:CreateEventListener({
    ZONE_CHANGED_NEW_AREA = function()
        if IsShown() and State:Get().scope == "zone" then
            Refresh(true)
        end
    end,
})

-- The tab -------------------------------------------------------------------------------

function PetsTab:title()
    return PETS
end

-- Hunters only: no other class tames a beast.
function PetsTab:IsAvailable()
    return Encyclopedia:IsPartActive("pets") and Wishlist:IsHunter()
end

function PetsTab:emptyText()
    return L["interface.encyclopedia.petsTab.pick"]
end

function PetsTab:Create(pane)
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
            local folded = State:Get().folded
            folded[item.family] = not folded[item.family] or nil
            Refresh(false)
        end,
    })
    self.List = list
end

function PetsTab:OnShow()
    filterDropdown:ValidateResetState()
    Refresh(false)
    -- The beast shown last, the first time.
    local picked = State:Get().picked
    if not Window:GetPicked() and picked and PetData:IsAvailable() and PetData:GetBeast(picked) then
        Window:Pick({ kind = "npc", id = picked })
    end
end

function PetsTab:SetPicked(entry)
    if entry and entry.kind == "npc" and PetData:IsAvailable() and PetData:GetBeast(entry.id) then
        State:Get().picked = entry.id
    end
    list:SetPicked(entry)
end

-- In its search box: Up and Down move through the beasts, Enter shows the one picked.
function PetsTab:MovePick(step)
    list:MovePick(step)
end

function PetsTab:PickCurrent()
    list:PickCurrent()
end

function PetsTab:Redraw(kind, id)
    list:Redraw(kind, id)
end

-- The part: the tab shown among the window's, following the player.
function PetsTab:Enable()
    listener:Start()
    Window:RefreshTabs()
end

function PetsTab:Disable()
    listener:Stop()
    Window:RefreshTabs()
    Catalog:Free()
    shown = nil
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
function PetsTab:GetItems()
    return list:GetItems()
end

function PetsTab:GetRows()
    return list:GetRows()
end

function PetsTab:GetListStatus()
    return list:GetStatus()
end

-- Its own key: from a tab's search box, it shows the tab or closes the window.
PetsTab.binding = Encyclopedia.PETS_BINDING
Window:RegisterTab(PetsTab)

-- The palette, like the tab's key, on a hunter.
ns:AddCommand(Encyclopedia, {
    id = "pets",
    part = "pets",
    IsAvailable = function()
        return Wishlist:IsHunter()
    end,
    run = function()
        Window:Toggle(false, PetsTab.id)
    end,
})

-- Built: the beasts found while it loaded are listed.
Catalog:OnReady(function()
    if IsShown() then
        Refresh(true)
    end
end)

-- A beast added to the wishlist or removed: listed again, in the Wishlist section or out
-- of it.
Wishlist:OnChange(function()
    Refresh(false)
end)

-- A pet tamed, stabled or let go: listed again, in the Your pets section or out of it.
OwnedPets:OnChange(function()
    Refresh(false)
end)

-- The player's level changed: the levels colored again, the beasts listed again while
-- only those of its level are.
Encyclopedia.Progress:OnChange(function(changed)
    if IsShown() and changed.level then
        if State:Get().filters.level then
            Refresh(false)
        else
            list:Redraw()
        end
    end
end)
