-- The "dungeon" kind's source: dungeons and raids, from map.dungeons' data through its
-- public API (which works whether or not that feature is on). An entry's ID is its
-- instance map's (GetInstanceInfo). Its record: its name (its area's, in the client's
-- language), raid, its levels (those the group finder suggests it for, map.dungeons' data;
-- else its bosses', from their own records, a skull's level counting for nothing), its
-- displayID (its last boss's with a face: the dungeon's icon is that boss's portrait, as an
-- NPC's), its spawns (its entrances in the world, as an NPC's spawns: its page's Entrance
-- section and Show on map, places.lua), and its links:
-- bosses (NPCs, in the order they're met; an encounter of several NPCs lists each) and
-- quests (those filed under its areas, by level). Its loot, by boss, is read apart
-- (GetLoot), for its page.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

-- (map.dungeons loads after this file: asked for when used)
local function Dungeons()
    return ns:GetFeature("map", "dungeons")
end

local Source = { id = "dungeons", priority = 30, kinds = { dungeon = true } }
Encyclopedia.DungeonSource = Source

function Source:ForEachName(_, callback)
    local dungeons = Dungeons()
    for _, instanceID in ipairs(dungeons:GetInstances()) do
        -- (found by its English names in every language, as commands are)
        local name, english = dungeons:GetName(instanceID), dungeons:GetInstance(instanceID).english
        -- (and first, by what players call it)
        local keywords = dungeons:GetAliases(instanceID)
        callback(instanceID, name, english ~= name and english or nil, nil, nil, #keywords > 0 and keywords or nil)
    end
end

-- An instance's entrances as spawns ({ { mapID, points = { { x, y }, ... } }, ... }, the
-- maps in the entrances' order), or nil without any.
local function Entrances(instance)
    local spawns, byMap = {}, {}
    for _, entrance in ipairs(instance.entrances or {}) do
        local spawn = byMap[entrance.map]
        if not spawn then
            spawn = { mapID = entrance.map, points = {} }
            byMap[entrance.map] = spawn
            table.insert(spawns, spawn)
        end
        table.insert(spawn.points, { entrance.x, entrance.y })
    end
    return #spawns > 0 and spawns or nil
end

function Source:Get(_, instanceID)
    local dungeons = Dungeons()
    local instance = dungeons:GetInstance(instanceID)
    if not instance then
        return nil
    end
    local record = {
        name = dungeons:GetName(instanceID),
        raid = instance.raid == true,
        spawns = Entrances(instance),
        links = { bosses = {}, quests = {} },
    }
    local skull = Encyclopedia.Describe.SKULL_LEVEL
    local low, high
    for _, boss in ipairs(instance.bosses) do
        for _, npcID in ipairs(boss.npcs) do
            table.insert(record.links.bosses, { kind = "npc", id = npcID })
            local npc = Encyclopedia.Sources:Get("npc", npcID)
            local bossLow, bossHigh = npc and npc.minLevel, npc and (npc.maxLevel or npc.minLevel)
            -- (a boss whose level the database lacks, or a skull's, counts for nothing)
            if bossLow and bossLow > 0 and bossHigh < skull then
                low = math.min(low or bossLow, bossLow)
                high = math.max(high or bossHigh, bossHigh)
            end
            -- (the last boss with a face)
            record.displayID = npc and npc.displayID or record.displayID
        end
    end
    record.minLevel, record.maxLevel = instance.minLevel or low, instance.maxLevel or high
    for _, questID in ipairs(instance.quests) do
        table.insert(record.links.quests, { kind = "quest", id = questID })
    end
    return record
end

-- An item of this quality or better is loot worth listing (uncommon: the first bosses'
-- own drops are green).
local LOOT_QUALITY = 2
-- An item this many of the dungeon's bosses drop is shared: listed once, apart.
local SHARED_BOSSES = 3

-- The most likely first; links without a chance keep their order, after.
local function SortByChance(items)
    local order = {}
    for index, link in ipairs(items) do
        order[link] = index
    end
    table.sort(items, function(a, b)
        if (a.chance or -1) ~= (b.chance or -1) then
            return (a.chance or -1) > (b.chance or -1)
        end
        return order[a] < order[b]
    end)
    return items
end

-- A drop's record. One merged before the client had the item's data, and so left
-- without a quality, is merged again now that it has.
local function Drop(itemID)
    local item = Encyclopedia.Sources:Get("item", itemID)
    if item and not item.quality and C_Item.IsItemDataCachedByID(itemID) then
        Encyclopedia.Sources:Forget("item", itemID)
        item = Encyclopedia.Sources:Get("item", itemID)
    end
    return item
end

-- The dungeon's loot: byBoss ({ [npcID] = { { kind = "item", id, chance }, ... } }: each
-- boss's own items, the most likely first; a boss without any has no list) and shared
-- (the items SHARED_BOSSES of its bosses or more drop, once each: { kind = "item", id,
-- chance, chanceLow }, from the least to the most likely boss, when every chance is
-- known). A boss's items are its drops (its NPC's own Drops section, world drops already
-- left out) of LOOT_QUALITY or better that aren't quest items. Read when a dungeon's
-- page shows, not with its record: it reads every drop.
-- Third, unknown: the drops whose quality nothing tells yet, by item ID, once each. Our
-- database lacks the quality of some of Forever's own items, and the client tells it only
-- once it has the item's data: the page asks for it, and lists them then.
function Source:GetLoot(instanceID)
    local instance = Dungeons():GetInstance(instanceID)
    local drops, droppers, firstSeen = {}, {}, {}
    local unknown, isUnknown = {}, {}
    for _, boss in ipairs(instance and instance.bosses or {}) do
        for _, npcID in ipairs(boss.npcs) do
            local npc = Encyclopedia.Sources:Get("npc", npcID)
            local items = {}
            for _, link in ipairs(npc and npc.links.drops or {}) do
                local item = Drop(link.id)
                local loot = item and not item.questItem
                if loot and not item.quality and not isUnknown[link.id] then
                    isUnknown[link.id] = true
                    table.insert(unknown, link.id)
                elseif loot and (item.quality or 0) >= LOOT_QUALITY then
                    table.insert(items, link)
                    if not droppers[link.id] then
                        droppers[link.id] = {}
                        table.insert(firstSeen, link.id)
                    end
                    table.insert(droppers[link.id], link)
                end
            end
            drops[npcID] = items
        end
    end
    local shared = {}
    for _, itemID in ipairs(firstSeen) do
        local links = droppers[itemID]
        if #links >= SHARED_BOSSES then
            local low, high = math.huge, 0
            for _, link in ipairs(links) do
                low = math.min(low, link.chance or -1)
                high = math.max(high, link.chance or 0)
            end
            local known = low >= 0
            table.insert(shared, {
                kind = "item",
                id = itemID,
                chance = known and high or nil,
                chanceLow = known and low or nil,
            })
        end
    end
    local byBoss = {}
    for npcID, items in pairs(drops) do
        local own = {}
        for _, link in ipairs(items) do
            if #droppers[link.id] < SHARED_BOSSES then
                table.insert(own, link)
            end
        end
        if #own > 0 then
            byBoss[npcID] = SortByChance(own)
        end
    end
    return byBoss, SortByChance(shared), unknown
end

Encyclopedia:RegisterSource(Source)
