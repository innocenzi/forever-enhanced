-- Dungeon maps: the dungeon's map over Blizzard's world map inside an instance, its
-- floors and boss pins, and Blizzard's map never written into.
-- The fake world (tests/wow.lua): inside an instance, the player's map is a dungeon map
-- without art (3), so the world map opens on its zone (1); instance 34 has no map at
-- all, and the world map opens on Azeroth (947) there.

local DEADMINES, STOCKADE, NO_MAP = 36, 34, 99

local function Dungeons()
    return ForeverEnhanced:GetFeature("map", "dungeons")
end

-- Two instances with a map (one of two floors, one of one) and one without.
local function UseData(world)
    world.areaNames[1581] = "The Deadmines"
    world.areaNames[717] = "The Stockade"
    local data = Dungeons().Data
    for instanceID in pairs(data) do
        data[instanceID] = nil
    end
    data[DEADMINES] = {
        area = 1581,
        areas = { 1581 },
        floors = {
            { width = 1002, height = 668, tile = 256, tiles = { 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22 } },
            { width = 1002, height = 668, tile = 256, tiles = { 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42 } },
        },
        bosses = {
            { npcs = { 644 }, name = "Rhahk'Zor", frFR = "Rhahk’Zor", floor = 1, x = 0.5, y = 0.25 },
            { npcs = { 643 }, name = "Sneed" },
            { npcs = { 639 }, name = "Edwin VanCleef", floor = 2, x = 0.6, y = 0.4 },
        },
        quests = { 166 },
    }
    data[STOCKADE] = {
        area = 717,
        areas = { 717 },
        floors = {
            { width = 1002, height = 668, tile = 256, tiles = { 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62 } },
        },
        bosses = { { npcs = { 1696 }, name = "Targorr the Dread", floor = 1, x = 0.1, y = 0.9 } },
        quests = {},
    }
    data[NO_MAP] =
        { area = 717, areas = { 15475 }, floors = {}, bosses = { { npcs = { 5 }, name = "Grimroot" } }, quests = {} }
end

local function Frame()
    return Dungeons().WorldMap:GetFrame()
end

local function Shown()
    local frame = Frame()
    return frame ~= nil and frame:IsVisible()
end

local function EnterInstance(world, instanceID)
    world:StandAt(0, 0, 0, instanceID)
    world:Fire("PLAYER_ENTERING_WORLD")
end

-- Every test starts with the fixture and ends with Blizzard's map untouched.
local register = test
local function test(name, func)
    register(name, function(world)
        UseData(world)
        func(world)
        equal(table.concat(world:BlizzardMapWrites(), ", "), "", "Blizzard's map untouched")
        equal(#world.openWorldMapCalls, 0, "Blizzard's map never changed")
    end)
end

test("shows the dungeon's map when the world map opens inside it", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    equal(WorldMapFrame:GetMapID(), 1, "Blizzard's map on the zone")
    expect(Shown(), "the dungeon's map over it")
    local _, view = Frame()
    equal(view:GetInstance(), DEADMINES, "the instance")
    equal(view:GetFloor(), 1, "its first floor")
    equal(#view:GetPins(), 1, "the first floor's placed boss")
    equal(view:GetPins()[1].boss.npcs[1], 644, "the boss")
end)

test("shows it where the client has no map of the player's place", function(world)
    EnterInstance(world, STOCKADE)
    world:OpenMap()
    equal(WorldMapFrame:GetMapID(), 947, "Blizzard's map on the world")
    expect(Shown(), "the dungeon's map over it")
end)

test("stays away outside instances, and in one without a map", function(world)
    world:OpenMap()
    expect(not Shown(), "outside")
    WorldMapFrame:Hide()
    EnterInstance(world, NO_MAP)
    world:OpenMap()
    expect(not Shown(), "no map to draw")
    WorldMapFrame:Hide()
    EnterInstance(world, 12345)
    world:OpenMap()
    expect(not Shown(), "an unknown instance")
end)

test("hides when the player browses to another map, and comes back on theirs", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    world:ShowMap(10)
    expect(not Shown(), "hidden on the continent")
    world:ShowMap(1)
    expect(Shown(), "back on the player's map")
end)

test("a right click shows the zone map until the map is opened again", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    local frame = Frame()
    frame:GetScript("OnMouseUp")(frame, "RightButton")
    expect(not Shown(), "hidden")
    world:ShowMap(10)
    world:ShowMap(1)
    expect(not Shown(), "still hidden while the map stays open")
    WorldMapFrame:Hide()
    world:OpenMap()
    expect(Shown(), "shown again")
end)

test("remembers the floor picked for each instance", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    local _, view = Frame()
    local menu = world:DropdownMenu(view.dropdown)
    equal(#menu, 2, "a radio per floor")
    equal(menu[2].text, world.L["map.dungeons.floor"]:format(2), "named by its number")
    expect(menu[1].isSelected() and not menu[2].isSelected(), "the first selected")
    world:PickDropdownEntry(view.dropdown, menu[2])
    equal(view:GetFloor(), 2, "the second floor")
    equal(view:GetPins()[1].boss.npcs[1], 639, "its boss")
    WorldMapFrame:Hide()
    EnterInstance(world, STOCKADE)
    world:OpenMap()
    equal(view:GetFloor(), 1, "another instance on its own floor")
    expect(not view.dropdown:IsShown(), "no dropdown for a single floor")
    WorldMapFrame:Hide()
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    equal(view:GetFloor(), 2, "the floor picked before")
end)

test("draws the floor's tiles and names the bosses in the client's language", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    local _, view = Frame()
    equal(view.tiles[1].texture, 11, "the first tile's file")
    equal(view.tiles[12].texture, 22, "the last tile's file")
    local boss = view:GetPins()[1].boss
    equal(Dungeons():GetBossName(boss), GetLocale() == "frFR" and "Rhahk’Zor" or "Rhahk'Zor", "the boss's name")
    equal(Dungeons():GetName(DEADMINES), "The Deadmines", "the instance's name")
end)

test("goes away when leaving the instance and when turned off", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    world:StandAt(0, 0)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    expect(not Shown(), "hidden outside")
    EnterInstance(world, DEADMINES)
    expect(Shown(), "shown inside")
    world:Setting("map.dungeons.enabled"):SetValue(false)
    expect(not Shown(), "hidden when off")
    WorldMapFrame:Hide()
    world:OpenMap()
    expect(not Shown(), "and stays away")
    world:Setting("map.dungeons.enabled"):SetValue(true)
    expect(Shown(), "back when on")
end)

test("lets other features use its data while off", function(world)
    world:Setting("map.dungeons.enabled"):SetValue(false)
    equal(Dungeons():GetInstanceByArea(1581), DEADMINES, "an area's instance")
    expect(Dungeons():HasMap(DEADMINES) and not Dungeons():HasMap(NO_MAP), "which have maps")
    EnterInstance(world, STOCKADE)
    equal(Dungeons():GetCurrent(), STOCKADE, "the instance the player is in")
    local view = Dungeons():CreateView(UIParent)
    view.frame:SetSize(501, 501)
    view:SetInstance(DEADMINES, 2)
    equal(view:GetFloor(), 2, "a view of its own")
    equal(view.clip:GetWidth(), 501, "the art fitted to the frame's width")
    equal(view.clip:GetHeight(), 334, "at its own proportions")
end)
