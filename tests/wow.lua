-- Fake Forever client: just enough of the WoW API for the addon to load and run
-- outside the game. Loaded fresh, in its own environment, for every test.
-- Returns `world`: the test's handle to drive and inspect the fake client.
--
-- The world has one bag (ID 0) of BAG_SIZE slots holding item GUID strings
-- (bags 1 to 5, 5 being the reagent bag, have no slots until a test gives them
-- a world.bags entry and a world.bagSizes size), a cursor, a fake clock, and a
-- server that applies sorts on demand and confirms item swaps after
-- SERVER_CONFIRM_SECONDS. It also has a quest log (entries
-- with a distance to the player and objectives), a quest watch list and a
-- combat flag, plus a player position (world.position) and the map pin
-- (world.waypoint). The player can be in a party and/or an instance group
-- (world.party, world.instanceGroup); group chat goes to world.sentChat and
-- incoming chat fires its event, shows a chat bubble and runs through the
-- registered chat filters (world:ReceiveChat(event, message, author, info):
-- the message gets the next line ID, and the filters run once per chat window
-- showing it, like the client; ChatFrame1 and ChatFrame3 show what players
-- say. Windows that don't agree on a message are an error. It returns
-- whether the message was hidden). Like the client, bubbles are reused once
-- hidden, and forbidden to addons while world.bubblesForbidden (in dungeons
-- and raids).
-- At a merchant, the player has world.money and gear to repair for
-- world.repairCost; sold items are credited after SERVER_CONFIRM_SECONDS.
--
-- The character bank is two purchased tabs (containers 6 and 7, of
-- world.bagSizes slots) out of world.maxBankTabs, with a bag in tab 2's bank bag
-- slot. Like the client, bank contents only exist while the bank is open.
--
-- The player can target a unit (world.target, a GUID) that may have a
-- nameplate (world.namePlates). Like Forever, combo points are held per unit
-- (world.comboPoints, by GUID): a unit keeps its points when the player
-- targets another or builds points on another. Units have health
-- (world.health, by GUID), shown on the target frame and their nameplates.
--
-- Console variables live in world.cvars. The soft interact target (what the
-- Interact Key would act on) is world.softInteract, picked from
-- world.nearbyObject while the soft target CVars allow it.
--
-- Slash commands are registered like in the client (SlashCmdList, SLASH_<KEY>n)
-- and run from world:Chat, which first imports them into hash_SlashCmdList.
--
-- Clicks and key presses: the fake client counts those running
-- (world.hardware: world:ClickFrame and the other click helpers,
-- world:ClickMenuEntry, key presses such as world:PressKey), and the calls
-- the client only runs from one (C_FriendList.SendWho) assert it.
-- tests/run.lua loads Bindings.xml: a key bound to one of its bindings
-- (world:Bind, world:PressKey) runs its body (world.bindingCommands).
--
-- Work paced by time (ns:CreateFrameBudget, core/pacing.lua: the
-- encyclopedia index's build and searches, the Quests tab's catalog) reads
-- debugprofilestop, the fake client's clock: it moves world.profileTick ms
-- per read (about what as many index entries cost in game), so pacing is the
-- same on every machine. A test waiting for such work steps frames
-- (world:NextFrame()).

local BAG_SIZE = 4
local SERVER_CONFIRM_SECONDS = 0.05

local world = {
    now = 0,
    frames = {},
    textures = {},
    fontStrings = {},
    timers = {},
    nextFrameCallbacks = {},
    pendingErrors = {},
    settings = {},
    categories = {},
    eventRegistry = {},
    errors = {},
    warnings = {},
    prints = {},
    hiddenPopups = {},
    popups = {},
    sold = {},
    excludedFromJunkSell = {},
    -- The bag menu's other options: { [bagID] = { [flag] = true } }, [0] the backpack's.
    bagFlags = {},
    -- Creature models' bounding boxes: { [displayID] = { width, depth, height } }.
    modelBoxes = {},
    sellPrices = {},
    unloadedItems = {},
    -- Item names by ID (C_Item.GetItemNameByID), the ID itself otherwise.
    itemNames = {},
    -- The items whose data the addon asked for (C_Item.RequestLoadItemDataByID), in order.
    itemDataRequests = {},
    -- Those still waiting for their ITEM_DATA_LOAD_RESULT (world:LoadItem, world:FailItemLoad).
    pendingItemData = {},
    sellAllJunkEnabled = true,
    sellAllJunkCalls = 0,
    money = 0,
    repairCost = 0,
    durability = {},
    merchantCanRepair = true,
    merchantItems = {},
    guildRepair = { allowed = false, withdrawLimit = 0 },
    repairs = {},
    swapTimes = {},
    pickups = 0,
    splits = 0,
    alt = false,
    cursor = nil,
    blockDrops = false,
    bags = { [0] = { "G1", "G2", nil, "GJUNK" }, [6] = { "B1", nil, "B2" }, [7] = { nil, "B3" } },
    bagSizes = { [6] = 4, [7] = 2 },
    quality = { GJUNK = 0 },
    noValue = {},
    bound = {},
    buyback = {},
    counts = { B2 = 20 },
    itemIDs = {},
    mailAttachments = {},
    maxStacks = {},
    itemFamilies = {},
    bagFamilies = {},
    itemTypes = {},
    weaponSubclasses = {},
    questItems = {},
    itemClasses = {},
    startsQuest = {},
    completedQuests = {},
    questFrame = nil,
    bankOpen = false,
    bankTabs = { 6, 7 },
    maxBankTabs = 3,
    bankBags = { [2] = "GBAG" },
    auctions = {},
    replicateRequests = 0,
    replicateReads = 0,
    replicateList = {},
    browseResults = {},
    commodityResults = {},
    itemResults = {},
    player = {
        guid = "Player-1-00000001",
        name = "Hylmew",
        surname = "Fortbras",
        class = "MAGE",
        -- Its race file (UnitRace's second return, RACES).
        race = "Scourge",
        realm = "Forever",
        faction = "Horde",
        level = 12,
        attackPower = 0,
        spellPower = {},
        talents = {},
        -- Hand ("main", "off") -> { low, high, speed }: weapon damage, attack power included.
        weapons = {},
        critChance = 0, -- percent
    },
    itemSearch = "",
    modifiedClicks = {},
    sortRequested = false,
    -- Bank types C_Container.SortBank was called with, in order.
    bankSorts = {},
    questLog = {},
    watches = {},
    superTracked = 0,
    inCombat = false,
    questSorts = 0,
    -- Events Blizzard's quest tracker module handled, in order.
    trackerEvents = {},
    -- Updates Blizzard's objective tracker ran, and the errors its updates threw.
    trackerUpdates = 0,
    trackerErrors = {},
    -- Events the quest log beside the map handled, in order.
    questLogEvents = {},
    position = { x = 0, y = 0, continentID = 0 },
    onTaxi = false,
    party = false,
    -- The others in the party: { name, surname, guid, leader }.
    partyMembers = {},
    instanceGroup = false,
    -- Clicks and key presses running (the moments the client allows some calls).
    hardware = 0,
    sentChat = {},
    chatLinks = {},
    forbidden = {},
    chatFilters = {},
    chatLineID = 0,
    chatBubbles = {},
    bubblesForbidden = false,
    target = nil,
    comboPoints = {},
    namePlates = {},
    health = {},
    dead = {},
    auras = {},
    -- Unit GUIDs whose identity the client keeps secret (restricted units).
    secretIdentities = {},
    SERVER_CONFIRM_SECONDS = SERVER_CONFIRM_SECONDS,
}

-- The fake client's internals its files share (their helpers and constants),
-- never seen by the addon or the tests: a file exports what it declares at its
-- end and imports what it uses at its top, from files loaded before it.
local client = setmetatable({}, {
    __index = function(_, key)
        error("client." .. key .. " isn't exported yet", 2)
    end,
})
client.BAG_SIZE = BAG_SIZE
client.SERVER_CONFIRM_SECONDS = SERVER_CONFIRM_SECONDS

-- The fake client's files (tests/client/), loaded in this order.
local FILES = {
    "core", -- Lua and core helpers, Enum, Constants, the clock, timers, events, secret values
    "taint", -- taint: secure hooks, issecurevariable, secure boundaries (whose code is running)
    "regions", -- frames', textures' and font strings' methods: layout, focus, mouse, model scenes, animations
    "frames", -- CreateFrame, Blizzard's templates, status bars, pools, item button helpers
    "menus", -- menus: descriptions, context menus, dropdowns
    "panels", -- UI panels: the panel manager, Blizzard's panels, dragging windows
    "ui", -- tooltips, errors, sounds, dialogs, the game's strings and colors
    "settings", -- console variables and the settings panel (Options)
    "items", -- items: locations, C_Item, item data loading, equipment
    "merchant", -- the merchant (selling, repairs, junk) and the auction house
    "bags", -- bags, the cursor and C_Container, Blizzard's bag frames
    "bank", -- the bank (C_Bank, the bank frames, the saved bank), mail and trade
    "player", -- the player: identity, stats, talents, classes, races, reputation, achievements
    "units", -- units: the target, combo points, health, auras, nameplates, soft interact, layers
    "chat", -- chat: chat windows, filters, bubbles, slash commands
    "social", -- the group, invites, friends, addon messages, who
    "maps", -- maps and positions: the map tree, instances, C_Map, super tracking
    "quests", -- quests: the quest log, watches, the quest window, quest tooltips
    "tracker", -- Blizzard's objective tracker: the quest log beside the map, the quest and recipe trackers
    "worldmap", -- the world map: its frame, data providers and pins
    "mapcanvas", -- the world map's canvas: zoom, pan, mouse input, writes into Blizzard's map
    "professions", -- professions: skills, recipes, the profession window, reagents
    "secure", -- secure frames: protected actions, restricted snippets, macro conditions, state drivers
    "spells", -- spells: casting, cooldowns, the spellbook, refused casts, minimap tracking
    "actionbars", -- Blizzard's action bars and buttons
    "input", -- input: modifier keys, the mouse, key bindings, clicks and key presses
    "macros", -- macros and the macro window
}
do
    -- tests/run.lua's: loads a file into this client's environment.
    local loadFile = ...
    for _, name in ipairs(FILES) do
        loadFile("tests/client/" .. name .. ".lua", world, client)
    end
end

return world
