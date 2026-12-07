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
-- The current zone, the radios and the zones' submenus are zones.lua's,
-- shared with the other tabs listing by zone.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local QuestsTab = Encyclopedia.QuestsTab
local Catalog = QuestsTab.Catalog
local Zones = Encyclopedia.Zones

local Scope = {}
QuestsTab.Scope = Scope

local GROUPS = { "class", "profession", "holiday", "other" }

-- The scope of the state (state.lua's): { kind ("zone", "everywhere",
-- "map", "category"), id (the zone's map, the category's SORTS ID), name }.
function Scope:Resolve(state, catalog)
    local kind, id = state.scope, state.id
    if kind == "zone" then
        id = Zones:GetCurrentZone()
    end
    local name
    if kind == "everywhere" then
        name = L["interface.encyclopedia.scope.everywhere"]
    elseif kind == "category" then
        local category = catalog and catalog.categories[id]
        name = category and category.name or Catalog:GetCategoryName(id)
    elseif id then
        name = Zones:GetMapName(id)
    else
        name = L["interface.encyclopedia.scope.zone"]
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
        elseif a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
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
                Zones:AddScope(submenu, context, "category", category.id, category.name, count)
            end
        end
    end
end

-- Fills the scope menu. context = { state (state.lua's), catalog (nil while
-- it builds: only the first two), counts (Query:Count's, or nil), zoneCount
-- (the current zone's), Select(kind, id) }.
function Scope:Generate(rootDescription, context)
    local counts = context.counts
    Zones:AddScope(
        rootDescription,
        context,
        "zone",
        nil,
        L["interface.encyclopedia.scope.zone"],
        counts and context.zoneCount,
        true
    )
    Zones:AddScope(
        rootDescription,
        context,
        "everywhere",
        nil,
        L["interface.encyclopedia.scope.everywhere"],
        counts and counts.everywhere,
        true
    )
    if not context.catalog then
        return
    end
    rootDescription:CreateDivider()
    Zones:AddContinents(rootDescription, context, context.catalog.byZone, counts and counts.zones)
    AddCategories(rootDescription, context)
end
