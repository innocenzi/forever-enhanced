-- The encyclopedia's hunter pets: a tameable beast's page says what it eats, what it
-- teaches once tamed and what its family learns; a pet ability's page, the beasts to tame
-- for that rank and the families learning it; from our database's PETS, PETSPELLS and
-- FAMILIES. The Pets tab, a hunter's: a zone's beasts by family, searched and filtered.

local KEY = "CTRL-J"
local BINDING = "FOREVERENHANCED_ENCYCLOPEDIA"

local WINTER_WOLF, TRACKER_WOLF, PILLAGER, FOX = 1131, 1138, 589, 250868
local BITE, BITE_2, DASH, CLAW, FROSTBOLT = 17253, 17255, 23099, 16827, 116
local WOLF, CAT, FOX_FAMILY = 1, 2, 319
local FASTER_ATTACK_5, FASTER_ATTACK_7 = 1263107, 1263110

local function Encyclopedia(world)
    return world.ns:GetFeature("interface", "encyclopedia")
end

local function PetData(world)
    return Encyclopedia(world).PetData
end

local function Details(world)
    return Encyclopedia(world).Details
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

-- An NPCS line (database.lua): its levels, its creature type and family, where it is
-- (Elwynn Forest, the fake client's map 1, unless `mapID`) and its rank (4: rare).
-- `spot`: where it stands on its map, "x,y" (45,43 by default).
local function NPC(id, name, level, creatureType, family, mapID, rank, spot)
    mapID = tostring(mapID or 1)
    local fields = { tostring(id), name, "", tostring(level), tostring(level + 1), tostring(rank or 0), mapID }
    fields[8] = mapID .. "@" .. (spot or "45,43")
    fields[16], fields[17] = tostring(creatureType), family and tostring(family)
    return Line(fields, 17)
end

-- Two wolves, a humanoid and one of Forever's own foxes (on Elwynn Forest: the tracker at
-- 80,80, the fox at 20,20, the others at 45,43); Bite's two ranks and Dash on the
-- wolves' line, Claw on the cats' (who learn Bite too), a mage's spell. The Winter Wolf's
-- pet attacks every 1.30 s (Faster Attack V), the tracker's every 2.00 s, the fox's unknown.
local function UseData(world)
    local data = Encyclopedia(world).Data
    data.ITEMS, data.QUESTS, data.OBJECTS = "", "", ""
    data.NPCS = Lines({
        NPC(PILLAGER, "Defias Pillager", 14, 7),
        NPC(WINTER_WOLF, "Winter Wolf", 7, 1, WOLF),
        NPC(TRACKER_WOLF, "Snow Tracker Wolf", 6, 1, WOLF, nil, nil, "80,80"),
        NPC(FOX, "Vuldren", 12, 1, FOX_FAMILY, nil, nil, "20,20"),
    })
    data.SPELLS = Lines({
        FROSTBOLT .. "\t6\t128\t4",
        CLAW .. "\t209\t\t1",
        BITE .. "\t208\t\t1",
        BITE_2 .. "\t208\t\t8",
        DASH .. "\t208\t\t30",
    })
    data.SKILLS = Lines({ "6\tFrost", "208\tPet - Wolf", "209\tPet - Cat" })
    data.NAMES = nil
    data.PETS = Lines({
        WINTER_WOLF .. "\t" .. WOLF .. "\t" .. BITE_2 .. "\t1300\t" .. FASTER_ATTACK_5,
        TRACKER_WOLF .. "\t" .. WOLF .. "\t" .. BITE .. "," .. BITE_2 .. "\t2000\t",
        -- (one of Forever's own: what it teaches is unknown)
        FOX .. "\t" .. FOX_FAMILY .. "\t",
    })
    data.PETSPELLS = Lines({
        BITE .. "\t17254\t" .. TRACKER_WOLF,
        -- (by level: the tracker is the lower)
        BITE_2 .. "\t17256\t" .. TRACKER_WOLF .. "," .. WINTER_WOLF,
        DASH .. "\t23100\t",
    })
    data.FAMILIES = Lines({
        -- Wolves eat meat; cats, meat and fish. Foxes: fruit and bread, no stats.
        WOLF .. "\t208\t1\t0\t5\t0\t" .. BITE .. "," .. DASH,
        CAT .. "\t209\t3\t-2\t0\t10\t" .. CLAW .. "," .. BITE,
        FOX_FAMILY .. "\t3016\t40\t\t\t\t",
    })
    world.creatureFamilies[WOLF], world.creatureFamilies[CAT] = "Wolf", "Cat"
    local names = { [BITE] = "Bite", [BITE_2] = "Bite", [DASH] = "Dash", [CLAW] = "Claw", [FROSTBOLT] = "Frostbolt" }
    names[FASTER_ATTACK_5], names[FASTER_ATTACK_7] = "Faster Attack V", "Faster Attack VII"
    for spellID, name in pairs(names) do
        world.spellNames[spellID] = name
    end
    world.spellSubtexts[BITE], world.spellSubtexts[BITE_2] = "Rank 1", "Rank 2"
    world.spellSubtexts[DASH], world.spellSubtexts[CLAW] = "Rank 1", "Rank 1"
    Encyclopedia(world).Sources:Changed()
end

-- Opens the window with the data above, its index built.
local function Open(world)
    UseData(world)
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
    for _ = 1, 20 do
        world:NextFrame()
    end
    expect(Encyclopedia(world).Index:IsReady(), "index built")
end

local function Text(world, key)
    return world.L["interface.encyclopedia." .. key]
end

local function Shows(world, text)
    return Details(world):GetText():find(text, 1, true) ~= nil
end

-- Whether the page shows the fact `label` with `value`.
local function HasFact(world, label, value)
    return Shows(world, label .. "\n" .. value)
end

-- The page's link rows: "name|subtitle|value, ...".
local function Rows(world)
    local rows = {}
    for _, row in ipairs(Details(world):GetLinkRows()) do
        table.insert(rows, row.Name:GetText() .. "|" .. row.Subtitle:GetText() .. "|" .. row.Value:GetText())
    end
    return table.concat(rows, ", ")
end

local function IDs(links)
    local ids = {}
    for index, link in ipairs(links or {}) do
        ids[index] = link.kind .. ":" .. link.id
    end
    return table.concat(ids, ",")
end

-- Data --------------------------------------------------------------------------

test("pets' data: the beasts, what they teach, the pet spells and the families", function(world)
    UseData(world)
    local pets = PetData(world)
    expect(pets:IsAvailable(), "there with the database")
    equal(table.concat(pets:GetBeasts(), ","), WINTER_WOLF .. "," .. TRACKER_WOLF .. "," .. FOX, "every beast")
    equal(pets:GetBeast(TRACKER_WOLF).family, WOLF, "a beast's family")
    equal(table.concat(pets:GetBeast(TRACKER_WOLF).teaches, ","), BITE .. "," .. BITE_2, "what it teaches")
    equal(#pets:GetBeast(FOX).teaches, 0, "one of Forever's own teaches nothing known")
    equal(pets:GetBeast(WINTER_WOLF).speed, 1.3, "a pet's attack speed, in seconds")
    equal(pets:GetBeast(WINTER_WOLF).passive, FASTER_ATTACK_5, "the passive giving it")
    equal(pets:GetBeast(TRACKER_WOLF).passive, nil, "none at 2.00 s")
    equal(pets:GetBeast(FOX).speed, nil, "unknown for one of Forever's own")
    equal(pets:GetBeast(PILLAGER), nil, "another NPC is no beast")
    equal(pets:GetSpell(BITE_2).training, 17256, "a pet spell's training spell")
    equal(table.concat(pets:GetSpell(BITE_2).beasts, ","), TRACKER_WOLF .. "," .. WINTER_WOLF, "its beasts")
    equal(pets:GetSpell(FROSTBOLT), nil, "another spell is no pet's")
    local cat = pets:GetFamily(CAT)
    equal(table.concat(cat.foods, ","), "meat,fish", "what a family eats")
    equal(cat.health .. " " .. cat.armor .. " " .. cat.damage, "-2 0 10", "its health, armor and damage")
    equal(pets:GetFamily(FOX_FAMILY).damage, nil, "unknown for Forever's own")
    equal(table.concat(pets:GetFamily(FOX_FAMILY).foods, ","), "bread,fruit", "its diet known")
    equal(table.concat(pets:GetFamilies(), ","), WOLF .. "," .. CAT .. "," .. FOX_FAMILY, "every family")
    equal(table.concat(pets:GetFamiliesOfAbility(BITE), ","), WOLF .. "," .. CAT, "the families of an ability")
    equal(pets:GetFamily(99), nil, "no pet's family")
end)

test("a tameable beast's record says so, with what it teaches and what its family learns", function(world)
    UseData(world)
    local sources = Encyclopedia(world).Sources
    local wolf = sources:Get("npc", WINTER_WOLF)
    equal(wolf.name, "Winter Wolf", "our database's fields stand")
    equal(wolf.tameable, true, "tameable")
    equal(wolf.petFamily, WOLF, "its family")
    equal(IDs(wolf.links.tamedAbilities), "spell:" .. BITE_2, "the rank it teaches")
    equal(IDs(wolf.links.familyAbilities), "spell:" .. BITE .. ",spell:" .. DASH, "its family's abilities")
    local fox = sources:Get("npc", FOX)
    equal(fox.tameable, true, "one of Forever's own beasts too")
    equal(fox.links.tamedAbilities, nil, "teaching nothing known")
    local pillager = sources:Get("npc", PILLAGER)
    equal(pillager.tameable, nil, "another NPC isn't")
    equal(pillager.links.familyAbilities, nil, "and has no family")
end)

test("a pet spell's record names its training spell, its beasts and the families learning it", function(world)
    UseData(world)
    local sources = Encyclopedia(world).Sources
    local bite = sources:Get("spell", BITE_2)
    equal(bite.trainingSpell, 17256, "the hunter's copy of it")
    equal(table.concat(bite.petFamilies, ","), WOLF .. "," .. CAT, "the families of the ability, whatever the rank")
    equal(IDs(bite.links.tamedFrom), "npc:" .. TRACKER_WOLF .. ",npc:" .. WINTER_WOLF, "the beasts teaching this rank")
    local dash = sources:Get("spell", DASH)
    equal(dash.links.tamedFrom, nil, "an ability no beast teaches")
    equal(table.concat(dash.petFamilies, ","), tostring(WOLF), "still its family's")
    local frostbolt = sources:Get("spell", FROSTBOLT)
    equal(frostbolt.petFamilies, nil, "another spell has no family")
    equal(frostbolt.trainingSpell, nil, "nor a training spell")
end)

test("without pets in the database, pages are as before", function(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.PETS, data.PETSPELLS, data.FAMILIES = nil, nil, nil
    Encyclopedia(world).Sources:Changed()
    equal(PetData(world):IsAvailable(), false, "no pets")
    equal(Encyclopedia(world).Sources:Get("npc", WINTER_WOLF).tameable, nil, "a wolf like any NPC")
    equal(Encyclopedia(world).Sources:Get("spell", BITE).petFamilies, nil, "Bite like any spell")
end)

-- Pages -------------------------------------------------------------------------

test("a tameable beast's page: its diet, what it teaches once tamed, its family's abilities", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", TRACKER_WOLF)
    expect(HasFact(world, Text(world, "facts.diet"), Text(world, "pets.food.meat")), Details(world):GetText())
    expect(Shows(world, Text(world, "sections.npc.tamedAbilities")), "what it teaches")
    expect(Shows(world, Text(world, "sections.npc.familyAbilities")), "its family's abilities")
    equal(
        Rows(world),
        "Bite|Rank 1|, Bite|Rank 2|8, Bite|Rank 1|, Dash|Rank 1|30",
        "the ranks it teaches, then its family's abilities, each at the level it needs (past the first)"
    )
    Details(world):GetLinkRows()[2]:RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, BITE_2, "a rank's row opens it")
end)

test("a tameable beast's page: its pet's attack speed, with the passive giving it", function(world)
    Open(world)
    local label = Text(world, "facts.attackSpeed")
    Encyclopedia(world):Open("npc", WINTER_WOLF)
    expect(HasFact(world, label, "1.30 " .. PARENS_TEMPLATE:format("Faster Attack V")), Details(world):GetText())
    Encyclopedia(world):Open("npc", TRACKER_WOLF)
    expect(HasFact(world, label, "2.00"), "the usual speed, no passive")
    Encyclopedia(world):Open("npc", FOX)
    expect(not Shows(world, label), "unknown: not said")
    Encyclopedia(world):Open("npc", PILLAGER)
    expect(not Shows(world, label), "nor for another NPC")
end)

test("a beast of Forever's own: its diet, no abilities; another NPC: neither", function(world)
    Open(world)
    Encyclopedia(world):Open("npc", FOX)
    local diet = Text(world, "pets.food.bread") .. ", " .. Text(world, "pets.food.fruit")
    expect(HasFact(world, Text(world, "facts.diet"), diet), Details(world):GetText())
    expect(not Shows(world, Text(world, "sections.npc.tamedAbilities")), "nothing it teaches")
    expect(not Shows(world, Text(world, "sections.npc.familyAbilities")), "no ability of its family's")

    Encyclopedia(world):Open("npc", PILLAGER)
    expect(not Shows(world, Text(world, "facts.diet")), "no diet for a humanoid")
    expect(not Shows(world, Text(world, "sections.npc.familyAbilities")), "nor abilities")
end)

test("a pet ability's page: the families learning it, the beasts to tame for that rank", function(world)
    Open(world)
    Encyclopedia(world):Open("spell", BITE_2)
    expect(HasFact(world, Text(world, "facts.petFamilies"), "Cat, Wolf"), Details(world):GetText())
    expect(not Shows(world, Text(world, "facts.skillLine")), "its families, not its one skill line")
    expect(Shows(world, Text(world, "sections.spell.tamedFrom")), "the beasts to tame")
    local rows = {}
    for _, row in ipairs(Details(world):GetLinkRows()) do
        table.insert(rows, row.Name:GetText())
    end
    equal(table.concat(rows, ", "), "Snow Tracker Wolf, Winter Wolf", "its beasts, by level")

    Encyclopedia(world):Open("spell", FROSTBOLT)
    expect(HasFact(world, Text(world, "facts.skillLine"), "Frost"), "another spell keeps its skill line")
    expect(not Shows(world, Text(world, "facts.petFamilies")), "and has no family")
end)

-- The generated data ------------------------------------------------------------

test("the generated database's pets: a wolf teaching Bite, the families' diets, Forever's foxes", function(world)
    expect(Encyclopedia(world).Database:HasSpells(), "the data lists spells")
    local pets = PetData(world)
    expect(pets:IsAvailable(), "the data lists pets")
    local wolf = assert(pets:GetBeast(WINTER_WOLF), "Winter Wolf")
    equal(wolf.family, WOLF, "a wolf")
    equal(table.concat(wolf.teaches, ","), tostring(BITE), "teaching Bite's first rank")
    local bite = assert(pets:GetSpell(BITE), "Bite")
    equal(bite.training, 17254, "its training spell")
    local found = false
    for _, npcID in ipairs(bite.beasts) do
        found = found or npcID == WINTER_WOLF
    end
    expect(found, "the wolf among Bite's beasts")
    equal(table.concat(pets:GetFamily(WOLF).foods, ","), "meat", "wolves eat meat")
    equal(table.concat(pets:GetFamily(CAT).foods, ","), "meat,fish", "cats, meat and fish")
    local vuldren = assert(pets:GetBeast(FOX), "Vuldren, one of Forever's own")
    equal(vuldren.family, FOX_FAMILY, "a fox")
    equal(#vuldren.teaches, 0, "teaching nothing known")
    local brokenTooth = assert(pets:GetBeast(2850), "Broken Tooth")
    equal(brokenTooth.speed, 1, "the fastest pet")
    equal(brokenTooth.passive, FASTER_ATTACK_7, "by Faster Attack VII")
    equal(pets:GetBeast(WINTER_WOLF).speed, 2, "a wolf of the usual speed")
    -- Every spell named is one of the encyclopedia's, every beast one of its NPCs.
    local database = Encyclopedia(world).Database
    for _, npcID in ipairs(pets:GetBeasts()) do
        expect(database:Get("npc", npcID), "beast " .. npcID .. " is an NPC of the database")
        for _, spellID in ipairs(pets:GetBeast(npcID).teaches) do
            expect(pets:GetSpell(spellID), "spell " .. spellID .. " taught by " .. npcID .. " is a pet spell")
        end
        local passive = pets:GetBeast(npcID).passive
        expect(not passive or database:Get("spell", passive), "passive of " .. npcID .. " is a spell of the database")
    end
    for _, familyID in ipairs(pets:GetFamilies()) do
        for _, spellID in ipairs(pets:GetFamily(familyID).abilities) do
            expect(database:Get("spell", spellID), "ability " .. spellID .. " of family " .. familyID)
        end
    end
end)

-- The Pets tab ------------------------------------------------------------------

local TIGER = 3121
local PETS_KEY = "CTRL-P"

local function Tab(world)
    return Encyclopedia(world).PetsTab
end

local function Window(world)
    return Encyclopedia(world).Window
end

-- The data above and a rare tiger in Durotar (the fake client's map 2, on another
-- continent), teaching Claw; the fox family named.
local function UseTabData(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.NPCS = data.NPCS .. "\n" .. NPC(TIGER, "Durotar Tiger", 20, 1, CAT, 2, 4)
    data.PETS = data.PETS .. "\n" .. TIGER .. "\t" .. CAT .. "\t" .. CLAW .. "\t1000\t" .. FASTER_ATTACK_7
    data.PETSPELLS = data.PETSPELLS .. "\n" .. CLAW .. "\t2980\t" .. TIGER
    world.creatureFamilies[FOX_FAMILY] = "Fox"
    Encyclopedia(world).Sources:Changed()
end

-- A hunter, the window opened on the Pets tab, its catalog built.
local function ShowTab(world)
    UseTabData(world)
    world.player.class = "HUNTER"
    Window(world):Open(nil, nil, nil, false, "pets")
    for _ = 1, 5 do
        world:NextFrame()
    end
end

-- The list: labels as [family count], beasts by their ID.
local function Listed(world)
    local items = {}
    for _, item in ipairs(Tab(world):GetItems()) do
        if item.label then
            table.insert(items, ("[%s %d]"):format(item.text, item.count))
        else
            table.insert(items, tostring(item.id))
        end
    end
    return table.concat(items, " ")
end

-- The list's row of the beast `npcID`.
local function Row(world, npcID)
    for _, row in ipairs(Tab(world):GetRows()) do
        if row.entry and row.entry.id == npcID then
            return row
        end
    end
    error("no row for " .. npcID)
end

local function Search(world, text)
    Tab(world).SearchBox:SetText(text)
    world:NextFrame()
end

local function Entry(world, menu, text)
    return assert(world:MenuEntry(menu, text), "no entry " .. tostring(text))
end

-- Clicks an entry of the filter dropdown (`submenu`: the submenu it's in).
local function ClickFilter(world, text, submenu)
    local dropdown = Tab(world).FilterDropdown
    local menu = world:DropdownMenu(dropdown)
    if submenu then
        menu = Entry(world, menu, submenu).children
    end
    world:PickDropdownEntry(dropdown, Entry(world, menu, text))
end

local function Scope(world, text, count)
    return text .. " " .. PARENS_TEMPLATE:format(count)
end

local ELWYNN = "[Fox 1] 250868 [Wolf 2] 1138 1131"

test("the Pets tab is a hunter's, with its setting on", function(world)
    UseTabData(world)
    equal(Tab(world):IsAvailable(), false, "not a mage's")
    Window(world):Open(nil, nil, nil, false, "pets")
    expect(not Window(world):IsTabShown("pets"), "another tab shown")
    Window(world):Close()

    world.player.class = "HUNTER"
    equal(Tab(world):IsAvailable(), true, "a hunter's")
    equal(Tab(world):title(), PETS, "named as the game names pets")
    Window(world):Open(nil, nil, nil, false, "pets")
    expect(Window(world):IsTabShown("pets"), "shown")

    world:Setting("interface.encyclopedia.pets"):SetValue(false)
    equal(Tab(world):IsAvailable(), false, "gone with its setting")
    expect(not Window(world):IsTabShown("pets"), "another tab shown")
    equal(Encyclopedia(world):GetCharacterStore().pets.scope, "zone", "its state kept")
end)

test("the tab lists the current zone's beasts by family, by level, what each teaches on its row", function(world)
    UseTabData(world)
    world.player.class = "HUNTER"
    Window(world):Open(nil, nil, nil, false, "pets")
    equal(Tab(world):GetListStatus(), Text(world, "loading"), "loading as it first shows")
    equal(Tab(world).ScopeDropdown:GetText(), "Elwynn Forest", "the zone named meanwhile")
    for _ = 1, 5 do
        world:NextFrame()
    end
    equal(Tab(world):GetListStatus(), nil, "listed")
    equal(Listed(world), ELWYNN, "families by name, their beasts by level")
    equal(Tab(world).ScopeDropdown:GetText(), Scope(world, "Elwynn Forest", 3), "the zone and its count")
    local tracker = Row(world, TRACKER_WOLF)
    equal(tracker.Name:GetText(), "Snow Tracker Wolf", "its name")
    equal(tracker.Value:GetText(), "6-7", "its levels")
    local line = Text(world, "petsTab.speed"):format("2.00") .. ", Bite (Rank 1), Bite (Rank 2)"
    equal(tracker.Subtitle:GetText(), line, "its pet's attack speed, the ranks it teaches")
    expect(Row(world, FOX).Subtitle:GetText() ~= "", "a beast teaching nothing known: where it is")
    equal(Window(world):GetPicked(), nil, "none picked at first")

    tracker:RunScript("OnEnter")
    equal(world.tooltip, "Snow Tracker Wolf", "a row's tooltip: the beast")
    equal(world.tooltipLines[1], line, "and its grey line, whole")
end)

test("picking a beast shows its page, shown again the next time", function(world)
    ShowTab(world)
    Row(world, WINTER_WOLF):RunScript("OnClick", "LeftButton")
    equal(Details(world):GetShown().id, WINTER_WOLF, "its page")
    expect(Shows(world, Text(world, "sections.npc.tamedAbilities")), "what it teaches")
    equal(Encyclopedia(world):GetCharacterStore().pets.picked, WINTER_WOLF, "saved")
end)

test("the tab opens on the beast picked last", function(world)
    UseTabData(world)
    Encyclopedia(world):GetCharacterStore().pets = { picked = TRACKER_WOLF }
    world.player.class = "HUNTER"
    Window(world):Open(nil, nil, nil, false, "pets")
    equal(Details(world):GetShown().id, TRACKER_WOLF, "the beast shown last")
end)

test("the scope: the current zone following the player, everywhere, a zone picked", function(world)
    ShowTab(world)
    local dropdown = Tab(world).ScopeDropdown
    local menu = world:DropdownMenu(dropdown)
    equal(menu[1].text, Scope(world, Text(world, "scope.zone"), 3), "the current zone first")
    expect(menu[1].isSelected(), "picked")
    equal(menu[2].text, Scope(world, Text(world, "scope.everywhere"), 4), "then everywhere")
    equal(menu[3].kind, "divider", "then the continents")
    equal(menu[4].text, "Eastern Kingdoms", "a continent")
    equal(menu[4].children[1].text, Scope(world, "Elwynn Forest", 3), "its zones with beasts")
    equal(menu[5].children[1].text, Scope(world, "Durotar", 1), "another continent's")

    world:PickDropdownEntry(dropdown, menu[2])
    equal(Listed(world), "[Cat 1] 3121 " .. ELWYNN, "everywhere: every beast")
    equal(dropdown:GetText(), Scope(world, Text(world, "scope.everywhere"), 4), "named")
    equal(Row(world, TIGER).Note:GetText(), Text(world, "rank.4"), "a rare beast says so")

    world:PickDropdownEntry(dropdown, world:DropdownMenu(dropdown)[5].children[1])
    equal(Listed(world), "[Cat 1] 3121", "a zone picked")
    world:StandAt(500, 500, 1)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    world:StandAt(0, 0, 0)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    equal(Listed(world), "[Cat 1] 3121", "kept wherever the player goes")
    equal(Encyclopedia(world):GetCharacterStore().pets.id, 2, "saved")

    world:PickDropdownEntry(dropdown, world:DropdownMenu(dropdown)[1])
    equal(Listed(world), ELWYNN, "the current zone again")
    world:StandAt(500, 500, 1)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    equal(Listed(world), "[Cat 1] 3121", "Durotar's at once")
    equal(dropdown:GetText(), Scope(world, "Durotar", 1), "named")
end)

test("the search finds beasts by name, family and the abilities they teach", function(world)
    ShowTab(world)
    Search(world, "tracker")
    equal(Listed(world), "[Wolf 1] 1138", "by name")
    equal(Tab(world).ScopeDropdown:GetText(), Scope(world, "Elwynn Forest", 1), "the count following")
    Search(world, "fox")
    equal(Listed(world), "[Fox 1] 250868", "by family")
    Search(world, "bite")
    equal(Listed(world), "[Wolf 2] 1138 1131", "by an ability taught")
    Search(world, "claw")
    equal(Listed(world), "", "not in this zone")
    equal(Tab(world):GetListStatus(), Text(world, "petsTab.noBeasts"), "said so")
    equal(world:DropdownMenu(Tab(world).ScopeDropdown)[2].text, Scope(world, Text(world, "scope.everywhere"), 1), "")
    Search(world, "")
    equal(Listed(world), ELWYNN, "all of them again")
end)

test("the filters: tameable at my level, teaching an ability, rare, families", function(world)
    ShowTab(world)
    local dropdown = Tab(world).ScopeDropdown
    world:PickDropdownEntry(dropdown, world:DropdownMenu(dropdown)[2])
    local ALL = "[Cat 1] 3121 " .. ELWYNN

    -- (a hunter of level 12: the tiger is 20)
    ClickFilter(world, Text(world, "petsTab.filters.level"))
    equal(Listed(world), ELWYNN, "those of my level")
    world:LevelUp(20)
    world:NextFrame()
    equal(Listed(world), ALL, "the tiger at its level")
    ClickFilter(world, Text(world, "petsTab.filters.level"))

    ClickFilter(world, Text(world, "petsTab.filters.teaches"))
    equal(Listed(world), "[Cat 1] 3121 [Wolf 2] 1138 1131", "those teaching an ability")
    ClickFilter(world, Text(world, "petsTab.filters.rare"))
    equal(Listed(world), "[Cat 1] 3121", "the rare ones among them")
    expect(Tab(world).FilterDropdown.ResetButton:IsShown(), "the reset button shown")
    Tab(world).FilterDropdown.ResetButton:RunScript("OnClick", "LeftButton")
    equal(Listed(world), ALL, "reset")

    local families = Text(world, "petsTab.families")
    ClickFilter(world, "Wolf", families)
    equal(Listed(world), "[Cat 1] 3121 [Fox 1] 250868", "a family left out")
    equal(world:DropdownMenu(dropdown)[2].text, Scope(world, Text(world, "scope.everywhere"), 2), "the counts too")
    ClickFilter(world, UNCHECK_ALL, families)
    equal(Listed(world), "", "none")
    ClickFilter(world, "Cat", families)
    equal(Listed(world), "[Cat 1] 3121", "one family alone")
    ClickFilter(world, CHECK_ALL, families)
    equal(Listed(world), ALL, "all again")
    equal(Encyclopedia(world).PetsTab.State:IsDefault(), true, "the defaults")
end)

test("Sort By orders each family's beasts by level, name or attack speed, kept by the reset", function(world)
    ShowTab(world)
    local speed = Text(world, "facts.attackSpeed")
    ClickFilter(world, speed, RAID_FRAME_SORT_LABEL)
    equal(Listed(world), "[Fox 1] 250868 [Wolf 2] 1131 1138", "the fastest first, families kept")
    equal(Encyclopedia(world):GetCharacterStore().pets.sort, "speed", "saved")
    local sorts = Entry(world, world:DropdownMenu(Tab(world).FilterDropdown), RAID_FRAME_SORT_LABEL).children
    expect(Entry(world, sorts, speed).isSelected(), "the order picked is checked")
    expect(not Entry(world, sorts, LEVEL).isSelected(), "the others aren't")
    expect(not Tab(world).FilterDropdown.ResetButton:IsShown(), "no filter to reset")

    ClickFilter(world, Text(world, "petsTab.filters.teaches"))
    Tab(world).FilterDropdown.ResetButton:RunScript("OnClick", "LeftButton")
    equal(Listed(world), "[Fox 1] 250868 [Wolf 2] 1131 1138", "the reset leaves the order")

    ClickFilter(world, NAME, RAID_FRAME_SORT_LABEL)
    equal(Listed(world), "[Fox 1] 250868 [Wolf 2] 1138 1131", "by name")
    ClickFilter(world, LEVEL, RAID_FRAME_SORT_LABEL)
    equal(Listed(world), ELWYNN, "by level again")
end)

test("a family folds, saved; a search looks into it", function(world)
    ShowTab(world)
    -- (the rows: the foxes' label, the fox, the wolves' label)
    Tab(world):GetRows()[3]:RunScript("OnClick", "LeftButton")
    equal(Listed(world), "[Fox 1] 250868 [Wolf 2]", "folded, its count kept")
    equal(Encyclopedia(world):GetCharacterStore().pets.folded[WOLF], true, "saved")
    Search(world, "winter")
    equal(Listed(world), "[Wolf 1] 1131", "searched all the same")
end)

test("the Pets tab's key and the palette's Hunter pets open it, on a hunter", function(world)
    UseTabData(world)
    local binding = Encyclopedia(world).PETS_BINDING
    equal(world.env["BINDING_NAME_" .. binding], Text(world, "petsBinding"), "binding name")
    world:Bind(PETS_KEY, binding)
    world:PressKey(PETS_KEY)
    expect(not Window(world):IsShown(), "nothing on a mage")

    local palette = world.ns:GetFeature("interface", "palette")
    local COMMAND = "interface.encyclopedia.commands.pets"
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type(world.L[COMMAND])
    for _, key in ipairs((palette.Window:GetResults())) do
        expect(key ~= "commands:" .. COMMAND, "no command on a mage")
    end
    world:PressKey("ESCAPE")

    world.player.class = "HUNTER"
    world:PressKey(PETS_KEY)
    expect(Window(world):IsTabShown("pets"), "opened on the tab")
    expect(world.focus == nil, "the keyboard left to the game")
    world:PressKey(PETS_KEY)
    expect(not Window(world):IsShown(), "closed from the tab")

    world:PressKey("CTRL-K")
    world:Type(world.L[COMMAND])
    local _, picked = palette.Window:GetResults()
    equal(picked, "commands:" .. COMMAND, "the command found")
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsTabShown("pets"), "opened by the palette")

    Window(world):Close()
    world:Setting("interface.encyclopedia.pets"):SetValue(false)
    world:PressKey(PETS_KEY)
    expect(not Window(world):IsShown(), "nothing while the tab is off")
end)

-- The wishlist ------------------------------------------------------------------

local function WishlistButton(world)
    return Window(world):GetActionButton("wishlist")
end

local function Wishlist(world)
    return Encyclopedia(world):GetCharacterStore().wishlist or {}
end

test("a tameable beast's page adds it to the wishlist: starred, filtered, saved with its spawns", function(world)
    ShowTab(world)
    Row(world, WINTER_WOLF):RunScript("OnClick", "LeftButton")
    local button = WishlistButton(world)
    expect(button:IsVisible(), "under a tameable beast's page")
    equal(button:GetText(), Text(world, "wishlist.add"), "to add it")
    expect(not Row(world, WINTER_WOLF).Favorite:IsShown(), "no star yet")
    local portrait = Encyclopedia(world).Details.IconButton.Favorite
    expect(not portrait:IsShown(), "nor on its page's portrait")

    button:RunScript("OnClick", "LeftButton")
    equal(button:GetText(), Text(world, "wishlist.remove"), "to remove it now")
    expect(Row(world, WINTER_WOLF).Favorite:IsShown(), "starred on its row")
    expect(portrait:IsShown(), "and on its page's portrait")
    expect(not Row(world, TRACKER_WOLF).Favorite:IsShown(), "not the others")
    local section = "[" .. Text(world, "petsTab.wishlist") .. " 1] 1131"
    equal(Listed(world), section .. " [Fox 1] 250868 [Wolf 1] 1138", "in a section on top, out of its family")
    local wished = Wishlist(world)[WINTER_WOLF]
    equal(wished.name, "Winter Wolf", "saved with its name")
    equal(#wished.points, 4, "and its spawn on the world")

    ClickFilter(world, Text(world, "petsTab.filters.wishlist"))
    equal(Listed(world), section, "the wishlist alone")
    button:RunScript("OnClick", "LeftButton")
    equal(Listed(world), "", "removed")
    equal(Wishlist(world)[WINTER_WOLF], nil, "forgotten")
    equal(button:GetText(), Text(world, "wishlist.add"), "to add it again")
    expect(not portrait:IsShown(), "its star gone")
end)

test("the Wishlist section lists the beasts wished for wherever they are, and folds", function(world)
    ShowTab(world)
    local Encyclopedia = Encyclopedia(world)
    Encyclopedia.Wishlist:Toggle(Encyclopedia.Sources:Get("npc", TIGER))
    local label = "[" .. Text(world, "petsTab.wishlist") .. " 1]"
    equal(Listed(world), label .. " " .. TIGER .. " " .. ELWYNN, "the Durotar tiger over Elwynn Forest's beasts")
    Search(world, "wolf")
    equal(Listed(world), "[Wolf 2] 1138 1131", "kept by the search like the others")
    Search(world, "")
    Tab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Listed(world), label .. " " .. ELWYNN, "folded")
    equal(Encyclopedia:GetCharacterStore().pets.folded[0], true, "saved")
end)

test("Sort By Proximity lists the nearest beasts first, their families too", function(world)
    ShowTab(world)
    world:StandAt(790, 790, 0)
    ClickFilter(world, TRACKER_SORT_PROXIMITY, RAID_FRAME_SORT_LABEL)
    equal(Listed(world), "[Wolf 2] 1138 1131 [Fox 1] 250868", "the tracker's spawn first, the fox's last")
    equal(Encyclopedia(world):GetCharacterStore().pets.sort, "proximity", "saved")
    world:StandAt(210, 210, 0)
    Window(world):Close()
    Window(world):Open(nil, nil, nil, false, "pets")
    equal(Listed(world), "[Fox 1] 250868 [Wolf 2] 1131 1138", "measured again as the tab shows")

    local dropdown = Tab(world).ScopeDropdown
    world:PickDropdownEntry(dropdown, world:DropdownMenu(dropdown)[2])
    equal(Listed(world), "[Fox 1] 250868 [Wolf 2] 1131 1138 [Cat 1] " .. TIGER, "one on another continent last")
end)

test("no wishlist button under other NPCs, nor on another class", function(world)
    ShowTab(world)
    Window(world):Open("npc", PILLAGER)
    expect(not WishlistButton(world):IsVisible(), "not a tameable beast")
    Window(world):Open("npc", WINTER_WOLF)
    expect(WishlistButton(world):IsVisible(), "a tameable beast")
    world.player.class = "MAGE"
    Window(world):Open("npc", WINTER_WOLF)
    expect(not WishlistButton(world):IsVisible(), "not on a mage")
end)

-- The pets owned ----------------------------------------------------------------

test("the beasts the hunter has pets of, active or stabled, are checked", function(world)
    ShowTab(world)
    local function Checked()
        local checked = {}
        for _, npcID in ipairs({ WINTER_WOLF, TRACKER_WOLF, FOX }) do
            if Row(world, npcID).Known:IsShown() then
                table.insert(checked, npcID)
            end
        end
        return table.concat(checked, " ")
    end
    equal(Checked(), "", "none yet")

    world:OpenStable({ WINTER_WOLF }, { FOX })
    equal(Checked(), WINTER_WOLF .. " " .. FOX, "the active pet and the stabled one, read at the stable")
    local section = "[" .. Text(world, "petsTab.owned") .. " 2] 1131 250868"
    equal(Listed(world), section .. " [Wolf 1] 1138", "in a section on top, out of their families")
    Row(world, WINTER_WOLF):RunScript("OnClick", "LeftButton")
    local portrait = Encyclopedia(world).Details.IconButton.Known
    expect(portrait:IsShown(), "on its page's portrait too")
    world:CloseStable()

    world:SetPet(("Creature-0-1-0-1-%d-0000000001"):format(TRACKER_WOLF))
    equal(Checked(), WINTER_WOLF .. " " .. FOX, "a Taming Rod's pet isn't counted (in no list)")
    world.stable.active = { WINTER_WOLF, TRACKER_WOLF }
    world:SetPet("Pet-0-1-1-1-1-0000000002")
    equal(Checked(), WINTER_WOLF .. " " .. TRACKER_WOLF .. " " .. FOX, "one tamed away from the stable added")

    world.stable.active = { TRACKER_WOLF }
    world:SetPet(nil)
    equal(Checked(), TRACKER_WOLF .. " " .. FOX, "an active one let go gone at once, the stabled one kept")
    expect(not portrait:IsShown(), "from the page too")
    world:OpenStable({ TRACKER_WOLF }, {})
    equal(Checked(), tostring(TRACKER_WOLF), "a stabled one let go gone at the stable")
    equal(Encyclopedia(world):GetCharacterStore().ownedPets[TRACKER_WOLF], "active", "saved")
    Tab(world):GetRows()[1]:RunScript("OnClick", "LeftButton")
    equal(Encyclopedia(world):GetCharacterStore().pets.folded[-1], true, "its section folds")
end)

test("a beast wished for takes its name and spawns again as the tab's catalog builds", function(world)
    Encyclopedia(world):GetCharacterStore().wishlist = {
        [WINTER_WOLF] = { name = "Old name", points = {} },
        [TRACKER_WOLF] = "not an entry",
    }
    ShowTab(world)
    local wishlist = Encyclopedia(world).Wishlist:GetAll()
    equal(wishlist[WINTER_WOLF].name, "Winter Wolf", "its name")
    equal(#wishlist[WINTER_WOLF].points, 4, "its spawns")
    equal(wishlist[TRACKER_WOLF], nil, "what isn't an entry dropped")
    expect(Row(world, WINTER_WOLF).Favorite:IsShown(), "starred")
end)

-- The wishlist's alerts ---------------------------------------------------------

-- A hunter wishing for the Winter Wolf, the data above loaded.
local function WishForWolf(world)
    UseTabData(world)
    world.player.class = "HUNTER"
    local Encyclopedia = Encyclopedia(world)
    Encyclopedia.Wishlist:Toggle(Encyclopedia.Sources:Get("npc", WINTER_WOLF))
end

-- A creature of `npcID` (its `spawn`-th), named `name`; returns its GUID.
local function Beast(world, npcID, spawn, name)
    local guid = ("Creature-0-1-0-1-%d-%010X"):format(npcID, spawn)
    world.unitNames[guid] = name
    world.hostile[guid] = true
    table.insert(world.nearbyUnits, guid)
    return guid
end

local function Count(list, value)
    local count = 0
    for _, item in ipairs(list) do
        count = count + (item == value and 1 or 0)
    end
    return count
end

test("beasts of the wishlist in view are said once, again only after none was seen for a while", function(world)
    WishForWolf(world)
    local seen = Text(world, "petAlerts.seen"):format("Winter Wolf")
    local first = Beast(world, WINTER_WOLF, 1, "Winter Wolf")
    world:ShowNamePlate(first)
    equal(Count(world.warnings, seen), 1, "said as its nameplate shows")
    equal(Count(world.sounds, "RAID_WARNING"), 0, "no sound for a common one")

    world:HideNamePlate(first)
    world:ShowNamePlate(first)
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 2, "Winter Wolf"))
    world:Mouseover(Beast(world, WINTER_WOLF, 3, "Winter Wolf"))
    equal(Count(world.warnings, seen), 1, "not again for the same one, nor others of the pack")

    world:Elapse(100)
    world:Target(first)
    world:Elapse(100)
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 4, "Winter Wolf"))
    equal(Count(world.warnings, seen), 1, "not while they keep being seen")
    world:Elapse(121)
    local rare = Beast(world, WINTER_WOLF, 5, "Winter Wolf")
    world:SetNPCClassification(rare, "rare")
    world:Target(rare)
    equal(Count(world.warnings, seen), 2, "again once none was seen for two minutes")
    equal(Count(world.sounds, "RAID_WARNING"), 1, "a rare one with the raid warning's sound")

    world:Elapse(121)
    world:ShowNamePlate(Beast(world, TRACKER_WOLF, 4, "Snow Tracker Wolf"))
    local dead = Beast(world, WINTER_WOLF, 5, "Winter Wolf")
    world.dead[dead] = true
    world:ShowNamePlate(dead)
    local tamed = Beast(world, WINTER_WOLF, 6, "Winter Wolf")
    world.playerControlled[tamed] = true
    world:ShowNamePlate(tamed)
    local secret = Beast(world, WINTER_WOLF, 7, "Winter Wolf")
    world.secretIdentities[secret] = true
    world:ShowNamePlate(secret)
    world:StandAt(0, 0, 0, 36)
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 8, "Winter Wolf"))
    equal(Count(world.warnings, seen), 2, "not another beast, a dead one, a pet, a secret GUID nor in an instance")
end)

test("a beast in view as it is added is said; no alert on another class or with the setting off", function(world)
    WishForWolf(world)
    local Encyclopedia = Encyclopedia(world)
    local record = Encyclopedia.Sources:Get("npc", WINTER_WOLF)
    Encyclopedia.Wishlist:Toggle(record)
    local seen = Text(world, "petAlerts.seen"):format("Winter Wolf")
    local first = Beast(world, WINTER_WOLF, 1, "Winter Wolf")
    world:SetNPCClassification(first, "rareelite")
    world:ShowNamePlate(first)
    equal(Count(world.warnings, seen), 0, "not on the wishlist")
    Encyclopedia.Wishlist:Toggle(record)
    equal(Count(world.warnings, seen), 1, "said as it is added")
    equal(Count(world.sounds, "RAID_WARNING"), 1, "a rare elite with a sound")

    world:Setting("interface.encyclopedia.petAlertsSound"):SetValue(false)
    world:Elapse(121)
    local second = Beast(world, WINTER_WOLF, 2, "Winter Wolf")
    world:SetNPCClassification(second, "rare")
    world:ShowNamePlate(second)
    equal(Count(world.warnings, seen), 2, "said")
    equal(Count(world.sounds, "RAID_WARNING"), 1, "without a sound")

    world:Setting("interface.encyclopedia.petAlerts"):SetValue(false)
    world:Elapse(121)
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 3, "Winter Wolf"))
    equal(Count(world.warnings, seen), 2, "nothing with the alerts off")
    world:Setting("interface.encyclopedia.petAlerts"):SetValue(true)
    equal(Count(world.warnings, seen), 3, "on again: those in view said once")
    world.player.class = "MAGE"
    world:Elapse(121)
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 4, "Winter Wolf"))
    equal(Count(world.warnings, seen), 3, "nothing on a mage")
end)

test("near a spawn of a beast of the wishlist, a chat line says so once", function(world)
    -- (the Winter Wolf stands at 45, 43 on Elwynn Forest: 450, 430 yards on its continent)
    world:StandAt(900, 900, 0)
    WishForWolf(world)
    local near = Text(world, "petAlerts.nearSpawn"):format("Winter Wolf")
    world:Elapse(2)
    equal(Count(world.prints, near), 0, "far from it")
    world:StandAt(500, 430, 0)
    world:Elapse(2)
    equal(Count(world.prints, near), 1, "said as the player comes near")
    world:StandAt(600, 430, 0)
    world:Elapse(2)
    world:StandAt(480, 430, 0)
    world:Elapse(2)
    equal(Count(world.prints, near), 1, "not again while around")
    world:StandAt(700, 430, 0)
    world:Elapse(2)
    world:StandAt(450, 450, 0)
    world:Elapse(2)
    equal(Count(world.prints, near), 2, "again once the player went far")

    world:StandAt(900, 900, 0)
    world:Elapse(2)
    world:Setting("interface.encyclopedia.petAlertsSpawns"):SetValue(false)
    world:StandAt(450, 430, 0)
    world:Elapse(2)
    equal(Count(world.prints, near), 2, "nothing with its setting off")
end)

-- The names Target by name's key looks for, "name (exact)" each, comma separated.
local function Looked(world)
    local names = {}
    for _, mob in ipairs(world.ns:GetFeature("combat", "targeting"):GetMobs()) do
        table.insert(names, mob.name .. (mob.exact and " (exact)" or ""))
    end
    return table.concat(names, ", ")
end

test("a beast of the wishlist seen is looked for by the targeting key, which finds it", function(world)
    WishForWolf(world)
    local Encyclopedia = Encyclopedia(world)
    Encyclopedia.Wishlist:Toggle(Encyclopedia.Sources:Get("npc", TIGER))
    world:Setting("combat.targeting.enabled"):SetValue(false)
    world:ShowNamePlate(Beast(world, TIGER, 1, "Durotar Tiger"))
    equal(Looked(world), "", "not with Target by name off")

    world:Setting("combat.targeting.enabled"):SetValue(true)
    local wolf = Beast(world, WINTER_WOLF, 2, "Winter Wolf")
    world:ShowNamePlate(wolf)
    equal(Looked(world), "Winter Wolf (exact)", "its whole name")
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 3, "Winter Wolf"))
    world:Elapse(121)
    world:EnterCombat()
    world:ShowNamePlate(Beast(world, TIGER, 4, "Durotar Tiger"))
    equal(Looked(world), "Winter Wolf (exact), Durotar Tiger (exact)", "each once, in combat too")
    world:LeaveCombat()

    world:Bind("T", world.ns:GetFeature("combat", "targeting").BINDING)
    world:PressKey("T")
    equal(world.target, wolf, "the key targets it")
    equal(world.raidTargets[wolf], 8, "with a skull")
end)

test("a beast of the wishlist tamed with Tame Beast leaves it, told by the stable's list", function(world)
    WishForWolf(world)
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 1, "Winter Wolf"))
    world.stable.active = { WINTER_WOLF }
    world:SetPet("Pet-0-1-1-1-1-0000000001")
    equal(Count(world.prints, Text(world, "wishlist.tamed"):format("Winter Wolf")), 1, "said in chat")
    expect(not Encyclopedia(world).Wishlist:IsWished(WINTER_WOLF), "off the wishlist")
    equal(Looked(world), "", "off the targeting key's list")
end)

test("a beast of the wishlist tamed with a Taming Rod leaves it, and the targeting key's list", function(world)
    WishForWolf(world)
    local Encyclopedia = Encyclopedia(world)
    Encyclopedia.Wishlist:Toggle(Encyclopedia.Sources:Get("npc", TIGER))
    local wolf = Beast(world, WINTER_WOLF, 1, "Winter Wolf")
    world:ShowNamePlate(wolf)
    world:ShowNamePlate(Beast(world, TIGER, 2, "Durotar Tiger"))
    local tamed = Text(world, "wishlist.tamed"):format("Winter Wolf")

    world:SetPet(wolf)
    equal(Count(world.prints, tamed), 1, "said in chat")
    expect(not Encyclopedia.Wishlist:IsWished(WINTER_WOLF), "off the wishlist")
    expect(Encyclopedia.Wishlist:IsWished(TIGER), "the other kept")
    equal(Looked(world), "Durotar Tiger (exact)", "off the targeting key's list")
    local seen = Text(world, "petAlerts.seen"):format("Winter Wolf")
    world:ShowNamePlate(Beast(world, WINTER_WOLF, 3, "Winter Wolf"))
    equal(Count(world.warnings, seen), 1, "another one isn't said")

    -- One tamed while the encyclopedia was off: read as it starts.
    world:SetPet(nil)
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    world:SetPet(Beast(world, TIGER, 4, "Durotar Tiger"))
    expect(Encyclopedia.Wishlist:IsWished(TIGER), "not while off")
    world:Setting("interface.encyclopedia.enabled"):SetValue(true)
    expect(not Encyclopedia.Wishlist:IsWished(TIGER), "once on")
    equal(Looked(world), "", "nothing left to look for")
end)

test("the generated database's beasts are listed by zone over frames", function(world)
    world.player.class = "HUNTER"
    Window(world):Open(nil, nil, nil, false, "pets")
    local frames = 0
    while Tab(world):GetListStatus() == Text(world, "loading") and frames < 500 do
        world:NextFrame()
        frames = frames + 1
    end
    expect(frames < 500, "built")
    local dropdown = Tab(world).ScopeDropdown
    world:PickDropdownEntry(dropdown, world:DropdownMenu(dropdown)[2])
    local beasts = 0
    for _, item in ipairs(Tab(world):GetItems()) do
        beasts = beasts + (item.label and 0 or 1)
    end
    equal(beasts, #PetData(world):GetBeasts(), "every beast listed everywhere")
    Search(world, Encyclopedia(world).Sources:Get("npc", WINTER_WOLF).name:lower())
    expect(Listed(world):find(tostring(WINTER_WOLF), 1, true), "the Winter Wolf found, in the client's language")
end)
