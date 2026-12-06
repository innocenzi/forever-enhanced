-- Data sources, and the records merged from them.
--
-- A source, registered with Encyclopedia:RegisterSource (feature.lua: our
-- database, the client's items and spells, the dungeons, any other feature's),
-- is { id, priority, kinds, IsAvailable, ForEachName, Get }:
--   id             its name.
--   priority       its place in the merge: the lowest first (see below).
--   kinds          { [kind] = true }: the kinds it knows something about.
--   IsAvailable()  whether it can answer now (unset: always).
--   ForEachName(kind, callback)
--                  calls callback(id, name, alias, group, side, keywords) for
--                  each entry of `kind` it names (alias: other text it is found
--                  by, or nil; group: of a grouped kind, what else than the name
--                  sets entries apart, such as a spell's skill line; side:
--                  "A" or "H" for an entry of one faction only, a quest's,
--                  ranked after the others for the other faction; keywords:
--                  what it is called, squeezed (ns:MatchesKeyword), which
--                  typed puts it before every other result: a dungeon's), from
--                  the index's coroutine, which may yield in any call
--                  (once it has used its share of the frame); callback()
--                  alone, for each step of work done before (a table built
--                  once, a line read), only lets the index pace itself: a
--                  source never does much between two calls.
--                  Unset: it names none.
--   Get(kind, id)  a partial record of the entry, or nil: plain fields and
--                  links (kinds.lua).
-- Sources:Get merges every available source knowing the kind, the lowest
-- priority first: a plain field comes from the first source that has it,
-- links are joined (each linked entry once, in the order found). So a source
-- adds data without touching the window; a relation the details pane doesn't
-- show yet gets a section in kinds.lua (Kinds:AddSection).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Sources = {}
Encyclopedia.Sources = Sources

local sources = {}
-- Merged records by key ("<kind>:<id>", a group's "<kind>:<id>,<id>,..."),
-- false for an entry no source knows.
local cache = {}

function Sources:Register(source)
    assert(source.id and source.priority and source.kinds and source.Get, "a source needs id, priority, kinds and Get")
    table.insert(sources, source)
    table.sort(sources, function(a, b)
        return a.priority < b.priority
    end)
    self:Changed()
end

local function IsAvailable(source)
    -- An error is reported, and leaves the source out.
    return source.IsAvailable == nil or securecallfunction(source.IsAvailable, source) == true
end

-- The available sources knowing `kind`, in priority order.
function Sources:List(kind)
    local list = {}
    for _, source in ipairs(sources) do
        if source.kinds[kind] and IsAvailable(source) then
            table.insert(list, source)
        end
    end
    return list
end

-- Whether some source names entries of `kind` (the type filter offers it).
function Sources:HasNames(kind)
    for _, source in ipairs(self:List(kind)) do
        if source.ForEachName then
            return true
        end
    end
    return false
end

local function Merge(record, part)
    for field, value in pairs(part) do
        if field == "links" then
            for section, links in pairs(value) do
                local merged = record.links[section]
                if not merged then
                    merged = {}
                    record.links[section] = merged
                end
                for _, link in ipairs(links) do
                    local key = link.kind .. ":" .. link.id
                    if not record.linked[key .. "@" .. section] then
                        record.linked[key .. "@" .. section] = true
                        table.insert(merged, link)
                    end
                end
            end
        elseif record[field] == nil then
            record[field] = value
        end
    end
end

-- The entry's record, merged from every source, or nil if none knows it:
-- { kind, id, links = { [section] = { { kind, id }, ... } }, ...fields }.
-- Shared: read it, don't change it.
function Sources:Get(kind, id)
    local key = kind .. ":" .. id
    local cached = cache[key]
    if cached ~= nil then
        return cached or nil
    end
    local record
    for _, source in ipairs(self:List(kind)) do
        -- An error is reported, and the source adds nothing.
        local part = securecallfunction(source.Get, source, kind, id)
        if part then
            record = record or { kind = kind, id = id, links = {}, linked = {} }
            Merge(record, part)
        end
    end
    if record then
        record.linked = nil
    end
    cache[key] = record or false
    return record
end

local function Lowest(a, b)
    return a and b and math.min(a, b) or a or b
end

local function Highest(a, b)
    return a and b and math.max(a, b) or a or b
end

-- One record for every ID of a grouped name (the index's results, Kinds), or
-- the ID's own when it is alone: the first's fields, every spawn (each with
-- its record's dungeon), every link once, the lowest and highest levels and
-- health, `places`, each { zone, dungeon } once, and `ids`, every ID. Shared:
-- read it, don't change it.
function Sources:GetGroup(kind, ids)
    if not ids or #ids < 2 then
        return self:Get(kind, ids and ids[1])
    end
    local key = kind .. ":" .. table.concat(ids, ",")
    local cached = cache[key]
    if cached ~= nil then
        return cached or nil
    end
    local group
    for _, id in ipairs(ids) do
        local record = self:Get(kind, id)
        if record then
            if not group then
                group = { kind = kind, id = id, ids = ids, links = {}, linked = {}, spawns = {} }
                for field, value in pairs(record) do
                    if group[field] == nil then
                        group[field] = value
                    end
                end
            end
            Merge(group, { links = record.links })
            -- Copies: the records' own spawns are shared.
            for _, spawn in ipairs(record.spawns or {}) do
                table.insert(group.spawns, { mapID = spawn.mapID, points = spawn.points, dungeon = record.dungeon })
            end
            -- Each place once: { zone, dungeon } of each ID.
            local place = (record.dungeon or "") .. "/" .. (record.zone or "")
            if not group.linked[place] then
                group.linked[place] = true
                group.places = group.places or {}
                table.insert(group.places, { zone = record.zone, dungeon = record.dungeon })
            end
            group.minLevel = Lowest(group.minLevel, record.minLevel)
            group.maxLevel = Highest(group.maxLevel, record.maxLevel)
            group.minHealth = Lowest(group.minHealth, record.minHealth)
            group.maxHealth = Highest(group.maxHealth, record.maxHealth)
        end
    end
    if group then
        group.linked = nil
        if #group.spawns == 0 then
            group.spawns = nil
        end
    end
    cache[key] = group or false
    return group
end

-- An entry changed (its name loaded): its record is merged again when asked.
function Sources:Forget(kind, id)
    cache[kind .. ":" .. id] = nil
end

function Sources:ClearCache()
    wipe(cache)
end

-- Sources came or went: the records and the search index follow.
function Sources:Changed()
    self:ClearCache()
    if Encyclopedia.Index then
        Encyclopedia.Index:Reset()
    end
end
