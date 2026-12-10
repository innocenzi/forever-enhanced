-- Encyclopedia: a journal window searching entries from every data source
-- (the client's items and spells, our database's NPCs, quests, objects and
-- what teaches spells), merged;
-- their details link to each other; the command palette finds them too.

local KEY = "CTRL-J"
local BINDING = "FOREVERENHANCED_ENCYCLOPEDIA"

local function Encyclopedia(world)
    return world.ns:GetFeature("interface", "encyclopedia")
end

local function Lines(lines)
    return table.concat(lines, "\n")
end

local ITEM_IDS = { 1251, 2041, 2042, 2589, 3090, 3637, 5191, 6087 }

-- The client's names, ranks and icons of our database's spells.
local SPELLS = {
    { id = 116, name = "Frostbolt", rank = "Rank 1", icon = 135846 },
    { id = 205, name = "Frostbolt", rank = "Rank 2", icon = 135846 },
    { id = 3275, name = "Linen Bandage", icon = 133685 },
    -- Its name on another skill line: another spell.
    { id = 6000, name = "Frostbolt", icon = 135846 },
}

-- A small database, in the generated format (database.lua): the Deadmines'
-- last quest, a mage trainer and two spells he teaches, a recipe. Maps are the
-- fake client's: 1 Elwynn Forest, 3 The Deadmines, 5 Westfall. The client has
-- none of its items in its cache (it names none, as in game); it names the
-- spells.
local function UseData(world)
    local data = Encyclopedia(world).Data
    data.ITEMS = Lines({
        -- Made by a recipe.
        "1251\tLinen Bandage\t1\t\t\t\t\t\t\t\t3275",
        "2041\tTunic of Westfall\t3\t\t\t\t\t\t\t40@5:4,108@5:12.5,12@1:30,9999:0.5",
        "2042\tStaff of Westfall\t3\t\t\t\t\t166",
        -- A world drop, needed by a quest and a recipe.
        "2589\tLinen Cloth\t1\t*\t\t\t\t\t\t\t\t\t3275:1\t155",
        -- A book teaching a spell.
        "3090\tTome of Frostbolt\t1\t\t\t\t\t\t\t\t\t116",
        "3637\tHead of VanCleef\t1\t639:100\t\t\t\t\t\t\t\t\t\t166",
        "5191\tCruel Barb\t3\t639:20\t1617:5",
        -- Fished, where unknown.
        "6087\tChausses of Westfall\t3\t\t\t\t\t\t\t?",
    })
    data.NPCS = Lines({
        -- A trainer: what he teaches, by the level it needs.
        "198\tKhelden Bremen\tMage Trainer\t30\t30\t0\t1\t1@43,65\t\t\t\t\t16\tA\t\t7\t\t\t\t\t116,205",
        "234\tGryan Stoutmantle\tThe People's Militia\t35\t35\t1\t5\t5@56.3,47.5\t166\t166\t\t\t2\tA\t\t7\t\t2440\t2440",
        "589\tDefias Pillager\t\t14\t15\t0\t5\t5@50.1,40.2;50.9,40.6;70,70\t\t\t\t\t0",
        "639\tEdwin VanCleef\tDefias Kingpin\t21\t21\t2\t5\t5@42.5,71.6\t\t\t3637:100,5191:20\t\t4\t\t1581\t7\t\t1200\t1300\t2029",
    })
    data.QUESTS = Lines({
        -- Teaching a spell too.
        "155\tThe Defias Brotherhood\t18\t14\tAH\tn234\tn234\tFind the Defias.\t\t\t\t166\t\t5\t\t\t\t116",
        "166\tThe Defias Brotherhood\t22\t14\tA\tn234\tn234\tKill Edwin VanCleef and bring his head\\nto Gryan Stoutmantle.\t3637\t\t155\t\t6087,2041,2042\t5\tdungeon",
        -- Filed under a category, where its starter is.
        "7621\tA Warning\t60\t60\tAH\tn234\tn234\t\t\t\t\t\t\t5\t\t\t262",
    })
    data.OBJECTS = Lines({
        "1617\tSilverleaf\t1\t1@40.1,50.2\t\t\t5191:5\t\t3\therbalism:70",
        -- The same crafting spot under two IDs, in Westfall and Elwynn Forest.
        "2001\tCooking Fire\t5\t5@30,30\t\t\t\t\t8\t\t4",
        "2002\tCooking Fire\t1\t1@80,80;20,20\t\t\t\t\t8\t\t4",
        "3001\tMailbox\t5\t5@50,50\t\t\t\t\t19",
        -- A poster giving a quest.
        "4001\tWanted Poster\t5\t5@60,60\t166",
    })
    data.FOCI = Lines({ "4\tCooking Fire\t2550" })
    data.SORTS = Lines({ "262\tPriest" })
    data.SPELLS = Lines({
        -- Frostbolt's first rank: a mage's, at level 4, from a trainer (100
        -- copper), a book and a quest.
        "116\t6\t128\t4\t\t100\t198\t3090\t155",
        -- Its second: this trainer asks more than the usual cost (most
        -- trainers', not all listed here).
        "205\t6\t128\t8\t\t200\t198:250",
        -- A recipe: what it makes (one) and needs.
        "3275\t129\t\t\t1\t\t\t\t\t1251\t2589:1",
        -- A water elemental's Frostbolt.
        "6000\t270",
    })
    data.SKILLS = Lines({ "6\tFrost", "129\tFirst Aid", "270\tPet - Water Elemental" })
    data.NAMES = nil
    -- The client's icons are file IDs; it names none of these items, not cached.
    for _, itemID in ipairs(ITEM_IDS) do
        world.itemIcons[itemID] = 130000 + itemID
        world.unloadedItems[itemID] = true
    end
    for _, spell in ipairs(SPELLS) do
        world.spellNames[spell.id] = spell.name
        world.spellSubtexts[spell.id] = spell.rank
        world.spellIcons[spell.id] = spell.icon
    end
    Encyclopedia(world).Sources:Changed()
end

local function Window(world)
    return Encyclopedia(world).Window
end

-- The Encyclopedia tab: its search box, its Filter by kind, its results.
local function SearchTab(world)
    return Encyclopedia(world).SearchTab
end

-- The Encyclopedia tab's search box.
local function SearchBox(world)
    return SearchTab(world).SearchBox
end

-- Opens the window on the Encyclopedia tab and lets the index build (the tab
-- builds it as it shows). `Use`: its data, UseData's by default.
local function Open(world, Use)
    (Use or UseData)(world)
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
    for _ = 1, 20 do
        world:NextFrame()
    end
    expect(Encyclopedia(world).Index:IsReady(), "index built")
end

local function Search(world, text)
    SearchBox(world).text = text
    SearchBox(world):RunScript("OnTextChanged", true)
    world:NextFrame()
    local keys = {}
    for _, entry in ipairs((SearchTab(world):GetResults())) do
        if not entry.label then
            table.insert(keys, entry.kind .. ":" .. entry.id)
        end
    end
    return table.concat(keys, " ")
end

local function Details(world)
    return Encyclopedia(world).Details
end

local function LinkNames(world)
    local names = {}
    for _, row in ipairs(Details(world):GetLinkRows()) do
        table.insert(names, row.Name:GetText())
    end
    return table.concat(names, ", ")
end

-- The chain's rows by part: "before: A, B; after: C; leadsTo: D", a quest
-- of which one is enough followed by "~".
local function ChainNames(world)
    local parts, names = {}, {}
    for _, row in ipairs(Details(world):GetChainRows()) do
        if not names[row.chainPart] then
            names[row.chainPart] = {}
            table.insert(parts, row.chainPart)
        end
        local choice = row.Note:GetText() == world.L["interface.encyclopedia.chain.choice"]
        table.insert(names[row.chainPart], row.Name:GetText() .. (choice and "~" or ""))
    end
    for index, part in ipairs(parts) do
        parts[index] = part .. ": " .. table.concat(names[part], ", ")
    end
    return table.concat(parts, "; ")
end

local function ClickLink(world, name)
    for _, row in ipairs(Details(world):GetLinkRows()) do
        if row.Name:GetText() == name then
            row:RunScript("OnClick", "LeftButton")
            return
        end
    end
    error("no link " .. name)
end

-- Sources ---------------------------------------------------------------------

test("merges every source's record, the lowest priority first, links joined", function(world)
    local encyclopedia = Encyclopedia(world)
    local sources = encyclopedia.Sources
    sources:Register({
        id = "testLow",
        priority = 1,
        kinds = { npc = true },
        Get = function(_, kind, id)
            return id == 7 and { name = "First", links = { drops = { { kind = "item", id = 1 } } } } or nil
        end,
    })
    sources:Register({
        id = "testHigh",
        priority = 99,
        kinds = { npc = true },
        Get = function(_, kind, id)
            return id == 7
                    and {
                        name = "Second",
                        minLevel = 12,
                        links = { drops = { { kind = "item", id = 1 }, { kind = "item", id = 2 } } },
                    }
                or nil
        end,
    })
    local record = sources:Get("npc", 7)
    equal(record.name, "First", "the first source's name")
    equal(record.minLevel, 12, "a field only the second has")
    equal(#record.links.drops, 2, "links joined, each once")
    equal(record.links.drops[2].id, 2, "in the order found")
    equal(sources:Get("npc", 8), nil, "unknown")
    expect(not sources:Get("quest", 7) or sources:Get("quest", 7).name ~= "First", "only kinds the source knows")
end)

test("our database reads NPCs, quests, objects and item relations", function(world)
    UseData(world)
    local sources = Encyclopedia(world).Sources
    local npc = sources:Get("npc", 639)
    equal(npc.name, "Edwin VanCleef", "name")
    equal(npc.subName, "Defias Kingpin", "subname")
    equal(npc.minLevel, 21, "level")
    equal(npc.rank, 2, "rank")
    equal(npc.spawns[1].mapID, 5, "spawn map")
    equal(npc.spawns[1].points[1][1], 42.5, "spawn x")
    equal(#npc.links.drops, 2, "drops")

    local quest = sources:Get("quest", 166)
    equal(quest.objectives, "Kill Edwin VanCleef and bring his head\nto Gryan Stoutmantle.", "objectives, lines kept")
    equal(quest.links.startedBy[1].kind, "npc", "started by an NPC")
    equal(quest.links.startedBy[1].id, 234, "Gryan")
    equal(#quest.links.rewards, 3, "rewards")
    equal(quest.links.previous, nil, "no quest needed")
    equal(quest.links.previousAny[1].id, 155, "one of these first")
    equal(sources:Get("quest", 155).links["next"][1].id, 166, "next")
    expect(quest.tags.dungeon, "a dungeon quest")

    local item = sources:Get("item", 5191)
    equal(item.name, "Cruel Barb", "named by our database, the client not having it cached")
    equal(item.quality, 3, "its quality")
    equal(item.icon, 135191, "drawn by the client")
    equal(item.links.droppedBy[1].id, 639, "dropped by VanCleef")
    equal(item.links.droppedBy[1].chance, 20, "20% of the time")
    equal(item.links.containedIn[1].kind, "object", "contained in an object")
    equal(item.links.containedIn[1].chance, 5, "5% of the time")

    local linen = sources:Get("item", 2589)
    expect(linen.worldDrop, "a world drop")
    equal(linen.links.droppedBy, nil, "without its droppers")

    equal(npc.creatureType, 7, "a humanoid")
    equal(npc.maxHealth, 1300, "health")
    equal(npc.displayID, 2029, "his model")
    equal(npc.links.drops[2].chance, 20, "drop chances")
    local object = sources:Get("object", 1617)
    equal(object.name, "Silverleaf", "objects")
    equal(object.skill.skill, "herbalism", "an herb")
    equal(object.skill.rank, 70, "at 70")
    equal(sources:Get("npc", 1), nil, "an NPC it doesn't have")
end)

-- A QUESTS line from its fields by number (database.lua), the others empty.
local function QuestLine(fields)
    local line = {}
    for index = 1, 27 do
        line[index] = fields[index] or ""
    end
    return table.concat(line, "\t")
end

-- Adds to UseData's fixtures quests asking more of the character than a
-- level: an elite and repeatable one for humans and Skyborne needing
-- Blacksmithing and reputations (at least Friendly with Stormwind, less than
-- Friendly with the Thorium Brotherhood), and one needing Skinning, less than
-- Hostile with Booty Bay, and a reputation with a faction the client doesn't
-- know.
local function AddRequirements(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = Lines({
        data.QUESTS,
        QuestLine({
            "8001",
            "Hot Coal",
            "30",
            "25",
            "A",
            "n234",
            "n234",
            [14] = "5",
            [15] = "elite,repeatable",
            [21] = "4294967297",
            [22] = "155,166",
            [23] = "166",
            [24] = "164:225",
            [25] = "72:3000",
            [26] = "59:2999",
            [27] = "40",
        }),
        QuestLine({
            "8002",
            "Hot Hide",
            "40",
            "30",
            "AH",
            "n234",
            "n234",
            [24] = "393:1",
            [25] = "999:0",
            [26] = "21:-6000",
        }),
    })
    data.SKILLS = Lines({ data.SKILLS, "164\tBlacksmithing", "393\tSkinning" })
    world.factions[72] = { name = "Stormwind" }
    world.factions[59] = { name = "Thorium Brotherhood" }
    world.factions[21] = { name = "Booty Bay" }
    Encyclopedia(world).Sources:Changed()
end

test("our database reads what a quest asks of the character, and whether it is elite or repeatable", function(world)
    UseData(world)
    AddRequirements(world)
    local sources = Encyclopedia(world).Sources
    local coal = sources:Get("quest", 8001)
    equal(coal.races, 4294967297, "humans and the Alliance's Skyborne, past 2^32")
    equal(coal.links.exclusive[1].id .. "," .. coal.links.exclusive[2].id, "155,166", "the quests it excludes")
    equal(coal.breadcrumbFor, 166, "the quest it leads to")
    equal(coal.skill.line .. ":" .. coal.skill.rank, "164:225", "Blacksmithing 225")
    equal(coal.minRep.faction .. ":" .. coal.minRep.points, "72:3000", "Friendly with Stormwind")
    equal(coal.maxRep.faction .. ":" .. coal.maxRep.points, "59:2999", "below Friendly with the Thorium Brotherhood")
    equal(coal.maxLevel, 40, "up to level 40")
    equal(Encyclopedia(world).Describe:GetLevel(coal), "25", "the level it requires, not a range up to that maximum")
    equal(Encyclopedia(world).Describe:GetQuestLevel(coal), "30", "the level it is meant for")
    expect(coal.tags.elite and coal.tags.repeatable, "elite and repeatable")
    equal(sources:Get("quest", 8002).maxRep.points, -6000, "negative points")

    local plain = sources:Get("quest", 166)
    expect(not plain.races and not plain.links.exclusive and not plain.breadcrumbFor, "none of them")
    expect(not plain.skill and not plain.minRep and not plain.maxRep and not plain.maxLevel, "none of them")
    expect(not plain.tags.elite and not plain.tags.repeatable, "neither tag")
end)

test("French clients read our database's French names", function(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.NAMES = Lines({
        "i5191\tBarbelée cruelle",
        -- No French title: the English one.
        "n234\tGryan Fortmanteau\t",
        "n639\tEdwin VanCleef\tCaïd défias",
        "q166\tLa Confrérie défias\tTuez VanCleef.",
        "s262\tPrêtre",
    })
    local encyclopedia = Encyclopedia(world)
    encyclopedia.Sources:ClearCache()
    local sources = encyclopedia.Sources
    local function Check(when)
        equal(sources:Get("item", 5191).name, "Barbelée cruelle", "French item name " .. when)
        equal(sources:Get("npc", 639).subName, "Caïd défias", "French subname " .. when)
        equal(sources:Get("npc", 234).subName, "The People's Militia", "English subname without a French one " .. when)
        equal(sources:Get("quest", 166).name, "La Confrérie défias", "French name " .. when)
        equal(sources:Get("quest", 166).objectives, "Tuez VanCleef.", "French objectives " .. when)
        equal(sources:Get("quest", 155).name, "The Defias Brotherhood", "English without a translation " .. when)
        equal(sources:Get("quest", 7621).category, "Prêtre", "French category " .. when)
    end
    Check("before the index")

    -- The index reads the French texts once, then records read them from there.
    encyclopedia.Index:Build()
    for _ = 1, 10 do
        world:NextFrame()
    end
    expect(encyclopedia.Index:IsReady(), "built")
    sources:ClearCache()
    Check("after it")
    equal(#encyclopedia.Index:Search("barbelee"), 1, "found by its French name")
    equal(encyclopedia.Index:Search("militia", "npc")[1].id, 234, "and by the English title it keeps")
end)

test("the database loads with its addon the first time the encyclopedia needs it, not at login", function(world)
    expect(not C_AddOns.IsAddOnLoaded("ForeverEnhancedEncyclopedia"), "not at login")
    equal(Encyclopedia(world).Data.NPCS, nil, "no data yet")
    local vanCleef = Encyclopedia(world).Sources:Get("npc", 639)
    expect(C_AddOns.IsAddOnLoaded("ForeverEnhancedEncyclopedia"), "loaded once an entry is asked for")
    equal(vanCleef and vanCleef.name, "Edwin VanCleef", "named by it")
end)

test("its data addon turned off, it's turned back on as the encyclopedia is used", function(world)
    world.disabledAddOns.ForeverEnhancedEncyclopedia = true
    local vanCleef = Encyclopedia(world).Sources:Get("npc", 639)
    expect(not world.disabledAddOns.ForeverEnhancedEncyclopedia, "turned on")
    expect(C_AddOns.IsAddOnLoaded("ForeverEnhancedEncyclopedia"), "loaded")
    equal(vanCleef and vanCleef.name, "Edwin VanCleef", "named by it")
end)

test("its data addon missing, the window says to reinstall", function(world)
    world.addOnLoaders.ForeverEnhancedEncyclopedia = nil
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
    expect(Window(world):IsShown(), "open")
    world:Type("staff")
    world:NextFrame()
    equal(SearchTab(world):GetListStatus(), world.L["interface.encyclopedia.noData"], "says why nothing is found")
end)

test("the generated database holds the Deadmines' last quest, in the client's language", function(world)
    local sources = Encyclopedia(world).Sources
    local vanCleef = assert(sources:Get("npc", 639), "Edwin VanCleef")
    equal(vanCleef.name, "Edwin VanCleef", "named")
    -- French names hold no-break spaces, as QuestieDB's.
    local subName = vanCleef.subName:gsub("\194\160", " ")
    equal(subName, TEST_LOCALE == "frFR" and "Caïd défias" or "Defias Kingpin", "his title")
    equal(vanCleef.spawns[1].mapID, 1436, "the Deadmines' entrance, in Westfall")
    equal(vanCleef.dungeon, 1581, "inside the Deadmines")
    local quest = assert(sources:Get("quest", 166), "The Defias Brotherhood")
    equal(quest.name, TEST_LOCALE == "frFR" and "La Confrérie défias" or "The Defias Brotherhood", "named")
    equal(quest.links.startedBy[1].id, 234, "started by Gryan Stoutmantle")
    equal(quest.links.previousAny[1].id, 155, "after the previous one")
    equal(#quest.links.rewards, 3, "three rewards")
    local barb = Encyclopedia(world).Database:Get("item", 5191)
    equal(
        barb.name,
        TEST_LOCALE == "frFR" and "Lame de cruauté" or "Cruel Barb",
        "named by our database, in French too"
    )
    expect(barb.name and barb.quality == 3, "a rare, named in every language")
    equal(barb.links.droppedBy[1].id, 639, "Cruel Barb drops from VanCleef")
    expect(barb.links.droppedBy[1].chance, "with its chance")
    expect(vanCleef.creatureType == 7 and vanCleef.displayID, "a humanoid with a model")
    local warning = assert(sources:Get("quest", 7621), "A Warning")
    equal(warning.zone, 1423, "where Eris Havenfire is: the Eastern Plaguelands")
    equal(warning.category, TEST_LOCALE == "frFR" and "Prêtre" or "Priest", "a priest quest")
end)

test("the generated database says where items drop and are fished, and which objects matter", function(world)
    local sources = Encyclopedia(world).Sources
    expect(sources:Get("item", 7909).worldDrop, "Aquamarine is a world drop")
    local fished = sources:Get("item", 6291).fishedIn
    expect(fished and #fished > 10 and fished[1].mapID, "Raw Brilliant Smallfish is fished in many zones")
    -- Forever's own recipe: where it's fished from Wowhead's Forever counts (CMaNGOS has none).
    local recipe = sources:Get("item", 288206)
    expect(recipe.fished and recipe.fishedIn and #recipe.fishedIn >= 4, "Forever's own recipe is fished in zones")
    -- A coin QuestieDB saw fished, Wowhead lists nowhere: fished, where unknown.
    local coin = sources:Get("item", 286264)
    expect(coin.fished and not coin.fishedIn, "a coin fished, where unknown")
    equal(sources:Get("object", 58606), nil, "decorations left out")
    equal(sources:Get("object", 187370), nil, "objects with no place and no quest or loot left out")
    local fire = assert(sources:Get("object", 1915), "a cooking fire")
    expect(fire.focusName and fire.focusProfessions, "a crafting spot, with its professions")
    expect(tContains(fire.focusProfessions, 2550), "used by Cooking")
end)

test("the generated database's index is built, then searched, over many frames", function(world)
    local index = Encyclopedia(world).Index
    index:Build()
    local frames = 0
    while not index:IsReady() and frames < 500 do
        world:NextFrame()
        frames = frames + 1
    end
    expect(index:IsReady(), "built in " .. frames .. " frames")
    expect(frames > 20, "over many frames")
    -- A search through the whole index goes on over frames too.
    local function SearchOverFrames(text, kind)
        local found = index:Search(text, kind)
        local searchFrames = 0
        while not found and searchFrames < 500 do
            world:NextFrame()
            searchFrames = searchFrames + 1
            found = index:Search(text, kind)
        end
        expect(searchFrames > 0, "over frames: " .. text)
        return found
    end
    local found = SearchOverFrames("edwin vancleef")
    equal(found[1] and found[1].kind .. ":" .. found[1].id, "npc:639", "found by name")
    local byTitle = SearchOverFrames(TEST_LOCALE == "frFR" and "caid defias" or "defias kingpin", "npc")
    equal(byTitle[1] and byTitle[1].id, 639, "and by his title, typed with plain spaces")
    equal(index:Search("edwin vancleef")[1].id, 639, "kept: found again at once")
end)

test("the generated database's quests say what they ask of the character, elite and repeatable ones", function(world)
    local sources = Encyclopedia(world).Sources
    expect(sources:Get("quest", 176).tags.elite, 'WANTED: "Hogger" is elite')
    expect(sources:Get("quest", 117).tags.repeatable, "Thunderbrew is repeatable")
    -- (bits raceID - 1: the night elves' 3, the High Order Skyborne's 32, as the server says)
    equal(sources:Get("quest", 26).races, 2 ^ 3 + 2 ^ 32, "A Lesson to Learn, the night elves' and Skyborne's")
    local kabobs = sources:Get("quest", 90).skill
    equal(kabobs and kabobs.line .. ":" .. kabobs.rank, "185:50", "Seasoned Wolf Kabobs needs Cooking 50")
    local scallywag = sources:Get("quest", 1036)
    equal(scallywag.minRep.faction .. ":" .. scallywag.minRep.points, "87:3000", "Friendly with the Bloodsail")
    equal(scallywag.maxRep.faction .. ":" .. scallywag.maxRep.points, "21:-6000", "and Hated by Booty Bay")
    equal(scallywag.breadcrumbFor, 4621, "a breadcrumb")
    local warsong = sources:Get("quest", 8368)
    equal(warsong.maxLevel, 19, "Warsong Gulch's first quest, up to level 19")
    equal(#warsong.links.exclusive, 5, "excluding its other brackets'")
    local orb = sources:Get("quest", 4964).links.exclusive
    expect(
        orb and #orb == 1 and orb[1].id == 4963,
        "the other quest of its choice excludes it, the negated one doesn't"
    )
end)

-- Search ----------------------------------------------------------------------

test("builds the index over frames, and finds entries by name and NPCs by subname", function(world)
    UseData(world)
    local index = Encyclopedia(world).Index
    expect(not index:IsReady(), "nothing built at login")
    index:Build()
    expect(index:IsBuilding(), "building")
    for _ = 1, 10 do
        world:NextFrame()
    end
    expect(index:IsReady(), "built")
    local results, total = index:Search("westfall")
    equal(total, 3, "three items")
    equal(results[1].kind, "item", "items")
    local found = index:Search("kingpin")
    equal(found[1] and found[1].id, 639, "VanCleef by his subname")
    local brotherhood = index:Search("defias")
    equal(brotherhood[1].kind, "npc", "NPCs before quests")
    equal(brotherhood[1].id, 589, "the Pillager, by name")
    local narrowed = index:Search("defias b")
    equal(#narrowed, 2, "the two quests: words in any order, narrowed")
    equal(#index:Search("défias pillager"), 1, "accents folded")
    equal(#index:Search("defias", "quest"), 2, "a kind only")
end)

test("items are found by our database's names, and named by the client once it has them", function(world)
    UseData(world)
    local index = Encyclopedia(world).Index
    index:Build()
    for _ = 1, 10 do
        world:NextFrame()
    end
    equal(#index:Search("linen cloth"), 1, "found though the client hasn't it cached")
    local sources = Encyclopedia(world).Sources
    equal(sources:Get("item", 2589).name, "Linen Cloth", "our name meanwhile")
    -- Cached, in the client's language (a German client's, which our database hasn't).
    world.unloadedItems[2589] = nil
    world.itemNames[2589] = "Leinenstoff"
    world.quality[2589] = 1
    sources:Forget("item", 2589)
    equal(sources:Get("item", 2589).name, "Leinenstoff", "the client's name")
end)

test("same-name objects are one entry, found in each place, a service saying what it is", function(world)
    UseData(world)
    local index = Encyclopedia(world).Index
    index:Build()
    for _ = 1, 10 do
        world:NextFrame()
    end
    local found = index:Search("cooking fire")
    equal(#found, 1, "one entry for both")
    equal(table.concat(found[1].ids, ","), "2001,2002", "with both IDs")

    local record = Encyclopedia(world).Sources:GetGroup("object", found[1].ids)
    equal(#record.spawns, 2, "every place's spawns")
    equal(#record.places, 2, "two places")
    equal(
        Encyclopedia(world).Describe:GetPlace(record),
        world.L["interface.encyclopedia.places"]:format(2),
        "described by how many places"
    )

    Encyclopedia(world):Open("object", found[1].id, found[1].ids)
    local text = Details(world):GetText()
    expect(text:find("Cooking Fire", 1, true), "says what it is: " .. text)
    expect(text:find("Westfall", 1, true) and text:find("Elwynn Forest", 1, true), "lists both maps: " .. text)
    expect(text:find(world.L["interface.encyclopedia.placesTitle"], 1, true), "in its places")

    Encyclopedia(world):Open("object", 3001)
    expect(
        Details(world):GetText():find(world.L["interface.encyclopedia.services.mailbox"], 1, true),
        "a mailbox says so"
    )
    equal(#index:Search("silverleaf"), 1, "objects with loot stay apart")
end)

test("same-name NPCs in two dungeons: each place's row names its own dungeon", function(world)
    UseData(world)
    local encyclopedia = Encyclopedia(world)
    -- Two dungeons whose entrances are both in Westfall.
    encyclopedia.Data.NPCS = encyclopedia.Data.NPCS
        .. "\n"
        .. Lines({
            "4001\tScarlet Monk\t\t30\t30\t0\t5\t5@10,10\t\t\t\t\t0\t\t796",
            "4002\tScarlet Monk\t\t32\t32\t0\t5\t5@60,60;61,61\t\t\t\t\t0\t\t797",
        })
    encyclopedia.Sources:Changed()
    world.areaNames[796] = "Scarlet Monastery"
    world.areaNames[797] = "Scarlet Halls"
    encyclopedia:Open("npc", 4001, { 4001, 4002 })
    local rows = {}
    for _, row in ipairs(encyclopedia.Places:GetRows()) do
        table.insert(rows, row.Name:GetText() .. ": " .. row.Value:GetText())
    end
    local entrance = world.L["interface.encyclopedia.entrance"]:format("Westfall")
    equal(
        table.concat(rows, ", "),
        "Scarlet Halls: " .. entrance .. ", Scarlet Monastery: " .. entrance,
        "a row per dungeon, the one with more spots first"
    )
end)

test("objects are drawn by what they are", function(world)
    Open(world)
    local function IconOf(text)
        Search(world, text)
        return SearchTab(world):GetRows()[1].Icon.texture
    end
    expect(IconOf("silverleaf"):find("Trade_Herbalism", 1, true), "an herb")
    expect(IconOf("mailbox"):find("INV_Letter", 1, true), "a mailbox")
    expect(not IconOf("cooking fire"):find("INV_Box", 1, true), "a crafting spot is no chest")
end)

-- Window ----------------------------------------------------------------------

test("its key opens the journal on the Encyclopedia tab, a UI panel, and searches as one types", function(world)
    Open(world)
    expect(Window(world):IsShown(), "open")
    expect(Window(world):IsTabShown("search"), "on the Encyclopedia tab")
    expect(SearchBox(world):HasFocus(), "ready to search")
    local panel = world.env.UIPanelWindows.ForeverEnhancedEncyclopediaFrame
    equal(panel.area, "left", "a UI panel")
    equal(panel.width, ForeverEnhancedEncyclopediaFrame:GetWidth() + world.SIDE_TAB_WIDTH, "its side tabs counted")
    equal(#SearchTab(world):GetRows(), 0, "nothing listed before a search")
    equal(SearchTab(world):GetListStatus(), world.L["interface.encyclopedia.typeToSearch"], "asks for a name")
    equal(Search(world, "staff"), "item:2042", "found")
    equal(Search(world, "zzz"), "", "nothing")
    equal(SearchTab(world):GetListStatus(), world.L["interface.encyclopedia.noResults"], "says so")
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "closed by its key")
end)

test("reopened by its key, the window keeps its search, the key's character not typed", function(world)
    Open(world)
    equal(Search(world, "staff"), "item:2042", "found")
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "closed")
    world:KeyDown(KEY)
    expect(Window(world):IsShown(), "open again")
    -- The key's character, typed into the search box on the frame it opened.
    local box = SearchBox(world)
    box.text = "staffj"
    box:RunScript("OnTextChanged", true)
    equal(box:GetText(), "staff", "its search kept")
    world:NextFrame()
    world:KeyUp(KEY)
    equal(SearchTab(world):GetRows()[1].entry.id, 2042, "and its results")
end)

test("shown, its key puts the keyboard back in the search box, and from the box closes the window", function(world)
    Open(world)
    equal(Search(world, "staff"), "item:2042", "found")
    SearchBox(world):ClearFocus()
    world:PressKey(KEY)
    expect(Window(world):IsShown(), "still open")
    expect(SearchBox(world):HasFocus(), "the keyboard in its search box")
    equal(SearchBox(world):GetText(), "staff", "its search kept")
    world:NextFrame()
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "closed from the box")
end)

test("the palette opens it too", function(world)
    UseData(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type(world.L["interface.encyclopedia.commands.open"])
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsShown(), "open")
    expect(SearchBox(world):HasFocus(), "ready to search")
end)

test("an item's own lines are laid out, where it comes from listed, a link leads on, Back returns", function(world)
    Open(world)
    world.itemTooltipLines[5191] = {
        { type = Enum.TooltipDataLineType.ItemName, leftText = "Cruel Barb" },
        { type = Enum.TooltipDataLineType.ItemBinding, leftText = "Binds when picked up" },
        { type = Enum.TooltipDataLineType.None, leftText = "Unique" },
        { type = Enum.TooltipDataLineType.EquipSlot, leftText = "One-Hand", rightText = "Sword" },
        { type = Enum.TooltipDataLineType.None, leftText = "30 - 57 Damage", rightText = "Speed 2.80" },
        { type = Enum.TooltipDataLineType.ItemSpellTriggerOnEquip, leftText = "Equip: +12 Attack Power." },
        { type = Enum.TooltipDataLineType.SellPrice, price = 2964 },
    }
    world.unloadedItems[5191] = nil
    world.itemNames[5191] = "Cruel Barb"
    Search(world, "cruel")
    SearchTab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 5191, "shown")
    local text = Details(world):GetText()
    for _, line in ipairs({
        world.L["interface.encyclopedia.facts.binds"],
        world.L["interface.encyclopedia.binds.pickup"],
        world.L["interface.encyclopedia.facts.limit"],
        "One-Hand",
        "Sword",
        "Speed 2.80",
        "Equip: +12 Attack Power.",
        "2964c",
    }) do
        expect(text:find(line, 1, true), line .. " in:\n" .. text)
    end
    expect(not text:find("Binds when picked up", 1, true), "how it binds, said once, as a fact")
    equal(LinkNames(world), "Edwin VanCleef, Silverleaf", "dropped by, contained in")
    local links = Details(world):GetLinkRows()
    equal(links[1].Icon.portraitDisplayID, 2029, "VanCleef's own portrait")
    equal(links[1].Icon.texture, nil, "not an icon")
    equal(#links[1].Icon.masks, 1, "round")
    expect(not Details(world).BackButton:IsShown(), "nothing to go back to")

    ClickLink(world, "Edwin VanCleef")
    equal(Details(world):GetShown().id, 639, "VanCleef")
    expect(Details(world).BackButton:IsShown(), "Back, above him")
    equal(Details(world).BackButton.Text:GetText(), "Cruel Barb", "naming where it returns")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 5191, "back on the item")
    expect(not Details(world).BackButton:IsShown(), "nothing more to go back to")
end)

test("an NPC's page says what it is, its health, its drops and where it is, beside its model", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    equal(LinkNames(world), "Head of VanCleef, Cruel Barb", "his drops, the most likely first")
    local text = Details(world):GetText()
    for _, key in ipairs({ "creatureType.7", "reaction.hostile", "roles.vendor", "facts.health" }) do
        expect(text:find(world.L["interface.encyclopedia." .. key], 1, true), key .. " in:\n" .. text)
    end
    expect(text:find("1,200 - 1,300", 1, true), "his health")
    equal(Details(world):GetLinkRows()[2].Value:GetText(), world.L["interface.encyclopedia.chance"]:format("20"), "20%")
    equal(Details(world).Model.actor.displayID, 2029, "his model")
    world.areaNames[1581] = "The Deadmines"
    equal(
        Encyclopedia(world).Describe:GetPlace(Details(world):GetShown()),
        "The Deadmines",
        "in his dungeon, not at its entrance"
    )
end)

test("an NPC without a display ID is listed with a neutral icon, its level on the right", function(world)
    Open(world)
    Search(world, "defias")
    local pillager = SearchTab(world):GetRows()[1]
    equal(pillager.Icon.portraitDisplayID, nil, "the Pillager has no display ID")
    expect(pillager.Icon.texture:find("QuestionMark", 1, true), "a neutral icon, not someone's face")
    equal(pillager.Value:GetText(), "14-15", "his level on the right")
end)

test("an item's auction price is among its facts while auction prices are on", function(world)
    Open(world)
    world.unloadedItems[5191] = nil
    local label = world.L["interface.encyclopedia.facts.auctionPrice"]
    Encyclopedia(world):Open("item", 5191)
    expect(not Details(world):GetText():find(label, 1, true), "never seen: no auction price")

    world.ns:GetFeature("inventory", "auction").Store:SetPrices({ [5191] = 4321 })
    Encyclopedia(world):Open("item", 5191)
    local text = Details(world):GetText()
    expect(text:find(label, 1, true), "its auction price in:\n" .. text)
    expect(text:find("4321c", 1, true), "the lowest seen, per item")

    world:Setting("inventory.auction.enabled"):SetValue(false)
    Encyclopedia(world):Open("item", 5191)
    expect(not Details(world):GetText():find(label, 1, true), "auction prices off: none")
end)

test("an item whose data hasn't loaded says so, and is laid out once it has", function(world)
    Open(world)
    world.itemTooltipLines[2042] = {
        { type = Enum.TooltipDataLineType.ItemBinding, leftText = "Binds when picked up" },
    }
    Encyclopedia(world):Open("item", 2042)
    expect(Details(world):GetText():find(world.L["interface.encyclopedia.loading"], 1, true), "loading")
    equal(world.itemDataRequests[#world.itemDataRequests], 2042, "its data asked for")
    world:LoadItem(2042)
    expect(Details(world):GetText():find(world.L["interface.encyclopedia.binds.pickup"], 1, true), "laid out")
end)

test("an item's client name and quality reach its details and its result row once its data loads", function(world)
    Open(world)
    equal(Search(world, "staff"), "item:2042", "found by our name")
    local row = SearchTab(world):GetRows()[1]
    row:RunScript("OnClick", "LeftButton")
    equal(row.Name:GetText(), "Staff of Westfall", "our name meanwhile")
    -- A German client's name, which our database hasn't.
    world.itemNames[2042] = "Stab von Westfall"
    world.quality[2042] = 4
    world:LoadItem(2042)
    local shown = Details(world):GetShown()
    equal(shown.name, "Stab von Westfall", "merged again with the client's name")
    equal(shown.quality, 4, "and its quality")
    local text = Details(world):GetText()
    expect(text:find("Stab von Westfall", 1, true), "drawn:\n" .. text)
    expect(not text:find(world.L["interface.encyclopedia.loading"], 1, true), "no longer loading")
    equal(row.Name:GetText(), "Stab von Westfall", "its row too")
    equal(row.Name.textColor.r, (C_Item.GetItemQualityColor(4)), "in its quality's color")
end)

test("an item the server doesn't know is asked for once, and drawn without its lines", function(world)
    Open(world)
    Encyclopedia(world):Open("item", 2589)
    local requests = #world.itemDataRequests
    world:FailItemLoad(2589)
    local text = Details(world):GetText()
    expect(not text:find(world.L["interface.encyclopedia.loading"], 1, true), "not loading forever:\n" .. text)
    expect(text:find(world.L["interface.encyclopedia.worldDrop"], 1, true), "what we know of it:\n" .. text)
    Encyclopedia(world):Open("npc", 639)
    Encyclopedia(world):Open("item", 2589)
    equal(#world.itemDataRequests, requests, "not asked for again")
    expect(not Details(world):GetText():find(world.L["interface.encyclopedia.loading"], 1, true), "nor said loading")
end)

test("a quest shows its objectives, who starts it, what it needs and its rewards as item buttons", function(world)
    Open(world)
    Encyclopedia(world):Open("quest", 166)
    equal(LinkNames(world), "Gryan Stoutmantle, Gryan Stoutmantle, Head of VanCleef", "started by, ended by, requires")
    equal(ChainNames(world), "before: The Defias Brotherhood", "its chain")
    local icon = Details(world).IconButton
    expect(icon.Mark:IsShown() and not icon.Border:IsShown(), "its mark, unframed")
    equal(icon.Icon.texture, nil, "no icon stretched under it")
    local text = Details(world):GetText()
    for _, line in ipairs({
        "Kill Edwin VanCleef",
        "Chausses of Westfall",
        "Staff of Westfall",
        world.L["interface.encyclopedia.tags.dungeon"],
        world.L["interface.encyclopedia.objectives"],
    }) do
        expect(text:find(line, 1, true), line .. " in:\n" .. text)
    end

    -- A quest for both factions, without a zone the client names: lines left out, no error.
    Details(world):GetChainRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 155, "the previous quest")
end)

test("a quest says how many of each item it needs, when known", function(world)
    Open(world, function()
        UseData(world)
        local data = Encyclopedia(world).Data
        -- Five cloths, and a head our data has no count for.
        data.QUESTS = Lines({ data.QUESTS, "8249\tCloth Needed\t60\t50\tAH\tn234\tn234\t\t2589:5,3637" })
        Encyclopedia(world).Sources:Changed()
    end)
    local requires = Encyclopedia(world).Sources:Get("quest", 8249).links.requires
    equal(requires[1].id, 2589, "the cloth")
    equal(requires[1].count, 5, "five of them")
    equal(requires[2].id, 3637, "the head")
    equal(requires[2].count, nil, "how many unknown")

    Encyclopedia(world):Open("quest", 8249)
    local values = {}
    for _, row in ipairs(Details(world):GetLinkRows()) do
        values[row.Name:GetText()] = row.Value:GetText()
    end
    equal(values["Linen Cloth"], world.L["interface.encyclopedia.count"]:format(5), "the amount on its row")
    equal(values["Head of VanCleef"], "", "none where unknown")
end)

test("a place's row pins every spawn and opens the map there, never in combat", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 234)
    local button = Encyclopedia(world).Places:GetRows()[1]
    expect(button and button:IsShown(), "a spawn to show")
    world:ClickFrame(button)
    local call = world.openWorldMapCalls[#world.openWorldMapCalls]
    equal(call and call.mapID, 5, "map opened there")
    expect(call.hardware, "from the click")
    equal(Encyclopedia(world).Places:GetPinned().id, 234, "his spawns pinned")
    local pins = 0
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedEncyclopediaPinTemplate" then
            pins = pins + 1
        end
    end
    equal(pins, 1, "a pin on his spawn")

    local calls = #world.openWorldMapCalls
    world:EnterCombat()
    world:ClickFrame(button)
    equal(#world.openWorldMapCalls, calls, "no map in combat")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "says so")
end)

test("a quest filed under a category shows it as its type, and where its starter is", function(world)
    Open(world)
    Search(world, "warning")
    equal(SearchTab(world):GetRows()[1].Subtitle:GetText(), "Westfall", "its starter's zone")
    Encyclopedia(world):Open("quest", 7621)
    local text = Details(world):GetText()
    for _, line in ipairs({ world.L["interface.encyclopedia.facts.questType"], "Priest", "Westfall" }) do
        expect(text:find(line, 1, true), line .. " in:\n" .. text)
    end
end)

-- Whether the page shows the fact `label` with `value` (its lines included).
local function HasFact(world, label, value)
    return Details(world):GetText():find(label .. "\n" .. value, 1, true) ~= nil
end

test("a quest's type says elite and repeatable, and what it requires: a profession, reputations", function(world)
    Open(world)
    AddRequirements(world)
    local L = world.L
    Encyclopedia(world):Open("quest", 8001)
    local tags = L["interface.encyclopedia.tags.elite"] .. ", " .. L["interface.encyclopedia.tags.repeatable"]
    expect(HasFact(world, L["interface.encyclopedia.facts.questType"], tags), "elite, repeatable")
    local requires = Lines({
        L["interface.encyclopedia.skillRank"]:format("Blacksmithing", 225),
        L["interface.encyclopedia.requirement.reputation"]:format("Stormwind", FACTION_STANDING_LABEL5),
        -- Less than Friendly: Neutral at most.
        L["interface.encyclopedia.requirement.maxReputation"]:format("Thorium Brotherhood", FACTION_STANDING_LABEL4),
    })
    expect(
        HasFact(world, L["interface.encyclopedia.facts.requires"], requires),
        "the profession and its rank, then the reputations:\n" .. Details(world):GetText()
    )

    -- A profession's first rank is the profession; a faction the client doesn't know is left out.
    Encyclopedia(world):Open("quest", 8002)
    requires = Lines({
        "Skinning",
        L["interface.encyclopedia.requirement.maxReputation"]:format("Booty Bay", FACTION_STANDING_LABEL1),
    })
    expect(
        HasFact(world, L["interface.encyclopedia.facts.requires"], requires),
        "Skinning, less than Hostile with Booty Bay:\n" .. Details(world):GetText()
    )

    Encyclopedia(world):Open("quest", 166)
    expect(not HasFact(world, L["interface.encyclopedia.facts.requires"], ""), "nothing required")
end)

test("where an item is fished: by zone, most likely first, a click opening its map", function(world)
    Open(world)
    world.areaNames[9999] = "Lake Everstill"
    Encyclopedia(world):Open("item", 2041)
    local rows = Encyclopedia(world).Places:GetRows()
    equal(#rows, 3, "Westfall's subzones joined")
    local function Row(index)
        return rows[index].Name:GetText() .. " " .. rows[index].Value:GetText()
    end
    local L = world.L
    equal(Row(1), "Elwynn Forest " .. L["interface.encyclopedia.chance"]:format("30"), "most likely first")
    equal(Row(2), "Westfall " .. L["interface.encyclopedia.chance"]:format("4-12.5"), "a range over its subzones")
    equal(Row(3), "Lake Everstill " .. L["interface.encyclopedia.chanceBelow"], "an area on no map, by its name")
    local calls = #world.openWorldMapCalls
    world:ClickFrame(rows[2])
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 5, "its map opened")
    world:ClickFrame(rows[3])
    equal(#world.openWorldMapCalls, calls + 1, "no map to open")

    -- Fished where we don't know: no zones, its source says it.
    world.unloadedItems[6087] = nil
    world.itemTooltipLines[6087] = {}
    Encyclopedia(world):Open("item", 6087)
    equal(#Encyclopedia(world).Places:GetRows(), 0, "no zones")
    local text = Details(world):GetText()
    expect(text:find(L["interface.encyclopedia.facts.source"], 1, true), "a source:\n" .. text)
    expect(text:find(PROFESSIONS_FISHING, 1, true), "fishing:\n" .. text)
end)

-- Our marker on the world map standing for `count` spawns (one by default).
local function Marker(count)
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedEncyclopediaPinTemplate" and pin.count == (count or 1) then
            return pin
        end
    end
end

test("a marker's Left Click opens its entry, its Right Click removes the markers", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 234)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local marker = assert(Marker(), "a marker")
    expect(not (marker.passThroughButtons and marker.passThroughButtons.RightButton), "keeps its right clicks")
    for _, input in ipairs(world.mouseInputs) do
        expect(input.pin ~= marker, "its mouse input left alone, which the game refuses in combat")
    end

    Encyclopedia(world):Open("quest", 166)
    marker:OnMouseUpAction("LeftButton", true)
    equal(Details(world):GetShown().id, 234, "its entry opened")

    marker:OnMouseUpAction("RightButton", true)
    equal(Encyclopedia(world).Places:GetPinned(), nil, "nothing pinned")
    for _, pin in ipairs(WorldMapFrame.pins) do
        expect(pin.template ~= "ForeverEnhancedEncyclopediaPinTemplate", "markers removed")
    end
end)

test("a marker's Ctrl Click puts the map pin on its spawn, tracked, never in combat", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 234)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local marker = assert(Marker(), "a marker")

    Encyclopedia(world):Open("quest", 166)
    world.ctrl = true
    marker:OnMouseUpAction("LeftButton", true)
    equal(world.waypoint.uiMapID, 5, "the map pin on his map")
    equal(world.waypoint.position.x, 56.3 / 100, "where he stands")
    equal(world.waypoint.position.y, 47.5 / 100, "where he stands")
    expect(C_SuperTrack.IsSuperTrackingUserWaypoint(), "tracked")
    equal(Details(world):GetShown().id, 166, "the encyclopedia left as it is")
    expect(Encyclopedia(world).Places:GetPinned(), "the markers left")

    world.waypoint = nil
    world:EnterCombat()
    marker:OnMouseUpAction("LeftButton", true)
    expect(not world.waypoint, "no map pin in combat")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "says so")
    world.ctrl = false
end)

test("a marker of several spawns takes the map pin on the nearest, its first when none is", function(world)
    Open(world, function()
        UseData(world)
        local data = Encyclopedia(world).Data
        -- Two spawns a marker apart in Elwynn Forest, where the player is.
        data.NPCS = Lines({ data.NPCS, "590\tDefias Thug\t\t14\t15\t0\t1\t1@50,50;51,51\t\t\t\t\t0" })
        Encyclopedia(world).Sources:Changed()
    end)
    world.ctrl = true

    Encyclopedia(world):Open("npc", 590)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    world:StandAt(520, 520)
    assert(Marker(2), "a marker of two spawns"):OnMouseUpAction("LeftButton", true)
    equal(world.waypoint.uiMapID, 1, "on their map")
    equal(world.waypoint.position.x, 51 / 100, "on the nearest of the two, not between them")
    equal(world.waypoint.position.y, 51 / 100, "on the nearest of the two, not between them")

    -- Westfall, which the fake client gives no place on the world.
    Encyclopedia(world):Open("npc", 589)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    assert(Marker(2), "a marker of two spawns"):OnMouseUpAction("LeftButton", true)
    equal(world.waypoint.uiMapID, 5, "on their map")
    equal(world.waypoint.position.x, 50.1 / 100, "on the first, their distances unknown")
    world.ctrl = false
end)

test("portraits sit in the Adventure Guide's ring, markers too, their tooltip as the game's pins", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    local header = Details(world).IconButton
    expect(header.Ring:IsShown() and not header.Border:IsShown(), "a portrait in its ring")
    Encyclopedia(world):Open("item", 5191)
    expect(header.Border:IsShown() and not header.Ring:IsShown(), "an item in its border")

    Encyclopedia(world):Open("object", 1617)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local marker = assert(Marker(), "a marker")
    expect(marker.Ring:IsShown(), "in the ring, as the game's pins")
    expect(not marker.Disc:IsShown(), "no quest marker's disc")
    marker:OnMouseEnter()
    expect(not marker.Highlight:IsShown(), "nor its glow")
    equal(world.tooltip, "Silverleaf", "its name")
    local lines = table.concat(world.tooltipLines, "\n")
    for _, key in ipairs({ "pinOpen", "pinTrack", "pinRemove" }) do
        expect(lines:find(world.L["interface.encyclopedia." .. key], 1, true), "what clicks do: " .. key)
    end
end)

test("an object giving quests is pinned with the quest's mark in the game's quest marker, never ringed", function(world)
    Open(world)
    Encyclopedia(world):Open("object", 4001)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local marker = assert(Marker(), "a marker")
    expect(marker.Mark:IsShown(), "the quest's mark")
    equal(marker.Mark:GetAtlas(), "QuestNormal", "a quest to pick up")
    expect(marker.Disc:IsShown(), "in the disc")
    equal(marker.Disc:GetAtlas(), "UI-QuestPoi-QuestNumber", "Blizzard's quest marker")
    expect(not marker.Ring:IsShown() and not marker.Border:IsShown(), "unframed")
end)

test("spawns closer than a marker's width are one marker, counting them", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 589)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local counts = {}
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedEncyclopediaPinTemplate" then
            table.insert(counts, pin.count)
        end
    end
    table.sort(counts)
    equal(table.concat(counts, ","), "1,2", "the two close spawns as one, the far one apart")
end)

test("reopened from a marker or the palette, the window comes to the front", function(world)
    Open(world)
    local frame = ForeverEnhancedEncyclopediaFrame
    local raised = frame.raised or 0
    Encyclopedia(world):Open("npc", 639)
    expect((frame.raised or 0) > raised, "raised")
    WorldMapFrame:Show()
    Encyclopedia(world):Open("npc", 234)
    equal(frame:GetFrameStrata(), "HIGH", "above the world map")
    WorldMapFrame:Hide()
    Encyclopedia(world):Open("npc", 639)
    equal(frame:GetFrameStrata(), "MEDIUM", "with the other panels otherwise")
end)

test("facts sit in a grid, each label over its value", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    local label, value
    for _, fontString in ipairs(world.fontStrings) do
        if fontString:IsShown() and fontString.text == world.L["interface.encyclopedia.facts.health"] then
            label = fontString
        elseif fontString:IsShown() and fontString.text == "1,200 - 1,300" then
            value = fontString
        end
    end
    assert(label and value, "the health fact")
    equal(label.anchors[1][4], value.anchors[1][4], "the value under its label, at the same x")
end)

test("the header: the name and one line, where it is in its places, lines aligned anew", function(world)
    Open(world)
    world.areaNames[1581] = "The Deadmines"
    Encyclopedia(world):Open("npc", 639)
    local text = Details(world):GetText()
    local name, title = text:find("Edwin VanCleef", 1, true), text:find("<Defias Kingpin>", 1, true)
    expect(name and title and name < title, "his name, then his title:\n" .. text)
    expect(not text:find(world.L["interface.encyclopedia.kinds.npc"], 1, true), "his title said, not his kind")
    local row = Encyclopedia(world).Places:GetRows()[1]
    equal(row.Name:GetText(), "The Deadmines", "his place: his dungeon")
    equal(row.Value:GetText(), world.L["interface.encyclopedia.entrance"]:format("Westfall"), "and its entrance")

    Encyclopedia(world):Open("npc", 589)
    expect(Details(world):GetText():find(world.L["interface.encyclopedia.kinds.npc"], 1, true), "no title: his kind")

    Encyclopedia(world):Open("quest", 166)
    expect(
        Details(world):GetText():find(world.L["interface.encyclopedia.facts.zone"], 1, true),
        "a quest's zone, a fact"
    )
    local checked = 0
    for _, fontString in ipairs(world.fontStrings) do
        if fontString:IsShown() then
            local text = fontString.text or ""
            if text == world.L["interface.encyclopedia.facts.recommendedLevel"] then
                equal(fontString:GetJustifyH(), "CENTER", "facts centered")
                checked = checked + 1
            elseif text:find("Kill Edwin VanCleef", 1, true) then
                equal(fontString:GetJustifyH(), "LEFT", "a reused line aligned left again")
                checked = checked + 1
            end
        end
    end
    equal(checked, 2, "a fact and the objectives")
end)

test("the NPC's model is framed whole, and the wheel zooms it", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    local model = Details(world).Model
    model:RunScript("OnUpdate")
    expect(not model.cameraPosition, "framed once loaded, its size unknown before")
    model.actor:Load()
    model:RunScript("OnUpdate")
    local camera = model.cameraPosition
    equal(camera.z, 1, "level with the middle of a man-sized model")
    expect(not model:GetScript("OnUpdate"), "no work every frame while left alone")
    local distance = camera.x
    model:RunScript("OnMouseWheel", 1)
    expect(model.cameraPosition.x < distance, "zoomed in")
    model:RunScript("OnMouseWheel", -1)
    model:RunScript("OnMouseWheel", -1)
    expect(model.cameraPosition.x > distance, "zoomed out")
    local yaw = model.actor:GetYaw()
    model:RunScript("OnMouseDown", "LeftButton")
    model.dragX = model.dragX - 10
    model:RunScript("OnUpdate")
    expect(model.actor:GetYaw() ~= yaw, "turned while dragged")
    model:RunScript("OnMouseUp", "LeftButton")
    model:RunScript("OnUpdate")
    expect(not model:GetScript("OnUpdate"), "until let go")
end)

test("a bigger NPC's model is framed from farther away, whole", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    local model = Details(world).Model
    model.actor:Load()
    model:RunScript("OnUpdate")
    local man = model.cameraPosition.x
    world.modelBoxes[2029] = { 4, 4, 8 }
    Encyclopedia(world):Open("npc", 639)
    model = Details(world).Model
    model:RunScript("OnUpdate")
    equal(model.cameraPosition.x, man, "the last model's framing until this one loads")
    model.actor:Load()
    model:RunScript("OnUpdate")
    expect(model.cameraPosition.x > man * 3, "an ogre's whole height in view")
    equal(model.cameraPosition.z, 4, "level with its middle")
end)

test("Up and Down in the search box move through the results, showing each", function(world)
    Open(world)
    Search(world, "westfall")
    SearchBox(world):RunScript("OnKeyDown", "DOWN")
    local first = Details(world):GetShown()
    expect(first, "the first shown")
    SearchBox(world):RunScript("OnKeyDown", "DOWN")
    expect(Details(world):GetShown().id ~= first.id, "the next one")
    SearchBox(world):RunScript("OnKeyDown", "UP")
    equal(Details(world):GetShown().id, first.id, "back up")
end)

test("Wowhead link shows the entry's address, whatever its kind", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    Window(world).WowheadButton:RunScript("OnClick", "LeftButton")
    local dialog = assert(world:Dialog(), "dialog shown")
    equal(
        dialog:GetEditBox():GetText(),
        world.L["interface.encyclopedia.wowhead.url"]:format("npc", 639),
        "the NPC's page"
    )
    expect(dialog:GetEditBox():GetText():find("wowhead.com/forever/", 1, true), "Forever's pages")

    Encyclopedia(world):Open("spell", 116)
    Window(world).WowheadButton:RunScript("OnClick", "LeftButton")
    equal(
        world:Dialog():GetEditBox():GetText(),
        world.L["interface.encyclopedia.wowhead.url"]:format("spell", 116),
        "a spell's page, the same way"
    )
end)

test("the Wowhead address can't be edited, Enter closes it, and turning the feature off too", function(world)
    Open(world)
    Encyclopedia(world):Open("item", 2042)
    local url = world.L["interface.encyclopedia.wowhead.url"]:format("item", 2042)
    Window(world).WowheadButton:RunScript("OnClick", "LeftButton")
    local dialog = world:Dialog()
    world:TypeInDialog("oops")
    dialog.info.EditBoxOnTextChanged(dialog:GetEditBox(), dialog.data)
    equal(dialog:GetEditBox():GetText(), url, "address restored")
    world:PressEnterInDialog()
    equal(world:Dialog(), nil, "closed")

    Window(world).WowheadButton:RunScript("OnClick", "LeftButton")
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    equal(world:Dialog(), nil, "closed with the feature")
end)

-- Menus -------------------------------------------------------------------------

local function ItemMenuEntry(world, slot)
    local menu = assert(world:AltRightClick(slot), "item menu opened")
    return world:MenuEntry(menu, world.L["interface.encyclopedia.open"])
end

test("Open in encyclopedia in the item menu opens the window on the item", function(world)
    UseData(world)
    world.itemIDs.G2 = 2042
    local entry = assert(ItemMenuEntry(world, 2), "menu entry")
    equal(entry.kind, "button", "a button")
    world:ClickMenuEntry(entry)
    expect(Window(world):IsShown(), "window shown")
    local shown = Details(world):GetShown()
    equal(shown.kind, "item", "an item")
    equal(shown.id, 2042, "that item")
end)

test("the item menu's entry ignores an item that left its slot", function(world)
    UseData(world)
    local entry = ItemMenuEntry(world, 1)
    world.bags[0][1], world.bags[0][3] = nil, "G1"
    world:ClickMenuEntry(entry)
    expect(not Window(world):IsShown(), "not opened")
end)

test("the item menu has no entry with its setting or the feature off", function(world)
    world:Setting("interface.encyclopedia.itemMenu"):SetValue(false)
    expect(not world:AltRightClick(1) or not ItemMenuEntry(world, 1), "none with the setting off")
    world:Setting("interface.encyclopedia.itemMenu"):SetValue(true)
    expect(ItemMenuEntry(world, 1), "back")
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    expect(not world:AltRightClick(1) or not ItemMenuEntry(world, 1), "none with the feature off")
end)

test("Open in encyclopedia in a tracked quest's menu opens the window on the quest", function(world)
    UseData(world)
    local entry = world:MenuEntry(world:OpenQuestTrackerMenu(166), world.L["interface.encyclopedia.open"])
    expect(entry, "menu entry")
    world:ClickMenuEntry(entry)
    expect(Window(world):IsShown(), "window shown")
    local shown = Details(world):GetShown()
    equal(shown.kind, "quest", "a quest")
    equal(shown.id, 166, "that quest")
end)

test("a tracked quest's menu has no entry with its setting or the feature off", function(world)
    local function Entry()
        return world:MenuEntry(world:OpenQuestTrackerMenu(166), world.L["interface.encyclopedia.open"])
    end
    world:Setting("interface.encyclopedia.questMenu"):SetValue(false)
    expect(not Entry(), "none with the setting off")
    world:Setting("interface.encyclopedia.questMenu"):SetValue(true)
    expect(Entry(), "back")
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    expect(not Entry(), "none with the feature off")
end)

test("Open in encyclopedia in the quest log's menus opens the window on the quest", function(world)
    UseData(world)
    for _, popup in ipairs({ false, true }) do
        local where = popup and "the details window's options" or "a title of the log"
        local entry = world:MenuEntry(world:OpenQuestLogMenu(166, popup), world.L["interface.encyclopedia.open"])
        expect(entry, "menu entry in " .. where)
        world:ClickMenuEntry(entry)
        local shown = Details(world):GetShown()
        equal(shown.kind .. ":" .. shown.id, "quest:166", "that quest, from " .. where)
        Window(world):Close()
    end
    world:Setting("interface.encyclopedia.questMenu"):SetValue(false)
    expect(
        not world:MenuEntry(world:OpenQuestLogMenu(166), world.L["interface.encyclopedia.open"]),
        "none with the setting off"
    )
end)

local VAN_CLEEF_GUID = "Creature-0-1-0-1-639-0000000001"

local function TargetMenu(world, guid)
    world:Target(guid)
    return world:OpenUnitMenu("MENU_UNIT_TARGET", { unit = "target" })
end

test("Open in encyclopedia in an NPC's target menu opens the window on the NPC", function(world)
    UseData(world)
    local menu = TargetMenu(world, VAN_CLEEF_GUID)
    local entry = world:MenuEntry(menu, world.L["interface.encyclopedia.open"])
    expect(entry, "menu entry")
    equal(menu[2].text, RAID_TARGET_ICON, "Raid Target Icon under the title")
    equal(menu[3], entry, "the entry right under it")
    world:ClickMenuEntry(entry)
    expect(Window(world):IsShown(), "window shown")
    local shown = Details(world):GetShown()
    equal(shown.kind .. ":" .. shown.id, "npc:639", "that NPC")
end)

test("the target menu has no entry on a player, a secret GUID, or with its setting or the feature off", function(world)
    local function Entry(guid)
        return world:MenuEntry(TargetMenu(world, guid or VAN_CLEEF_GUID), world.L["interface.encyclopedia.open"])
    end
    expect(not Entry(world.player.guid), "none on a player")
    world.secretIdentities[VAN_CLEEF_GUID] = true
    expect(not Entry(), "none on a secret GUID (in an instance)")
    world.secretIdentities[VAN_CLEEF_GUID] = nil
    world:Setting("interface.encyclopedia.unitMenu"):SetValue(false)
    expect(not Entry(), "none with the setting off")
    world:Setting("interface.encyclopedia.unitMenu"):SetValue(true)
    expect(Entry(), "back")
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    expect(not Entry(), "none with the feature off")
end)

test("Open in encyclopedia in the pet's menu opens the beast it was tamed from", function(world)
    UseData(world)
    world.player.class = "HUNTER"
    local open = world.L["interface.encyclopedia.open"]
    local function Opened(menu)
        local entry = world:MenuEntry(menu, open)
        if not entry then
            return nil
        end
        world:ClickMenuEntry(entry)
        local shown = Details(world):GetShown()
        Window(world):Close()
        return shown.kind .. ":" .. shown.id
    end
    local function PetMenu()
        return world:OpenUnitMenu("MENU_UNIT_PET", { unit = "pet" })
    end

    -- Tamed with Tame Beast: a Pet GUID, its beast read from the stable's list.
    local pet = "Pet-0-1-1-1-1-0000000001"
    world.unitNames[pet], world.npcLevels[pet] = "Lucie", 8
    world.stable.active = { { creatureID = 639, name = "Lucie", level = 8 }, { creatureID = 1, name = "Other" } }
    world:SetPet(pet)
    local menu = PetMenu()
    equal(menu[3], world:MenuEntry(menu, open), "right under Raid Target Icon")
    equal(Opened(menu), "npc:639", "from the pet frame")
    world:Target(pet)
    equal(Opened(world:OpenUnitMenu("MENU_UNIT_PET", { unit = "target" })), "npc:639", "from the target frame")

    world.stable.active[2] = { creatureID = 1, name = "Lucie", level = 8 }
    equal(Opened(PetMenu()), nil, "none when two pets of that name and level were other beasts")
    world.stable.active = {}
    equal(Opened(PetMenu()), nil, "none for a pet in no list")

    -- A Taming Rod's: the beast's own GUID.
    world:SetPet(VAN_CLEEF_GUID)
    equal(Opened(PetMenu()), "npc:639", "a Taming Rod's pet")
end)

test("turning it off closes the window and forgets the index", function(world)
    Open(world)
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    expect(not Window(world):IsShown(), "closed")
    expect(not Encyclopedia(world).Index:IsReady(), "index dropped")
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "its key does nothing")
end)

-- Spells ----------------------------------------------------------------------

-- The rows' texts of the section titled `title`, each "name|subtitle|value".
local function SectionRows(world, title)
    local text = Details(world):GetText()
    expect(text:find(title, 1, true), title .. " in:\n" .. text)
    local rows = {}
    for _, row in ipairs(Details(world):GetLinkRows()) do
        table.insert(rows, row.Name:GetText() .. "|" .. row.Subtitle:GetText() .. "|" .. row.Value:GetText())
    end
    return table.concat(rows, ", ")
end

test("our database reads spells and what teaches them, the client names them", function(world)
    UseData(world)
    local sources = Encyclopedia(world).Sources
    local frostbolt = sources:Get("spell", 116)
    equal(frostbolt.name, "Frostbolt", "named by the client")
    equal(frostbolt.spellRank, "Rank 1", "its rank")
    equal(frostbolt.icon, 135846, "its icon")
    equal(frostbolt.skillName, "Frost", "its skill line")
    equal(frostbolt.classMask, 128, "a mage's")
    equal(frostbolt.requiredLevel, 4, "at level 4")
    local taughtBy = frostbolt.links.taughtBy
    equal(taughtBy[1].kind .. ":" .. taughtBy[1].id, "npc:198", "by a trainer")
    equal(taughtBy[1].cost, 100, "for the usual cost")
    equal(taughtBy[2].kind .. ":" .. taughtBy[2].id, "item:3090", "then by a book")
    equal(frostbolt.links.rewardFrom[1].id, 155, "and a quest")
    equal(sources:Get("spell", 205).links.taughtBy[1].cost, 250, "a trainer asking more says so")
    local ranks = frostbolt.links.ranks
    equal(#ranks .. ":" .. ranks[1].id .. "," .. ranks[2].id, "2:116,205", "its ranks, by level")
    equal(sources:Get("spell", 6000).links.ranks, nil, "none for a spell alone on its skill line")

    local bandage = sources:Get("spell", 3275)
    equal(bandage.spellRank, nil, "no rank")
    equal(bandage.skillRank, 1, "the skill it needs")
    equal(bandage.links.creates[1].id, 1251, "what it makes")
    equal(bandage.links.creates[1].count, nil, "one of it")
    equal(bandage.links.reagents[1].count, 1, "a reagent's count")
    equal(bandage.icon, world.itemIcons[1251], "a recipe's icon: what it makes")
    equal(sources:Get("spell", 6000).icon, 135846, "a spell making nothing: its own")

    local made = sources:Get("item", 1251)
    equal(made.links.createdBy[1].id, 3275, "an item made by a recipe")
    equal(made.links.reagents[1].id, 2589, "what its one recipe needs")
    equal(made.links.reagents[1].count, 1, "and how many")
    local cloth = sources:Get("item", 2589)
    equal(cloth.links.reagentFor[1].id, 3275, "an item a recipe needs")
    equal(cloth.links.reagentFor[1].count, 1, "how many it needs")
    equal(cloth.links.requiredFor[1].id, 155, "and a quest")
    local head = sources:Get("item", 3637)
    equal(head.links.requiredFor[1].id, 166, "a quest item, its quest")
    equal(head.links.reagentFor, nil, "no recipe needs it")
    equal(sources:Get("item", 3090).links.teaches[1].id, 116, "a book teaching a spell")
    equal(#sources:Get("npc", 198).links.teaches, 2, "a trainer teaching two")
    equal(sources:Get("quest", 155).links.rewardSpells[1].id, 116, "a quest teaching one")
    equal(sources:Get("spell", 9999), nil, "a spell neither knows")

    -- A second recipe making the bandage.
    local data = Encyclopedia(world).Data
    data.ITEMS = data.ITEMS:gsub("\t3275\n", "\t3275,3276\n", 1)
    sources:ClearCache()
    made = sources:Get("item", 1251)
    equal(#made.links.createdBy, 2, "an item made by two recipes")
    equal(made.links.reagents, nil, "the reagents of neither")

    Encyclopedia(world).Data.NAMES = Lines({ "k6\tGivre" })
    sources:ClearCache()
    equal(sources:Get("spell", 116).skillName, "Givre", "its skill line in French")
end)

test("spells are found by the client's names, every rank in one entry, their skill lines under them", function(world)
    Open(world)
    equal(Search(world, "frostbolt"), "spell:116 spell:6000 item:3090", "a spell per skill line, then the book")
    equal(table.concat(SearchTab(world):GetResults()[1].ids, ","), "116,205", "its ranks in one entry")
    local rows = SearchTab(world):GetRows()
    equal(rows[1].Subtitle:GetText(), "Frost", "its skill line under it")
    equal(rows[2].Subtitle:GetText(), "Pet - Water Elemental", "the other's")
    equal(rows[1].Icon.texture, 135846, "its icon")
    equal(rows[1].Border:IsShown(), true, "framed as items are")
    equal(Search(world, "linen bandage"), "item:1251 spell:3275", "a recipe after what it makes")
    equal(SearchTab(world):GetRows()[2].Subtitle:GetText(), "First Aid", "a recipe's profession")
    local menu = world:DropdownMenu(SearchTab(world).FilterDropdown)
    equal(menu[6].text, world.L["interface.encyclopedia.kinds.spell"], "spells in the type filter, last")
    menu[6].select()
    world:NextFrame()
    equal(Search(world, "linen bandage"), "spell:3275", "spells only")
end)

test("a spell's page: its tooltip's lines, its facts, who teaches it, for how much", function(world)
    Open(world)
    local LineType = Enum.TooltipDataLineType
    world.spellTooltipLines[116] = {
        { type = LineType.SpellName, leftText = "Frostbolt", rightText = "Rank 1" },
        { type = LineType.None, leftText = "25 Mana", rightText = "30 yd range" },
        { type = LineType.None, leftText = "1.5 sec cast" },
        { type = LineType.SpellDescription, leftText = "Launches a bolt of frost at the enemy." },
    }
    Encyclopedia(world):Open("spell", 116)
    local text = Details(world):GetText()
    for _, line in ipairs({
        "Rank 1",
        "25 Mana",
        "30 yd range",
        "1.5 sec cast",
        "Launches a bolt of frost at the enemy.",
        world.L["interface.encyclopedia.facts.class"],
        "Mage",
        world.L["interface.encyclopedia.facts.skillLine"],
        "Frost",
        world.L["interface.encyclopedia.facts.requiredLevel"],
        world.L["interface.encyclopedia.facts.trainingCost"],
        "100c",
        world.L["interface.encyclopedia.sections.spell.taughtBy"],
        world.L["interface.encyclopedia.sections.spell.rewardFrom"],
    }) do
        expect(text:find(line, 1, true), line .. " in:\n" .. text)
    end
    expect(not text:find(world.L["interface.encyclopedia.kinds.spell"], 1, true), "its rank said, not its kind")
    local names = 0
    for line in (text .. "\n"):gmatch("([^\n]*)\n") do
        names = names + (line == "Frostbolt" and 1 or 0)
    end
    equal(names, 1, "its name said once, in the header")
    equal(Details(world).IconButton.Border:IsShown(), true, "its icon in a grey border")
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.spell.taughtBy"]),
        "Khelden Bremen|Elwynn Forest|100c, Tome of Frostbolt|Other|, The Defias Brotherhood|Westfall|14",
        "its trainer and what he asks, its book, its quest"
    )

    -- The trainer teaches it, and its next rank, for more.
    ClickLink(world, "Khelden Bremen")
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.npc.teaches"]),
        "Frostbolt|Rank 1|4, Frostbolt|Rank 2|8",
        "his spells, each at the level it needs"
    )
    Details(world):GetLinkRows()[2]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 205, "the second rank")
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.spell.taughtBy"]),
        "Khelden Bremen|Elwynn Forest|250c",
        "what he asks for it"
    )
    expect(Details(world):GetText():find("200c", 1, true), "its training cost: the usual one")
end)

test("a recipe shows what it makes and needs; items say what makes them and what they teach", function(world)
    Open(world)
    Encyclopedia(world):Open("spell", 3275)
    local text = Details(world):GetText()
    expect(text:find(world.L["interface.encyclopedia.sections.spell.creates"], 1, true), "what it makes:\n" .. text)
    expect(text:find(world.L["interface.encyclopedia.skillRank"]:format("First Aid", 1), 1, true), "the skill it needs")
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.spell.reagents"]),
        "Linen Bandage|Other|, Linen Cloth|Other|" .. world.L["interface.encyclopedia.count"]:format(1),
        "one made, no count; its reagent, counted"
    )
    ClickLink(world, "Linen Bandage")
    equal(Details(world):GetShown().kind, "item", "the bandage")
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.item.createdBy"]),
        "Linen Bandage|First Aid|, Linen Cloth|Other|" .. world.L["interface.encyclopedia.count"]:format(1),
        "made by the recipe, then what it needs"
    )
    text = Details(world):GetText()
    local createdBy = text:find(world.L["interface.encyclopedia.sections.item.createdBy"], 1, true)
    local reagents = text:find(world.L["interface.encyclopedia.sections.item.reagents"], 1, true)
    expect(createdBy and reagents and createdBy < reagents, "its reagents under its recipe:\n" .. text)

    -- The cloth: the quest needing it, then the recipe and how many it needs.
    Encyclopedia(world):Open("item", 2589)
    text = Details(world):GetText()
    local requiredFor = text:find(world.L["interface.encyclopedia.sections.item.requiredFor"], 1, true)
    local reagentFor = text:find(world.L["interface.encyclopedia.sections.item.reagentFor"], 1, true)
    expect(requiredFor and reagentFor and requiredFor < reagentFor, "the quest first:\n" .. text)
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.item.reagentFor"]),
        "The Defias Brotherhood|Westfall|14, Linen Bandage|First Aid|"
            .. world.L["interface.encyclopedia.count"]:format(1),
        "the quest, then the recipe, counted"
    )

    Encyclopedia(world):Open("item", 3090)
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.item.teaches"]),
        "Frostbolt|Rank 1|4",
        "the book teaches Frostbolt"
    )
    Encyclopedia(world):Open("quest", 155)
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.quest.rewardSpells"]),
        "Frostbolt|Rank 1|4, Gryan Stoutmantle|Westfall|35, Gryan Stoutmantle|Westfall|35",
        "the spell it teaches first, under its rewards"
    )
end)

test("a spell whose data hasn't loaded says so, and is laid out once it has, or without it", function(world)
    Open(world)
    world.unloadedSpells[205] = true
    world.spellTooltipLines[205] = {
        { type = Enum.TooltipDataLineType.SpellDescription, leftText = "A stronger bolt of frost." },
    }
    Encyclopedia(world):Open("spell", 205)
    expect(Details(world):GetText():find(world.L["interface.encyclopedia.loading"], 1, true), "loading")
    equal(world.spellDataRequests[#world.spellDataRequests], 205, "its data asked for")
    world:LoadSpell(205)
    local text = Details(world):GetText()
    expect(text:find("A stronger bolt of frost.", 1, true), "laid out:\n" .. text)
    expect(not text:find(world.L["interface.encyclopedia.loading"], 1, true), "no longer loading")

    world.unloadedSpells[116] = true
    Encyclopedia(world):Open("spell", 116)
    local requests = #world.spellDataRequests
    world:FailSpellLoad(116)
    text = Details(world):GetText()
    expect(not text:find(world.L["interface.encyclopedia.loading"], 1, true), "not loading forever:\n" .. text)
    expect(text:find("Mage", 1, true), "what we know of it:\n" .. text)
    Encyclopedia(world):Open("spell", 205)
    Encyclopedia(world):Open("spell", 116)
    equal(#world.spellDataRequests, requests, "not asked for again")
end)

test("the generated database files a pet ability's ranks under one skill line", function(world)
    local database = Encyclopedia(world).Database
    expect(database:HasSpells(), "the data lists spells")
    -- Bats learn Dive from its second rank: their line doesn't list the first.
    local first = assert(database:Get("spell", 23145), "Dive, rank 1")
    for _, rank in ipairs({ 23147, 23148 }) do
        equal(assert(database:Get("spell", rank), "Dive's rank").skillLine, first.skillLine, "with its first rank")
    end
end)

test("the generated database's spells: Frostbolt from mage trainers, Linen Bandage's recipe", function(world)
    local database = Encyclopedia(world).Database
    expect(database:HasSpells(), "the data lists spells")
    local frostbolt = assert(database:Get("spell", 116), "Frostbolt, rank 1")
    equal(frostbolt.skillLine, 6, "Frost")
    equal(frostbolt.skillName, TEST_LOCALE == "frFR" and "Givre" or "Frost", "named in the client's language")
    equal(frostbolt.classMask, 128, "a mage's")
    equal(frostbolt.requiredLevel, 4, "at level 4")
    local trainers, books = {}, {}
    for _, link in ipairs(frostbolt.links.taughtBy) do
        (link.kind == "npc" and trainers or books)[link.id] = link
    end
    expect(trainers[198] and trainers[198].cost > 0, "Khelden Bremen teaches it, for a cost")
    expect(not next(books), "not the Tome of Frostbolt, which the game no longer has")
    expect(not database:Get("item", 3090), "the tome has no page")
    expect(not database:Get("item", 18063), "nor has Test Epic Mount")
    local teaches = {}
    for _, link in ipairs(database:Get("npc", 198).links.teaches) do
        teaches[link.id] = true
    end
    expect(teaches[116], "Khelden Bremen teaches Frostbolt")

    local taughtBy = {}
    for _, link in ipairs(database:Get("spell", 7929).links.taughtBy) do
        taughtBy[link.kind .. link.id] = true
    end
    expect(taughtBy.item16112, "Heavy Silk Bandage: taught by its manual")
    local taught = {}
    for _, link in ipairs(database:Get("item", 16112).links.teaches) do
        taught[link.id] = true
    end
    expect(taught[7929], "the manual teaches it")

    local bandage = assert(database:Get("spell", 3275), "Linen Bandage, the recipe")
    equal(bandage.skillName, TEST_LOCALE == "frFR" and "Secourisme" or "First Aid", "First Aid")
    equal(bandage.links.creates[1].id, 1251, "makes a Linen Bandage")
    equal(bandage.links.reagents[1].id, 2589, "from Linen Cloth")
    equal(bandage.links.reagents[1].count, 1, "one")
    local createdBy = {}
    for _, link in ipairs(database:Get("item", 1251).links.createdBy) do
        createdBy[link.id] = true
    end
    expect(createdBy[3275], "the bandage made by the recipe")
    equal(database:Get("item", 1251).links.reagents[1].id, 2589, "which needs Linen Cloth")
    local goldBar = database:Get("item", 3577)
    equal(#goldBar.links.createdBy, 2, "Gold Bar: smelted or transmuted")
    equal(goldBar.links.reagents, nil, "so neither recipe's reagents")
    local reagentFor = {}
    for _, link in ipairs(database:Get("item", 2589).links.reagentFor) do
        reagentFor[link.id] = link.count
    end
    equal(reagentFor[3275], 1, "Linen Cloth: one for the bandage")
    local requiredFor = {}
    for _, link in ipairs(database:Get("item", 3637).links.requiredFor) do
        requiredFor[link.id] = true
    end
    expect(requiredFor[166], "Head of VanCleef: The Defias Brotherhood needs it")
end)

-- Palette ---------------------------------------------------------------------

test("the palette finds entries after ?, commands only without it, and Enter opens one", function(world)
    UseData(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    local palette = world.ns:GetFeature("interface", "palette")
    world:Type("staff of")
    local keys = palette.Window:GetResults()
    for _, key in ipairs(keys) do
        expect(not key:find("^encyclopedia:"), "no entry among commands: " .. key)
    end
    for _ = 1, #"staff of" do
        world:PressKey("BACKSPACE")
    end
    world:Type("?staff of")
    expect(not Encyclopedia(world).Index:IsReady(), "built once ? is typed, not as the palette opens")
    equal(#palette.Window:GetResults(), 0, "nothing while it builds")
    for _ = 1, 20 do
        world:NextFrame()
    end
    local picked
    keys, picked = palette.Window:GetResults()
    equal(picked, "encyclopedia:item.2042", "the staff")
    equal(#keys, 1, "one entry")
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsShown(), "the journal opened")
    equal(Details(world):GetShown().id, 2042, "on the staff")
end)

test("an entry hidden from the palette is still found in the encyclopedia", function(world)
    UseData(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    local palette = world.ns:GetFeature("interface", "palette")
    world:Type("?staff of")
    for _ = 1, 20 do
        world:NextFrame()
    end
    -- Hide, the last of its actions.
    world:PressKey("CTRL-K")
    world:PressKey("UP")
    world:PressKey("ENTER")
    world:NextFrame()
    equal(#palette.Window:GetResults(), 0, "gone from the palette")
    local saved = palette:GetAccountStore().hidden[1]
    equal(saved.key, "encyclopedia:item.2042", "the staff, hidden")
    equal(
        saved.subtitle,
        world.L["interface.encyclopedia.kinds.item"],
        "saved as an item, for the hidden results' list"
    )
    world:PressKey("ESCAPE")

    Open(world)
    expect(Search(world, "staff of"):find("item:2042", 1, true), "the encyclopedia still lists it")
end)

test("the palette finds a spell, its ranks in one entry, and opens the rank of the player's level", function(world)
    UseData(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type("?frostbolt")
    for _ = 1, 20 do
        world:NextFrame()
    end
    local keys, picked = world.ns:GetFeature("interface", "palette").Window:GetResults()
    equal(picked, "encyclopedia:spell.116", "the spell, every rank in one entry")
    equal(#keys, 3, "the mage's, the water elemental's, then the book")
    world:PressKey("ENTER")
    world:NextFrame()
    equal(
        Details(world):GetShown().kind .. ":" .. Details(world):GetShown().id,
        "spell:205",
        "opened on the rank of the level"
    )
end)

test("a spell opens on the rank the player's level allows, its ranks listed on its page", function(world)
    Open(world)
    world.player.level = 5
    Search(world, "frostbolt")
    SearchTab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 116, "rank 1 at level 5")
    local rows = Details(world):GetRankRows()
    equal(#rows, 2, "both ranks")
    equal(rows[1].Name:GetText() .. " " .. rows[1].Value:GetText(), "Rank 1 4", "its rank and level")
    equal(rows[2].Name:GetText() .. " " .. rows[2].Value:GetText(), "Rank 2 8", "by level")
    expect(rows[1].Selected:IsShown() and not rows[2].Selected:IsShown(), "the one shown marked")
    rows[2]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 205, "a click opens another")
    expect(Details(world):GetRankRows()[2].Selected:IsShown(), "marked in turn")

    world.player.level = 60
    Search(world, "frostbolt")
    SearchTab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 205, "the last rank once the level allows it")

    Encyclopedia(world):Open("spell", 6000)
    equal(#Details(world):GetRankRows(), 0, "no ranks for a spell alone")
    Encyclopedia(world):Open("npc", 198)
    ClickLink(world, "Frostbolt")
    equal(#Details(world):GetRankRows(), 2, "its ranks from a trainer's link too")
end)

test("the palette's plugin can be turned off", function(world)
    UseData(world)
    world:Setting("interface.palette.encyclopedia"):SetValue("off")
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    for _ = 1, 20 do
        world:NextFrame()
    end
    world:Type("?staff of")
    local keys = world.ns:GetFeature("interface", "palette").Window:GetResults()
    for _, key in ipairs(keys) do
        expect(not key:find("^encyclopedia:"), "no entries: " .. key)
    end
    expect(not Encyclopedia(world).Index:IsBuilding() and not Encyclopedia(world).Index:IsReady(), "no index built")
end)

-- The player's progress ---------------------------------------------------------

local IN_LOG_MARK = "Interface\\GossipFrame\\ActiveQuestIcon"
local CHECK_MARK = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- A quest's mark on a frame of EntryRows:CreateFramedIcon: "new", "unavailable"
-- (a grey !: not yet, or never), "inLog" or "completed".
local function QuestMark(frame)
    local mark = frame.Mark
    expect(mark:IsShown(), "a quest's mark shown")
    if mark:GetAtlas() == "QuestNormal" then
        return mark.desaturated and "unavailable" or "new"
    elseif mark:GetTexture() == IN_LOG_MARK then
        expect(mark.desaturated, "a grey ?")
        return "inLog"
    elseif mark:GetTexture() == CHECK_MARK then
        expect(not mark.desaturated, "a check in color")
        return "completed"
    end
    error("an unknown mark")
end

local function ResultMarks(world, text)
    Search(world, text)
    local marks = {}
    for _, row in ipairs(SearchTab(world):GetRows()) do
        table.insert(marks, row.entry.id .. ":" .. QuestMark(row))
    end
    return table.concat(marks, " ")
end

-- Counts the details pane's redraws for the player's progress.
local function CountRedraws(world)
    local details = Details(world)
    local redraw = details.Redraw
    local counter = { count = 0 }
    details.Redraw = function(...)
        counter.count = counter.count + 1
        return redraw(...)
    end
    return counter
end

local function Has(world, key)
    return Details(world):GetText():find(world.L[key], 1, true) ~= nil
end

test("quests are marked completed, in the quest log or not started, on their page and rows", function(world)
    Open(world)
    world.player.level = 60
    world.completedQuests[155] = true
    world:SetQuests({ { questID = 166, title = "The Defias Brotherhood" } })
    equal(ResultMarks(world, "brotherhood"), "155:completed 166:inLog", "results")
    equal(ResultMarks(world, "warning"), "7621:new", "a quest not started keeps its !")

    Encyclopedia(world):Open("quest", 166)
    equal(QuestMark(Details(world).IconButton), "inLog", "the page's mark")
    expect(Has(world, "interface.encyclopedia.facts.status"), "its status")
    expect(Has(world, "interface.encyclopedia.status.inLog"), "in the quest log")
    local previous = Details(world):GetChainRows()[1]
    equal(previous.Name:GetText(), "The Defias Brotherhood", "the previous quest's row in its chain")
    equal(QuestMark(previous), "completed", "marked on its row")

    Encyclopedia(world):Open("quest", 155)
    expect(Has(world, "interface.encyclopedia.status.completed"), "completed")
    Encyclopedia(world):Open("quest", 7621)
    expect(not Has(world, "interface.encyclopedia.facts.status"), "no status before it's started")
end)

test("a quest's marks change as it's accepted, turned in or abandoned, the window open", function(world)
    Open(world)
    world.player.level = 60
    Search(world, "warning")
    SearchTab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    local redraws = CountRedraws(world)
    world:AcceptQuest({ questID = 7621, title = "A Warning" })
    world:NextFrame()
    equal(QuestMark(Details(world).IconButton), "inLog", "accepted: the page")
    equal(QuestMark(SearchTab(world):GetRows()[1]), "inLog", "and its row")
    equal(redraws.count, 1, "drawn again once")

    -- Objective progress: the same quests in the log, nothing drawn again.
    world:Fire("QUEST_LOG_UPDATE")
    world:Fire("QUEST_LOG_UPDATE")
    world:NextFrame()
    equal(redraws.count, 1, "not on objective progress")

    world:AbandonQuest(7621)
    world:NextFrame()
    equal(QuestMark(Details(world).IconButton), "new", "abandoned")
    equal(redraws.count, 2, "the events of one change drawn once")

    world:AcceptQuest({ questID = 7621, title = "A Warning" })
    world:TurnInQuest(7621)
    world:NextFrame()
    equal(QuestMark(Details(world).IconButton), "completed", "turned in")
    expect(Has(world, "interface.encyclopedia.status.completed"), "completed")
end)

test("what changed while the window was closed shows as it opens", function(world)
    Open(world)
    world.player.level = 60
    Encyclopedia(world):Open("quest", 7621)
    Window(world):Close()
    world:AcceptQuest({ questID = 7621, title = "A Warning" })
    world:NextFrame()
    equal(QuestMark(Details(world).IconButton), "new", "not drawn while closed")
    world:PressKey(KEY)
    world:NextFrame()
    equal(QuestMark(Details(world).IconButton), "inLog", "drawn as it opens")
end)

test("known spells are checked on their page, their rows and their ranks", function(world)
    Open(world)
    world.player.level = 60
    world.playerSpells[116] = true
    Search(world, "frostbolt")
    local rows = SearchTab(world):GetRows()
    equal(rows[1].entry.id, 116, "Frostbolt's ranks")
    expect(rows[1].Known:IsShown(), "a rank known: checked")
    expect(not rows[2].Known:IsShown(), "the water elemental's isn't")

    rows[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 205, "on its second rank")
    expect(not Details(world).IconButton.Known:IsShown(), "the second rank isn't known")
    expect(not Has(world, "interface.encyclopedia.facts.status"), "no status")
    local ranks = Details(world):GetRankRows()
    equal(ranks[1].Name:GetText(), "Rank 1 " .. world.ns.EntryRows.CHECK_TEXT, "the first rank checked")
    equal(ranks[2].Name:GetText(), "Rank 2", "not the second")

    -- Learned while its page is shown.
    world:LearnSpell(205)
    world:NextFrame()
    expect(Details(world).IconButton.Known:IsShown(), "learned: checked")
    expect(Has(world, "interface.encyclopedia.status.known"), "known")

    -- A trainer's list.
    Encyclopedia(world):Open("npc", 198)
    for _, row in ipairs(Details(world):GetLinkRows()) do
        expect(row.Known:IsShown(), row.entry.id .. " checked in his list")
    end
    -- A recipe, the same way.
    Encyclopedia(world):Open("spell", 3275)
    expect(not Details(world).IconButton.Known:IsShown(), "a recipe not learned")
    world.playerSpells[3275] = true
    world:Fire("NEW_RECIPE_LEARNED", 3275)
    world:NextFrame()
    expect(Details(world).IconButton.Known:IsShown(), "learned")
end)

test("an item's page says how many the player has, bank included", function(world)
    Open(world)
    world.unloadedItems[5191] = nil
    world.itemNames[5191] = "Cruel Barb"
    world.itemIDs.BARB1, world.counts.BARB1 = 5191, 3
    world.bags[0][1] = "BARB1"
    Encyclopedia(world):Open("item", 5191)
    local text = Details(world):GetText()
    expect(Has(world, "interface.encyclopedia.facts.owned"), "owned")
    expect(text:find("\n3\n", 1, true), "3 in the bags, in:\n" .. text)

    -- The bank's, while it's closed.
    world.itemIDs.BARB2, world.counts.BARB2 = 5191, 2
    world.bags[6] = { "BARB2" }
    world:BagsChanged(6)
    world:NextFrame()
    text = Details(world):GetText()
    local inBank = world.L["interface.encyclopedia.ownedInBank"]:format(5, 2)
    expect(text:find(inBank, 1, true), inBank .. " in:\n" .. text)

    world.bags[0][1], world.bags[6] = nil, {}
    world:BagsChanged(0, 6)
    world:NextFrame()
    expect(not Has(world, "interface.encyclopedia.facts.owned"), "none left: not said")
end)

test("turned off, the encyclopedia stops following the player's progress", function(world)
    local progress = Encyclopedia(world).Progress
    Open(world)
    Encyclopedia(world):Open("quest", 7621)
    world:AcceptQuest({ questID = 7621, title = "A Warning" })
    world:TurnInQuest(7621)
    equal(#progress:GetJustTurnedIn(), 1, "a quest turned in is followed")

    local redraws = CountRedraws(world)
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    equal(#progress:GetJustTurnedIn(), 0, "forgotten once off")
    world:AcceptQuest({ questID = 7622, title = "Another Warning" })
    world:TurnInQuest(7622)
    world:NextFrame()
    equal(#progress:GetJustTurnedIn(), 0, "one turned in meanwhile isn't followed")
    equal(redraws.count, 0, "nothing drawn")
end)

-- Statuses ----------------------------------------------------------------------

-- Quests of every status and reason for the fake client's player, a level 12
-- Undead mage of the Horde knowing Blacksmithing (100), Neutral with the
-- Thorium Brotherhood and Friendly with Stormwind; the quests they name:
-- 9020 completed, 9021 in the quest log, 9022 and 9023 not started.
local function UseStatusQuests(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    local function Quest(id, name, fields)
        fields[1], fields[2] = tostring(id), name
        fields[3], fields[4], fields[5] = "10", fields[4] or "1", fields[5] or "AH"
        fields[6], fields[7] = "n234", "n234"
        return QuestLine(fields)
    end
    data.QUESTS = Lines({
        data.QUESTS,
        Quest(9001, "For the Alliance", { [5] = "A" }),
        Quest(9002, "Troll Lore", { [5] = "H", [21] = "128" }),
        -- A race the client doesn't name.
        Quest(9003, "Skyward", { [5] = "H", [21] = "8589934592" }),
        Quest(9004, "Warrior's Call", { [20] = "1" }),
        Quest(9005, "The Choice", { [22] = "9020" }),
        Quest(9006, "The Other Choice", { [22] = "9021" }),
        Quest(9007, "Word of Danger", { [23] = "9021" }),
        Quest(9008, "Too Late", { [27] = "10" }),
        Quest(9009, "Old Friends", { [26] = "72:3000" }),
        Quest(9010, "Higher Ground", { [4] = "20" }),
        Quest(9011, "One Step", { [10] = "9020,9022" }),
        Quest(9012, "Two Steps", { [10] = "9022,9023" }),
        Quest(9013, "Either Way", { [11] = "9023,9022" }),
        Quest(9014, "Smithing", { [24] = "164:225" }),
        Quest(9015, "Skinning", { [24] = "393:1" }),
        Quest(9016, "Honored Guest", { [25] = "72:9000" }),
        -- A faction the client doesn't know.
        Quest(9017, "Strangers", { [25] = "999:3000" }),
        -- Everything it asks for met.
        Quest(9018, "Open Road", {
            [4] = "10",
            [5] = "H",
            [10] = "9020",
            [11] = "9020,9022",
            [20] = "128",
            [21] = "16",
            [22] = "9022",
            [23] = "9023",
            [24] = "164:100",
            [25] = "72:3000",
            [26] = "59:3000",
            [27] = "20",
        }),
        -- Never for this character, and not yet.
        Quest(9019, "Far Away", { [4] = "60", [5] = "A" }),
        Quest(9020, "Done Before", {}),
        Quest(9021, "In Progress", {}),
        Quest(9022, "Not Started", {}),
        -- Opening Two Steps.
        Quest(9023, "Also Not Started", { [19] = "9012" }),
    })
    data.SKILLS = Lines({ data.SKILLS, "164\tBlacksmithing", "393\tSkinning" })
    world.factions[72] = { name = "Stormwind", currentStanding = 3000 }
    world.factions[59] = { name = "Thorium Brotherhood" }
    world.professions[1] = { skillLine = 164, rank = 100 }
    world.completedQuests[9020] = true
    world:SetQuests({ { questID = 9021, title = "In Progress" } })
    Encyclopedia(world).Sources:Changed()
end

-- A quest's status for the player, with its reason's kind ("notYet:level"),
-- and its reason.
local function StatusOf(world, questID)
    local Available = Encyclopedia(world).Available
    local record = Encyclopedia(world).Sources:Get("quest", questID)
    local status, reason, kind = Available:GetStatus(record, Available:ReadPlayer())
    return status .. (kind and ":" .. kind or ""), reason
end

local function ExpectStatus(world, questID, status, reason)
    local got, gotReason = StatusOf(world, questID)
    equal(got, status, questID .. "'s status")
    equal(gotReason, reason, questID .. "'s reason")
end

test("a quest in the quest log is in it, else one turned in is completed, whoever it is for", function(world)
    UseStatusQuests(world)
    ExpectStatus(world, 9021, "inLog", nil)
    ExpectStatus(world, 9020, "completed", nil)
    world:SetQuests({ { questID = 9001, title = "For the Alliance" } })
    ExpectStatus(world, 9001, "inLog", nil)
    world:SetQuests({})
    world.completedQuests[9001] = true
    ExpectStatus(world, 9001, "completed", nil)
end)

test(
    "a quest of another faction, race or class, a choice made, too high a level or too much reputation is never available",
    function(world)
        UseStatusQuests(world)
        local L = world.L
        ExpectStatus(world, 9001, "never:side", L["interface.encyclopedia.reason.side"]:format(FACTION_ALLIANCE))
        local troll = C_CreatureInfo.GetRaceInfo(8).raceName
        ExpectStatus(world, 9002, "never:race", L["interface.encyclopedia.reason.races"]:format(troll))
        ExpectStatus(world, 9003, "never:race", L["interface.encyclopedia.reason.otherRaces"])
        local warrior = C_CreatureInfo.GetClassInfo(1).className
        ExpectStatus(world, 9004, "never:class", L["interface.encyclopedia.reason.classes"]:format(warrior))
        -- The other quest of the choice completed, or in the quest log.
        ExpectStatus(world, 9005, "never:exclusive", L["interface.encyclopedia.reason.chose"]:format("Done Before"))
        ExpectStatus(world, 9006, "never:exclusive", L["interface.encyclopedia.reason.chose"]:format("In Progress"))
        -- A breadcrumb to a quest already taken.
        ExpectStatus(world, 9007, "never:breadcrumb", L["interface.encyclopedia.reason.breadcrumb"])
        ExpectStatus(world, 9008, "never:maxLevel", L["interface.encyclopedia.reason.maxLevel"]:format(10))
        -- Less than Friendly asked, Friendly reached: Neutral at most.
        ExpectStatus(
            world,
            9009,
            "never:maxRep",
            L["interface.encyclopedia.reason.maxReputation"]:format("Stormwind", FACTION_STANDING_LABEL4)
        )
        -- Never comes before not yet.
        ExpectStatus(world, 9019, "never:side", L["interface.encyclopedia.reason.side"]:format(FACTION_ALLIANCE))

        -- The Alliance's own quest, for an Alliance character.
        world.player.faction = "Alliance"
        ExpectStatus(world, 9001, "available", nil)
    end
)

test("a quest isn't available yet for want of a level, quests, a profession's skill or reputation", function(world)
    UseStatusQuests(world)
    local L = world.L
    ExpectStatus(world, 9010, "notYet:level", L["interface.encyclopedia.reason.level"]:format(20))
    -- The one quest of its previous missing, named; several, counted.
    ExpectStatus(world, 9011, "notYet:quest", L["interface.encyclopedia.reason.quest"]:format("Not Started"))
    ExpectStatus(world, 9012, "notYet:quests", L["interface.encyclopedia.reason.quests"]:format(2))
    -- None of its previousAny done: the lowest one named.
    ExpectStatus(world, 9013, "notYet:quest", L["interface.encyclopedia.reason.quest"]:format("Not Started"))
    ExpectStatus(world, 9014, "notYet:skill", L["interface.encyclopedia.reason.skill"]:format("Blacksmithing", 225))
    -- A profession not learned, at its first rank: the profession alone.
    ExpectStatus(world, 9015, "notYet:skill", L["interface.encyclopedia.reason.profession"]:format("Skinning"))
    ExpectStatus(
        world,
        9016,
        "notYet:reputation",
        L["interface.encyclopedia.reason.reputation"]:format("Stormwind", FACTION_STANDING_LABEL6)
    )
    -- A faction the client doesn't know: Neutral.
    ExpectStatus(
        world,
        9017,
        "notYet:reputation",
        L["interface.encyclopedia.reason.reputation"]:format(UNKNOWN, FACTION_STANDING_LABEL5)
    )

    -- What it waited for, done.
    world.player.level = 20
    world.completedQuests[9022] = true
    world.professions[1].rank = 225
    world.factions[72].currentStanding = 9000
    for _, questID in ipairs({ 9010, 9011, 9013, 9014, 9016 }) do
        ExpectStatus(world, questID, "available", nil)
    end
    ExpectStatus(world, 9012, "notYet:quest", L["interface.encyclopedia.reason.quest"]:format("Also Not Started"))
end)

test("a quest asking for what the character has is available; a pass reads the player once", function(world)
    UseStatusQuests(world)
    ExpectStatus(world, 9018, "available", nil)
    ExpectStatus(world, 9022, "available", nil)

    -- A pass names quests in reasons with its own names, reading no other record.
    local Available = Encyclopedia(world).Available
    local player = Available:ReadPlayer()
    player.questName = function(questID)
        return "Quest " .. questID
    end
    local records = {}
    for questID = 9001, 9019 do
        records[questID] = Encyclopedia(world).Sources:Get("quest", questID)
    end
    local sources = Encyclopedia(world).Sources
    -- Every read of the player's state counted while the pass runs.
    local reads = {}
    local restore = {}
    local function Count(tbl, name, key)
        local original = tbl[name]
        restore[#restore + 1] = function()
            tbl[name] = original
        end
        tbl[name] = function(...)
            local counted = key and key(...) or name
            reads[counted] = (reads[counted] or 0) + 1
            return original(...)
        end
    end
    Count(sources, "Get")
    Count(C_QuestLog, "GetAllCompletedQuestIDs")
    Count(C_QuestLog, "IsQuestFlaggedCompleted")
    Count(world.env, "GetProfessions")
    Count(world.env, "GetProfessionInfo")
    Count(world.env, "UnitLevel")
    Count(C_Reputation, "GetFactionDataByID", function(factionID)
        return "faction " .. factionID
    end)
    local statuses = {}
    for questID = 9001, 9019 do
        statuses[questID] = { Available:GetStatus(records[questID], player) }
    end
    for _, Restore in ipairs(restore) do
        Restore()
    end
    equal(statuses[9005][2], world.L["interface.encyclopedia.reason.chose"]:format("Quest 9020"), "its own name")
    equal(statuses[9011][2], world.L["interface.encyclopedia.reason.quest"]:format("Quest 9022"), "its own name")
    equal(statuses[9018][1], "available", "everything met")
    -- Each faction read once, for its standing and its name in a reason.
    local expected = { ["faction 72"] = 1, ["faction 59"] = 1, ["faction 999"] = 1 }
    for name, count in pairs(reads) do
        equal(count, expected[name] or 0, name .. " calls")
    end
    for name, count in pairs(expected) do
        equal(reads[name], count, name .. " calls")
    end
end)

test("a quest's page says why it can't be taken yet, in red, its mark a grey !", function(world)
    Open(world, UseStatusQuests)
    local L = world.L
    local status = L["interface.encyclopedia.facts.status"]
    local Describe = Encyclopedia(world).Describe
    local sources = Encyclopedia(world).Sources

    Encyclopedia(world):Open("quest", 9010)
    local level = L["interface.encyclopedia.reason.level"]:format(20)
    expect(HasFact(world, status, level), "not yet, and why:\n" .. Details(world):GetText())
    local text, color = Describe:GetQuestStatus(sources:Get("quest", 9010))
    equal(text, level, "the reason")
    expect(color == RED_FONT_COLOR, "in red")
    equal(QuestMark(Details(world).IconButton), "unavailable", "a grey !")

    Encyclopedia(world):Open("quest", 9001)
    local side = L["interface.encyclopedia.reason.side"]:format(FACTION_ALLIANCE)
    expect(HasFact(world, status, side), "never, and why:\n" .. Details(world):GetText())
    equal(QuestMark(Details(world).IconButton), "unavailable", "a grey !")

    Encyclopedia(world):Open("quest", 9022)
    expect(not Has(world, "interface.encyclopedia.facts.status"), "available: no status")
    equal(QuestMark(Details(world).IconButton), "new", "its ! in color")

    -- On rows too: the results, a chain's.
    equal(ResultMarks(world, "steps"), "9012:unavailable", "a result")
    Encyclopedia(world):Open("quest", 9023)
    local after = Details(world):GetChainRows()[1]
    equal(after.entry.id .. ":" .. QuestMark(after), "9012:unavailable", "the quest it opens, in its chain")
end)

-- Factions ----------------------------------------------------------------------

local CRESTS = { A = "UI-HUD-UnitFrame-SmallCircle-Alliance", H = "UI-HUD-UnitFrame-SmallCircle-Horde" }

-- The quests of UseData, and the Horde's own Defias Brotherhood (whose
-- previous quest is the Alliance's 155).
local function UseFactionQuests(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = data.QUESTS .. "\n9166\tThe Defias Brotherhood\t22\t14\tH\tn234\tn234\tKill him.\t\t\t\t\t\t5"
    Encyclopedia(world).Sources:Changed()
end

-- A row's ID, and the faction its crest shows ("A", "H"), if any.
local function Crest(row)
    if not row.Crest:IsShown() then
        return row.entry.id .. ""
    end
    for side, atlas in pairs(CRESTS) do
        if row.Crest:GetAtlas() == atlas then
            return row.entry.id .. ":" .. side
        end
    end
    error("an unknown crest")
end

local function ResultCrests(world, text)
    Search(world, text)
    local rows = {}
    for _, row in ipairs(SearchTab(world):GetRows()) do
        table.insert(rows, Crest(row))
    end
    return table.concat(rows, " ")
end

test("the other faction's quests come after the player's, bearing their faction's crest", function(world)
    Open(world, UseFactionQuests)
    world.player.faction = "Alliance"
    equal(ResultCrests(world, "defias brotherhood"), "155 166 9166:H", "the Alliance's first")
    world.player.faction = "Horde"
    equal(ResultCrests(world, "defias brotherhood"), "155 9166 166:A", "the Horde's first")
    local row = SearchTab(world):GetRows()[3]
    equal(row.Value:GetText() .. row.Note:GetText(), "", "in place of its level")
    equal(SearchTab(world):GetRows()[2].Value:GetText(), "14", "the Horde's keeps the level it requires")

    Encyclopedia(world):Open("quest", 166)
    -- The Alliance's quest: its chain walked for the Alliance.
    equal(Crest(Details(world):GetChainRows()[1]), "155", "a quest for both factions bears none")
    Encyclopedia(world):Open("quest", 155)
    equal(#Details(world):GetChainRows(), 0, "the Horde's chain leaves the Alliance's next quest out")
    Encyclopedia(world):Open("npc", 639)
    for _, link in ipairs(Details(world):GetLinkRows()) do
        expect(not link.Crest:IsShown(), "an item bears none")
    end
end)

test("the palette marks a quest of the other faction with its crest", function(world)
    UseFactionQuests(world)
    world.player.faction = "Alliance"
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type("?defias brotherhood")
    for _ = 1, 20 do
        world:NextFrame()
    end
    world:Type(" ")
    world:NextFrame()
    local keys = world.ns:GetFeature("interface", "palette").Window:GetResults()
    equal(
        table.concat(keys, " "),
        "encyclopedia:quest.155 encyclopedia:quest.166" .. " encyclopedia:quest.9166",
        "the Alliance's first"
    )
    local crests = {}
    for _, row in ipairs(world.ns:GetFeature("interface", "palette").Window:GetRows()) do
        if row.Crest:IsShown() then
            table.insert(crests, row.entry.key .. " " .. row.Crest.atlas)
        end
    end
    equal(table.concat(crests, ", "), "encyclopedia:quest.9166 " .. CRESTS.H, "the Horde's crest in place of its level")
end)

-- Quest chains ------------------------------------------------------------------

-- A quest line in the generated format, in Westfall (5): fields 10 to 12
-- (previous, previousAny, next), 19 and 20 (unlocks, classes).
local function ChainQuest(id, name, level, side, links)
    return QuestLine({
        tostring(id),
        name,
        tostring(level),
        "1",
        side,
        "n234",
        "n234",
        "Do it.",
        [10] = links.previous,
        [11] = links.previousAny,
        [12] = links["next"],
        [14] = "5",
        [19] = links.unlocks,
        [20] = links.classes,
    })
end

-- The quests of UseData, and chains shaped like Forever's.
local function UseChains(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = Lines({
        data.QUESTS,
        -- Teldrassil's: each opening the next, through unlocks alone at first
        -- (most of the data has no next), a side quest beside the next.
        ChainQuest(1001, "Webwood Venom", 4, "A", { unlocks = "1002" }),
        ChainQuest(1002, "Webwood Egg", 5, "A", { previousAny = "1001", ["next"] = "1003", unlocks = "1003" }),
        ChainQuest(1003, "Tenaron's Summons", 5, "A", { previousAny = "1002", unlocks = "1004" }),
        ChainQuest(
            1004,
            "Crown of the Earth",
            5,
            "A",
            { previousAny = "1003", ["next"] = "1005", unlocks = "1005,1010" }
        ),
        ChainQuest(1005, "Crown of the Earth", 9, "A", { previousAny = "1004" }),
        ChainQuest(1010, "The Adventurer", 6, "A", { previousAny = "1004" }),
        -- Darkshore's diamond: either escape leads on.
        ChainQuest(2001, "A Lost Master", 20, "A", { unlocks = "2002,2003" }),
        ChainQuest(2002, "Escape Through Force", 20, "A", { previousAny = "2001", unlocks = "2004" }),
        ChainQuest(2003, "Escape Through Stealth", 20, "A", { previousAny = "2001", unlocks = "2004" }),
        ChainQuest(2004, "Trek to Ashenvale", 19, "A", { previousAny = "2002,2003" }),
        -- Redridge's: both needed.
        ChainQuest(3001, "Blackrock Menace", 21, "A", { unlocks = "3003" }),
        ChainQuest(3002, "Blackrock Blockade", 21, "A", { unlocks = "3003" }),
        ChainQuest(3003, "Tharil'zun", 25, "A", { previous = "3001,3002" }),
        -- Both needed, coming from different places: the walk stops on them.
        ChainQuest(4001, "Alpha", 10, "A", { unlocks = "4003" }),
        ChainQuest(4002, "Beta", 10, "A", { previousAny = "4005", unlocks = "4003" }),
        ChainQuest(4003, "Gamma", 11, "A", { previous = "4001,4002" }),
        ChainQuest(4005, "Zeta", 9, "A", { unlocks = "4002" }),
        -- Durotar's: the warlocks' own Vile Familiars, and everyone else's.
        ChainQuest(5001, "Vile Familiars", 4, "H", { unlocks = "5003", classes = "1247" }),
        ChainQuest(5002, "Vile Familiars", 4, "H", { unlocks = "5003", classes = "256" }),
        ChainQuest(5003, "Burning Blade Medallion", 5, "H", { previousAny = "5001,5002" }),
        -- The same quest for each faction: one step.
        ChainQuest(5004, "Myzrael's Allies", 40, "A", { unlocks = "5006" }),
        ChainQuest(5005, "Myzrael's Allies", 40, "AH", { unlocks = "5006" }),
        ChainQuest(5006, "Theldurin the Lost", 40, "AH", { previousAny = "5004,5005" }),
        -- A fan-out: eight quests opened at once.
        ChainQuest(6001, "The Great Outdoors", 6, "AH", { unlocks = "6002,6003,6004,6005,6006,6007,6008,6009" }),
        ChainQuest(6002, "Camping 101: Alchemy", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6003, "Camping 101: Cooking", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6004, "Camping 101: Enchanting", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6005, "Camping 101: Fishing", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6006, "Camping 101: Herbalism", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6007, "Camping 101: Mining", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6008, "Camping 101: Skinning", 6, "AH", { previousAny = "6001" }),
        ChainQuest(6009, "Camping 101: Tailoring", 6, "AH", { previousAny = "6001" }),
        -- Bad data: two quests needing each other.
        ChainQuest(7001, "Ouroboros", 10, "AH", { previousAny = "7002", unlocks = "7002" }),
        ChainQuest(7002, "Ouroboros Again", 10, "AH", { previousAny = "7001", unlocks = "7001" }),
        -- A quest each faction reaches its own way.
        ChainQuest(8001, "Horde Start", 10, "H", { unlocks = "8002" }),
        ChainQuest(8002, "Shared Middle", 11, "AH", { previousAny = "8001,8003" }),
        ChainQuest(8003, "Alliance Start", 10, "A", { unlocks = "8002" }),
    })
    Encyclopedia(world).Sources:Changed()
end

local function OpenChains(world, faction, class)
    world.player.faction = faction or "Alliance"
    world.player.class = class or "WARRIOR"
    Open(world, UseChains)
end

local function ChainPart(world, position, count)
    return world.L["interface.encyclopedia.chainPart"]:format(position, count)
end

-- The title of a part of the chain ("before", "after", "leadsTo") with its count.
local function ChainTitle(world, part, count)
    local L = world.L
    return L["interface.encyclopedia.sectionCount"]:format(L["interface.encyclopedia.chain." .. part], count)
end

test("our database reads what a quest opens and the classes it is for", function(world)
    UseChains(world)
    local sources = Encyclopedia(world).Sources
    local crown = sources:Get("quest", 1004)
    equal(crown.links.unlocks[1].id .. "," .. crown.links.unlocks[2].id, "1005,1010", "what it opens")
    equal(sources:Get("quest", 5002).classMask, 256, "a warlock's quest")
    equal(sources:Get("quest", 1004).classMask, nil, "every class's")
end)

test("a quest's page shows the quests before and after it, where it sits, and opens them", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 1004)
    equal(
        ChainNames(world),
        "before: Webwood Venom, Webwood Egg, Tenaron's Summons; after: Crown of the Earth",
        "back through what each needs, forward along its next, the side quest left out"
    )
    local text = Details(world):GetText()
    expect(text:find(ChainPart(world, 4, 5), 1, true), "4 of 5:\n" .. text)
    expect(text:find(ChainTitle(world, "before", 3), 1, true), "before, counted:\n" .. text)
    expect(text:find(ChainTitle(world, "after", 1), 1, true), "after, counted:\n" .. text)
    expect(
        text:find(ChainTitle(world, "before", 3), 1, true) < text:find(ChainTitle(world, "after", 1), 1, true),
        "before first"
    )
    equal(Details(world):GetChainRows()[4].Value:GetText(), "1", "each the level it requires")

    Details(world):GetChainRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 1001, "a quest of the chain opens it")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 1004, "Back returning")

    -- From its first quest, the chain goes on through what each opens (no next).
    Encyclopedia(world):Open("quest", 1001)
    equal(
        ChainNames(world),
        "after: Webwood Egg, Tenaron's Summons, Crown of the Earth, Crown of the Earth",
        "nothing before it"
    )
    expect(Details(world):GetText():find(ChainPart(world, 1, 5), 1, true), "1 of 5")
end)

test("quests of which one is enough say so; the chain goes on past them", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 2004)
    equal(
        ChainNames(world),
        "before: A Lost Master, Escape Through Force~, Escape Through Stealth~",
        "from the last: each escape a choice"
    )
    expect(Details(world):GetText():find(ChainPart(world, 3, 3), 1, true), "the two one step")

    Encyclopedia(world):Open("quest", 2001)
    equal(
        ChainNames(world),
        "after: Escape Through Force~, Escape Through Stealth~, Trek to Ashenvale",
        "from the first"
    )
    Encyclopedia(world):Open("quest", 2003)
    equal(ChainNames(world), "before: A Lost Master; after: Trek to Ashenvale", "from one of them: the other left out")
    expect(Details(world):GetText():find(ChainPart(world, 2, 3), 1, true), "2 of 3")
end)

test("quests all needed are listed together; from different places, the walk stops on them", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 3003)
    equal(ChainNames(world), "before: Blackrock Blockade, Blackrock Menace", "both, by name, no choice")
    Encyclopedia(world):Open("quest", 4003)
    equal(ChainNames(world), "before: Alpha, Beta", "Zeta, before Beta alone, left out")
end)

test("a chain is walked for the player's faction and class, else for the quest's own", function(world)
    OpenChains(world, "Horde", "WARRIOR")
    Encyclopedia(world):Open("quest", 5003)
    equal(ChainNames(world), "before: Vile Familiars", "one Vile Familiars")
    equal(Details(world):GetChainRows()[1].entry.id, 5001, "everyone else's")
    Encyclopedia(world):Open("quest", 5002)
    equal(ChainNames(world), "after: Burning Blade Medallion", "a warlock's quest, walked for warlocks")
    world.player.class = "WARLOCK"
    Encyclopedia(world):Open("quest", 5003)
    equal(Details(world):GetChainRows()[1].entry.id, 5002, "a warlock's own")

    Encyclopedia(world):Open("quest", 8002)
    equal(ChainNames(world), "before: Horde Start", "the Horde's way")
    world.player.faction = "Alliance"
    Encyclopedia(world):Open("quest", 8002)
    equal(ChainNames(world), "before: Alliance Start", "the Alliance's way")
    Encyclopedia(world):Open("quest", 8001)
    equal(ChainNames(world), "after: Shared Middle", "a Horde quest, walked for the Horde")
end)

test("the same quest for each faction is one row, opening the one the player did", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 5006)
    equal(ChainNames(world), "before: Myzrael's Allies", "one row")
    equal(Details(world):GetChainRows()[1].entry.id, 5004, "the lowest ID")
    world:AcceptQuest({ questID = 5005, title = "Myzrael's Allies" })
    world:TurnInQuest(5005)
    world:NextFrame()
    equal(Details(world):GetChainRows()[1].entry.id, 5005, "the one completed")
    equal(QuestMark(Details(world):GetChainRows()[1]), "completed", "marked")
end)

test("what a quest opens at once is listed after it, five until the rest is asked for", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 6001)
    local text = Details(world):GetText()
    expect(text:find(ChainTitle(world, "leadsTo", 8), 1, true), "continues with, counted:\n" .. text)
    expect(not text:find(ChainPart(world, 1, 1), 1, true), "no fact: a step alone:\n" .. text)
    equal(#Details(world):GetChainRows(), 5, "five")
    local more = Details(world).ChainMoreButton
    equal(more.Text:GetText(), world.L["interface.encyclopedia.more"]:format(3), "the rest counted")
    more:RunScript("OnClick", "LeftButton")
    equal(#Details(world):GetChainRows(), 8, "every one")
    equal(Details(world).ChainMoreButton, nil, "nothing left to ask for")

    Details(world):GetChainRows()[2]:RunScript("OnClick", "LeftButton")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(#Details(world):GetChainRows(), 5, "five again, on coming back")
end)

test("a quest without a chain shows none, and bad data can't loop", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 7621)
    expect(not Has(world, "interface.encyclopedia.facts.chain"), "no fact")
    expect(not Has(world, "interface.encyclopedia.chain.before"), "nothing before")
    expect(not Has(world, "interface.encyclopedia.chain.after"), "nothing after")
    equal(#Details(world):GetChainRows(), 0, "no rows")

    Encyclopedia(world):Open("quest", 7001)
    equal(ChainNames(world), "before: Ouroboros Again", "each once")
end)

test("a chain's marks follow the player's progress", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 1004)
    equal(QuestMark(Details(world):GetChainRows()[3]), "unavailable", "not started, its previous quest not done")
    world:AcceptQuest({ questID = 1003, title = "Tenaron's Summons" })
    world:NextFrame()
    equal(QuestMark(Details(world):GetChainRows()[3]), "inLog", "accepted")
    world:TurnInQuest(1003)
    world:NextFrame()
    equal(QuestMark(Details(world):GetChainRows()[3]), "completed", "turned in")
end)

-- Tabs and the shared list ---------------------------------------------------------

-- A third tab after the Quests tab, as another slice would add one: a list
-- of quests under two labels that collapse, a dropdown and a search box in
-- its pane.
local function AddTab(world)
    local first = { label = true, text = "First", count = 2 }
    local second = { label = true, text = "Second", count = 1 }
    local tab = {
        id = "other",
        order = 4,
        icon = "Interface\\Icons\\INV_Misc_Gear_01",
        available = true,
        picks = {},
        entries = {},
        shows = 0,
        hides = 0,
        binding = "FOREVERENHANCED_ENCYCLOPEDIA_OTHER",
    }
    function tab:title()
        return "Other"
    end
    function tab:emptyText()
        return "Choose another"
    end
    function tab:IsAvailable()
        return self.available
    end
    function tab:Items()
        local items = { first }
        if not first.collapsed then
            table.insert(items, { kind = "quest", id = 155 })
            table.insert(items, { kind = "quest", id = 166 })
        end
        table.insert(items, second)
        if not second.collapsed then
            table.insert(items, { kind = "quest", id = 7621 })
        end
        return items
    end
    function tab:Create(pane)
        self.pane = pane
        self.dropdown = CreateFrame("DropdownButton", nil, pane, "WowStyle1DropdownTemplate")
        self.box = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
        Window(world):HookSearchBox(self, self.box)
        -- Under its dropdown's row.
        local listFrame = CreateFrame("Frame", nil, pane)
        listFrame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -22)
        listFrame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT")
        self.list = Encyclopedia(world).List:Create(listFrame, {
            DrawRow = function(row, entry)
                row.Name:SetText(tostring(entry.id))
            end,
            OnPick = function(entry)
                table.insert(self.picks, entry.id)
                Window(world):Pick(entry)
            end,
            OnLabelClick = function(item)
                item.collapsed = not item.collapsed
                self.list:SetItems(self:Items())
            end,
        })
        self.list:SetItems(self:Items())
    end
    function tab:OnShow()
        self.shows = self.shows + 1
    end
    function tab:OnHide()
        self.hides = self.hides + 1
    end
    function tab:SetPicked(entry)
        self.list:SetPicked(entry)
    end
    function tab:OnEntryShown(entry)
        table.insert(self.entries, entry and entry.id or "none")
    end
    function tab:MovePick(step)
        self.list:MovePick(step)
    end
    function tab:PickCurrent()
        self.list:PickCurrent()
    end
    Window(world):RegisterTab(tab)
    return tab
end

-- A list's rows: an entry's ID, a label's text.
local function RowIDs(list)
    local ids = {}
    for _, row in ipairs(list:GetRows()) do
        table.insert(ids, row.entry and tostring(row.entry.id) or row.ButtonText:GetText())
    end
    return table.concat(ids, " ")
end

local function QuestsTab(world)
    return Encyclopedia(world).QuestsTab
end

local function SideTab(world, id)
    return Window(world):GetTabButton(id)
end

-- The tabs' side tabs shown, in order, the checked one starred: "search* quests".
local function SideTabs(world)
    local shown = {}
    for _, id in ipairs({ "search", "quests", "other" }) do
        local button = SideTab(world, id)
        if button and button:IsShown() then
            table.insert(shown, id .. (button.checked and "*" or ""))
        end
    end
    return table.concat(shown, " ")
end

test("the tabs hang off the window's right edge, each a page of its own", function(world)
    Open(world)
    local frame = ForeverEnhancedEncyclopediaFrame
    equal(SideTabs(world), "search* quests", "the Encyclopedia tab first, selected")
    local search, quests = SideTab(world, "search"), SideTab(world, "quests")
    equal(search.tooltipText, world.L["interface.encyclopedia.title"], "named in its tooltip")
    equal(quests.tooltipText, QUESTS_LABEL, "the game's own name")
    search:RunScript("OnEnter")
    equal(world.tooltip, world.L["interface.encyclopedia.title"], "its tooltip")
    search:RunScript("OnLeave")
    equal(search.Icon.texture, SearchTab(world).icon, "its icon")
    expect(search.fillToInterior, "filling the tab, as Professions' tabs")
    local _, relativeTo, relativePoint, x, y = search:GetPoint()
    expect(relativeTo == frame and relativePoint == "TOPRIGHT" and x == 0 and y == -60, "off the top right edge")
    _, relativeTo, relativePoint, x, y = quests:GetPoint()
    expect(relativeTo == search and relativePoint == "BOTTOMLEFT" and x == 0 and y == -2, "the next one under it")
    equal(frame.title, world.L["interface.encyclopedia.title"], "the window named after the tab")
    equal(frame.portrait, SearchTab(world).icon, "its portrait the tab's icon")
    expect(SearchBox(world):IsVisible(), "its pane")

    world:ClickSideTab(quests)
    equal(world.sounds[#world.sounds], "IG_CHARACTER_INFO_TAB", "the tab sound")
    equal(SideTabs(world), "search quests*", "switched")
    expect(Window(world):IsTabShown("quests"), "its page shown")
    equal(frame.title, QUESTS_LABEL, "the window renamed")
    equal(frame.portrait, QuestsTab(world).icon, "its portrait")
    equal(quests.Icon.texture, "Interface\\Icons\\INV_Scroll_03", "a quest scroll, unlike the book")
    expect(QuestsTab(world).ScopeDropdown:IsVisible() and not SearchBox(world):IsVisible(), "its own pane")

    search:RunScript("OnMouseUp", "RightButton", true)
    search:RunScript("OnMouseUp", "LeftButton", false)
    expect(Window(world):IsTabShown("quests"), "a left click only, released over the tab")
end)

test("with nothing typed, the Encyclopedia tab lists what was viewed last", function(world)
    Open(world)
    local tab = SearchTab(world)
    equal(tab:GetListStatus(), world.L["interface.encyclopedia.typeToSearch"], "nothing viewed yet: asks for a name")
    world.unloadedItems[5191] = nil
    world.itemNames[5191] = "Cruel Barb"
    Search(world, "cruel")
    tab:GetRows()[1]:RunScript("OnClick", "LeftButton")
    ClickLink(world, "Edwin VanCleef")
    Search(world, "")
    local recent = world.L["interface.encyclopedia.recent"]
    equal(RowIDs(tab.List), recent .. " 639 5191", "the latest first, links followed too")
    equal(tab:GetListStatus(), nil, "nothing asked")
    equal(Encyclopedia(world):GetCharacterStore().recent[1].id, 639, "saved for the character")

    tab:GetRows()[3]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 5191, "opened")
    equal(RowIDs(tab.List), recent .. " 639 5191", "the row clicked stays where it is")
    Search(world, "cruel")
    Search(world, "")
    equal(RowIDs(tab.List), recent .. " 5191 639", "moved up once searched again")

    tab:SetKindFilter("npc")
    equal(RowIDs(tab.List), recent .. " 639", "of the kind filtered")
    tab:SetKindFilter("item")
    equal(RowIDs(tab.List), recent .. " 5191", "of the kind filtered")
    tab:SetKindFilter("quest")
    equal(RowIDs(tab.List), "", "none of that kind")
    equal(tab:GetListStatus(), world.L["interface.encyclopedia.typeToSearch"], "asks for a name")
end)

test("Recently viewed keeps the last ten entries, each once", function(world)
    Open(world)
    local recent = Encyclopedia(world):GetCharacterStore().recent
    for id = 1, 12 do
        SearchTab(world):OnEntryShown({ kind = "item", id = 9000 + id })
    end
    SearchTab(world):OnEntryShown({ kind = "item", id = 9005 })
    equal(#recent, 10, "ten kept")
    equal(recent[1].id, 9005, "the latest first")
    equal(recent[2].id, 9012, "then the one before")
    local seen = {}
    for _, entry in ipairs(recent) do
        expect(not seen[entry.id], "once each")
        seen[entry.id] = true
    end
    expect(not seen[9001] and not seen[9002], "the oldest dropped")
end)

test("only the tabs available hang off the window, even alone", function(world)
    local tab = AddTab(world)
    tab.available = false
    Open(world)
    equal(SideTabs(world), "search* quests", "the tab not available hidden")
    tab.available = true
    Window(world):RefreshTabs()
    equal(SideTabs(world), "search* quests other", "shown once it is")
    equal(select(2, SideTab(world, "other"):GetPoint()), SideTab(world, "dungeons"), "under the last one")

    Window(world):SelectTab("other")
    expect(tab.dropdown:IsVisible(), "its pane")
    tab.available = false
    Window(world):RefreshTabs()
    equal(Window(world):GetSelectedTab(), "search", "leaving, the first tab takes its place")
    expect(not tab.dropdown:IsVisible() and SearchBox(world):IsVisible(), "its pane")
    Window(world):SelectTab("other")
    equal(Window(world):GetSelectedTab(), "search", "a tab not available can't be selected")

    world:Setting("interface.encyclopedia.quests"):SetValue(false)
    equal(SideTabs(world), "search*", "alone, the Encyclopedia tab still shows")
    world:Setting("interface.encyclopedia.quests"):SetValue(true)
    equal(SideTabs(world), "search* quests", "the Quests tab back")
end)

test("each tab keeps its entry and its Back; a link stays in its tab", function(world)
    local tab = AddTab(world)
    Open(world)
    equal(Details(world):GetEmptyText(), world.L["interface.encyclopedia.nothingShown"], "nothing picked yet")
    expect(not Window(world).WowheadButton:IsShown(), "no Wowhead link")
    Search(world, "cruel")
    SearchTab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    ClickLink(world, "Edwin VanCleef")
    equal(Details(world):GetShown().id, 639, "a link followed")
    equal(Window(world):GetSelectedTab(), "search", "in the same tab")
    expect(SearchTab(world):GetRows()[1].Selected:IsShown(), "the row it was opened from still marked")

    world:ClickSideTab(SideTab(world, "other"))
    equal(Details(world):GetShown(), nil, "another tab: its own details")
    equal(Details(world):GetEmptyText(), "Choose another", "its own text before a pick")
    expect(not Window(world).WowheadButton:IsShown(), "no Wowhead link")
    equal(table.concat(tab.entries, " "), "none", "told what its details show")
    tab.list:MovePick(1)
    equal(Details(world):GetShown().id, 155, "picked in its list")
    ClickLink(world, "Gryan Stoutmantle")
    equal(Details(world):GetShown().id, 234, "a link followed there")
    equal(Window(world):GetSelectedTab(), "other", "in that tab")
    equal(Window(world):GetPicked().id, 155, "its own pick")

    world:ClickSideTab(SideTab(world, "search"))
    equal(Details(world):GetShown().id, 639, "the Encyclopedia tab's page as it was left")
    expect(Window(world).WowheadButton:IsShown(), "its Wowhead link")
    equal(Window(world):GetPicked().id, 5191, "its pick")
    equal(Details(world).BackButton.Text:GetText(), "Cruel Barb", "its Back")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 5191, "back in this tab")

    world:ClickSideTab(SideTab(world, "other"))
    equal(Details(world):GetShown().id, 234, "the other tab's page kept")
    equal(table.concat(tab.entries, " "), "none 155 234 234", "told as it shows again")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 155, "its own Back")
end)

test("a tab shown again keeps its results' place, its page scrolled and its quests led to expanded", function(world)
    OpenChains(world)
    local box = SearchBox(world)
    Search(world, "e")
    local results = #(SearchTab(world):GetResults())
    expect(results > #SearchTab(world):GetRows(), "more results than rows: " .. results)
    SearchTab(world).List:Scroll(-3)
    local first = SearchTab(world):GetRows()[1].entry.id
    expect(first ~= (SearchTab(world):GetResults())[1].id, "scrolled down")
    Encyclopedia(world):Open("quest", 6001)
    Details(world).ChainMoreButton:RunScript("OnClick", "LeftButton")
    local scroll = Details(world).ScrollFrame
    scroll:RunScript("OnMouseWheel", -1)
    local offset = scroll:GetVerticalScroll()
    expect(offset > 0, "its page scrolled")

    world:ClickSideTab(SideTab(world, "quests"))
    world:ClickSideTab(SideTab(world, "search"))
    world:NextFrame()
    equal(box:GetText(), "e", "its search kept")
    equal(SearchTab(world):GetRows()[1].entry.id, first, "its results where they were")
    equal(Details(world):GetShown().id, 6001, "its page")
    equal(scroll:GetVerticalScroll(), offset, "scrolled where it was")
    equal(#Details(world):GetChainRows(), 8, "its quests led to still all listed")

    Details(world):GetChainRows()[2]:RunScript("OnClick", "LeftButton")
    equal(scroll:GetVerticalScroll(), 0, "a link opens at the top")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(scroll:GetVerticalScroll(), 0, "Back too")
end)

test("opened from elsewhere, the window shows the Encyclopedia tab, its search kept", function(world)
    local tab = AddTab(world)
    Open(world)
    Search(world, "cruel")
    SearchTab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    ClickLink(world, "Edwin VanCleef")
    Window(world):SelectTab("other")
    tab.list:MovePick(1)

    Encyclopedia(world):Open("npc", 234)
    expect(Window(world):IsTabShown("search"), "the Encyclopedia tab")
    equal(Details(world):GetShown().id, 234, "on the entry")
    expect(not Details(world).BackButton:IsShown(), "its history started anew")
    equal(SearchBox(world):GetText(), "cruel", "its search kept")
    equal(SearchTab(world):GetRows()[1].entry.id, 5191, "and its results")
    expect(not SearchBox(world):HasFocus(), "the keyboard left to the game")
    Window(world):SelectTab("other")
    equal(Details(world):GetShown().id, 155, "the other tab's page untouched")

    Window(world):Close()
    Encyclopedia(world):Open("quest", 166)
    expect(Window(world):IsTabShown("search"), "opened on the Encyclopedia tab")

    Window(world):Open("quest", 166, nil, false, "other")
    equal(Window(world):GetSelectedTab(), "other", "a tab asked for")
    for _, row in ipairs(tab.list:GetRows()) do
        if row.entry then
            equal(row.Selected:IsShown(), row.entry.id == 166, "marked: " .. row.entry.id)
        end
    end
    Window(world):Close()
    Window(world):SelectTab("quests")
    expect(Window(world):IsShown(), "shown by selecting a tab")
    equal(Window(world):GetSelectedTab(), "quests", "on it")
end)

-- Searching a page ------------------------------------------------------------

local ORE = 9001
local ORE_DROPPERS = 20

-- Adds to UseData's an ore dropped by twenty NPCs, a page long enough to
-- search: five each of the kobolds and Defias of Westfall (map 5), the
-- murlocs and gnolls of Elwynn Forest (map 1), the likeliest first as listed
-- here; one of them titled. It is fished in both zones too (as the Tunic of
-- Westfall).
local function UseOre(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    local npcs, droppers = { data.NPCS }, {}
    local id = 9100
    for kindIndex, kind in ipairs({ "Kobold", "Défias", "Murloc", "Gnoll" }) do
        for _, role in ipairs({ "Miner", "Digger", "Forager", "Raider", "Oracle" }) do
            id = id + 1
            local zone = kindIndex <= 2 and 5 or 1
            local title = kind == "Défias" and role == "Miner" and "Mining Foreman" or ""
            table.insert(npcs, ("%d\t%s %s\t%s\t10\t10\t0\t%d\t%d@50,50"):format(id, kind, role, title, zone, zone))
            table.insert(droppers, ("%d:%d"):format(id, 9200 - id))
        end
    end
    data.NPCS = Lines(npcs)
    local ore = ("%d\tCopper Ore\t1\t%s\t\t\t\t\t\t40@5:4,12@1:30"):format(ORE, table.concat(droppers, ","))
    data.ITEMS = Lines({ data.ITEMS, ore })
    world.itemIcons[ORE] = 130000 + ORE
    world.unloadedItems[ORE] = true
    Encyclopedia(world).Sources:Changed()
end

-- The details pane's search box, over the page.
local function PageSearchBox(world)
    return Details(world).SearchBox
end

-- Types `text` in the page's search box, and lets the page follow.
local function SearchPage(world, text)
    PageSearchBox(world).text = text
    PageSearchBox(world):RunScript("OnTextChanged", true)
    world:NextFrame()
end

-- The title of a section of an item's page, counted.
local function ItemSection(world, section, count)
    local L = world.L
    return L["interface.encyclopedia.sectionCount"]:format(L["interface.encyclopedia.sections.item." .. section], count)
end

test("a page listing many rows has a search box, a short one none", function(world)
    Open(world, UseOre)
    Encyclopedia(world):Open("npc", 639)
    expect(not PageSearchBox(world):IsShown(), "two drops and a place: read at a glance")
    local top = select(5, Details(world).ScrollFrame:GetPoint(1))
    Encyclopedia(world):Open("item", ORE)
    expect(PageSearchBox(world):IsVisible(), "twenty droppers: a search box")
    equal(
        PageSearchBox(world).Instructions:GetText(),
        world.L["interface.encyclopedia.searchPage"],
        "saying what it searches"
    )
    expect(select(5, Details(world).ScrollFrame:GetPoint(1)) < top, "the page under it")
    equal(#Details(world):GetLinkRows(), ORE_DROPPERS, "every dropper listed")
    Encyclopedia(world):Open("npc", 639)
    equal(select(5, Details(world).ScrollFrame:GetPoint(1)), top, "the page fills the pane again")
end)

test("searching a page keeps the rows naming what is typed, under their sections counted anew", function(world)
    Open(world, UseOre)
    Encyclopedia(world):Open("item", ORE)
    local loading = world.L["interface.encyclopedia.loading"]
    expect(Details(world):GetText():find(loading, 1, true), "the item's own lines, loading")

    SearchPage(world, "kobold")
    equal(
        LinkNames(world),
        "Kobold Miner, Kobold Digger, Kobold Forager, Kobold Raider, Kobold Oracle",
        "the kobolds, in their order"
    )
    local text = Details(world):GetText()
    expect(text:find(ItemSection(world, "droppedBy", 5), 1, true), "the section counts those found:\n" .. text)
    expect(text:find("Copper Ore", 1, true), "the entry still named")
    expect(not text:find(loading, 1, true), "its own lines left out:\n" .. text)
    equal(#Encyclopedia(world).Places:GetRows(), 0, "nor the zones it is fished in, not named so")
    expect(PageSearchBox(world):IsShown(), "the box stays")

    SearchPage(world, "raid kob")
    equal(LinkNames(world), "Kobold Raider", "words in any order")
    SearchPage(world, "defias")
    equal(#Details(world):GetLinkRows(), 5, "accents aside")
    SearchPage(world, "foreman")
    equal(LinkNames(world), "Défias Miner", "found by its title")
    SearchPage(world, C_Map.GetMapInfo(1).name)
    equal(#Details(world):GetLinkRows(), 10, "found by where they are, as their rows say")
    expect(
        LinkNames(world):find("Murloc Miner", 1, true) and LinkNames(world):find("Gnoll Oracle", 1, true),
        "Elwynn's"
    )
    local zones = Encyclopedia(world).Places:GetRows()
    equal(#zones, 1, "and of the zones it is fished in, the one named")
    equal(zones[1].mapID, 1, "Elwynn Forest")
    text = Details(world):GetText()
    local fishedIn =
        world.L["interface.encyclopedia.sectionCount"]:format(world.L["interface.encyclopedia.fishedIn"], 1)
    expect(text:find(fishedIn, 1, true), "counted anew:\n" .. text)

    SearchPage(world, "dragon")
    equal(#Details(world):GetLinkRows(), 0, "none")
    text = Details(world):GetText()
    expect(text:find(world.L["interface.encyclopedia.noResults"], 1, true), "said so:\n" .. text)
    expect(not text:find(world.L["interface.encyclopedia.sections.item.droppedBy"], 1, true), "no empty section")
    expect(PageSearchBox(world):IsShown(), "the box stays, to search again")

    world:ClickFrame(PageSearchBox(world).clearButton)
    world:NextFrame()
    equal(#Details(world):GetLinkRows(), ORE_DROPPERS, "cleared: the whole page")
    expect(Details(world):GetText():find(loading, 1, true), "its own lines back")
end)

test("a page's search ends with the entry shown, and a tab left keeps its own", function(world)
    AddTab(world)
    Open(world, UseOre)
    Encyclopedia(world):Open("item", ORE)
    PageSearchBox(world):SetFocus()
    SearchPage(world, "gnoll")
    ClickLink(world, "Gnoll Raider")
    equal(Details(world):GetShown().kind, "npc", "a row found opens its page")
    equal(PageSearchBox(world):GetText(), "", "which isn't searched")
    expect(not PageSearchBox(world):HasFocus(), "the keyboard back to the game")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(#Details(world):GetLinkRows(), ORE_DROPPERS, "Back: the whole page")

    SearchPage(world, "murloc")
    world:ClickSideTab(SideTab(world, "other"))
    equal(PageSearchBox(world):GetText(), "", "another tab: its own page")
    Window(world):Pick({ kind = "item", id = ORE })
    equal(#Details(world):GetLinkRows(), ORE_DROPPERS, "the same entry there, not searched")
    world:ClickSideTab(SideTab(world, "search"))
    equal(PageSearchBox(world):GetText(), "murloc", "its search kept")
    equal(#Details(world):GetLinkRows(), 5, "its page as it was left")
    world:ClickSideTab(SideTab(world, "other"))
    equal(PageSearchBox(world):GetText(), "", "the other tab's still its own")
    equal(#Details(world):GetLinkRows(), ORE_DROPPERS, "whole")
end)

test("a page of many linked entries is read over frames before it is searched", function(world)
    Open(world, UseOre)
    Encyclopedia(world):Open("item", ORE)
    -- A clock read uses a frame's share: sixteen entries a frame.
    world.profileTick = 5
    SearchPage(world, "kobold")
    equal(#Details(world):GetLinkRows(), ORE_DROPPERS, "the page as it was while its entries are read")
    world:NextFrame()
    equal(#Details(world):GetLinkRows(), 5, "then searched")
    SearchPage(world, "gnoll")
    equal(#Details(world):GetLinkRows(), 5, "read once: the next search at once")
end)

test("a quest's page searched lists the quests of its chain found, every one it leads to", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 6001)
    equal(#Details(world):GetChainRows(), 5, "five until the rest is asked for")
    SearchPage(world, "camping")
    equal(#Details(world):GetChainRows(), 8, "all those found, past the five")
    equal(Details(world).ChainMoreButton, nil, "nothing folded")
    local text = Details(world):GetText()
    expect(not text:find(world.L["interface.encyclopedia.facts.status"], 1, true), "its facts left out:\n" .. text)
    SearchPage(world, "fish")
    equal(ChainNames(world), "leadsTo: Camping 101: Fishing", "the one found")
    text = Details(world):GetText()
    expect(text:find(ChainTitle(world, "leadsTo", 1), 1, true), "counted:\n" .. text)
end)

test("the window's key closes it from the page's search box", function(world)
    Open(world, UseOre)
    Encyclopedia(world):Open("item", ORE)
    PageSearchBox(world):SetFocus()
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "closed, as from a tab's box")
end)

test("an entry's actions show under its page in every tab, left of the Wowhead link", function(world)
    local tab = AddTab(world)
    local clicked = {}
    Window(world):RegisterAction({
        id = "act",
        -- Beside the Wowhead link, before the quest log and Show on map.
        order = 0,
        text = function()
            return "Act"
        end,
        IsShown = function(_, record)
            return record.kind == "quest"
        end,
        OnClick = function(_, record)
            table.insert(clicked, record.id)
        end,
    })
    Open(world)
    local button = Window(world):GetActionButton("act")
    Encyclopedia(world):Open("npc", 639)
    local wowhead = Window(world).WowheadButton
    expect(wowhead:IsVisible() and not button:IsVisible(), "the Wowhead link alone")
    Window(world):SelectTab("other")
    tab.list:MovePick(1)
    local questID = Encyclopedia(world).Details:GetShown().id
    expect(wowhead:IsVisible() and button:IsVisible(), "a quest's action too")
    equal(button:GetText(), "Act", "named")
    local left = wowhead:GetScreenRect()
    local buttonLeft, buttonBottom, buttonWidth, buttonHeight = button:GetScreenRect()
    equal(buttonLeft + buttonWidth, left, "beside it, as the quest log's buttons")
    equal(buttonWidth, wowhead:GetWidth(), "as wide")
    equal(wowhead:GetWidth() * 3, Window(world).DetailsPane:GetWidth(), "a third of the details each")
    local _, detailsBottom = Window(world).DetailsPane:GetScreenRect()
    expect(buttonBottom + buttonHeight < detailsBottom, "under the details")
    button:RunScript("OnClick", "LeftButton")
    equal(clicked[1], questID, "on the entry shown")

    Encyclopedia(world):Open("quest", questID)
    expect(Window(world):IsTabShown("search"), "the same page in the Encyclopedia tab")
    expect(button:IsVisible(), "the same action")
    local paneLeft, paneBottom = tab.pane:GetScreenRect()
    local frameLeft, frameBottom = ForeverEnhancedEncyclopediaFrame:GetScreenRect()
    expect(paneLeft > frameLeft and paneBottom > frameBottom, "the pane inside the frame")
    expect(paneBottom < detailsBottom, "down to its bottom, past the details")
end)

test("a list's labels are skipped by Up and Down, and collapse their section on a click", function(world)
    local tab = AddTab(world)
    Open(world)
    Window(world):SelectTab("other")
    local rows = tab.list:GetRows()
    equal(RowIDs(tab.list), "First (2) 155 166 Second (1) 7621", "labels with their counts, then their entries")
    equal(rows[1].CollapseButton.Icon:GetAtlas(), "common-button-list-minus", "the quest log's minus")

    tab.list:MovePick(1)
    equal(Details(world):GetShown().id, 155, "the first entry, past its label")
    tab.list:MovePick(1)
    tab.list:MovePick(1)
    equal(Details(world):GetShown().id, 7621, "the next section's, past its label")
    tab.list:MovePick(1)
    equal(Details(world):GetShown().id, 7621, "the last stays")
    tab.list:MovePick(-1)
    equal(Details(world):GetShown().id, 166, "back up")
    tab.list:PickCurrent()
    equal(table.concat(tab.picks, " "), "155 166 7621 7621 166 166", "Enter takes the one picked")

    rows[1]:RunScript("OnClick", "LeftButton")
    equal(RowIDs(tab.list), "First (2) Second (1) 7621", "collapsed")
    equal(tab.list:GetRows()[1].CollapseButton.Icon:GetAtlas(), "common-button-list-plus", "a plus")
    equal(world.sounds[#world.sounds], "IG_MAINMENU_OPTION_CHECKBOX_ON", "the quest log's sound")
    equal(Details(world):GetShown().id, 166, "the page stays")
    tab.list:MovePick(1)
    equal(Details(world):GetShown().id, 7621, "the first entry shown, the one picked gone")
end)

test("a list keeps its pick and its place as its items change, scrolling clamped", function(world)
    local tab = AddTab(world)
    Open(world)
    Window(world):SelectTab("other")
    local function Items(from, to)
        local items = {}
        for id = from, to do
            table.insert(items, { kind = "quest", id = id })
        end
        return items
    end
    tab.list:SetItems(Items(1, 30))
    equal(#tab.list:GetRows(), 12, "as many rows as fit")
    for _ = 1, 15 do
        tab.list:MovePick(1)
    end
    equal(Window(world):GetPicked().id, 15, "picked")
    equal(tab.list:GetRows()[1].entry.id, 4, "scrolled to it, last")

    tab.list:SetItems(Items(2, 30))
    equal(tab.list:GetRows()[1].entry.id, 5, "the place kept")
    for _, row in ipairs(tab.list:GetRows()) do
        equal(row.Selected:IsShown(), row.entry.id == 15, "the pick kept: " .. row.entry.id)
    end
    tab.list:Scroll(-100)
    equal(tab.list:GetRows()[1].entry.id, 19, "scrolled down to the last ones")
    equal(tab.list:GetRows()[12].entry.id, 30, "the last at the bottom")
    tab.list:SetItems(Items(1, 5))
    equal(RowIDs(tab.list), "1 2 3 4 5", "clamped to the items left")
    tab.list:Scroll(1)
    equal(tab.list:GetRows()[1].entry.id, 1, "not above the first")
    tab.list:SetItems(Items(1, 30))
    tab.list:Scroll(-3)
    tab.list:SetItems(Items(1, 30), true)
    equal(tab.list:GetRows()[1].entry.id, 1, "from the top when asked")
end)

test("a tab is told once as it shows and hides, switched to or with the window", function(world)
    local tab = AddTab(world)
    Open(world)
    equal(tab.shows .. " " .. tab.hides, "0 0", "not shown yet")
    world:ClickSideTab(SideTab(world, "other"))
    equal(tab.shows .. " " .. tab.hides, "1 0", "shown by its side tab")
    world:ClickSideTab(SideTab(world, "other"))
    equal(tab.shows .. " " .. tab.hides, "1 0", "once")
    world:ClickSideTab(SideTab(world, "quests"))
    equal(tab.shows .. " " .. tab.hides, "1 1", "hidden, left")
    Window(world):SelectTab("other")
    Window(world):Close()
    equal(tab.shows .. " " .. tab.hides, "2 2", "hidden with the window")
    Window(world):Open(nil, nil, nil, false, "other")
    equal(tab.shows .. " " .. tab.hides, "3 2", "shown with it")
    Window(world):Close()
    Window(world):SelectTab("other")
    equal(tab.shows .. " " .. tab.hides, "4 3", "selected while hidden: shown once, with the window")
    Window(world):Open()
    equal(tab.shows .. " " .. tab.hides, "4 4", "opened without a tab: left for the Encyclopedia tab")
end)

test("a tab's toggle shows it, and closes the window only when it shows it", function(world)
    AddTab(world)
    Open(world)
    Window(world):Toggle(false, "other")
    expect(Window(world):IsShown(), "still shown")
    equal(Window(world):GetSelectedTab(), "other", "switched from the Encyclopedia tab")
    Window(world):Toggle(false, "other")
    expect(not Window(world):IsShown(), "closed on it")
    Window(world):Toggle(false, "quests")
    expect(Window(world):IsShown(), "opened")
    equal(Window(world):GetSelectedTab(), "quests", "on the tab asked for")
    Window(world):Toggle(false)
    expect(not Window(world):IsShown(), "without a tab, closed whichever is shown")
end)

test("in a tab's search box, Up, Down and Enter go to its list, and the tabs' keys to their tab", function(world)
    local tab = AddTab(world)
    world:Bind("CTRL-L", tab.binding)
    Open(world)
    Search(world, "staff")
    expect(SearchBox(world):HasFocus(), "the Encyclopedia tab's box has the keyboard")
    world:PressKey("CTRL-L")
    expect(Window(world):IsShown(), "still shown")
    equal(Window(world):GetSelectedTab(), "other", "switched to the tab")
    expect(world.focus == nil, "the keyboard left to the game")

    tab.box:SetFocus()
    tab.box:RunScript("OnKeyDown", "DOWN")
    equal(Details(world):GetShown().id, 155, "Down: its list's first entry")
    tab.box:RunScript("OnKeyDown", "DOWN")
    tab.box:RunScript("OnKeyDown", "UP")
    tab.box:RunScript("OnEnterPressed")
    equal(table.concat(tab.picks, " "), "155 166 155 155", "Up, then Enter: its list's")

    world:PressKey(KEY)
    expect(Window(world):IsTabShown("search"), "from another tab's box, the window's key shows the Encyclopedia tab")
    expect(SearchBox(world):HasFocus(), "its box taking the keyboard")
    equal(SearchBox(world):GetText(), "staff", "its search kept")
    world:NextFrame()
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "from its box, the window's key closes it")

    Window(world):SelectTab("other")
    tab.box:SetFocus()
    world:PressKey("CTRL-L")
    expect(not Window(world):IsShown(), "a tab's key closes the window from that tab")

    world:KeyDown(KEY)
    equal(Window(world):GetSelectedTab(), "search", "the window's key opens the Encyclopedia tab")
    expect(SearchBox(world):HasFocus(), "the search box has the keyboard")
    SearchBox(world).text = "staffj"
    SearchBox(world):RunScript("OnTextChanged", true)
    equal(SearchBox(world):GetText(), "staff", "the key's character not typed")
    world:NextFrame()
    world:KeyUp(KEY)

    tab.available = false
    Window(world):RefreshTabs()
    world:PressKey("CTRL-L")
    expect(Window(world):IsShown(), "the key of a tab not available does nothing")
    expect(SearchBox(world):HasFocus(), "the box keeps the keyboard")
end)

test("shown on another tab, the window's key shows the Encyclopedia tab, ready to search", function(world)
    UseData(world)
    world:Bind(KEY, BINDING)
    Window(world):Open(nil, nil, nil, false, "quests")
    expect(world.focus == nil, "the keyboard left to the game")
    world:PressKey(KEY)
    expect(Window(world):IsTabShown("search"), "the Encyclopedia tab")
    expect(SearchBox(world):HasFocus(), "the search box has the keyboard")
    world:NextFrame()
    world:PressKey(KEY)
    expect(not Window(world):IsShown(), "closed from the box")

    Window(world):Open(nil, nil, nil, false, "quests")
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type(world.L["interface.encyclopedia.commands.open"])
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsTabShown("search"), "the palette's command too")
    expect(SearchBox(world):HasFocus(), "ready to search")
end)

test("the Filter keeps the results to one kind, its reset button back to all", function(world)
    Open(world)
    local filter = SearchTab(world).FilterDropdown
    equal(filter.text, FILTER, "the game's Filter")
    local menu = world:DropdownMenu(filter)
    equal(#menu, 7, "all types, then six kinds")
    equal(menu[1].text, world.L["interface.encyclopedia.allKinds"], "all first")
    equal(menu[3].text, world.L["interface.encyclopedia.kinds.npc"], "NPCs")
    expect(not filter.ResetButton:IsShown(), "no reset button while every kind is listed")
    Search(world, "defias")
    world:PickDropdownEntry(filter, menu[4])
    local results = SearchTab(world):GetResults()
    equal(#results, 2, "quests only")
    equal(results[1].kind, "quest", "quests")
    expect(filter.ResetButton:IsShown(), "the reset button")
    filter.ResetButton:RunScript("OnClick", "LeftButton")
    expect(#SearchTab(world):GetResults() > 2, "every kind again")
    expect(world:DropdownMenu(filter)[1].isSelected(), "all types picked")
end)

test("a list scrolls a section's first entry into view with its label", function(world)
    local tab = AddTab(world)
    Open(world)
    Window(world):SelectTab("other")
    local items = { { label = true, text = "First", count = 11 } }
    for id = 1, 11 do
        table.insert(items, { kind = "quest", id = id })
    end
    table.insert(items, { label = true, text = "Second", count = 19 })
    for id = 12, 30 do
        table.insert(items, { kind = "quest", id = id })
    end
    tab.list:SetItems(items)
    local label = tab.list:GetRows()[13]
    equal(label.ButtonText:GetText(), "Second (19)", "the second label, at the bottom")
    equal(label.ButtonText.textColor.r, (DISABLED_FONT_COLOR:GetRGB()), "grey, as the quest log's")
    label:RunScript("OnEnter")
    equal(label.ButtonText.textColor.r, (HIGHLIGHT_FONT_COLOR:GetRGB()), "white under the mouse")
    label:RunScript("OnLeave")

    for _ = 1, 12 do
        tab.list:MovePick(1)
    end
    equal(Window(world):GetPicked().id, 12, "the second section's first entry")
    local rows = tab.list:GetRows()
    equal(rows[#rows].entry.id, 12, "scrolled down to it, last")
    equal(rows[#rows - 1].ButtonText:GetText(), "Second (19)", "its label above it")

    tab.list:Scroll(-11)
    equal(tab.list:GetRows()[1].entry.id, 12, "scrolled past its label")
    tab.list:MovePick(1)
    tab.list:MovePick(-1)
    equal(Window(world):GetPicked().id, 12, "back up to it")
    rows = tab.list:GetRows()
    equal(rows[1].ButtonText:GetText(), "Second (19)", "its label shown again, above it")
    equal(rows[2].entry.id, 12, "then it")
end)

test("the palette lists the entries viewed lately after ? alone", function(world)
    UseData(world)
    Encyclopedia(world):Open("item", 2042)
    Encyclopedia(world):Open("npc", 639)
    Window(world):Close()
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type("?")
    local keys = world.ns:GetFeature("interface", "palette").Window:GetResults()
    equal(table.concat(keys, " "), "encyclopedia:npc.639 encyclopedia:item.2042", "the latest first")
end)
