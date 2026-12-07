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
}
do
    -- tests/run.lua's: loads a file into this client's environment.
    local loadFile = ...
    for _, name in ipairs(FILES) do
        loadFile("tests/client/" .. name .. ".lua", world, client)
    end
end

local Region = client.Region
local FindFrame = client.FindFrame
local NUM_ACTION_BUTTONS = client.NUM_ACTION_BUTTONS
local BaseSpell = client.BaseSpell
local AssertAllowed = client.AssertAllowed
local SetDriverState = client.SetDriverState
local DeliverErrors = client.DeliverErrors

function IsAltKeyDown()
    return world.alt
end

function IsShiftKeyDown()
    return world.shift == true
end

function IsControlKeyDown()
    return world.ctrl == true
end

-- world.mouse: the cursor on screen, { x, y } from the bottom left.
world.mouse = { x = 0, y = 0 }
function GetCursorPosition()
    return world.mouse.x, world.mouse.y
end

function GetPlayerFacing()
    return world.facing
end

function IsModifierKeyDown()
    return IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() == true
end

function world:SetAlt(down)
    self.alt = down
    self:Fire("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end

-- The world's mouse focus (GetMouseFoci): world.mouseFoci.
world.mouseFoci = {}
function GetMouseFoci()
    return world.mouseFoci
end

function world:SetShift(down)
    self.shift = down
    self:Fire("MODIFIER_STATE_CHANGED", "LSHIFT", down and 1 or 0)
end

-- Windows ------------------------------------------------------------------------------

-- Holds or releases "shift", "ctrl" or "alt".
function world:SetModifier(key, down)
    self[key] = down
end

-- Bindings ---------------------------------------------------------------------------
-- world.bindingCommands[name]: the body of the addon's Bindings.xml binding
-- `name` (loaded by tests/run.lua), run when a key bound to it goes down.

world.bindingCommands = {}

function GetBindingKey(command)
    local keys = {}
    for key, bound in pairs(world.bindings) do
        if bound == command then
            table.insert(keys, key)
        end
    end
    table.sort(keys)
    return unpack(keys)
end

-- The player's bindings (world.bindings), set like the Keybindings page does:
-- SetBinding(key) unbinds the key; world.savedBindings counts SaveBindings calls.
world.savedBindings = 0
KEY_UNBOUND_ERROR = "|cffff0000Action %s is Now Unbound!|r"
NOT_BOUND = "Not Bound"

function SetBinding(key, command)
    AssertAllowed("SetBinding")
    world.bindings[key] = command
    world:Fire("UPDATE_BINDINGS")
    return true
end

function GetBindingAction(key)
    return world.bindings[key] or ""
end

function GetCurrentBindingSet()
    return 2 -- Enum.BindingSet.Character
end

function SaveBindings(which)
    assert(which == 1 or which == 2, "unknown binding set")
    world.savedBindings = world.savedBindings + 1
end

-- Like Blizzard's (BindingUtil.lua): the BINDING_NAME_ global, or the command.
function GetBindingName(command)
    return _G["BINDING_NAME_" .. command] or command
end

-- Like Blizzard's (BindingUtil.lua) for unmodified keys: the key's name.
function GetBindingText(key)
    return key
end

-- Replaces the owner's override of `key` by `override` (nil: none).
local function SetOverride(owner, key, override)
    for i = #world.overrides, 1, -1 do
        local existing = world.overrides[i]
        if existing.owner == owner and existing.key == key then
            table.remove(world.overrides, i)
        end
    end
    if override then
        table.insert(world.overrides, override)
    end
    world:Fire("UPDATE_BINDINGS")
end

function SetOverrideBindingClick(owner, priority, key, name, button)
    AssertAllowed("SetOverrideBindingClick")
    SetOverride(owner, key, name and {
        owner = owner,
        priority = priority,
        key = key,
        name = name,
        button = button or "LeftButton",
    })
end

-- To a binding command ("INTERACTTARGET").
function SetOverrideBinding(owner, priority, key, command)
    AssertAllowed("SetOverrideBinding")
    SetOverride(owner, key, command and { owner = owner, priority = priority, key = key, command = command })
end

function ClearOverrideBindings(owner)
    AssertAllowed("ClearOverrideBindings")
    for i = #world.overrides, 1, -1 do
        if world.overrides[i].owner == owner then
            table.remove(world.overrides, i)
        end
    end
    world:Fire("UPDATE_BINDINGS")
end

-- The override binding a key runs, or nil: priority ones first, then the latest.
local function OverrideFor(key)
    local found
    for _, override in ipairs(world.overrides) do
        if override.key == key and (not found or override.priority or not found.priority) then
            found = override
        end
    end
    return found
end

function GetActionInfo(slot)
    if world.actions[slot] then
        return world.actionItems[slot] and "item" or "spell", world.actions[slot]
    end
end

function PickupAction(slot)
    AssertAllowed("PickupAction")
    world.cursorAction, world.cursorActionItem = world.actions[slot], world.actionItems[slot]
    world.actions[slot], world.actionItems[slot] = nil, nil
    world:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

function PlaceAction(slot)
    AssertAllowed("PlaceAction")
    world.actions[slot], world.cursorAction = world.cursorAction, world.actions[slot]
    world.actionItems[slot], world.cursorActionItem = world.cursorActionItem, world.actionItems[slot]
    world:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

function IsModifiedClick(action)
    return world.modifiedClick == action
end

-- Blizzard's action buttons ------------------------------------------------------------

-- A spell newly put on a bar is marked (world.newActions, by slot) and its
-- buttons show NewActionTexture until used or hovered.
world.newActions = {}

function GetNewActionHighlightMark(slot)
    return world.newActions[slot]
end

function ClearNewActionHighlight(slot)
    world.newActions[slot] = nil
end

-- Every action bar button registers with it (ActionBarButtonEventsFrameMixin).
ActionBarButtonEventsFrame = CreateFrame("Frame", "ActionBarButtonEventsFrame")
ActionBarButtonEventsFrame.frames = {}

function ActionBarButtonEventsFrame:ForEachFrame(func)
    for _, frame in pairs(self.frames) do
        func(frame)
    end
end

-- Name: the macro name label (ActionBarActionButtonMixin:Update sets its text only).
local function ActionButton(name, bindingAction, bar)
    local button = CreateFrame("CheckButton", name, bar)
    table.insert(ActionBarButtonEventsFrame.frames, button)
    button.protected = true
    button.bindingAction = bindingAction
    button.Name = button:CreateFontString()
    button.icon = button:CreateTexture()
    button.NewActionTexture = button:CreateTexture()
    button.NewActionTexture:Hide()
    button:SetSize(45, 45)
    function button:UpdateHighlightMark()
        self.NewActionTexture:SetShown(GetNewActionHighlightMark(self.action) == true)
    end
    return button
end

-- What SecureActionButton_OnClick runs for an action button (SECURE_ACTIONS.action).
function UseAction(slot)
    CastSpellByName(C_Spell.GetSpellName(world.actions[slot]))
end

-- Blizzard's TryUseActionButton: casts the button's spell and clears its new mark.
local function UseActionButton(button)
    UseAction(button.action)
    if GetNewActionHighlightMark(button.action) then
        ClearNewActionHighlight(button.action)
        button:UpdateHighlightMark()
    end
end

-- Blizzard's action bars (ActionBarMixin): each makes its 12 buttons
-- (actionButtons, each with its `bar` and its `index`) and shows the first
-- numButtonsShowable of them (Edit Mode's count), the empty ones hidden but
-- while something is dragged (not modelled: the buttons stay shown). The main
-- bar and Action Bar 2 are shown; Action Bars 3 to 8, off in Options, are
-- hidden (world:ShowActionBar). The main bar's slots follow its page
-- (UpdateMainBar); the others have their own.
local function ActionBar(name, buttonPrefix, bindingPrefix, firstSlot, shown)
    local bar = CreateFrame("Frame", name, UIParent)
    bar.actionButtons = {}
    bar.numButtonsShowable = NUM_ACTION_BUTTONS
    bar:SetShown(shown)
    for i = 1, NUM_ACTION_BUTTONS do
        local button = ActionButton(buttonPrefix .. i, bindingPrefix .. i, bar)
        button.bar, button.index = bar, i
        button.action = firstSlot and firstSlot + i - 1
        bar.actionButtons[i] = button
    end
end

ActionBar("MainActionBar", "ActionButton", "ACTIONBUTTON", nil, true)
ActionBar("MultiBarBottomLeft", "MultiBarBottomLeftButton", "MULTIACTIONBAR1BUTTON", 61, true)
ActionBar("MultiBarBottomRight", "MultiBarBottomRightButton", "MULTIACTIONBAR2BUTTON", 49, false)
ActionBar("MultiBarRight", "MultiBarRightButton", "MULTIACTIONBAR3BUTTON", 25, false)
ActionBar("MultiBarLeft", "MultiBarLeftButton", "MULTIACTIONBAR4BUTTON", 37, false)
ActionBar("MultiBar5", "MultiBar5Button", "MULTIACTIONBAR5BUTTON", 145, false)
ActionBar("MultiBar6", "MultiBar6Button", "MULTIACTIONBAR6BUTTON", 157, false)
ActionBar("MultiBar7", "MultiBar7Button", "MULTIACTIONBAR7BUTTON", 169, false)

-- Shows or hides an action bar, as its checkbox in Options does.
function world:ShowActionBar(name, shown)
    _G[name]:SetShown(shown)
end

-- What ActionBarController does on a page or bonus bar change.
local function UpdateMainBar()
    local bar = world.actionBar
    local page = (bar.bonus > 0 and bar.page == 1) and 6 + bar.bonus or bar.page
    for i = 1, NUM_ACTION_BUTTONS do
        _G["ActionButton" .. i].action = (page - 1) * NUM_ACTION_BUTTONS + i
    end
end
UpdateMainBar()

local function UpdateStateDrivers()
    for frame, drivers in pairs(world.stateDrivers) do
        for state, driver in pairs(drivers) do
            SetDriverState(frame, state, driver)
        end
    end
end

-- Puts the spell in an action slot, like dragging it from the spellbook.
function world:PlaceSpell(slot, spellID)
    self.actions[slot] = spellID
    self.actionItems[slot] = nil
    self:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

-- Puts the item in an action slot, like dragging it from the bags.
function world:PlaceItem(slot, itemID)
    self.actions[slot] = itemID
    self.actionItems[slot] = true
    self:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

-- The item ID in an action slot, nil when it holds a spell or nothing.
function world:ActionItem(slot)
    return self.actionItems[slot] and self.actions[slot] or nil
end

-- The player reaching `level` (PLAYER_LEVEL_UP comes before UnitLevel gives it,
-- PLAYER_LEVEL_CHANGED after: the order unmeasured).
function world:LevelUp(level)
    local oldLevel = self.player.level
    self:Fire("PLAYER_LEVEL_UP", level)
    self.player.level = level
    self:Fire("PLAYER_LEVEL_CHANGED", oldLevel, level, true)
end

-- A trainer teaching the spell (a new rank keeps its name): the player knows
-- it (IsPlayerSpell), then the spellbook changes.
function world:LearnSpell(spellID)
    self.playerSpells[spellID] = true
    self:Fire("LEARNED_SPELL_IN_SKILL_LINE", spellID, 1, false)
    self:Fire("SPELLS_CHANGED")
end

-- Like learning a new rank: the game marks the slot new, and its buttons show it.
function world:MarkNewAction(slot)
    self.newActions[slot] = true
    for _, frame in ipairs(self.frames) do
        if frame.UpdateHighlightMark and frame.action == slot then
            frame:UpdateHighlightMark()
        end
    end
end

function world:Bind(key, command)
    self.bindings[key] = command
    self:Fire("UPDATE_BINDINGS")
end

-- Stealth and the like: the main bar shows the stance's bonus bar (0: none).
function world:SetBonusBar(bonus)
    self.actionBar.bonus = bonus
    UpdateMainBar()
    UpdateStateDrivers()
    self:Fire("UPDATE_BONUS_ACTIONBAR")
end

function world:SetActionBarPage(page)
    self.actionBar.page = page
    UpdateMainBar()
    UpdateStateDrivers()
    self:Fire("ACTIONBAR_PAGE_CHANGED")
end

function world:SetSpellUsable(spellID, usable)
    self.unusableSpells[BaseSpell(spellID)] = not usable or nil
    self:Fire("SPELL_UPDATE_USABLE")
end

-- Energy running short of (or back up to) the spell's cost: only the power
-- event fires, as for a spell on a bar page out of view.
function world:SetShortOfPower(spellID, short)
    self.noPowerSpells[BaseSpell(spellID)] = short or nil
    self:Fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
end

-- Learns `rank` of a spell, which costs more than the player has.
function world:LearnCostlyRank(rank)
    self.highestRanks[BaseSpell(rank)] = rank
    self.noPowerRanks[rank] = true
    self:Fire("SPELLS_CHANGED")
end

local function TakesClick(frame, button, down)
    if not frame.registeredClicks then
        return true
    end
    local suffix = down and "Down" or "Up"
    for _, click in ipairs(frame.registeredClicks) do
        if click == "Any" .. suffix or click == button .. suffix then
            return true
        end
    end
    return false
end

-- Binding commands the game runs itself, on key down: world.interactions
-- lists those run (INTERACTTARGET acts on the soft interact object, else on
-- the target; INTERACTMOUSEOVER on the mouseover).
world.interactions = {}
local GAME_COMMANDS = { INTERACTTARGET = true, INTERACTMOUSEOVER = true }
-- Every other binding command a key runs (Blizzard's TOGGLECHARACTER0...,
-- whose bodies the fake client doesn't have), on key down, in order: the
-- game runs them from the key press, as its own code.
world.ranBindings = {}

-- One click of a frame (the mouse, or a click binding: `isKeyPress`), with its
-- pre and post clicks, then the errors of the casts it made. OnClick gets
-- the client's extra arguments (SecureActionButton_OnClick's isKeyPress and
-- isSecureAction).
local function ClickFrame(frame, button, down, isKeyPress)
    if not TakesClick(frame, button, down) then
        return
    end
    world.hardware = world.hardware + 1
    frame:RunScript("PreClick", button, down)
    frame:RunScript("OnClick", button, down, isKeyPress == true, true)
    frame:RunScript("PostClick", button, down)
    world.hardware = world.hardware - 1
    DeliverErrors()
end

-- A mouse click of one of the addon's buttons (a hardware event).
function world:ClickFrame(frame)
    ClickFrame(frame, "LeftButton", false)
end

-- A mouse click as the client sends it to a frame registered for both: the
-- press, then the release (a secure action button acts on the release).
function world:MouseClick(frame)
    ClickFrame(frame, "LeftButton", true)
    ClickFrame(frame, "LeftButton", false)
end

-- Button:Click(): its click scripts run, not a hardware event of its own.
function Region:Click(button)
    self:RunScript("PreClick", button or "LeftButton", false)
    self:RunScript("OnClick", button or "LeftButton", false)
    self:RunScript("PostClick", button or "LeftButton", false)
end

-- What the key runs now: "CLICK <frame>" for an override click binding, the
-- binding command otherwise (nil when unbound).
local function KeyTarget(key)
    local override = OverrideFor(key)
    if override then
        return override.command or "CLICK " .. override.name
    end
    return world.bindings[key]
end

-- A key going down or up. An override click binding clicks its frame; a
-- Blizzard action button binding runs ActionButtonDown / ActionButtonUp: the
-- button shows pushed while held and casts its slot's spell on the press
-- (ActionButtonUseKeyDown). Measured in game: when the key's binding changes
-- while it's held, the release goes nowhere, neither to the old binding nor to
-- the new one.
world.heldKeys = {}

local function RunKey(key, down)
    local target = KeyTarget(key)
    if down then
        world.heldKeys[key] = target
    else
        local held = world.heldKeys[key]
        world.heldKeys[key] = nil
        if held ~= target then
            return
        end
    end
    local override = OverrideFor(key)
    if override and override.name then
        ClickFrame(assert(_G[override.name], "no frame " .. override.name), override.button, down, true)
        return
    end
    -- A click binding (Bindings.xml's CLICK bindings, set by the player).
    local clicked, clickButton = (target or ""):match("^CLICK ([^:]+):(.+)$")
    if clicked then
        ClickFrame(assert(_G[clicked], "no frame " .. clicked), clickButton, down, true)
        return
    end
    if target and GAME_COMMANDS[target] then
        if down then
            table.insert(world.interactions, target)
        end
        return
    end
    local command = target and world.bindingCommands[target]
    if command then
        if down then
            command()
        end
        return
    end
    if target and down then
        table.insert(world.ranBindings, target)
    end
    for _, frame in ipairs(world.frames) do
        if target and frame.bindingAction == target then
            if down then
                if frame:GetButtonState() == "NORMAL" then
                    frame:SetButtonState("PUSHED")
                end
                if frame.action and world.actions[frame.action] then
                    UseActionButton(frame)
                end
            elseif frame:GetButtonState() == "PUSHED" then
                frame:SetButtonState("NORMAL")
            end
        end
    end
end

-- The edit box with the focus gets every key before the bindings: OnKeyDown
-- / OnKeyUp with the key alone, its modifiers held ("CTRL-K": K with Ctrl
-- down). Then, on the key going down, it types the key's character (OnChar,
-- then OnTextChanged with userInput true; at the text's end only), deletes
-- the last character on Backspace, and runs OnEnterPressed, OnEscapePressed
-- or OnTabPressed. The key goes on to the bindings only when the edit box
-- lets it through (SetPropagateKeyboardInput, off by default); measured,
-- Enter let through still runs OnEnterPressed first, and the release of a
-- key let through goes to the bindings too, never to the edit box. The whole
-- text selected from code (HighlightText) is typed over (unmeasured). Not
-- modelled (measured: they work): held keys repeating, selecting by hand,
-- cutting and pasting. IsKeyDown(key): whether the key (as SendKey names it) is held.
world.keysDown = {}
local passedKeys = {}

function IsKeyDown(key)
    return world.keysDown[key] == true
end

function Region:SetPropagateKeyboardInput(propagate)
    AssertAllowed("SetPropagateKeyboardInput")
    self.propagateKeyboardInput = propagate == true
end

local MODIFIERS = { ALT = "alt", CTRL = "ctrl", SHIFT = "shift" }

-- The key without its modifiers, and the modifier flags it holds.
local function SplitModifiers(key)
    local held = {}
    while true do
        local modifier, rest = key:match("^(%u+)%-(.+)$")
        if not MODIFIERS[modifier] then
            return key, held
        end
        held[MODIFIERS[modifier]] = true
        key = rest
    end
end

local EDIT_BOX_SCRIPTS =
    { ENTER = "OnEnterPressed", NUMPADENTER = "OnEnterPressed", ESCAPE = "OnEscapePressed", TAB = "OnTabPressed" }

-- What a focused edit box does with a key going down.
local function EditBoxKey(editBox, key, char)
    if EDIT_BOX_SCRIPTS[key] then
        editBox:RunScript(EDIT_BOX_SCRIPTS[key])
    elseif key == "BACKSPACE" then
        local text = editBox:GetText()
        if text ~= "" then
            editBox.text = editBox.highlighted and "" or text:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
            editBox.highlighted = nil
            editBox:RunScript("OnTextChanged", true)
        end
    elseif char then
        -- Typed over the selected text.
        local text = editBox.highlighted and "" or editBox:GetText()
        editBox.highlighted = nil
        local limit = editBox.maxLetters or 0
        local _, length = text:gsub("[^\128-\191]", "")
        if limit == 0 or length < limit then
            editBox.text = text .. char
            editBox:RunScript("OnChar", char)
            editBox:RunScript("OnTextChanged", true)
        end
    end
end

-- Whether the focused edit box kept the key from the bindings.
local function EditBoxTakes(key, down, char)
    if not down and passedKeys[key] then
        passedKeys[key] = nil
        return false
    end
    local editBox = world.focus
    if not (editBox and editBox:IsVisible()) then
        return false
    end
    local base, held = SplitModifiers(key)
    local alt, ctrl, shift = world.alt, world.ctrl, world.shift
    for flag in pairs(held) do
        world[flag] = true
    end
    editBox:RunScript(down and "OnKeyDown" or "OnKeyUp", base)
    local propagate = editBox.propagateKeyboardInput == true
    if down and editBox:HasFocus() then
        EditBoxKey(editBox, base, char)
    end
    world.alt, world.ctrl, world.shift = alt, ctrl, shift
    passedKeys[key] = down and propagate or nil
    return not propagate
end

-- The key, then the errors of the casts it made.
local function SendKey(key, down, char)
    world.keysDown[key] = down or nil
    world.hardware = world.hardware + 1
    if not EditBoxTakes(key, down, char) then
        local focus = world.focus
        RunKey(key, down)
        -- A binding that put the keyboard in an edit box: the key's character
        -- is then typed in it (which the palette undoes for its own key).
        if down and char and world.focus and world.focus ~= focus then
            EditBoxKey(world.focus, "", char)
        end
    end
    world.hardware = world.hardware - 1
    DeliverErrors()
end

-- Types `text`, a key press per character (UTF-8), in the same frame.
function world:Type(text)
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local key = char == " " and "SPACE" or char:upper()
        SendKey(key, true, char)
        SendKey(key, false)
    end
end

function world:KeyDown(key)
    SendKey(key, true)
end

function world:KeyUp(key)
    SendKey(key, false)
end

-- A key press spans frames: the release comes a frame after the press.
function world:PressKey(key)
    SendKey(key, true)
    self:NextFrame()
    SendKey(key, false)
end

-- A left click on whatever lies on top of the button: our overlay when shown.
function world:ClickButton(button)
    local target = button
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.secure and frame:IsShown() then
            target = frame
        end
    end
    if target == button then
        UseActionButton(button)
        DeliverErrors()
        return
    end
    -- Like a key press, the release comes a frame after the press. Clicked as
    -- a key press: unmeasured whether the game passes a mouse click on our
    -- overlay as a secure mouse press, acting on the release with its `type`
    -- (which it doesn't set) instead of pressAndHoldAction's down and up.
    ClickFrame(target, "LeftButton", true, true)
    self:NextFrame()
    ClickFrame(target, "LeftButton", false, true)
end

-- The replacement shown on the button: its icon and whether its glow played, or
-- nil.
function world:SwapShown(button)
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.Glow and frame:IsShown() then
            return frame.Icon.texture, frame.Glow.ProcStartAnim.playing
        end
    end
end

-- Whether the replacement shown on the button covers the button's cooldown
-- swipe (which like the client's uses the button's frame level).
function world:SwapCoversCooldown(button)
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.Glow and frame:IsShown() then
            return frame:GetFrameLevel() > button:GetFrameLevel()
        end
    end
end

-- The overlay frame (our secure button) on the button, shown or not.
function world:Overlay(button)
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.secure then
            return frame
        end
    end
end

-- The macro icon picker (Blizzard_MacroUI, load-on-demand): MacroPopupFrame,
-- an IconSelectorPopupFrameTemplate. Its icons: world.macroIcons, by icon type
-- (the client's GetMacroIcons and GetMacroItemIcons, with repeats), the
-- spellbook's first; a few are paths, like GetLooseMacroIcons'.
world.macroIcons = {
    Spell = {
        [[INTERFACE\ICONS\INV_MISC_QUESTIONMARK]],
        132090, -- ability_backstab (Backstab)
        136189, -- spell_shadow_ritualofsacrifice (Sinister Strike)
        135807, -- spell_fire_fireball
        135808, -- spell_fire_fireball02
        135809, -- spell_fire_firebolt
        132090,
    },
    Item = {
        135807,
        134414, -- inv_misc_rune_01
        133784, -- inv_misc_coin_01
    },
}
local ICON_TYPES = { "Spell", "Item" }

-- Macros, per tab: { name, icon, body, shownIcon }. `icon` is the one the
-- player picked (C_Macro.GetSelectedMacroIcon), `shownIcon` what GetMacroInfo
-- shows instead, like a question mark macro showing its spell's icon. The
-- client keeps each tab sorted by name. Indexes: account macros first, then
-- character macros after MAX_ACCOUNT_MACROS.
world.macros = { account = {}, character = {} }
CLICK_BINDING_BUTTON_DISABLED = "Disabled while in click binding mode"

function InClickBindingMode()
    return world.clickBinding == true
end

local function MacroAt(index)
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    if index > base then
        return world.macros.character[index - base]
    end
    return world.macros.account[index]
end

function GetNumMacros()
    return #world.macros.account, #world.macros.character
end

function GetMacroInfo(index)
    local macro = MacroAt(index)
    if macro then
        return macro.name, macro.shownIcon or macro.icon, macro.body
    end
end

C_Macro = {}

function C_Macro.GetSelectedMacroIcon(index)
    local macro = MacroAt(index)
    return macro and macro.icon
end

-- After the macros of the same name, like a stable sort.
function CreateMacro(name, icon, body, perCharacter)
    assert(not world.inCombat, "ADDON_ACTION_BLOCKED: CreateMacro")
    local macros = perCharacter and world.macros.character or world.macros.account
    local max = perCharacter and Constants.MacroConsts.MAX_CHARACTER_MACROS or Constants.MacroConsts.MAX_ACCOUNT_MACROS
    assert(#macros < max, "no room for another macro")
    local position = #macros + 1
    for index, macro in ipairs(macros) do
        if macro.name > name then
            position = index
            break
        end
    end
    table.insert(macros, position, { name = name, icon = icon, body = body or "" })
    world:Fire("UPDATE_MACROS")
    return position + (perCharacter and Constants.MacroConsts.MAX_ACCOUNT_MACROS or 0)
end

function EditMacro(index, name, icon, body)
    assert(not world.inCombat, "ADDON_ACTION_BLOCKED: EditMacro")
    local macro = assert(MacroAt(index), "no macro")
    macro.name = name or macro.name
    macro.icon = icon or macro.icon
    macro.body = body or macro.body
    world:Fire("UPDATE_MACROS")
    return index
end

function PanelTemplates_GetSelectedTab(frame)
    return frame.selectedTab
end

-- MacroFrame (MacroFrameMixin): its tabs, the selected macro, its text and the
-- buttons along the bottom.
local function LoadMacroFrame()
    local frame = CreateFrame("Frame", "MacroFrame", UIParent)
    frame:Hide()
    frame.MacroSelector = CreateFrame("Frame", nil, frame)
    function frame.MacroSelector:SetSelectedIndex(index)
        self.selectedIndex = index
    end
    function frame.MacroSelector:GetSelectedIndex()
        return self.selectedIndex
    end
    local text = CreateFrame("EditBox", "MacroFrameText", frame)
    text:HookScript("OnTextChanged", function(_, userInput)
        if userInput then
            frame.textChanged = true
        end
    end)
    -- The buttons, at their XML anchors.
    local background = CreateFrame("Frame", "MacroFrameSelectedMacroBackground", frame)
    background:SetPoint("TOPLEFT", 5, -218)
    local scrollFrame = CreateFrame("ScrollFrame", "MacroFrameScrollFrame", frame)
    scrollFrame:SetPoint("TOPLEFT", background, "BOTTOMLEFT", 11, -13)
    local function AddButton(name, ...)
        local button = CreateFrame("Button", name, frame, "UIPanelButtonTemplate")
        button:SetPoint(...)
    end
    AddButton("MacroEditButton", "TOPLEFT", background, "TOPLEFT", 55, -30)
    AddButton("MacroCancelButton", "BOTTOMRIGHT", scrollFrame, "TOPRIGHT", 25, 10)
    AddButton("MacroSaveButton", "BOTTOM", MacroCancelButton, "TOP", 0, 15)
    AddButton("MacroDeleteButton", "BOTTOMLEFT", frame, "BOTTOMLEFT", 4, 4)
    AddButton("MacroNewButton", "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -82, 4)
    AddButton("MacroExitButton", "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 4)

    function frame:ChangeTab(tab)
        self:SaveMacro()
        self.selectedTab = tab
        self.macroBase = tab == 1 and 0 or Constants.MacroConsts.MAX_ACCOUNT_MACROS
        self.macroMax = tab == 1 and Constants.MacroConsts.MAX_ACCOUNT_MACROS
            or Constants.MacroConsts.MAX_CHARACTER_MACROS
        self:Update()
        self:SelectMacro(1, true)
    end
    function frame:GetMacroDataIndex(index)
        return self.macroBase + index
    end
    function frame:GetSelectedIndex()
        return self.MacroSelector:GetSelectedIndex()
    end
    function frame:Update()
        self:UpdateButtons()
    end
    -- MacroFrameMixin:UpdateButtons shows the selected macro's details, or hides them.
    function frame:UpdateButtons()
        MacroEditButton:SetShown(self:GetSelectedIndex() ~= nil)
        local numMacros = select(self.selectedTab, GetNumMacros())
        MacroNewButton:SetEnabled(numMacros < self.macroMax and not InClickBindingMode())
        local editable = self:GetSelectedIndex() ~= nil and not MacroPopupFrame:IsShown() and not InClickBindingMode()
        MacroEditButton:SetEnabled(editable)
        MacroDeleteButton:SetEnabled(editable)
    end
    function frame:SelectMacro(index)
        local count = select(self.selectedTab, GetNumMacros())
        if not index or index > count then
            index = count > 0 and 1 or nil
        end
        self.MacroSelector:SetSelectedIndex(index)
        if index then
            local _, _, body = GetMacroInfo(self:GetMacroDataIndex(index))
            MacroFrameText:SetText(body)
        end
        self:UpdateButtons()
    end
    function frame:SaveMacro()
        local index = self:GetSelectedIndex()
        if self.textChanged and index then
            EditMacro(self:GetMacroDataIndex(index), nil, nil, MacroFrameText:GetText())
            self:SelectMacro(index)
            self.textChanged = nil
        end
    end
    frame:SetScript("OnShow", function(self)
        self:RegisterEvent("UPDATE_MACROS")
        self:ChangeTab(1)
    end)
    frame:SetScript("OnHide", function(self)
        MacroPopupFrame:Hide()
        self:UnregisterEvent("UPDATE_MACROS")
        self:SaveMacro()
    end)
    frame:SetScript("OnEvent", function(self, event)
        if event == "UPDATE_MACROS" then
            self:Update()
            self:SelectMacro(self.MacroSelector:GetSelectedIndex())
        end
    end)
end

local function LoadMacroUI()
    LoadMacroFrame()
    local popup = CreateFrame("Frame", "MacroPopupFrame", UIParent)
    popup:Hide()
    popup.iconFilter = "All"
    popup.BorderBox = CreateFrame("Frame", nil, popup)
    popup.BorderBox.IconTypeDropdown = CreateFrame("DropdownButton", nil, popup.BorderBox, "WowStyle1DropdownTemplate")
    local selectedArea = CreateFrame("Frame", nil, popup.BorderBox)
    popup.BorderBox.SelectedIconArea = selectedArea
    selectedArea.SelectedIconButton = CreateFrame("Button", nil, selectedArea)
    function selectedArea.SelectedIconButton:SetIconTexture(icon)
        self.icon = icon
    end
    function selectedArea.SelectedIconButton:GetIconTexture()
        return self.icon
    end

    -- ScrollBoxSelectorMixin: `scrolledTo` is the index scrolled to.
    local selector = CreateFrame("Frame", nil, popup)
    popup.IconSelector = selector
    selector.ScrollBox = CreateFrame("Frame", nil, selector)
    function selector.ScrollBox:ScrollToBegin()
        selector.scrolledTo = 1
    end
    function selector:SetSelectionsDataProvider(getSelectionByIndex, getNumSelections)
        self.getSelectionByIndex = getSelectionByIndex
        self.getNumSelections = getNumSelections
    end
    function selector:GetNumSelections()
        return self.getNumSelections and self.getNumSelections() or 0
    end
    function selector:GetSelection(index)
        return self.getSelectionByIndex(index)
    end
    function selector:SetSelectedIndex(index)
        self.selectedIndex = index
    end
    function selector:GetSelectedIndex()
        return self.selectedIndex
    end
    function selector:ScrollToSelectedIndex()
        self.scrolledTo = self.selectedIndex or 1
    end
    -- A click on the button showing `index`.
    function selector:OnSelection(index)
        selectedArea.SelectedIconButton:SetIconTexture(self:GetSelection(index))
        self:SetSelectedIndex(index)
    end

    -- IconSelectorPopupFrameTemplateMixin and MacroPopupFrameMixin.
    local function RequestedIcons()
        local icons = {}
        for _, iconType in ipairs(ICON_TYPES) do
            if popup.iconFilter == "All" or popup.iconFilter == iconType then
                for _, icon in ipairs(world.macroIcons[iconType]) do
                    table.insert(icons, icon)
                end
            end
        end
        return icons
    end
    function popup:GetNumIcons()
        return #RequestedIcons()
    end
    function popup:GetIconByIndex(index)
        return RequestedIcons()[index]
    end
    function popup:GetIndexOfIcon(icon)
        return tIndexOf(RequestedIcons(), icon)
    end
    function popup:ReevaluateSelectedIcon()
        selector:SetSelectedIndex(self:GetIndexOfIcon(selectedArea.SelectedIconButton:GetIconTexture()))
    end
    function popup:SetIconFilterInternal(filter)
        if self.iconFilter ~= filter then
            self.iconFilter = filter
            self:ReevaluateSelectedIcon()
        end
    end
    -- The player dropped a spell or an item showing `icon` on the picker.
    function popup:SetIconFromMouse(icon)
        selector:SetSelectedIndex(self:GetIndexOfIcon(icon))
        selector:ScrollToSelectedIndex()
        selectedArea.SelectedIconButton:SetIconTexture(icon)
    end
    function popup:Update()
        selector:SetSelectedIndex(self:GetIndexOfIcon(selectedArea.SelectedIconButton:GetIconTexture()))
        selector:SetSelectionsDataProvider(
            GenerateClosure(self.GetIconByIndex, self),
            GenerateClosure(self.GetNumIcons, self)
        )
        selector:ScrollToSelectedIndex()
    end
    -- MacroPopupFrameMixin enables and disables MacroFrame's buttons itself.
    popup:SetScript("OnShow", function(self)
        self:SetIconFilterInternal("All")
        self:Update()
        MacroEditButton:Disable()
        MacroDeleteButton:Disable()
        MacroNewButton:Disable()
    end)
    popup:SetScript("OnHide", function()
        MacroEditButton:Enable()
        MacroDeleteButton:Enable()
        MacroNewButton:SetEnabled(select(MacroFrame.selectedTab or 1, GetNumMacros()) < (MacroFrame.macroMax or 0))
    end)

    world.loadedAddOns.Blizzard_MacroUI = true
    world:Fire("ADDON_LOADED", "Blizzard_MacroUI")
end

-- The player edits a macro whose icon is `icon` (default: the first one).
function world:OpenMacroIcons(icon)
    if not MacroPopupFrame then
        LoadMacroUI()
    end
    MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(icon or self.macroIcons.Spell[1])
    MacroPopupFrame:Show()
end

function world:CloseMacroIcons()
    MacroPopupFrame:Hide()
end

function world:MacroIconSearchBox()
    for _, frame in ipairs(self.frames) do
        if frame.template == "SearchBoxTemplate" and frame.parent == MacroPopupFrame.BorderBox.IconTypeDropdown then
            return frame
        end
    end
end

-- The player types in the picker's search box.
function world:SearchMacroIcons(text)
    local box = assert(self:MacroIconSearchBox(), "no macro icon search box")
    box.text = text
    box:RunScript("OnTextChanged", true)
end

-- The icons the grid shows, the selected one in brackets: "132090 [135807]".
function world:MacroIcons()
    local selector = MacroPopupFrame.IconSelector
    local icons = {}
    for index = 1, selector:GetNumSelections() do
        local icon = tostring(selector:GetSelection(index))
        table.insert(icons, index == selector:GetSelectedIndex() and "[" .. icon .. "]" or icon)
    end
    return table.concat(icons, " ")
end

function world:ClickMacroIcon(index)
    MacroPopupFrame.IconSelector:OnSelection(index)
end

-- The player picks "All", "Spell" or "Item" in the icon type dropdown.
function world:ChooseMacroIconType(filter)
    MacroPopupFrame:SetIconFilterInternal(filter)
end

function world:SelectedMacroIcon()
    return MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
end

-- The player opens the macro window on its General tab (1) or its character tab (2).
function world:OpenMacros(tab)
    if not MacroFrame then
        LoadMacroUI()
    end
    MacroFrame:Show()
    if tab and tab ~= 1 then
        MacroFrame:ChangeTab(tab)
    end
end

-- The player clicks the macro at `index` in the open tab.
function world:SelectMacro(index)
    MacroFrame:SaveMacro()
    MacroFrame:SelectMacro(index)
end

-- The player types `text` as the selected macro's text.
function world:TypeMacroText(text)
    MacroFrameText.text = text
    MacroFrameText:RunScript("OnTextChanged", true)
end

-- The player clicks Save (MacroFrameSaveButton_OnClick).
function world:ClickMacroSave()
    MacroFrame:SaveMacro()
    MacroFrame:Update()
end

-- The open tab's macro names, the selected one in brackets: "A [B] B".
function world:MacroNames()
    local macros = MacroFrame.selectedTab == 1 and self.macros.account or self.macros.character
    local names = {}
    for index, macro in ipairs(macros) do
        table.insert(names, index == MacroFrame:GetSelectedIndex() and "[" .. macro.name .. "]" or macro.name)
    end
    return table.concat(names, " ")
end

function world:DuplicateMacroButton()
    return FindFrame(function(frame)
        return frame.template == "UIPanelButtonTemplate"
            and frame.parent == MacroFrame
            and frame.text == self.L["interface.macros.duplicate.button"]
    end)
end

-- A button's anchors, "POINT Relative RELATIVEPOINT x y" each, joined by ", ";
-- the Duplicate button is "Duplicate".
function world:MacroButtonAnchors(button)
    local anchors = {}
    for index = 1, button:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = button:GetPoint(index)
        local relativeName = relativeTo == self:DuplicateMacroButton() and "Duplicate" or relativeTo.name
        table.insert(anchors, table.concat({ point, relativeName, relativePoint, x, y }, " "))
    end
    return table.concat(anchors, ", ")
end

-- Clicks the Duplicate button: the client runs OnClick only while it's enabled.
function world:DuplicateMacro()
    local button = assert(self:DuplicateMacroButton(), "no duplicate macro button")
    if button:IsEnabled() then
        button:RunScript("OnClick", "LeftButton")
    end
end

-- Hovers the Duplicate button: its tooltip's text and added lines.
function world:DuplicateMacroTooltip()
    local button = self:DuplicateMacroButton()
    self.tooltip, self.tooltipLines = nil, {}
    if button:IsEnabled() or button.motionScriptsWhileDisabled then
        button:RunScript("OnEnter")
    end
    return self.tooltip, self.tooltipLines
end

return world
