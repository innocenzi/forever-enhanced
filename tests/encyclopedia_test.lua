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

-- Opens the window and lets the index build.
local function Open(world)
    UseData(world)
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
    for _ = 1, 20 do
        world:NextFrame()
    end
    expect(Encyclopedia(world).Index:IsReady(), "index built")
end

local function Search(world, text)
    Window(world).SearchBox.text = text
    Window(world).SearchBox:RunScript("OnTextChanged", true)
    world:NextFrame()
    local keys = {}
    for _, entry in ipairs((Window(world):GetResults())) do
        table.insert(keys, entry.kind .. ":" .. entry.id)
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
    equal(Window(world):GetListStatus(), world.L["interface.encyclopedia.noData"], "says why nothing is found")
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
    expect(sources:Get("item", 7909).worldDrop, "Aquamarine is a world drop")
    local warning = assert(sources:Get("quest", 7621), "A Warning")
    equal(warning.zone, 1423, "where Eris Havenfire is: the Eastern Plaguelands")
    equal(warning.category, TEST_LOCALE == "frFR" and "Prêtre" or "Priest", "a priest quest")
    local fished = sources:Get("item", 6291).fishedIn
    expect(fished and #fished > 10 and fished[1].mapID, "Raw Brilliant Smallfish is fished in many zones")
    -- Forever's own recipe: where it's fished from Wowhead's Forever counts (CMaNGOS has none).
    local recipe = sources:Get("item", 288206)
    expect(recipe.fished and recipe.fishedIn and #recipe.fishedIn >= 4, "Forever's own recipe is fished in zones")
    -- A coin QuestieDB saw fished, Wowhead lists nowhere: fished, where unknown.
    local coin = sources:Get("item", 286264)
    expect(coin.fished and not coin.fishedIn, "a coin fished, where unknown")
    expect(vanCleef.creatureType == 7 and vanCleef.displayID, "a humanoid with a model")
    equal(sources:Get("object", 58606), nil, "decorations left out")
    equal(sources:Get("object", 187370), nil, "objects with no place and no quest or loot left out")
    local fire = assert(sources:Get("object", 1915), "a cooking fire")
    expect(fire.focusName and fire.focusProfessions, "a crafting spot, with its professions")
    expect(tContains(fire.focusProfessions, 2550), "used by Cooking")

    local index = Encyclopedia(world).Index
    index:Build()
    local frames = 0
    while not index:IsReady() and frames < 500 do
        world:NextFrame()
        frames = frames + 1
    end
    expect(index:IsReady(), "built in " .. frames .. " frames")
    expect(frames > 20, "over many frames")
    local found = index:Search("edwin vancleef")
    equal(found[1] and found[1].kind .. ":" .. found[1].id, "npc:639", "found by name")
    local byTitle = index:Search(TEST_LOCALE == "frFR" and "caid defias" or "defias kingpin", "npc")
    equal(byTitle[1] and byTitle[1].id, 639, "and by his title, typed with plain spaces")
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
        return Window(world):GetRows()[1].Icon.texture
    end
    expect(IconOf("silverleaf"):find("Trade_Herbalism", 1, true), "an herb")
    expect(IconOf("mailbox"):find("INV_Letter", 1, true), "a mailbox")
    expect(not IconOf("cooking fire"):find("INV_Box", 1, true), "a crafting spot is no chest")
end)

-- Window ----------------------------------------------------------------------

test("its key opens the journal, a UI panel, and searches as one types", function(world)
    Open(world)
    expect(Window(world):IsShown(), "open")
    expect(Window(world).SearchBox:HasFocus(), "ready to search")
    equal(world.env.UIPanelWindows.ForeverEnhancedEncyclopediaFrame.area, "left", "a UI panel")
    equal(Window(world):GetListStatus(), world.L["interface.encyclopedia.typeToSearch"], "asks for a name")
    equal(Search(world, "staff"), "item:2042", "found")
    equal(Search(world, "zzz"), "", "nothing")
    equal(Window(world):GetListStatus(), world.L["interface.encyclopedia.noResults"], "says so")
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
    local box = Window(world).SearchBox
    box.text = "staffj"
    box:RunScript("OnTextChanged", true)
    equal(box:GetText(), "staff", "its search kept")
    world:NextFrame()
    world:KeyUp(KEY)
    equal(Window(world):GetRows()[1].entry.id, 2042, "and its results")
end)

test("the palette opens it too", function(world)
    UseData(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type(world.L["interface.encyclopedia.commands.open"])
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsShown(), "open")
    expect(Window(world).SearchBox:HasFocus(), "ready to search")
end)

test("the type filter lists the kinds sources name, and keeps to one", function(world)
    Open(world)
    local menu = world:DropdownMenu(Window(world).Dropdown)
    equal(#menu, 6, "all types, then five kinds")
    equal(menu[1].text, world.L["interface.encyclopedia.allKinds"], "all first")
    equal(menu[3].text, world.L["interface.encyclopedia.kinds.npc"], "NPCs")
    Search(world, "defias")
    menu[4].select()
    world:NextFrame()
    local results = Window(world):GetResults()
    equal(#results, 2, "quests only")
    equal(results[1].kind, "quest", "quests")
end)

test("an item's own lines are laid out, where it comes from listed, links lead on, Back returns", function(world)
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
    Window(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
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

    Search(world, "defias")
    local pillager = Window(world):GetRows()[1]
    equal(pillager.Icon.portraitDisplayID, nil, "the Pillager has no display ID")
    expect(pillager.Icon.texture:find("QuestionMark", 1, true), "a neutral icon, not someone's face")
    equal(pillager.Value:GetText(), "14-15", "his level on the right")

    ClickLink(world, "Edwin VanCleef")
    equal(Details(world):GetShown().id, 639, "VanCleef")
    equal(LinkNames(world), "Head of VanCleef, Cruel Barb", "his drops, the most likely first")
    text = Details(world):GetText()
    for _, key in ipairs({ "creatureType.7", "reaction.hostile", "roles.vendor", "facts.health" }) do
        expect(text:find(world.L["interface.encyclopedia." .. key], 1, true), key .. " in:\n" .. text)
    end
    expect(text:find("1,200 - 1,300", 1, true), "his health")
    equal(Details(world):GetLinkRows()[2].Value:GetText(), world.L["interface.encyclopedia.chance"]:format("20"), "20%")
    equal(Details(world).Model.displayID, 2029, "his model")
    world.areaNames[1581] = "The Deadmines"
    equal(
        Encyclopedia(world).Describe:GetPlace(Details(world):GetShown()),
        "The Deadmines",
        "in his dungeon, not at its entrance"
    )

    expect(Details(world).BackButton:IsShown(), "Back, above him")
    equal(Details(world).BackButton.Text:GetText(), "Cruel Barb", "naming where it returns")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 5191, "back on the item")
    expect(not Details(world).BackButton:IsShown(), "nothing more to go back to")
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
    local row = Window(world):GetRows()[1]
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
    equal(Window(world):GetRows()[1].Subtitle:GetText(), "Westfall", "its starter's zone")
    Encyclopedia(world):Open("quest", 7621)
    local text = Details(world):GetText()
    for _, line in ipairs({ world.L["interface.encyclopedia.facts.questType"], "Priest", "Westfall" }) do
        expect(text:find(line, 1, true), line .. " in:\n" .. text)
    end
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

test("a marker's Left Click opens its entry, its Right Click removes the markers", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 234)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local marker
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedEncyclopediaPinTemplate" then
            marker = pin
        end
    end
    assert(marker, "a marker")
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

test("portraits sit in the Adventure Guide's ring, markers too, their tooltip as the game's pins", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", 639)
    local header = Details(world).IconButton
    expect(header.Ring:IsShown() and not header.Border:IsShown(), "a portrait in its ring")
    Encyclopedia(world):Open("item", 5191)
    expect(header.Border:IsShown() and not header.Ring:IsShown(), "an item in its border")

    Encyclopedia(world):Open("object", 1617)
    world:ClickFrame(Encyclopedia(world).Places:GetRows()[1])
    local marker
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedEncyclopediaPinTemplate" then
            marker = pin
        end
    end
    assert(marker, "a marker")
    expect(marker.Ring:IsShown(), "in the ring, as the game's pins")
    marker:OnMouseEnter()
    equal(world.tooltip, "Silverleaf", "its name")
    expect(
        table.concat(world.tooltipLines, "\n"):find(world.L["interface.encyclopedia.pinRemove"], 1, true),
        "what clicks do"
    )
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
            if text == world.L["interface.encyclopedia.facts.requiredLevel"] then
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
    equal(model.portraitZoom, 0, "not a portrait's close framing")
    local distance = model.camDistanceScale
    model:RunScript("OnMouseWheel", 1)
    expect(model.camDistanceScale < distance, "zoomed in")
    model:RunScript("OnMouseWheel", -1)
    model:RunScript("OnMouseWheel", -1)
    expect(model.camDistanceScale > distance, "zoomed out")
    expect(not model:GetScript("OnUpdate"), "no work every frame while left alone")
    model:RunScript("OnMouseDown", "LeftButton")
    expect(model:GetScript("OnUpdate"), "turned while dragged")
    model:RunScript("OnMouseUp", "LeftButton")
    expect(not model:GetScript("OnUpdate"), "until let go")
end)

test("Up and Down in the search box move through the results, showing each", function(world)
    Open(world)
    Search(world, "westfall")
    Window(world).SearchBox:RunScript("OnKeyDown", "DOWN")
    local first = Details(world):GetShown()
    expect(first, "the first shown")
    Window(world).SearchBox:RunScript("OnKeyDown", "DOWN")
    expect(Details(world):GetShown().id ~= first.id, "the next one")
    Window(world).SearchBox:RunScript("OnKeyDown", "UP")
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

    equal(sources:Get("item", 1251).links.createdBy[1].id, 3275, "an item made by a recipe")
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

    Encyclopedia(world).Data.NAMES = Lines({ "k6\tGivre" })
    sources:ClearCache()
    equal(sources:Get("spell", 116).skillName, "Givre", "its skill line in French")
end)

test("spells are found by the client's names, every rank in one entry, their skill lines under them", function(world)
    Open(world)
    equal(Search(world, "frostbolt"), "spell:116 spell:6000 item:3090", "a spell per skill line, then the book")
    equal(table.concat(Window(world):GetResults()[1].ids, ","), "116,205", "its ranks in one entry")
    local rows = Window(world):GetRows()
    equal(rows[1].Subtitle:GetText(), "Frost", "its skill line under it")
    equal(rows[2].Subtitle:GetText(), "Pet - Water Elemental", "the other's")
    equal(rows[1].Icon.texture, 135846, "its icon")
    equal(rows[1].Border:IsShown(), true, "framed as items are")
    equal(Search(world, "linen bandage"), "item:1251 spell:3275", "a recipe after what it makes")
    equal(Window(world):GetRows()[2].Subtitle:GetText(), "First Aid", "a recipe's profession")
    local menu = world:DropdownMenu(Window(world).Dropdown)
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
        "Khelden Bremen|Elwynn Forest|100c, Tome of Frostbolt|Other|, The Defias Brotherhood|Westfall|18",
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
        "Linen Bandage|First Aid|",
        "made by the recipe"
    )

    -- The cloth: the quest needing it, then the recipe and how many it needs.
    Encyclopedia(world):Open("item", 2589)
    text = Details(world):GetText()
    local requiredFor = text:find(world.L["interface.encyclopedia.sections.item.requiredFor"], 1, true)
    local reagentFor = text:find(world.L["interface.encyclopedia.sections.item.reagentFor"], 1, true)
    expect(requiredFor and reagentFor and requiredFor < reagentFor, "the quest first:\n" .. text)
    equal(
        SectionRows(world, world.L["interface.encyclopedia.sections.item.reagentFor"]),
        "The Defias Brotherhood|Westfall|18, Linen Bandage|First Aid|"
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

test("Wowhead link shows a spell's page", function(world)
    Open(world)
    Encyclopedia(world):Open("spell", 116)
    Window(world).WowheadButton:RunScript("OnClick", "LeftButton")
    local dialog = assert(world:Dialog(), "dialog shown")
    equal(
        dialog:GetEditBox():GetText(),
        world.L["interface.encyclopedia.wowhead.url"]:format("spell", 116),
        "the spell's page"
    )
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
    expect(books[3090], "and the Tome of Frostbolt")
    local teaches = {}
    for _, link in ipairs(database:Get("npc", 198).links.teaches) do
        teaches[link.id] = true
    end
    expect(teaches[116], "Khelden Bremen teaches Frostbolt")
    local taught = {}
    for _, link in ipairs(database:Get("item", 3090).links.teaches) do
        taught[link.id] = true
    end
    expect(taught[116], "the tome teaches it")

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
        expect(not key:find("providers", 1, true), "no entry among commands: " .. key)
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
    equal(picked, "interface.encyclopedia.providers.entries.item.2042", "the staff")
    equal(#keys, 1, "one entry")
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsShown(), "the journal opened")
    equal(Details(world):GetShown().id, 2042, "on the staff")
end)

test("the palette finds spells, named with their kind", function(world)
    UseData(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type("?frostbolt")
    for _ = 1, 20 do
        world:NextFrame()
    end
    local keys, picked = world.ns:GetFeature("interface", "palette").Window:GetResults()
    equal(picked, "interface.encyclopedia.providers.entries.spell.116", "the spell, every rank in one entry")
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
    Window(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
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
    Window(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 205, "the last rank once the level allows it")

    Encyclopedia(world):Open("spell", 6000)
    equal(#Details(world):GetRankRows(), 0, "no ranks for a spell alone")
    Encyclopedia(world):Open("npc", 198)
    ClickLink(world, "Frostbolt")
    equal(#Details(world):GetRankRows(), 2, "its ranks from a trainer's link too")
end)

test("the palette part can be turned off", function(world)
    UseData(world)
    world:Setting("interface.encyclopedia.palette"):SetValue(false)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    for _ = 1, 20 do
        world:NextFrame()
    end
    world:Type("?staff of")
    local keys = world.ns:GetFeature("interface", "palette").Window:GetResults()
    for _, key in ipairs(keys) do
        expect(not key:find("providers", 1, true), "no entries: " .. key)
    end
    expect(not Encyclopedia(world).Index:IsBuilding() and not Encyclopedia(world).Index:IsReady(), "no index built")
end)

-- The player's progress ---------------------------------------------------------

local IN_LOG_MARK = "Interface\\GossipFrame\\ActiveQuestIcon"
local CHECK_MARK = "Interface\\RaidFrame\\ReadyCheck-Ready"

-- A quest's mark on a frame of Describe:CreateFramedIcon: "new", "inLog" or "completed".
local function QuestMark(frame)
    local mark = frame.Mark
    expect(mark:IsShown(), "a quest's mark shown")
    if mark:GetAtlas() == "QuestNormal" then
        expect(not mark.desaturated, "the ! in color")
        return "new"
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
    for _, row in ipairs(Window(world):GetRows()) do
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
    Search(world, "warning")
    Window(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    local redraws = CountRedraws(world)
    world:AcceptQuest({ questID = 7621, title = "A Warning" })
    world:NextFrame()
    equal(QuestMark(Details(world).IconButton), "inLog", "accepted: the page")
    equal(QuestMark(Window(world):GetRows()[1]), "inLog", "and its row")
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
    local rows = Window(world):GetRows()
    equal(rows[1].entry.id, 116, "Frostbolt's ranks")
    expect(rows[1].Known:IsShown(), "a rank known: checked")
    expect(not rows[2].Known:IsShown(), "the water elemental's isn't")

    rows[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 205, "on its second rank")
    expect(not Details(world).IconButton.Known:IsShown(), "the second rank isn't known")
    expect(not Has(world, "interface.encyclopedia.facts.status"), "no status")
    local ranks = Details(world):GetRankRows()
    equal(ranks[1].Name:GetText(), "Rank 1 " .. Encyclopedia(world).Describe.CHECK_TEXT, "the first rank checked")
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
    Open(world)
    Encyclopedia(world):Open("quest", 7621)
    local redraws = CountRedraws(world)
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    world:AcceptQuest({ questID = 7621, title = "A Warning" })
    world:NextFrame()
    equal(redraws.count, 0, "nothing drawn")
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

local function OpenWithFactionQuests(world)
    UseFactionQuests(world)
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
    for _ = 1, 20 do
        world:NextFrame()
    end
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
    for _, row in ipairs(Window(world):GetRows()) do
        table.insert(rows, Crest(row))
    end
    return table.concat(rows, " ")
end

test("the other faction's quests come after the player's, bearing their faction's crest", function(world)
    OpenWithFactionQuests(world)
    world.player.faction = "Alliance"
    equal(ResultCrests(world, "defias brotherhood"), "155 166 9166:H", "the Alliance's first")
    world.player.faction = "Horde"
    equal(ResultCrests(world, "defias brotherhood"), "155 9166 166:A", "the Horde's first")
    local row = Window(world):GetRows()[3]
    equal(row.Value:GetText() .. row.Note:GetText(), "", "in place of its level")
    equal(Window(world):GetRows()[2].Value:GetText(), "22", "the Horde's keeps its level")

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

test("the palette names a quest of the other faction after its crest", function(world)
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
        "interface.encyclopedia.providers.entries.quest.155 interface.encyclopedia.providers.entries.quest.166"
            .. " interface.encyclopedia.providers.entries.quest.9166",
        "the Alliance's first"
    )
    local quest = world.L["interface.encyclopedia.kinds.quest"]
    local labels = {}
    for _, fontString in ipairs(world.fontStrings) do
        if fontString:IsVisible() and fontString.text then
            labels[fontString.text] = (labels[fontString.text] or 0) + 1
        end
    end
    equal(labels["|A:" .. CRESTS.H .. ":14:14|a " .. quest], 1, "the Horde's after its crest")
    equal(labels[quest], 2, "the others by their kind alone")
end)

-- Quest chains ------------------------------------------------------------------

-- A quest line in the generated format, in Westfall (5): fields 10 to 12
-- (previous, previousAny, next), 19 and 20 (unlocks, classes).
local function ChainQuest(id, name, level, side, links)
    local fields = { tostring(id), name, tostring(level), "1", side, "n234", "n234", "Do it." }
    fields[10], fields[11], fields[12] = links.previous or "", links.previousAny or "", links["next"] or ""
    fields[14] = "5"
    fields[19], fields[20] = links.unlocks or "", links.classes or ""
    for index = 9, 20 do
        fields[index] = fields[index] or ""
    end
    return table.concat(fields, "\t")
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
    UseChains(world)
    world.player.faction = faction or "Alliance"
    world.player.class = class or "WARRIOR"
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
    for _ = 1, 20 do
        world:NextFrame()
    end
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

test("a quest's page shows the quests before and after it, and where it sits", function(world)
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
    equal(Details(world):GetChainRows()[4].Value:GetText(), "9", "each its level")

    -- From its first quest, the chain goes on through what each opens (no next).
    Encyclopedia(world):Open("quest", 1001)
    equal(
        ChainNames(world),
        "after: Webwood Egg, Tenaron's Summons, Crown of the Earth, Crown of the Earth",
        "nothing before it"
    )
    expect(Details(world):GetText():find(ChainPart(world, 1, 5), 1, true), "1 of 5")
end)

test("a quest of the chain opens it, Back returning", function(world)
    OpenChains(world)
    Encyclopedia(world):Open("quest", 1004)
    Details(world):GetChainRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 1001, "the first quest")
    Details(world).BackButton:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, 1004, "back")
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
    equal(QuestMark(Details(world):GetChainRows()[3]), "new", "not started")
    world:AcceptQuest({ questID = 1003, title = "Tenaron's Summons" })
    world:NextFrame()
    equal(QuestMark(Details(world):GetChainRows()[3]), "inLog", "accepted")
    world:TurnInQuest(1003)
    world:NextFrame()
    equal(QuestMark(Details(world):GetChainRows()[3]), "completed", "turned in")
end)
