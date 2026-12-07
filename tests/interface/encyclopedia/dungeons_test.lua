-- The encyclopedia's Dungeons tab and dungeon pages: the dungeons and raids listed by
-- level, a dungeon's map (map.dungeons' widget), quests and bosses in order with their
-- loot on its page, from map.dungeons' data; the dungeons completed (the legacy
-- challenges); a dungeon found by what players call it.

local DEADMINES, STOCKADE, MOLTEN_CORE, CANYON = 36, 34, 409, 2784

local function Encyclopedia(world)
    return world.ns:GetFeature("interface", "encyclopedia")
end

local function Dungeons(world)
    return world.ns:GetFeature("map", "dungeons")
end

local function Tab(world)
    return Encyclopedia(world).DungeonsTab
end

local function Window(world)
    return Encyclopedia(world).Window
end

local function Details(world)
    return Encyclopedia(world).Details
end

-- The Deadmines' name in the client's language.
local function DeadminesName()
    return GetLocale() == "frFR" and "Les Mortemines" or "The Deadmines"
end

local function Lines(lines)
    return table.concat(lines, "\n")
end

-- A line of `size` fields, the missing ones empty.
local function Line(fields, size)
    local line = {}
    for index = 1, size do
        line[index] = fields[index] or ""
    end
    return table.concat(line, "\t")
end

-- An NPCS line (database.lua): its title, level, the dungeon it is in and its drops.
local function NPC(id, name, subName, level, dungeon, drops)
    local fields = { tostring(id), name, subName, tostring(level), tostring(level), "1", [11] = drops }
    fields[15] = tostring(dungeon)
    return Line(fields, 15)
end

-- A QUESTS line: its level, the dungeon it is filed under, the level it requires (1) and
-- its side (the Alliance's).
local function Quest(id, name, level, dungeon, required, side)
    local fields = { tostring(id), name, tostring(level), tostring(required or 1), side or "A" }
    fields[16] = tostring(dungeon)
    return Line(fields, 16)
end

-- Four instances: the Deadmines (two floors, three bosses, one not placed, two
-- quests), the Stockade (one floor, one boss), a raid, and a dungeon without a map.
local function UseData(world)
    world.player.faction = "Alliance"
    world.areaNames[1581] = DeadminesName()
    world.areaNames[717] = "The Stockade"
    world.areaNames[2717] = "Molten Core"
    world.areaNames[15475] = "Demon Fall Canyon"
    local tiles = { 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22 }
    local data = Dungeons(world).Data
    for instanceID in pairs(data) do
        data[instanceID] = nil
    end
    data[DEADMINES] = {
        english = "The Deadmines Deadmines",
        area = 1581,
        areas = { 1581 },
        floors = {
            { width = 1002, height = 668, tile = 256, tiles = tiles },
            { width = 1002, height = 668, tile = 256, tiles = tiles },
        },
        bosses = {
            { npcs = { 644 }, name = "Rhahk'Zor", display = 14403, floor = 1, x = 0.5, y = 0.25 },
            { npcs = { 643 }, name = "Sneed" },
            { npcs = { 639 }, name = "Edwin VanCleef", floor = 2, x = 0.6, y = 0.4 },
        },
        quests = { 2040, 166 },
    }
    data[STOCKADE] = {
        english = "The Stockade",
        area = 717,
        areas = { 717 },
        floors = { { width = 1002, height = 668, tile = 256, tiles = tiles } },
        bosses = { { npcs = { 1696 }, name = "Targorr the Dread", floor = 1, x = 0.1, y = 0.9 } },
        quests = {},
    }
    data[MOLTEN_CORE] = {
        raid = true,
        english = "Molten Core",
        area = 2717,
        areas = { 2717 },
        floors = {},
        bosses = { { npcs = { 12118 }, name = "Lucifron" } },
        quests = {},
    }
    data[CANYON] = {
        english = "Demon Fall Canyon",
        area = 15475,
        areas = { 15475 },
        floors = {},
        bosses = { { npcs = { 226923 }, name = "Grimroot" } },
        quests = {},
    }
    local encyclopedia = Encyclopedia(world).Data
    encyclopedia.NPCS = Lines({
        NPC(639, "Edwin VanCleef", "Defias Kingpin", 21, 1581, "2874:100,5191:20,5193:30"),
        NPC(643, "Sneed", "", 20, 1581),
        NPC(644, "Rhahk'Zor", "The Foreman", 19, 1581),
        NPC(1696, "Targorr the Dread", "", 24, 717),
        NPC(12118, "Lucifron", "", 63, 2717),
        NPC(226923, "Grimroot", "", 60, 15475),
    })
    encyclopedia.QUESTS = Lines({
        Quest(166, "The Defias Brotherhood", 22, 1581),
        Quest(2040, "Underground Assault", 20, 1581, 15),
    })
    -- (VanCleef's drops: a letter of no worth, two rare items)
    encyclopedia.ITEMS = Lines({
        Line({ "2874", "An Unsent Letter", "1", "639" }, 14),
        Line({ "5191", "Cruel Barb", "3", "639" }, 14),
        Line({ "5193", "Cape of the Brotherhood", "3", "639" }, 14),
    })
    world.quality[2874], world.quality[5191], world.quality[5193] = 1, 3, 3
    encyclopedia.OBJECTS, encyclopedia.SPELLS = "", ""
    Encyclopedia(world).Sources:Changed()
end

local function ShowTab(world)
    Window(world):Open(nil, nil, nil, false, "dungeons")
    world:NextFrame()
end

-- The list: labels as [section count], dungeons as d and their ID.
local function Listed(world)
    local items = {}
    for _, item in ipairs(Tab(world):GetItems()) do
        if item.label then
            table.insert(items, ("[%s %d]"):format(item.section, item.count))
        else
            table.insert(items, item.kind:sub(1, 1) .. item.id)
        end
    end
    return table.concat(items, " ")
end

-- The list's row of the dungeon `instanceID`.
local function Row(world, instanceID)
    for _, row in ipairs(Tab(world):GetRows()) do
        if row.entry and row.entry.id == instanceID then
            return row
        end
    end
    error("no row for " .. instanceID)
end

local function Search(world, text)
    Tab(world).SearchBox:SetText(text)
    world:NextFrame()
end

-- Dungeons then raids, each by its bosses' levels.
local ALL = "[dungeon 3] d36 d34 d2784 [raid 1] d409"

test("the tab lists dungeons then raids, by level, none picked at first", function(world)
    UseData(world)
    ShowTab(world)
    equal(Listed(world), ALL, "dungeons by level, then raids")
    equal(Window(world):GetTabButton("dungeons").tooltipText, DUNGEONS, "its side tab: the game's own word")
    equal(Details(world):GetShown(), nil, "no page yet")
    equal(Details(world):GetEmptyText(), world.L["interface.encyclopedia.dungeonsTab.pick"], "asks for a dungeon")
    local row = Row(world, DEADMINES)
    equal(row.Name:GetText(), DeadminesName(), "a dungeon's name")
    equal(row.Value:GetText(), "19-21", "its bosses' levels")
    equal(row.Subtitle:GetText() or "", "", "nothing under it: its label says what it is")
end)

test("picking a dungeon shows its page, shown again the next time", function(world)
    UseData(world)
    ShowTab(world)
    Row(world, STOCKADE):RunScript("OnClick", "LeftButton")
    local shown = Details(world):GetShown()
    equal(shown.kind .. shown.id, "dungeon34", "its page shown")
    equal(Encyclopedia(world):GetCharacterStore().dungeons.id, STOCKADE, "remembered")
    equal(Listed(world), ALL, "the list as it was")
end)

test("the tab opens on the dungeon picked last", function(world)
    UseData(world)
    Encyclopedia(world):GetCharacterStore().dungeons = { id = MOLTEN_CORE }
    ShowTab(world)
    equal(Details(world):GetShown().id, MOLTEN_CORE, "its page")
    equal(Listed(world), ALL, "every dungeon still listed")
end)

test("inside a dungeon, the tab shows that one", function(world)
    UseData(world)
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    world:StandAt(0, 0, 0, STOCKADE)
    ShowTab(world)
    equal(Details(world):GetShown().id, STOCKADE, "the dungeon the player is in")
    equal(Listed(world), ALL, "every dungeon still listed")
end)

test("a dungeon's page leaves out the other faction's quests", function(world)
    UseData(world)
    -- (a quest of the Horde's and one of both, before the Alliance's two)
    local quests = Dungeons(world).Data[DEADMINES].quests
    table.insert(quests, 1, 373)
    table.insert(quests, 2, 214)
    local encyclopedia = Encyclopedia(world)
    encyclopedia.Data.QUESTS = Lines({
        encyclopedia.Data.QUESTS,
        Quest(373, "The Unsent Letter", 18, 1581, 1, "H"),
        Quest(214, "Red Silk Bandanas", 19, 1581, 1, "AH"),
    })
    encyclopedia.Sources:Changed()
    encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local title = world.L["interface.encyclopedia.sections.dungeon.quests"]
    local rows = Details(world):GetLinkRows()
    equal(rows[1].entry.id, 214, "the quest of both factions first")
    equal(rows[2].entry.id, 2040, "then the Alliance's")
    equal(rows[3].entry.id, 166, "both")
    equal(rows[4].entry.kind, "npc", "the Horde's left out")
    expect(Details(world):GetText():find(title .. " (3)", 1, true), "nor counted")
    equal(#encyclopedia.Sources:Get("dungeon", DEADMINES).links.quests, 4, "its record keeps them all")

    world.player.faction = "Horde"
    Window(world):Pick({ kind = "dungeon", id = STOCKADE })
    Window(world):Pick({ kind = "dungeon", id = DEADMINES })
    rows = Details(world):GetLinkRows()
    equal(rows[1].entry.id, 373, "a Horde character sees the Horde's")
    equal(rows[2].entry.id, 214, "and the one of both")
    equal(rows[3].entry.kind, "npc", "not the Alliance's")
end)

test("a dungeon's page shows its levels, its bosses and its quests", function(world)
    UseData(world)
    world.player.level = 20
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local L = world.L
    local text = Details(world):GetText()
    expect(text:find(DeadminesName(), 1, true), "its name")
    expect(text:find(L["interface.encyclopedia.kinds.dungeon"], 1, true), "its kind")
    expect(text:find("19-21", 1, true), "its bosses' levels")
    expect(text:find(L["interface.encyclopedia.sections.dungeon.quests"], 1, true), "its quests")
    local rows = Details(world):GetLinkRows()
    equal(#rows, 7, "two quests, three bosses and two items")
    equal(rows[1].entry.id, 2040, "its quests first, by level")
    equal(rows[1].Subtitle:GetText() or "", "", "nothing under a quest the player can take")
    equal(rows[3].entry.id, 644, "then the first boss met")
    equal(rows[3].Subtitle:GetText(), "The Foreman", "its title, not the dungeon it is in")
    equal(rows[3].Value:GetText(), "19", "its level")
    equal(rows[4].Subtitle:GetText() or "", "", "nothing under a boss without a title")
    local bosses = L["interface.encyclopedia.sections.dungeon.bosses"]
    expect(not text:find(bosses .. " (", 1, true), "no section over the bosses: each is one")
    expect(not Window(world).WowheadButton:IsShown(), "no Wowhead page for a dungeon")
end)

test("a dungeon's page shows its map, a pin or a row opening its boss, Back returning", function(world)
    UseData(world)
    world.player.level = 20
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)

    local view = Encyclopedia(world).DungeonPage.View
    equal(view:GetInstance(), DEADMINES, "its map")
    expect(view.frame:IsVisible(), "shown")
    equal(#view:GetPins(), 1, "the first floor's placed boss")
    equal(view:GetPins()[1].Icon.portraitDisplayID, 14403, "drawn as its face")
    world:ClickFrame(view:GetPins()[1])
    local shown = Details(world):GetShown()
    equal(shown.kind .. shown.id, "npc644", "a pin's click shows the boss")
    expect(Window(world).WowheadButton:IsShown(), "which has a Wowhead page")
    world:ClickFrame(Details(world).BackButton)
    equal(Details(world):GetShown().id, DEADMINES, "Back returns to the dungeon")

    world:ClickFrame(Details(world):GetLinkRows()[5])
    shown = Details(world):GetShown()
    equal(shown.kind .. shown.id, "npc639", "a boss's row shows the boss")
    equal(Encyclopedia(world):GetCharacterStore().dungeons.id, DEADMINES, "the dungeon still the one picked")
end)

test("a dungeon's page lists each boss's loot under it, the most likely first", function(world)
    UseData(world)
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local loot, shared = Encyclopedia(world).DungeonSource:GetLoot(DEADMINES)
    equal(#loot[639], 2, "the boss's items worth listing")
    equal(loot[643], nil, "nothing for a boss without any")
    equal(#shared, 0, "none shared")
    local sharedTitle = world.L["interface.encyclopedia.dungeonSharedLoot"]
    expect(not Details(world):GetText():find(sharedTitle, 1, true), "no line about shared loot")
    local rows = Details(world):GetLinkRows()
    equal(rows[5].entry.kind .. rows[5].entry.id, "npc639", "the boss")
    equal(rows[6].entry.kind .. rows[6].entry.id, "item5193", "its likeliest drop under it")
    equal(rows[7].entry.id, 5191, "then the next")
    equal(rows[6].Value:GetText(), world.L["interface.encyclopedia.chance"]:format("30"), "its chance")
    equal(rows[6].Subtitle:GetText(), Encyclopedia(world).Sources:Get("item", 5193).itemSubType or "", "what it is")
    expect(not rows[6].Stripe:IsShown() and rows[7].Stripe:IsShown(), "every other row tinted")
    equal(#Details(world):GetLootMoreButtons(), 0, "none folded")
    world:ClickFrame(rows[7])
    local shown = Details(world):GetShown()
    equal(shown.kind .. shown.id, "item5191", "a click shows the item")
end)

test("a boss's rare drops are folded into a line, listed once it is clicked", function(world)
    UseData(world)
    local encyclopedia = Encyclopedia(world)
    encyclopedia.Data.NPCS = Lines({
        NPC(639, "Edwin VanCleef", "Defias Kingpin", 21, 1581, "5191:0.5,5193:30"),
        NPC(643, "Sneed", "", 20, 1581, "5191"),
        NPC(644, "Rhahk'Zor", "The Foreman", 19, 1581, "5193:0.2"),
        NPC(1696, "Targorr the Dread", "", 24, 717),
        NPC(12118, "Lucifron", "", 63, 2717),
        NPC(226923, "Grimroot", "", 60, 15475),
    })
    encyclopedia.Sources:Changed()
    encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local rows = Details(world):GetLinkRows()
    equal(#rows, 7, "two quests, three bosses, a drop of unknown chance and the likely one")
    equal(rows[5].entry.kind .. rows[5].entry.id, "item5191", "a drop of unknown chance is listed")
    equal(rows[5].Value:GetText(), world.L["interface.encyclopedia.chanceUnknown"], "its chance unknown")
    equal(rows[7].entry.id, 5193, "the likely drop under its boss")
    local more = Details(world):GetLootMoreButtons()
    equal(#more, 2, "a line under each boss with rare drops")
    local text = world.L["interface.encyclopedia.dungeonRareLoot"]:format(1)
    equal(more[1].Text:GetText(), text, "a boss with rare drops only")
    equal(more[2].Text:GetText(), text, "a drop under one percent counted")

    world:ClickFrame(more[2])
    rows = Details(world):GetLinkRows()
    equal(#rows, 8, "the boss's rare drop listed")
    equal(rows[8].entry.id, 5191, "after the likely one")
    more = Details(world):GetLootMoreButtons()
    equal(more[1].Text:GetText(), text, "the other boss's still folded")
    equal(more[2].Text:GetText(), world.L["interface.encyclopedia.dungeonRareLoot.hide"], "its line hides them")
    equal(Details(world):GetShown().id, DEADMINES, "the dungeon still shown")
    world:ClickFrame(more[2])
    equal(#Details(world):GetLinkRows(), 7, "hidden again")
    world:ClickFrame(Details(world):GetLootMoreButtons()[2])

    Window(world):Pick({ kind = "dungeon", id = STOCKADE })
    Window(world):Pick({ kind = "dungeon", id = DEADMINES })
    equal(#Details(world):GetLinkRows(), 7, "folded again once another page was shown")
end)

test(
    "a dungeon's page searched lists the bosses found with their loot, and the drops found under theirs",
    function(world)
        UseData(world)
        local encyclopedia = Encyclopedia(world)
        encyclopedia.Data.NPCS = Lines({
            NPC(639, "Edwin VanCleef", "Defias Kingpin", 21, 1581, "5191:0.5,5193:30"),
            NPC(643, "Sneed", "", 20, 1581, "5191"),
            NPC(644, "Rhahk'Zor", "The Foreman", 19, 1581, "5193:0.2"),
        })
        -- (the client names the items it has)
        world.itemNames[5193] = "Cape of the Brotherhood"
        encyclopedia.Sources:Changed()
        encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
        ShowTab(world)
        -- The rows shown, as q (a quest), n (a boss) or i (an item) and their ID.
        local function Search(text)
            Details(world).SearchBox.text = text
            Details(world).SearchBox:RunScript("OnTextChanged", true)
            world:NextFrame()
            local rows = {}
            for _, row in ipairs(Details(world):GetLinkRows()) do
                table.insert(rows, row.entry.kind:sub(1, 1) .. row.entry.id)
            end
            return table.concat(rows, " ")
        end

        equal(Search("sneed"), "n643 i5191", "a boss found by its name, with its loot")
        equal(Search("foreman"), "n644", "one found by its title: its loot as it was")
        equal(#Details(world):GetLootMoreButtons(), 1, "its rare drop still folded")
        equal(Search("cape"), "n644 i5193 n639 i5193", "a drop found, under each boss dropping it")
        equal(#Details(world):GetLootMoreButtons(), 0, "the rare one listed too, nothing folded")
        equal(Search("defias brotherhood"), "q166", "its quests too")
        equal(Search(""), "q2040 q166 n644 n643 i5191 n639 i5193", "cleared: the whole page")
    end
)

test("a boss's drop says its slot and what it is, its chance in whole percents", function(world)
    UseData(world)
    local encyclopedia = Encyclopedia(world)
    world.itemTypes[5193] = { "Armor", "Cloth", "INVTYPE_HEAD" }
    encyclopedia.Data.NPCS = encyclopedia.Data.NPCS:gsub("5191:20,5193:30", "5191:12.4,5193:33.3")
    encyclopedia.Sources:Changed()
    encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local L = world.L
    local rows = Details(world):GetLinkRows()
    local subType = encyclopedia.Sources:Get("item", 5193).itemSubType
    equal(rows[6].Subtitle:GetText(), L["interface.encyclopedia.slotAndType"]:format(INVTYPE_HEAD, subType), "both")
    equal(rows[6].Value:GetText(), L["interface.encyclopedia.chance"]:format("33"), "rounded")
    equal(rows[7].Value:GetText(), L["interface.encyclopedia.chance"]:format("12"), "the next too")
end)

test("an item several of a dungeon's bosses drop is listed once, after them", function(world)
    UseData(world)
    local encyclopedia = Encyclopedia(world)
    encyclopedia.Data.NPCS = Lines({
        NPC(639, "Edwin VanCleef", "Defias Kingpin", 21, 1581, "5191:20,5193:30"),
        NPC(643, "Sneed", "", 20, 1581, "5191:5"),
        NPC(644, "Rhahk'Zor", "The Foreman", 19, 1581, "5191:10"),
        NPC(1696, "Targorr the Dread", "", 24, 717),
        NPC(12118, "Lucifron", "", 63, 2717),
        NPC(226923, "Grimroot", "", 60, 15475),
    })
    encyclopedia.Sources:Changed()
    encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local loot, shared = encyclopedia.DungeonSource:GetLoot(DEADMINES)
    equal(#loot[639], 1, "the boss's own item")
    equal(loot[639][1].id, 5193, "the one only it drops")
    equal(loot[644], nil, "nothing left for the others")
    equal(#shared, 1, "the shared item, once")
    equal(shared[1].id, 5191, "the one all three drop")
    local text = Details(world):GetText()
    expect(text:find(world.L["interface.encyclopedia.dungeonSharedLoot"], 1, true), "a line saying so")
    local rows = Details(world):GetLinkRows()
    equal(#rows, 7, "two quests, three bosses, an item and the shared one")
    equal(rows[6].entry.id, 5193, "the boss's own under it")
    equal(rows[7].entry.id, 5191, "the shared one last")
    equal(
        rows[7].Value:GetText(),
        encyclopedia.Describe:GetChanceRange(5, 20),
        "from its least to its most likely boss"
    )
end)

-- Rhahk'Zor drops two of Forever's own items: our database has no quality for them, and
-- the client hasn't their data. One is rare, the other of no worth.
local WILLCRUSHER, SHACKLE = 276732, 276733
local function UseUnknownDrops(world)
    UseData(world)
    local encyclopedia = Encyclopedia(world)
    encyclopedia.Data.ITEMS = Lines({
        encyclopedia.Data.ITEMS,
        Line({ tostring(WILLCRUSHER), "Alcaz Willcrusher", "", "644" }, 14),
        Line({ tostring(SHACKLE), "Worn Shackle", "", "644" }, 14),
    })
    encyclopedia.Data.NPCS = Lines({
        NPC(639, "Edwin VanCleef", "Defias Kingpin", 21, 1581, "2874:100,5191:20,5193:30"),
        NPC(643, "Sneed", "", 20, 1581),
        NPC(644, "Rhahk'Zor", "The Foreman", 19, 1581, WILLCRUSHER .. "," .. SHACKLE),
        NPC(1696, "Targorr the Dread", "", 24, 717),
        NPC(12118, "Lucifron", "", 63, 2717),
        NPC(226923, "Grimroot", "", 60, 15475),
    })
    world.unloadedItems[WILLCRUSHER], world.unloadedItems[SHACKLE] = true, true
    world.quality[WILLCRUSHER], world.quality[SHACKLE] = 3, 1
    encyclopedia.Sources:Changed()
    encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
end

test("a boss's drop whose quality only the client knows is listed once its data loads", function(world)
    UseUnknownDrops(world)
    ShowTab(world)
    local encyclopedia = Encyclopedia(world)
    local loot, _, unknown = encyclopedia.DungeonSource:GetLoot(DEADMINES)
    equal(loot[644], nil, "nothing under the boss yet")
    equal(table.concat(unknown, " "), WILLCRUSHER .. " " .. SHACKLE, "its drops of unknown quality")
    equal(#Details(world):GetLinkRows(), 7, "two quests, three bosses and the last one's two items")
    local requests = world.itemDataRequests
    equal(#requests, 2, "their data asked for, once each")
    equal(requests[1] .. " " .. requests[2], WILLCRUSHER .. " " .. SHACKLE, "both")

    world:LoadItem(WILLCRUSHER)
    world:LoadItem(SHACKLE)
    equal(#Details(world):GetLinkRows(), 7, "not drawn again for each")
    world:NextFrame()
    local rows = Details(world):GetLinkRows()
    equal(#rows, 8, "the rare one listed, the one of no worth left out")
    equal(rows[3].entry.kind .. rows[3].entry.id, "npc644", "the boss")
    equal(rows[4].entry.kind .. rows[4].entry.id, "item" .. WILLCRUSHER, "its drop under it")
    equal(encyclopedia.Sources:Get("item", WILLCRUSHER).quality, 3, "its record merged again, with its quality")
    equal(#world.itemDataRequests, 2, "nothing asked for again")
end)

test("a drop that loads while another page shows is listed when the dungeon shows again", function(world)
    UseUnknownDrops(world)
    world.quality[SHACKLE] = 2
    ShowTab(world)
    Window(world):Pick({ kind = "dungeon", id = STOCKADE })
    world:LoadItem(WILLCRUSHER)
    -- (the other reaches the client's cache some other way: no answer to our request)
    world.unloadedItems[SHACKLE] = nil
    world:NextFrame()
    equal(Details(world):GetShown().id, STOCKADE, "the page shown left as it is")
    equal(#Details(world):GetLinkRows(), 1, "its boss alone")

    Window(world):Pick({ kind = "dungeon", id = DEADMINES })
    local rows = Details(world):GetLinkRows()
    equal(#rows, 9, "both listed")
    equal(rows[4].entry.id, WILLCRUSHER, "the one that loaded")
    equal(rows[5].entry.id, SHACKLE, "and the one the client learned of otherwise")
    equal(#world.itemDataRequests, 2, "nothing asked for again")
end)

test("a drop the server doesn't know is asked for once, and never listed", function(world)
    UseUnknownDrops(world)
    ShowTab(world)
    world:FailItemLoad(WILLCRUSHER)
    world:FailItemLoad(SHACKLE)
    world:NextFrame()
    equal(#Details(world):GetLinkRows(), 7, "neither listed")
    Window(world):Pick({ kind = "dungeon", id = STOCKADE })
    Window(world):Pick({ kind = "dungeon", id = DEADMINES })
    equal(#Details(world):GetLinkRows(), 7, "nor when the dungeon shows again")
    equal(#world.itemDataRequests, 2, "nor asked for again")
end)

test("a quest the player can't take says why on its dungeon's page", function(world)
    UseData(world)
    world.player.level = 5
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local row = Details(world):GetLinkRows()[1]
    local quest = Encyclopedia(world).Sources:Get("quest", 2040)
    local reason = Encyclopedia(world).Describe:GetQuestReason(quest)
    expect(reason ~= nil, "a reason")
    equal(row.Subtitle:GetText(), reason, "under its name")
end)

-- The encyclopedia's markers on the world map.
local function Markers()
    local markers = {}
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedEncyclopediaPinTemplate" then
            table.insert(markers, pin)
        end
    end
    return markers
end

test("a dungeon's page says where its entrances are; a row and Show on map open the map there", function(world)
    UseData(world)
    -- Two ways into the Deadmines, a zone each (maps 1 and 2: a continent each).
    Dungeons(world).Data[DEADMINES].entrances = { { map = 1, x = 42.5, y = 71.7 }, { map = 2, x = 30, y = 40.2 } }
    Encyclopedia(world).Sources:Changed()
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local L = world.L
    local Places = Encyclopedia(world).Places
    local button = Window(world):GetActionButton("showOnMap")
    expect(Details(world):GetText():find(L["interface.encyclopedia.entranceTitle"], 1, true), "its Entrance section")
    local rows = Places:GetRows()
    equal(#rows, 2, "a row an entrance")
    equal(rows[1].Name:GetText(), C_Map.GetMapInfo(1).name, "the zone it is in")
    equal(rows[1].Value:GetText(), L["interface.encyclopedia.coordinates"]:format(42.5, 71.7), "where on its map")
    equal(rows[2].Name:GetText(), C_Map.GetMapInfo(2).name, "the second, in its own zone")

    world:ClickFrame(rows[2])
    local call = world.openWorldMapCalls[#world.openWorldMapCalls]
    equal(call and call.mapID, 2, "a row opens its zone's map")
    expect(call.hardware, "from the click")
    local pinned = Places:GetPinned()
    equal(pinned.kind .. pinned.id, "dungeon" .. DEADMINES, "the dungeon pinned")
    equal(#Markers(), 1, "a marker on the entrance of that map")
    world:ClickFrame(Markers()[1])
    equal(Details(world):GetShown().id, DEADMINES, "a marker's click shows the dungeon")

    -- Show on map: the entrance nearest the player, on their continent.
    WorldMapFrame:Hide()
    expect(button:IsVisible(), "Show on map under its page")
    world:StandAt(300, 400, 1)
    world:ClickFrame(button)
    equal(
        world.openWorldMapCalls[#world.openWorldMapCalls].mapID,
        2,
        "the map of the entrance on the player's continent"
    )
    expect(not Window(world):IsShown(), "the window closed: the map in front")

    -- Inside an instance the player is nowhere: its first entrance.
    WorldMapFrame:Hide()
    world:StandAt(0, 0, 0, STOCKADE)
    Window(world):Open("dungeon", DEADMINES)
    world:ClickFrame(button)
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 1, "the first entrance's map")

    local calls = #world.openWorldMapCalls
    Window(world):Open("dungeon", DEADMINES)
    world:EnterCombat()
    world:ClickFrame(button)
    equal(#world.openWorldMapCalls, calls, "no map in combat")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "says so")
    expect(Window(world):IsShown(), "the window left open")
end)

test("a dungeon whose entrance is unknown has no Entrance section and no Show on map", function(world)
    UseData(world)
    Encyclopedia(world):GetCharacterStore().dungeons = { id = STOCKADE }
    ShowTab(world)
    local title = world.L["interface.encyclopedia.entranceTitle"]
    expect(not Details(world):GetText():find(title, 1, true), "no section")
    equal(#Encyclopedia(world).Places:GetRows(), 0, "no row")
    expect(not Window(world):GetActionButton("showOnMap"):IsVisible(), "no button")
end)

test("a dungeon without a map has a page without one; a raid says so", function(world)
    UseData(world)
    Encyclopedia(world):GetCharacterStore().dungeons = { id = MOLTEN_CORE }
    ShowTab(world)
    equal(Encyclopedia(world).DungeonPage.View, nil, "no map")
    local text = Details(world):GetText()
    expect(text:find("Molten Core", 1, true), "its page")
    expect(text:find(world.L["interface.encyclopedia.kinds.raid"], 1, true), "a raid, under its name")
end)

test("the search box narrows the dungeons by name, in English too, and by what players call them", function(world)
    UseData(world)
    ShowTab(world)
    Search(world, "stock")
    equal(Listed(world), "[dungeon 1] d34", "the dungeon of that name")
    Search(world, "deadmines")
    equal(Listed(world), "[dungeon 1] d36", "by its English name in every language")
    Search(world, "molten")
    equal(Listed(world), "[raid 1] d409", "a raid")
    Search(world, "vc")
    equal(Listed(world), "[dungeon 1] d36", "what players call it: its short form")
    Search(world, "morte mines")
    equal(Listed(world), "[dungeon 1] d36", "its French name's word, however it is typed")
    Search(world, "pris")
    equal(Listed(world), "[dungeon 1] d34", "an alias's first letters")
    Search(world, "sneed")
    equal(Listed(world), "", "not by its bosses")
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.dungeonsTab.noMatch"], "said so")
    Search(world, "")
    equal(Listed(world), ALL, "all of them back")
    equal(Tab(world):GetListStatus(), nil, "no status")
end)

test("a label's click folds its section, remembered, and a search looks into it", function(world)
    UseData(world)
    ShowTab(world)
    local label = Tab(world):GetRows()[1]
    label:RunScript("OnClick", "LeftButton")
    equal(Listed(world), "[dungeon 3] [raid 1] d409", "the dungeons folded")
    expect(Encyclopedia(world):GetCharacterStore().dungeons.folded.dungeon, "remembered")
    Search(world, "stock")
    equal(Listed(world), "[dungeon 1] d34", "found while folded")
    Search(world, "")
    equal(Listed(world), "[dungeon 3] [raid 1] d409", "folded again")
    Tab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Listed(world), ALL, "and unfolded")
end)

test("the tab goes with its part, and works while map.dungeons is off", function(world)
    UseData(world)
    world:Setting("map.dungeons.enabled"):SetValue(false)
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    equal(Listed(world), ALL, "listed with map.dungeons off")
    equal(Encyclopedia(world).DungeonPage.View:GetInstance(), DEADMINES, "its map too")
    world:Setting("interface.encyclopedia.dungeons"):SetValue(false)
    expect(not Window(world):GetTabButton("dungeons"):IsShown(), "no side tab")
    expect(not Window(world):IsTabShown("dungeons"), "the tab left")
    world:Setting("interface.encyclopedia.dungeons"):SetValue(true)
    expect(Window(world):GetTabButton("dungeons"):IsShown(), "back with the part")
end)

test("dungeons are entries like the others: found by name, linked from elsewhere", function(world)
    UseData(world)
    local record = Encyclopedia(world).Sources:Get("dungeon", DEADMINES)
    equal(record.name, DeadminesName(), "named after its area")
    equal(#record.links.bosses, 3, "its bosses")
    equal(record.links.quests[1].id, 2040, "its quests by level")
    equal(record.minLevel .. "-" .. record.maxLevel, "19-21", "its bosses' levels")
    local names, aliases = {}, {}
    Encyclopedia(world).DungeonSource:ForEachName("dungeon", function(id, name, alias)
        names[id], aliases[id] = name, alias
    end)
    equal(names[MOLTEN_CORE], "Molten Core", "named for the search index")
    equal(aliases[MOLTEN_CORE], nil, "no alias for a name already in English")
    equal(aliases[DEADMINES], "The Deadmines Deadmines", "found by its English names in every language")
    local subtitle = Encyclopedia(world).Describe:GetSubtitle(record)
    equal(subtitle, world.L["interface.encyclopedia.kinds.dungeon"], "a dungeon, under its name in lists")
    local raid = Encyclopedia(world).Sources:Get("dungeon", MOLTEN_CORE)
    equal(Encyclopedia(world).Describe:GetSubtitle(raid), world.L["interface.encyclopedia.kinds.raid"], "a raid")
end)

test("a dungeon's levels are the group finder's, else its bosses'; a skull's level reads ??", function(world)
    UseData(world)
    local sources, describe = Encyclopedia(world).Sources, Encyclopedia(world).Describe
    equal(describe:GetLevel(sources:Get("dungeon", DEADMINES)), "19-21", "its bosses' levels without others")
    Dungeons(world).Data[DEADMINES].minLevel, Dungeons(world).Data[DEADMINES].maxLevel = 17, 26
    sources:Changed()
    equal(describe:GetLevel(sources:Get("dungeon", DEADMINES)), "17-26", "the group finder's")
    equal(describe:GetLevel({ minLevel = 62, maxLevel = describe.SKULL_LEVEL }), "62-??", "a skull's level in a range")
    equal(describe:GetLevel({ minLevel = describe.SKULL_LEVEL }), "??", "and alone")

    -- A dungeon whose only boss is a skull has no level of its own.
    local data = Encyclopedia(world).Data
    data.NPCS = data.NPCS:gsub("12118\tLucifron\t\t63\t63", "12118\tLucifron\t\t9999\t9999")
    sources:Changed()
    equal(sources:Get("dungeon", MOLTEN_CORE).minLevel, nil, "a skull's level counts for nothing")
end)

test("a dungeon's icon is its last boss's portrait", function(world)
    UseData(world)
    local sources = Encyclopedia(world).Sources
    equal(sources:Get("dungeon", STOCKADE).displayID, nil, "none while no boss has a face")
    local data = Encyclopedia(world).Data
    -- (the display ID is an NPCS line's twentieth field)
    local sneed = { "643", "Sneed", "", "20", "20", "1", "", "", "", "", "", "", "", "", "1581", "", "", "", "", "7" }
    data.NPCS = data.NPCS:gsub("643\t[^\n]*", table.concat(sneed, "\t"))
    sources:Changed()
    equal(sources:Get("dungeon", DEADMINES).displayID, 7, "the last boss with a face")
end)

-- The legacy challenges' criteria (the fake client's achievements): an NPC killed.
local function Kill(npcID, completed)
    return { type = 0, asset = npcID, id = npcID, completed = completed }
end

test("a dungeon the character completed has its icon checked, in the list and on its page", function(world)
    UseData(world)
    world.achievements[62031] = { Kill(639, true), Kill(1696, false) }
    -- (the game holds each challenge twice: the further along counts)
    world.achievements[64016] = { Kill(639, false), Kill(1696, false) }
    Encyclopedia(world):GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local completion = Encyclopedia(world).DungeonCompletion
    expect(completion:IsCompleted(DEADMINES), "its last boss killed")
    expect(not completion:IsCompleted(STOCKADE), "not the other's")
    equal(completion:Get(MOLTEN_CORE), nil, "a raid has no challenge")
    expect(Row(world, DEADMINES).Known:IsShown(), "checked in the list")
    expect(not Row(world, STOCKADE).Known:IsShown(), "the other isn't")
    expect(not Row(world, MOLTEN_CORE).Known:IsShown(), "nor a raid")
    expect(Details(world).IconButton.Known:IsShown(), "and on its page's icon")
    -- (wherever its icon is drawn: search results, recently viewed)
    local frame = CreateFrame("Frame")
    world.ns.EntryRows:CreateFramedIcon(frame, 24)
    local record = Encyclopedia(world).Sources:Get("dungeon", DEADMINES)
    Encyclopedia(world).Describe:DrawFramedIcon(frame, "dungeon", record)
    expect(frame.Known:IsShown(), "and on any other icon of it")

    world.achievements[62031][2].completed = true
    world:Fire("CRITERIA_UPDATE")
    world:NextFrame()
    world:NextFrame()
    expect(Row(world, STOCKADE).Known:IsShown(), "checked once its boss is killed, the window open")
    Window(world):Pick({ kind = "dungeon", id = MOLTEN_CORE })
    expect(not Details(world).IconButton.Known:IsShown(), "a raid's page has no check")
end)

test("a dungeon of several wings counts them until all are completed", function(world)
    UseData(world)
    local L = world.L
    local encyclopedia = Encyclopedia(world)
    -- (a wing's boss that isn't one of ours: told by the dungeon it is filed under)
    encyclopedia.Data.NPCS = encyclopedia.Data.NPCS .. "\n" .. NPC(645, "Cookie", "", 20, 1581)
    encyclopedia.Sources:Changed()
    encyclopedia.DungeonCompletion:Reset()
    world.achievements[62032] = { Kill(639, true), Kill(645, false) }
    encyclopedia:GetCharacterStore().dungeons = { id = DEADMINES }
    ShowTab(world)
    local completion = encyclopedia.DungeonCompletion
    local done, total = completion:Get(DEADMINES)
    equal(done .. "/" .. total, "1/2", "one wing of two")
    expect(not Row(world, DEADMINES).Known:IsShown(), "not checked yet")
    equal(
        Row(world, DEADMINES).Note:GetText(),
        L["interface.encyclopedia.dungeonWings"]:format(1, 2),
        "its wings in the list"
    )
    expect(not Details(world).IconButton.Known:IsShown(), "nor on its page")

    world.achievements[62032][2].completed = true
    world:Fire("ACHIEVEMENT_EARNED", 62032)
    world:NextFrame()
    world:NextFrame()
    expect(Row(world, DEADMINES).Known:IsShown(), "checked once every wing is")
    equal(Row(world, DEADMINES).Note:GetText() or "", "", "its wings no longer counted")
end)

-- The encyclopedia's search of `text`, its results as kind and ID.
local function Found(world, text)
    local index = Encyclopedia(world).Index
    local results = index:Search(text)
    for _ = 1, 10 do
        if results then
            break
        end
        world:NextFrame()
        results = index:Search(text)
    end
    local found = {}
    for _, result in ipairs(results) do
        table.insert(found, result.kind .. result.id)
    end
    return table.concat(found, " ")
end

test("what players call a dungeon puts it first in the encyclopedia's search", function(world)
    UseData(world)
    local encyclopedia = Encyclopedia(world)
    -- (an NPC named after the dungeon: found by its name, before a dungeon's)
    encyclopedia.Data.NPCS = encyclopedia.Data.NPCS .. "\n" .. NPC(700, "Mortemines Thug", "", 18, 1581)
    encyclopedia.Sources:Changed()
    encyclopedia.Index:Build()
    for _ = 1, 10 do
        world:NextFrame()
    end
    expect(encyclopedia.Index:IsReady(), "built")
    equal(Found(world, "mortemines"):match("^%S+"), "dungeon36", "its French name's word, in every language")
    equal(Found(world, "morte"):match("^%S+"), "dungeon36", "its first letters")
    equal(Found(world, "mor"):match("^%S+"), "npc700", "too few letters: by name, as before")
    equal(Found(world, "Dead-mines"):match("^%S+"), "dungeon36", "hyphens and capitals count for nothing")
    equal(Found(world, "mc"), "dungeon409", "a short form, typed whole")
    -- (a search extending another only looks through what that one found)
    expect(not Found(world, "v"):find("dungeon36", 1, true), "nothing of the dungeon's name holds a v")
    equal(Found(world, "vc"), "dungeon36", "found by its short form all the same")
    equal(encyclopedia.Index:Search("vc")[1].score, world.ns.SEARCH_MATCH.keyword, "above every other match")
end)
