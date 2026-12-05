-- A pass of the Quests tab over the catalog (catalog.lua): the quests of a
-- scope, each with its status for the player (available.lua), those the
-- Show filter, the kind filters and the search box keep, quest chains
-- folded, then ordered. Nothing but the catalog and a snapshot of the player
-- is read, so a pass over every quest costs what their statuses do.
--
-- Search: the text typed (folded, ns:FoldSearchText) found in the quest's
-- name or one of its givers' (ns:ScoreSearch, letters in order not
-- counting), as the Encyclopedia tab finds names; the names folded once a
-- catalog. It keeps quests as the other filters do: a step whose quest
-- before it isn't found is listed.
--
-- Kinds: a quest tagged dungeon, raid, elite, PvP or repeatable, one whose
-- category is of a kind (Catalog:GetCategoryKind: a holiday's, a world
-- event's, Reputation's, Special's), or a low-level one (grey for the
-- player, the game's UnitQuestTrivialLevelRange) is listed only while its
-- kind is; such a category shown as the scope keeps its own quests.
--
-- Chains (unless the filter lists every step): a quest not available yet or
-- never is folded into the quest it waits for when that one is listed too
-- (kept by the scope and the filters): one of links.previous not completed,
-- or, while none of links.previousAny is, one of those; first one the
-- player can take some day (not never: of a quest's faction variants, the
-- player's). A step under a folded step folds into the same head, the first
-- quest of the chain listed, whatever its status (a cycle is cut where it
-- closes); the head's entry counts the steps from it, itself included. A
-- quest waited for outside the scope or left out by a filter folds nothing:
-- the step is listed.
--
-- Order: sections by status (Available, In progress, Not available yet,
-- Completed, Not for this character), each under its label while two or
-- more statuses are shown, a collapsed one leaving its quests out; or one
-- list. Available quests come nearest giver first (on the player's
-- continent, a giver inside a dungeon or an item having no distance: those
-- after, by level), a quest moving above another only once it is clearly
-- closer, as the tracker orders quests (quests/tracking/ranking.lua's
-- constants, copied); the others by level, then name.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local QuestsTab = Encyclopedia.QuestsTab
local Catalog = QuestsTab.Catalog
local State = QuestsTab.State

local Query = {}
QuestsTab.Query = Query

-- A quest must be clearly closer than the one above it to move up: closer
-- by this factor and by this many yards (ranking.lua's).
local CLOSER_FACTOR = 0.85
local CLOSER_YARDS = 20

local TAGGED_KINDS = { "dungeon", "raid", "elite", "pvp", "repeatable" }
-- The statuses of quests folded into the quest they wait for.
local FOLDED = { notYet = true, never = true }
local NONE = {}
-- Each catalog's names, folded as a search first reads them: { quests = {
-- [questID] = name }, givers = { [key] = name, or false for none } }.
local foldedNames = setmetatable({}, { __mode = "k" })

local function ClearlyCloserThan(distance)
    return math.min(distance * CLOSER_FACTOR, distance - CLOSER_YARDS)
end

-- The player --------------------------------------------------------------------------

-- What a pass reads of the player, kept until it changes: availability's
-- snapshot (Available:ReadPlayer, quests named from the catalog), the
-- statuses found so far, and the levels grey for the player.
function Query:Snapshot(catalog)
    local player = Encyclopedia.Available:ReadPlayer()
    player.questName = function(questID)
        local quest = catalog.quests[questID]
        return quest and quest.name or ("#" .. questID)
    end
    return {
        catalog = catalog,
        player = player,
        statuses = {},
        reasons = {},
        reasonKinds = {},
        trivialRange = UnitQuestTrivialLevelRange("player"),
    }
end

-- The quest's status, reason and the reason's kind (available.lua), found
-- once a snapshot.
function Query:GetStatus(snapshot, quest)
    local status = snapshot.statuses[quest.id]
    if not status then
        local reason, kind
        status, reason, kind = Encyclopedia.Available:GetStatus(quest, snapshot.player)
        snapshot.statuses[quest.id] = status
        snapshot.reasons[quest.id] = reason
        snapshot.reasonKinds[quest.id] = kind
    end
    return status, snapshot.reasons[quest.id], snapshot.reasonKinds[quest.id]
end

-- Filters ----------------------------------------------------------------------------------

local function IsTrivial(snapshot, quest)
    local level = quest.level
    return level ~= nil and level > 0 and snapshot.player.level - level > snapshot.trivialRange
end

-- Whether the kind filters keep the quest; `ignore`: a kind kept whatever
-- its filter (a category's own: "holiday", for a holiday's category).
local function PassesKinds(snapshot, quest, kinds, ignore)
    local tags = quest.tags
    if tags then
        for _, tag in ipairs(TAGGED_KINDS) do
            if tags[tag] and not kinds[tag] then
                return false
            end
        end
    end
    local categoryKind = Catalog:GetCategoryKind(quest.categoryID)
    if categoryKind and categoryKind ~= ignore and not kinds[categoryKind] then
        return false
    end
    if not kinds.grey and IsTrivial(snapshot, quest) then
        return false
    end
    return true
end

-- Whether `text` (ns:PrepareSearch's) is found in the quest's name or one
-- of its givers'.
local function MatchesText(catalog, quest, text)
    local names = foldedNames[catalog]
    if not names then
        names = { quests = {}, givers = {} }
        foldedNames[catalog] = names
    end
    local name = names.quests[quest.id]
    if not name then
        name = ns:FoldSearchText(quest.name)
        names.quests[quest.id] = name
    end
    if ns:ScoreSearch(text, name, false) > 0 then
        return true
    end
    for _, key in ipairs(quest.givers or NONE) do
        local giverName = names.givers[key]
        if giverName == nil then
            local giver = catalog.givers[key]
            giverName = giver and giver.name and ns:FoldSearchText(giver.name) or false
            names.givers[key] = giverName
        end
        if giverName and ns:ScoreSearch(text, giverName, false) > 0 then
            return true
        end
    end
    return false
end

-- Whether the kind filters (PassesKinds, `ignore` included) and the search
-- (`filters.text`, nil for none) keep the quest.
local function Passes(catalog, snapshot, quest, filters, ignore)
    return PassesKinds(snapshot, quest, filters.kinds, ignore)
        and (filters.text == nil or MatchesText(catalog, quest, filters.text))
end

-- The giver a row names: an NPC or object standing somewhere, else an
-- item; nil for none.
local function DefaultGiver(catalog, quest)
    local item
    for _, key in ipairs(quest.givers or NONE) do
        local giver = catalog.givers[key]
        if Catalog:IsPlaced(giver) then
            return key
        elseif giver.kind == "item" then
            item = item or key
        end
    end
    return item
end

-- By the level required (the one rows show), then its own, then name, then ID.
local function ByLevel(catalog)
    return function(a, b)
        local questA, questB = catalog.quests[a.id], catalog.quests[b.id]
        local requiredA, requiredB = questA.requiredLevel or 0, questB.requiredLevel or 0
        local levelA, levelB = questA.level or 0, questB.level or 0
        if requiredA ~= requiredB then
            return requiredA < requiredB
        elseif levelA ~= levelB then
            return levelA < levelB
        elseif questA.name ~= questB.name then
            return questA.name < questB.name
        end
        return a.id < b.id
    end
end

-- Chains ---------------------------------------------------------------------------------

-- The first quest the quest waits for that accept(questID, context) takes:
-- of links.previous, those not completed; of links.previousAny, while none
-- is completed, each. One never for the player (`statuses`: the
-- snapshot's) only when accept takes no other. Nil for none.
local function FirstMissing(quest, completed, statuses, accept, context)
    local links = quest.links
    if not links then
        return nil
    end
    local fallback
    for _, link in ipairs(links.previous or NONE) do
        local id = link.id
        if not completed[id] and accept(id, context) then
            if statuses[id] ~= "never" then
                return id
            end
            fallback = fallback or id
        end
    end
    local any = links.previousAny
    if not any then
        return fallback
    end
    for _, link in ipairs(any) do
        if completed[link.id] then
            return fallback
        end
    end
    for _, link in ipairs(any) do
        local id = link.id
        if accept(id, context) then
            if statuses[id] ~= "never" then
                return id
            end
            fallback = fallback or id
        end
    end
    return fallback
end

-- Listed by the pass: `listed` = { [questID] = entry }.
local function IsListed(questID, listed)
    return listed[questID] ~= nil
end

-- Folds the chains of a pass's entries (`listed`: { [questID] = entry }):
-- a step's entry marked folded, its head's counting it in `steps`. Each
-- quest is walked once.
local function FoldChains(catalog, snapshot, entries, listed)
    local completed, statuses = snapshot.player.completed, snapshot.statuses
    -- { [questID] = the listed quest it waits for }, of the steps that fold.
    local parents = {}
    for _, entry in ipairs(entries) do
        if FOLDED[entry.status] then
            parents[entry.id] = FirstMissing(catalog.quests[entry.id], completed, statuses, IsListed, listed)
        end
    end
    local heads, walking, path = {}, {}, {}
    for _, entry in ipairs(entries) do
        local current, size = entry.id, 0
        while heads[current] == nil do
            local parent = parents[current]
            if parent == nil or walking[current] then
                -- A head, or a cycle closing on this quest: it heads the chain.
                heads[current] = current
                break
            end
            walking[current] = true
            size = size + 1
            path[size] = current
            current = parent
        end
        local head = heads[current]
        for index = 1, size do
            heads[path[index]] = head
            walking[path[index]] = nil
            path[index] = nil
        end
    end
    for _, entry in ipairs(entries) do
        local head = heads[entry.id]
        if head ~= entry.id then
            entry.folded = true
            local headEntry = listed[head]
            headEntry.steps = (headEntry.steps or 1) + 1
        end
    end
end

-- Passes -------------------------------------------------------------------------------------

-- The quests of `ids` the filters keep: filters = { show = { [status] =
-- true }, kinds = { [kind] = true }, ignore (a kind kept whatever its
-- filter), everyStep (no chain folded), text (the search, folded and
-- prepared by ns:PrepareSearch; nil for none) }. Returns { catalog, total
-- (listed), groups = { [status] = entries }, all = entries }, the entries
-- { kind = "quest", id, status, reason, reasonKind (available.lua's),
-- giver, steps (a chain's head: its steps, itself included, when two or
-- more) } of every status but Available by level, then name; folded steps
-- left out.
function Query:Collect(catalog, snapshot, ids, filters)
    local found = { catalog = catalog, total = 0, groups = {}, all = {} }
    for _, status in ipairs(State.STATUSES) do
        found.groups[status] = {}
    end
    local entries, listed = {}, {}
    for _, id in ipairs(ids) do
        local quest = catalog.quests[id]
        local status, reason, reasonKind = self:GetStatus(snapshot, quest)
        if filters.show[status] and Passes(catalog, snapshot, quest, filters, filters.ignore) then
            local entry = {
                kind = "quest",
                id = id,
                status = status,
                reason = reason,
                reasonKind = reasonKind,
                giver = DefaultGiver(catalog, quest),
            }
            entries[#entries + 1] = entry
            listed[id] = entry
        end
    end
    if not filters.everyStep then
        FoldChains(catalog, snapshot, entries, listed)
    end
    for _, entry in ipairs(entries) do
        if not entry.folded then
            local group = found.groups[entry.status]
            group[#group + 1] = entry
            found.all[#found.all + 1] = entry
        end
    end
    found.total = #found.all
    local byLevel = ByLevel(catalog)
    for status, group in pairs(found.groups) do
        if status ~= "available" then
            table.sort(group, byLevel)
        end
    end
    table.sort(found.all, byLevel)
    return found
end

-- The distance from `position` (ns:GetPlayerWorldPosition's) to the quest's
-- nearest giver on the player's continent (Show on map's rule), and that
-- giver's key; nil for none.
local function GetDistance(catalog, quest, position)
    if not position then
        return nil
    end
    local nearest, nearestKey
    for _, key in ipairs(quest.givers or NONE) do
        local distance = Encyclopedia.Places:GetNearestPoint(Catalog:GetGiverPoints(catalog.givers[key]), position)
        if distance and (not nearest or distance < nearest) then
            nearest, nearestKey = distance, key
        end
    end
    return nearest and math.sqrt(nearest), nearestKey
end

-- Available quests nearest first, a quest moving above another only when
-- clearly closer than it was ordered last (`previous`: { [questID] = its
-- place }); those without a distance after, by level.
local function OrderAvailable(catalog, entries, previous)
    table.sort(entries, function(a, b)
        local placeA, placeB = previous[a.id], previous[b.id]
        if (placeA ~= nil) ~= (placeB ~= nil) then
            return placeA ~= nil
        elseif placeA then
            return placeA < placeB
        elseif (a.distance ~= nil) ~= (b.distance ~= nil) then
            return a.distance ~= nil
        elseif a.distance and a.distance ~= b.distance then
            return a.distance < b.distance
        end
        return a.id < b.id
    end)
    local located, others = {}, {}
    for _, entry in ipairs(entries) do
        if entry.distance then
            local place = #located + 1
            while place > 1 and entry.distance < ClearlyCloserThan(located[place - 1].distance) do
                place = place - 1
            end
            table.insert(located, place, entry)
        else
            others[#others + 1] = entry
        end
    end
    table.sort(others, ByLevel(catalog))
    for _, entry in ipairs(others) do
        located[#located + 1] = entry
    end
    return located
end

-- The list's items for a pass (Collect's): options = { sort ("status",
-- "level"), show (the statuses shown, for labels), collapsed = { [status] =
-- true }, position (ns:GetPlayerWorldPosition's), previous (the last order, see
-- OrderAvailable) }. Distances are measured anew. Returns the items
-- (entries, and labels { label = true, text, count, collapsed, status }) and
-- the order of the available ones, for the next call's `previous`.
function Query:Arrange(found, options)
    local catalog = found.catalog
    local available = found.groups.available
    for _, entry in ipairs(available) do
        local quest = catalog.quests[entry.id]
        local distance, giver = GetDistance(catalog, quest, options.position)
        entry.distance = distance
        entry.giver = giver or DefaultGiver(catalog, quest)
    end
    available = OrderAvailable(catalog, available, options.previous or {})
    found.groups.available = available
    local order = {}
    for place, entry in ipairs(available) do
        order[entry.id] = place
    end
    if options.sort == "level" then
        return found.all, order
    end
    local shown = 0
    for _, status in ipairs(State.STATUSES) do
        if options.show[status] then
            shown = shown + 1
        end
    end
    local items = {}
    for _, status in ipairs(State.STATUSES) do
        local group = found.groups[status]
        if #group > 0 then
            local collapsed = shown >= 2 and options.collapsed[status] == true
            if shown >= 2 then
                items[#items + 1] = {
                    label = true,
                    text = L["interface.encyclopedia.questsTab.status." .. status],
                    count = #group,
                    collapsed = collapsed,
                    status = status,
                }
            end
            if not collapsed then
                for _, entry in ipairs(group) do
                    items[#items + 1] = entry
                end
            end
        end
    end
    return items, order
end

-- Kept by the filters: `context.kept` = { [questID] = true }.
local function IsKept(questID, context)
    return context.kept[questID] == true
end

-- Kept, and in the zone: `context` = { catalog, kept, mapID }.
local function IsKeptInZone(questID, context)
    if context.kept[questID] ~= true then
        return false
    end
    for _, mapID in ipairs(context.catalog.quests[questID].zones or NONE) do
        if mapID == context.mapID then
            return true
        end
    end
    return false
end

-- Kept, and in the category: `context` = { catalog, kept, categoryID }.
local function IsKeptInCategory(questID, context)
    return context.kept[questID] == true and context.catalog.quests[questID].categoryID == context.categoryID
end

-- How many quests each scope lists, for the scope menu: those the filters
-- keep, chains folded as that scope's pass folds them (a quest of a cycle
-- counted folded, though the pass lists the one closing it): { everywhere,
-- zones = { [mapID] = count }, categories = { [sortID] = count } }; a
-- category of a kind (a holiday's) counts its own quests. `filters`:
-- Collect's, its `ignore` unread (the search counting too). Each quest is
-- read once, then the quests it waits for.
-- Measured over the generated database (5,964 quests, every status and kind
-- shown, statuses already found; desktop Lua 5.4): 6 ms folded, 3.4 ms
-- with every step, as the scope menu opens.
function Query:Count(catalog, snapshot, filters)
    local counts = { everywhere = 0, zones = {}, categories = {} }
    local completed, statuses = snapshot.player.completed, snapshot.statuses
    -- { [questID] = true }: kept by the filters; for the quests of a
    -- category of a kind (a holiday's), also whatever that kind's filter.
    local kept, keptInOwn = {}, {}
    for _, id in ipairs(catalog.ids) do
        local quest = catalog.quests[id]
        if filters.show[self:GetStatus(snapshot, quest)] then
            kept[id] = Passes(catalog, snapshot, quest, filters)
            local categoryKind = Catalog:GetCategoryKind(quest.categoryID)
            if categoryKind then
                keptInOwn[id] = Passes(catalog, snapshot, quest, filters, categoryKind)
            end
        end
    end
    local plain = { catalog = catalog, kept = kept }
    local own = { catalog = catalog, kept = keptInOwn }
    for _, id in ipairs(catalog.ids) do
        local quest = catalog.quests[id]
        local status = self:GetStatus(snapshot, quest)
        if filters.show[status] then
            local folds = not filters.everyStep and FOLDED[status] and quest.links ~= nil
            if kept[id] then
                if not (folds and FirstMissing(quest, completed, statuses, IsKept, plain)) then
                    counts.everywhere = counts.everywhere + 1
                end
                for _, mapID in ipairs(quest.zones or NONE) do
                    plain.mapID = mapID
                    if not (folds and FirstMissing(quest, completed, statuses, IsKeptInZone, plain)) then
                        counts.zones[mapID] = (counts.zones[mapID] or 0) + 1
                    end
                end
            end
            local category = quest.categoryID
            if category then
                local context = Catalog:GetCategoryKind(category) and own or plain
                if context.kept[id] then
                    context.categoryID = category
                    if not (folds and FirstMissing(quest, completed, statuses, IsKeptInCategory, context)) then
                        counts.categories[category] = (counts.categories[category] or 0) + 1
                    end
                end
            end
        end
    end
    return counts
end
