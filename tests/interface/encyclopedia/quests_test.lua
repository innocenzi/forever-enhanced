-- The encyclopedia's Quests tab: each zone's quests, those the player can
-- pick up now first, by status, kind and distance, following the player.

local function Encyclopedia(world)
    return world.ns:GetFeature("interface", "encyclopedia")
end

local function Tab(world)
    return Encyclopedia(world).QuestsTab
end

local function Window(world)
    return Encyclopedia(world).Window
end

-- Opens the window on the Quests tab, its catalog built.
local function ShowTab(world)
    Window(world):Open(nil, nil, nil, false, "quests")
    for _ = 1, 5 do
        world:NextFrame()
    end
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

-- A QUESTS line (database.lua): its level, giver (startedBy) and zone, other
-- fields by index.
local function Quest(id, name, level, side, giver, zone, fields)
    fields = fields or {}
    fields[1], fields[2], fields[3] = tostring(id), name, tostring(level)
    fields[4] = fields[4] or "1"
    fields[5], fields[6], fields[14] = side, giver, zone and tostring(zone)
    return Line(fields, 27)
end

-- An NPCS line: its spawns, and the dungeon it is in.
local function NPC(id, name, spawns, dungeon)
    return Line({ tostring(id), name, "", "10", "10", "0", "", spawns, [15] = dungeon }, 15)
end

-- Quests around Elwynn Forest (the fake client's map 1, on continent 0,
-- where the player stands at 0,0, a world position in yards: map 1 spans
-- 1000 yards from the origin), Westfall (5), Stormwind City (6) and Durotar
-- (2, on continent 1), for an Alliance human mage of level 12. Westfall's
-- spawns have no world position in the fake client: no distance there.
--   available in Elwynn: 1001 and 1014 (100 yd, Ma Stonefield), 1005 (300 yd,
--     an elite one from a poster), 1002 (450 yd), 1012 (filed under
--     Westfall, its giver standing in both zones, 707 yd), 1003 and 1010
--     (1,240 yd), 1004 (started by an item), 1018 (a dungeon's, its giver
--     inside: no distance); 1014 is the mage's category quest;
--   in the quest log 1009, completed 1008; not yet 1006 (level 14) and
--     1007 (after 1010); never 1011 (Horde only) and 1015 (warriors only);
--   left out by default: 1017 (Darkmoon Faire's), 1019 (PvP), 1020
--     (repeatable), 1021 (grey for the player);
--   elsewhere: 1013 (Westfall), 1016 (Lunar Festival's, in Stormwind City,
--     given by no one), 1023 (Durotar), 1024 (in Durotar, after 1023),
--     1022 (Cooking's, without a zone).
local function UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = Lines({
        Quest(1001, "Princess Must Die!", 9, "A", "n101", 1),
        Quest(1002, "The Fargodeep Mine", 7, "A", "n102", 1),
        Quest(1003, "Bounty on Murlocs", 8, "A", "n103", 1),
        Quest(1004, "A Letter Undelivered", 5, "A", "i301", 1),
        Quest(1005, "Wanted: Hogger", 11, "A", "o201", 1, { [15] = "elite" }),
        Quest(1006, "The Defias Brotherhood", 14, "A", "n101", 1, { [4] = "14" }),
        Quest(1007, "Report to Thomas", 9, "A", "n102", 1, { [10] = "1010" }),
        Quest(1008, "A Threat Within", 6, "A", "n102", 1),
        Quest(1009, "Kobold Candles", 6, "A", "n102", 1),
        Quest(1010, "Brotherhood Bounty", 10, "A", "n103", 1),
        Quest(1011, "Tirisfal Errand", 8, "H", "n101", 1),
        Quest(1012, "Report to Gryan Stoutmantle", 10, "A", "n105", 5),
        Quest(1013, "The People's Militia", 12, "A", "n104", 5),
        Quest(1014, "Mage Training", 10, "AH", "n101", 1, { [17] = "161", [20] = "128" }),
        Quest(1015, "Warrior Training", 10, "AH", "n102", 1, { [17] = "81", [20] = "1" }),
        Quest(1016, "Lunar Festival Invitation", 10, "AH", "", 6, { [17] = "366" }),
        Quest(1017, "The Darkmoon Faire", 10, "AH", "n103", 1, { [17] = "364" }),
        Quest(1018, "Deadmines Run", 12, "A", "n106", 1, { [4] = "10", [15] = "dungeon" }),
        Quest(1019, "Arena Duty", 12, "A", "n102", 1, { [15] = "pvp" }),
        Quest(1020, "Daily Bread", 12, "A", "n101", 1, { [15] = "repeatable" }),
        Quest(1021, "Old Chores", 2, "A", "n101", 1),
        Quest(1022, "A Cooking Lesson", 10, "AH", "", nil, { [17] = "304" }),
        Quest(1023, "Durotar Supplies", 10, "AH", "n107", 2),
        Quest(1024, "Gornek's Errand", 11, "AH", "n107", 2, { [10] = "1023" }),
    })
    data.NPCS = Lines({
        NPC(101, "Ma Stonefield", "1@10,0"),
        NPC(102, "Marshal Dughan", "1@0,45"),
        NPC(103, "Guard Thomas", "1@0,124"),
        NPC(104, "Gryan Stoutmantle", "5@56,47"),
        NPC(105, "Deputy Rainer", "1@50,50/5@10,10"),
        NPC(106, "Defias Traitor", "1@20,20", "1581"),
        NPC(107, "Gornek", "2@50,50"),
    })
    data.OBJECTS = Lines({ Line({ "201", "Wanted Poster", "1", "1@30,0" }, 8) })
    data.ITEMS = Lines({ Line({ "301", "Sealed Letter", "1" }, 9) })
    data.SORTS = Lines({ "81\tWarrior", "161\tMage", "304\tCooking", "364\tDarkmoon Faire", "366\tLunar Festival" })
    data.SPELLS, data.SKILLS, data.FOCI, data.NAMES = nil, nil, nil, nil
    -- The letter's icon, on the page of the quest it starts.
    world.itemIcons[301] = 130301
    world.player.faction = "Alliance"
    world.player.race = "Human"
    world.player.level = 12
    world.completedQuests[1008] = true
    world:SetQuests({ { questID = 1009, title = "Kobold Candles" } })
    Encyclopedia(world).Sources:Changed()
end

-- The data, then the window on the Quests tab, its catalog built.
-- `startsOnPage`: Ma Stonefield's page links quests she starts.
local function Open(world, startsOnPage)
    UseData(world)
    if startsOnPage then
        local data = Encyclopedia(world).Data
        data.NPCS = data.NPCS:gsub("^101\t[^\n]*", function()
            return Line({ "101", "Ma Stonefield", "", "10", "10", "0", "", "1@10,0", "1001,1006" }, 15)
        end)
        Encyclopedia(world).Sources:Changed()
    end
    ShowTab(world)
end

-- The list's items: "[available 9]" for a label, a quest's ID.
local function Listed(world)
    local items = {}
    for _, item in ipairs(Tab(world):GetItems()) do
        if item.label then
            table.insert(items, ("[%s %d]"):format(item.status, item.count))
        else
            table.insert(items, tostring(item.id))
        end
    end
    return table.concat(items, " ")
end

-- The row shown for a quest.
local function Row(world, questID)
    for _, row in ipairs(Tab(world):GetRows()) do
        if row.entry and row.entry.id == questID then
            return row
        end
    end
    error("no row for " .. questID)
end

local function Entry(world, menu, text)
    return assert(world:MenuEntry(menu, text), "no entry " .. tostring(text))
end

local function FilterEntry(world, text, submenu)
    local menu = world:DropdownMenu(Tab(world).FilterDropdown)
    if submenu then
        menu = Entry(world, menu, submenu).children
    end
    return Entry(world, menu, text)
end

-- Clicks an entry of the filter dropdown (`submenu`: the submenu it's in).
local function PickFilter(world, text, submenu)
    world:PickDropdownEntry(Tab(world).FilterDropdown, FilterEntry(world, text, submenu))
end

local function Status(world, status)
    return world.L["interface.encyclopedia.questsTab.status." .. status]
end

local function Kind(world, kind)
    return world.L["interface.encyclopedia.questsTab.kinds." .. kind]
end

local function QuestTypes(world)
    return world.L["interface.encyclopedia.questsTab.questTypes"]
end

-- Shows these statuses only.
local function Show(world, statuses)
    local wanted = {}
    for _, status in ipairs(statuses) do
        wanted[status] = true
    end
    for _, status in ipairs({ "available", "inLog", "notYet", "completed", "never" }) do
        local entry = FilterEntry(world, Status(world, status))
        if entry.isSelected() ~= (wanted[status] == true) then
            world:PickDropdownEntry(Tab(world).FilterDropdown, entry)
        end
    end
end

-- The Encyclopedia tab's search box.
local function SearchBox(world)
    return Encyclopedia(world).SearchTab.SearchBox
end

-- Types into the Encyclopedia tab's search box, the window shown on that tab.
local function Search(world, text)
    Window(world):SelectTab("search")
    local box = SearchBox(world)
    box.text = text
    box:RunScript("OnTextChanged", true)
    world:NextFrame()
end

-- Types into the Quests tab's own search box, searched on the next frame.
local function QuestSearch(world, text)
    local box = Tab(world).SearchBox
    box.text = text
    box:RunScript("OnTextChanged", true)
    world:NextFrame()
end

local function Yards(world, yards)
    return world.L["interface.encyclopedia.questsTab.yards"]:format(yards)
end

local DEFAULT = "1001 1014 1005 1002 1012 1003 1010 1004 1018"

-- Lists ----------------------------------------------------------------------------

test("the tab lists the current zone's available quests, nearest first, built as it first shows", function(world)
    UseData(world)
    Window(world):Open(nil, nil, nil, false, "quests")
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.loading"], "loading at first")
    expect(Tab(world).Catalog:IsBuilding(), "built over frames")
    world:NextFrame()
    equal(Tab(world):GetListStatus(), nil, "built")
    equal(Listed(world), DEFAULT, "nearest first, then those without a distance by level, no label")
    equal(Tab(world).ScopeDropdown:GetText(), "Elwynn Forest " .. PARENS_TEMPLATE:format(9), "the zone named")
    equal(Window(world):GetTabButton("quests").tooltipText, QUESTS_LABEL, "its side tab: the game's own name")
    expect(Window(world):GetTabButton("quests"):IsShown(), "under the Encyclopedia tab's")
end)

test("the scope runs across the pane's top, the search box and the filter under it, then the list", function(world)
    Open(world)
    local tab = Tab(world)
    local scope, box, filter = tab.ScopeDropdown, tab.SearchBox, tab.FilterDropdown
    local pane = scope:GetParent()
    equal(box:GetParent(), pane, "the box in the tab's own pane")
    equal(scope:GetLeft() - pane:GetLeft(), 6, "the scope's art lined up with the box's (measured in game)")
    equal(pane:GetRight() - scope:GetRight(), 7, "and with the filter's")
    expect(scope:GetWidth() > 250, "the whole pane wide")
    expect(box:GetTop() <= scope:GetBottom() - 8, "the box under the scope")
    equal(box:GetTop(), filter:GetTop() + 1, "the filter beside the box")
    equal(filter:GetLeft() - box:GetRight(), 4, "right of it")
    equal(pane:GetRight() - filter:GetRight(), 8, "at the pane's right")
    -- The game's "Filter" and "Filtre" are as long: room to type in both languages.
    expect(box:GetWidth() >= 150, "room to type: " .. box:GetWidth())
    expect(tab:GetRows()[1]:GetTop() <= box:GetBottom(), "the list under them")
end)

test("a zone lists the quests filed there and those given there, a category quest naming its category", function(world)
    Open(world)
    local row = Row(world, 1012)
    equal(row.Name:GetText(), "Report to Gryan Stoutmantle", "filed under Westfall, given here")
    equal(row.Subtitle:GetText(), "Deputy Rainer", "its giver")
    equal(row.Note:GetText(), Yards(world, "707"), "its distance")
    equal(row.Value:GetText(), "1", "the level it requires")
    equal(
        Row(world, 1014).Subtitle:GetText(),
        "Ma Stonefield " .. PARENS_TEMPLATE:format(C_CreatureInfo.GetClassInfo(8).className),
        "a class's quest, tagged"
    )
    equal(Row(world, 1004).Subtitle:GetText(), "Sealed Letter", "the item starting it")
    equal(Row(world, 1004).Note:GetText(), "", "no distance")
    equal(Row(world, 1018).Note:GetText(), "", "a giver inside a dungeon: no distance")
    equal(Row(world, 1003).Note:GetText(), Yards(world, "1,240"), "large distances grouped")
    equal(Row(world, 1005).Subtitle:GetText(), "Wanted Poster", "an object starting it")
    local subtitle = Row(world, 1001).Subtitle.textColor
    equal(subtitle.r, (world.ns.EntryRows.SUBTITLE_COLOR:GetRGB()), "grey")
    for _, item in ipairs(Tab(world):GetItems()) do
        expect(item.id ~= 1013 and item.id ~= 1023, "not another zone's")
    end
end)

test("a category lists its quests wherever they are, a holiday's whatever the Holiday quests filter", function(world)
    Open(world)
    local categories = Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children
    world:PickDropdownEntry(
        Tab(world).ScopeDropdown,
        Entry(world, categories, "Lunar Festival " .. PARENS_TEMPLATE:format(1))
    )
    equal(Listed(world), "1016", "in Stormwind City, a holiday's")
    equal(Row(world, 1016).Subtitle:GetText(), "Stormwind City", "given by no one: its zone")
    expect(not FilterEntry(world, Kind(world, "holiday"), QuestTypes(world)).isSelected(), "holidays left out")

    local mage = C_CreatureInfo.GetClassInfo(8).className
    categories = Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children
    world:PickDropdownEntry(
        Tab(world).ScopeDropdown,
        Entry(world, categories, mage .. " " .. PARENS_TEMPLATE:format(1))
    )
    equal(Listed(world), "1014", "the mage's")
    equal(Row(world, 1014).Subtitle:GetText(), "Ma Stonefield", "not tagged in its own category")
    equal(Tab(world).ScopeDropdown:GetText(), mage .. " " .. PARENS_TEMPLATE:format(1), "named")
end)

test("a quest's row shows the level it requires, its page both its levels as facts", function(world)
    Open(world)
    equal(Row(world, 1018).Value:GetText(), "10", "required, on its row")
    Row(world, 1018):RunScript("OnClick", "LeftButton")
    local text = Encyclopedia(world).Details:GetText():gsub("\n", "|")
    local kind = world.L["interface.encyclopedia.kinds.quest"]
    expect(
        text:find("Deadmines Run|" .. kind .. "|" .. world.L["interface.encyclopedia.facts.zone"], 1, true),
        "no level in its header: " .. text
    )
    local required = world.L["interface.encyclopedia.facts.requiredLevel"]
    expect(text:find("|" .. required .. "|10|", 1, true), "required, a fact: " .. text)
    local recommended = world.L["interface.encyclopedia.facts.recommendedLevel"]
    expect(text:find("|" .. recommended .. "|12|", 1, true), "meant for, a fact: " .. text)

    world.player.level = 9
    Encyclopedia(world):Open("quest", 1006)
    local red = false
    for _, fontString in ipairs(world.fontStrings) do
        if fontString:IsVisible() and fontString.text == "14" and fontString.textColor then
            red = red or fontString.textColor.r == 1 and fontString.textColor.g < 0.2
        end
    end
    expect(red, "the level it requires red while the player is below it")
end)

test("everywhere lists every quest, those without a zone included", function(world)
    Open(world)
    local everywhere = world.L["interface.encyclopedia.questsTab.scope.everywhere"]
    world:PickDropdownEntry(
        Tab(world).ScopeDropdown,
        Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), everywhere .. " " .. PARENS_TEMPLATE:format(12))
    )
    equal(Listed(world), "1001 1014 1005 1002 1012 1003 1010 1004 1022 1023 1013 1018", "every zone's")
    equal(Tab(world).ScopeDropdown:GetText(), everywhere .. " " .. PARENS_TEMPLATE:format(12), "named")
end)

test("the Show filter lists each status, in sections under their labels as soon as two are", function(world)
    Open(world)
    local L = world.L
    Show(world, { "inLog" })
    equal(Listed(world), "1009", "in the quest log, no label")
    equal(Row(world, 1009).Note:GetText(), "", "no distance")
    Show(world, { "notYet" })
    equal(Listed(world), "1007 1006", "not yet, by level")
    equal(Row(world, 1006).Subtitle:GetText(), L["interface.encyclopedia.reason.level"]:format(14), "why")
    equal(
        Row(world, 1007).Subtitle:GetText(),
        L["interface.encyclopedia.reason.quest"]:format("Brotherhood Bounty"),
        "named from the catalog"
    )
    local red, green = RED_FONT_COLOR:GetRGB()
    local reasonColor = Row(world, 1006).Subtitle.textColor
    equal(reasonColor.r .. " " .. reasonColor.g, red .. " " .. green, "in red")
    Show(world, { "completed" })
    equal(Listed(world), "1008", "completed")
    Show(world, { "never" })
    equal(Listed(world), "1011 1015", "never for this character")
    equal(Row(world, 1011).Subtitle:GetText(), L["interface.encyclopedia.reason.side"]:format(FACTION_HORDE), "why")
    expect(Row(world, 1011).Crest:IsShown(), "the other faction's crest")

    Show(world, { "available", "inLog", "notYet", "completed", "never" })
    equal(
        Listed(world),
        "[available 9] " .. DEFAULT .. " [inLog 1] 1009 [notYet 1] 1006 [completed 1] 1008 [never 2] 1011 1015",
        "sections in order, with their counts, 1007 folded into 1010"
    )
    local label = Tab(world):GetRows()[1]
    equal(label.ButtonText:GetText(), Status(world, "available") .. " " .. PARENS_TEMPLATE:format(9), "its label")
    label:RunScript("OnClick", "LeftButton")
    equal(Listed(world):sub(1, 30), "[available 9] [inLog 1] 1009 [", "collapsed")
    Show(world, {})
    equal(Tab(world):GetListStatus(), L["interface.encyclopedia.questsTab.noQuests"], "none shown")
end)

test("sorted by level, every status is one list, by level then name", function(world)
    Open(world)
    Show(world, { "available", "inLog", "notYet", "completed", "never" })
    PickFilter(world, LEVEL, RAID_FRAME_SORT_LABEL)
    equal(
        Listed(world),
        "1004 1008 1009 1002 1003 1011 1001 1010 1014 1012 1015 1005 1018 1006",
        "one list, 1007 folded"
    )
    equal(Row(world, 1001).Note:GetText(), Yards(world, "100"), "available ones keep their distance")
end)

test("available quests come nearest first, moving up only once clearly closer", function(world)
    Open(world)
    equal(Listed(world):sub(1, 14), "1001 1014 1005", "from the start")
    equal(Row(world, 1001).Note:GetText(), Yards(world, "100"), "its distance")
    -- The poster nearer, though not clearly.
    world:StandAt(210, 0)
    world:Elapse(1)
    equal(Listed(world):sub(1, 14), "1001 1014 1005", "kept in place")
    equal(Row(world, 1005).Note:GetText(), Yards(world, "90"), "measured every second")
    world:StandAt(260, 0)
    world:Elapse(1)
    equal(Listed(world):sub(1, 14), "1005 1001 1014", "clearly closer: moved up")

    Show(world, { "available", "notYet" })
    equal(Listed(world):sub(-20), "1018 [notYet 1] 1006", "the others by level")
    Show(world, { "notYet" })
    equal(Row(world, 1006).Note:GetText(), "", "without a distance")
end)

test("kind filters keep dungeon, raid and elite quests, leave the others out, and reset", function(world)
    Open(world)
    local filter = Tab(world).FilterDropdown
    expect(not filter.ResetButton:IsShown(), "the defaults: no reset button")
    for _, kind in ipairs({ "dungeon", "raid", "elite" }) do
        expect(FilterEntry(world, Kind(world, kind), QuestTypes(world)).isSelected(), kind .. " kept")
    end
    for _, kind in ipairs({ "pvp", "grey", "repeatable", "holiday", "event", "reputation", "special" }) do
        expect(not FilterEntry(world, Kind(world, kind), QuestTypes(world)).isSelected(), kind .. " left out")
    end

    PickFilter(world, Kind(world, "pvp"), QuestTypes(world))
    expect(Listed(world):find("1019", 1, true), "a PvP quest listed")
    expect(filter.ResetButton:IsShown(), "the reset button shown")
    PickFilter(world, UNCHECK_ALL, QuestTypes(world))
    equal(Listed(world), "1001 1014 1002 1012 1003 1010 1004", "no elite or dungeon quest")
    PickFilter(world, CHECK_ALL, QuestTypes(world))
    for _, questID in ipairs({ "1005", "1017", "1018", "1019", "1020", "1021" }) do
        expect(Listed(world):find(questID, 1, true), questID .. " listed with every kind")
    end
    equal(Encyclopedia(world):GetCharacterStore().quests.kinds.holiday, true, "saved for the character")

    filter.ResetButton:RunScript("OnClick", "LeftButton")
    equal(Listed(world), DEFAULT, "back to the defaults")
    expect(not filter.ResetButton:IsShown(), "the button gone")
end)

-- Adds a world event's quest (the Ahn'Qiraj War's), a reputation one and a
-- special one, all given in Elwynn Forest, then opens the window on the
-- Quests tab.
local function OpenWithEvents(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = data.QUESTS
        .. "\n"
        .. Lines({
            Quest(1026, "The Alliance Needs Copper Bars!", 12, "A", "n101", 1, { [17] = "365" }),
            Quest(1027, "Your Reward has Arrived!", 12, "AH", "n102", 1, { [17] = "284" }),
            Quest(1028, "A Donation of Wool", 12, "A", "n103", 1, { [17] = "367" }),
        })
    data.SORTS = Lines({
        "81\tWarrior",
        "161\tMage",
        "284\tSpecial",
        "304\tCooking",
        "364\tDarkmoon Faire",
        "365\tAhn'Qiraj War",
        "366\tLunar Festival",
        "367\tReputation",
    })
    Encyclopedia(world).Sources:Changed()
    ShowTab(world)
end

test(
    "world event, reputation and special quests are left out until their kind is listed, but in their own category",
    function(world)
        OpenWithEvents(world)
        equal(Listed(world), DEFAULT, "left out by default")
        local categories = Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children
        local war = "Ahn'Qiraj War " .. PARENS_TEMPLATE:format(1)
        expect(Entry(world, categories, war).enabled, "a world event's category counted whatever the filter")
        expect(Entry(world, categories, "Special " .. PARENS_TEMPLATE:format(1)).enabled, "Special's too")

        PickFilter(world, Kind(world, "event"), QuestTypes(world))
        expect(Listed(world):find("1026", 1, true), "a world event's quest listed")
        expect(not Listed(world):find("1027", 1, true), "not a special one")
        expect(not Listed(world):find("1028", 1, true), "nor a reputation one")
        PickFilter(world, Kind(world, "reputation"), QuestTypes(world))
        expect(Listed(world):find("1028", 1, true), "a reputation quest listed")
        PickFilter(world, Kind(world, "special"), QuestTypes(world))
        expect(Listed(world):find("1027", 1, true), "a special quest listed")
        equal(Encyclopedia(world):GetCharacterStore().quests.kinds.event, true, "saved for the character")

        Tab(world).FilterDropdown.ResetButton:RunScript("OnClick", "LeftButton")
        equal(Listed(world), DEFAULT, "back to the defaults: left out again")

        world:PickDropdownEntry(Tab(world).ScopeDropdown, Entry(world, categories, war))
        equal(Listed(world), "1026", "its own category lists it")
        expect(not FilterEntry(world, Kind(world, "event"), QuestTypes(world)).isSelected(), "world events left out")
    end
)

test("the scope and filters are restored for the character", function(world)
    Open(world)
    equal(Tab(world).ScopeDropdown:GetText(), "Westfall " .. PARENS_TEMPLATE:format(2), "Westfall, as left")
    equal(Listed(world), "1012 1013", "by level, quests in the log too")
    expect(Tab(world).FilterDropdown.ResetButton:IsShown(), "not the defaults")
end, {
    characterSavedVariables = function()
        return {
            interface = {
                encyclopedia = {
                    quests = {
                        scope = "map",
                        id = 5,
                        show = { available = true, inLog = true },
                        kinds = { unknown = true },
                        sort = "level",
                    },
                },
            },
        }
    end,
})

test("a search in the Encyclopedia tab leaves the quests as they were", function(world)
    Open(world)
    Show(world, { "available", "inLog" })
    local listed = Listed(world)
    Search(world, "murloc")
    expect(Window(world):IsTabShown("search"), "the Encyclopedia tab")
    expect(not Tab(world).ScopeDropdown:IsVisible(), "the scope hidden")
    expect(not Tab(world).FilterDropdown:IsVisible(), "and the filter")
    -- The search index built over frames.
    for _ = 1, 20 do
        world:NextFrame()
    end
    local results = Encyclopedia(world).SearchTab:GetResults()
    equal(results[1] and results[1].kind .. ":" .. results[1].id, "quest:1003", "every kind searched")

    Window(world):SelectTab("quests")
    expect(Window(world):IsTabShown("quests"), "back on the quests")
    expect(Tab(world).ScopeDropdown:IsVisible(), "the scope back")
    equal(Listed(world), listed, "as they were left")
    equal(Tab(world).ScopeDropdown:GetText(), "Elwynn Forest " .. PARENS_TEMPLATE:format(10), "the scope kept")
    equal(Tab(world).SearchBox:GetText(), "", "its own box untouched")
end)

-- Adds a quest whose name has accents, from a giver whose name has some
-- too, then opens the window on the Quests tab.
local function OpenWithAccents(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = data.QUESTS .. "\n" .. Quest(1025, "Défense de la ferme", 10, "A", "n109", 1)
    data.NPCS = data.NPCS .. "\n" .. NPC(109, "Frère Gérard", "1@20,0")
    Encyclopedia(world).Sources:Changed()
    ShowTab(world)
end

test("the search box narrows the quests to those whose name or giver holds the text, accents aside", function(world)
    OpenWithAccents(world)
    local scope = Tab(world).ScopeDropdown
    local box = Tab(world).SearchBox
    QuestSearch(world, "murloc")
    equal(Listed(world), "1003", "by name")
    equal(scope:GetText(), "Elwynn Forest " .. PARENS_TEMPLATE:format(1), "the scope's count following")
    QuestSearch(world, "ma stonefield")
    equal(Listed(world), "1001 1014", "by giver, nearest first")
    QuestSearch(world, "DEFENSE")
    equal(Listed(world), "1025", "accents and case aside")
    QuestSearch(world, "défense ferme")
    equal(Listed(world), "1025", "each word, accents typed")
    QuestSearch(world, "frere gerard")
    equal(Listed(world), "1025", "a giver's accents aside")
    QuestSearch(world, "zzz")
    equal(Listed(world), "", "nothing found")
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.questsTab.noQuests"], "says so")
    equal(scope:GetText(), "Elwynn Forest " .. PARENS_TEMPLATE:format(0), "counted")

    -- Typed over a frame: searched once, on the next.
    box.text = "bounty"
    box:RunScript("OnTextChanged", true)
    equal(Listed(world), "", "not before the next frame")
    world:NextFrame()
    equal(Listed(world), "1003 1010", "then found")

    box.clearButton:RunScript("OnClick", "LeftButton")
    world:NextFrame()
    equal(Listed(world), "1001 1014 1025 1005 1002 1012 1003 1010 1004 1018", "cleared: every quest back")
end)

test("a search keeps the sections and quest lines, and the scope menu counts it", function(world)
    Open(world)
    Show(world, { "available", "notYet" })
    QuestSearch(world, "ma stonefield")
    equal(Listed(world), "[available 2] 1001 1014 [notYet 1] 1006", "in sections")
    local zone = world.L["interface.encyclopedia.questsTab.scope.zone"]
    equal(
        world:DropdownMenu(Tab(world).ScopeDropdown)[1].text,
        zone .. " " .. PARENS_TEMPLATE:format(3),
        "the menu's count"
    )

    QuestSearch(world, "thomas")
    equal(Listed(world), "[available 2] 1003 1010", "Report to Thomas folded into the quest it waits for")
    equal(
        Row(world, 1010).Subtitle:GetText(),
        "Guard Thomas " .. PARENS_TEMPLATE:format(world.L["interface.encyclopedia.questsTab.steps"]:format(2)),
        "its steps counted"
    )
    QuestSearch(world, "report to thomas")
    equal(Listed(world), "[notYet 1] 1007", "the quest it waits for not found: listed")
end)

test("the filters' reset button leaves the search, and the search lasts while the part is on", function(world)
    Open(world)
    local filter = Tab(world).FilterDropdown
    QuestSearch(world, "princess")
    PickFilter(world, Kind(world, "pvp"), QuestTypes(world))
    filter.ResetButton:RunScript("OnClick", "LeftButton")
    equal(Tab(world).SearchBox:GetText(), "princess", "the search kept")
    equal(Listed(world), "1001", "still narrowed")
    expect(not filter.ResetButton:IsShown(), "the filters their defaults")

    Window(world):Close()
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    equal(Listed(world), "1001", "kept as the window opens again")

    world:Setting("interface.encyclopedia.quests"):SetValue(false)
    world:Setting("interface.encyclopedia.quests"):SetValue(true)
    ShowTab(world)
    equal(Tab(world).SearchBox:GetText(), "", "gone with the part")
    equal(Listed(world), DEFAULT, "every quest listed")
end)

test("the list follows the player: quests accepted, levels, zones", function(world)
    Open(world)
    Show(world, { "available", "inLog" })
    world:AcceptQuest({ questID = 1001, title = "Princess Must Die!" })
    expect(Listed(world):find("^%[available 9%] 1001"), "not before the next frame")
    world:NextFrame()
    equal(Listed(world):sub(-19), "[inLog 2] 1009 1001", "in the quest log, by level")

    Show(world, { "available" })
    world:LevelUp(14)
    world:NextFrame()
    expect(Listed(world):find("1006", 1, true), "available at its level")

    world:StandAt(500, 500, 1)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    equal(Listed(world), "1023", "Durotar's at once")
    equal(Tab(world).ScopeDropdown:GetText(), "Durotar " .. PARENS_TEMPLATE:format(1), "named")
    equal(Row(world, 1023).Note:GetText(), Yards(world, "0"), "on another continent, its distance")
end)

test("the scope menu lists continents' zones and categories, greyed when empty", function(world)
    Open(world)
    local menu = world:DropdownMenu(Tab(world).ScopeDropdown)
    local L = world.L
    equal(menu[1].text, L["interface.encyclopedia.questsTab.scope.zone"] .. " " .. PARENS_TEMPLATE:format(9), "first")
    expect(menu[1].isSelected(), "the current zone picked")
    equal(menu[2].text, L["interface.encyclopedia.questsTab.scope.everywhere"] .. " " .. PARENS_TEMPLATE:format(12), "")
    equal(menu[3].kind, "divider", "then the continents")
    equal(menu[4].text, "Eastern Kingdoms", "a continent")
    local zones = {}
    for _, zone in ipairs(menu[4].children) do
        table.insert(zones, zone.text .. (zone.enabled and "" or " (greyed)"))
    end
    equal(
        table.concat(zones, ", "),
        "Elwynn Forest (9), Stormwind City (0) (greyed), Westfall (2)",
        "its zones, by name, counted"
    )
    equal(menu[5].text, "Kalimdor", "the other")
    equal(menu[5].children[1].text, "Durotar (1)", "its zone")

    local function Categories()
        local names = {}
        for _, entry in ipairs(Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children) do
            table.insert(names, entry.kind == "divider" and "|" or entry.text)
        end
        return table.concat(names, ", ")
    end
    local mage, warrior = C_CreatureInfo.GetClassInfo(8).className, C_CreatureInfo.GetClassInfo(1).className
    equal(
        Categories(),
        mage .. " (1), |, Cooking (1), |, Darkmoon Faire (1), Lunar Festival (1)",
        "the class first, a holiday's counted whatever the filter"
    )
    Show(world, { "never" })
    equal(
        Categories(),
        mage .. " (0), " .. warrior .. " (1), |, Cooking (0), |, Darkmoon Faire (0), Lunar Festival (0)",
        "other classes while quests not for this character are shown"
    )
    local categories = Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children
    expect(not Entry(world, categories, mage .. " (0)").enabled, "a category with none greyed")
    expect(not Entry(world, categories, "Cooking (0)").enabled, "a profession's too")
    expect(Entry(world, categories, warrior .. " (1)").enabled, "one with some")

    Show(world, { "available" })
    world:PickDropdownEntry(Tab(world).ScopeDropdown, menu[4].children[3])
    equal(Tab(world).ScopeDropdown:GetText(), "Westfall (2)", "a zone picked")
    equal(Listed(world), "1012 1013", "its quests")
    equal(Encyclopedia(world):GetCharacterStore().quests.id, 5, "kept")
    world:StandAt(500, 500, 1)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    equal(Tab(world).ScopeDropdown:GetText(), "Westfall (2)", "kept as the player moves")
    world:PickDropdownEntry(Tab(world).ScopeDropdown, world:DropdownMenu(Tab(world).ScopeDropdown)[1])
    equal(Listed(world), "1023", "back to the current zone")
end)

test("the scope menu lists zones on no continent under the map above them, else Other", function(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = data.QUESTS
        .. "\n"
        .. Quest(1050, "Dreamers' Errand", 10, "AH", "", 7)
        .. "\n"
        .. Quest(1051, "Lost Isle Errand", 10, "AH", "", 8)
    Encyclopedia(world).Sources:Changed()
    -- Forever's own maps: one under the world map, one under no map.
    local getMapInfo = C_Map.GetMapInfo
    local ADDED = {
        [7] = { mapID = 7, name = "The Emerald Dream", mapType = Enum.UIMapType.Zone, parentMapID = 947 },
        [8] = { mapID = 8, name = "Lost Isle", mapType = Enum.UIMapType.Zone, parentMapID = 0 },
    }
    C_Map.GetMapInfo = function(mapID)
        return ADDED[mapID] or getMapInfo(mapID)
    end
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    local menu = world:DropdownMenu(Tab(world).ScopeDropdown)
    local names = {}
    for index = 4, 7 do
        local submenu = menu[index]
        table.insert(names, submenu.text .. ": " .. submenu.children[1].text)
    end
    equal(
        table.concat(names, ", "),
        "Eastern Kingdoms: Elwynn Forest (9), Kalimdor: Durotar (1), Azeroth: The Emerald Dream (1), "
            .. OTHER
            .. ": Lost Isle (1)",
        "after the continents"
    )
    world:PickDropdownEntry(Tab(world).ScopeDropdown, menu[7].children[1])
    equal(Listed(world), "1051", "its quests")
end)

test("the current zone is the zone around a dungeon, the last one known without a map", function(world)
    Open(world)
    world:StandAt(0, 0, 0, 36)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    equal(Tab(world).ScopeDropdown:GetText(), "Elwynn Forest " .. PARENS_TEMPLATE:format(9), "the Deadmines' zone")
    equal(Listed(world), "1004 1002 1003 1001 1010 1014 1012 1005 1018", "no distances inside: by level")
    world:StandAt(500, 500, 1)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    world:StandAt(0, 0, 0, 34)
    world:Fire("ZONE_CHANGED_NEW_AREA")
    equal(Tab(world).ScopeDropdown:GetText(), "Durotar " .. PARENS_TEMPLATE:format(1), "in an instance without a map")
end)

-- Quests asking for Cooking (50) and Friendly with Stormwind (72), a raid's,
-- and Cooking's one named otherwise.
local function UseMoreData(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = Lines({
        data.QUESTS,
        Quest(1040, "Cooking Lesson Two", 10, "A", "n101", 1, { [24] = "185:50" }),
        Quest(1041, "Friend of Stormwind", 10, "A", "n101", 1, { [25] = "72:3000" }),
        Quest(1042, "Onyxia's Lair", 12, "A", "n101", 1, { [15] = "raid" }),
        Quest(1043, "Recipe Hunt", 10, "AH", "n101", 1, { [17] = "304" }),
    })
    data.SKILLS = "185\tCooking"
    world.factions[72] = { name = "Stormwind", currentStanding = 0 }
    Encyclopedia(world).Sources:Changed()
end

-- The status a pass found for a quest and its reason, nil when not listed.
local function StatusOf(world, questID)
    for _, item in ipairs(Tab(world):GetItems()) do
        if item.id == questID then
            return item.status, item.reason
        end
    end
end

test("the list follows the player's professions, reputation and level", function(world)
    UseMoreData(world)
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    Show(world, { "available", "notYet" })
    local status, reason = StatusOf(world, 1040)
    equal(status, "notYet", "without Cooking")
    equal(
        reason,
        world.L["interface.encyclopedia.reason.skill"]:format(Encyclopedia(world).Describe:GetProfessionName(185), 50),
        "why"
    )
    world.professions[5] = { skillLine = 185, rank = 50 }
    world:Fire("SKILL_LINES_CHANGED")
    equal(StatusOf(world, 1040), "notYet", "not before the next frame")
    world:NextFrame()
    equal(StatusOf(world, 1040), "available", "Cooking learned")

    equal(StatusOf(world, 1041), "notYet", "not Friendly")
    world.factions[72].currentStanding = 3000
    world:Fire("UPDATE_FACTION")
    world:NextFrame()
    equal(StatusOf(world, 1041), "available", "Friendly")

    -- The level only given with PLAYER_LEVEL_CHANGED.
    world.player.level = 14
    world:Fire("PLAYER_LEVEL_CHANGED", 12, 14, true)
    world:NextFrame()
    equal(StatusOf(world, 1006), "available", "at its level")
end)

test("a quest turned in counts as completed before the client says so", function(world)
    Open(world)
    Show(world, { "available", "inLog", "completed" })
    -- Out of the log, not flagged completed yet.
    world:SetQuests({})
    world:Fire("QUEST_TURNED_IN", 1009, 0, 0)
    world:Fire("QUEST_REMOVED", 1009)
    world:NextFrame()
    equal(StatusOf(world, 1009), "completed", "completed at once")
    world:Elapse(1)
    equal(StatusOf(world, 1009), "completed", "while the client catches up")
    world.completedQuests[1009] = true
    world:Elapse(5)
    equal(StatusOf(world, 1009), "completed", "then by the client's word")
end)

test("the Raid quests filter keeps or leaves out raids' quests", function(world)
    UseMoreData(world)
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    expect(StatusOf(world, 1042), "a raid's quest kept by default")
    PickFilter(world, Kind(world, "raid"), QuestTypes(world))
    expect(not StatusOf(world, 1042), "left out")
    expect(StatusOf(world, 1005), "the elite one still listed")
end)

test("a quest in the log bears a grey ?, gold once complete", function(world)
    Open(world)
    Show(world, { "inLog" })
    expect(Row(world, 1009).Mark.desaturated, "not complete: grey")
    world.questLog[1].isComplete = true
    world:Fire("QUEST_LOG_UPDATE")
    world:NextFrame()
    expect(not Row(world, 1009).Mark.desaturated, "complete: gold")
end)

test("a quest the player can't take says why in its tooltip", function(world)
    Open(world, true)
    Show(world, { "notYet" })
    Row(world, 1006):RunScript("OnEnter")
    equal(world.tooltip, "The Defias Brotherhood", "its name")
    equal(world.tooltipLines[1], world.L["interface.encyclopedia.reason.level"]:format(14), "why")
    local red = world.tooltipColors[1]
    equal(red[1] .. " " .. red[2], table.concat({ RED_FONT_COLOR:GetRGB() }, " ", 1, 2), "in red")

    -- A link to it on its giver's page.
    Encyclopedia(world):Open("quest", 1006)
    for _, row in ipairs(Encyclopedia(world).Details:GetLinkRows()) do
        if row.entry and row.entry.kind == "npc" then
            row:RunScript("OnClick", "LeftButton")
            break
        end
    end
    local link
    for _, row in ipairs(Encyclopedia(world).Details:GetLinkRows()) do
        if row.entry and row.entry.kind == "quest" and row.entry.id == 1006 then
            link = row
        end
    end
    assert(link, "her quest's link"):RunScript("OnEnter")
    equal(world.tooltip, "The Defias Brotherhood", "named")
    equal(
        world.tooltipLines[#world.tooltipLines],
        world.L["interface.encyclopedia.reason.level"]:format(14),
        "why, after what it is"
    )
    Row(world, 1007):RunScript("OnEnter")
    equal(
        world.tooltipLines[1],
        world.L["interface.encyclopedia.reason.quest"]:format("Brotherhood Bounty"),
        "a quest named"
    )
end)

test("nothing picked, the details ask to choose a quest; picked, they show it", function(world)
    Open(world)
    local Details = Encyclopedia(world).Details
    equal(Details:GetEmptyText(), world.L["interface.encyclopedia.questsTab.pickQuest"], "the tab's hint")
    Search(world, "murloc")
    equal(Details:GetEmptyText(), world.L["interface.encyclopedia.nothingShown"], "the Encyclopedia tab's own")
    Window(world):SelectTab("quests")
    equal(Details:GetEmptyText(), world.L["interface.encyclopedia.questsTab.pickQuest"], "the tab's again")
    Row(world, 1002):RunScript("OnClick", "LeftButton")
    equal(Details:GetShown().id, 1002, "shown")
    equal(Details:GetEmptyText(), nil, "no hint")
    expect(Row(world, 1002).Selected:IsShown(), "its row marked")

    Show(world, { "inLog" })
    world:AbandonQuest(1009)
    world:NextFrame()
    equal(Listed(world), "", "nothing listed")
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.questsTab.noQuests"], "an empty list says so")
    equal(Details:GetShown().id, 1002, "the quest stays shown")
end)

test("a pass over every quest reads no record", function(world)
    -- Counted from the start: every status is found under the counter.
    local sources = Encyclopedia(world).Sources
    local get, getGroup, reads = sources.Get, sources.GetGroup, 0
    sources.Get = function(...)
        reads = reads + 1
        return get(...)
    end
    sources.GetGroup = function(...)
        reads = reads + 1
        return getGroup(...)
    end
    Open(world)
    Show(world, { "available", "inLog", "notYet", "completed", "never" })
    local everywhere = world.L["interface.encyclopedia.questsTab.scope.everywhere"]
    local menu = world:DropdownMenu(Tab(world).ScopeDropdown)
    -- 1007 and 1024 folded into the quests before them.
    world:PickDropdownEntry(Tab(world).ScopeDropdown, Entry(world, menu, everywhere .. " (17)"))
    -- Read anew as the player changes.
    world:LevelUp(13)
    world:NextFrame()
    local items = Tab(world):GetItems()
    -- Drawn on screen, a quest named in its reason, its mark grey.
    Show(world, { "notYet" })
    local _, reason = StatusOf(world, 1024)
    local row = Row(world, 1024)
    sources.Get, sources.GetGroup = get, getGroup
    equal(#items, 22, "every quest, under five labels, chains folded")
    equal(reason, world.L["interface.encyclopedia.reason.quest"]:format("Durotar Supplies"), "another zone's, named")
    equal(row.Subtitle:GetText(), reason, "its row drawn")
    expect(row.Mark.desaturated, "its mark grey")
    equal(reads, 0, "records read")
end)

test("a saved category is named while the catalog builds", function(world)
    UseData(world)
    Window(world):Open(nil, nil, nil, false, "quests")
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.loading"], "loading")
    equal(Tab(world).ScopeDropdown:GetText(), "Cooking", "named from our data")
    equal(
        Tab(world).Catalog:GetCategoryName(161),
        C_CreatureInfo.GetClassInfo(8).className,
        "a class's as the client names it"
    )
    world:NextFrame()
    equal(Tab(world).ScopeDropdown:GetText(), "Cooking " .. PARENS_TEMPLATE:format(1), "built")
end, {
    characterSavedVariables = function()
        return { interface = { encyclopedia = { quests = { scope = "category", id = 304 } } } }
    end,
})

test("the part off, the tab goes, stops following the player and forgets its catalog", function(world)
    local function Tickers()
        local ticking = 0
        for _, timer in ipairs(world.timers) do
            if timer.interval and not timer.cancelled then
                ticking = ticking + 1
            end
        end
        return ticking
    end
    local before = Tickers()
    Open(world)
    equal(Tickers(), before + 1, "the distances' ticker, while the tab shows")
    local Details = Encyclopedia(world).Details
    Row(world, 1001):RunScript("OnClick", "LeftButton")
    local link = assert(Details:GetLinkRows()[1], "a link")
    link:RunScript("OnClick", "LeftButton")
    expect(Details.BackButton:IsShown(), "a link followed, Back")
    world:Setting("interface.encyclopedia.quests"):SetValue(false)
    equal(Window(world):GetSelectedTab(), "search", "the Encyclopedia tab selected")
    expect(Window(world):IsTabShown("search"), "and shown instead")
    expect(not Window(world):GetTabButton("quests"):IsShown(), "its side tab gone")
    equal(Tickers(), before, "no ticker")
    world:Fire("ZONE_CHANGED_NEW_AREA")
    Window(world):SelectTab("quests")
    equal(Window(world):GetSelectedTab(), "search", "can't be selected")

    world:Setting("interface.encyclopedia.quests"):SetValue(true)
    Window(world):SelectTab("quests")
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.loading"], "built anew")
    equal(Details:GetEmptyText(), world.L["interface.encyclopedia.questsTab.pickQuest"], "its details forgotten")
    expect(not Details.BackButton:IsVisible(), "and its Back")
    equal(Window(world):GetPicked(), nil, "and its pick")
    world:NextFrame()
    equal(Listed(world), DEFAULT, "listed again")
    expect(not Row(world, 1001).Selected:IsShown(), "its row no longer marked")
end)

test("a large catalog is built over several frames, the list loading meanwhile", function(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    local quests = { data.QUESTS }
    for id = 5001, 6000 do
        table.insert(quests, Quest(id, "Errand " .. id, 10, "A", "n104", 5))
    end
    data.QUESTS = Lines(quests)
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    equal(Tab(world):GetListStatus(), world.L["interface.encyclopedia.loading"], "still loading")
    for _ = 1, 10 do
        world:NextFrame()
    end
    equal(Listed(world), DEFAULT, "built")
end)

test("French clients list quests and givers by their French names", function(world)
    UseData(world)
    Encyclopedia(world).Data.NAMES = Lines({
        "n101\tMa Pierrechamp",
        "q1001\tLa princesse doit mourir !",
        "s304\tCuisine",
    })
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    equal(Row(world, 1001).Name:GetText(), "La princesse doit mourir !", "the quest's")
    equal(Row(world, 1001).Subtitle:GetText(), "Ma Pierrechamp", "its giver's")
    local categories = Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children
    expect(world:MenuEntry(categories, "Cuisine (1)"), "a category's")
end)

-- Quest lines ----------------------------------------------------------------------

-- Quest lines in Elwynn Forest, Ma Stonefield's (100 yd away):
--   1060 available, then 1061 and 1062;
--   1063 at level 14, then 1064 and 1065;
--   1066 in Westfall (Gryan Stoutmantle's), then 1067 in Elwynn;
--   1068 in the quest log, then 1069;
--   1070 in the quest log, though the quest before it isn't done (1060);
--   1072 completed, though the quest before it isn't (1060);
--   1074 the mage's (her category), then 1075.
-- `extra`: more quest lines; `Prepare(data)`: called before the data is read.
local function UseQuestLines(world, extra, Prepare)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = Lines({
        data.QUESTS,
        Quest(1070, "Logged After", 10, "A", "n101", 1, { [10] = "1060" }),
        Quest(1060, "Line One", 10, "A", "n101", 1),
        Quest(1061, "Line Two", 10, "A", "n101", 1, { [10] = "1060" }),
        Quest(1062, "Line Three", 11, "A", "n101", 1, { [10] = "1061" }),
        Quest(1063, "Far Start", 14, "A", "n101", 1, { [4] = "14" }),
        Quest(1064, "Far Middle", 14, "A", "n101", 1, { [4] = "14", [10] = "1063" }),
        Quest(1065, "Far End", 15, "A", "n101", 1, { [4] = "15", [11] = "1064" }),
        Quest(1066, "Westfall Start", 10, "A", "n104", 5),
        Quest(1067, "Back to Elwynn", 10, "A", "n101", 1, { [10] = "1066" }),
        Quest(1068, "Logged Start", 10, "A", "n101", 1),
        Quest(1069, "Logged Next", 10, "A", "n101", 1, { [10] = "1068" }),
        Quest(1072, "Done Already", 10, "A", "n101", 1, { [10] = "1060" }),
        Quest(1074, "Mage Path", 10, "AH", "n101", 1, { [17] = "161", [20] = "128" }),
        Quest(1075, "Mage Path Two", 10, "AH", "n101", 1, { [10] = "1074", [17] = "161", [20] = "128" }),
    })
    world.completedQuests[1072] = true
    world:SetQuests({
        { questID = 1009, title = "Kobold Candles" },
        { questID = 1068, title = "Logged Start" },
        { questID = 1070, title = "Logged After" },
    })
    if extra then
        data.QUESTS = data.QUESTS .. "\n" .. Lines(extra)
    end
    if Prepare then
        Prepare(data)
    end
    Encyclopedia(world).Sources:Changed()
    ShowTab(world)
end

local function IsListed(world, questID)
    for _, item in ipairs(Tab(world):GetItems()) do
        if item.id == questID then
            return true
        end
    end
    return false
end

-- The quests listed, labels left out.
local function CountListed(world)
    local count = 0
    for _, item in ipairs(Tab(world):GetItems()) do
        if not item.label then
            count = count + 1
        end
    end
    return count
end

-- The row shown for a quest, the list scrolled down to it.
local function LineRow(world, questID)
    local list = Tab(world).List
    list:Scroll(#list:GetItems())
    for _ = 0, #list:GetItems() do
        for _, row in ipairs(list:GetRows()) do
            if row.entry and row.entry.id == questID then
                return row
            end
        end
        list:Scroll(-1)
    end
    error("no row for " .. questID)
end

local function Steps(world, count)
    return world.L["interface.encyclopedia.questsTab.steps"]:format(count)
end

local function EveryStep(world)
    return world.L["interface.encyclopedia.questsTab.everyStep"]
end

test("a quest line is listed as its next step, counting its steps on its grey line", function(world)
    UseQuestLines(world)
    Show(world, { "available", "notYet" })
    expect(IsListed(world, 1060), "the available step")
    expect(not IsListed(world, 1061) and not IsListed(world, 1062), "the next ones folded into it")
    equal(LineRow(world, 1060).Subtitle:GetText(), "Ma Stonefield " .. PARENS_TEMPLATE:format(Steps(world, 3)), "")
    equal(LineRow(world, 1060).Note:GetText(), Yards(world, "100"), "its distance kept")
    equal(
        LineRow(world, 1074).Subtitle:GetText(),
        "Ma Stonefield " .. PARENS_TEMPLATE:format(C_CreatureInfo.GetClassInfo(8).className .. ", " .. Steps(world, 2)),
        "beside its category"
    )
    equal(LineRow(world, 1002).Subtitle:GetText(), "Marshal Dughan", "a quest alone: no count")

    expect(IsListed(world, 1063), "a head not available yet")
    expect(not IsListed(world, 1064) and not IsListed(world, 1065), "its next steps folded, whatever their reason")
    equal(
        LineRow(world, 1063).Subtitle:GetText(),
        world.L["interface.encyclopedia.reason.level"]:format(14) .. " " .. PARENS_TEMPLATE:format(Steps(world, 3)),
        "after its reason"
    )

    local count = CountListed(world)
    local zone = world:DropdownMenu(Tab(world).ScopeDropdown)[1]
    equal(
        zone.text,
        world.L["interface.encyclopedia.questsTab.scope.zone"] .. " " .. PARENS_TEMPLATE:format(count),
        "the scope menu's count too"
    )
end)

test("a step waiting for a quest the list leaves out is listed", function(world)
    UseQuestLines(world)
    Show(world, { "available", "notYet" })
    expect(IsListed(world, 1067), "the quest before it in another zone")
    equal(
        LineRow(world, 1067).Subtitle:GetText(),
        world.L["interface.encyclopedia.reason.quest"]:format("Westfall Start"),
        "why, without a count"
    )
    local everywhere = world.L["interface.encyclopedia.questsTab.scope.everywhere"]
    local menu = world:DropdownMenu(Tab(world).ScopeDropdown)
    world:PickDropdownEntry(Tab(world).ScopeDropdown, menu[2])
    equal(menu[2].text, everywhere .. " " .. PARENS_TEMPLATE:format(CountListed(world)), "counted as listed")
    expect(not IsListed(world, 1067), "everywhere: folded")
    equal(LineRow(world, 1066).Subtitle:GetText(), "Gryan Stoutmantle " .. PARENS_TEMPLATE:format(Steps(world, 2)), "")

    world:PickDropdownEntry(Tab(world).ScopeDropdown, world:DropdownMenu(Tab(world).ScopeDropdown)[1])
    Show(world, { "inLog", "notYet" })
    expect(not IsListed(world, 1069), "folded into the quest in the log")
    equal(LineRow(world, 1068).Subtitle:GetText(), "Ma Stonefield " .. PARENS_TEMPLATE:format(Steps(world, 2)), "")
    Show(world, { "notYet" })
    expect(IsListed(world, 1069), "In quest log unchecked: the next step listed")
    expect(not IsListed(world, 1062), "the quest before it as well: folded into it")
    equal(
        LineRow(world, 1061).Subtitle:GetText(),
        world.L["interface.encyclopedia.reason.quest"]:format("Line One")
            .. " "
            .. PARENS_TEMPLATE:format(Steps(world, 2)),
        "the rest of its line counted"
    )
end)

test("completed quests and those in the log are never folded", function(world)
    UseQuestLines(world)
    Show(world, { "available", "inLog", "completed" })
    expect(IsListed(world, 1072), "completed, though the quest before it is listed")
    expect(IsListed(world, 1070), "in the log, though the quest before it is listed")
    equal(LineRow(world, 1072).Subtitle:GetText(), "Ma Stonefield", "no count")
    equal(LineRow(world, 1070).Subtitle:GetText(), "Ma Stonefield", "no count in the log either")
    equal(LineRow(world, 1060).Subtitle:GetText(), "Ma Stonefield", "nothing folded into the quest before them")
end)

test("a step after either faction's quest folds into the player's", function(world)
    UseQuestLines(world, {
        Quest(1080, "Horde Way", 10, "H", "n101", 1),
        Quest(1081, "Alliance Way", 10, "A", "n101", 1),
        Quest(1082, "Either Way Next", 10, "AH", "n101", 1, { [11] = "1080,1081" }),
    })
    Show(world, { "available", "notYet", "never" })
    expect(not IsListed(world, 1082), "folded")
    equal(LineRow(world, 1081).Subtitle:GetText(), "Ma Stonefield " .. PARENS_TEMPLATE:format(Steps(world, 2)), "")
    equal(
        LineRow(world, 1080).Subtitle:GetText(),
        world.L["interface.encyclopedia.reason.side"]:format(FACTION_HORDE),
        "not into the other faction's"
    )
    local zone = world:DropdownMenu(Tab(world).ScopeDropdown)[1]
    equal(
        zone.text,
        world.L["interface.encyclopedia.questsTab.scope.zone"] .. " " .. PARENS_TEMPLATE:format(CountListed(world)),
        "counted as listed"
    )
end)

test("quests waiting for each other are listed once, counting both", function(world)
    UseQuestLines(world, {
        Quest(1083, "Round One", 14, "A", "n101", 1, { [4] = "14", [10] = "1084" }),
        Quest(1084, "Round Two", 14, "A", "n101", 1, { [4] = "14", [10] = "1083" }),
    })
    Show(world, { "notYet" })
    expect(IsListed(world, 1083) ~= IsListed(world, 1084), "one of them listed")
    local head = IsListed(world, 1083) and 1083 or 1084
    expect(
        LineRow(world, head).Subtitle:GetText():find(PARENS_TEMPLATE:format(Steps(world, 2)), 1, true),
        "both counted"
    )
    expect(
        Tab(world).ScopeDropdown:GetText():find(PARENS_TEMPLATE:format(CountListed(world)), 1, true),
        "the scope's count too"
    )
end)

test("a category's count in the scope menu folds its quest lines", function(world)
    UseQuestLines(world)
    Show(world, { "available", "notYet" })
    local mage = C_CreatureInfo.GetClassInfo(8).className
    local categories = Entry(world, world:DropdownMenu(Tab(world).ScopeDropdown), CATEGORIES).children
    -- 1014 and 1074, 1075 folded into it.
    world:PickDropdownEntry(
        Tab(world).ScopeDropdown,
        Entry(world, categories, mage .. " " .. PARENS_TEMPLATE:format(2))
    )
    equal(CountListed(world), 2, "as many listed")
    expect(not IsListed(world, 1075), "folded")
    equal(LineRow(world, 1074).Subtitle:GetText(), "Ma Stonefield " .. PARENS_TEMPLATE:format(Steps(world, 2)), "")
end)

test("a profession's skill and a quest line's steps share their parentheses", function(world)
    UseQuestLines(world, {
        Quest(1078, "Smithing Start", 10, "A", "n101", 1, { [24] = "164:225" }),
        Quest(1079, "Smithing Next", 10, "A", "n101", 1, { [10] = "1078" }),
    }, function(data)
        data.SKILLS = "164\tBlacksmithing"
    end)
    Show(world, { "notYet" })
    local name = Encyclopedia(world).Describe:GetProfessionName(164)
    equal(
        LineRow(world, 1078).Subtitle:GetText(),
        world.L["interface.encyclopedia.questsTab.skillSteps"]:format(name, 225, Steps(world, 2)),
        "one pair of parentheses"
    )
end)

test("a quest line's grey line is whole in its row's tooltip", function(world)
    UseQuestLines(world)
    Show(world, { "available", "notYet" })
    LineRow(world, 1063):RunScript("OnEnter")
    equal(world.tooltip, "Far Start", "its name")
    equal(
        world.tooltipLines[1],
        world.L["interface.encyclopedia.reason.level"]:format(14) .. " " .. PARENS_TEMPLATE:format(Steps(world, 3)),
        "its reason, with the count"
    )
    LineRow(world, 1060):RunScript("OnEnter")
    equal(world.tooltip, "Line One", "an available head's name")
    equal(world.tooltipLines[1], "Ma Stonefield " .. PARENS_TEMPLATE:format(Steps(world, 3)), "its giver and count")
end)

test("the Every step filter lists each step of quest lines, and resets", function(world)
    UseQuestLines(world)
    local filter = Tab(world).FilterDropdown
    Show(world, { "available", "notYet" })
    expect(not FilterEntry(world, EveryStep(world)).isSelected(), "unchecked by default")
    local menu = world:DropdownMenu(filter)
    for index, entry in ipairs(menu) do
        if entry.text == EveryStep(world) then
            equal(menu[index - 1].kind, "divider", "under a divider, after the statuses")
        end
    end
    local folded = CountListed(world)

    PickFilter(world, EveryStep(world))
    for _, questID in ipairs({ 1060, 1061, 1062, 1063, 1064, 1065, 1075 }) do
        expect(IsListed(world, questID), questID .. " listed")
    end
    equal(CountListed(world), folded + 6, "every step, 1007 too")
    equal(LineRow(world, 1060).Subtitle:GetText(), "Ma Stonefield", "no count")
    equal(Encyclopedia(world):GetCharacterStore().quests.everyStep, true, "saved for the character")
    expect(filter.ResetButton:IsShown(), "not the defaults")
    local zone = world:DropdownMenu(Tab(world).ScopeDropdown)[1]
    equal(
        zone.text,
        world.L["interface.encyclopedia.questsTab.scope.zone"] .. " " .. PARENS_TEMPLATE:format(folded + 6),
        "counted as listed"
    )

    filter.ResetButton:RunScript("OnClick", "LeftButton")
    expect(not FilterEntry(world, EveryStep(world)).isSelected(), "reset: unchecked")
    expect(not IsListed(world, 1061), "folded again")
end)

test("the window's search lists every step of quest lines", function(world)
    UseQuestLines(world)
    Search(world, "line")
    for _ = 1, 20 do
        world:NextFrame()
    end
    local found = {}
    for _, result in ipairs(Encyclopedia(world).SearchTab:GetResults()) do
        if result.kind == "quest" then
            found[result.id] = true
        end
    end
    expect(found[1060] and found[1061] and found[1062], "each step found")
end)

-- Show on map ----------------------------------------------------------------------

local PIN_TEMPLATE = "ForeverEnhancedEncyclopediaPinTemplate"

local function Markers()
    local markers = {}
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == PIN_TEMPLATE then
            table.insert(markers, pin)
        end
    end
    return markers
end

local function MapButton(world)
    return Window(world):GetActionButton("showOnMap")
end

local function LogButton(world)
    return Window(world):GetActionButton("questLog")
end

-- Opens the quest's page in the tab `tabID` (the Quests tab by default).
local function OpenQuest(world, questID, tabID)
    Window(world):Open("quest", questID, nil, false, tabID or "quests")
end

test("Show on map opens the map on the shown quest's giver, whatever its status, never in combat", function(world)
    Open(world)
    local Places = Encyclopedia(world).Places
    expect(not MapButton(world):IsVisible(), "nothing picked: no button")
    Row(world, 1001):RunScript("OnClick", "LeftButton")
    expect(MapButton(world):IsVisible(), "a quest whose giver stands somewhere")
    equal(MapButton(world):GetText(), world.L["interface.encyclopedia.showOnMap"], "named")
    local wowhead = Window(world).WowheadButton
    equal(MapButton(world):GetTop(), wowhead:GetTop(), "under the details, beside the Wowhead button")
    equal(wowhead:GetLeft() - MapButton(world):GetRight(), 0, "beside it")
    equal(MapButton(world):GetWidth(), wowhead:GetWidth(), "as wide")
    world:ClickFrame(MapButton(world))
    local call = world.openWorldMapCalls[#world.openWorldMapCalls]
    equal(call and call.mapID, 1, "the map of her spawn")
    expect(call.hardware, "from the click")
    local giver, quest = Places:GetPinned()
    equal(giver.id .. " " .. quest.id, "101 1001", "her spawns pinned, for the quest")
    equal(#Markers(), 1, "a marker on her spawn")
    expect(not Window(world):IsShown(), "the window closed: the map in front")

    Window(world):Open(nil, nil, nil, false, "quests")
    Row(world, 1004):RunScript("OnClick", "LeftButton")
    expect(not MapButton(world):IsVisible(), "a quest an item starts: no button")

    Show(world, { "notYet" })
    Row(world, 1006):RunScript("OnClick", "LeftButton")
    expect(MapButton(world):IsVisible(), "a quest not available yet")
    world:ClickFrame(MapButton(world))
    giver, quest = Places:GetPinned()
    equal(giver.id .. " " .. quest.id, "101 1006", "its giver pinned")

    -- Another zone's quest, its giver's spawns on no continent the player is on.
    Encyclopedia(world):Open("quest", 1013)
    expect(Window(world):IsTabShown("search"), "opened from elsewhere: the Encyclopedia tab")
    expect(MapButton(world):IsVisible(), "there too")
    world:ClickFrame(MapButton(world))
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 5, "the map of his spawns")
    expect(not Window(world):IsShown(), "closed")

    Encyclopedia(world):Open("quest", 1013)
    local calls = #world.openWorldMapCalls
    world:EnterCombat()
    world:ClickFrame(MapButton(world))
    equal(#world.openWorldMapCalls, calls, "no map in combat")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "says so")
    expect(Window(world):IsShown(), "the window left open")
end)

test("a quest's page shows the same buttons in every tab, with the Quests tab off too", function(world)
    Open(world)
    local wowhead = Window(world).WowheadButton
    -- In the quest log: the quest log, then Show on map, from the right.
    OpenQuest(world, 1009)
    expect(LogButton(world):IsVisible() and MapButton(world):IsVisible(), "both, in the Quests tab")
    equal(select(2, LogButton(world):GetPoint()), wowhead, "the quest log beside the Wowhead link")
    equal(select(2, MapButton(world):GetPoint()), LogButton(world), "Show on map left of it")

    OpenQuest(world, 1009, "search")
    expect(Window(world):IsTabShown("search"), "in the Encyclopedia tab")
    expect(LogButton(world):IsVisible() and MapButton(world):IsVisible(), "both there too")
    equal(select(2, LogButton(world):GetPoint()), wowhead, "laid out the same")
    equal(select(2, MapButton(world):GetPoint()), LogButton(world), "Show on map left of it there too")

    OpenQuest(world, 1001, "search")
    expect(not LogButton(world):IsVisible(), "not in the log: no quest log button")
    equal(select(2, MapButton(world):GetPoint()), wowhead, "Show on map beside the Wowhead link")

    world:Setting("interface.encyclopedia.quests"):SetValue(false)
    Encyclopedia(world):Open("quest", 1001)
    expect(MapButton(world):IsVisible(), "without the Quests tab")
    world:ClickFrame(MapButton(world))
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 1, "the map of her spawn")
    local giver, quest = Encyclopedia(world).Places:GetPinned()
    equal(giver.id .. " " .. quest.id, "101 1001", "her spawns pinned, for the quest")
    expect(not Window(world):IsShown(), "closed")
    Encyclopedia(world):Open("quest", 1009)
    expect(LogButton(world):IsVisible(), "the quest log button too")
end)

test("the quest log button opens a quest in progress through the tracker's own header, else its map", function(world)
    Open(world)
    local logButton = LogButton(world)
    local overlay = Encyclopedia(world).QuestLog.Overlay
    OpenQuest(world, 1001)
    expect(not logButton:IsVisible(), "a quest not in the log: no button")

    world.questUiMapIDs[1009] = 1
    OpenQuest(world, 1009)
    expect(logButton:IsVisible(), "a quest in progress")
    equal(logButton:GetText(), QUEST_LOG, "the game's short name")
    logButton:RunScript("OnEnter")
    equal(world.tooltip, OBJECTIVES_VIEW_IN_QUESTLOG, "what it does, in the tracker's own words")
    logButton:RunScript("OnLeave")
    expect(not overlay:IsShown(), "not tracked: nothing over it")
    world:ClickFrame(logButton)
    local call = world.openWorldMapCalls[#world.openWorldMapCalls]
    equal(call and call.mapID, 1, "its zone's map instead")
    expect(call.hardware, "from the click")
    expect(not Window(world):IsShown(), "the window closed: the map in front")

    OpenQuest(world, 1009)
    world:ShowTrackerBlock(1009)
    logButton:RunScript("OnEnter")
    expect(overlay:IsShown(), "tracked: the secure button over it")
    expect(overlay:GetParent() == UIParent, "not our window's: it stays unprotected")
    local calls = #world.openWorldMapCalls
    world:MouseClick(overlay)
    equal(#world.openedQuestDetails, 1, "the tracker's header clicked once")
    equal(world.openedQuestDetails[1].questID, 1009, "on the quest")
    expect(world.openedQuestDetails[1].secure, "from Blizzard's code, untainted")
    equal(#world.openWorldMapCalls, calls, "no map opened by us")
    expect(not Window(world):IsShown(), "the window closed: the quest log in front")
    expect(not overlay:IsShown(), "the secure button gone with ours")

    -- Its block released since it was placed.
    OpenQuest(world, 1009)
    logButton:RunScript("OnEnter")
    QuestObjectiveTracker.usedBlocks[1009] = nil
    world:MouseClick(overlay)
    equal(#world.openedQuestDetails, 1, "no header to click")
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 1, "its zone's map instead")
    expect(not Window(world):IsShown(), "closed")

    -- A modified click would untrack the quest (or link it in chat) from the
    -- tracker's header: its map instead, as our own click.
    if not C_QuestLog.GetQuestWatchType(1009) then
        world:TrackQuest(1009)
    end
    OpenQuest(world, 1009)
    world:ShowTrackerBlock(1009)
    logButton:RunScript("OnEnter")
    expect(overlay:IsShown(), "the secure button over it")
    world:SetModifier("shift", true)
    world.modifiedClick = "QUESTWATCHTOGGLE"
    calls = #world.openWorldMapCalls
    world:MouseClick(overlay)
    world:SetModifier("shift", false)
    world.modifiedClick = nil
    equal(#world.openedQuestDetails, 1, "Shift Click: the header not clicked")
    expect(C_QuestLog.GetQuestWatchType(1009) ~= nil, "the quest still tracked")
    equal(#world.openWorldMapCalls, calls + 1, "its zone's map instead")
    expect(not Window(world):IsShown(), "closed: the map in front")

    OpenQuest(world, 1009)
    logButton:RunScript("OnEnter")
    world:EnterCombat()
    expect(not overlay:IsShown(), "hidden as combat starts")
    equal(overlay:GetNumPoints(), 0, "unanchored: ours stays movable in combat")
    calls = #world.openWorldMapCalls
    world:ClickFrame(logButton)
    equal(#world.openWorldMapCalls, calls, "no map in combat")
    equal(world.errors[#world.errors], ERR_NOT_IN_COMBAT, "says so")
    expect(Window(world):IsShown(), "the window left open")
    world:LeaveCombat()
    expect(overlay:IsShown(), "back after combat")

    -- In the Encyclopedia tab, which the feature turned off doesn't leave first.
    OpenQuest(world, 1009, "search")
    logButton:RunScript("OnEnter")
    expect(overlay:IsShown(), "over it in the Encyclopedia tab")
    world:Setting("interface.encyclopedia.enabled"):SetValue(false)
    expect(not overlay:IsShown() and not logButton:IsVisible(), "gone with the feature")
end)

test(
    "the quest log button follows the quest log while a quest's page shows, and as the window opens again",
    function(world)
        Open(world)
        local wowhead = Window(world).WowheadButton
        local overlay = Encyclopedia(world).QuestLog.Overlay
        OpenQuest(world, 1001, "search")
        expect(not LogButton(world):IsVisible(), "not in the log: no button")

        world:AcceptQuest({ questID = 1001, title = "Princess Must Die!" })
        world:Fire("QUEST_LOG_UPDATE")
        expect(LogButton(world):IsVisible(), "taken: shown")
        equal(select(2, LogButton(world):GetPoint()), wowhead, "beside the Wowhead link")
        equal(select(2, MapButton(world):GetPoint()), LogButton(world), "Show on map left of it")
        expect(not overlay:IsShown(), "not in the tracker yet: nothing over it")
        world:ShowTrackerBlock(1001)
        world:Fire("QUEST_WATCH_LIST_CHANGED", 1001, true)
        expect(overlay:IsShown(), "in the tracker: the secure button over it, the mouse elsewhere")

        world:AbandonQuest(1001)
        QuestObjectiveTracker.usedBlocks[1001] = nil
        expect(not LogButton(world):IsVisible(), "abandoned: gone")
        equal(select(2, MapButton(world):GetPoint()), wowhead, "Show on map beside the Wowhead link again")
        expect(not overlay:IsShown(), "the secure button with it")
        equal(overlay:GetNumPoints(), 0, "unanchored")

        Window(world):Close()
        world:AcceptQuest({ questID = 1001, title = "Princess Must Die!" })
        world:Fire("QUEST_LOG_UPDATE")
        Window(world):Toggle(false, "search")
        expect(Window(world):IsShown(), "opened again")
        expect(LogButton(world):IsVisible(), "taken while closed: shown as it opens")
        equal(select(2, MapButton(world):GetPoint()), LogButton(world), "Show on map left of it")
    end
)

test("Show on map opens the map of the giver's spawn nearest the player", function(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = data.QUESTS .. "\n" .. Quest(1030, "Near and Far", 10, "AH", "n108", 2)
    -- Most of his spawns in Durotar, one in Elwynn Forest.
    data.NPCS = data.NPCS .. "\n" .. NPC(108, "Wandering Peddler", "2@10,10/2@20,20/1@95,5")
    Encyclopedia(world).Sources:Changed()
    -- In Northshire, on Elwynn Forest's continent.
    world:StandAt(900, 100)
    OpenQuest(world, 1030)
    expect(MapButton(world):IsVisible(), "shown")
    world:ClickFrame(MapButton(world))
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 1, "the map of his spawn on this continent")
    world:StandAt(500, 500, 1)
    OpenQuest(world, 1030)
    world:ClickFrame(MapButton(world))
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 2, "in Durotar, Durotar's")
end)

test("Show on map opens the map on the quest's giver nearest the player, of all its givers", function(world)
    UseData(world)
    local data = Encyclopedia(world).Data
    data.QUESTS = data.QUESTS
        .. "\n"
        .. Quest(1031, "Two Askers", 10, "AH", "n103n101", 1)
        .. "\n"
        .. Quest(1032, "Across the Sea", 10, "AH", "n101n107", 1)
    Encyclopedia(world).Sources:Changed()
    local Places = Encyclopedia(world).Places
    -- Guard Thomas 1,240 yards away, Ma Stonefield 100.
    OpenQuest(world, 1031)
    expect(MapButton(world):IsVisible(), "shown")
    world:ClickFrame(MapButton(world))
    equal(Places:GetPinned().id, 101, "the nearer giver, though listed second")
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 1, "on her map")

    -- In Durotar: Gornek, on the player's continent.
    world:StandAt(500, 500, 1)
    OpenQuest(world, 1032, "search")
    expect(MapButton(world):IsVisible(), "shown")
    world:ClickFrame(MapButton(world))
    equal(Places:GetPinned().id, 107, "the giver on the player's continent")
    equal(world.openWorldMapCalls[#world.openWorldMapCalls].mapID, 2, "on his map")
end)

test("Show on map goes by the page shown: a link followed in the details, Back", function(world)
    Open(world, true)
    local Details = Encyclopedia(world).Details
    -- Follows the first link of `kind` the page shows; returns its entry.
    local function Follow(kind, id)
        for _, row in ipairs(Details:GetLinkRows()) do
            if row.entry and row.entry.kind == kind and (id == nil or row.entry.id == id) then
                row:RunScript("OnClick", "LeftButton")
                return row.entry
            end
        end
    end
    Row(world, 1001):RunScript("OnClick", "LeftButton")
    expect(Follow("npc"), "her giver's link followed")
    equal(Details:GetShown().kind, "npc", "her giver shown")
    expect(not MapButton(world):IsVisible(), "no button for a page that isn't a quest, at once")

    Details.BackButton:RunScript("OnClick", "LeftButton")
    equal(Details:GetShown().id, 1001, "back on the quest")
    expect(MapButton(world):IsVisible(), "the button back with it")

    Follow("npc")
    expect(Follow("quest", 1006), "another of her quests followed")
    expect(MapButton(world):IsVisible(), "shown for a quest reached by a link")
    world:ClickFrame(MapButton(world))
    local giver, quest = Encyclopedia(world).Places:GetPinned()
    equal(giver.id .. " " .. quest.id, "101 1006", "that quest's giver pinned")
end)

test("a quest giver's marker bears the quest's mark, names it first, and opens it in the tab", function(world)
    Open(world)
    Row(world, 1001):RunScript("OnClick", "LeftButton")
    world:ClickFrame(MapButton(world))
    local marker = assert(Markers()[1], "a marker")
    expect(marker.Mark:IsShown(), "the quest's mark")
    equal(marker.Mark:GetAtlas(), "QuestNormal", "a quest to pick up")
    expect(marker.Disc:IsShown(), "in the disc")
    equal(marker.Disc:GetAtlas(), "UI-QuestPoi-QuestNumber", "Blizzard's quest marker")
    expect(not marker.Ring:IsShown() and not marker.Border:IsShown(), "no frame of ours")
    expect(not marker.Highlight:IsShown(), "dark")
    marker:OnMouseEnter()
    expect(marker.Highlight:IsShown(), "lit under the cursor")
    equal(world.tooltip, "Princess Must Die!", "the quest first")
    equal(world.tooltipLines[1], "Ma Stonefield", "then its giver")
    equal(world.tooltipLines[2], "Elwynn Forest", "then the map")
    marker:OnMouseLeave()
    expect(not marker.Highlight:IsShown(), "dark again")

    Row(world, 1002):RunScript("OnClick", "LeftButton")
    Window(world):SelectTab("search")
    marker:OnMouseUpAction("LeftButton", true)
    equal(Window(world):GetSelectedTab(), "quests", "in the Quests tab, which placed it")
    equal(Encyclopedia(world).Details:GetShown().id, 1001, "the quest opened")
    equal(Window(world):GetPicked().id, 1001, "picked there")
    expect(Row(world, 1001).Selected:IsShown(), "its row marked")
    Window(world):SelectTab("search")
    equal(Encyclopedia(world).Details:GetShown(), nil, "the Encyclopedia tab's page untouched")
    marker:OnMouseUpAction("RightButton", true)
    equal(#Markers(), 0, "markers removed")
end)

test("the marker of a quest in the log bears Blizzard's marks: in progress, then ready to turn in", function(world)
    Open(world)
    world:AcceptQuest({ questID = 1001, title = "Princess Must Die!" })
    world:NextFrame()
    OpenQuest(world, 1001)
    world:ClickFrame(MapButton(world))
    local marker = assert(Markers()[1], "a marker")
    expect(marker.Disc:IsShown(), "in the disc")
    equal(marker.Mark:GetAtlas(), "Quest-In-Progress-Icon-yellow", "in progress")
    expect(not marker.Mark.desaturated, "in color")

    marker:OnMouseUpAction("RightButton", true)
    world.questLog[#world.questLog].isComplete = true
    world:Fire("QUEST_LOG_UPDATE")
    world:NextFrame()
    OpenQuest(world, 1001)
    world:ClickFrame(MapButton(world))
    marker = assert(Markers()[1], "a marker")
    equal(marker.Mark:GetAtlas(), "UI-QuestIcon-TurnIn-Normal", "ready to turn in")
end)

-- Opening --------------------------------------------------------------------------

test("Up, Down and Enter in the tab's search box move through the quests", function(world)
    Open(world)
    local Details = Encyclopedia(world).Details
    local box = Tab(world).SearchBox
    box:SetFocus()
    box:RunScript("OnKeyDown", "DOWN")
    equal(Details:GetShown().id, 1001, "the first quest shown")
    box:RunScript("OnKeyDown", "DOWN")
    equal(Details:GetShown().id, 1014, "the next one")
    box:RunScript("OnKeyDown", "UP")
    equal(Details:GetShown().id, 1001, "back up")
    QuestSearch(world, "bounty")
    Window(world):Pick(nil)
    box:RunScript("OnEnterPressed")
    equal(Details:GetShown().id, 1003, "Enter: the first one found")
    expect(Window(world):IsTabShown("quests"), "the quests still shown")
end)

local QUESTS_KEY = "CTRL-Q"

test("from the tab's search box, its key closes the window and the window's key searches", function(world)
    UseData(world)
    world:Bind(QUESTS_KEY, Encyclopedia(world).QUESTS_BINDING)
    world:Bind("CTRL-J", Encyclopedia(world).BINDING)
    Window(world):Open(nil, nil, nil, false, "quests")
    world:NextFrame()
    local box = Tab(world).SearchBox
    box:SetFocus()
    world:PressKey(QUESTS_KEY)
    expect(not Window(world):IsShown(), "closed")

    world:PressKey(QUESTS_KEY)
    expect(world.focus == nil, "opened, the keyboard left to the game")
    box:SetFocus()
    world:PressKey("CTRL-J")
    expect(Window(world):IsTabShown("search"), "the window's key: the Encyclopedia tab")
    expect(SearchBox(world):HasFocus(), "ready to search")
end)

test("the Quests tab's key opens the window on it, and closes it there", function(world)
    UseData(world)
    local binding = Encyclopedia(world).QUESTS_BINDING
    equal(world.env["BINDING_NAME_" .. binding], world.L["interface.encyclopedia.questsBinding"], "binding name")
    world:Bind(QUESTS_KEY, binding)
    world:PressKey(QUESTS_KEY)
    expect(Window(world):IsShown(), "opened")
    equal(Window(world):GetSelectedTab(), "quests", "on the tab")
    expect(world.focus == nil, "the keyboard left to the game")
    world:PressKey(QUESTS_KEY)
    expect(not Window(world):IsShown(), "closed from the tab")

    Window(world):Open()
    world:NextFrame()
    Search(world, "murloc")
    world:PressKey(QUESTS_KEY)
    expect(Window(world):IsTabShown("quests"), "from the Encyclopedia tab, the quests shown")
    equal(SearchBox(world):GetText(), "murloc", "its search kept")

    -- From the Encyclopedia tab's search box, which has the keyboard.
    Window(world):Open(nil, nil, nil, true)
    world:NextFrame()
    world:PressKey(QUESTS_KEY)
    expect(Window(world):IsTabShown("quests"), "the quests shown from the box")
    expect(world.focus == nil, "the keyboard left to the game")
    world:PressKey(QUESTS_KEY)
    expect(not Window(world):IsShown(), "closed from the tab")

    world:Setting("interface.encyclopedia.quests"):SetValue(false)
    Window(world):Close()
    world:PressKey(QUESTS_KEY)
    expect(not Window(world):IsShown(), "nothing while the tab is off")
end)

test("the palette's Zone quests opens the window on the tab, the keyboard left to the game", function(world)
    UseData(world)
    local palette = world.ns:GetFeature("interface", "palette")
    local COMMAND = "interface.encyclopedia.commands.quests"
    local KEY = "commands:" .. COMMAND
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type(world.L[COMMAND])
    local _, picked = palette.Window:GetResults()
    equal(picked, KEY, "found")
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsShown(), "opened")
    equal(Window(world):GetSelectedTab(), "quests", "on the tab")
    expect(world.focus == nil, "the keyboard left to the game")

    -- Run again from the tab: closed, as by its key.
    world:PressKey("CTRL-K")
    world:Type(world.L[COMMAND])
    world:PressKey("ENTER")
    world:NextFrame()
    expect(not Window(world):IsShown(), "closed from the tab")

    -- From the Encyclopedia tab: the quests shown, its search kept.
    Window(world):Open()
    Search(world, "murloc")
    world:PressKey("CTRL-K")
    world:Type(world.L[COMMAND])
    world:PressKey("ENTER")
    world:NextFrame()
    expect(Window(world):IsTabShown("quests"), "the quests shown")
    equal(SearchBox(world):GetText(), "murloc", "the search kept")

    Window(world):Close()
    world:Setting("interface.encyclopedia.quests"):SetValue(false)
    world:PressKey("CTRL-K")
    world:Type(world.L[COMMAND])
    for _, key in ipairs((palette.Window:GetResults())) do
        expect(key ~= KEY, "gone while the tab is off")
    end
end)
