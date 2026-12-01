-- Reads QuestieDB's merged Forever exports (tools/export-forever.lua), its Forever zone
-- support data and its frFR lookups, and writes what tools/encyclopedia.ts needs as JSON.
-- The trust boundary is QuestieDB's pinned commit (QUESTIEDB_COMMIT): its files run as
-- they are, with the access the Lua interpreter gives. Each runs in an environment of its
-- own only so that their globals stay apart from ours and from each other's; source text
-- only, never bytecode. Lua 5.1 to 5.4.
--   lua dump.lua <QuestieDB root> <output.json>

local root, output = arg[1], arg[2]
assert(root and output, "usage: lua dump.lua <QuestieDB root> <output.json>")

-- Environments --------------------------------------------------------------------------

-- Lua 5.1's loaders take bytecode too: refuse it (it starts with ESC).
local function refuseBytecode(text, name)
    if text and text:sub(1, 1) == "\27" then
        error(name .. ": bytecode refused", 0)
    end
end

-- A chunk from `source` (file path or text) whose globals are `env`'s.
local function compile(source, name, env, isFile)
    local chunk, err
    if setfenv then
        if isFile then
            local file = assert(io.open(source, "rb"))
            refuseBytecode(file:read(1), name)
            file:close()
            chunk, err = loadfile(source)
        else
            refuseBytecode(source, name)
            chunk, err = loadstring(source, name)
        end
        if chunk then
            setfenv(chunk, env)
        end
    elseif isFile then
        chunk, err = loadfile(source, "t", env)
    else
        chunk, err = load(source, name, "t", env)
    end
    return assert(chunk, err)
end

-- An environment exposing the few globals QuestieDB's files use, and modules by name.
local function sandbox(modules, globals)
    local env = {
        pairs = pairs,
        ipairs = ipairs,
        next = next,
        type = type,
        tostring = tostring,
        tonumber = tonumber,
        select = select,
        unpack = unpack or table.unpack,
        string = string,
        table = table,
        math = math,
        print = print,
        error = error,
        assert = assert,
        setmetatable = setmetatable,
        getmetatable = getmetatable,
        rawget = rawget,
        rawset = rawset,
    }
    env._G = env
    env.loadstring = function(text, name)
        return compile(text, name, env, false)
    end
    env.QuestieLoader = {
        ImportModule = function(_, name)
            modules[name] = modules[name] or { private = {} }
            return modules[name]
        end,
    }
    for key, value in pairs(globals or {}) do
        env[key] = value
    end
    return env
end

local function run(path, env)
    return compile(root .. "/" .. path, path, env, true)()
end

-- A support table QuestieDB keeps as `[[return {...}]]` source.
local function evaluate(value, name)
    if type(value) == "string" then
        return compile(value, name, {}, false)()
    end
    return value or {}
end

-- Tables keyed by ID, always written as JSON objects.
local OBJECT = {}
local function map(t)
    return setmetatable(t or {}, OBJECT)
end

-- Entities ------------------------------------------------------------------------------

local COMBINED = "src/corrections/Forever/combined/forever%sDB.lua"

local function entities(kind)
    return run(COMBINED:format(kind), sandbox({}))
end

-- A list of IDs, or nil when empty.
local function ids(list)
    if type(list) ~= "table" then
        return nil
    end
    local result = {}
    for _, id in ipairs(list) do
        if type(id) == "number" then
            result[#result + 1] = id
        end
    end
    return #result > 0 and result or nil
end

-- {[areaID] = {{x, y, phase?}, ...}} -> {[areaID] = {{x, y}, ...}}.
local function spawns(byZone)
    if type(byZone) ~= "table" then
        return nil
    end
    local result, any = map(), false
    for zone, points in pairs(byZone) do
        local list = {}
        for _, point in ipairs(points) do
            if type(point[1]) == "number" and type(point[2]) == "number" then
                list[#list + 1] = { point[1], point[2] }
            end
        end
        if #list > 0 then
            result[zone] = list
            any = true
        end
    end
    return any and result or nil
end

-- The first element of each `{id, ...}` pair of an objectives group.
local function objectiveIDs(group)
    if type(group) ~= "table" then
        return nil
    end
    local result = {}
    for _, objective in ipairs(group) do
        if type(objective) == "table" and type(objective[1]) == "number" then
            result[#result + 1] = objective[1]
        end
    end
    return #result > 0 and result or nil
end

local function lines(list)
    if type(list) == "string" then
        return { list }
    end
    if type(list) ~= "table" then
        return nil
    end
    local result = {}
    for _, line in ipairs(list) do
        if type(line) == "string" then
            result[#result + 1] = line
        end
    end
    return #result > 0 and result or nil
end

-- A `{id, value}` pair of numbers (a skill and its rank, a faction and its
-- points), or nil.
local function pair(value)
    if type(value) == "table" and type(value[1]) == "number" and type(value[2]) == "number" then
        return { value[1], value[2] }
    end
    return nil
end

local function number(value)
    return type(value) == "number" and value or nil
end

local npcs = map()
for id, row in pairs(entities("Npc")) do
    npcs[id] = {
        name = row[1],
        minLevel = row[4],
        maxLevel = row[5],
        rank = row[6],
        spawns = spawns(row[7]),
        zone = row[9],
        questStarts = ids(row[10]),
        questEnds = ids(row[11]),
        friendlyTo = row[13],
        subName = row[14],
        npcFlags = row[15],
    }
end

local objects = map()
for id, row in pairs(entities("Object")) do
    objects[id] = {
        name = row[1],
        questStarts = ids(row[2]),
        questEnds = ids(row[3]),
        spawns = spawns(row[4]),
        zone = row[5],
    }
end

local items = map()
for id, row in pairs(entities("Item")) do
    items[id] = {
        name = row[1],
        npcDrops = ids(row[2]),
        objectDrops = ids(row[3]),
        itemDrops = ids(row[4]),
        startQuest = row[5],
        questRewards = ids(row[6]),
        vendors = ids(row[14]),
    }
end

local quests = map()
for id, row in pairs(entities("Quest")) do
    local startedBy, finishedBy, objectives = row[2] or {}, row[3] or {}, row[10] or {}
    quests[id] = {
        name = row[1],
        startNpcs = ids(startedBy[1]),
        startObjects = ids(startedBy[2]),
        startItems = ids(startedBy[3]),
        endNpcs = ids(finishedBy[1]),
        endObjects = ids(finishedBy[2]),
        requiredLevel = row[4],
        level = row[5],
        -- Above 2^31 (Forever's races on bits 32 and 33): a string, read exactly.
        requiredRaces = row[6] and string.format("%.0f", row[6]),
        requiredClasses = row[7],
        objectivesText = lines(row[8]),
        objectiveItems = objectiveIDs(objectives[3]),
        -- (negative IDs too, which the generator ignores)
        preQuestGroup = ids(row[12]),
        preQuestSingle = ids(row[13]),
        exclusiveTo = ids(row[16]),
        zoneOrSort = row[17],
        requiredSkill = pair(row[18]),
        requiredMinRep = pair(row[19]),
        requiredMaxRep = pair(row[20]),
        nextQuestInChain = row[22],
        specialFlags = number(row[24]),
        breadcrumbForQuestId = number(row[27]),
        requiredMaxLevel = number(row[32]),
    }
end

-- Zones ---------------------------------------------------------------------------------

local zoneModules = {}
local function zoneDB(faction)
    local modules = {
        Expansions = { Era = 1, Classic = 1, Tbc = 2, Wotlk = 3, Cata = 4, MoP = 5, Current = 1 },
    }
    local env = sandbox(modules, {
        UnitFactionGroup = function()
            return faction
        end,
    })
    run("support/Forever/Zones/areaIdToUiMapId.lua", env)
    run("support/Forever/Zones/subZoneToParentZone.lua", env)
    run("support/Forever/Zones/dungeons.lua", env)
    return modules.ZoneDB.private
end
zoneModules.Alliance = zoneDB("Alliance")
zoneModules.Horde = zoneDB("Horde")

local zone = zoneModules.Alliance
local dungeons = map()
for areaID, entry in pairs(zone.dungeons) do
    local entrances = {}
    -- Battlegrounds' entrances depend on the player's faction: keep both.
    for _, faction in ipairs({ "Alliance", "Horde" }) do
        for _, location in ipairs(zoneModules[faction].dungeons[areaID][4] or {}) do
            entrances[#entrances + 1] = { location[1], location[2], location[3] }
        end
    end
    dungeons[areaID] = {
        alternatives = ids(entry[2]),
        entrances = entrances,
    }
end

local zones = {
    areaToUiMap = map(evaluate(zone.areaIdToUiMapId, "areaIdToUiMapId")),
    areaToUiMapOverride = map(evaluate(zone.areaIdToUiMapIdOverride, "areaIdToUiMapIdOverride")),
    subZoneToParent = map(evaluate(zone.subZoneToParentZone, "subZoneToParentZone")),
    subZoneToParentOverride = map(evaluate(zone.subZoneToParentZoneOverride, "subZoneToParentZoneOverride")),
    dungeons = dungeons,
}

-- frFR ----------------------------------------------------------------------------------

-- A lookup row's string: line breaks and tabs as one space, other control characters
-- removed, trimmed of spaces.
local function clean(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("[\r\n\t]+", " "):gsub("[%z\1-\31\127]", ""):match("^ *(.-) *$")
    return value ~= "" and value or nil
end

-- l10n/Forever/<dir>/frFR.lua, then its trace file on top, field by field.
local function lookup(dir, field, read)
    local result = map()
    for _, path in ipairs({ "l10n/Forever/" .. dir .. "/frFR.lua", "l10n/Forever/traces/" .. dir .. "/frFR.lua" }) do
        local file = io.open(root .. "/" .. path, "r")
        if file then
            file:close()
            local l10n = { questLookup = {}, npcNameLookup = {}, itemLookup = {}, objectLookup = {}, translations = {} }
            local env = sandbox({ l10n = l10n, QuestieDB = {} }, {
                GetLocale = function()
                    return "frFR"
                end,
                Questie = {},
            })
            run(path, env)
            local payload = l10n[field].frFR
            if type(payload) == "function" then
                payload = payload()
            end
            for id, row in pairs(payload or {}) do
                local entry = result[id] or {}
                for key, value in pairs(read(row)) do
                    entry[key] = value
                end
                result[id] = entry
            end
        end
    end
    return result
end

local frFR = {
    npcs = lookup("lookupNpcs", "npcNameLookup", function(row)
        return { name = clean(row[1]), subName = clean(row[2]) }
    end),
    quests = lookup("lookupQuests", "questLookup", function(row)
        local text = lines(row[2])
        if text then
            for i, line in ipairs(text) do
                text[i] = clean(line) or ""
            end
        end
        return { name = clean(row[1]), objectivesText = text }
    end),
    objects = lookup("lookupObjects", "objectLookup", function(row)
        return { name = clean(row) }
    end),
    items = lookup("lookupItems", "itemLookup", function(row)
        return { name = clean(row) }
    end),
}

-- JSON ----------------------------------------------------------------------------------

local ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function encodeString(value)
    return '"'
        .. value:gsub('[%c"\\]', function(char)
            return ESCAPES[char] or string.format("\\u%04x", char:byte())
        end)
        .. '"'
end

local function isArray(value)
    if getmetatable(value) == OBJECT then
        return false
    end
    local count = 0
    for _ in pairs(value) do
        count = count + 1
    end
    return count == #value
end

local encode
local function encodeTable(value, out)
    if next(value) ~= nil and isArray(value) then
        out[#out + 1] = "["
        for i, item in ipairs(value) do
            if i > 1 then
                out[#out + 1] = ","
            end
            encode(item, out)
        end
        out[#out + 1] = "]"
        return
    end
    local keys = {}
    for key in pairs(value) do
        keys[#keys + 1] = key
    end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then
            return a < b
        end
        return type(a) == "number"
    end)
    out[#out + 1] = "{"
    for i, key in ipairs(keys) do
        if i > 1 then
            out[#out + 1] = ","
        end
        out[#out + 1] = encodeString(tostring(key))
        out[#out + 1] = ":"
        encode(value[key], out)
    end
    out[#out + 1] = "}"
end

function encode(value, out)
    local kind = type(value)
    if kind == "table" then
        encodeTable(value, out)
    elseif kind == "string" then
        out[#out + 1] = encodeString(value)
    elseif kind == "number" then
        assert(value == value and value ~= math.huge and value ~= -math.huge, "non-finite number")
        if value == math.floor(value) and value > -2 ^ 53 and value < 2 ^ 53 then
            out[#out + 1] = string.format("%.0f", value)
        else
            out[#out + 1] = string.format("%.17g", value)
        end
    elseif kind == "boolean" then
        out[#out + 1] = tostring(value)
    else
        out[#out + 1] = "null"
    end
end

local out = {}
encode({ npcs = npcs, objects = objects, items = items, quests = quests, zones = zones, frFR = frFR }, out)
local file = assert(io.open(output, "wb"))
assert(file:write(table.concat(out)))
assert(file:close())
