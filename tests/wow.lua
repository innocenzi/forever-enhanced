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
}
do
    -- tests/run.lua's: loads a file into this client's environment.
    local loadFile = ...
    for _, name in ipairs(FILES) do
        loadFile("tests/client/" .. name .. ".lua", world, client)
    end
end

local Region = client.Region
local templates = client.templates
local RunSecurely = client.RunSecurely
local StripColors = client.StripColors
local FindFrame = client.FindFrame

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

-- Professions the player has learned, by GetProfessions slot (1-2 primary, then
-- First Aid, Fishing, Cooking...): { skillLine, rank, maxRank (its skill cap:
-- 300 by default), modifier, spell, crafting, spellName }. Empty slots are nil. spell: its first spellbook
-- item's spell, named spellName (in Forever, often a camp spell: Fishing's
-- is « Appât appâteur »), else like the profession; crafting: that spell opens
-- a crafting window, which casting it opens: world.openedProfession, its
-- skill line.
world.professions = {}
-- Spells the player knows (IsPlayerSpell), as a set: Poisons (2842) for one.
world.playerSpells = {}
-- The open profession window: the recipe IDs its list shows, and which of
-- every recipe the player has learned.
world.tradeSkillList = {}
world.learnedRecipes = {}
-- Names of profession recipe spells (game text, the same in every locale here).
world.recipeNames = {}

local PROFESSION_SLOTS = 7
local PROFESSION_NAMES = {
    enUS = {
        [40] = "Poisons",
        [129] = "First Aid",
        [164] = "Blacksmithing",
        [165] = "Leatherworking",
        [171] = "Alchemy",
        [182] = "Herbalism",
        [185] = "Cooking",
        [186] = "Mining",
        [197] = "Tailoring",
        [202] = "Engineering",
        [333] = "Enchanting",
        [356] = "Fishing",
        [393] = "Skinning",
    },
    frFR = {
        [40] = "Poisons",
        [129] = "Secourisme",
        [164] = "Forge",
        [165] = "Travail du cuir",
        [171] = "Alchimie",
        [182] = "Herboristerie",
        [185] = "Cuisine",
        [186] = "Minage",
        [197] = "Couture",
        [202] = "Ingénierie",
        [333] = "Enchantement",
        [356] = "Pêche",
        [393] = "Dépeçage",
    },
}

function IsPlayerSpell(spellID)
    return world.playerSpells[spellID] == true
end

-- One index per slot, nil for empty ones, like the client.
function GetProfessions()
    local indices = {}
    for slot = 1, PROFESSION_SLOTS do
        indices[slot] = world.professions[slot] and slot or nil
    end
    return unpack(indices, 1, PROFESSION_SLOTS)
end

-- The professions' spellbook items come after the tabs' (C_SpellBook): those
-- of the profession of slot n from PROFESSION_SPELL_OFFSET +
-- (n - 1) * PROFESSION_SPELL_STRIDE + 1 on.
local PROFESSION_SPELL_OFFSET = 1000
local PROFESSION_SPELL_STRIDE = 10

-- name, texture, rank, maxRank, numSpells, spellOffset, skillLine, rankModifier, ...
-- (profession.modifier: skill bonuses, racial ones; profession.spells: its
-- spells after its own, profession.spell).
function GetProfessionInfo(index)
    local profession = assert(world.professions[index], "no profession at " .. tostring(index))
    local name = PROFESSION_NAMES[TEST_LOCALE][profession.skillLine]
    local spellOffset = PROFESSION_SPELL_OFFSET + (index - 1) * PROFESSION_SPELL_STRIDE
    local numSpells = 1 + #(profession.spells or {})
    return name,
        136240,
        profession.rank or 1,
        profession.maxRank or 300,
        numSpells,
        spellOffset,
        profession.skillLine,
        profession.modifier or 0
end

-- The profession whose spell is `spellID`, or nil.
local function ProfessionOfSpell(spellID)
    for _, profession in pairs(world.professions) do
        if profession.spell == spellID then
            return profession
        end
    end
end

C_TradeSkillUI = {
    CanTradeSkillShowCraftingUI = function(spellID)
        local profession = ProfessionOfSpell(spellID)
        return profession ~= nil and profession.crafting == true
    end,
    GetTradeSkillDisplayName = function(skillLineID)
        return (assert(PROFESSION_NAMES[TEST_LOCALE][skillLineID], "no profession " .. tostring(skillLineID)))
    end,
    GetFilteredRecipeIDs = function()
        return world.tradeSkillList
    end,
    GetRecipeInfo = function(recipeID)
        return { recipeID = recipeID, learned = world.learnedRecipes[recipeID] == true }
    end,
    -- The profession of every recipe: world.professionSkill.
    GetProfessionInfoByRecipeID = function()
        return {
            skillLevel = world.professionSkill.level,
            skillModifier = world.professionSkill.modifier,
            maxSkillLevel = 300,
        }
    end,
    -- The reagent slots of a recipe: world.recipeSchematics[recipeID] ({ world:Reagent(...), ... }),
    -- its name world.recipeNames[recipeID].
    GetRecipeSchematic = function(recipeID)
        return {
            recipeID = recipeID,
            name = world.recipeNames[recipeID],
            reagentSlotSchematics = world.recipeSchematics[recipeID] or {},
        }
    end,
    -- Tracking, per character: world.trackedRecipes[isRecraft][recipeID]. A change
    -- fires TRACKED_RECIPE_UPDATE at once (recipeID, tracked), even when nothing changed.
    IsRecipeTracked = function(recipeID, isRecraft)
        return world.trackedRecipes[isRecraft == true][recipeID] == true
    end,
    SetRecipeTracked = function(recipeID, tracked, isRecraft)
        world.trackedRecipes[isRecraft == true][recipeID] = tracked and true or nil
        world:Fire("TRACKED_RECIPE_UPDATE", recipeID, tracked)
    end,
    GetRecipesTracked = function(isRecraft)
        local recipeIDs = {}
        for recipeID in pairs(world.trackedRecipes[isRecraft == true]) do
            table.insert(recipeIDs, recipeID)
        end
        table.sort(recipeIDs)
        return recipeIDs
    end,
}

world.trackedRecipes = { [false] = {}, [true] = {} }

-- Blizzard_FrameXMLUtil's ProfessionsUtil: the parts the recipe tracker uses.
-- Variable quantities aren't modelled.
ProfessionsUtil = {
    GetRecipeSchematic = function(recipeID, isRecraft)
        local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, isRecraft)
        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            function slot:GetQuantityRequired()
                return self.quantityRequired
            end
            function slot:IsVariableQuantityReagent()
                return false
            end
        end
        return schematic
    end,
    IsReagentSlotRequired = function(slot)
        return slot.required
    end,
    IsReagentSlotBasicRequired = function(slot)
        return slot.reagentType == Enum.CraftingReagentType.Basic and slot.required
    end,
    -- The bags' count (ItemUtil.GetCraftingReagentCount).
    AccumulateReagentsInPossession = function(reagents)
        local count = 0
        for _, reagent in ipairs(reagents) do
            count = count + C_Item.GetItemCount(reagent.itemID)
        end
        return count
    end,
}

-- The world's mouse focus (GetMouseFoci): world.mouseFoci.
world.mouseFoci = {}
function GetMouseFoci()
    return world.mouseFoci
end

world.recipeSchematics = {}

-- The skill of the profession window's profession, and its bonuses (racial).
world.professionSkill = { level = 1, modifier = 0 }

-- The profession window lists `recipeIDs` (learned per world.learnedRecipes).
function world:ShowTradeSkillList(recipeIDs)
    self.tradeSkillList = recipeIDs
    self:Fire("TRADE_SKILL_LIST_UPDATE")
end

function world:SetShift(down)
    self.shift = down
    self:Fire("MODIFIER_STATE_CHANGED", "LSHIFT", down and 1 or 0)
end

-- Professions: the player opens the professions window for the first time,
-- which loads Blizzard_ProfessionsTemplates and its reagent slot mixin.
function world:LoadProfessions()
    ProfessionsReagentSlotMixin = {
        -- The real Update fills the slot unless items are loading: the name
        -- ("0/1 Linen") is rewritten every time.
        Update = function(slot)
            if not slot.loading then
                local schematic = slot.reagentSlotSchematic
                slot.Name:SetText(("0/%d %s"):format(schematic.quantityRequired, schematic.reagents[1].itemID))
            end
        end,
        IsLoading = function(slot)
            return slot.loading == true
        end,
        GetReagentSlotSchematic = function(slot)
            return slot.reagentSlotSchematic
        end,
    }
    -- Recipe ranks aren't modelled: a recipe is its only rank.
    Professions = {
        GetHighestLearnedRecipe = function(recipeInfo)
            return recipeInfo.learned and recipeInfo or nil
        end,
    }
    self.loadedAddOns.Blizzard_ProfessionsTemplates = true
    self:Fire("ADDON_LOADED", "Blizzard_ProfessionsTemplates")
end

-- The profession window (Blizzard_Professions, load-on-demand, after the
-- templates): its crafting page's schematic form, showing the recipe icon,
-- name (OutputText) and favorite star, and its craft count box, which shows
-- world.craftCount (0, disabled, while the bags lack reagents).
world.craftCount = 0
function world:LoadProfessionsWindow()
    if not Professions then
        self:LoadProfessions()
    end
    ProfessionsFrame = CreateFrame("Frame")
    local page = CreateFrame("Frame", nil, ProfessionsFrame)
    local form = CreateFrame("Frame", nil, page)
    form.OutputIcon = CreateFrame("Button", nil, form)
    form.OutputText = form:CreateFontString()
    form.FavoriteButton = CreateFrame("CheckButton", nil, form)
    form.FavoriteButton:Hide()
    form.TrackRecipeCheckbox = CreateFrame("CheckButton", nil, form)
    page.RecipeList = CreateFrame("Frame", nil, page)
    function form:GetRecipeInfo()
        return self.currentRecipeInfo
    end
    page.SchematicForm = form
    page.CreateMultipleInputBox = {
        GetValue = function()
            return world.craftCount
        end,
    }
    ProfessionsFrame.CraftingPage = page
    self.loadedAddOns.Blizzard_Professions = true
    self:Fire("ADDON_LOADED", "Blizzard_Professions")
end

-- The player selects a recipe ({ recipeID, name, learned }) in the profession
-- window, opening it first. Like the form's Init, the star shows for learned
-- recipes, beside the name, or in the form's corner when `minimized`; then the
-- list's selection event fires, and a frame passes.
function world:SelectRecipe(recipeInfo, minimized)
    if not ProfessionsFrame then
        self:LoadProfessionsWindow()
    end
    local form = ProfessionsFrame.CraftingPage.SchematicForm
    form.currentRecipeInfo = recipeInfo
    local favorite = form.FavoriteButton
    favorite:SetShown(recipeInfo.learned == true)
    favorite:ClearAllPoints()
    if minimized then
        favorite:SetPoint("TOPRIGHT", -10, -10)
    else
        favorite:SetPoint("LEFT", form.OutputText, "RIGHT", 4, 1)
    end
    EventRegistry:TriggerEvent("ProfessionsRecipeListMixin.Event.OnRecipeSelected", recipeInfo)
    self:NextFrame()
end

-- Shift Left Click on a recipe's row in the profession window's list (opening
-- it first), like ProfessionsRecipeListMixin's: toggles the recipe's tracking,
-- with the mouse over the row. Returns the row.
function world:ShiftClickRecipe(recipeInfo)
    if not ProfessionsFrame then
        self:LoadProfessionsWindow()
    end
    ProfessionsFrame:Show()
    local row = CreateFrame("Button", nil, ProfessionsFrame.CraftingPage.RecipeList)
    local node = {
        GetData = function()
            return { recipeInfo = recipeInfo }
        end,
    }
    row.GetElementData = function()
        return node
    end
    self.mouseFoci = { row }
    self.hardware = self.hardware + 1
    local tracked = C_TradeSkillUI.IsRecipeTracked(recipeInfo.recipeID, false)
    C_TradeSkillUI.SetRecipeTracked(recipeInfo.recipeID, not tracked, false)
    self.hardware = self.hardware - 1
    return row
end

-- Clicks the form's "Track recipe" checkbox for the selected recipe (select
-- one first), like its OnClick.
function world:ClickTrackCheckbox()
    local form = ProfessionsFrame.CraftingPage.SchematicForm
    local checkbox = form.TrackRecipeCheckbox
    self.mouseFoci = { checkbox }
    self.hardware = self.hardware + 1
    checkbox:SetChecked(not checkbox:GetChecked())
    C_TradeSkillUI.SetRecipeTracked(form:GetRecipeInfo().recipeID, checkbox:GetChecked(), false)
    self.hardware = self.hardware - 1
end

-- The number of crafts picker, if shown.
function world:CountPicker()
    local picker = _G.ForeverEnhancedCraftCountPicker
    return picker and picker:IsVisible() and picker or nil
end

-- Types `text` over the picker's count, focused (what the edit box would show).
function world:TypeInCountPicker(text)
    local picker = assert(self:CountPicker(), "picker shown")
    assert(self.focus == picker.Count, "count focused")
    picker.Count:SetText(text)
    picker.Count:RunScript("OnTextChanged", true)
end

-- Clicks one of the picker's buttons: "OkayButton", "CancelButton", "LeftButton", "RightButton".
function world:ClickCountPicker(key)
    local picker = assert(self:CountPicker(), "picker shown")
    local button = picker[key]
    assert(button:IsEnabled(), key .. " enabled")
    self.hardware = self.hardware + 1
    button:RunScript("OnClick", "LeftButton")
    self.hardware = self.hardware - 1
end

-- The player crafts recipeID once: the cast succeeds (a recipe's ID is its
-- spell's), then the bags change.
function world:Craft(recipeID)
    self:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. recipeID, recipeID)
    self:Fire("BAG_UPDATE_DELAYED")
    self:NextFrame()
end

-- The player points at the skill-up arrow of a recipe in the profession
-- window's list (recipeInfo: { recipeID, relativeDifficulty }): the lines of
-- GameTooltip. Like ProfessionsRecipeListRecipeMixin, the arrow (row.SkillUps)
-- owns the tooltip, which gets Blizzard's line through GameTooltip_AddNormalLine.
function world:HoverSkillUpArrow(recipeInfo)
    if not Professions then
        self:LoadProfessions()
    end
    local row = CreateFrame("Button")
    row.SkillUps = CreateFrame("Button", nil, row)
    local node = {
        GetData = function()
            return { recipeInfo = recipeInfo }
        end,
    }
    row.GetElementData = function()
        return node
    end
    GameTooltip.owner = row.SkillUps
    self.tooltipLines = {}
    GameTooltip_AddNormalLine(GameTooltip, "High chance of gaining skill")
    GameTooltip.owner = nil
    return self.tooltipLines
end

-- A basic reagent: { reagents = { { itemID } }, quantityRequired, reagentType }.
function world:Reagent(itemID, quantityRequired)
    return {
        reagents = { { itemID = itemID } },
        quantityRequired = quantityRequired,
        reagentType = Enum.CraftingReagentType.Basic,
        required = true,
    }
end

-- A recipe shows a reagent slot: a pooled slot (reused when given), filled the
-- client's way. The mixin is copied into the slot when it is created.
function world:ShowReagentSlot(schematic, slot, loading)
    if not slot then
        slot = Mixin(CreateFrame("Frame"), ProfessionsReagentSlotMixin)
        slot.Name = slot:CreateFontString()
        slot.Button = CreateFrame("ItemButton", nil, slot)
    end
    slot.reagentSlotSchematic = schematic
    slot.loading = loading
    slot:Update()
    return slot
end

-- The bank mark a reagent slot shows: "none", "icon", "count <n>" or
-- "line <text>" (the line under the name, without its color codes).
function world:ReagentMark(slot)
    local name = slot.Name:GetText()
    local line = name:match("\n(.*)$")
    if line then
        return "line " .. StripColors(line)
    end
    for _, frame in ipairs(self.frames) do
        if frame.parent == slot.Button and frame.shown then
            for _, texture in ipairs(self.textures) do
                if texture.owner == frame and texture.shown then
                    return "icon"
                end
            end
            for _, fontString in ipairs(self.fontStrings) do
                if fontString.owner == frame and fontString.shown then
                    return "count " .. fontString.text
                end
            end
        end
    end
    return "none"
end

-- Windows ------------------------------------------------------------------------------

-- Holds or releases "shift", "ctrl" or "alt".
function world:SetModifier(key, down)
    self[key] = down
end

-- Secure frames, action bars and casting ---------------------------------------------------
-- Frames made from secure templates are protected: in combat, insecure code
-- can't show, hide or set attributes on them, nor change bindings or state
-- drivers (the client blocks the action). Restricted snippets (secure
-- handlers) can, and run in a small environment through frame handles.
--
-- The action bar is world.actionBar: { page (1-6), bonus (0, or the stance's
-- bonus bar, 1 for Stealth), vehicle }. Blizzard's main bar buttons
-- (ActionButton1-12) show slot (page - 1) * 12 + i, or the bonus bar's on page
-- 1; MultiBarBottomLeft shows slots 61-72. world.actions[slot] is the spell ID
-- in a slot. world.bindings maps keys to binding commands; override bindings
-- (world.overrides) take precedence, priority ones first.
--
-- Spells (world.spells, by ID, ranks pointing to their `base`) are cast by name
-- (the client casts the highest rank). A cast fails with UI_ERROR_MESSAGE when
-- the spell isn't usable (world.unusableSpells, world.noPowerSpells, by base
-- ID; world.noPowerRanks, by rank) or during the global cooldown
-- (GLOBAL_COOLDOWN seconds after a cast); spells marked `offGlobalCooldown`
-- neither wait for it nor start it.
-- Like the client, a refused cast reports its error at once. world.casts lists
-- the names cast; world.uiErrors the errors UIErrorsFrame showed.

local GLOBAL_COOLDOWN = 1.5
local NUM_ACTION_BUTTONS = 12

world.restricted = 0
world.actionBar = { page = 1, bonus = 0, vehicle = false }
-- Slot -> spell ID, or item ID for the slots in world.actionItems (like the
-- client, an item stays in its slot when the bags run out of it).
world.actions = {}
world.actionItems = {}
world.bindings = {}
world.overrides = {}
world.stateDrivers = {}
world.casts = {}
world.uiErrors = {}
world.gcdUntil = -math.huge
world.lockActionBars = true
world.unusableSpells = { [8676] = true, [703] = true }
world.noPowerSpells = {}
world.noPowerRanks = {}
world.highestRanks = {} -- spell (base) -> the highest rank known, when not the base
world.cooldowns = {} -- spell (base) -> when its own cooldown ends
world.itemCooldowns = {} -- item ID -> when its cooldown ends

local SPELL_NAMES = {
    enUS = {
        [53] = "Backstab",
        [8676] = "Ambush",
        [1752] = "Sinister Strike",
        [703] = "Garrote",
        [1766] = "Kick",
        [5277] = "Evasion",
        [674] = "Dual Wield",
        [1943] = "Rupture",
        [16511] = "Hemorrhage",
        [1316709] = "Death Mark",
        [14278] = "Ghostly Strike",
        [1329283] = "Shank",
        [2098] = "Eviscerate",
        [772] = "Rend",
        [589] = "Shadow Word: Pain",
        [172] = "Corruption",
        [7620] = "Fishing",
        [3561] = "Teleport: Stormwind",
        [3562] = "Teleport: Ironforge",
        [10059] = "Portal: Stormwind",
        [2580] = "Find Minerals",
        [2383] = "Find Herbs",
    },
    frFR = {
        [53] = "Attaque sournoise",
        [8676] = "Embuscade",
        [1752] = "Attaque pernicieuse",
        [703] = "Garrot",
        [1766] = "Coup de pied",
        [5277] = "Évasion",
        [674] = "Ambidextrie",
        [1943] = "Rupture",
        [16511] = "Hémorragie",
        [1316709] = "Marque de mort",
        [14278] = "Frappe fantomatique",
        [1329283] = "Surin",
        [2098] = "Éviscération",
        [772] = "Pourfendre",
        [589] = "Mot de l’ombre : Douleur",
        [172] = "Corruption",
        [7620] = "Pêche",
        [3561] = "Téléportation : Hurlevent",
        [3562] = "Téléportation : Forgefer",
        [10059] = "Portail : Hurlevent",
        [2580] = "Découverte de gisements",
        [2383] = "Découverte d’herbes",
    },
}
world.spells = {
    -- Channeled, with a fishing pole in the main hand.
    [7620] = { icon = 136245, channel = true, pole = true },
    [18248] = { base = 7620 },
    [53] = { icon = 132090 },
    [2589] = { base = 53 },
    [8676] = { icon = 132282 },
    [1752] = { icon = 136189 },
    [703] = { icon = 132297 },
    [1766] = { icon = 132219 },
    [5277] = { icon = 136205, offGlobalCooldown = true },
    [674] = { icon = 132147 },
    [8632] = { base = 703 },
    [1943] = { icon = 132302 },
    [8639] = { base = 1943 },
    [11275] = { base = 1943 },
    [16511] = { icon = 136168 },
    [1316709] = { icon = 132094 },
    [1325758] = { base = 1316709 },
    [14278] = { icon = 136136 },
    [1329283] = { icon = 135428 },
    [2098] = { icon = 132292 },
    [772] = { icon = 132155 },
    [6546] = { base = 772 },
    [589] = { icon = 136207 },
    [172] = { icon = 136118 },
    -- A mage's teleports and portals (the Teleport and Portal flyouts).
    [3561] = { icon = 135763 },
    [3562] = { icon = 135757 },
    [10059] = { icon = 135748 },
    -- Mining's.
    [2580] = { icon = 136025 },
    -- Herbalism's.
    [2383] = { icon = 133939 },
}

-- Finishing moves' descriptions (the only ones read), as Forever writes them
-- (measured in game; where French no-break spaces go is a guess), by spell rank.
-- Death Mark's are its data's with no attack power nor critical strike chance,
-- Eviscerate's made up (unmeasured in game).
local SPELL_DESCRIPTIONS = {
    enUS = {
        [8639] = "Finishing move that causes damage over time, increased by your Attack Power.  Lasts longer per combo point:\n   1 point  : 44 damage over 8 secs\n   2 points: 63 damage over 10 secs\n   3 points: 87 damage over 12 secs\n   4 points: 114 damage over 14 secs\n   5 points: 144 damage over 16 secs",
        [11275] = "Finishing move that causes damage over time, increased by your Attack Power.  Lasts longer per combo point:\n   1 point  : 512 damage over 8 secs\n   2 points: 640 damage over 10 secs\n   3 points: 768 damage over 12 secs\n   4 points: 896 damage over 14 secs\n   5 points: 1,032 damage over 16 secs",
        [1316709] = "Finishing move that marks the target, storing a portion of the damage dealt by your attacks per Combo Point. Garrote and Rupture damage is stored at twice the rate. After 6 sec, the stored damage is dealt, up to a maximum increased by Attack Power and Critical Strike chance:\n   1 point  : 12% stored, 165 damage cap\n   2 points: 24% stored, 267 damage cap\n   3 points: 36% stored, 369 damage cap\n   4 points: 48% stored, 471 damage cap\n   5 points: 60% stored, 573 damage cap",
        [1325758] = "Finishing move that marks the target, storing a portion of the damage dealt by your attacks per Combo Point. Garrote and Rupture damage is stored at twice the rate. After 6 sec, the stored damage is dealt, up to a maximum increased by Attack Power and Critical Strike chance:\n   1 point  : 12% stored, 401 damage cap\n   2 points: 24% stored, 646 damage cap\n   3 points: 36% stored, 891 damage cap\n   4 points: 48% stored, 1,136 damage cap\n   5 points: 60% stored, 1,381 damage cap",
        [2098] = "Finishing move that causes damage per combo point, increased by Attack Power:\n   1 point  : 6-10 damage\n   2 points: 11-15 damage\n   3 points: 16-20 damage\n   4 points: 21-25 damage\n   5 points: 26-30 damage",
    },
    frFR = {
        [8639] = "Coup de grâce qui inflige des dégâts sur la durée. Les dégâts augmentent avec votre puissance d’attaque et l’effet dure plus longtemps selon le nombre de points de combo :\r\n 1 point\194\160: 44\194\160points de dégâts en 8\194\160s\r\n 2 points\194\160: 63\194\160points de dégâts en 10\194\160s\r\n 3 points\194\160: 87\194\160points de dégâts en 12\194\160s\r\n 4 points\194\160: 114\194\160points de dégâts en 14\194\160s\r\n 5 points\194\160: 144\194\160points de dégâts en 16\194\160s",
        [11275] = "Coup de grâce qui inflige des dégâts sur la durée. Les dégâts augmentent avec votre puissance d’attaque et l’effet dure plus longtemps selon le nombre de points de combo :\r\n 1 point : 512 points de dégâts en 8 s\r\n 2 points : 640 points de dégâts en 10 s\r\n 3 points : 768 points de dégâts en 12 s\r\n 4 points : 896 points de dégâts en 14 s\r\n 5 points : 1\194\160032 points de dégâts en 16 s",
        [1316709] = "Un coup de grâce qui marque la cible et accumule une partie des dégâts infligés par vos attaques par point de combo. Les dégâts de Garrot et de Rupture sont accumulés deux fois plus vite. Au bout de 6\194\160s, ces dégâts accumulés sont infligés, jusqu’à une valeur maximale augmentée par la puissance d’attaque et les chances de coup critique\194\160:\n   1\194\160point\194\160: 12\194\160% des dégâts accumulés, limite de dégâts de 165.\n   2\194\160points\194\160: 24\194\160% des dégâts accumulés, limite de dégâts de 267\n   3\194\160points\194\160: 36\194\160% des dégâts accumulés, limite de dégâts de 369.\n   4\194\160points\194\160: 48\194\160% des dégâts accumulés, limite de dégâts de 471.\n   5\194\160points\194\160: 60\194\160% des dégâts accumulés, limite de dégâts de 573 .",
        [1325758] = "Un coup de grâce qui marque la cible et accumule une partie des dégâts infligés par vos attaques par point de combo. Les dégâts de Garrot et de Rupture sont accumulés deux fois plus vite. Au bout de 6\194\160s, ces dégâts accumulés sont infligés, jusqu’à une valeur maximale augmentée par la puissance d’attaque et les chances de coup critique\194\160:\n   1\194\160point\194\160: 12\194\160% des dégâts accumulés, limite de dégâts de 401.\n   2\194\160points\194\160: 24\194\160% des dégâts accumulés, limite de dégâts de 646\n   3\194\160points\194\160: 36\194\160% des dégâts accumulés, limite de dégâts de 891.\n   4\194\160points\194\160: 48\194\160% des dégâts accumulés, limite de dégâts de 1\194\160136.\n   5\194\160points\194\160: 60\194\160% des dégâts accumulés, limite de dégâts de 1\194\160381 .",
        [2098] = "Coup de grâce qui inflige des dégâts en fonction du nombre de points de combo. Les dégâts sont augmentés par la puissance d’attaque\194\160:\n 1\194\160point\194\160: 6-10\194\160points de dégâts\n 2\194\160points\194\160: 11-15\194\160points de dégâts\n 3\194\160points\194\160: 16-20\194\160points de dégâts\n 4\194\160points\194\160: 21-25\194\160points de dégâts\n 5\194\160points\194\160: 26-30\194\160points de dégâts",
    },
}

-- The spellbook's tabs (skill lines), in order: { name, icon, hidden, spells }
-- with spells { spellID, passive }, or flyouts { flyoutID } (world.flyouts).
world.spellBook = {
    { name = "General", icon = 136243, spells = { { spellID = 674, passive = true }, { spellID = 1766 } } },
    {
        name = "Combat",
        icon = 132090,
        spells = { { spellID = 53 }, { spellID = 8676 }, { spellID = 1752 }, { spellID = 703 }, { spellID = 5277 } },
    },
    { name = "Hidden", icon = 134400, hidden = true, spells = { { spellID = 1752 } } },
}

-- Like the client, a name means the highest rank known.
local function SpellByName(name)
    for spellID, spell in pairs(world.spells) do
        if not spell.base and SPELL_NAMES[TEST_LOCALE][spellID] == name then
            return world.highestRanks[spellID] or spellID
        end
    end
end

-- `identifier`: a spell ID or name.
local function SpellRank(identifier)
    return type(identifier) == "string" and SpellByName(identifier) or identifier
end

local function BaseSpell(identifier)
    local spellID = SpellRank(identifier)
    local spell = world.spells[spellID]
    return spell and (spell.base or spellID)
end

local function AssertAllowed(action)
    assert(
        not (world.inCombat and world.restricted == 0),
        "ADDON_ACTION_BLOCKED: " .. action .. " is protected in combat"
    )
end

local function CheckSecure(frame, action)
    if frame.secure then
        AssertAllowed(action)
    end
end

local RegionShow, RegionHide = Region.Show, Region.Hide

function Region:Show()
    CheckSecure(self, "Show")
    RegionShow(self)
end

function Region:Hide()
    CheckSecure(self, "Hide")
    RegionHide(self)
end

function Region:SetAttribute(name, value)
    CheckSecure(self, "SetAttribute")
    self.attributes = self.attributes or {}
    self.attributes[name] = value
    self:RunScript("OnAttributeChanged", name, value)
end

-- Runs a restricted snippet: `signature` names its arguments ("self,stateid,newstate",
-- or "self,..."), `self` being the frame's handle.
local RunSnippet

local function Handle(frame)
    local handle = {}
    function handle:GetName()
        return frame:GetName()
    end
    function handle:GetAttribute(name)
        return frame:GetAttribute(name)
    end
    function handle:SetAttribute(name, value)
        frame:SetAttribute(name, value)
    end
    function handle:Show()
        frame:Show()
    end
    function handle:Hide()
        frame:Hide()
    end
    function handle:ClearBindings()
        ClearOverrideBindings(frame)
    end
    function handle:SetBindingClick(priority, key, name, button)
        SetOverrideBindingClick(frame, priority, key, name, button)
    end
    function handle:RunAttribute(name, ...)
        return RunSnippet(frame, "self,...", assert(frame:GetAttribute(name), "no snippet " .. name), ...)
    end
    return handle
end

function RunSnippet(frame, signature, body, ...)
    local env = {
        tonumber = tonumber,
        tostring = tostring,
        select = select,
        format = string.format,
        math = math,
        string = string,
    }
    local source
    if signature:find("%.%.%.") then
        source = "local self = ...\nreturn (function(...)\n" .. body .. "\nend)(select(2, ...))"
    else
        source = "local " .. signature .. " = ...\n" .. body
    end
    local chunk = assert(load(source, "snippet", "t", env))
    world.restricted = world.restricted + 1
    local results = table.pack(pcall(chunk, Handle(frame), ...))
    world.restricted = world.restricted - 1
    assert(results[1], results[2])
    return table.unpack(results, 2, results.n)
end

-- SecureButton_GetModifiedAttribute, without modifiers: "<name>1" for the left
-- button, "<name>-<button>" for others, then the bare name.
world.itemUses = {}

local function ButtonAttribute(frame, name, button)
    local suffix = button == "LeftButton" and "1" or "-" .. button
    local value = frame:GetAttribute(name .. suffix)
    if value == nil then
        value = frame:GetAttribute(name)
    end
    return value
end

local function PerformAction(frame, actionType, button)
    if actionType == "spell" then
        -- Like SECURE_ACTIONS.spell: a number is a spell ID.
        local spell = ButtonAttribute(frame, "spell", button)
        if tonumber(spell) then
            CastSpellByID(tonumber(spell))
        else
            CastSpellByName(spell)
        end
    elseif actionType == "click" then
        -- Like SECURE_ACTIONS.click: the delegate clicked from Blizzard's code.
        local delegate = ButtonAttribute(frame, "clickbutton", button)
        if delegate then
            RunSecurely(function()
                delegate:Click(button)
            end)
        end
    elseif actionType == "item" then
        -- Like SECURE_ACTIONS.item: "bag slot" used (world.itemUses).
        table.insert(world.itemUses, ButtonAttribute(frame, "item", button))
    elseif actionType ~= nil then
        error("unmodelled action type " .. tostring(actionType))
    end
end

-- SecureActionButton_OnClick, for clicks that aren't Blizzard's own action
-- buttons': a hardware mouse click (not `isKeyPress`, `isSecureAction`) acts
-- on its release, whatever the attribute or CVar. A key press (a click
-- binding) or Button:Click() (no extra arguments) acts on key down with
-- useOnKeyDown (the attribute, else the ActionButtonUseKeyDown CVar, on) or
-- pressAndHoldAction, where `downbutton` remaps the down and `typerelease`
-- acts on the release; on the release with useOnKeyDown false.
local function SecureActionButtonOnClick(frame, button, down, isKeyPress, isSecureAction)
    local pressAndHold = frame:GetAttribute("pressAndHoldAction")
    local useOnKeyDown = frame:GetAttribute("useOnKeyDown")
    if useOnKeyDown == nil then
        useOnKeyDown = GetCVarBool("ActionButtonUseKeyDown")
    end
    local isSecureMousePress = not isKeyPress and isSecureAction
    useOnKeyDown = not isSecureMousePress and (useOnKeyDown or pressAndHold)
    if down and useOnKeyDown then
        local remapped = ButtonAttribute(frame, "downbutton", button) or button
        PerformAction(frame, ButtonAttribute(frame, "type", remapped), remapped)
    elseif not down and not useOnKeyDown then
        PerformAction(frame, ButtonAttribute(frame, "type", button), button)
    elseif not down and pressAndHold then
        PerformAction(frame, ButtonAttribute(frame, "typerelease", button), button)
    end
end

templates.SecureActionButtonTemplate = function(frame)
    frame.secure = true
    frame.protected = true
    frame.scripts.OnClick = SecureActionButtonOnClick
end

templates.SecureHandlerStateTemplate = function(frame)
    frame.secure = true
    frame.protected = true
    function frame:Execute(body)
        RunSnippet(self, "self", body)
    end
    frame.scripts.OnAttributeChanged = function(self, name, value)
        local stateID = name:match("^state%-(.+)$")
        local body = stateID and self:GetAttribute("_onstate-" .. stateID)
        if body then
            RunSnippet(self, "self,stateid,newstate", body, stateID, value)
        end
    end
end

-- ActionButtonSpellAlertMixin: `ProcStartAnim.playing` tells whether the glow played.
templates.ActionButtonSpellAlertTemplate = function(frame)
    frame.ProcStartAnim = {
        Play = function(self)
            self.playing = true
        end,
        Stop = function(self)
            self.playing = false
        end,
    }
end

-- Macro conditions -----------------------------------------------------------------

local function ConditionHolds(condition)
    local name, argument = condition:match("^%s*(%a+):?(%d*)%s*$")
    argument = tonumber(argument)
    local bar = world.actionBar
    if name == "vehicleui" then
        return bar.vehicle
    elseif name == "possessbar" or name == "overridebar" or name == "shapeshift" then
        return false
    elseif name == "bonusbar" then
        return argument and bar.bonus == argument or (not argument and bar.bonus > 0)
    elseif name == "actionbar" then
        return bar.page == argument
    end
    error("unmodelled macro condition " .. condition)
end

function SecureCmdOptionParse(text)
    for clause in text:gmatch("[^;]+") do
        local groups, value = clause:match("^%s*(%[.*%])%s*(.-)%s*$")
        if not groups then
            return (clause:match("^%s*(.-)%s*$"))
        end
        for group in groups:gmatch("%[(.-)%]") do
            local holds = true
            for condition in group:gmatch("[^,]+") do
                holds = holds and ConditionHolds(condition)
            end
            if holds then
                return value
            end
        end
    end
    return nil
end

-- State drivers: like the client, registering one sets its state at once,
-- and numeric states arrive as numbers ("nil" as nil).
local function SetDriverState(frame, state, driver)
    local value = SecureCmdOptionParse(driver)
    if value == "nil" then
        value = nil
    else
        value = tonumber(value) or value
    end
    if frame:GetAttribute("state-" .. state) ~= value then
        world.restricted = world.restricted + 1
        frame:SetAttribute("state-" .. state, value)
        world.restricted = world.restricted - 1
    end
end

function RegisterStateDriver(frame, state, driver)
    AssertAllowed("RegisterStateDriver")
    world.stateDrivers[frame] = world.stateDrivers[frame] or {}
    world.stateDrivers[frame][state] = driver
    SetDriverState(frame, state, driver)
end

function UnregisterStateDriver(frame, state)
    AssertAllowed("UnregisterStateDriver")
    if world.stateDrivers[frame] then
        world.stateDrivers[frame][state] = nil
    end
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

-- Spells and action slots ------------------------------------------------------------

C_Spell = {
    GetSpellDescription = function(spellID)
        return SPELL_DESCRIPTIONS[TEST_LOCALE][spellID] or ""
    end,
    GetSpellName = function(spellID)
        local base = BaseSpell(spellID)
        if base then
            return SPELL_NAMES[TEST_LOCALE][base]
        end
        local profession = ProfessionOfSpell(spellID)
        if profession then
            return profession.spellName or PROFESSION_NAMES[TEST_LOCALE][profession.skillLine]
        end
        -- Profession recipes, which the player never casts from the action bars;
        -- then the encyclopedia's spells.
        return world.recipeNames[spellID] or world.spellNames[spellID]
    end,
    GetSpellTexture = function(spellID)
        local base = BaseSpell(spellID)
        if base then
            return world.spells[base].icon
        end
        return world.spellIcons[spellID]
    end,
    -- "Rank 2", empty for a spell without one (of the encyclopedia's spells).
    GetSpellSubtext = function(spellID)
        if not C_Spell.GetSpellName(spellID) then
            return nil
        end
        return world.spellSubtexts[spellID] or ""
    end,
    -- Whether the spell's data has loaded (world.unloadedSpells: not yet).
    IsSpellDataCached = function(spellID)
        return not world.unloadedSpells[spellID]
    end,
    -- The data of an unloaded spell arrives with world:LoadSpell.
    RequestLoadSpellData = function(spellID)
        table.insert(world.spellDataRequests, spellID)
        world.pendingSpellData[spellID] = true
    end,
    IsSpellUsable = function(spellID)
        local base = BaseSpell(spellID)
        if world.noPowerSpells[base] or world.noPowerRanks[SpellRank(spellID)] then
            return false, true
        end
        return not world.unusableSpells[base], false
    end,
    PickupSpell = function(spellID)
        AssertAllowed("PickupSpell")
        world.cursorAction, world.cursorActionItem = spellID, nil
    end,
    -- Like the client, every spell shows the global cooldown (isOnGCD) after a
    -- cast, unless it's on a longer cooldown of its own. Its start and
    -- duration: the time left from now (or none).
    GetSpellCooldown = function(spellID)
        local base = BaseSpell(spellID)
        if not base then
            return nil
        end
        local own = world.cooldowns[base]
        if own and world.now < own then
            return { isActive = true, isOnGCD = false, startTime = world.now, duration = own - world.now }
        end
        local onGCD = world.now < world.gcdUntil and not world.spells[base].offGlobalCooldown
        return {
            isActive = onGCD,
            isOnGCD = onGCD,
            startTime = onGCD and world.now or 0,
            duration = onGCD and world.gcdUntil - world.now or 0,
        }
    end,
    GetSpellLink = function(spellID)
        local name = C_Spell.GetSpellName(spellID)
        return name and ("|cff71d5ff|Hspell:%d:0|h[%s]|h|r"):format(spellID, name)
    end,
}

DAY_ONELETTER_ABBR = "%d d"
HOUR_ONELETTER_ABBR = "%d h"
MINUTE_ONELETTER_ABBR = "%d m"
SECOND_ONELETTER_ABBR = "%d s"

-- Blizzard_SharedXML/TimeUtil.lua (forever branch): the format and its value.
function SecondsToTimeAbbrev(seconds)
    if seconds >= 86400 * 1.5 then
        return DAY_ONELETTER_ABBR, math.ceil(seconds / 86400)
    elseif seconds >= 3600 * 1.5 then
        return HOUR_ONELETTER_ABBR, math.ceil(seconds / 3600)
    elseif seconds >= 60 * 1.5 then
        return MINUTE_ONELETTER_ABBR, math.ceil(seconds / 60)
    end
    return SECOND_ONELETTER_ABBR, seconds
end

-- The encyclopedia's spells, which the player doesn't know: their names
-- (game text, the same in every locale here), icons, rank subtexts and
-- tooltip lines (as the client gives them: { type, leftText, rightText,
-- leftColor, rightColor }; else their name alone). Their data may not have
-- loaded (world.unloadedSpells, see world:LoadSpell).
world.spellNames = {}
world.spellIcons = {}
world.spellSubtexts = {}
world.spellTooltipLines = {}
world.unloadedSpells = {}
-- The spells whose data the addon asked for (C_Spell.RequestLoadSpellData), in
-- order, and those still waiting for their SPELL_DATA_LOAD_RESULT.
world.spellDataRequests = {}
world.pendingSpellData = {}

function C_TooltipInfo.GetSpellByID(spellID)
    local name = C_Spell.GetSpellName(spellID)
    if not name then
        return nil
    end
    local lines = world.spellTooltipLines[spellID]
        or {
            {
                type = Enum.TooltipDataLineType.SpellName,
                leftText = name,
                rightText = C_Spell.GetSpellSubtext(spellID),
            },
        }
    return { type = Enum.TooltipDataType.Spell, id = spellID, lines = lines }
end

-- The data of a spell in world.unloadedSpells arrives.
function world:LoadSpell(spellID)
    self.unloadedSpells[spellID] = nil
    -- The answer to C_Spell.RequestLoadSpellData: only for a spell asked for.
    if self.pendingSpellData[spellID] then
        self.pendingSpellData[spellID] = nil
        self:Fire("SPELL_DATA_LOAD_RESULT", spellID, true)
    end
end

-- The spell's data fails to load.
function world:FailSpellLoad(spellID)
    if self.pendingSpellData[spellID] then
        self.pendingSpellData[spellID] = nil
        self:Fire("SPELL_DATA_LOAD_RESULT", spellID, false)
    end
end

-- The spellbook's items are numbered across its tabs, in order, then come
-- the professions' (GetProfessionInfo's spellOffset): its spell, then the
-- others it has (profession.spells).
local function SpellBookItem(slot)
    if slot > PROFESSION_SPELL_OFFSET then
        local index = math.floor((slot - PROFESSION_SPELL_OFFSET - 1) / PROFESSION_SPELL_STRIDE) + 1
        local position = (slot - PROFESSION_SPELL_OFFSET - 1) % PROFESSION_SPELL_STRIDE + 1
        local profession = world.professions[index]
        if not profession or not profession.spell then
            return nil
        end
        if position == 1 then
            return { spellID = profession.spell }
        end
        local spellID = (profession.spells or {})[position - 1]
        return spellID and { spellID = spellID }
    end
    for _, line in ipairs(world.spellBook) do
        if slot <= #line.spells then
            return line.spells[slot]
        end
        slot = slot - #line.spells
    end
end

local castCount = 0

-- The player starts casting the spell on the target: the cast is sent. Returns
-- the cast, for world:EndCast.
function world:BeginCast(spellID)
    castCount = castCount + 1
    local cast = { castGUID = "Cast-3-0-0-0-" .. spellID .. "-" .. castCount, spellID = spellID }
    self:Fire("UNIT_SPELLCAST_SENT", "player", "", cast.castGUID, spellID)
    return cast
end

-- The cast succeeds, then (`miss`: "DODGE", "MISS", "RESIST"...) a miss on
-- `missUnit` ("target" unless given) comes in the same frame, like the client
-- logs it. The next frame follows.
function world:EndCast(cast, miss, missUnit)
    self:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", cast.castGUID, cast.spellID)
    if miss then
        self:Fire("UNIT_COMBAT", missUnit or "target", miss, "", 0, 1)
    end
    self:NextFrame()
end

-- The player casts an instant spell on the target.
function world:Cast(spellID, miss)
    self:EndCast(self:BeginCast(spellID), miss)
end

C_SpellBook = {
    GetNumSpellBookSkillLines = function()
        return #world.spellBook
    end,
    GetSpellBookSkillLineInfo = function(index)
        local line = world.spellBook[index]
        if not line then
            return nil
        end
        local offset = 0
        for previous = 1, index - 1 do
            offset = offset + #world.spellBook[previous].spells
        end
        return {
            name = line.name,
            iconID = line.icon,
            itemIndexOffset = offset,
            numSpellBookItems = #line.spells,
            isGuild = false,
            shouldHide = line.hidden == true,
        }
    end,
    GetSpellBookItemInfo = function(slot, bank)
        assert(bank == Enum.SpellBookSpellBank.Player, "unmodelled spell bank")
        local spell = SpellBookItem(slot)
        if not spell then
            return nil
        end
        if spell.flyoutID then
            local flyout = world.flyouts[spell.flyoutID]
            return {
                actionID = spell.flyoutID,
                itemType = Enum.SpellBookItemType.Flyout,
                name = flyout.name,
                subName = "",
                iconID = flyout.icon,
                isPassive = false,
                isOffSpec = false,
            }
        end
        return {
            actionID = spell.spellID,
            spellID = spell.spellID,
            itemType = Enum.SpellBookItemType.Spell,
            name = C_Spell.GetSpellName(spell.spellID),
            subName = C_Spell.GetSpellSubtext(spell.spellID) or "",
            iconID = C_Spell.GetSpellTexture(spell.spellID),
            isPassive = spell.passive == true,
            isOffSpec = false,
        }
    end,
    -- world.petSpells: how many spells the pet has; nothing without any.
    HasPetSpells = function()
        if world.petSpells then
            return world.petSpells, "PET"
        end
    end,
}

-- The spellbook's flyouts (a mage's Teleport and Portal), by flyout ID:
-- { name, icon, known, slots = { { spellID, known } } }.
world.flyouts = {}

-- name, description, numSlots, isKnown.
function GetFlyoutInfo(flyoutID)
    local flyout = assert(world.flyouts[flyoutID], "no flyout " .. tostring(flyoutID))
    return flyout.name, "", #flyout.slots, flyout.known ~= false
end

-- spellID, overrideSpellID, isKnown, spellName, slotSpecID.
function GetFlyoutSlotInfo(flyoutID, slot)
    local spell = assert(world.flyouts[flyoutID].slots[slot], "no flyout slot " .. tostring(slot))
    return spell.spellID, spell.spellID, spell.known ~= false, C_Spell.GetSpellName(spell.spellID), 0
end

local CAST_REFUSED = "%s: Not yet recovered"
local CAST_ON_COOLDOWN = "Spell is not ready yet."

local function OnOwnCooldown(spellID)
    local own = world.cooldowns[BaseSpell(spellID)]
    return own ~= nil and world.now < own
end

local function OffGlobalCooldown(spellID)
    return world.spells[BaseSpell(spellID)].offGlobalCooldown
end

-- The spell's cooldown and global cooldown in milliseconds, 0 when it has none
-- (cooldowns started by SetCooldown aren't the spell's own).
function GetSpellBaseCooldown(spellID)
    if not BaseSpell(spellID) then
        return nil
    end
    return 0, OffGlobalCooldown(spellID) and 0 or GLOBAL_COOLDOWN * 1000
end

-- Measured in game: the error of a refused cast (UI_ERROR_MESSAGE) arrives
-- after the click or key press that cast it, later in the same frame.
local function ReportError(message)
    table.insert(world.pendingErrors, message)
end

local function DeliverErrors()
    local errors = world.pendingErrors
    world.pendingErrors = {}
    for _, message in ipairs(errors) do
        world:Fire("UI_ERROR_MESSAGE", 0, message)
    end
end

-- Whether the main hand holds a fishing pole.
local function HoldsPole()
    local guid = world.equipped[INVSLOT_MAINHAND]
    return guid ~= nil and world.weaponSubclasses[guid] == Enum.ItemWeaponSubclass.Fishingpole
end

local REQUIRES_POLE = "Requires Fishing Pole"

-- A channeled spell: the server starts the channel (world.channel) a moment
-- after the cast, stopping the one running.
local function StartChannel(spellID)
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world:StopChannel()
        castCount = castCount + 1
        world.channel = { castGUID = "Cast-3-0-0-0-" .. spellID .. "-" .. castCount, spellID = spellID }
        world:Fire("UNIT_SPELLCAST_CHANNEL_START", "player", world.channel.castGUID, spellID)
    end)
end

-- The channel ends (a fish caught or got away, the player moved).
function world:StopChannel()
    local channel = self.channel
    if channel then
        self.channel = nil
        self:Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", channel.castGUID, channel.spellID)
    end
end

-- A profession's spell opens its crafting window, if it has one; any other
-- casts like its name (world.casts lists names).
function CastSpellByID(spellID)
    local profession = ProfessionOfSpell(spellID)
    if not profession then
        CastSpellByName(C_Spell.GetSpellName(spellID))
        return
    end
    table.insert(world.casts, C_Spell.GetSpellName(spellID))
    if profession.crafting then
        world.openedProfession = profession.skillLine
    end
end

function CastSpellByName(name)
    local spellID = assert(SpellByName(name), "unknown spell " .. tostring(name))
    local usable = C_Spell.IsSpellUsable(spellID)
    local spell = world.spells[BaseSpell(spellID)]
    if spell.pole and not HoldsPole() then
        ReportError(REQUIRES_POLE)
    elseif not usable then
        ReportError(CAST_REFUSED:format(name))
    elseif (world.now < world.gcdUntil and not OffGlobalCooldown(spellID)) or OnOwnCooldown(spellID) then
        ReportError(CAST_ON_COOLDOWN)
    else
        table.insert(world.casts, name)
        if not OffGlobalCooldown(spellID) then
            world.gcdUntil = world.now + GLOBAL_COOLDOWN
            -- The global cooldown starts.
            world:Fire("SPELL_UPDATE_COOLDOWN")
        end
        if spell.channel then
            StartChannel(spellID)
        end
    end
end

-- Minimap tracking -------------------------------------------------------------
-- world.tracking: the entries of the minimap's tracking menu (the retail one,
-- which Forever loads), in its order: { type, name or spellID, active }. Those
-- of type "spell" are cast; the others are filters. world.trackingCasts lists
-- the tracking spells cast.
--
-- Measured in game: C_Minimap.SetTracking called from our code, from an event,
-- casts the tracking spell, on about 0.1 s later (MINIMAP_UPDATE_TRACKING).
-- Dying ends it once the player counts as dead (PLAYER_DEAD, then
-- MINIMAP_UPDATE_TRACKING, in the same frame); a released spirit is a ghost
-- by PLAYER_ALIVE, and alive again by PLAYER_UNGHOST.
--
-- Unmeasured, modelled as vanilla's and the hardest way for the addon: a
-- tracking spell waits for the global cooldown and starts it, and a dead
-- player or a ghost can't cast it.

local TRACKING_CAST_SECONDS = 0.1

world.tracking = {
    { type = "other", name = "Flight Master", active = true },
    { type = "spell", spellID = 2383, active = false },
    { type = "spell", spellID = 2580, active = false },
}
world.trackingCasts = {}
world.playerDead = false
world.playerGhost = false

function UnitIsDeadOrGhost(unit)
    assert(unit == "player", "only the player's death is modelled")
    return world.playerDead or world.playerGhost
end

C_Minimap = {
    GetNumTrackingTypes = function()
        return #world.tracking
    end,
    GetTrackingInfo = function(index)
        local entry = world.tracking[index]
        if not entry then
            return nil
        end
        return {
            name = entry.name or C_Spell.GetSpellName(entry.spellID),
            active = entry.active,
            type = entry.type,
            spellID = entry.spellID,
        }
    end,
    SetTracking = function(index, on)
        local entry = assert(world.tracking[index], "unknown tracking " .. tostring(index))
        if entry.active == on or (on and entry.casting) then
            return
        end
        if entry.type == "spell" and on then
            if UnitIsDeadOrGhost("player") or world.now < world.gcdUntil then
                return
            end
            world.gcdUntil = world.now + GLOBAL_COOLDOWN
            table.insert(world.trackingCasts, entry.spellID)
            entry.casting = true
            C_Timer.NewTimer(TRACKING_CAST_SECONDS, function()
                entry.casting = nil
                entry.active = true
                world:Fire("MINIMAP_UPDATE_TRACKING")
            end)
            return
        end
        entry.active = on
        world:Fire("MINIMAP_UPDATE_TRACKING")
    end,
}

-- The player dies: the tracking spells end.
function world:Die()
    self.playerDead = true
    self:Fire("PLAYER_DEAD")
    local changed = false
    for _, entry in ipairs(self.tracking) do
        if entry.type == "spell" and entry.active then
            entry.active = false
            changed = true
        end
    end
    if changed then
        self:Fire("MINIMAP_UPDATE_TRACKING")
    end
end

-- The dead player releases their spirit: a ghost at the graveyard.
function world:ReleaseSpirit()
    self.playerDead = false
    self.playerGhost = true
    self:Fire("PLAYER_ALIVE")
end

-- Back to life: resurrected on the spot (PLAYER_ALIVE), or from being a ghost
-- (PLAYER_UNGHOST).
function world:Resurrect()
    local wasGhost = self.playerGhost
    self.playerDead = false
    self.playerGhost = false
    self:Fire(wasGhost and "PLAYER_UNGHOST" or "PLAYER_ALIVE")
end

-- The server refuses the cast just made (not behind the target): measured, the
-- global cooldown it started is cleared about 0.1 s after.
function world:RefuseCast()
    self.gcdUntil = -math.huge
    self:Fire("SPELL_UPDATE_COOLDOWN")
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

-- UIErrorsFrame shows the errors of refused casts (UI_ERROR_MESSAGE).
do
    local errorsFrame = CreateFrame("Frame")
    errorsFrame.AddExternalErrorMessage = UIErrorsFrame.AddExternalErrorMessage
    errorsFrame.AddExternalWarningMessage = UIErrorsFrame.AddExternalWarningMessage
    errorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
    errorsFrame:SetScript("OnEvent", function(_, _, _, message)
        table.insert(world.uiErrors, message)
    end)
    UIErrorsFrame = errorsFrame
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

-- Spell cooldowns, the cursor and the settings panel -----------------------------------

-- Puts the spell on its own cooldown for `seconds`. Like the client,
-- SPELL_UPDATE_COOLDOWN fires when it starts and when it ends.
function world:SetCooldown(spellID, seconds)
    self.cooldowns[BaseSpell(spellID)] = self.now + seconds
    self:Fire("SPELL_UPDATE_COOLDOWN")
    C_Timer.NewTimer(seconds, function()
        world:Fire("SPELL_UPDATE_COOLDOWN")
    end)
end

-- Like the client's: a spell on the cursor reports its ID fourth.
function GetCursorInfo()
    if world.cursorAction and world.cursorActionItem then
        return "item", world.cursorAction
    elseif world.cursorAction then
        return "spell", 1, "spell", world.cursorAction
    elseif world.cursor then
        return "item", world.cursor
    end
end

-- Picks a spell up, as from the spellbook.
function world:PickupSpell(spellID)
    C_Spell.PickupSpell(spellID)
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
