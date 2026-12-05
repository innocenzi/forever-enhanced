-- The Quests tab's catalog: every quest of our database in short, the quests
-- of each zone and category, and who gives them, read as the tab first shows
-- and kept until the part goes off (or our data changes).
--
-- Built over frames from a coroutine, as the search index is: it yields
-- once it has used its share of a frame (ns:CreateFrameBudget,
-- core/pacing.lua), most lines being cheap (a skipped item's), and the list
-- says it loads meanwhile. One pass over QUESTS, then one
-- over the givers, NPCS, OBJECTS and ITEMS, splitting only the lines of
-- quest givers, and on a French client one over NAMES for the names in its
-- language. Nothing else is read for a quest afterwards: a pass over every
-- quest (query.lua) reads the catalog alone.
--
-- A quest in short has what availability reads (available.lua's header:
-- requiredLevel, side, races, classMask, breadcrumbFor, maxLevel, skill,
-- minRep, maxRep, links.previous, previousAny and exclusive), and kind
-- ("quest"), id, name, level, tags, zone, dungeon, categoryID (its SORTS
-- ID: a database record's category is its name), givers (its starters'
-- keys: "n234" an NPC, "o12" an object, "i56" an item) and zones (the maps
-- it belongs to: the one it is filed under, and those its NPCs and objects
-- stand on).
--
-- A zone holds the quests filed there and those given there; a category,
-- its quests wherever they are; `ids`, every quest, those without a zone
-- included. A giver: { kind, id, name, dungeon, maps }, its spawns read into
-- world positions when first asked for (GetGiverPoints): none for one inside
-- a dungeon, placed at its entrance.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

-- The Quests tab: after the Encyclopedia tab (search.lua), its icon a quest
-- scroll, unlike the Encyclopedia's book.
local QuestsTab = { id = "quests", order = 2, icon = "Interface\\Icons\\INV_Scroll_03" }
Encyclopedia.QuestsTab = QuestsTab

local Catalog = {}
QuestsTab.Catalog = Catalog

local REFERENCES = { n = "npc", o = "object", i = "item" }
local TABLES = { "QUESTS", "NPCS", "OBJECTS", "ITEMS", "NAMES", "SORTS" }

-- SORTS IDs of categories: a class's (its class ID), a profession's, a
-- holiday's. The others (Camping, Special, Reputation...) are of no group.
-- KIND_SORTS: the categories whose quests are a kind of the Quest types
-- filter (state.lua's KINDS): a holiday's, a world event's (Ahn'Qiraj War,
-- Invasion, Nightmare Incursions), Reputation's (commendation signets, cloth
-- donations) and Special's.
local CLASS_SORTS = { [81] = 1, [141] = 2, [261] = 3, [162] = 4, [262] = 5, [82] = 7, [161] = 8, [61] = 9, [263] = 11 }
local PROFESSION_SORTS = {
    [24] = true,
    [101] = true,
    [121] = true,
    [181] = true,
    [182] = true,
    [201] = true,
    [264] = true,
    [304] = true,
    [324] = true,
}
local KIND_SORTS = {
    [22] = "holiday",
    [364] = "holiday",
    [366] = "holiday",
    [369] = "holiday",
    [365] = "event",
    [368] = "event",
    [641] = "event",
    [367] = "reputation",
    [284] = "special",
}

-- Every quest in short shares its kind.
local QUEST = { __index = { kind = "quest" } }

local catalog -- the one built, or being built
local state = "idle" -- "building", "ready"
local worker, driver
local readyCallbacks = {}

-- Reading ------------------------------------------------------------------------

local UNESCAPES = { n = "\n", ["\\"] = "\\" }

local function Text(field)
    if field == nil or field == "" then
        return nil
    end
    if field:find("\\", 1, true) then
        field = field:gsub("\\(.)", UNESCAPES)
    end
    return field
end

local function Number(field)
    return field and tonumber(field)
end

local function Fields(line)
    local fields = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do
        fields[#fields + 1] = field
    end
    return fields
end

-- "12,34" → { { id = 12 }, { id = 34 } }, nil for none.
local function Links(field)
    local links
    for id in (field or ""):gmatch("%d+") do
        links = links or {}
        links[#links + 1] = { id = tonumber(id) }
    end
    return links
end

local function Tags(field)
    local tags
    for tag in (field or ""):gmatch("[^,]+") do
        tags = tags or {}
        tags[tag] = true
    end
    return tags
end

-- "185:50" → { line = 185, rank = 50 }.
local function SkillRequirement(field)
    local line, rank = (field or ""):match("^(%d+):(%d+)$")
    return line and { line = tonumber(line), rank = tonumber(rank) } or nil
end

-- "72:-3000" → { faction = 72, points = -3000 }.
local function Reputation(field)
    local faction, points = (field or ""):match("^(%d+):(%-?%d+)$")
    return faction and { faction = tonumber(faction), points = tonumber(points) } or nil
end

-- Building ------------------------------------------------------------------------

-- The build's share of the frame it runs in.
local budget

-- After each line: past the frame's share, the rest waits for the next frame.
local function Step()
    if budget:Spent() then
        coroutine.yield()
        budget:Start()
    end
end

-- The quest in short from its QUESTS line's fields (database.lua's header).
local function ReadQuest(fields, built)
    local id = tonumber(fields[1])
    local quest = setmetatable({
        id = id,
        name = Text(fields[2]) or ("#" .. id),
        level = Number(fields[3]),
        requiredLevel = Number(fields[4]),
        side = Text(fields[5]),
        zone = Number(fields[14]),
        tags = Tags(fields[15]),
        dungeon = Number(fields[16]),
        categoryID = Number(fields[17]),
        classMask = Number(fields[20]),
        races = Number(fields[21]),
        breadcrumbFor = Number(fields[23]),
        skill = SkillRequirement(fields[24]),
        minRep = Reputation(fields[25]),
        maxRep = Reputation(fields[26]),
        maxLevel = Number(fields[27]),
    }, QUEST)
    local previous, previousAny, exclusive = Links(fields[10]), Links(fields[11]), Links(fields[22])
    if previous or previousAny or exclusive then
        quest.links = { previous = previous, previousAny = previousAny, exclusive = exclusive }
    end
    for letter, giverID in (fields[6] or ""):gmatch("(%a)(%d+)") do
        local kind = REFERENCES[letter]
        if kind then
            local key = letter .. giverID
            quest.givers = quest.givers or {}
            quest.givers[#quest.givers + 1] = key
            if not built.givers[key] then
                giverID = tonumber(giverID)
                built.givers[key] = { kind = kind, id = giverID }
                built.wanted[letter][giverID] = key
            end
        end
    end
    return quest
end

-- The givers of a table (NPCS, OBJECTS or ITEMS), only their lines split:
-- name, and for NPCs and objects the maps they stand on, their spawns and
-- their dungeon. `columns`: { spawns, dungeon }, their places after the ID.
local function ReadGivers(built, text, letter, columns)
    local wanted = built.wanted[letter]
    text = text or ""
    -- Each match takes its whole line (the next one starts at the next
    -- line's ID), keeping only where its fields start: most lines aren't a
    -- giver's, and copying them all would leave tens of thousands of strings
    -- to collect.
    for id, start in text:gmatch("(%d+)\t()[^\n]*") do
        local key = wanted[tonumber(id)]
        if key then
            local fields = Fields(text:match("^[^\n]*", start))
            local giver = built.givers[key]
            giver.name = Text(fields[1])
            if columns then
                giver.spawns = Text(fields[columns.spawns])
                giver.dungeon = Number(fields[columns.dungeon])
                for mapID in (giver.spawns or ""):gmatch("(%d+)@") do
                    giver.maps = giver.maps or {}
                    giver.maps[#giver.maps + 1] = tonumber(mapID)
                end
            end
        end
        Step()
    end
end

-- On a French client, the names in its language (NAMES: <letter><id>, name).
local function ReadTranslations(built)
    local text = Encyclopedia.Data.NAMES
    if not text then
        return
    end
    for letter, id, name in text:gmatch("(%a)(%d+)\t([^\t\n]*)[^\n]*") do
        name = Text(name)
        if name then
            id = tonumber(id)
            if letter == "q" then
                local quest = built.quests[id]
                if quest then
                    quest.name = name
                end
            elseif letter == "s" then
                local category = built.categories[id]
                if category and not category.classID then
                    category.name = name
                end
            elseif REFERENCES[letter] then
                local giver = built.givers[letter .. id]
                if giver then
                    giver.name = name
                end
            end
        end
        Step()
    end
end

-- The categories quests are filed under, from SORTS: { id, name, classID,
-- group = "class", "profession", "holiday" or "other" }; a class's named
-- as the client names it.
local function ReadCategories(built)
    for id, name in (Encyclopedia.Data.SORTS or ""):gmatch("(%d+)\t([^\t\n]*)") do
        id = tonumber(id)
        local classID = CLASS_SORTS[id]
        local info = classID and C_CreatureInfo.GetClassInfo(classID)
        built.categories[id] = {
            id = id,
            name = info and info.className or Text(name) or tostring(id),
            classID = classID,
            group = classID and "class"
                or PROFESSION_SORTS[id] and "profession"
                or KIND_SORTS[id] == "holiday" and "holiday"
                or "other",
        }
    end
end

local function Add(lists, key, id)
    local list = lists[key]
    if not list then
        list = {}
        lists[key] = list
    end
    list[#list + 1] = id
end

-- Each quest's zones: the one it is filed under, then its NPCs' and objects' maps.
local function FileQuests(built)
    for _, id in ipairs(built.ids) do
        local quest = built.quests[id]
        local zones, seen = {}, {}
        local function AddZone(mapID)
            if mapID and not seen[mapID] then
                seen[mapID] = true
                zones[#zones + 1] = mapID
                Add(built.byZone, mapID, id)
            end
        end
        AddZone(quest.zone)
        for _, key in ipairs(quest.givers or {}) do
            for _, mapID in ipairs(built.givers[key].maps or {}) do
                AddZone(mapID)
            end
        end
        quest.zones = #zones > 0 and zones or nil
        if quest.categoryID then
            Add(built.byCategory, quest.categoryID, id)
        end
        Step()
    end
end

local function Build(built)
    budget = ns:CreateFrameBudget()
    local data = Encyclopedia.Data
    ReadCategories(built)
    for line in (data.QUESTS or ""):gmatch("[^\n]+") do
        local quest = ReadQuest(Fields(line), built)
        built.quests[quest.id] = quest
        built.ids[#built.ids + 1] = quest.id
        Step()
    end
    -- NPCS: spawns 8, dungeon 15; OBJECTS: spawns 4, dungeon 8 (database.lua).
    ReadGivers(built, data.NPCS, "n", { spawns = 7, dungeon = 14 })
    ReadGivers(built, data.OBJECTS, "o", { spawns = 3, dungeon = 7 })
    ReadGivers(built, data.ITEMS, "i")
    ReadTranslations(built)
    FileQuests(built)
    built.wanted = nil
end

-- The texts the catalog was built from: our data's tables.
local function Sources()
    local sources = {}
    for _, name in ipairs(TABLES) do
        sources[name] = Encyclopedia.Data[name] or false
    end
    return sources
end

local function IsCurrent(built)
    for _, name in ipairs(TABLES) do
        if built.from[name] ~= (Encyclopedia.Data[name] or false) then
            return false
        end
    end
    return true
end

local function Finish()
    state = "ready"
    worker = nil
    driver:Hide()
    for _, callback in ipairs(readyCallbacks) do
        securecallfunction(callback)
    end
end

local function Resume()
    local ok, err = coroutine.resume(worker, catalog)
    if not ok then
        geterrorhandler()(err)
        Finish()
    elseif coroutine.status(worker) == "dead" then
        Finish()
    end
end

local function Start()
    state = "building"
    catalog = {
        from = Sources(),
        quests = {},
        ids = {},
        byZone = {},
        byCategory = {},
        givers = {},
        categories = {},
        wanted = { n = {}, o = {}, i = {} },
    }
    worker = coroutine.create(Build)
    driver:Show()
end

-- Public ------------------------------------------------------------------------------

-- The catalog, built from the data loaded: { quests = { [id] = quest },
-- ids, byZone = { [mapID] = ids }, byCategory = { [sortID] = ids },
-- givers = { [key] = giver }, categories = { [sortID] = category } }; nil
-- while it builds (started if it isn't: the data must be available).
function Catalog:Get()
    if state == "ready" and IsCurrent(catalog) then
        return catalog
    elseif state ~= "building" then
        Start()
    end
    return nil
end

function Catalog:IsBuilding()
    return state == "building"
end

-- callback(): the catalog is built.
function Catalog:OnReady(callback)
    table.insert(readyCallbacks, callback)
end

-- Forgets it, a build included (the part went off).
function Catalog:Free()
    state = "idle"
    worker = nil
    catalog = nil
    if driver then
        driver:Hide()
    end
end

-- The kind a category's quests are of ("holiday", "event", "reputation" or
-- "special": the Quest types filter's), nil for the others' and for no
-- category.
function Catalog:GetCategoryKind(sortID)
    return KIND_SORTS[sortID]
end

-- The giver's spawns as world points (Places:AddWorldPoint's), read once;
-- empty for one inside a dungeon (placed at its entrance) or an item.
function Catalog:GetGiverPoints(giver)
    if giver.points then
        return giver.points
    end
    local points = {}
    if not giver.dungeon then
        for mapID, list in (giver.spawns or ""):gmatch("(%d+)@([^/]+)") do
            mapID = tonumber(mapID)
            for x, y in list:gmatch("([%d.]+),([%d.]+)") do
                Encyclopedia.Places:AddWorldPoint(points, mapID, tonumber(x), tonumber(y))
            end
        end
    end
    giver.points = points
    return points
end

-- Whether the giver stands somewhere (an NPC or an object with spawns).
function Catalog:IsPlaced(giver)
    return giver ~= nil and giver.maps ~= nil
end

-- The name of a map, in the client's language.
function Catalog:GetMapName(mapID)
    local info = C_Map.GetMapInfo(mapID)
    return info and info.name or tostring(mapID)
end

-- A category's name without the catalog (the scope's, while it builds), as
-- the catalog names it: a class's as the client does, else in the client's
-- language (the database's).
function Catalog:GetCategoryName(sortID)
    local classID = CLASS_SORTS[sortID]
    local info = classID and C_CreatureInfo.GetClassInfo(classID)
    if info then
        return info.className
    end
    return Encyclopedia.Database:GetCategoryName(sortID) or tostring(sortID)
end

driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", Resume)
