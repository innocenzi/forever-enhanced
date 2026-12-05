-- The Quests tab's scope: which quests it lists, picked in its scope
-- dropdown (Blizzard's WowStyle1DropdownTemplate, across the top of the
-- tab's pane, its text the scope and its count): Current zone, following the
-- player, and Everywhere, then a submenu per continent listing its zones
-- (after them, zones on no continent, under the map above them, else
-- Other), and Categories (the player's class first, then the professions, the
-- holidays and the others, between dividers; the other classes after the
-- player's only while Not for this character is shown). Each says how many
-- quests it lists (those the filters keep, chains folded: Query:Count),
-- greyed when none, so the menu keeps its shape as the filters change.
--
-- The current zone is the player's map walked up to its zone (a dungeon's
-- or a starting area's map to the zone around it); the last one known while
-- the client names none (a loading screen, an instance without a map).

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local QuestsTab = Encyclopedia.QuestsTab
local Catalog = QuestsTab.Catalog

local Scope = {}
QuestsTab.Scope = Scope

local GROUPS = { "class", "profession", "holiday", "other" }

local lastZone
-- [mapID] = its continent's map ID, or false for none.
local continents = {}

-- The current zone: the player's map walked up to a zone, else the last one.
function Scope:GetCurrentZone()
    local mapID = C_Map.GetBestMapForUnit("player")
    local info = mapID and C_Map.GetMapInfo(mapID)
    while info and info.mapType > Enum.UIMapType.Zone and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
    end
    if info and info.mapType == Enum.UIMapType.Zone then
        lastZone = info.mapID
    end
    return lastZone
end

-- The scope of the state (state.lua's): { kind ("zone", "everywhere",
-- "map", "category"), id (the zone's map, the category's SORTS ID), name }.
function Scope:Resolve(state, catalog)
    local kind, id = state.scope, state.id
    if kind == "zone" then
        id = self:GetCurrentZone()
    end
    local name
    if kind == "everywhere" then
        name = L["interface.encyclopedia.questsTab.scope.everywhere"]
    elseif kind == "category" then
        local category = catalog and catalog.categories[id]
        name = category and category.name or Catalog:GetCategoryName(id)
    elseif id then
        name = Catalog:GetMapName(id)
    else
        name = L["interface.encyclopedia.questsTab.scope.zone"]
    end
    return { kind = kind, id = id, name = name }
end

-- The quests of a scope (Resolve's), by ID.
function Scope:GetIDs(catalog, scope)
    if scope.kind == "everywhere" then
        return catalog.ids
    elseif scope.kind == "category" then
        return catalog.byCategory[scope.id] or {}
    end
    return scope.id and catalog.byZone[scope.id] or {}
end

-- The kind a scope keeps whatever its filter: its category's own (a
-- holiday's category keeps holiday quests).
function Scope:GetKeptKind(scope)
    if scope.kind == "category" then
        return Catalog:GetCategoryKind(scope.id)
    end
end

-- "Elwynn Forest (16)"; the name alone without a count.
function Scope:WithCount(name, count)
    if count then
        return name .. " " .. PARENS_TEMPLATE:format(count)
    end
    return name
end

local function ByName(a, b)
    if a.name ~= b.name then
        return a.name < b.name
    end
    return a.id < b.id
end

-- A radio of the menu: a scope, with its count, greyed with none (a zone or
-- a category: Current zone and Everywhere can always be picked).
local function AddScope(description, context, kind, id, name, count, always)
    local radio = description:CreateRadio(Scope:WithCount(name, count), function()
        local state = context.state
        return state.scope == kind and (id == nil or state.id == id)
    end, function()
        context.Select(kind, id)
    end)
    if count == 0 and not always then
        radio:SetEnabled(false)
    end
end

-- The continent the map is on (its map ID), or nil.
local function GetContinent(mapID)
    local continent = continents[mapID]
    if continent == nil then
        local info = C_Map.GetMapInfo(mapID)
        while info and info.mapType > Enum.UIMapType.Continent and info.parentMapID and info.parentMapID > 0 do
            info = C_Map.GetMapInfo(info.parentMapID)
        end
        continent = info and info.mapType == Enum.UIMapType.Continent and info.mapID or false
        continents[mapID] = continent
    end
    return continent or nil
end

-- The submenu a zone is listed in (its id, name and rank among the
-- submenus): its continent's, else, for a map on no continent (one of
-- Forever's own, an orphan), its top-most ancestor's (after the
-- continents), else Other (last).
local function MenuGroup(mapID)
    local continent = GetContinent(mapID)
    if continent then
        return continent, Catalog:GetMapName(continent), 1
    end
    local info = C_Map.GetMapInfo(mapID)
    local top
    while info and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
        top = info or top
    end
    if top then
        return top.mapID, top.name, 2
    end
    return "other", OTHER, 3
end

local function ByRank(a, b)
    if a.rank ~= b.rank then
        return a.rank < b.rank
    end
    return a.name < b.name
end

local function AddContinents(rootDescription, context)
    local catalog, counts = context.catalog, context.counts
    local byContinent, list = {}, {}
    for mapID in pairs(catalog.byZone) do
        local group, name, rank = MenuGroup(mapID)
        local zones = byContinent[group]
        if not zones then
            zones = {}
            byContinent[group] = zones
            list[#list + 1] = { id = group, name = name, rank = rank }
        end
        zones[#zones + 1] = { id = mapID, name = Catalog:GetMapName(mapID) }
    end
    table.sort(list, ByRank)
    for _, continent in ipairs(list) do
        local submenu = rootDescription:CreateButton(continent.name)
        local zones = byContinent[continent.id]
        table.sort(zones, ByName)
        for _, zone in ipairs(zones) do
            AddScope(submenu, context, "map", zone.id, zone.name, counts and (counts.zones[zone.id] or 0))
        end
    end
end

-- The categories by group, the player's class first, the other classes
-- only while quests not for this character are shown.
local function AddCategories(rootDescription, context)
    local catalog, counts, state = context.catalog, context.counts, context.state
    local _, _, playerClass = UnitClass("player")
    local groups = {}
    for _, group in ipairs(GROUPS) do
        groups[group] = {}
    end
    for id, category in pairs(catalog.categories) do
        local listed = catalog.byCategory[id] ~= nil
        if category.classID and category.classID ~= playerClass and not state.show.never then
            listed = false
        end
        if listed then
            table.insert(groups[category.group], category)
        end
    end
    local function Before(a, b)
        local aPlayer, bPlayer = a.classID == playerClass, b.classID == playerClass
        if aPlayer ~= bPlayer then
            return aPlayer
        end
        return ByName(a, b)
    end
    local submenu
    for _, group in ipairs(GROUPS) do
        local categories = groups[group]
        if #categories > 0 then
            if submenu then
                submenu:CreateDivider()
            else
                submenu = rootDescription:CreateButton(CATEGORIES)
            end
            table.sort(categories, Before)
            for _, category in ipairs(categories) do
                local count = counts and (counts.categories[category.id] or 0)
                AddScope(submenu, context, "category", category.id, category.name, count)
            end
        end
    end
end

-- Fills the scope menu. context = { state (state.lua's), catalog (nil while
-- it builds: only the first two), counts (Query:Count's, or nil), zoneCount
-- (the current zone's), Select(kind, id) }.
function Scope:Generate(rootDescription, context)
    local counts = context.counts
    AddScope(
        rootDescription,
        context,
        "zone",
        nil,
        L["interface.encyclopedia.questsTab.scope.zone"],
        counts and context.zoneCount,
        true
    )
    AddScope(
        rootDescription,
        context,
        "everywhere",
        nil,
        L["interface.encyclopedia.questsTab.scope.everywhere"],
        counts and counts.everywhere,
        true
    )
    if not context.catalog then
        return
    end
    rootDescription:CreateDivider()
    AddContinents(rootDescription, context)
    AddCategories(rootDescription, context)
end
