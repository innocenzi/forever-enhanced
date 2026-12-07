-- Fake Forever client: just enough of the WoW API for the addon to load and run
-- outside the game. Loaded fresh, in its own environment, for every test.
-- Returns `world`: the test's handle to drive and inspect the fake client.
--
-- This file holds `world` (the state tests set up and read) and loads the fake
-- client's files (tests/client/, FILES below: what each models) in order, into the
-- test's environment: the globals they define are the client's API, which the addon
-- and the test files see. Each file's header says what it models.
--
-- Each file receives `world` and `client`: what the files share among themselves
-- (their helpers and constants), which neither the addon nor the tests see. A file
-- declares its helpers as locals, exports at its end those other files use
-- (`client.Name = Name`), and imports at its top what it uses from files loaded
-- before it (`local Name = client.Name`): reading what no file exported yet is an
-- error. Helpers for the tests are `world` methods instead, never globals.
--
-- Extending the fake client: model what the client does, measured in game or read
-- in Blizzard's code, in the file of its area (a new area: a new file in FILES,
-- after the files it uses), and keep how it was learned ("like the client",
-- "measured") next to the code modeling it. Frames are created in FILES order,
-- and world:Fire and world:NextFrame run them in that order: two files' frames
-- handling the same event keep their order.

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
