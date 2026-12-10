-- The Pets tab's catalog: every tameable beast in short and the beasts of each zone, read
-- as the tab first shows and kept until the part goes off (or our data changes).
--
-- Built over frames from a coroutine, as the Quests tab's (quests/catalog.lua): it yields
-- once it has used its share of a frame (ns:CreateFrameBudget, core/pacing.lua), and the
-- list says it loads meanwhile. One pass over NPCS (Database:GetMany: the beasts' lines
-- alone are split; on a French client, their names first), then the beasts put in order.
--
-- A beast in short: { id, name, minLevel, maxLevel, rank, family (CreatureFamily),
-- familyName, teaches (the pet's spells it teaches: PetData's), speed (the pet's seconds
-- between attacks, nil when unknown: PetData's), zones (the maps it
-- belongs to: the one it is filed under, and those it stands on), points (its spawns as
-- world points, Places:GetWorldPoints: the tab's nearest first), names (what a search
-- looks into, folded: its name, its family's, its abilities') }. `ids` lists them by
-- level, then name; a zone's, the same way.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local PetData = Encyclopedia.PetData

-- The Pets tab: after the Dungeons tab, its icon the hunter's Tame Beast.
local PetsTab = { id = "pets", order = 4, icon = "Interface\\Icons\\Ability_Hunter_BeastTaming" }
Encyclopedia.PetsTab = PetsTab

local Catalog = {}
PetsTab.Catalog = Catalog

local TABLES = { "NPCS", "NAMES", "PETS", "PETSPELLS", "FAMILIES" }

-- "idle", "building" or "ready".
local state = "idle"
local catalog, worker, driver
local readyCallbacks = {}
-- The build's share of the frame it runs in.
local budget

-- After each line: past the frame's share, the rest waits for the next frame.
local function Step()
    if budget:Spent() then
        coroutine.yield()
        budget:Start()
    end
end

-- A family's name, as the client names it.
function Catalog:GetFamilyName(familyID)
    local info = familyID and C_CreatureInfo.GetCreatureFamilyInfo(familyID)
    return info and info.name or UNKNOWN
end

-- The maps a beast belongs to: the zone it is filed under, and those it stands on.
local function ZonesOf(record)
    local zones, listed = {}, {}
    local function Add(mapID)
        if mapID and mapID > 0 and not listed[mapID] then
            listed[mapID] = true
            zones[#zones + 1] = mapID
        end
    end
    Add(record.zone)
    for _, spawn in ipairs(record.spawns or {}) do
        Add(spawn.mapID)
    end
    return zones
end

local function Before(a, b)
    if a.minLevel ~= b.minLevel then
        return a.minLevel < b.minLevel
    elseif a.maxLevel ~= b.maxLevel then
        return a.maxLevel < b.maxLevel
    elseif a.name ~= b.name then
        return a.name < b.name
    end
    return a.id < b.id
end

local function Build(built)
    budget = ns:CreateFrameBudget()
    local wanted = {}
    for _, npcID in ipairs(PetData:GetBeasts()) do
        wanted[npcID] = true
    end
    local records = Encyclopedia.Database:GetMany("npc", wanted, Step)
    local familyNames, spellNames = {}, {}
    local list = {}
    for _, npcID in ipairs(PetData:GetBeasts()) do
        local record, beast = records[npcID], PetData:GetBeast(npcID)
        if record then
            -- (a beast wished for keeps its name and spawns: wishlist.lua)
            Encyclopedia.Wishlist:Update(npcID, record)
            local family = beast.family or record.family
            if family and familyNames[family] == nil then
                familyNames[family] = Catalog:GetFamilyName(family)
            end
            local names = { ns:FoldSearchText(record.name or ""), ns:FoldSearchText(familyNames[family] or "") }
            for _, spellID in ipairs(beast.teaches) do
                if spellNames[spellID] == nil then
                    spellNames[spellID] = ns:FoldSearchText(C_Spell.GetSpellName(spellID) or "")
                end
                names[#names + 1] = spellNames[spellID]
            end
            list[#list + 1] = {
                id = npcID,
                name = record.name or ("#" .. npcID),
                minLevel = record.minLevel or 0,
                maxLevel = record.maxLevel or record.minLevel or 0,
                rank = record.rank or 0,
                family = family,
                familyName = familyNames[family] or UNKNOWN,
                teaches = beast.teaches,
                speed = beast.speed,
                zones = ZonesOf(record),
                points = Encyclopedia.Places:GetWorldPoints(record),
                names = names,
            }
        end
        Step()
    end
    table.sort(list, Before)
    for _, beast in ipairs(list) do
        built.beasts[beast.id] = beast
        built.ids[#built.ids + 1] = beast.id
        for _, mapID in ipairs(beast.zones) do
            built.byZone[mapID] = built.byZone[mapID] or {}
            table.insert(built.byZone[mapID], beast.id)
        end
    end
end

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
    catalog = { from = Sources(), beasts = {}, ids = {}, byZone = {} }
    worker = coroutine.create(Build)
    driver:Show()
end

-- The catalog, built from the data loaded: { beasts = { [npcID] = beast }, ids, byZone =
-- { [mapID] = ids } }; nil while it builds (started if it isn't: the data must be
-- available).
function Catalog:Get()
    if state == "ready" and IsCurrent(catalog) then
        return catalog
    elseif state ~= "building" then
        Start()
    end
    return nil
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
    driver:Hide()
end

driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", Resume)
