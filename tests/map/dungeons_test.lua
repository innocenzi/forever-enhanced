-- Dungeon maps: the dungeon's map over Blizzard's world map inside an instance, its
-- floors and boss pins, and Blizzard's map never written into.
-- The fake world (tests/client/maps.lua): inside an instance, the player's map is a dungeon map
-- without art (3), so the world map opens on its zone (1); instance 34 has no map at
-- all, and the world map opens on Azeroth (947) there.

local DEADMINES, STOCKADE, NO_MAP = 36, 34, 99

-- The dungeons' data and map widget (ns.Dungeons, whether or not the feature is on).
local function Dungeons()
    return ForeverEnhanced.Dungeons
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
            { npcs = { 644 }, name = "Rhahk'Zor", frFR = "Rhahk’Zor", display = 14403, floor = 1, x = 0.5, y = 0.25 },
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
    return ForeverEnhanced:GetFeature("map", "dungeons").WorldMap:GetFrame()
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

test("draws a boss's pin as its face, or as a skull without one", function(world)
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    local _, view = Frame()
    local pin = view:GetPins()[1]
    equal(pin.Icon.portraitDisplayID, 14403, "the boss's face")
    expect(pin.Ring:IsShown(), "in the ring")
    expect(not pin.Mark:IsShown(), "no skull over it")
    WorldMapFrame:Hide()
    EnterInstance(world, STOCKADE)
    world:OpenMap()
    pin = view:GetPins()[1]
    equal(pin.Icon.portraitDisplayID, nil, "no face for a boss the data has no display of")
    expect(pin.Ring:IsShown() and pin.Mark:IsShown(), "a skull in the ring instead")
end)

test("marks where players arrive on a floor as the game's entrance, under the bosses' pins", function(world)
    Dungeons().Data[DEADMINES].arrivals = { { floor = 1, x = 0.25, y = 0.5 }, { floor = 2, x = 0.1, y = 0.2 } }
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    local _, view = Frame()
    local marks = view:GetEntrancePins()
    equal(#marks, 1, "the first floor's entrance")
    equal(marks[1].Icon:GetAtlas(), "dungeon", "the game's mark of a dungeon's entrance")
    equal(marks[1].place.x, 0.25, "the data's place")
    -- (a frame's children are over it: the fake client doesn't raise them)
    equal(marks[1]:GetParent(), view.entranceFrame, "in the entrances' frame")
    expect(view.entranceFrame:GetFrameLevel() < view.pinFrame:GetFrameLevel(), "which is under the bosses' pins")
    marks[1]:RunScript("OnEnter")
    equal(world.tooltip, world.L["map.dungeons.entrance"], "named by its tooltip")
    view:SetFloor(2)
    marks = view:GetEntrancePins()
    equal(#marks, 1, "the second floor's own")
    equal(marks[1].place.y, 0.2, "its place")

    -- A raid's is the game's raid mark; an instance without any has none.
    Dungeons().Data[STOCKADE].raid = true
    Dungeons().Data[STOCKADE].arrivals = { { floor = 1, x = 0.5, y = 0.5 } }
    WorldMapFrame:Hide()
    EnterInstance(world, STOCKADE)
    world:OpenMap()
    equal(view:GetEntrancePins()[1].Icon:GetAtlas(), "raid", "a raid's entrance")
    Dungeons().Data[STOCKADE].arrivals = nil
    view:SetInstance(STOCKADE)
    equal(#view:GetEntrancePins(), 0, "none without an arrival")
end)

test("draws a floor cut out of the minimap from inside its first tile", function(world)
    -- 700 by 600 pixels of a 2 by 2 grid of 512 pixel tiles, one of them missing.
    Dungeons().Data[STOCKADE].floors[1] =
        { width = 700, height = 600, tile = 512, left = 300, top = 100, tiles = { 71, 0, 73, 74 } }
    EnterInstance(world, STOCKADE)
    world:OpenMap()
    local _, view = Frame()
    local _, _, _, x, y = view.tiles[1]:GetPoint(1)
    equal(x, -300, "the first tile starts left of the floor")
    equal(y, 100, "and above it")
    _, _, _, x, y = view.tiles[4]:GetPoint(1)
    equal(x, 212, "the second column")
    equal(y, -412, "the second row")
    expect(view.tiles[1]:IsShown(), "a tile is shown")
    expect(not view.tiles[2]:IsShown(), "a cell without a tile is left empty")
    -- The same textures draw the next map whole.
    EnterInstance(world, DEADMINES)
    world:OpenMap()
    _, _, _, x, y = view.tiles[1]:GetPoint(1)
    equal(x, 0, "another map's first tile is back in its corner")
    equal(y, 0, "at the top")
    expect(view.tiles[2]:IsShown(), "and all its tiles are shown")
end)

test("draws a drawn map from the addon's own texture, its levels named", function(world)
    world.areaNames[17310] = "Festering Grotto"
    _G.DUNGEON_FLOOR_TEST2 = "The Underbelly"
    local drawn = { width = 1024, height = 683, tile = 1024 }
    local function Level(fields, texture)
        local level = { tiles = { texture } }
        for key, value in pairs(drawn) do
            level[key] = value
        end
        for key, value in pairs(fields) do
            level[key] = value
        end
        return level
    end
    Dungeons().Data[STOCKADE].floors = {
        Level({ area = 17310 }, "hold"),
        Level({ name = "DUNGEON_FLOOR_TEST2" }, "hold-underbelly"),
        Level({ label = "burrow" }, "hold-burrow"),
        Level({}, "hold-other"),
    }
    EnterInstance(world, STOCKADE)
    world:OpenMap()
    local _, view = Frame()
    local media = "Interface\\AddOns\\ForeverEnhanced\\modules\\map\\dungeons\\media\\"
    equal(view.tiles[1].texture, media .. "hold", "the level's texture")
    local menu = world:DropdownMenu(view.dropdown)
    equal(menu[1].text, "Festering Grotto", "a level named by its area")
    equal(menu[2].text, "The Underbelly", "by the game's string")
    equal(menu[3].text, world.L["map.dungeons.levels.burrow"], "by ours")
    equal(menu[4].text, world.L["map.dungeons.floor"]:format(4), "else by its number")
    world:PickDropdownEntry(view.dropdown, menu[3])
    equal(view.tiles[1].texture, media .. "hold-burrow", "the level picked")
    _G.DUNGEON_FLOOR_TEST2 = nil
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

-- (the generated data itself, not the fixture)
register("every drawn level of the data has its texture and a name", function(world)
    local drawn = 0
    for instanceID, instance in pairs(Dungeons().Data) do
        for index, floor in ipairs(instance.floors) do
            for _, tile in ipairs(floor.tiles) do
                if type(tile) == "string" then
                    drawn = drawn + 1
                    local file = io.open("modules/map/dungeons/media/" .. tile .. ".blp", "rb")
                    expect(file ~= nil, "the texture " .. tile)
                    if file then
                        equal(file:read(4), "BLP2", tile .. " is a texture the game reads")
                        file:close()
                    end
                end
            end
            if floor.label then
                local key = "map.dungeons.levels." .. floor.label
                expect(world.L[key] ~= key, "the string " .. key)
            end
            if #instance.floors > 1 and type(floor.tiles[1]) == "string" then
                expect(
                    floor.name ~= nil or floor.area ~= nil or floor.label ~= nil,
                    ("a name for level %d of instance %d"):format(index, instanceID)
                )
            end
        end
    end
    expect(drawn > 0, "the data has drawn maps")
end)

register("every placed boss of the data is on a level of its dungeon, inside its map", function()
    local placed = 0
    for instanceID, instance in pairs(Dungeons().Data) do
        for _, boss in ipairs(instance.bosses) do
            if boss.floor then
                placed = placed + 1
                local floor = instance.floors[boss.floor]
                local where = ("NPC %d of instance %d"):format(boss.npcs[1], instanceID)
                expect(floor ~= nil, "a level for " .. where)
                expect(boss.x >= 0 and boss.x <= 1 and boss.y >= 0 and boss.y <= 1, where .. " is on the map")
            else
                expect(boss.x == nil and boss.y == nil, "no place without a level")
            end
        end
    end
    expect(placed > 0, "the data places bosses")
end)

register("every arrival of the data is on a level of its dungeon, inside its map", function()
    local arrived = 0
    for instanceID, instance in pairs(Dungeons().Data) do
        for _, arrival in ipairs(instance.arrivals or {}) do
            arrived = arrived + 1
            local where = ("an arrival of instance %d"):format(instanceID)
            expect(instance.floors[arrival.floor] ~= nil, "a level for " .. where)
            expect(arrival.x >= 0 and arrival.x <= 1 and arrival.y >= 0 and arrival.y <= 1, where .. " is on the map")
        end
    end
    expect(arrived > 0, "the data has arrivals")
end)

-- (whatever its map is made of: the game's, a drawn picture, the minimap)
register("every dungeon of the data with a map marks its entrance on it", function()
    local mapped = 0
    for instanceID, instance in pairs(Dungeons().Data) do
        if #instance.floors > 0 then
            mapped = mapped + 1
            expect(#(instance.arrivals or {}) > 0, ("an arrival on the map of instance %d"):format(instanceID))
        end
    end
    expect(mapped > 0, "the data has maps")
end)

register("every entrance of the data is a place on a zone's map", function()
    local entered = 0
    for instanceID, instance in pairs(Dungeons().Data) do
        for _, entrance in ipairs(instance.entrances or {}) do
            entered = entered + 1
            local where = ("an entrance of instance %d"):format(instanceID)
            expect(type(entrance.map) == "number" and entrance.map > 0, "a map for " .. where)
            expect(
                entrance.x >= 0 and entrance.x <= 100 and entrance.y >= 0 and entrance.y <= 100,
                where .. " is on the map"
            )
        end
    end
    expect(entered > 0, "the data has entrances")
end)
