-- The encyclopedia's hunter pets: a tameable beast's page says what it eats, what it
-- teaches once tamed and what its family learns; a pet ability's page, the beasts to tame
-- for that rank and the families learning it; from our database's PETS, PETSPELLS and
-- FAMILIES.

local KEY = "CTRL-J"
local BINDING = "FOREVERENHANCED_ENCYCLOPEDIA"

local WINTER_WOLF, TRACKER_WOLF, PILLAGER, FOX = 1131, 1138, 589, 250868
local BITE, BITE_2, DASH, CLAW, FROSTBOLT = 17253, 17255, 23099, 16827, 116
local WOLF, CAT, FOX_FAMILY = 1, 2, 319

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

-- An NPCS line (database.lua): its levels, where it is (Elwynn Forest), its creature
-- type and family.
local function NPC(id, name, level, creatureType, family)
    local fields = { tostring(id), name, "", tostring(level), tostring(level + 1), "0", "1", "1@45,43" }
    fields[16], fields[17] = tostring(creatureType), family and tostring(family)
    return Line(fields, 17)
end

-- Two wolves, a humanoid and one of Forever's own foxes; Bite's two ranks and Dash on the
-- wolves' line, Claw on the cats' (who learn Bite too), a mage's spell.
local function UseData(world)
    local data = Encyclopedia(world).Data
    data.ITEMS, data.QUESTS, data.OBJECTS = "", "", ""
    data.NPCS = Lines({
        NPC(PILLAGER, "Defias Pillager", 14, 7),
        NPC(WINTER_WOLF, "Winter Wolf", 7, 1, WOLF),
        NPC(TRACKER_WOLF, "Snow Tracker Wolf", 6, 1, WOLF),
        NPC(FOX, "Vuldren", 12, 1, FOX_FAMILY),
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
        WINTER_WOLF .. "\t" .. WOLF .. "\t" .. BITE_2,
        TRACKER_WOLF .. "\t" .. WOLF .. "\t" .. BITE .. "," .. BITE_2,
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
    -- Every spell named is one of the encyclopedia's, every beast one of its NPCs.
    local database = Encyclopedia(world).Database
    for _, npcID in ipairs(pets:GetBeasts()) do
        expect(database:Get("npc", npcID), "beast " .. npcID .. " is an NPC of the database")
        for _, spellID in ipairs(pets:GetBeast(npcID).teaches) do
            expect(pets:GetSpell(spellID), "spell " .. spellID .. " taught by " .. npcID .. " is a pet spell")
        end
    end
    for _, familyID in ipairs(pets:GetFamilies()) do
        for _, spellID in ipairs(pets:GetFamily(familyID).abilities) do
            expect(database:Get("spell", spellID), "ability " .. spellID .. " of family " .. familyID)
        end
    end
end)
