-- Target by name: the key (a click binding of our secure button) runs a macro
-- targeting the mobs chosen in the command palette after "@": what's typed
-- by part of a name, an NPC the encyclopedia knows by its whole name. The
-- first mob of the list wins, and gets a skull ("mark"). Other plugins' NPCs
-- get the same actions. Targeting by name: tests/client/units.lua.

local BINDING = "CLICK ForeverEnhancedTargetButton:LeftButton"
local PALETTE_KEY = "CTRL-K"
-- The macro's last line with "mark" on.
local MARK = "\n/tm [harm,nodead] !8"

local function Targeting(world)
    return world.ns:GetFeature("combat", "targeting")
end

local function Palette(world)
    return world.ns:GetFeature("interface", "palette")
end

local function Encyclopedia(world)
    return world.ns:GetFeature("interface", "encyclopedia")
end

local function Lines(lines)
    return table.concat(lines, "\n")
end

-- A few NPCs in the encyclopedia's database (its generated format).
local function UseData(world)
    local data = Encyclopedia(world).Data
    data.NPCS = Lines({
        "300\tMottled Boar\t\t1\t2\t0\t1\t1@20,20\t\t\t\t\t0",
        "301\tElder Mottled Boar\t\t3\t4\t0\t1\t1@30,30\t\t\t\t\t0",
        "589\tDefias Pillager\t\t14\t15\t0\t5\t5@50,40\t\t\t\t\t0",
        "590\tDefias Thug\t\t14\t15\t0\t1\t1@50,50\t\t\t\t\t0",
    })
    data.ITEMS, data.QUESTS, data.OBJECTS, data.FOCI, data.SORTS = "", "", "", "", ""
    data.SPELLS, data.SKILLS, data.NAMES = nil, nil, nil
    Encyclopedia(world).Sources:Changed()
end

local function OpenPalette(world)
    world:Bind(PALETTE_KEY, Palette(world).BINDING)
    world:PressKey(PALETTE_KEY)
end

-- The palette opened on `text`, the encyclopedia's search done.
local function Search(world, text)
    OpenPalette(world)
    world:Type(text)
    for _ = 1, 30 do
        world:NextFrame()
    end
end

local function Results(world)
    return table.concat((Palette(world).Window:GetResults()), " ")
end

local function Enter(world)
    world:PressKey("ENTER")
    world:NextFrame()
end

-- The picked result's actions (the palette key again), by title.
local function ActionTitles(world)
    world:PressKey(PALETTE_KEY)
    return (Palette(world).Actions:GetTitles())
end

-- Runs the picked result's action titled `title`.
local function RunAction(world, title)
    local titles = ActionTitles(world)
    local index = tIndexOf(titles, title)
    expect(index, "an action " .. title)
    for _ = 2, index do
        world:PressKey("DOWN")
    end
    Enter(world)
end

local function Mobs(world)
    local listed = {}
    for _, mob in ipairs(Targeting(world):GetMobs()) do
        table.insert(listed, mob.name .. (mob.exact and " (exact)" or ""))
    end
    return table.concat(listed, ", ")
end

-- The macro skipping dead mobs (the default): the target cleared, then each
-- target line, the first one alone, the others only while there's none,
-- each followed by letting a dead one go.
local function Living(...)
    local lines = { "/cleartarget" }
    for _, line in ipairs({ ... }) do
        table.insert(lines, line)
        table.insert(lines, "/cleartarget [dead]")
    end
    return table.concat(lines, "\n")
end

local function Macro(world)
    local button = _G[Targeting(world).BUTTON_NAME]
    return button and button:GetAttribute("macrotext")
end

local function Press(world)
    world:Bind("T", BINDING)
    world:PressKey("T")
end

local function L(world, key)
    return world.L["combat.targeting." .. key]
end

-- Choose names, the button beside the feature's Enable checkbox in Options.
local function ClickChooseMobs(world)
    for _, category in ipairs(world.categories) do
        for _, item in ipairs(category.items) do
            if item.data and item.data.buttonText == L(world, "choose") then
                item.data.OnButtonClick()
                return
            end
        end
    end
    error("no Choose names button")
end

-- The key and its macro -------------------------------------------------------------------

test("names the key in the key bindings", function(world)
    equal(_G["BINDING_NAME_" .. BINDING], L(world, "binding"), "binding name")
end)

test("with no mob chosen and nothing targeted, the key says so", function(world)
    world:AddUnit("Mottled Boar")
    Press(world)
    equal(Macro(world), nil, "no macro")
    equal(world.target, nil, "nothing targeted")
    expect(not Palette(world).Window:IsShown(), "no palette")
    equal(world.errors[#world.errors], L(world, "noTarget"), "saying so")

    world:EnterCombat()
    Press(world)
    equal(world.errors[#world.errors], L(world, "noTarget"), "in combat too")
end)

test("with no mob chosen and something targeted, the key looks for it", function(world)
    local boar = world:AddUnit("Mottled Boar")
    world:Target(boar)
    Press(world)
    equal(Mobs(world), "Mottled Boar (exact)", "by its whole name")
    expect(not Palette(world).Window:IsShown(), "without opening the palette")
    equal(world.warnings[#world.warnings], L(world, "lookingFor"):format("Mottled Boar"), "saying so")

    world:Target(nil)
    Press(world)
    equal(world.target, boar, "then the key targets it")
end)

test("with no mob chosen and a player targeted, the key says there's no target", function(world)
    world:Target(world:AddPlayer("Varian", "Alliance", false))
    Press(world)
    equal(Mobs(world), "", "nothing chosen")
    expect(not Palette(world).Window:IsShown(), "no palette")
    equal(world.errors[#world.errors], L(world, "noTarget"), "saying so")
end)

test("with no mob chosen in combat, a target isn't looked for", function(world)
    world:Target(world:AddUnit("Mottled Boar"))
    world:EnterCombat()
    Press(world)
    equal(Mobs(world), "", "nothing chosen")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "saying why")
end)

test("the palette's Look for your current target replaces the mobs with the target", function(world)
    local COMMAND = "commands:combat.targeting.commands.lookForTarget"
    Targeting(world):Target("boar", false)
    Targeting(world):Add("Defias", false)
    Search(world, L(world, "commands.lookForTarget"))
    expect(not Results(world):find(COMMAND, 1, true), "not offered with no target")
    world:PressKey("ESCAPE")

    local thug = world:AddUnit("Defias Thug")
    world:Target(thug)
    Search(world, L(world, "commands.lookForTarget"))
    equal(select(2, Palette(world).Window:GetResults()), COMMAND, "offered")
    Enter(world)
    equal(Mobs(world), "Defias Thug (exact)", "the target alone")
    equal(world.warnings[#world.warnings], L(world, "lookingFor"):format("Defias Thug"), "saying so")
end)

test("Choose names in Options opens the palette on the list", function(world)
    ClickChooseMobs(world)
    expect(Palette(world).Window:IsShown(), "the palette opened")
    equal(world.focus:GetText(), "@", "on the list")
end)

test("without the palette, Options and Choose names say what's needed", function(world)
    local needs = world.L["core.needs"]:format(world.L["interface.palette.title"])
    equal(Targeting(world):GetStatusText(), L(world, "statusNone"), "nothing needed while it's on")
    world:Setting("interface.palette.enabled"):SetValue(false)
    equal(Targeting(world):GetStatusText(), L(world, "statusNone") .. "\n\n" .. needs, "the palette")
    ClickChooseMobs(world)
    equal(world.errors[#world.errors], needs, "Choose names too")

    world:Setting("interface.palette.enabled"):SetValue(true)
    world:Setting("interface.palette.targets"):SetValue("off")
    local plugin = world.L["core.needsSetting"]:format(L(world, "plugins.targets"), world.L["interface.palette.title"])
    equal(Targeting(world):GetStatusText(), L(world, "statusNone") .. "\n\n" .. plugin, "its search")
end)

test("what's typed after @ is targeted by part of its name, with a skull", function(world)
    local boar = world:AddUnit("Mottled Boar")
    Search(world, "@ boar ")
    equal(Results(world):match("^%S+"), "targets:typed", "what's typed first")
    Enter(world)
    equal(Mobs(world), "boar", "chosen, trimmed")
    equal(Macro(world), Living("/target boar") .. MARK, "by part of its name, then the skull")
    expect(not Palette(world).Window:IsShown(), "the palette closed")

    Press(world)
    equal(world.target, boar, "targeted")
    equal(world.raidTargets[boar], 8, "a skull on it")
    equal(Targeting(world):GetStatusText(), L(world, "status"):format("boar"), "named in Options")
end)

test("the name keeps the letters typed, on one line", function(world)
    Search(world, "@Défias;Thug")
    Enter(world)
    equal(Mobs(world), "Défias Thug", "accents and capitals kept, no macro option")
end)

test("an NPC the encyclopedia knows is targeted by its whole name", function(world)
    UseData(world)
    local elder = world:AddUnit("Elder Mottled Boar")
    local boar = world:AddUnit("Mottled Boar")
    Search(world, "@mottled boar")
    equal(Results(world), "targets:typed targets:npc.300 targets:npc.301", "what's typed, then the NPCs")
    local rows = Palette(world).Window:GetRows()
    equal(rows[1].Subtitle:GetText(), L(world, "partial"), "what's typed: names containing it")
    equal(rows[2].Subtitle:GetText(), C_Map.GetMapInfo(1).name, "an NPC: its own line (where it is)")
    world:PressKey("DOWN")
    Enter(world)
    equal(Mobs(world), "Mottled Boar (exact)", "by its whole name")
    equal(Macro(world), Living("/targetexact Mottled Boar") .. MARK, "the macro")
    Press(world)
    equal(world.target, boar, "not the elder one")
    expect(world.target ~= elder, "the whole name only")
end)

test("NPCs spawning near the player come first, nearest first", function(world)
    UseData(world)
    -- The elder boar spawns at (300, 300) yards, the boar at (200, 200): the
    -- boar's whole name matches better.
    world:StandAt(300, 300)
    Search(world, "@mottled boar")
    equal(Results(world), "targets:typed targets:npc.301 targets:npc.300", "the nearest first")
    world:PressKey("ESCAPE")
    world:StandAt(5000, 5000)
    Search(world, "@mottled boar")
    equal(Results(world), "targets:typed targets:npc.300 targets:npc.301", "far from both: the best match first")
    world:PressKey("ESCAPE")
    world:StandAt(300, 300, 0, 36)
    Search(world, "@mottled boar")
    equal(Results(world), "targets:typed targets:npc.300 targets:npc.301", "no position in an instance")
end)

test("Add to targets adds a mob; the first of the list wins", function(world)
    UseData(world)
    local thug = world:AddUnit("Defias Thug")
    local boar = world:AddUnit("Mottled Boar")
    Search(world, "@boar")
    Enter(world)
    Search(world, "@defias thug")
    world:PressKey("DOWN")
    RunAction(world, L(world, "actions.add"))
    equal(Mobs(world), "boar, Defias Thug (exact)", "added last")
    equal(
        Macro(world),
        Living("/target boar", "/targetexact [noexists] Defias Thug") .. MARK,
        "the first one living wins"
    )
    Press(world)
    equal(world.target, boar, "the first mob of the list")

    world.nearbyUnits = { thug }
    Press(world)
    equal(world.target, thug, "the next one when the first isn't around")
end)

test("adding a mob listed already only changes how it's found", function(world)
    local targeting = Targeting(world)
    targeting:Target("boar", false)
    targeting:Add("BOAR", true)
    equal(Mobs(world), "boar (exact)", "one mob")
    targeting:Target("Écorcheur", false)
    targeting:Add("écorcheur", false)
    equal(Mobs(world), "Écorcheur", "accents and capitals aside")
end)

test("Add to targets isn't offered past the most mobs", function(world)
    local targeting = Targeting(world)
    for index = 1, targeting.MAX_MOBS do
        targeting:Add("Mob " .. index, false)
    end
    Search(world, "@wolf")
    local titles = ActionTitles(world)
    expect(tContains(titles, L(world, "actions.set")), "Target")
    expect(not tContains(titles, L(world, "actions.add")), "no room to add")
    targeting:Add("Wolf", false)
    equal(#targeting:GetMobs(), targeting.MAX_MOBS, "nothing added")
end)

-- The list --------------------------------------------------------------------------------

test("@ alone lists the mobs; Enter removes one, an action switches it, a row clears them", function(world)
    local targeting = Targeting(world)
    targeting:Target("boar", false)
    targeting:Add("Defias Thug", true)
    Search(world, "@")
    equal(Results(world), "targets:mob.boar targets:mob.defias thug targets:clear", "the mobs, then Clear all")
    local rows = Palette(world).Window:GetRows()
    equal(rows[1].Subtitle:GetText(), L(world, "partial"), "how each is found")
    equal(rows[2].Subtitle:GetText(), L(world, "exact"), "how each is found")

    RunAction(world, L(world, "actions.exact"))
    equal(Mobs(world), "boar (exact), Defias Thug (exact)", "switched")
    expect(Palette(world).Window:IsShown(), "the palette stays")
    equal(Macro(world), Living("/targetexact boar", "/targetexact [noexists] Defias Thug") .. MARK, "the macro follows")

    -- Out of its actions, back on the list.
    world:PressKey("ESCAPE")
    world:PressKey("DOWN")
    world:PressKey("DOWN")
    Enter(world)
    equal(Mobs(world), "", "cleared")
    equal(Macro(world), nil, "no macro")
end)

test("Enter on a mob listed removes it; with one left, no Clear all", function(world)
    local targeting = Targeting(world)
    targeting:Target("boar", false)
    targeting:Add("Defias Thug", true)
    Search(world, "@")
    Enter(world)
    equal(Mobs(world), "Defias Thug (exact)", "removed")
    equal(Results(world), "targets:mob.defias thug", "Remove does what Clear all would")
    expect(Palette(world).Window:IsShown(), "the palette stays")
end)

test("the saved mobs are checked as they're read", function(world)
    local targeting = Targeting(world)
    targeting:GetCharacterStore().mobs =
        { "boar", { name = 3 }, { name = " Wolf\n" }, { name = "WOLF", exact = true }, {} }
    equal(Mobs(world), "Wolf", "a usable name, once")
end)

test("the mobs are the character's own", function(world)
    Targeting(world):Target("boar", false)
    equal(Targeting(world):GetCharacterStore().mobs[1].name, "boar", "saved per character")
end)

-- The skull -------------------------------------------------------------------------------

test("the skull goes only on a living enemy, and stays on one marked already", function(world)
    local targeting = Targeting(world)
    local friendly = world:AddUnit("Boar Tamer", true)
    targeting:Target("boar", false)
    Press(world)
    equal(world.target, friendly, "targeted")
    equal(world.raidTargets[friendly], nil, "not on a friendly one")

    local dead = world:AddUnit("Dead Boar")
    world.nearbyUnits = { dead }
    world.dead[dead] = true
    Press(world)
    equal(world.raidTargets[dead], nil, "not on a dead one")

    local boar = world:AddUnit("Mottled Boar")
    world.nearbyUnits = { boar }
    world.raidTargets[boar] = 8
    Press(world)
    equal(world.raidTargets[boar], 8, "kept: set again, it would go")

    -- Skipping dead mobs clears the target first: an enemy targeted before
    -- isn't marked when no mob is around.
    local other = world:AddUnit("Kobold")
    world:Target(other)
    world.nearbyUnits = {}
    Press(world)
    equal(world.target, nil, "no target")
    equal(world.raidTargets[other], nil, "not on the enemy targeted before")

    -- Otherwise a macro can't tell which unit a line found: it is.
    world:Setting("combat.targeting.skipDead"):SetValue(false)
    world:Target(other)
    Press(world)
    equal(world.raidTargets[other], 8, "on the enemy targeted before")
    equal(world.raidTargets[boar], nil, "moved off the boar")
end)

-- What was found --------------------------------------------------------------------------

test("each press says what it found, at the top of the screen", function(world)
    local boar = world:AddUnit("Mottled Boar")
    Targeting(world):Target("boar", false)
    Press(world)
    equal(world.warnings[#world.warnings], L(world, "found"):format("Mottled Boar"), "the mob found")

    world.nearbyUnits = {}
    Press(world)
    equal(world.errors[#world.errors], L(world, "notFound"), "none found")

    world:Setting("combat.targeting.skipDead"):SetValue(false)
    world.dead[boar] = true
    world.nearbyUnits = { boar }
    Press(world)
    equal(
        world.warnings[#world.warnings],
        L(world, "found"):format("Mottled Boar (" .. DEAD .. ")"),
        "dead, it says so"
    )

    -- Not one of the mobs looked for: the target kept from before.
    local kobold = world:AddUnit("Kobold")
    world:Target(kobold)
    world.nearbyUnits = {}
    local errors = #world.errors
    Press(world)
    equal(#world.errors, errors + 1, "none found")
end)

test("the mob found is named as the game names it, accents and capitals included", function(world)
    -- Already targeted, the press leaving it: it counts by its name alone.
    local skinner = world:AddUnit("Écorcheur défias")
    Targeting(world):Target("écorcheur", false)
    world:Setting("combat.targeting.skipDead"):SetValue(false)
    world:Target(skinner)
    world.nearbyUnits = {}
    Press(world)
    equal(world.warnings[#world.warnings], L(world, "found"):format("Écorcheur défias"), "matched despite the É")
end)

test("with dead mobs not skipped, a target the press didn't change counts if it's looked for", function(world)
    local boar = world:AddUnit("Mottled Boar")
    Targeting(world):Target("Mottled Boar", true)
    world:Setting("combat.targeting.skipDead"):SetValue(false)
    world:Target(boar)
    world.nearbyUnits = {}
    Press(world)
    equal(world.warnings[#world.warnings], L(world, "found"):format("Mottled Boar"), "the one already targeted")
end)

test("nothing said with announce off", function(world)
    world:AddUnit("Mottled Boar")
    world:Setting("combat.targeting.announce"):SetValue(false)
    Targeting(world):Target("boar", false)
    local warnings, errors = #world.warnings, #world.errors
    Press(world)
    world.nearbyUnits = {}
    Press(world)
    equal(#world.warnings, warnings, "no found message")
    equal(#world.errors, errors, "no not-found message")
end)

-- Dead mobs -------------------------------------------------------------------------------

test("a dead mob is let go, the next living one of the list taken", function(world)
    local targeting = Targeting(world)
    local dead = world:AddUnit("Mottled Boar")
    world.dead[dead] = true
    local thug = world:AddUnit("Defias Thug")
    targeting:Target("boar", false)
    targeting:Add("Defias Thug", true)
    Press(world)
    equal(world.target, thug, "the living one")

    world.nearbyUnits = { dead }
    Press(world)
    equal(world.target, nil, "none living: no target")
end)

test("with dead mobs not skipped, the target is kept and the last line wins", function(world)
    local targeting = Targeting(world)
    local dead = world:AddUnit("Mottled Boar")
    world.dead[dead] = true
    local thug = world:AddUnit("Defias Thug")
    targeting:Target("boar", false)
    targeting:Add("Defias Thug", true)
    world:Setting("combat.targeting.skipDead"):SetValue(false)
    equal(Macro(world), "/targetexact Defias Thug\n/target boar" .. MARK, "last mob first")
    Press(world)
    equal(world.target, dead, "the first mob, dead")

    world.nearbyUnits = {}
    world:Target(thug)
    Press(world)
    equal(world.target, thug, "none found: the target kept")
end)

test("no skull line in a raid where the player can't mark", function(world)
    Targeting(world):Target("boar", false)
    world:SetRaid(true, false, false)
    equal(Macro(world), Living("/target boar"), "a raid member")
    world:SetRaid(true, false, true)
    equal(Macro(world), Living("/target boar") .. MARK, "an assistant")
    world:SetRaid(true, false, false)
    world:EnterCombat()
    world:SetRaid(true, true, false)
    equal(Macro(world), Living("/target boar"), "unchanged in combat")
    world:LeaveCombat()
    equal(Macro(world), Living("/target boar") .. MARK, "the leader, once combat ends")
    world:SetRaid(false)
    equal(Macro(world), Living("/target boar") .. MARK, "out of the raid")
end)

test("no skull with mark off", function(world)
    local boar = world:AddUnit("Mottled Boar")
    Targeting(world):Target("boar", false)
    world:Setting("combat.targeting.mark"):SetValue(false)
    equal(Macro(world), Living("/target boar"), "no marker line")
    Press(world)
    equal(world.target, boar, "targeted")
    equal(world.raidTargets[boar], nil, "unmarked")
    world:Setting("combat.targeting.mark"):SetValue(true)
    equal(Macro(world), Living("/target boar") .. MARK, "back")
end)

-- Combat and lifecycle --------------------------------------------------------------------

test("a change in combat reaches the key once combat ends", function(world)
    Targeting(world):Target("boar", false)
    world:EnterCombat()
    Targeting(world):Target("wolf", false)
    equal(Macro(world), Living("/target boar") .. MARK, "unchanged in combat")
    world:LeaveCombat()
    equal(Macro(world), Living("/target wolf") .. MARK, "changed after")
end)

test("turned off, the key does nothing and the palette offers nothing", function(world)
    UseData(world)
    local boar = world:AddUnit("Mottled Boar")
    Targeting(world):Target("boar", false)
    world:Setting("combat.targeting.enabled"):SetValue(false)
    equal(Macro(world), nil, "no macro")
    Press(world)
    equal(world.target, nil, "nothing targeted")
    expect(world.target ~= boar, "not the boar")

    Search(world, "?mottled boar")
    local titles = ActionTitles(world)
    expect(not tContains(titles, L(world, "actions.set")), "no Target on NPCs")

    world:Setting("combat.targeting.enabled"):SetValue(true)
    equal(Macro(world), Living("/target boar") .. MARK, "back on")
end)

test("with the encyclopedia off, what's typed alone", function(world)
    UseData(world)
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    Search(world, "@mottled")
    equal(Results(world), "targets:typed", "what's typed")
end)

-- Other plugins' NPCs ---------------------------------------------------------------------

test("the encyclopedia's NPCs get Target and Add to targets", function(world)
    UseData(world)
    Search(world, "?defias thug")
    local titles = ActionTitles(world)
    expect(tContains(titles, L(world, "actions.set")), "Target")
    expect(tContains(titles, L(world, "actions.add")), "Add to targets")
    world:PressKey("ESCAPE")
    RunAction(world, L(world, "actions.set"))
    equal(Mobs(world), "Defias Thug (exact)", "by its whole name")
end)

test("our own NPC results list each action once", function(world)
    UseData(world)
    Search(world, "@defias thug")
    world:PressKey("DOWN")
    local titles = ActionTitles(world)
    local count = 0
    for _, title in ipairs(titles) do
        if title == L(world, "actions.set") then
            count = count + 1
        end
    end
    equal(count, 1, "Target once")
    expect(tContains(titles, world.L["interface.encyclopedia.open"]), "with Open in encyclopedia")
end)

test("Nearby's NPCs get Target, not its mailboxes", function(world)
    Palette(world).Services = {
        class = { MAGE = { { 101, "H", "1@10,10", "Near Mage" } } },
        profession = {},
        weapon = {},
        weaponSkills = {},
        service = { mailbox = { { 401, "H", "1@3,4" } } },
        frFR = {},
    }
    Search(world, "&")
    local titles = ActionTitles(world)
    expect(tContains(titles, L(world, "actions.set")), "on the trainer")
    world:PressKey("ESCAPE")
    RunAction(world, L(world, "actions.set"))
    equal(Mobs(world), "Near Mage (exact)", "by its name")

    Search(world, "&")
    equal(Results(world), "nearby:class.MAGE nearby:mailbox", "the trainer, then the mailbox")
    world:PressKey("DOWN")
    titles = ActionTitles(world)
    expect(not tContains(titles, L(world, "actions.set")), "not on a mailbox")
end)
