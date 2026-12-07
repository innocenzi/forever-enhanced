-- Command palette: its key opens a search over what plugins find (commands
-- first), typing filters, Up and Down pick, and Enter runs the picked one: a
-- key binding or a button click through an override of Enter, which the
-- palette lets through to the bindings (the game runs it from the key
-- press), or our own code.

local KEY = "CTRL-K"
local BINDING = "FOREVERENHANCED_PALETTE"

local function Palette(world)
    return world.ns:GetFeature("interface", "palette")
end

-- The keys listed and the picked one's; commands by their own key
-- (results of other plugins: "<plugin>:<id>").
local function Results(world)
    local keys, picked = Palette(world).Window:GetResults()
    for index, key in ipairs(keys) do
        keys[index] = key:gsub("^commands:", "")
    end
    return keys, picked and (picked:gsub("^commands:", ""))
end

local function IsOpen(world)
    return Palette(world).Window:IsShown()
end

local function Open(world)
    world:Bind(KEY, BINDING)
    world:PressKey(KEY)
end

-- The text typed in the open palette.
local function Typed(world)
    return world.focus:GetText()
end

-- Closes the palette and opens it again at once: its search kept, selected,
-- so what's typed next starts over.
local function Reopen(world)
    world:PressKey("ESCAPE")
    world:PressKey(KEY)
end

-- The picked command's key once `text` is typed.
local function Picked(world, text)
    world:Type(text)
    local _, picked = Results(world)
    return picked
end

-- Whether the palette, opened empty, lists the command `key`.
local function Listed(world, key)
    Open(world)
    local found = false
    for _, listed in ipairs(Results(world)) do
        found = found or listed == key
    end
    world:PressKey("ESCAPE")
    return found
end

-- A press of Enter, and the frame after its release.
local function Enter(world)
    world:PressKey("ENTER")
    world:NextFrame()
end

local function Ran(world)
    return table.concat(world.ranBindings, ", ")
end

local function OwnOverrides(world)
    local count = 0
    for _, override in ipairs(world.overrides) do
        if override.key == "ENTER" or override.key == "NUMPADENTER" then
            count = count + 1
        end
    end
    return count
end

-- Opening and closing ------------------------------------------------------------------

test("names the key in the key bindings", function(world)
    equal(world.env["BINDING_NAME_" .. BINDING], world.L["interface.palette.binding"], "binding name")
end)

test("the key opens the palette with every Blizzard command, in order", function(world)
    Open(world)
    expect(IsOpen(world), "open")
    local keys, picked = Results(world)
    equal(keys[1], "interface.palette.commands.character", "first")
    equal(keys[2], "interface.palette.commands.spellbook", "second")
    equal(picked, keys[1], "the first one picked")
end)

test("takes every key but Enter while open, and gives them back once closed", function(world)
    world:Bind("M", "TOGGLEWORLDMAP")
    Open(world)
    world:PressKey("M")
    equal(Ran(world), "", "taken")

    world:PressKey("ESCAPE")
    expect(not IsOpen(world), "Escape closes")
    world:PressKey("M")
    equal(Ran(world), "TOGGLEWORLDMAP", "given back")
end)

test("its key closes it again when nothing is picked", function(world)
    Open(world)
    world:Type("zzqqxx")
    world:PressKey(KEY)
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

test("losing the focus (a click elsewhere) closes it", function(world)
    Open(world)
    CreateFrame("EditBox"):SetFocus()
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

test("closes as the player starts moving", function(world)
    Open(world)
    world:Fire("PLAYER_STARTED_MOVING")
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

test("refuses to open in combat, and closes as combat starts", function(world)
    world:Bind(KEY, BINDING)
    world:EnterCombat()
    world:PressKey(KEY)
    expect(not IsOpen(world), "not opened")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "combat error")
    world:LeaveCombat()

    world:PressKey(KEY)
    expect(IsOpen(world), "opened")
    world:EnterCombat()
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

test("does nothing while the feature is off", function(world)
    world:Setting("interface.palette.enabled"):SetValue(false)
    Open(world)
    expect(not IsOpen(world), "not opened")
end)

test("closes when the feature turns off", function(world)
    Open(world)
    world:Setting("interface.palette.enabled"):SetValue(false)
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

test("opened again in time, it still holds its search, selected", function(world)
    Open(world)
    world:Type("fps")
    local listed = Results(world)
    world:PressKey("ESCAPE")
    world:Elapse(2)
    world:PressKey(KEY)
    equal(Typed(world), "fps", "kept")
    equal(table.concat((Results(world)), ","), table.concat(listed, ","), "the same results")

    world:Type("s")
    equal(Typed(world), "s", "typed over")
end)

test("a search kept is deleted whole by Backspace", function(world)
    Open(world)
    world:Type("fps")
    Reopen(world)
    world:PressKey("BACKSPACE")
    equal(Typed(world), "", "deleted")
    equal(Results(world)[1], "interface.palette.commands.character", "every command again")
end)

test("opens empty once the search has been kept long enough", function(world)
    Open(world)
    world:Type("fps")
    world:PressKey("ESCAPE")
    world:Elapse(3.5)
    world:PressKey(KEY)
    equal(Typed(world), "", "cleared")
    equal(Results(world)[1], "interface.palette.commands.character", "every command")
end)

test("keeps its search after Enter too", function(world)
    Open(world)
    world:Type("spellb")
    Enter(world)
    expect(not IsOpen(world), "closed")
    world:PressKey(KEY)
    equal(Typed(world), "spellb", "kept")
end)

test("the player sets how long a search is kept, or never", function(world)
    local setting = world:Setting("interface.palette.keepSearch")
    equal(setting:GetValue(), 3, "three seconds by default")

    setting:SetValue(10)
    Open(world)
    world:Type("fps")
    world:PressKey("ESCAPE")
    world:Elapse(8)
    world:PressKey(KEY)
    equal(Typed(world), "fps", "kept longer")

    setting:SetValue(0)
    Reopen(world)
    equal(Typed(world), "", "never kept")
end)

test("the character its key types leaves a kept search as it was", function(world)
    world:Bind("K", BINDING)
    world:Type("k")
    equal(Typed(world), "", "the key's own character left out")
    world:NextFrame()
    world:Type("fps")
    world:PressKey("ESCAPE")

    world:Type("k")
    equal(Typed(world), "fps", "kept")
    world:NextFrame()
    world:Type("s")
    equal(Typed(world), "s", "still selected: typed over")
end)

-- Finding commands ---------------------------------------------------------------------

test("ranks again as the text changes", function(world)
    Open(world)
    world:Type("fpsx")
    equal(#Results(world), 0, "no match")
    world:PressKey("BACKSPACE")
    local _, picked = Results(world)
    equal(picked, "interface.palette.commands.fps", "found again")
end)

test("finds commands by keyword, accents and case aside", function(world)
    Open(world)
    local keyword = world.locale == "frFR" and "Réputs" or "REP"
    equal(Picked(world, keyword), "interface.palette.commands.reputation", "keyword")
end)

test("finds commands by their English names and keywords, whatever the language", function(world)
    world.env.BINDING_NAME_TOGGLESPELLBOOK = "Grimoire"
    Open(world)
    equal(Picked(world, "grim"), "interface.palette.commands.spellbook", "the client's name")
    Reopen(world)
    equal(Picked(world, "spellbook"), "interface.palette.commands.spellbook", "the English name")
    Reopen(world)
    equal(Picked(world, "abilities"), "interface.palette.commands.spellbook", "an English keyword")
end)

test("finds our own commands by their English names too", function(world)
    world:Setting("combat.swaps.enabled"):SetValue(true)
    Open(world)
    equal(Picked(world, "spell swaps"), "combat.swaps.commands.edit", "found")
end)

test("the recently run commands come first", function(world)
    Open(world)
    world:Type("fps")
    Enter(world)
    world:PressKey(KEY)
    local keys = Results(world)
    equal(keys[1], "interface.palette.commands.fps", "last run first")
end)

test("search ranks the title's start, then words, then text, then letters", function(world)
    local Commands, ns = Palette(world).Commands, world.ns
    local function Score(title, text, alias)
        return Commands:Score(ns:FoldSearchText(text), title, { alias and ns:FoldSearchText(alias) })
    end
    expect(Score("World Map", "wor") > Score("World Map", "map wor"), "start over words")
    expect(Score("World Map", "map wor") > Score("Open the map", "he ma"), "words over text")
    expect(Score("Open the map", "he ma") > Score("Character", "chr"), "text over letters")
    expect(Score("Character", "chr") > 0, "letters")
    equal(Score("Character", "xyz"), 0, "no match")
    expect(Score("Réputation", "REPUT") > 0, "accents and case")
    expect(Score("Bags", "inv", "inventory") > 0, "aliases")
    expect(Score("Inventory", "inv") > Score("Bags", "inv", "inventory"), "title over aliases")
    equal(Score("Bags", "iny", "inventory"), 0, "no letters in aliases")
end)

test("letters in order count only from a word's start", function(world)
    local Commands = Palette(world).Commands
    equal(Commands:Score("map", "Afficher le compteur d’images par seconde", {}), 0, "no word starts with m")
    expect(Commands:Score("wmp", "World Map", {}) > 0, "from the first word")
end)

-- Running commands ---------------------------------------------------------------------

test("Enter runs the picked binding from the key press, then the palette closes", function(world)
    Open(world)
    equal(Picked(world, "spellb"), "interface.palette.commands.spellbook", "found by its binding's name")
    equal(OwnOverrides(world), 2, "Enter and the keypad's Enter run it")

    Enter(world)
    equal(Ran(world), "TOGGLESPELLBOOK", "the game ran the binding")
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "Enter back to its own binding")
end)

-- Measured: the release of a key the palette let through goes to the
-- bindings, never to the palette.
test("closes on the frame after Enter, its override going once Enter is up", function(world)
    Open(world)
    world:Type("spellb")
    world:KeyDown("ENTER")
    world:NextFrame()
    expect(not IsOpen(world), "closed while Enter is held")
    equal(OwnOverrides(world), 2, "the override waits for the release")
    world:NextFrame()
    equal(OwnOverrides(world), 2, "still held")

    world:KeyUp("ENTER")
    world:NextFrame()
    equal(OwnOverrides(world), 0, "released")
    equal(Ran(world), "TOGGLESPELLBOOK", "ran once")
end)

test("Up and Down pick, and wrap around", function(world)
    Open(world)
    local keys = Results(world)
    world:PressKey("DOWN")
    local _, picked = Results(world)
    equal(picked, keys[2], "down")
    world:PressKey("UP")
    world:PressKey("UP")
    _, picked = Results(world)
    equal(picked, keys[#keys], "up from the first: the last")
    world:PressKey("DOWN")
    _, picked = Results(world)
    equal(picked, keys[1], "down from the last: the first")

    Enter(world)
    equal(Ran(world), "TOGGLECHARACTER0", "ran the picked one")
end)

test("Enter with no result does nothing, and keeps the palette open", function(world)
    world:Bind("ENTER", "OPENCHAT")
    Open(world)
    world:Type("zzqqxx")
    equal(#Results(world), 0, "no results")
    Enter(world)
    equal(Ran(world), "", "chat not opened")
    expect(IsOpen(world), "still open")
end)

test("runs our own code from Enter, and a click of a named button", function(world)
    local palette = Palette(world)
    local ran, clicks = 0, 0
    world.ns:AddCommand(palette, {
        id = "testrun",
        run = function()
            ran = ran + 1
            expect(world.hardware > 0, "from the key press")
        end,
    })
    local button = CreateFrame("Button", "TestPaletteButton")
    button:RegisterForClicks("AnyUp") -- like the micro buttons
    button:SetScript("OnClick", function()
        clicks = clicks + 1
    end)
    world.ns:AddCommand(palette, { id = "testclick", click = "TestPaletteButton" })

    Open(world)
    equal(Picked(world, "testrun"), "interface.palette.commands.testrun", "found")
    equal(OwnOverrides(world), 0, "no override for our code")
    Enter(world)
    equal(ran, 1, "ran")
    expect(not IsOpen(world), "closed")

    world:PressKey(KEY)
    equal(Picked(world, "testclick"), "interface.palette.commands.testclick", "found")
    Enter(world)
    equal(clicks, 1, "clicked on the release")
    expect(not IsOpen(world), "closed")
end)

-- Plugins ---------------------------------------------------------------------------------

-- A plugin of tests, registered after load (its options at their defaults):
-- `results(query)` gives what it finds.
local function AddTestPlugin(world, plugin)
    plugin.id = plugin.id or "test"
    plugin.prefix = plugin.prefix or "$"
    return world.ns:AddPalettePlugin(Palette(world), plugin)
end

-- What the empty list says: "prompt", "loading", "none", or nil while
-- something is listed.
local function EmptyText(world)
    local texts = {
        [world.L["interface.palette.typeToSearch"]] = "prompt",
        [world.L["interface.palette.loading"]] = "loading",
        [world.L["interface.palette.noResults"]] = "none",
    }
    for _, fontString in ipairs(world.fontStrings) do
        if fontString:IsVisible() and texts[fontString.text] then
            return texts[fontString.text]
        end
    end
end

-- The items listed: labels as "[text]", results by key.
local function Items(world)
    local listed = {}
    for _, item in ipairs(Palette(world).Window:GetItems()) do
        table.insert(listed, item.label and "[" .. item.text .. "]" or item.key)
    end
    return table.concat(listed, " ")
end

test("lists a plugin's results alone after its prefix, prepared once, loading until ready", function(world)
    local prepared, searched, ran = 0, {}, nil
    local ready = false
    AddTestPlugin(world, {
        root = false,
        Prepare = function()
            prepared = prepared + 1
        end,
        Search = function(query)
            table.insert(searched, query)
            if not ready then
                return nil
            end
            if query == "" then
                return {}
            end
            return {
                {
                    id = "hogger",
                    title = "Hogger",
                    run = nil,
                    actions = {
                        {
                            id = "open",
                            title = "Open",
                            run = function()
                                ran = "hogger"
                                expect(world.hardware > 0, "from the key press")
                            end,
                        },
                    },
                },
            }
        end,
    })
    world.ns:AddCommand(Palette(world), { id = "hoggerCommand", run = function() end })

    Open(world)
    world:Type("Hog")
    equal(prepared, 0, "not readied while kept out of every search")
    equal(#searched, 0, "not searched without its prefix")
    equal(table.concat(Results(world), " "), "interface.palette.commands.hoggerCommand", "commands only")

    Reopen(world)
    world:Type("$")
    equal(prepared, 1, "readied once its prefix is typed")
    equal(searched[#searched], "", "searched for nothing")
    equal(EmptyText(world), "loading", "says it's loading")
    ready = true
    world.ns:RefreshPalettePlugins()
    equal(EmptyText(world), "prompt", "asks for more")
    world:Type("Hog")
    equal(prepared, 1, "readied once")
    equal(searched[#searched], "hog", "the rest searched, folded")
    local keys = Results(world)
    equal(table.concat(keys, " "), "test:hogger", "only what the plugin found")
    Enter(world)
    equal(ran, "hogger", "its first action ran")
    expect(not IsOpen(world), "closed")
end)

test("a plugin gets the text as typed besides the folded one", function(world)
    local texts = {}
    AddTestPlugin(world, {
        Search = function(query, context)
            table.insert(texts, query .. "|" .. context.text)
            return {}
        end,
    })
    Open(world)
    world:Type("$ Défias")
    equal(texts[#texts], "defias| Défias", "after its prefix, the prefix left out")
    Reopen(world)
    world:Type("Défias")
    equal(texts[#texts], "defias|Défias", "in every search")
end)

test("a plugin answering late takes the pick, unless the player made it", function(world)
    local ready = false
    AddTestPlugin(world, {
        id = "late",
        prefix = "%",
        order = 1,
        root = true,
        rootLimit = 5,
        Search = function()
            return ready and { { id = "best", title = "Best", score = 200, run = print } } or nil
        end,
    })
    AddTestPlugin(world, {
        order = 2,
        root = true,
        rootLimit = 5,
        Search = function()
            return {
                { id = "first", title = "First", score = 100, run = print },
                { id = "second", title = "Second", score = 100, run = print },
            }
        end,
    })

    Open(world)
    world:Type("x")
    local _, picked = Results(world)
    equal(picked, "test:first", "the first result while the other loads")
    ready = true
    world.ns:RefreshPalettePlugins()
    local keys
    keys, picked = Results(world)
    equal(keys[1], "late:best", "the late section first")
    equal(picked, "late:best", "and picked")

    ready = false
    world:Type("y")
    world:PressKey("DOWN")
    _, picked = Results(world)
    equal(picked, "test:second", "the player's pick")
    ready = true
    world.ns:RefreshPalettePlugins()
    _, picked = Results(world)
    equal(picked, "test:second", "kept as the late section comes")
    world:Type("z")
    _, picked = Results(world)
    equal(picked, "late:best", "the best again once text is typed")
end)

test("every search lists each plugin in a section of its own, the best match first", function(world)
    AddTestPlugin(world, {
        rootLimit = 2,
        Search = function(query)
            if query ~= "fps" then
                return {}
            end
            local found = {}
            for index = 1, 3 do
                table.insert(found, { id = "r" .. index, title = "Result " .. index, score = 10 })
            end
            return found
        end,
    })
    Open(world)
    world:Type("fps")
    local test, commands = "interface.palette.plugins.test", world.L["interface.palette.plugins.commands"]
    local expected = "[" .. test .. "] test:r1 test:r2 [" .. commands .. "] commands:interface.palette.commands.fps"
    equal(Items(world):sub(1, #expected), expected, "the better section first, cut to its limit, each labeled")
    local _, picked = Results(world)
    equal(picked, "test:r1", "the first result picked, past its label")
    world:PressKey("DOWN")
    world:PressKey("DOWN")
    _, picked = Results(world)
    equal(picked, "interface.palette.commands.fps", "Down skips the labels")

    Reopen(world)
    world:Type("spellb")
    equal(Items(world), "commands:interface.palette.commands.spellbook", "a section alone isn't labeled")
end)

test("each plugin is in every search, after its prefix only or off, with the player's prefix", function(world)
    Open(world)
    equal(Picked(world, ">fps"), "interface.palette.commands.fps", "after its prefix")
    Reopen(world)
    world:Setting("interface.palette.commandsPrefix"):SetValue("/")
    equal(Picked(world, "/fps"), "interface.palette.commands.fps", "after the player's prefix")
    Reopen(world)
    world:Setting("interface.palette.commands"):SetValue("prefix")
    equal(Picked(world, "fps"), nil, "kept out of every search")
    Reopen(world)
    equal(Picked(world, "/fps"), "interface.palette.commands.fps", "still after its prefix")
    Reopen(world)
    world:Setting("interface.palette.commands"):SetValue("off")
    equal(Picked(world, "/fps"), nil, "off")
end)

test("while nothing is typed, the footer names the prefixes of plugins kept out of every search", function(world)
    Open(world)
    local L, footer = world.L, Palette(world).Footer
    equal(
        footer:GetPrefixes(),
        "? "
            .. L["interface.encyclopedia.plugins.encyclopedia"]
            .. ", @ "
            .. L["combat.targeting.plugins.targets"]
            .. ", # "
            .. L["interface.palette.plugins.options"],
        "the encyclopedia's, Target by name's and the options'"
    )
    equal((footer:GetTexts()), "", "instead of where the pick comes from")
    world:Type("fps")
    equal(footer:GetPrefixes(), "", "gone once something is typed")
    equal((footer:GetTexts()), L["interface.palette.plugins.commands"], "where the pick comes from")
end)

test("the longest prefix wins", function(world)
    AddTestPlugin(world, {
        prefix = ">>",
        Search = function(query)
            return { { id = query, title = query } }
        end,
    })
    Open(world)
    world:Type(">>fps")
    equal(table.concat(Results(world), " "), "test:fps", "the longer prefix's")
end)

test("a plugin needs an id of its own, Search and a prefix", function(world)
    local ns, palette = world.ns, Palette(world)
    local function Add(plugin)
        return pcall(ns.AddPalettePlugin, ns, palette, plugin)
    end
    expect(not Add({ id = "none", prefix = "$" }), "no Search")
    expect(not Add({ id = "blank", prefix = " ", Search = print }), "a blank prefix")
    expect(not Add({ id = "commands", prefix = "$", Search = print }), "an id taken")
    expect(Add({ id = "mine", prefix = "$", Search = print }), "its own")
end)

test("opens the game's options and the addon list", function(world)
    Open(world)
    equal(
        Picked(world, world.L["interface.palette.commands.settings"]),
        "interface.palette.commands.settings",
        "found by its name"
    )
    Reopen(world)
    equal(Picked(world, "settings"), "interface.palette.commands.settings", "and by an English keyword")
    Enter(world)
    equal(world.openedSettings, false, "where the player left them")
    expect(not IsOpen(world), "closed")

    world:PressKey(KEY)
    equal(
        Picked(world, world.L["interface.palette.commands.addons"]),
        "interface.palette.commands.addons",
        "the addon list, by its name"
    )
    Enter(world)
    expect(AddonList:IsShown(), "addon list open")
end)

test("opens each addon's page of Options, named after the addon", function(world)
    world:InstallAddOnPage("|cff33ff99Questie|r")
    world:InstallAddOnPage("Bagnon")
    local QUESTIE = "interface.palette.commands.addonSettings.Questie"
    expect(Listed(world, QUESTIE), "Questie's")
    expect(Listed(world, "interface.palette.commands.addonSettings.Bagnon"), "Bagnon's")
    expect(Listed(world, "interface.palette.commands.addonSettings." .. world.ns.title), "ours")
    expect(not Listed(world, "interface.palette.commands.addonSettings.Controls"), "not the game's pages")

    local title
    for _, result in ipairs(Palette(world).Commands:Search("", {})) do
        if result.id == QUESTIE then
            title = result.title
        end
    end
    equal(title, world.L["interface.palette.commands.addonSettings.format"]:format("Questie"), "without its colors")

    Open(world)
    equal(Picked(world, "questie"), QUESTIE, "found by the addon's name")
    Enter(world)
    equal(world.openedSettings, "|cff33ff99Questie|r", "on its page")
    expect(not IsOpen(world), "closed")

    world:PressKey(KEY)
    equal(Picked(world, "addon settings"), QUESTIE, "by English words, the last one run first")
end)

test("swaps layer from Enter, a key press", function(world)
    world:StandAt(482, 425)
    Open(world)
    equal(Picked(world, world.L["map.layers.swap"]), "map.layers.commands.swap", "found by its binding's name")
    Enter(world)
    equal(#world.whoQueries, 1, "searched")
end)

test("opens a profession's window by casting its spell from Enter", function(world)
    world.professions[5] = { skillLine = 185, spell = 2550, crafting = true }
    local cooking = C_Spell.GetSpellName(2550)
    Open(world)
    equal(Picked(world, cooking), "interface.palette.commands.cooking", "found by its spell's name")
    Reopen(world)
    equal(Picked(world, "food"), "interface.palette.commands.cooking", "and by an English keyword")
    Enter(world)
    equal(world.openedProfession, 185, "window opened")
    equal(table.concat(world.casts, ", "), cooking, "cast from the key press")
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

-- In Forever, Fishing has a crafting window too, opened by a camp spell: the
-- palette names the command like the profession window's tab, and casts the
-- spellbook item's spell by ID.
test("opens Fishing's window, named like its tab, without fishing", function(world)
    world.professions[4] = { skillLine = 356, spell = 1300000, spellName = "Appât appâteur", crafting = true }
    local fishing = GetProfessionInfo(4)
    local title
    for _, result in ipairs(Palette(world).Commands:Search("", {})) do
        if result.id == "interface.palette.commands.fishing" then
            title = result.title
        end
    end
    equal(title, fishing, "the profession's name, not its spell's")

    Open(world)
    equal(Picked(world, fishing:gsub("ê", "e")), "interface.palette.commands.fishing", "found by it, accents aside")
    Reopen(world)
    equal(Picked(world, "fish"), "interface.palette.commands.fishing", "and by an English keyword")
    Enter(world)
    equal(world.openedProfession, 356, "window opened")
    equal(world.channel, nil, "not fishing")
end)

-- Commands offered ---------------------------------------------------------------------

test("lists only the commands of active features and parts, when available", function(world)
    local choose = "combat.errors.commands.choose"
    expect(not Listed(world, choose), "feature off")
    world:Setting("combat.errors.enabled"):SetValue(true)
    expect(not Listed(world, choose), "Chosen spells only unchecked")
    world:Setting("combat.errors.spells"):SetValue(true)
    expect(Listed(world, choose), "listed")
end)

test("lists the guild and the pet spellbook only when there is one", function(world)
    expect(not Listed(world, "interface.palette.commands.guild"), "no guild")
    world.inGuild = true
    expect(Listed(world, "interface.palette.commands.guild"), "guild")

    expect(not Listed(world, "interface.palette.commands.petbook"), "no pet")
    world.petSpells = 4
    expect(Listed(world, "interface.palette.commands.petbook"), "pet")
end)

test("lists the player's professions with a crafting window", function(world)
    expect(not Listed(world, "interface.palette.commands.tailoring"), "not learned")
    world.professions[1] = { skillLine = 197, spell = 3908, crafting = true }
    world.professions[2] = { skillLine = 186, spell = 2575, crafting = false }
    expect(Listed(world, "interface.palette.commands.tailoring"), "learned")
    expect(not Listed(world, "interface.palette.commands.mining"), "no crafting window")

    expect(not Listed(world, "interface.palette.commands.poisons"), "no Poisons")
    world.playerSpells[2842] = true
    expect(Listed(world, "interface.palette.commands.poisons"), "a rogue's Poisons")
end)

test("a command needs exactly one action, and an id of its own", function(world)
    local ns, palette = world.ns, Palette(world)
    expect(not pcall(ns.AddCommand, ns, palette, { id = "none" }), "no action")
    expect(not pcall(ns.AddCommand, ns, palette, { id = "both", spell = 2550, run = print }), "two actions")
    expect(not pcall(ns.AddCommand, ns, palette, { id = "fps", binding = "TOGGLEFPS" }), "taken id")
end)

test("the encyclopedia's search turned off in its options stays off as a plugin", function(world)
    local palette = world.env.ForeverEnhancedDB.modules.interface.features.palette
    equal(palette.encyclopedia, "off", "the plugin off")
    equal(world.env.ForeverEnhancedDB.modules.interface.features.encyclopedia.palette, nil, "its toggle gone")
end, {
    savedVariables = function()
        return { modules = { interface = { features = { encyclopedia = { enabled = true, palette = false } } } } }
    end,
})

test("the Bags plugin's old default prefix moves to %, Target by name's taking @", function(world)
    equal(world:Setting("interface.palette.bagsPrefix"):GetValue(), "%", "moved")
    equal(world:Setting("interface.palette.targetsPrefix"):GetValue(), "@", "Target by name's")
end, {
    savedVariables = function()
        return { modules = { interface = { features = { palette = { bagsPrefix = "@" } } } } }
    end,
})

test("a Bags prefix of @ chosen once Target by name had its own stays", function(world)
    equal(world:Setting("interface.palette.bagsPrefix"):GetValue(), "@", "the player's")
end, {
    savedVariables = function()
        return { modules = { interface = { features = { palette = { bagsPrefix = "@", targetsPrefix = "!" } } } } }
    end,
})

test("each plugin's options are on the palette's own page, labeled with its title", function(world)
    equal(Palette(world).page.id, "palette", "its own page")
    equal(world:Setting("interface.palette.commands"):GetValue(), "root", "commands in every search")
    -- Where each is searched by default, its prefix, and its title's string.
    local plugins = {
        encyclopedia = { "prefix", "?", "interface.encyclopedia.plugins.encyclopedia" },
        maps = { "root", "*", "interface.palette.plugins.maps" },
        nearby = { "root", "&", "interface.palette.plugins.nearby" },
        bags = { "root", "%", "interface.palette.plugins.bags" },
        targets = { "prefix", "@", "combat.targeting.plugins.targets" },
    }
    for id, expected in pairs(plugins) do
        local setting = world:Setting("interface.palette." .. id)
        local searched, prefix, title = expected[1], expected[2], expected[3]
        equal(setting:GetValue(), searched, id .. ": where it is searched")
        equal(world:Setting("interface.palette." .. id .. "Prefix"):GetValue(), prefix, id .. ": its prefix")
        equal(setting.name, world.L[title], id .. ": its title")
    end
end)

-- Actions -----------------------------------------------------------------------------

-- A plugin finding one result, Hogger, with `actions`, about `subject`.
local function AddHogger(world, actions, subject)
    return AddTestPlugin(world, {
        Search = function(query)
            if query == "" then
                return {}
            end
            return { { id = "hogger", title = "Hogger", actions = actions, subject = subject } }
        end,
    })
end

local function ActionTitles(world)
    local titles, picked = Palette(world).Actions:GetTitles()
    return table.concat(titles, ", "), picked
end

-- Hide, the last action of a result the player can hide.
local function HideTitle(world)
    return world.L["interface.palette.actions.hide"]
end

test("the palette key again lists the picked result's actions, Enter runs the one picked", function(world)
    local ran = {}
    local function Action(id)
        return {
            id = id,
            title = id,
            run = function()
                table.insert(ran, id)
            end,
        }
    end
    AddHogger(world, { Action("open"), Action("track"), Action("share") })
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    expect(IsOpen(world), "the palette stays")
    local titles, picked = ActionTitles(world)
    equal(titles, "open, track, share, " .. HideTitle(world), "its actions, then Hide")
    equal(picked, 1, "the first picked")
    world:PressKey("DOWN")
    _, picked = ActionTitles(world)
    equal(picked, 2, "Down picks among them")

    world:PressKey(KEY)
    expect(not Palette(world).Actions:IsShown(), "the key again closes them")
    expect(IsOpen(world), "not the palette")
    world:PressKey(KEY)
    world:PressKey("ESCAPE")
    expect(not Palette(world).Actions:IsShown() and IsOpen(world), "Escape closes them first")

    world:PressKey(KEY)
    world:PressKey("DOWN")
    world:PressKey("DOWN")
    Enter(world)
    equal(table.concat(ran, ", "), "share", "the picked action ran")
    expect(not IsOpen(world), "closed")
end)

test("typing closes the actions and searches on", function(world)
    AddHogger(world, { { id = "a", title = "a", run = print }, { id = "b", title = "b", run = print } })
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    world:Type("g")
    expect(not Palette(world).Actions:IsShown(), "closed")
    expect(IsOpen(world), "still searching")
end)

test("with no action but Enter's, the palette key lists it, then Hide", function(world)
    Open(world)
    world:Type("spellb")
    world:PressKey(KEY)
    expect(IsOpen(world), "still open")
    local titles, picked = ActionTitles(world)
    equal(titles, world.L["interface.palette.actions.run"] .. ", " .. HideTitle(world), "Enter's action, then Hide")
    equal(picked, 1, "Enter's picked")
    world:PressKey(KEY)
    expect(not Palette(world).Actions:IsShown() and IsOpen(world), "the key again closes the list only")
end)

test("an action keeping the palette open leaves the list on it", function(world)
    local checked = false
    AddHogger(world, {
        { id = "open", title = "open", run = print },
        {
            id = "toggle",
            title = "toggle",
            keepOpen = true,
            run = function()
                checked = not checked
            end,
        },
    })
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    world:PressKey("DOWN")
    Enter(world)
    expect(checked, "ran")
    expect(IsOpen(world), "the palette stays")
    local _, picked = ActionTitles(world)
    equal(picked, 2, "its list too, on it")
end)

test("other features' actions follow a result's own, by what it is", function(world)
    local opened
    local subject = { kind = "item", id = 2589, link = "[Linen Cloth]" }
    AddHogger(world, { { id = "open", title = "open", run = print } }, subject)
    world.ns:AddPaletteAction(Palette(world), {
        id = "test",
        kinds = { item = true },
        run = function(about)
            opened = about.id .. " " .. about.kind
        end,
    })
    world.ns:AddPaletteAction(Palette(world), { id = "never", kinds = { quest = true }, run = print })
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    equal(
        ActionTitles(world),
        "open, "
            .. world.L["interface.palette.actions.link"]
            .. ", "
            .. world.L["interface.encyclopedia.open"]
            .. ", interface.palette.actions.test, "
            .. HideTitle(world),
        "its own, then the others by order: Link in chat, Open in encyclopedia, the test's; Hide last"
    )
    world:PressKey("UP")
    world:PressKey("UP")
    Enter(world)
    equal(opened, "2589 item", "run with its subject")
end)

test("Link in chat opens the chat box from Enter, then puts the link in it", function(world)
    world:Bind("ENTER", "OPENCHAT")
    local subject = { kind = "item", id = 2589, link = "[Linen Cloth]" }
    AddHogger(world, { { id = "open", title = "open", run = print } }, subject)
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    world:PressKey("DOWN")
    Enter(world)
    equal(Ran(world), "OPENCHAT", "the game opened the chat box")
    equal(world.chatLinks[#world.chatLinks], "[Linen Cloth]", "the link in it")
end)

-- The quest log ---------------------------------------------------------------------

local function UseQuests(world)
    world:SetQuests({
        { isHeader = true, title = "Elwynn Forest" },
        { questID = 176, title = "Wanted: Hogger", level = 11 },
        { questID = 60, title = "Kobold Candles", level = 8, isComplete = true },
    })
end

test("the quest log plugin lists its quests after its prefix, and finds them in every search", function(world)
    UseQuests(world)
    Open(world)
    world:Type("!")
    equal(table.concat(Results(world), " "), "quests:176 quests:60", "every quest, in the log's order")
    local row = Palette(world).Window:GetRows()[1]
    equal(row.Subtitle:GetText(), "Elwynn Forest", "its zone")
    equal(row.Value:GetText(), "11", "its level")
    expect(row.Mark:IsShown() and row.Mark.desaturated, "a grey question mark: not complete")
    local complete = Palette(world).Window:GetRows()[2]
    equal(complete.Note:GetText(), world.L["interface.palette.quests.complete"], "complete")
    expect(not complete.Mark.desaturated, "a gold question mark")

    Reopen(world)
    world:Type("hogger")
    local keys = Results(world)
    equal(keys[1], "quests:176", "in every search")
end)

test("Enter shows a tracked quest in the log through the tracker, from the key press", function(world)
    UseQuests(world)
    world:ShowTrackerBlock(176)
    Open(world)
    world:Type("!hogger")
    Enter(world)
    equal(#world.openedQuestDetails, 1, "its details opened")
    equal(world.openedQuestDetails[1].questID, 176, "the quest's")
    expect(world.openedQuestDetails[1].secure, "by Blizzard's code, untainted")
    expect(not IsOpen(world), "closed")
end)

test("Enter opens the map of a quest the tracker doesn't show", function(world)
    UseQuests(world)
    world.questUiMapIDs[60] = 1
    Open(world)
    world:Type("!kobold")
    Enter(world)
    equal(world.openWorldMapCalls[1].mapID, 1, "its zone")
    expect(world.openWorldMapCalls[1].hardware, "from the key press")
end)

-- The world map ----------------------------------------------------------------------

test("the world map plugin lists the world map's maps after its prefix, by name", function(world)
    Open(world)
    world:Type("*")
    equal(
        table.concat(Results(world), " "),
        "maps:947 maps:2 maps:10 maps:1 maps:11 maps:6 maps:5",
        "Azeroth, the continents, the zones and the city: not the dungeon, nor the map inside a zone"
    )
    local row = Palette(world).Window:GetRows()[2]
    equal(row.Name:GetText(), "Durotar", "its name")
    equal(row.Subtitle:GetText(), "Kalimdor", "its continent")
end)

test("Enter opens the world map on a zone found in every search, from the key press", function(world)
    Open(world)
    world:Type("westf")
    equal(Results(world)[1], "maps:5", "in every search")
    world:PressKey(KEY)
    equal(
        Palette(world).Actions:GetTitles()[1],
        world.L["interface.palette.actions.map"],
        "Enter's action: opening its map"
    )
    Enter(world)
    equal(#world.openWorldMapCalls, 1, "the map opened")
    equal(world.openWorldMapCalls[1].mapID, 5, "on the zone")
    expect(world.openWorldMapCalls[1].hardware, "from the key press")
    equal(WorldMapFrame:GetMapID(), 5, "Blizzard's map shows it")
    expect(not IsOpen(world), "closed")
end)

test("a map is found by its English name too, which then says why it's listed", function(world)
    world.mapNames[5] = "Marche de l'Ouest"
    Palette(world).MapNames[5] = "Westfall"
    Open(world)
    world:Type("*westfall")
    equal(table.concat(Results(world), " "), "maps:5", "by its English name")
    local row = Palette(world).Window:GetRows()[1]
    equal(row.Name:GetText(), "Marche de l'Ouest", "named in the client's language")
    equal(row.Subtitle:GetText(), "Westfall", "its English name, which found it")

    Reopen(world)
    world:Type("*marche")
    equal(table.concat(Results(world), " "), "maps:5", "by its name")
    equal(Palette(world).Window:GetRows()[1].Subtitle:GetText(), "Eastern Kingdoms", "its continent")
end)

test("the generated English names cover the world map's zones", function(world)
    local names = Palette(world).MapNames
    equal(names[1436], "Westfall", "Westfall")
    equal(names[1427], "Searing Gorge", "Searing Gorge")
    equal(names[1453], "Stormwind City", "a city")
    equal(names[1415], "Eastern Kingdoms", "a continent")
    equal(names[947], "Azeroth", "the world")
end)

-- Nearby ------------------------------------------------------------------------------

-- A few trainers and services on Elwynn Forest (map 1, continent 0: a
-- percent of the map is 10 yards) and one on Durotar (map 2, continent 1).
-- The player is a Horde mage, at the map's top left corner. The weapon master
-- teaches daggers, which a mage can learn, and axes, which one can't.
local function UseServices(world)
    Palette(world).Services = {
        class = {
            MAGE = {
                { 101, "H", "1@10,10", "Near Mage" },
                { 102, "H", "1@50,50", "Far Mage" },
                { 103, "A", "1@1,1", "Alliance Mage" },
                { 104, "H", "2@0.5,0.5", "Durotar Mage" },
            },
            ROGUE = { { 111, "AH", "1@20,20", "Neutral Rogue" } },
        },
        profession = {
            [171] = {
                { 201, "H", "1@5,5", "Journeyman Alchemist", 75 },
                { 202, "H", "1@30,30", "Expert Alchemist", 150 },
                { 203, "H", "1@60,60", "Forever's Alchemist" },
            },
        },
        weapon = {
            [196] = { { 501, "H", "1@70,70", "Weapon Master" } },
            [1180] = { { 501, "H", "1@70,70", "Weapon Master" } },
        },
        weaponSkills = { [196] = { "Axes", 79 }, [1180] = { "Daggers", 1501 } },
        service = {
            flightMaster = { { 301, "H", "1@40,40", "Wind Rider" } },
            mailbox = { { 401, "H", "1@3,4/2@90,90" } },
        },
        frFR = { [101] = "Mage proche" },
    }
end

local function NearbyRow(world, index)
    local row = Palette(world).Window:GetRows()[index]
    return row.Name:GetText(), row.Subtitle:GetText(), row.Value:GetText()
end

local function Yards(world, yards)
    return world.L["interface.palette.nearby.yards"]:format(yards)
end

test("the nearby plugin lists the nearest of each kind, the player's class trainer first", function(world)
    UseServices(world)
    Open(world)
    world:Type("&")
    equal(
        table.concat(Results(world), " "),
        "nearby:class.MAGE nearby:flightMaster nearby:mailbox nearby:weapon.1180 nearby:profession.171 nearby:class.ROGUE",
        "the player's class, the services, the weapon skills, the professions, the other classes"
    )
    local name, where, distance = NearbyRow(world, 1)
    equal(name, world.L["interface.palette.nearby.class.MAGE"], "what it is")
    local trainer = GetLocale() == "frFR" and "Mage proche" or "Near Mage"
    equal(where, trainer .. " (Elwynn Forest)", "who, in the client's language, and where: not the Alliance's")
    equal(distance, Yards(world, "141"), "how far")
    name, where, distance = NearbyRow(world, 3)
    equal(name, world.L["interface.palette.nearby.mailbox"], "a mailbox")
    equal(where, "Elwynn Forest", "has no name")
    equal(distance, Yards(world, "50"), "how far")
end)

test("the nearest changes with where the player is, and stays on their continent", function(world)
    UseServices(world)
    world:StandAt(480, 480)
    Open(world)
    world:Type("&")
    local _, where = NearbyRow(world, 1)
    equal(where, "Far Mage (Elwynn Forest)", "the nearer one now")

    world:StandAt(0, 0, 1)
    Reopen(world)
    world:Type("&")
    equal(table.concat(Results(world), " "), "nearby:class.MAGE nearby:mailbox", "only what the continent holds")
    _, where = NearbyRow(world, 1)
    equal(where, "Durotar Mage (Durotar)", "the one on this continent")

    world:StandAt(0, 0, 0, 34)
    Reopen(world)
    world:Type("&")
    equal(#Results(world), 0, "nothing in an instance: the game gives no position")
end)

test("Enter places the map pin on the nearest one and tracks it", function(world)
    UseServices(world)
    Open(world)
    world:Type("&")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    equal(titles[1], world.L["interface.palette.actions.pin"], "Enter's action")
    equal(titles[2], world.L["interface.palette.actions.map"], "then its map")
    expect(tContains(titles, world.L["interface.encyclopedia.open"]), "opened in the encyclopedia")
    Enter(world)
    equal(world.waypoint.uiMapID, 1, "on its map")
    equal(world.waypoint.position.x, 0.1, "on the trainer")
    equal(world.waypoint.position.y, 0.1, "on the trainer")
    expect(world.superTrackingWaypoint, "tracked")
    equal(#world.openWorldMapCalls, 0, "the map stays closed")
    expect(not IsOpen(world), "closed")
end)

test("Enter places the map pin with Map pin off", function(world)
    world:Setting("map.pin.enabled"):SetValue(false)
    UseServices(world)
    Open(world)
    world:Type("&")
    Enter(world)
    equal(world.waypoint.uiMapID, 1, "on its map")
    equal(world.waypoint.position.x, 0.1, "on the trainer")
    expect(world.superTrackingWaypoint, "tracked")
end)

test("Show Map places the pin and opens the world map on its zone, from the key press", function(world)
    UseServices(world)
    Open(world)
    world:Type("&")
    world:PressKey("DOWN")
    world:PressKey(KEY)
    world:PressKey("DOWN")
    Enter(world)
    equal(world.waypoint.position.x, 0.4, "on the flight master")
    equal(world.openWorldMapCalls[1].mapID, 1, "its zone")
    expect(world.openWorldMapCalls[1].hardware, "from the key press")
end)

test("a kind is found in every search by its title, in English too, and by its keywords", function(world)
    UseServices(world)
    Open(world)
    world:Type("flight master")
    expect(tContains(Results(world), "nearby:flightMaster"), "by its English title, in every language")
    Reopen(world)
    world:Type(world.L["interface.palette.nearby.class.ROGUE"])
    expect(tContains(Results(world), "nearby:class.ROGUE"), "by its title")
    Reopen(world)
    world:Type("&fp")
    equal(table.concat(Results(world), " "), "nearby:flightMaster", "by a keyword")
    Reopen(world)
    world:Type("&zzz")
    equal(#Results(world), 0, "nothing else")
end)

test("a profession trainer who can't raise the player's skill cap is passed over", function(world)
    UseServices(world)
    local function Alchemist()
        Open(world)
        world:Type("&" .. world.L["interface.palette.nearby.profession.171"])
        local _, where = NearbyRow(world, 1)
        world:PressKey("ESCAPE")
        return where
    end
    equal(Alchemist(), "Journeyman Alchemist (Elwynn Forest)", "without the profession: the nearest")

    world.professions[1] = { skillLine = 171, rank = 60, maxRank = 75 }
    equal(Alchemist(), "Expert Alchemist (Elwynn Forest)", "the nearest teaching past the cap")
    Open(world)
    world:Type("&")
    equal(Results(world)[2], "nearby:profession.171", "the player's professions come after their class")
    world:PressKey("ESCAPE")

    world.professions[1].maxRank = 150
    equal(Alchemist(), "Expert Alchemist (Elwynn Forest)", "none teaches higher: the highest still")

    world:StandAt(590, 590)
    equal(Alchemist(), "Forever's Alchemist (Elwynn Forest)", "one of unknown rank counts")
end)

test("a weapon master is listed for each weapon skill the player could learn", function(world)
    UseServices(world)
    world.spellNames[1180] = "Dagues"
    Open(world)
    world:Type("&daggers")
    equal(table.concat(Results(world), " "), "nearby:weapon.1180", "by the skill's English name, in every language")
    local name, where, distance = NearbyRow(world, 1)
    equal(name, world.L["interface.palette.nearby.weapon"]:format("Dagues"), "the skill as the client names it")
    equal(where, "Weapon Master (Elwynn Forest)", "who and where")
    equal(distance, Yards(world, "990"), "how far")
    Enter(world)
    equal(world.waypoint.position.x, 0.7, "the pin on the weapon master")

    Open(world)
    world:Type("&dagues")
    equal(table.concat(Results(world), " "), "nearby:weapon.1180", "by the client's name")
    Reopen(world)
    world:Type("&weapon master")
    equal(table.concat(Results(world), " "), "nearby:weapon.1180", "every skill to learn: not axes, which mages can't")

    world.playerSpells[1180] = true
    Reopen(world)
    world:Type("&daggers")
    equal(#Results(world), 0, "nothing once the skill is known")
end)

test("the generated services are named in both languages", function(world)
    local services = Palette(world).Services
    local function Named(id)
        local key = "interface.palette.nearby." .. id
        expect(world.ns:GetLocaleString("enUS", key), "in English: " .. id)
        expect(world.ns:GetLocaleString("frFR", key), "in French: " .. id)
    end
    for class in pairs(services.class) do
        Named("class." .. class)
    end
    for skillLine in pairs(services.profession) do
        Named("profession." .. skillLine)
    end
    for service in pairs(services.service) do
        Named(service)
    end
    Named("weapon")
    for spellID in pairs(services.weapon) do
        local name, classes = unpack(services.weaponSkills[spellID] or {})
        expect(type(name) == "string" and type(classes) == "number", "a weapon skill's name and classes: " .. spellID)
    end
    expect(services.class.ROGUE and services.profession[186] and services.service.flightMaster, "all three kinds")
    expect(services.weapon[1180], "and the weapon masters, by weapon skill")
    local trainer = services.class.ROGUE[1]
    expect(type(trainer[1]) == "number" and trainer[3]:find("^%d+@[%d.]+,[%d.]+"), "an entry: its ID and spawns")
end)

test("a quest is tracked or untracked from its actions, the palette left open", function(world)
    UseQuests(world)
    Open(world)
    world:Type("!hogger")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    equal(titles[1], world.L["interface.palette.actions.questLog"], "shown in the log first")
    equal(titles[2], world.L["interface.palette.actions.track"], "then tracked")
    expect(tContains(titles, world.L["interface.palette.actions.link"]), "linked in chat")
    expect(tContains(titles, world.L["interface.encyclopedia.open"]), "opened in the encyclopedia")
    world:PressKey("DOWN")
    Enter(world)
    expect(C_QuestLog.GetQuestWatchType(176) ~= nil, "tracked")
    expect(IsOpen(world), "still open")
    titles = Palette(world).Actions:GetTitles()
    equal(titles[2], world.L["interface.palette.actions.untrack"], "now untracked from there")
    Enter(world)
    expect(C_QuestLog.GetQuestWatchType(176) == nil, "untracked")
end)

-- Options -------------------------------------------------------------------------

-- Types "#<label>" and picks the option at `path` among the results.
local function PickOption(world, label, path)
    Open(world)
    world:Type("#" .. label)
    local keys, picked = Results(world)
    local target = "options:" .. path
    for _ = 1, #keys do
        if picked == target then
            return true
        end
        world:PressKey("DOWN")
        _, picked = Results(world)
    end
    return false
end

local function PickedRow(world)
    local _, picked = Palette(world).Window:GetResults()
    for _, row in ipairs(Palette(world).Window:GetRows()) do
        if row.entry.key == picked then
            return row
        end
    end
end

-- The first setting of `settingType` the player can change now.
local function FindSetting(world, settingType)
    for _, setting in ipairs(world.ns.SettingsPanel:GetAllSettings()) do
        local entry = setting.entry
        if entry and entry.type == settingType and world.ns.SettingsPanel:IsSettingInEffect(setting.feature, entry) then
            return setting, world.L[world.ns.SettingsPanel:GetLabelKey(setting.feature, entry)]
        end
    end
end

test("Enter flips an option's checkbox, the palette left open", function(world)
    local path = "interface.encyclopedia.itemMenu"
    expect(PickOption(world, world.L[path], path), "found by its label")
    local row = PickedRow(world)
    expect(row.Toggle:IsShown() and row.ToggleCheck:IsShown(), "its checkbox, checked")
    equal(
        row.Subtitle:GetText(),
        world.L["interface.encyclopedia.title"] .. " " .. PARENS_TEMPLATE:format(world.L["core.pages.interface"]),
        "its feature and page"
    )
    Enter(world)
    equal(world:Setting(path):GetValue(), false, "unchecked")
    expect(IsOpen(world), "still open")
    expect(not PickedRow(world).ToggleCheck:IsShown(), "drawn unchecked")
    Enter(world)
    equal(world:Setting(path):GetValue(), true, "checked again")
end)

test("Enter lists a dropdown's choices, the one chosen picked, and picks another", function(world)
    local setting, label = FindSetting(world, "dropdown")
    local entry = setting.entry
    expect(PickOption(world, label, setting.path), "found")
    Enter(world)
    local titles, picked = Palette(world).Actions:GetTitles()
    local current
    for index, option in ipairs(entry.options) do
        if option == setting.feature.db[entry.key] then
            current = index
        end
    end
    equal(picked, current, "the choice made picked")
    equal(#titles, #entry.options + 1, "every choice, and Open in Options")
    local target = current % #entry.options + 1
    for _ = current, target - 1 + (target < current and #entry.options or 0) do
        world:PressKey("DOWN")
    end
    Enter(world)
    equal(setting.feature.db[entry.key], entry.options[target], "another chosen")
    expect(Palette(world).Actions:IsShown(), "the choices still listed")
end)

test("an option that can't be changed now is grey, and Enter opens its page of Options", function(world)
    local path = "interface.palette.encyclopediaPrefix"
    world:Setting("interface.palette.encyclopedia"):SetValue("off")
    local label = world.L["interface.palette.pluginPrefix"]
    expect(PickOption(world, label, path), "found")
    local row = PickedRow(world)
    local color = row.Name.textColor
    equal(color.r .. " " .. color.g .. " " .. color.b, "0.5 0.5 0.5", "grey")
    Enter(world)
    equal(world.openedSettings, world.L["core.pages.palette"], "Options on its page")
    expect(not IsOpen(world), "closed")
end)

-- Bags ------------------------------------------------------------------------------

local function UseBags(world)
    world.bags[0] = { "LINEN", "LINEN2", "HEARTH" }
    world.itemIDs.LINEN, world.itemIDs.LINEN2, world.itemIDs.HEARTH = 2589, 2589, 6948
    world.counts.LINEN, world.counts.LINEN2 = 20, 7
    world.itemNames[2589], world.itemNames[6948] = "Linen Cloth", "Hearthstone"
end

test("the bags plugin finds bag items by name, one result per item", function(world)
    UseBags(world)
    Open(world)
    world:Type("%")
    equal(table.concat(Results(world), " "), "bags:2589 bags:6948", "every item, in the bags' order")
    equal(Palette(world).Window:GetRows()[1].Value:GetText(), "27", "its stacks counted together")
    Reopen(world)
    world:Type("hearth")
    equal(Results(world)[1], "bags:6948", "in every search")
end)

test("a bag item on cooldown shows the time left, under its count", function(world)
    UseBags(world)
    world.itemCooldowns[6948] = world.now + 1800
    world.itemCooldowns[2589] = world.now + 90
    Open(world)
    world:Type("%")
    local linen, hearth = unpack(Palette(world).Window:GetRows())
    equal(hearth.Value:GetText(), MINUTE_ONELETTER_ABBR:format(30), "in place of a count")
    equal(hearth.Note:GetText(), "", "alone")
    equal(linen.Value:GetText(), "27", "the count stays")
    equal(linen.Note:GetText(), MINUTE_ONELETTER_ABBR:format(2), "under it")

    world:Elapse(60)
    equal(linen.Note:GetText(), SECOND_ONELETTER_ABBR:format(30), "counting down while the palette shows")
    world:Elapse(31)
    equal(linen.Note:GetText(), "", "gone once over")
    equal(hearth.Value:GetText(), MINUTE_ONELETTER_ABBR:format(29), "the others still counting")

    world.itemCooldowns[6948] = world.now + 1
    Reopen(world)
    world:Type("%")
    equal(Palette(world).Window:GetRows()[2].Value:GetText(), "", "the global cooldown isn't shown")
end)

test("the countdown stops with the palette", function(world)
    local function Tickers()
        local count = 0
        for _, timer in ipairs(world.timers) do
            if timer.interval and not timer.cancelled then
                count = count + 1
            end
        end
        return count
    end
    local before = Tickers()
    Open(world)
    equal(Tickers(), before + 1, "ticking while open")
    world:PressKey("ESCAPE")
    equal(Tickers(), before, "stopped once closed")
end)

local function Glowing(world)
    local glowing = {}
    for slot, button in ipairs(world.buttons) do
        for _, texture in ipairs(world.textures) do
            local frame = texture.atlas == "bags-glow-white" and texture:GetParent()
            if frame and frame:IsShown() and frame:GetParent() == button then
                table.insert(glowing, slot)
            end
        end
    end
    return table.concat(glowing, " ")
end

test("Enter shows a bag item in the bags, its slot glowing", function(world)
    UseBags(world)
    world:CloseBags()
    Open(world)
    world:Type("%hearth")
    Enter(world)
    equal(Ran(world), "OPENALLBAGS", "the game opens the bags")
    world:OpenBags()
    world.ns:RefreshItemButtons()
    equal(Glowing(world), "3", "its slot glows")
    world:Elapse(5)
    equal(Glowing(world), "", "for a few seconds")

    world:PressKey(KEY)
    world:Type("%linen")
    Enter(world)
    equal(Ran(world), "OPENALLBAGS", "the bags open already: not closed")
    equal(Glowing(world), "1", "its first stack glows")
end)

test("Enter uses a bag item or links it, as the player chose", function(world)
    UseBags(world)
    world:Bind("ENTER", "OPENCHAT")
    world:Setting("interface.palette.bagsEnter"):SetValue("use")
    Open(world)
    world:Type("%hearth")
    Enter(world)
    equal(world.itemUses[1], "0 3", "used through the secure button, from the key press")

    world:Setting("interface.palette.bagsEnter"):SetValue("link")
    world:PressKey(KEY)
    world:Type("%linen")
    Enter(world)
    equal(world.chatLinks[#world.chatLinks], C_Container.GetContainerItemInfo(0, 1).hyperlink, "linked")
    world:PressKey(KEY)
    world:Type("%linen")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    equal(titles[1], world.L["interface.palette.actions.link"], "Link in chat first")
    expect(tContains(titles, world.L["interface.palette.actions.showInBags"]), "shown in the bags")
    expect(tContains(titles, world.L["interface.palette.actions.use"]), "used")
    expect(tContains(titles, world.L["interface.encyclopedia.open"]), "opened in the encyclopedia")
end)

-- Spells ----------------------------------------------------------------------------

-- A mage's tab: the Teleport flyout (Stormwind known, Ironforge not yet) and
-- the Portal one, its Stormwind portal out of runes.
local function UseMage(world)
    table.insert(world.spellBook, { name = "Arcane", icon = 135932, spells = { { flyoutID = 1 }, { flyoutID = 2 } } })
    world.flyouts[1] = {
        name = "Teleport",
        icon = 135763,
        slots = { { spellID = 3561 }, { spellID = 3562, known = false } },
    }
    world.flyouts[2] = { name = "Portal", icon = 135748, slots = { { spellID = 10059 } } }
    world.unusableSpells[10059] = true
end

-- The spells plugin's result for the spell, as it finds it now.
local function SpellResult(world, spellID)
    for _, result in ipairs(Palette(world).Spells:Search("", {})) do
        if result.id == spellID then
            return result
        end
    end
end

test("the spells plugin lists the spellbook's castable spells, its flyouts' known ones", function(world)
    UseMage(world)
    Open(world)
    world:Type("/")
    equal(
        table.concat(Results(world), " "),
        "spells:1766 spells:53 spells:8676 spells:1752 spells:703 spells:5277 spells:3561 spells:10059",
        "no passive spell, hidden tab nor unknown teleport, in the spellbook's order"
    )
    equal(SpellResult(world, 3561).subtitle, "Teleport", "a flyout's spell under its name")
    equal(SpellResult(world, 1766).subtitle, "General", "a tab's under the tab's")
end)

test("Enter casts a spell found in every search, from the key press", function(world)
    UseMage(world)
    Open(world)
    -- Teleport, Téléportation (its city's name finds the city's map first).
    world:Type(C_Spell.GetSpellName(3561):match("^([^:%s]+)"))
    equal(Results(world)[1], "spells:3561", "found by a word of its name")
    Enter(world)
    equal(table.concat(world.casts, ", "), C_Spell.GetSpellName(3561), "cast")
    expect(not IsOpen(world), "closed")
    equal(OwnOverrides(world), 0, "no override left")
end)

test("the spells cast recently come first", function(world)
    Open(world)
    world:Type("/evas")
    Enter(world)
    world:PressKey(KEY)
    world:Type("/")
    equal(Results(world)[1], "spells:5277", "Evasion first")
end)

test("a spell that can't be cast is grey, one on cooldown shows the time left", function(world)
    UseMage(world)
    world.cooldowns[5277] = world.now + 300
    world.gcdUntil = world.now + 1
    expect(SpellResult(world, 10059).disabled, "a portal without runes")
    expect(not SpellResult(world, 3561).disabled, "a teleport")
    equal(SpellResult(world, 5277).valueEnds, world.now + 300, "counting down its 5 minutes")
    equal(SpellResult(world, 1766).valueEnds, nil, "the global cooldown isn't shown")
end)

test("lists a profession's spells, but the one opening its window", function(world)
    world.professions[1] = { skillLine = 186, spell = 2575, crafting = true, spells = { 2580 } }
    expect(not SpellResult(world, 2575), "the window's (a command)")
    equal(SpellResult(world, 2580).subtitle, GetProfessionInfo(1), "Find Minerals, under its profession")
end)

test("a spell's actions: cast, then link to chat and open in the encyclopedia", function(world)
    UseMage(world)
    Open(world)
    world:Type("/" .. C_Spell.GetSpellName(3561):match("(%S+)$"))
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    equal(titles[1], world.L["interface.palette.actions.cast"], "cast first")
    expect(tContains(titles, world.L["interface.palette.actions.link"]), "linked")
    local open = tIndexOf(titles, world.L["interface.encyclopedia.open"])
    expect(open, "opened in the encyclopedia")
    for _ = 2, open do
        world:PressKey("DOWN")
    end
    Enter(world)
    local picked = world.ns:GetFeature("interface", "encyclopedia").Window:GetPicked()
    expect(picked and picked.kind == "spell" and picked.id == 3561, "the encyclopedia opens on the spell")
    equal(#world.casts, 0, "not cast")
end)

local EVASION = 5277

-- Evasion's Add to action bar, from its actions.
local function AddEvasionToBar(world)
    Open(world)
    world:Type("/evas")
    world:PressKey(KEY)
    equal(Palette(world).Actions:GetTitles()[2], world.L["interface.palette.actions.addToBar"], "after Cast")
    world:PressKey("DOWN")
    Enter(world)
    expect(not IsOpen(world), "closed")
    equal(#world.casts, 0, "not cast")
end

-- The slots of the action buttons glowing.
local function GlowingSlots(world)
    local glowing = {}
    for _, texture in ipairs(world.textures) do
        local frame = texture.atlas == "UI-HUD-ActionBar-IconFrame-Mouseover" and texture:GetParent()
        if frame and frame:IsShown() then
            table.insert(glowing, frame:GetParent().action)
        end
    end
    return table.concat(glowing, " ")
end

local function FillSlots(world, first, last)
    for slot = first, last do
        world.actions[slot] = 53
    end
end

test("Add to action bar puts a spell in the first empty slot, its button glowing", function(world)
    FillSlots(world, 1, 2)
    world.actions[4] = 53
    AddEvasionToBar(world)
    equal(world.actions[3], EVASION, "the main bar's first empty slot")
    equal(world.cursorAction, nil, "nothing left on the cursor")
    equal(GlowingSlots(world), "3", "its button glows")
    world:Elapse(5)
    equal(GlowingSlots(world), "", "for a few seconds")

    AddEvasionToBar(world)
    equal(world.actions[5], EVASION, "the next one")
    equal(GlowingSlots(world), "5", "glowing in turn")
    world:Setting("interface.palette.enabled"):SetValue(false)
    equal(GlowingSlots(world), "", "the glow goes with the palette")
end)

test("Add to action bar fills the bar a stance shows", function(world)
    world:SetBonusBar(1)
    AddEvasionToBar(world)
    equal(world.actions[73], EVASION, "Stealth's bar")
    equal(world.actions[1], nil, "not the bar it replaced")
end)

test("Add to action bar keeps to the bars and buttons shown", function(world)
    FillSlots(world, 1, 12)
    -- Action Bar 2 down to six buttons in Edit Mode, all taken; Action Bar 3 off.
    MultiBarBottomLeft.numButtonsShowable = 6
    FillSlots(world, 61, 66)
    world:ShowActionBar("MultiBarRight", true)
    AddEvasionToBar(world)
    equal(world.actions[25], EVASION, "Action Bar 4, the next one shown")
    equal(world.actions[67], nil, "not a button Edit Mode leaves out")
    equal(world.actions[49], nil, "not a hidden bar")
end)

test("Add to action bar leaves the spell on the cursor when the bars are full", function(world)
    FillSlots(world, 1, 12)
    FillSlots(world, 61, 72)
    AddEvasionToBar(world)
    equal(world.cursorAction, EVASION, "on the cursor, to drop on a slot")
    equal(GlowingSlots(world), "", "no button glows")
    for slot = 1, 180 do
        expect(world.actions[slot] ~= EVASION, "no slot changed")
    end
end)

test("a plugin's prefix can be changed while it's searched, in every search or after it", function(world)
    local panel, palette = world.ns.SettingsPanel, Palette(world)
    local prefix
    for _, entry in ipairs(palette.settings) do
        if entry.key == "encyclopediaPrefix" then
            prefix = entry
        end
    end
    for mode, editable in pairs({ root = true, prefix = true, off = false }) do
        world:Setting("interface.palette.encyclopedia"):SetValue(mode)
        equal(panel:IsSettingInEffect(palette, prefix), editable, mode)
    end
end)

-- Found in review -----------------------------------------------------------------

test("Reset to default is offered only away from the default, an unchecked default too", function(world)
    local setting, label
    for _, candidate in ipairs(world.ns.SettingsPanel:GetAllSettings()) do
        local entry = candidate.entry
        if
            not setting
            and entry
            and entry.type == "toggle"
            and entry.default == false
            and world.ns.SettingsPanel:IsSettingInEffect(candidate.feature, entry)
        then
            setting = candidate
            label = world.L[world.ns.SettingsPanel:GetLabelKey(candidate.feature, entry)]
        end
    end
    local reset = world.L["interface.palette.actions.reset"]
    expect(PickOption(world, label, setting.path), "found")
    world:PressKey(KEY)
    expect(not tContains((Palette(world).Actions:GetTitles()), reset), "not at its default")
    world:PressKey(KEY)
    Enter(world)
    equal(setting.feature.db[setting.entry.key], true, "checked")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    for _ = 1, #titles - 1 do
        world:PressKey("DOWN")
    end
    equal(titles[#titles], reset, "offered once changed")
    Enter(world)
    equal(setting.feature.db[setting.entry.key], false, "back to its default, unchecked")
end)

test("a row drawn by its result shows nothing left from the last one drawn there", function(world)
    AddTestPlugin(world, {
        Search = function()
            return { { id = "plain", title = "Plain", Draw = function() end } }
        end,
    })
    local path = "interface.encyclopedia.itemMenu"
    expect(PickOption(world, world.L[path], path), "an option with its checkbox")
    expect(PickedRow(world).Toggle:IsShown(), "its checkbox")
    world:Type("")
    for _ = 1, 40 do
        world:PressKey("BACKSPACE")
    end
    world:Type("$x")
    local row = Palette(world).Window:GetRows()[1]
    equal(row.entry.key, "test:plain", "drawn on the same row")
    expect(not row.Toggle:IsShown(), "no checkbox left")
end)

test("the mouse wheel picks among the actions while they show", function(world)
    local actions = {
        { id = "a", title = "a", run = print },
        { id = "b", title = "b", run = print },
        { id = "c", title = "c", run = print },
    }
    AddTestPlugin(world, {
        Search = function()
            return {
                { id = "first", title = "First", actions = actions },
                { id = "second", title = "Second", actions = actions },
            }
        end,
    })
    Open(world)
    world:Type("$x")
    local _, picked = Results(world)
    equal(picked, "test:first", "the first result")
    world:PressKey(KEY)
    Palette(world).Window.frame:RunScript("OnMouseWheel", -1)
    local _, action = Palette(world).Actions:GetTitles()
    equal(action, 2, "the next action")
    local _, still = Results(world)
    equal(still, picked, "the result stays picked")
end)

test("a bag item isn't used while a merchant would buy it instead", function(world)
    UseBags(world)
    world:OpenMerchant()
    world:Setting("interface.palette.bagsEnter"):SetValue("use")
    Open(world)
    world:Type("%hearth")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    expect(not tContains(titles, world.L["interface.palette.actions.use"]), "no Use")
    world:PressKey(KEY)
    Enter(world)
    equal(#world.itemUses, 0, "not used")
end)

test("only plugins that remember fill the recently run commands", function(world)
    UseBags(world)
    Open(world)
    world:Type("%hearth")
    Enter(world)
    local recent = Palette(world):GetCharacterStore().recent or {}
    equal(#recent, 0, "a bag item isn't remembered")
end)

test("an option sharing its label with others names the one it sits under", function(world)
    local path = "interface.palette.encyclopediaPrefix"
    expect(PickOption(world, world.L["interface.palette.pluginPrefix"], path), "found")
    equal(
        PickedRow(world).Subtitle:GetText(),
        world.L["interface.encyclopedia.plugins.encyclopedia"]
            .. " "
            .. PARENS_TEMPLATE:format(world.L["core.pages.palette"]),
        "its plugin, on the palette's page"
    )
end)

test("an action a result has of its own leaves out the one another feature adds", function(world)
    local open = "interface.encyclopedia.actions.open"
    AddHogger(world, {
        { id = open, title = "Mine", run = print },
        { id = "other", title = "Other", run = print },
    }, { kind = "item", id = 2589 })
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    equal(table.concat(titles, ", "), "Mine, Other, " .. HideTitle(world), "the encyclopedia's own left out")
end)

test("the footer's prefixes follow a plugin's mode changed while the palette is open", function(world)
    Open(world)
    world:Setting("interface.palette.encyclopedia"):SetValue("root")
    world:Type("x")
    world:PressKey("BACKSPACE")
    equal(
        Palette(world).Footer:GetPrefixes(),
        "@ " .. world.L["combat.targeting.plugins.targets"] .. ", # " .. world.L["interface.palette.plugins.options"],
        "the encyclopedia's prefix gone"
    )
end)

-- Details -------------------------------------------------------------------------

local function Footer(world)
    return Palette(world).Footer:GetTexts()
end

test("the footer says what Enter does, and that the palette key lists more actions", function(world)
    local function Action(id)
        return { id = id, title = id, run = print }
    end
    AddHogger(world, { Action("Open"), Action("Track") })
    Open(world)
    world:Type("spellb")
    local from, enter, enterKey, more, moreKey = Footer(world)
    equal(from, world.L["interface.palette.plugins.commands"], "where it comes from")
    equal(enter, world.L["interface.palette.actions.run"], "Enter runs it")
    equal(enterKey, KEY_ENTER, "Enter's key cap")
    equal(more, world.L["interface.palette.footer.actions"], "the palette key's actions")
    equal(moreKey, KEY, "its key cap")

    Reopen(world)
    world:Type("$hog")
    from, enter = Footer(world)
    equal(enter, "Open", "Enter's action")

    world:PressKey(KEY)
    world:PressKey("DOWN")
    from, enter, enterKey, more, moreKey = Footer(world)
    equal(enter, "Track", "the action picked")
    equal(more, BACK, "Escape goes back")
    equal(moreKey, world.L["interface.palette.keys.escape"], "Escape's key cap")

    world:PressKey("ESCAPE") -- the actions first
    Reopen(world)
    world:Type(">zzqqxx")
    from, enter, enterKey, more = Footer(world)
    expect(enter == nil and more == nil, "nothing picked: no keys")
end)

-- The visible text reading `text` whose parent is `parent` (any parent by default).
local function VisibleText(world, text, parent)
    for _, fontString in ipairs(world.fontStrings) do
        if fontString:IsVisible() and fontString.text == text and (not parent or fontString:GetParent() == parent) then
            return fontString
        end
    end
end

test("the actions are titled with their result's name", function(world)
    AddHogger(world, { { id = "wave", title = "Wave", run = print }, { id = "roar", title = "Roar", run = print } })
    Open(world)
    world:Type("$hog")
    world:PressKey(KEY)
    -- The list of actions: what holds their rows (the picked one, Wave, is named on the palette too).
    local list = assert(VisibleText(world, "Roar"), "the actions listed"):GetParent():GetParent()
    expect(VisibleText(world, "Hogger", list), "Hogger above its actions")
end)

test("a prefix names the plugin searched at the right of the typed text", function(world)
    Open(world)
    local scope = Palette(world).Window.scope
    expect(not scope:IsShown(), "none in every search")
    world:Type(">")
    expect(scope:IsShown(), "shown")
    equal(scope:GetText(), world.L["interface.palette.plugins.commands"], "the plugin's title")
    world:PressKey("BACKSPACE")
    expect(not scope:IsShown(), "gone with the prefix")
end)

test("a thumb shows where the rows sit when they don't all fit", function(world)
    Open(world)
    local thumb = Palette(world).Window.thumb
    expect(thumb:IsShown(), "every command: more than fit")
    world:Type("spellb")
    expect(not thumb:IsShown(), "one result: none")
end)

test("Page Down and Page Up move a page of results, stopping at the ends", function(world)
    Open(world)
    local keys = Results(world)
    world:PressKey("PAGEDOWN")
    local _, picked = Results(world)
    equal(picked, keys[9], "a page down")
    world:PressKey("PAGEUP")
    world:PressKey("PAGEUP")
    _, picked = Results(world)
    equal(picked, keys[1], "back up, stopping at the first")
end)

-- Clicks --------------------------------------------------------------------------

-- The row of the result `key` ("<plugin>:<id>"), shown.
local function RowOf(world, key)
    for _, row in ipairs(Palette(world).Window:GetRows()) do
        if row.entry.key == key then
            return row
        end
    end
end

test("a click runs a result running our own code", function(world)
    local ran = 0
    AddHogger(world, {
        {
            id = "open",
            title = "Open",
            run = function()
                ran = ran + 1
            end,
        },
    })
    Open(world)
    world:Type("$hog")
    local row = RowOf(world, "test:hogger")
    row:RunScript("OnEnter")
    expect(not Palette(world).Clicks:GetOverlay(), "no secure button for our own code")
    world:ClickFrame(row)
    equal(ran, 1, "ran")
    expect(not IsOpen(world), "closed")
end)

test("a click uses a bag item through the secure button laid over its row", function(world)
    UseBags(world)
    world:Setting("interface.palette.bagsEnter"):SetValue("use")
    Open(world)
    world:Type("%hearth")
    RowOf(world, "bags:6948"):RunScript("OnEnter")
    local overlay = Palette(world).Clicks:GetOverlay()
    expect(overlay, "the secure button over the row")
    world:MouseClick(overlay)
    equal(world.itemUses[1], "0 3", "used, from the player's click")
    expect(not IsOpen(world), "closed")
end)

test("a click on a key binding's result picks it and points to Enter", function(world)
    Open(world)
    world:Type("map")
    local keys = Results(world)
    local row = RowOf(world, "commands:" .. keys[#keys > 1 and 2 or 1])
    world:ClickFrame(row)
    equal(Ran(world), "", "a binding can't run from a click")
    expect(IsOpen(world), "still open")
    local _, picked = Palette(world).Window:GetResults()
    equal(picked, row.entry.key, "picked")
    expect(Palette(world).Footer:IsEnterFlashing(), "Enter's key cap lit")
end)

test("a Right Click lists a result's actions", function(world)
    AddHogger(world, { { id = "a", title = "a", run = print }, { id = "b", title = "b", run = print } })
    Open(world)
    world:Type("$hog")
    RowOf(world, "test:hogger"):RunScript("OnClick", "RightButton")
    equal(ActionTitles(world), "a, b, " .. HideTitle(world), "its actions")
end)

test("a quest is found by its text too, just below its title, an objective naming it", function(world)
    world:SetQuests({
        { isHeader = true, title = "Azuremyst Isle" },
        {
            questID = 9454,
            title = "The Great Moongraze Hunt",
            level = 8,
            description = "Hunt the moongraze stags to the north.",
            objectivesText = "Bring 6 Moongraze Stag Tenderloins.",
            objectives = { { text = "Moongraze Stag Tenderloin: 2/6" } },
        },
        {
            questID = 9562,
            title = "Murlocs... Why Here? Why Now?",
            level = 9,
            description = "The murlocs gather near the shore.",
            objectivesText = "Kill Murgurgula and bring her finger.",
            objectives = { { text = "Gurf's Dignity: 0/1" } },
        },
    })
    Open(world)
    world:Type("!tenderloin")
    equal(table.concat(Results(world), " "), "quests:9454", "by an objective")
    equal(
        Palette(world).Window:GetRows()[1].Subtitle:GetText(),
        "Moongraze Stag Tenderloin: 2/6",
        "that objective said"
    )

    Reopen(world)
    world:Type("!shore")
    equal(table.concat(Results(world), " "), "quests:9562", "by its description")
    equal(Palette(world).Window:GetRows()[1].Subtitle:GetText(), "Azuremyst Isle", "its zone when no objective matches")

    Reopen(world)
    world:Type("!moongraze")
    equal(Palette(world).Window:GetRows()[1].Subtitle:GetText(), "Azuremyst Isle", "found by its title: its zone")
end)

test("the footer goes when it has nothing to say", function(world)
    Open(world)
    local footer = Palette(world).Footer
    expect(footer:IsShown(), "shown: the prefixes, the pick")
    world:Type(">zzqqxx")
    expect(not footer:IsShown(), "nothing found, no prefix to name: gone")
    for _ = 1, 6 do
        world:PressKey("BACKSPACE")
    end
    expect(footer:IsShown(), "back with a pick")
end)

test("the options plugin lists every option after its prefix alone", function(world)
    Open(world)
    world:Type("#")
    local keys = Results(world)
    equal(#keys, #world.ns.SettingsPanel:GetAllSettings(), "every option")
    equal(keys[1], "options:" .. world.ns.SettingsPanel:GetAllSettings()[1].path, "in the pages' order")
end)

test("the game's options are found too, and Enter opens Options on them", function(world)
    world:AddGameOption("Advanced", "Enable Swing Timer", "Combat")
    world:AddGameOption("Combat", "Auto Self Cast")
    Open(world)
    world:Type("#swing timer")
    local key = "options:game:Advanced:Enable Swing Timer"
    equal(table.concat(Results(world), " "), key, "found by its label")
    local row = PickedRow(world)
    equal(row.Subtitle:GetText(), "Advanced (Combat)", "its category")
    expect(not (row.Toggle and row.Toggle:IsShown()), "no value shown: only read")
    Enter(world)
    equal(world.openedSettings, "Advanced", "Options on its category")
    equal(world.openedSettingsRow, "Enable Swing Timer", "scrolled to it")
    expect(not IsOpen(world), "closed")

    world:PressKey(KEY)
    world:Type("#combat")
    local keys = Results(world)
    expect(tContains(keys, "options:game:Combat:Auto Self Cast"), "by its category too")
    expect(tContains(keys, key), "a subcategory's by its parent's name")
end)

test("the mouse over a row leaves the pick to the keyboard", function(world)
    Open(world)
    local _, picked = Results(world)
    local rows = Palette(world).Window:GetRows()
    rows[3]:RunScript("OnEnter")
    local _, still = Results(world)
    equal(still, picked, "the pick stays")
    world:PressKey("DOWN")
    local _, next = Results(world)
    equal(next, rows[2].entry.key:gsub("^commands:", ""), "the keyboard moves on from it")
end)

-- Hidden results -----------------------------------------------------------------------

-- A plugin finding three results for "fps" and after its prefix alone, two
-- of them in every search, remembered when run.
local function AddThree(world)
    return AddTestPlugin(world, {
        rootLimit = 2,
        remember = true,
        Search = function(query)
            if query ~= "fps" and query ~= "" then
                return {}
            end
            local found = {}
            for index = 1, 3 do
                table.insert(found, {
                    id = "r" .. index,
                    title = "Result " .. index,
                    subtitle = "Line " .. index,
                    icon = 100 + index,
                    score = 10,
                    actions = { { id = "open", title = "open", run = print } },
                })
            end
            return found
        end,
    })
end

-- Hides the picked result: the palette key, Hide (the last action), Enter.
local function HidePicked(world)
    world:PressKey(KEY)
    world:PressKey("UP")
    Enter(world)
end

-- What the account saved as hidden: "test:r1, test:r2", in the order hidden.
local function SavedHidden(world)
    local keys = {}
    for _, saved in ipairs(Palette(world):GetAccountStore().hidden or {}) do
        table.insert(keys, saved.key)
    end
    return table.concat(keys, ", ")
end

-- Opens the hidden results' window with the button beside the palette's
-- checkbox in Options.
local function OpenHidden(world)
    for _, category in ipairs(world.categories) do
        for _, item in ipairs(category.items) do
            if item.data and item.data.buttonText == world.L["interface.palette.hidden"] then
                item.data.OnButtonClick()
                return ForeverEnhancedPaletteHiddenEditor
            end
        end
    end
    error("no Hidden results button")
end

-- The window's rows shown, by name: "Result 2, Result 1".
local function HiddenRows(editor)
    local shown = {}
    for _, row in ipairs(editor.Rows) do
        if row:IsShown() then
            table.insert(shown, row.Entry.Name:GetText())
        end
    end
    return table.concat(shown, ", ")
end

test("Hide leaves a result out of the list, the next one taking its place and the pick", function(world)
    AddThree(world)
    Open(world)
    world:Type("fps")
    HidePicked(world)
    expect(IsOpen(world), "the palette stays")
    expect(not Palette(world).Actions:IsShown(), "the hidden result's actions close")
    local test, commands = "interface.palette.plugins.test", world.L["interface.palette.plugins.commands"]
    local expected = "[" .. test .. "] test:r2 test:r3 [" .. commands .. "] commands:interface.palette.commands.fps"
    equal(Items(world):sub(1, #expected), expected, "its section filled up to its limit again")
    local _, picked = Results(world)
    equal(picked, "test:r2", "the result now in its place is picked")
    equal(SavedHidden(world), "test:r1", "saved for the account")
    equal(#(Palette(world):GetCharacterStore().recent or {}), 0, "hiding it isn't running it")

    Reopen(world)
    world:Type("$")
    equal(Items(world), "test:r2 test:r3", "left out after the plugin's prefix too")
    world:PressKey("DOWN")
    HidePicked(world)
    equal(Items(world), "test:r2", "the last one hidden")
    _, picked = Results(world)
    equal(picked, "test:r2", "the one above it picked")
end)

test("a hidden result is saved with what the palette drew it with", function(world)
    AddThree(world)
    Open(world)
    world:Type("$")
    HidePicked(world)
    local saved = Palette(world):GetAccountStore().hidden[1]
    equal(saved.title, "Result 1", "its title")
    equal(saved.subtitle, "Line 1", "its grey line")
    equal(saved.icon, 101, "its icon")
    equal(saved.actions, nil, "nothing else")
end)

test("Hide is never Enter's, and an option can't be hidden", function(world)
    AddTestPlugin(world, {
        Search = function()
            return { { id = "bare", title = "Bare" } }
        end,
    })
    Open(world)
    world:Type("$")
    local window = Palette(world).Window
    equal(#window:GetActions(window:GetItems()[1]), 0, "a result without actions gets none")
    Enter(world)
    equal(SavedHidden(world), "", "Enter hides nothing")

    Reopen(world)
    world:Type("#")
    world:PressKey(KEY)
    local titles = Palette(world).Actions:GetTitles()
    expect(#titles > 0, "an option's actions listed")
    expect(not tContains(titles, HideTitle(world)), "no Hide among them")
end)

test("Options lists the hidden results, each shown again from its row, or all at once", function(world)
    AddThree(world)
    Open(world)
    world:Type("$")
    HidePicked(world)
    HidePicked(world)
    world:PressKey("ESCAPE")

    local editor = OpenHidden(world)
    expect(editor:IsShown(), "the window opens")
    equal(HiddenRows(editor), "Result 2, Result 1", "the last hidden first")
    equal(editor.Rows[1].Entry.Subtitle:GetText(), "Line 2", "drawn as the palette drew it")
    equal(editor.Rows[1].Entry.Value:GetText(), "interface.palette.plugins.test", "with the plugin it came from")
    expect(editor.RestoreAll:IsEnabled() and not editor.Empty:IsShown(), "Show all again offered")

    editor.Rows[1].Remove:RunScript("OnClick")
    equal(HiddenRows(editor), "Result 1", "a row's button takes it off the list")
    equal(SavedHidden(world), "test:r1", "and off the account's")
    world:PressKey(KEY)
    world:Type("$")
    equal(Items(world), "test:r2 test:r3", "the palette lists it again")
    HidePicked(world)
    equal(HiddenRows(editor), "Result 2, Result 1", "the window follows what the palette hides")
    world:PressKey("ESCAPE")

    editor.RestoreAll:RunScript("OnClick")
    local popup = world.popups[#world.popups]
    equal(popup.text, world.L["interface.palette.hidden.restoreAllConfirm"], "asks first")
    equal(SavedHidden(world), "test:r1, test:r2", "nothing shown again yet")
    popup.callback()
    equal(SavedHidden(world), "", "all shown again")
    expect(editor.Empty:IsShown() and not editor.RestoreAll:IsEnabled(), "the window says nothing is hidden")
    world:PressKey(KEY)
    world:Type("$")
    equal(Items(world), "test:r1 test:r2 test:r3", "the palette lists them all again")
end)

test("the hidden results' window closes with the feature", function(world)
    local editor = OpenHidden(world)
    world:Setting("interface.palette.enabled"):SetValue(false)
    expect(not editor:IsShown(), "closed")
end)
