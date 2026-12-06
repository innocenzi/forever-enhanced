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

-- Lua and core helpers -------------------------------------------------------

unpack = table.unpack or unpack

function Mixin(object, ...)
    for _, mixin in ipairs({ ... }) do
        for key, value in pairs(mixin) do
            object[key] = value
        end
    end
    return object
end

-- TableUtil.lua's: a deep copy (`shallow`: one level).
function CopyTable(settings, shallow)
    local copy = {}
    for key, value in pairs(settings) do
        if type(value) == "table" and not shallow then
            copy[key] = CopyTable(value)
        else
            copy[key] = value
        end
    end
    return copy
end

function tContains(tbl, value)
    for _, candidate in ipairs(tbl) do
        if candidate == value then
            return true
        end
    end
    return false
end

-- The client's bit library (Lua 5.1 has no bitwise operators).
bit = {
    band = function(a, b)
        local result, value = 0, 1
        while a > 0 and b > 0 do
            if a % 2 == 1 and b % 2 == 1 then
                result = result + value
            end
            a, b, value = math.floor(a / 2), math.floor(b / 2), value * 2
        end
        return result
    end,
}

function wipe(tbl)
    for key in pairs(tbl) do
        tbl[key] = nil
    end
    return tbl
end

-- hooksecurefunc([tbl,] name, hook): a global function when no table is given.
-- secureHookOriginals[wrapper]: the function a secure hook wrapped (fake only: for
-- world:BlizzardMapWrites to tell a post-hook from a replacement).
local secureHookOriginals = setmetatable({}, { __mode = "k" })

function hooksecurefunc(tbl, name, hook)
    if type(tbl) == "string" then
        tbl, name, hook = _G, tbl, name
    end
    local original = tbl[name]
    local function wrapper(...)
        local result = original(...)
        hook(...)
        return result
    end
    secureHookOriginals[wrapper] = original
    tbl[name] = wrapper
end

-- The game reports func's error to the error handler and carries on; here it
-- propagates, so a test fails on it with its traceback.
function securecallfunction(func, ...)
    return func(...)
end

function CreateColor(r, g, b, a)
    return {
        GetRGB = function()
            return r, g, b
        end,
        GetRGBA = function()
            return r, g, b, a or 1
        end,
        WrapTextInColorCode = function(_, text)
            return ("|cff%02x%02x%02x%s|r"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255), text)
        end,
    }
end

RAID_CLASS_COLORS = { MAGE = CreateColor(0.25, 0.78, 0.92), WARRIOR = CreateColor(0.78, 0.61, 0.43) }

PAGE_NUMBER = "Page %d"
BANK_BAG = "Bank Bag"
BANK_BAG_PURCHASE = "Purchase Bank Bag"
BAGSLOTTEXT_COLON = "Bag Slots:"
INVTYPE_HEAD = "Head"
-- The format of item objectives: the French one is the game's ("%1$s :
-- %2$d/%3$d", modelled with a no-break space before the colon); the English
-- one matches the tracker's "3/10 Crispy Bat Wing".
QUEST_ITEMS_NEEDED = ({ enUS = "%2$d/%3$d %1$s", frFR = "%1$s\194\160: %2$d/%3$d" })[TEST_LOCALE]
UNIT_SKINNABLE_LEATHER = ({ enUS = "Skinnable", frFR = "Dépeçable" })[TEST_LOCALE]

function CreateAtlasMarkup(atlas)
    return "|A:" .. atlas .. "|a"
end

function GetLocale()
    return TEST_LOCALE
end

-- Secret values (API results the client hides from addons in combat) aren't
-- modelled: every value can be read.
function canaccessvalue()
    return true
end

function canaccesstable()
    return true
end

-- What the debug addon (debug/) reads: taint, stacks, build, zone, dates.
-- world:Taint(tbl, key, addon) marks a field as written by an addon's (tainted)
-- code, as issecurevariable then reports it. Nothing taints by itself.
world.taint = setmetatable({}, { __mode = "k" })

function issecurevariable(tbl, key)
    if type(tbl) == "string" then
        tbl, key = _G, tbl
    end
    local addon = world.taint[tbl] and world.taint[tbl][key]
    if addon then
        return false, addon
    end
    return true, nil
end

function world:Taint(tbl, key, addon)
    self.taint[tbl] = self.taint[tbl] or {}
    self.taint[tbl][key] = addon or "ForeverEnhanced"
end

function debugstack()
    return "[fake stack]\n"
end

date = os.date

function GetBuildInfo()
    return "1.16.1", "60000", "Nov 1 2026", 16001
end

world.zoneText = "Elwynn Forest"

function GetRealZoneText()
    return world.zoneText
end

-- world.loadedAddOns: load-on-demand addons loaded so far. world.addOnLoaders:
-- how to load ours (tests/run.lua: its TOC's files, then ADDON_LOADED);
-- world.disabledAddOns: those the player turned off (for every character).
world.loadedAddOns = {}
world.addOnLoaders = {}
world.disabledAddOns = {}
C_AddOns = {
    GetAddOnMetadata = function(_, field)
        return field == "Title" and "Forever Enhanced" or nil
    end,
    IsAddOnLoaded = function(name)
        return world.loadedAddOns[name] == true
    end,
    -- Ours is installed when it has a loader (tests/run.lua).
    DoesAddOnExist = function(name)
        return world.addOnLoaders[name] ~= nil
    end,
    GetAddOnEnableState = function(name, character)
        assert(character == nil or type(character) == "string", "a character's name")
        return world.disabledAddOns[name] and Enum.AddOnEnableState.None or Enum.AddOnEnableState.All
    end,
    -- Turns it on now (LoadAddOn may load it at once): here, for every character.
    EnableAddOn = function(name, character)
        assert(character == nil or type(character) == "string", "a character's name")
        world.disabledAddOns[name] = nil
    end,
    -- Loads a load-on-demand addon now: true, or false and why.
    LoadAddOn = function(name)
        if world.loadedAddOns[name] then
            return true
        end
        local loader = world.addOnLoaders[name]
        if not loader then
            return false, "MISSING"
        elseif world.disabledAddOns[name] then
            return false, "DISABLED"
        end
        world.loadedAddOns[name] = true
        loader()
        world:Fire("ADDON_LOADED", name)
        return true
    end,
}

-- Frames and textures ----------------------------------------------------------

local Region = {}
Region.__index = Region

local function NoOp() end
-- Cosmetic methods: nothing a test needs to observe.
for _, name in ipairs({
    "SetAllPoints",
    "RegisterForClicks",
    "LockHighlight",
    "UnlockHighlight",
    "RegisterForDrag",
    "SetHighlightTexture",
    "SetHighlightAtlas",
    "SetToplevel",
    "SetHorizTile",
    "SetVertTile",
    "SetRotation",
    "SetNormalTexture",
    "SetPushedTexture",
    "SetDisabledTexture",
    "SetClampedToScreen",
    "SetAutoFocus",
    "SetTextInsets",
    "SetNumeric",
    "SetBlendMode",
    "SetIgnoreParentAlpha",
    "SetWordWrap",
    "SetFontObject",
}) do
    Region[name] = NoOp
end

-- Scroll frames: their child and vertical offset, the range how far the
-- child runs past the frame's bottom.
function Region:SetScrollChild(child)
    self.scrollChild = child
end

function Region:SetVerticalScroll(offset)
    self.verticalScroll = offset
end

function Region:GetVerticalScroll()
    return self.verticalScroll or 0
end

function Region:GetVerticalScrollRange()
    if not self.scrollChild then
        return 0
    end
    return math.max(0, self.scrollChild:GetHeight() - self:GetHeight())
end

local function NewRegion(fields)
    fields.shown = true
    fields.events = {}
    fields.scripts = {}
    fields.hooks = {}
    return setmetatable(fields, Region)
end

-- Runs a script handler, then its hooks, like the client.
function Region:RunScript(name, ...)
    if self.scripts[name] then
        self.scripts[name](self, ...)
    end
    for _, hook in ipairs(self.hooks[name] or {}) do
        hook(self, ...)
    end
end

function Region:HookScript(name, hook)
    self.hooks[name] = self.hooks[name] or {}
    table.insert(self.hooks[name], hook)
end

function Region:SetParent(parent)
    self.parent = parent
end

-- A texture or font string's parent: the frame that created it.
function Region:GetParent()
    return self.parent or self.owner
end

-- A frame whose template sets all its points on its parent (setAllPoints:
-- NineSlicePanelTemplate) covers it until ClearAllPoints: the client ignores
-- a size given to it.
local SIZED_ON_PARENT = "sized, but its template sets all its points on its parent"

function Region:SetWidth(width)
    assert(not self.allPointsOnParent, SIZED_ON_PARENT)
    self.width = width
end

function Region:SetHeight(height)
    assert(not self.allPointsOnParent, SIZED_ON_PARENT)
    self.height = height
end

-- A path the client can't resolve shows nothing: catch one that lost its separators.
-- A texture replaces an atlas or a portrait, and an atlas a texture.
function Region:SetTexture(texture)
    assert(type(texture) ~= "string" or texture:find("[\\/]"), "texture path without separators: " .. tostring(texture))
    self.texture = texture
    self.atlas = nil
    self.portraitDisplayID = nil
end

-- Edit boxes fire OnTextChanged (userInput false) when set from code.
function Region:SetText(text)
    self.text = text
    self.highlighted = nil
    if self.frameType == "EditBox" then
        self:RunScript("OnTextChanged", false)
    end
end

function Region:GetText()
    return self.text or ""
end

-- Edit boxes: HighlightText() selects the whole text (a part of it isn't
-- modelled), until the text is set or typed over: a character typed then
-- replaces it, Backspace deletes it all (EditBoxKey).
function Region:HighlightText(first, last)
    self.highlighted = (first or 0) == 0 and (last or -1) == -1 and self:GetText() ~= "" or nil
end

function Region:SetAlpha(alpha)
    self.alpha = alpha
end

function Region:GetAlpha()
    return self.alpha or 1
end

function Region:SetTextColor(r, g, b)
    self.textColor = { r = r, g = g, b = b }
end

-- The edit box with the keyboard focus: world.focus. It loses it to
-- ClearFocus, another edit box's SetFocus, or hiding (OnEditFocusLost).
local function LoseFocus()
    local focus = world.focus
    if focus then
        world.focus = nil
        focus:RunScript("OnEditFocusLost")
    end
end

function Region:SetFocus()
    if world.focus ~= self then
        LoseFocus()
        world.focus = self
    end
end

function Region:ClearFocus()
    if world.focus == self then
        LoseFocus()
    end
end

function Region:HasFocus()
    return world.focus == self
end

-- Typing stops at the limit (0: none).
function Region:SetMaxLetters(maxLetters)
    self.maxLetters = maxLetters
end

-- Check buttons.
function Region:SetChecked(checked)
    self.checked = checked and true or false
end

function Region:GetChecked()
    return self.checked == true
end

function Region:CreateFontString()
    local fontString = NewRegion({ owner = self, frameType = "FontString" })
    table.insert(world.fontStrings, fontString)
    return fontString
end

function Region:RegisterEvent(event)
    self.events[event] = true
end

function Region:UnregisterEvent(event)
    self.events[event] = nil
end

function Region:UnregisterAllEvents()
    self.events = {}
    self.allEvents = nil
end

function Region:RegisterAllEvents()
    self.allEvents = true
end

function Region:SetScript(name, func)
    self.scripts[name] = func
end

function Region:GetScript(name)
    return self.scripts[name]
end

function Region:Show()
    if not self.shown then
        self.shown = true
        self:RunScript("OnShow")
    end
end

function Region:Hide()
    if self.shown then
        self.shown = false
        self:RunScript("OnHide")
        if world.focus and not world.focus:IsVisible() then
            LoseFocus()
        end
    end
end

function Region:SetShown(shown)
    if shown then
        self:Show()
    else
        self:Hide()
    end
end

-- Buttons start enabled. While disabled, the client runs OnEnter and OnLeave
-- only after SetMotionScriptsWhileDisabled(true).
function Region:SetEnabled(enabled)
    self.enabled = enabled and true or false
end

function Region:IsEnabled()
    return self.enabled ~= false
end

function Region:Enable()
    self:SetEnabled(true)
end

function Region:Disable()
    self:SetEnabled(false)
end

function Region:SetMotionScriptsWhileDisabled(motionScripts)
    self.motionScriptsWhileDisabled = motionScripts
end

-- Shown along with all its parents.
function Region:IsVisible()
    return self.shown and (self.parent == nil or self.parent:IsVisible())
end

function Region:SetScale(scale)
    self.scale = scale
end

function Region:GetEffectiveScale()
    local scale = self.scale or 1
    return self.parent and scale * self.parent:GetEffectiveScale() or scale
end

function Region:IsShown()
    return self.shown
end

-- Forbidden frames (the store, secure dialogs) aren't modelled.
function Region:IsForbidden()
    return false
end

-- world.mouseOver: the frame under the mouse (only pins are modelled).
function Region:IsMouseOver()
    return world.mouseOver == self
end

-- Mouse input, as set: whether the frame takes clicks (EnableMouse) and the wheel
-- (EnableMouseWheel), and whether it clips its children. Frames start with neither.
function Region:EnableMouse(enabled)
    self.mouseEnabled = enabled and true or false
end

function Region:IsMouseEnabled()
    return self.mouseEnabled == true
end

function Region:EnableMouseWheel(enabled)
    self.mouseWheelEnabled = enabled and true or false
end

function Region:IsMouseWheelEnabled()
    return self.mouseWheelEnabled == true
end

-- Clicks off: the frame still gets the mouse's motion (OnEnter, OnLeave), clicks go on below.
function Region:SetMouseClickEnabled(enabled)
    self.mouseClickDisabled = not enabled
end

function Region:IsMouseClickEnabled()
    return self.mouseEnabled == true and not self.mouseClickDisabled
end

-- Whether the mouse is over this frame and no frame above it takes the mouse's motion (the
-- map's frames: see world:MapFrameUnderMouse).
function Region:IsMouseMotionFocus()
    return world:MapFrameUnderMouse("LeftButton", true) == self
end

function Region:SetClipsChildren(clips)
    self.clipsChildren = clips and true or false
end

function Region:DoesClipChildren()
    return self.clipsChildren == true
end

-- The buttons whose clicks go on to the frame below: each call replaces the set.
function Region:SetPassThroughButtons(...)
    self.passThroughButtons = {}
    for _, button in ipairs({ ... }) do
        self.passThroughButtons[button] = true
    end
end

-- Every frame starts at level 1 (tests only compare levels).
function Region:GetFrameLevel()
    return self.frameLevel or 1
end

function Region:SetFrameLevel(level)
    self.frameLevel = level
end

function Region:GetID()
    return self.id
end

-- self.point: the first anchor's point; self.anchors: every anchor, like GetPoint.
function Region:ClearAllPoints()
    self.point = nil
    self.anchors = {}
    self.allPointsOnParent = nil
end

-- The client keeps anchor offsets as 32-bit floats: GetPoint doesn't always
-- return the number given to SetPoint (e.g. one read back from saved variables).
local function ToFloat32(value)
    if not string.pack then
        return value
    end
    local stored = string.unpack("f", string.pack("f", value))
    return math.tointeger(stored) or stored
end

-- SetPoint(point [, relativeTo [, relativePoint]] [, x, y]), one anchor per point.
function Region:SetPoint(point, relativeTo, relativePoint, x, y)
    if type(relativeTo) == "number" then
        relativeTo, relativePoint, x, y = nil, nil, relativeTo, relativePoint
    end
    self.point = self.point or point
    self.anchors = self.anchors or {}
    local anchor = { point, relativeTo or self.parent, relativePoint or point, ToFloat32(x or 0), ToFloat32(y or 0) }
    for index, existing in ipairs(self.anchors) do
        if existing[1] == point then
            self.anchors[index] = anchor
            return
        end
    end
    table.insert(self.anchors, anchor)
end

function Region:GetNumPoints()
    return #(self.anchors or {})
end

function Region:GetPoint(index)
    local anchor = (self.anchors or {})[index or 1]
    if anchor then
        return unpack(anchor, 1, 5)
    end
end

-- Nameplate regions can't be measured in combat (the client errors), nor
-- anything inside them.
local function CheckMeasurable(region)
    local ancestor = region
    while ancestor do
        assert(
            not (world.inCombat and ancestor.restrictedInCombat),
            "Action[FrameMeasurement] failed because[Can't measure restricted regions]"
        )
        ancestor = ancestor.parent or ancestor.owner
    end
end

-- A point's offset from the bottom left corner of a width x height rect.
local function PointOffset(point, width, height)
    local x = point:find("LEFT") and 0 or point:find("RIGHT") and width or width / 2
    local y = point:find("BOTTOM") and 0 or point:find("TOP") and height or height / 2
    return x, y
end

-- What a point fixes on each axis: "min", "max" or "center".
local function PointParts(point)
    local x = point:find("LEFT") and "min" or point:find("RIGHT") and "max" or "center"
    local y = point:find("BOTTOM") and "min" or point:find("TOP") and "max" or "center"
    return x, y
end

-- Start and size on one axis: two fixed parts give both, one takes the
-- region's own size.
local function SolveAxis(fixed, size)
    local min, max, center = fixed.min, fixed.max, fixed.center
    if min and max then
        return min, max - min
    elseif min and center then
        return min, 2 * (center - min)
    elseif max and center then
        return 2 * center - max, 2 * (max - center)
    elseif min then
        return min, size
    elseif max then
        return max - size, size
    end
    return center - size / 2, size
end

-- The region's rect on screen (left, bottom, width, height) from all its
-- anchors, like the client's layout (UIParent is the screen; scales aren't
-- applied). Fake only, and never restricted: for tests to look at.
function Region:GetScreenRect()
    if self == UIParent then
        return 0, 0, self.width, self.height
    end
    if self:GetNumPoints() == 0 then
        return nil
    end
    local xs, ys = {}, {}
    for _, anchor in ipairs(self.anchors) do
        local point, relativeTo, relativePoint, x, y = unpack(anchor, 1, 5)
        local relativeLeft, relativeBottom, relativeWidth, relativeHeight
        if relativeTo then
            relativeLeft, relativeBottom, relativeWidth, relativeHeight = relativeTo:GetScreenRect()
        end
        if not relativeLeft then
            return nil
        end
        local relativeX, relativeY = PointOffset(relativePoint, relativeWidth, relativeHeight)
        local xPart, yPart = PointParts(point)
        xs[xPart] = relativeLeft + relativeX + x
        ys[yPart] = relativeBottom + relativeY + y
    end
    local left, width = SolveAxis(xs, self.width or 0)
    local bottom, height = SolveAxis(ys, self.height or 0)
    return left, bottom, width, height
end

-- The size its anchors give it, or else the size it was given.
function Region:GetWidth()
    CheckMeasurable(self)
    return select(3, self:GetScreenRect()) or self.width or 0
end

function Region:GetHeight()
    CheckMeasurable(self)
    return select(4, self:GetScreenRect()) or self.height or 0
end

-- A texture of one color (the overlay's line).
function Region:SetColorTexture(r, g, b, a)
    self.color = { r, g, b, a }
end

-- The part of its file a texture shows.
function Region:SetTexCoord(...)
    self.texCoord = { ... }
end

-- Textures draw in a layer and sublevel ("ARTWORK", 0 unless set).
function Region:SetDrawLayer(layer, subLevel)
    assert(subLevel == nil or (subLevel >= -8 and subLevel <= 7), "draw sublevels range from -8 to 7")
    self.drawLayer, self.drawSubLevel = layer, subLevel or 0
end

function Region:GetDrawLayer()
    return self.drawLayer or "ARTWORK", self.drawSubLevel or 0
end

-- A frame on its parent's frame level instead of the one above.
function Region:SetUsingParentLevel(using)
    self.usingParentLevel = using
end

-- The region's bottom left corner on screen. Fake only, like GetScreenRect.
function Region:GetBottomLeftCorner()
    local left, bottom = self:GetScreenRect()
    return left, bottom
end

function Region:GetLeft()
    CheckMeasurable(self)
    return (self:GetScreenRect())
end

function Region:GetBottom()
    CheckMeasurable(self)
    return select(2, self:GetScreenRect())
end

function Region:GetRight()
    CheckMeasurable(self)
    local left, _, width = self:GetScreenRect()
    return left and left + width
end

function Region:GetTop()
    CheckMeasurable(self)
    local _, bottom, _, height = self:GetScreenRect()
    return bottom and bottom + height
end

function Region:GetName()
    return self.name
end

function Region:GetAttribute(name)
    return (self.attributes or {})[name]
end

-- Tests mark frames protected (protected children make a frame protected).
function Region:IsProtected()
    return self.protected == true
end

function Region:SetMovable(movable)
    self.movable = movable
end

function Region:IsMovable()
    return self.movable == true
end

function Region:SetUserPlaced(userPlaced)
    self.userPlaced = userPlaced
end

function Region:IsUserPlaced()
    return self.userPlaced == true
end

-- Like the client: only movable frames move, and they become user-placed.
function Region:StartMoving()
    assert(self.movable, "StartMoving on a frame that isn't movable")
    assert(not (world.inCombat and self.protected), "ADDON_ACTION_BLOCKED: StartMoving")
    self.moving = true
    self.userPlaced = true
end

-- Drops the frame at world.dropAt, re-anchored to UIParent like the client does.
function Region:StopMovingOrSizing()
    if self.moving then
        self.moving = false
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", world.dropAt.x, world.dropAt.y)
    end
end

function Region:SetSize(width, height)
    assert(not self.allPointsOnParent, SIZED_ON_PARENT)
    self.width, self.height = width, height
end

function Region:SetAtlas(atlas)
    self.atlas = atlas
    self.texture = nil
end

function Region:GetTexture()
    return self.texture
end

function Region:GetAtlas()
    return self.atlas
end

function Region:RemoveMaskTexture(mask)
    for index, applied in ipairs(self.masks or {}) do
        if applied == mask then
            table.remove(self.masks, index)
            return
        end
    end
end

-- Text measures as about 6 pixels a character.
function Region:GetStringWidth()
    return #(self.text or "") * 6
end

-- A text's horizontal alignment ("CENTER" when never set, as a font string's).
function Region:SetJustifyH(justify)
    self.justifyH = justify
end

function Region:GetJustifyH()
    return self.justifyH or "CENTER"
end

-- Model scenes (ModelScene): a camera, a light, and actors.
local Actor = {}
Actor.__index = Actor

function Region:CreateActor()
    return setmetatable({ scene = self, yaw = 0 }, Actor)
end

function Region:SetCameraPosition(x, y, z)
    self.cameraPosition = { x = x, y = y, z = z }
end

function Region:SetCameraOrientationByYawPitchRoll(yaw, pitch, roll)
    self.cameraOrientation = { yaw = yaw, pitch = pitch, roll = roll }
end

-- Radians, across the frame's diagonal.
function Region:GetCameraFieldOfView()
    return 0.9
end

function Region:SetCameraFarClip(distance)
    self.cameraFarClip = distance
end

function Region:SetLightVisible(visible)
    self.lightVisible = visible
end

function Region:SetLightType(lightType)
    self.lightType = lightType
end

function Region:SetLightDirection(x, y, z)
    self.lightDirection = { x = x, y = y, z = z }
end

function Region:SetLightAmbientColor(r, g, b)
    self.lightAmbient = { r = r, g = g, b = b }
end

function Region:SetLightDiffuseColor(r, g, b)
    self.lightDiffuse = { r = r, g = g, b = b }
end

-- Actors: the creature display shown, and where it faces. Not frames: a bare
-- actor (no template) takes no scripts, so OnModelLoaded can't be set (measured
-- in game). The model loads asynchronously, as the client's: tests call Load.
-- Its bounding box is world.modelBoxes[displayID] ({ width, depth, height }),
-- else a man's.
function Actor:SetModelByCreatureDisplayID(displayID)
    self.displayID = displayID
    self.loaded = false
    return true
end

function Actor:ClearModel()
    self.displayID = nil
    self.loaded = false
end

function Actor:Load()
    self.loaded = true
end

function Actor:IsLoaded()
    return self.loaded == true
end

function Actor:GetActiveBoundingBox()
    if not self.loaded then
        return nil
    end
    local box = world.modelBoxes[self.displayID] or { 1, 1, 2 }
    local width, depth, height = box[1], box[2], box[3]
    -- Six numbers, min then max, not the two vectors the API docs say (measured in game).
    return -depth / 2, -width / 2, 0, depth / 2, width / 2, height
end

function Actor:SetUseCenterForOrigin(x, y, z)
    self.centerForOrigin = { x = x, y = y, z = z }
end

function Actor:SetYaw(yaw)
    self.yaw = yaw
end

function Actor:GetYaw()
    return self.yaw
end

function Region:SetDesaturated(desaturated)
    self.desaturated = desaturated
end

function Region:CreateTexture()
    local texture = NewRegion({ owner = self })
    table.insert(world.textures, texture)
    return texture
end

-- Animation groups: only whether they play is observed (`playing`).
local AnimationGroup = {}
AnimationGroup.__index = AnimationGroup

local Animation = {}
Animation.__index = Animation
for _, name in ipairs({ "SetTarget", "SetFromAlpha", "SetToAlpha", "SetDuration", "SetOrder", "SetSmoothing" }) do
    Animation[name] = NoOp
end

function AnimationGroup:CreateAnimation()
    return setmetatable({}, Animation)
end

function AnimationGroup:SetLooping(looping)
    self.looping = looping
end

function AnimationGroup:Play()
    self.playing = true
end

function AnimationGroup:Stop()
    self.playing = false
end

function AnimationGroup:IsPlaying()
    return self.playing
end

function Region:CreateAnimationGroup()
    self.animationGroups = self.animationGroups or {}
    local group = setmetatable({ playing = false }, AnimationGroup)
    table.insert(self.animationGroups, group)
    return group
end

-- Item buttons.
function Region:GetNormalTexture()
    self.normalTexture = self.normalTexture or self:CreateTexture()
    return self.normalTexture
end

function Region:SetMatchesSearch(matches)
    self.matchesSearch = matches
end

function SetItemButtonTexture(button, texture)
    button.icon = texture
end

function SetItemButtonCount(button, count)
    button.count = count
end

function SetItemButtonQuality(button, quality)
    button.quality = quality
end

function HandleModifiedItemClick(link)
    table.insert(world.modifiedClicks, link)
end

TextureKitConstants = { UseAtlasSize = true, IgnoreAtlasSize = false }

-- Menu descriptions record their entries: { kind = "radio" | "button" | "checkbox" |
-- "title" | "divider", text, color, isSelected(), select(), callback(), enabled, children,
-- releasedCallbacks }.
local function NewMenuDescription()
    local description = { children = {}, enabled = true, releasedCallbacks = {} }
    function description:CreateRadio(text, isSelected, setSelected)
        local entry = NewMenuDescription()
        entry.kind, entry.text, entry.isSelected, entry.select = "radio", text, isSelected, setSelected
        table.insert(self.children, entry)
        return entry
    end
    function description:CreateButton(text, callback)
        local entry = NewMenuDescription()
        entry.kind, entry.text, entry.callback = "button", text, callback
        table.insert(self.children, entry)
        return entry
    end
    function description:CreateCheckbox(text, isSelected, setSelected)
        local entry = NewMenuDescription()
        entry.kind, entry.text, entry.isSelected, entry.select = "checkbox", text, isSelected, setSelected
        table.insert(self.children, entry)
        return entry
    end
    function description:CreateTitle(text, color)
        table.insert(self.children, { kind = "title", text = text, color = color })
    end
    function description:CreateDivider()
        table.insert(self.children, { kind = "divider" })
    end
    function description:SetEnabled(enabled)
        self.enabled = enabled
    end
    function description:AddMenuReleasedCallback(callback)
        table.insert(self.releasedCallbacks, callback)
    end
    description.SetScrollMode = NoOp
    function description:SetTag(tag)
        self.tag = tag
    end
    return description
end

-- Context menus, like Blizzard_Menu: opening one closes the last (running its
-- released callbacks), and a menu closes once its owner isn't visible (checked
-- every frame in game, when asked here).
-- world.contextMenu = { owner, generator, root }.
local function CloseContextMenu()
    local menu = world.contextMenu
    world.contextMenu = nil
    if menu then
        for _, callback in ipairs(menu.root.releasedCallbacks) do
            callback()
        end
    end
end

MenuUtil = {
    CreateContextMenu = function(owner, generator)
        CloseContextMenu()
        local root = NewMenuDescription()
        generator(owner, root)
        -- Like Menu.PopulateDescription: the tag's modifiers run after the generator.
        for _, callback in ipairs(root.tag and world.menuModifiers[root.tag] or {}) do
            callback(owner, root, {})
        end
        world.contextMenu = { owner = owner, generator = generator, root = root }
    end,
}

function world:CloseContextMenu()
    CloseContextMenu()
end

function world:IsContextMenuOpen()
    if self.contextMenu and not self.contextMenu.owner:IsVisible() then
        CloseContextMenu()
    end
    return self.contextMenu ~= nil
end

world.menuModifiers = {}

-- Blizzard_Menu's menu modifiers: world:OpenUnitMenu(tag, contextData) runs
-- them on a new menu (contextData: what the unit menu knows of who it's
-- about, e.g. { name, chatType } for a name clicked in chat) and returns its
-- entries; world:ClickMenuEntry clicks one.
Menu = {
    ModifyMenu = function(tag, callback)
        world.menuModifiers[tag] = world.menuModifiers[tag] or {}
        table.insert(world.menuModifiers[tag], callback)
    end,
}

function world:OpenUnitMenu(tag, contextData)
    local root = NewMenuDescription()
    for _, callback in ipairs(self.menuModifiers[tag] or {}) do
        callback(nil, root, contextData or {})
    end
    return root.children
end

function world:ClickMenuEntry(entry)
    self.hardware = self.hardware + 1
    entry.callback()
    self.hardware = self.hardware - 1
end

NineSliceUtil = { ApplyLayoutByName = NoOp }

-- A LargeSideTabButtonTemplate's size, from its art (assumed: not measured).
world.SIDE_TAB_WIDTH, world.SIDE_TAB_HEIGHT = 43, 50

-- The Blizzard templates the addon uses: the parts it touches.
local templates = {
    -- setAllPoints="true": it covers its parent.
    NineSlicePanelTemplate = function(frame)
        frame.allPointsOnParent = true
    end,
    -- The insets of Blizzard's windows (Bg and a NineSlice child), placed and sized freely.
    InsetFrameTemplate = NoOp,
    -- Sized to its text by FitToText: its width, the text's and some room.
    UIPanelButtonTemplate = function(frame)
        function frame:FitToText()
            -- As UIButtonFitToTextBehaviorMixin: the text's width and 40 of padding.
            self:SetWidth(#(self.text or "") * 6 + 40)
        end
    end,
    BankPanelEdgeShadowTemplate = NoOp,
    -- An edit box with Blizzard's border.
    InputBoxTemplate = NoOp,
    -- Its clear button (SearchBoxTemplateClearButton_OnClick): empties the
    -- box (OnTextChanged follows) and takes the keyboard from it. Its
    -- Instructions: the grey text an empty box says ("Search").
    SearchBoxTemplate = function(frame)
        frame.Instructions = frame:CreateFontString()
        frame.Instructions:SetText(SEARCH)
        frame.clearButton = CreateFrame("Button", nil, frame)
        frame.clearButton:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            frame:SetText("")
            frame:ClearFocus()
        end)
    end,
    PortraitFrameTemplate = function(frame)
        frame.TitleContainer = CreateFrame("Frame", nil, frame)
        function frame:SetTitle(title)
            self.title = title
        end
        function frame:SetPortraitToClassIcon(class)
            self.portraitClass = class
        end
        function frame:SetPortraitToAsset(texture)
            self.portrait = texture
        end
    end,
    -- A tooltip of the addon's own (SharedTooltipTemplates): what it shows, and its owner.
    GameTooltipTemplate = function(frame)
        function frame:SetOwner(owner, anchor)
            self.owner, self.anchor = owner, anchor
        end
        function frame:SetItemByID(itemID)
            self.itemID = itemID
            self.height = 120
        end
    end,
    -- SidePanelTabButtonMixin: sized to its art as it loads (common-sidetab,
    -- Camelot's), its tooltip its tooltipText; SetChecked shows its selected
    -- art; a button's release plays the tab sound for the left button, then
    -- calls the custom handler (button, upInside).
    LargeSideTabButtonTemplate = function(frame)
        for _, key in ipairs({ "Background", "Icon", "Mask", "SelectedTexture", "TabGlow", "HighlightTexture" }) do
            frame[key] = frame:CreateTexture()
        end
        frame:SetSize(world.SIDE_TAB_WIDTH, world.SIDE_TAB_HEIGHT)
        function frame:SetChecked(checked)
            self.checked = checked
            self.SelectedTexture:SetShown(checked)
        end
        function frame:SetCustomOnMouseUpHandler(handler)
            self.customMouseUpHandler = handler
        end
        function frame:SetFillToInterior(fillToInterior)
            self.fillToInterior = fillToInterior
        end
        frame:SetScript("OnMouseUp", function(self, button, upInside)
            if button == "LeftButton" then
                PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
            end
            if self.customMouseUpHandler then
                self.customMouseUpHandler(self, button, upInside)
            end
        end)
        frame:SetScript("OnEnter", function(self)
            if self.tooltipText then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.tooltipText)
                GameTooltip:Show()
            end
        end)
        frame:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        function frame:GetIconAnchorOffsetsForTabArt()
            return -3, 0
        end
        function frame:InitializeIconAnchoring()
            self.iconOffsetX = self:GetFinalIconAnchorOffsets()
        end
        frame.GetFinalIconAnchorOffsets = frame.GetIconAnchorOffsetsForTabArt
    end,
    -- RogueComboPointMixin: `animated` tells whether the last change played the fill animation.
    RogueComboPointTemplate = function(frame)
        function frame:Setup()
            self.active = false
            self:Show()
        end
        function frame:SetActive(active)
            if self.active ~= active then
                self.active = active
                self.animated = true
            end
        end
        function frame:SetActiveNoAnimation(active)
            self.active = active
            self.animated = false
        end
    end,
    -- Sized as the template (120 x 25).
    WowStyle1DropdownTemplate = function(frame)
        frame:SetSize(120, 25)
        function frame:SetupMenu(generator)
            self.menuGenerator = generator
        end
        frame.GenerateMenu = NoOp
        -- DropdownSelectionTextMixin: its text set, the selection's no longer shown.
        function frame:OverrideText(text)
            if text then
                self:SetText(text)
            end
        end
    end,
    -- WowStyle1FilterDropdownMixin: its text the game's "Filter", and
    -- WowDropdownFilterBehaviorMixin's reset button, shown by
    -- ValidateResetState (as the dropdown shows, and after its menu's
    -- responses) while the filters aren't their defaults; its click resets
    -- them and hides it. 18 tall, as wide as its text and 60 (resizeToText,
    -- resizeToTextPadding).
    WowStyle1FilterDropdownTemplate = function(frame)
        frame.text = FILTER
        frame:SetSize(#FILTER * 6 + 60, 18)
        function frame:SetupMenu(generator)
            self.menuGenerator = generator
        end
        frame.GenerateMenu = NoOp
        function frame:SetDefaultCallback(callback)
            self.defaultCallback = callback
        end
        function frame:SetIsDefaultCallback(callback)
            self.isDefaultCallback = callback
        end
        function frame:ValidateResetState()
            if self.isDefaultCallback then
                self.ResetButton:SetShown(not self.isDefaultCallback())
            end
        end
        frame.ResetButton = CreateFrame("Button", nil, frame)
        frame.ResetButton:Hide()
        frame.ResetButton:SetScript("OnClick", function()
            if frame.defaultCallback then
                frame.defaultCallback()
            end
            frame.ResetButton:Hide()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end)
        frame:SetScript("OnShow", function(self)
            self:ValidateResetState()
        end)
    end,
    -- ListHeaderVisualMixin (ListTemplates): its title in ButtonText, grey,
    -- white while the mouse is over the header (CheckHighlightTitle, also
    -- run as the text is set); CollapseButton's Icon, a minus or a plus.
    ListHeaderVisualTemplate = function(frame)
        local collapseButton = CreateFrame("Button", nil, frame)
        collapseButton.Icon = collapseButton:CreateTexture()
        function collapseButton:UpdateCollapsedState(collapsed)
            self.collapsed = collapsed
            self.Icon:SetAtlas(collapsed and "common-button-list-plus" or "common-button-list-minus")
        end
        frame.CollapseButton = collapseButton
        frame.ButtonText = frame:CreateFontString()
        function frame:CheckHighlightTitle(isMouseOver)
            if isMouseOver == nil then
                isMouseOver = self:IsMouseMotionFocus()
            end
            local color = isMouseOver and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR
            self.ButtonText:SetTextColor(color:GetRGB())
        end
        function frame:SetHeaderText(text)
            self.ButtonText:SetText(text)
            self:CheckHighlightTitle(nil)
        end
    end,
    -- ListHeaderMixin, after ListHeaderVisualTemplate: its scripts (a click
    -- runs the click handler, the mouse colors the title; the tooltip of a
    -- cut title and the pressed offsets aren't modelled).
    ListHeaderCodeTemplate = function(frame)
        function frame:SetClickHandler(handler)
            self.customClickHandler = handler
        end
        function frame:UpdateCollapsedState(collapsed)
            self.CollapseButton:UpdateCollapsedState(collapsed)
        end
        frame:SetScript("OnClick", function(self, button)
            if self.customClickHandler then
                self.customClickHandler(self, button)
            end
        end)
        frame:SetScript("OnEnter", function(self)
            self:CheckHighlightTitle(true)
        end)
        frame:SetScript("OnLeave", function(self)
            self:CheckHighlightTitle(false)
        end)
        frame:CheckHighlightTitle(false)
    end,
}

-- Status bars: Region's methods, and their own (defined with the health bars).
local StatusBar = setmetatable({}, { __index = Region })
StatusBar.__index = StatusBar

function CreateFrame(frameType, name, parent, template)
    local frame = NewRegion({ frameType = frameType, name = name, parent = parent, template = template })
    if frameType == "StatusBar" then
        setmetatable(frame, StatusBar)
    end
    -- Like the client, several templates apply in order ("A, B").
    for each in (template or ""):gmatch("[^,%s]+") do
        assert(templates[each], "unknown template " .. each)(frame)
    end
    if name then
        _G[name] = frame
    end
    table.insert(world.frames, frame)
    return frame
end

UIParent = CreateFrame("Frame")
UIParent:SetSize(1920, 1080)

-- Blizzard's object pools (Blizzard_SharedXMLBase/Pools.lua): Acquire takes the
-- object released last, else creates one and resets it at once (regions: hidden,
-- anchors cleared), and returns it and whether it is new; Release resets it.
local ObjectPool = {}
ObjectPool.__index = ObjectPool

function CreateObjectPool(createFunc, resetFunc)
    return setmetatable(
        { createFunc = createFunc, resetFunc = resetFunc or NoOp, active = {}, inactive = {}, count = 0 },
        ObjectPool
    )
end

function ObjectPool:Acquire()
    local object = table.remove(self.inactive)
    local new = object == nil
    if new then
        object = self.createFunc(self)
        self.resetFunc(self, object, new)
    end
    self.active[object] = true
    self.count = self.count + 1
    return object, new
end

function ObjectPool:Release(object)
    if not self.active[object] then
        return false
    end
    self.resetFunc(self, object)
    table.insert(self.inactive, object)
    self.active[object] = nil
    self.count = self.count - 1
    return true
end

function ObjectPool:ReleaseAll()
    for object in pairs(self.active) do
        self:Release(object)
    end
end

function ObjectPool:EnumerateActive()
    return pairs(self.active)
end

function ObjectPool:IsActive(object)
    return self.active[object] ~= nil
end

function ObjectPool:GetNumActive()
    return self.count
end

function Pool_HideAndClearAnchors(_, region)
    region:Hide()
    region:ClearAllPoints()
end

function CreateFramePool(frameType, parent, template, resetFunc, _, postCreate)
    return CreateObjectPool(function()
        local frame = CreateFrame(frameType, nil, parent, template)
        if postCreate then
            postCreate(frame)
        end
        return frame
    end, resetFunc or Pool_HideAndClearAnchors)
end

function CreateTexturePool(parent, layer, subLayer, template, resetFunc)
    return CreateObjectPool(function()
        return parent:CreateTexture(nil, layer, template, subLayer)
    end, resetFunc or Pool_HideAndClearAnchors)
end

function CreateFontStringPool(parent, layer, subLayer, template, resetFunc)
    return CreateObjectPool(function()
        return parent:CreateFontString(nil, layer, template, subLayer)
    end, resetFunc or Pool_HideAndClearAnchors)
end

-- UI panels. The panel manager does nothing in combat (CheckProtectedFunctionsAllowed).
-- Every re-layout re-anchors each open panel (ignoring where the player put it),
-- the one being shown included, before it is shown.
UIPanelWindows = {}
UISpecialFrames = {}
world.PANEL_ANCHOR = { "TOPLEFT", "TOPLEFT", 16, -116 }

function RegisterUIPanel(frame, attributes)
    UIPanelWindows[assert(frame.name, "UI panels need a name")] = attributes
end

function UpdateUIPanelPositions(shownFrame)
    local point, relativePoint, x, y = unpack(world.PANEL_ANCHOR)
    for name, attributes in pairs(UIPanelWindows) do
        local frame = _G[name]
        local laidOut = frame and attributes.area ~= "full" and frame ~= world.maximizedPanel
        if laidOut and (frame:IsShown() or frame == shownFrame) then
            frame:ClearAllPoints()
            frame:SetPoint(point, UIParent, relativePoint, x, y)
        end
    end
end

-- Shows "Interface action failed because of an AddOn" in chat, once per session
-- (ChatFrameUtilOverrides.lua); not modelled beyond the call.
function DisplayInterfaceActionBlockedMessage() end

-- In combat the panel manager refuses addon code and shows the blocked message
-- (CheckProtectedFunctionsAllowed in UIParentPanelManager.lua).
function ShowUIPanel(frame)
    if world.inCombat then
        DisplayInterfaceActionBlockedMessage()
        return
    end
    UpdateUIPanelPositions(frame)
    frame:Show()
end

function HideUIPanel(frame)
    if world.inCombat then
        DisplayInterfaceActionBlockedMessage()
        return
    end
    frame:Hide()
    UpdateUIPanelPositions()
end

-- The World Map's one-off flow: maximized, it leaves the panel layout for its
-- maximizePoint; restored, it is a panel of its area again.
function MaximizeUIPanel(frame)
    world.maximizedPanel = frame
    frame:ClearAllPoints()
    frame:SetPoint(UIPanelWindows[frame:GetName()].maximizePoint)
end

function RestoreUIPanelArea(frame)
    world.maximizedPanel = nil
    UpdateUIPanelPositions(frame)
end

-- Timers -----------------------------------------------------------------------

C_Timer = {
    After = function(_, callback)
        table.insert(world.nextFrameCallbacks, callback)
    end,
    NewTimer = function(seconds, callback)
        local timer = { at = world.now + seconds, callback = callback }
        function timer:Cancel()
            self.cancelled = true
        end
        table.insert(world.timers, timer)
        return timer
    end,
    NewTicker = function(seconds, callback)
        local ticker = C_Timer.NewTimer(seconds, callback)
        ticker.interval = seconds
        return ticker
    end,
}

-- Console variables ------------------------------------------------------------
-- world.cvars holds string values by lower-case name: like the client, names
-- are case-insensitive, and only known CVars can be set. Setting one fires
-- CVAR_UPDATE at once (the client's handlers run synchronously), with the name
-- as given. world.combatCVarWrites lists the names set during combat.

world.cvars = {
    outlinemodeshowlooteffectwhendisabled = "0",
    graphicsquality = "5",
    softtargetinteract = "1",
    softtargetinteractrange = "10",
    softtargetinteractarc = "0",
    softtargetinteractonlyinrange = "1",
    softtargeticongameobject = "0",
    softtargeticoninteract = "1",
    softtargetnameplateinteract = "0",
    nameplateshowall = "0",
    nameplateshowenemies = "1",
    nameplateshowfriendlynpcs = "0",
    -- Secure action buttons act on a key press (SecureActionButtonOnClick).
    actionbuttonusekeydown = "1",
}
world.combatCVarWrites = {}

C_CVar = {
    GetCVar = function(name)
        return world.cvars[name:lower()]
    end,
    SetCVar = function(name, value)
        local key = name:lower()
        assert(world.cvars[key], "unknown cvar " .. name)
        value = tostring(value)
        world.cvars[key] = value
        if world.inCombat then
            table.insert(world.combatCVarWrites, name)
        end
        world:Fire("CVAR_UPDATE", name, value)
        if key:find("^softtarget") then
            world:QueueSoftInteractRefresh()
        end
    end,
}

-- Settings panel -----------------------------------------------------------------

local Setting = {}
Setting.__index = Setting

function Setting:SetValueChangedCallback(callback)
    self.callback = callback
end

function Setting:GetValue()
    if self.getValue then
        return self.getValue()
    end
    return self.tbl[self.key]
end

function Setting:SetValue(value)
    if self.setValue then
        -- Like Blizzard's, a proxy is only written when the value differs.
        if self.getValue() ~= value then
            self.setValue(value)
        end
    else
        self.tbl[self.key] = value
    end
    if self.callback then
        self.callback(self, value)
    end
end

function Setting:GetDefaultValue()
    return self.default
end

local Initializer = {}
Initializer.__index = Initializer

-- Like Blizzard's, the parent is kept in `parentInitializer`, which the settings
-- search reads outside the rows' secure calls (a value an addon wrote there
-- taints it); rows read it through GetParentInitializer.
function Initializer:SetParentInitializer(parent, predicate)
    self.parentInitializer = parent
    if predicate then
        self:AddModifyPredicate(predicate)
    end
end

function Initializer:GetParentInitializer()
    return self.parentInitializer
end

-- Like Blizzard's: one 15 px step when the parent is on the page, at any depth
-- (rows are always shown on their own page here).
function Initializer:GetIndent()
    return self:GetParentInitializer() and 15 or 0
end

function Initializer:AddModifyPredicate(predicate)
    self.predicate = predicate
end

-- Like Blizzard's: the row re-evaluates its state when one of these settings
-- (by variable, CVar or not) changes.
function Initializer:AddEvaluateStateCVar(variable)
    self.evaluateStateCVars = self.evaluateStateCVars or {}
    table.insert(self.evaluateStateCVars, variable)
end

local function NewCategory(name)
    local category = {
        name = name,
        items = {},
        GetID = function()
            return name
        end,
        GetName = function()
            return name
        end,
        GetCategorySet = function(self)
            return self.registered and Settings.CategorySet.AddOns or Settings.CategorySet.Game
        end,
    }
    table.insert(world.categories, category)
    local layout = {
        AddInitializer = function(_, initializer)
            table.insert(category.items, initializer)
        end,
    }
    return category, layout
end

local function AddInitializer(category, initializer)
    setmetatable(initializer, Initializer)
    table.insert(category.items, initializer)
    return initializer
end

local function NewSetting(variable, varType, fields)
    assert(not world.settings[variable], "duplicate setting variable " .. variable)
    assert(type(fields.name) == "string" and type(fields.default) == varType, "malformed setting " .. variable)
    local setting = setmetatable(fields, Setting)
    world.settings[variable] = setting
    return setting
end

MinimalSliderWithSteppersMixin = { Label = { Right = 3 } }

Settings = {
    VarType = { Boolean = "boolean", String = "string", Number = "number" },
    RegisterVerticalLayoutCategory = NewCategory,
    RegisterVerticalLayoutSubcategory = function(_, name)
        return NewCategory(name)
    end,
    CategorySet = { Game = 1, AddOns = 2 },
    -- Options' AddOns tab, after its Game tab (SettingsPanel:GetAllCategories).
    RegisterAddOnCategory = function(category)
        category.registered = true
        table.insert(world.settingsPages, category)
    end,
    RegisterAddOnSetting = function(_, variable, key, tbl, varType, name, default)
        if tbl[key] == nil then
            tbl[key] = default
        end
        return NewSetting(variable, varType, { key = key, tbl = tbl, name = name, default = default })
    end,
    -- A setting over get/set functions instead of a saved table (e.g. a Quick setup row).
    RegisterProxySetting = function(_, variable, varType, name, default, getValue, setValue)
        return NewSetting(
            variable,
            varType,
            { name = name, default = default, getValue = getValue, setValue = setValue }
        )
    end,
    -- Blizzard's builders: rows with Blizzard's templates, whose frames its own pages reuse.
    CreateCheckbox = function(category, setting, tooltip)
        return AddInitializer(
            category,
            { template = "SettingsCheckboxControlTemplate", setting = setting, tooltip = tooltip }
        )
    end,
    CreateDropdown = function(category, setting, getOptions, tooltip)
        return AddInitializer(category, {
            template = "SettingsDropdownControlTemplate",
            setting = setting,
            tooltip = tooltip,
            options = getOptions(),
        })
    end,
    CreateSliderOptions = function(minValue, maxValue, step)
        return {
            minValue = minValue,
            maxValue = maxValue,
            step = step,
            SetLabelFormatter = function(self, _, formatter)
                self.formatter = formatter
            end,
        }
    end,
    CreateSlider = function(category, setting, sliderOptions, tooltip)
        return AddInitializer(category, {
            template = "SettingsSliderControlTemplate",
            setting = setting,
            tooltip = tooltip,
            slider = sliderOptions,
        })
    end,
    -- A row with any template: created, then registered to the category. `options`
    -- is what the template's control reads: a function returning a dropdown's
    -- options (kept here as the options it returns at build time, and as
    -- `getOptions`, which the dropdown calls again each time it opens), or a
    -- slider's options.
    CreateControlInitializer = function(template, setting, options, tooltip)
        assert(template, "missing template")
        local initializer = { template = template, setting = setting, tooltip = tooltip }
        if type(options) == "function" then
            initializer.options = options()
            initializer.getOptions = options
        elseif options then
            initializer.slider = options
        end
        return setmetatable(initializer, Initializer)
    end,
    CreateSettingInitializerData = function(setting, options, tooltip)
        return { setting = setting, name = setting.name, options = options or {}, tooltip = tooltip }
    end,
    CreateSettingInitializer = function(template, data)
        assert(template, "missing template")
        return setmetatable(
            { template = template, setting = data.setting, tooltip = data.tooltip, data = data },
            Initializer
        )
    end,
    -- A row without a setting (headers, buttons): `data` is what its template reads.
    CreateElementInitializer = function(template, data)
        assert(template, "missing template")
        return setmetatable(
            { template = template, header = data.name, tooltip = data.tooltip, data = data },
            Initializer
        )
    end,
    RegisterInitializer = function(category, initializer)
        table.insert(category.items, initializer)
    end,
    -- Through C_SettingsUtil.OpenSettingsPanel, whose SETTINGS_PANEL_OPEN
    -- Blizzard's panel handles (Blizzard_SettingsPanel.lua): on that category,
    -- or where the player left it (world.openedSettings is then false).
    OpenToCategory = function(categoryID, scrollToElementName)
        world.openedSettings = categoryID or false
        world.openedSettingsRow = scrollToElementName
        SettingsPanel:Show()
    end,
    -- Options of a dropdown: radio buttons (Add), or checkboxes over a bit mask
    -- (AddCheckbox: value n is bit n - 1, see world:CheckSettingOption).
    CreateControlTextContainer = function()
        local data = {}
        return {
            Add = function(_, value, label, tooltip)
                local option = { value = value, label = label, tooltip = tooltip }
                table.insert(data, option)
                return option
            end,
            AddCheckbox = function(_, value, label, tooltip)
                local option = { value = value, label = label, tooltip = tooltip, checkbox = true }
                table.insert(data, option)
                return option
            end,
            GetData = function()
                return data
            end,
        }
    end,
}

function CreateSettingsListSectionHeaderInitializer(name, tooltip)
    return { template = "SettingsListSectionHeaderTemplate", header = name, tooltip = tooltip }
end

-- Items, bags and cursor ------------------------------------------------------------

Enum = {
    ModelLightType = { Point = 0, Directional = 1 },
    SpellBookSpellBank = { Player = 0, Pet = 1 },
    SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
    BagIndex = {
        Characterbanktab = -2,
        Backpack = 0,
        ReagentBag = 5,
        CharacterBankTab_1 = 6,
        CharacterBankTab_2 = 7,
        CharacterBankTab_3 = 8,
    },
    BankType = { Character = 0, Account = 2 },
    BagSlotFlags = { DisableAutoSort = 1, ClassEquipment = 2, ClassConsumables = 4, ExcludeJunkSell = 64 },
    ItemQuality = { Poor = 0 },
    TooltipDataType = { Item = 0, Spell = 1, Unit = 2, Object = 4 },
    TooltipDataLineType = {
        None = 0,
        Blank = 1,
        LearnableSpell = 6,
        SellPrice = 11,
        SpellName = 13,
        ItemBinding = 20,
        EquipSlot = 21,
        ItemName = 22,
        Separator = 23,
        ItemLevel = 31,
        SpellPassive = 33,
        SpellDescription = 34,
        FlavorText = 37,
        ItemSpellTriggerLearn = 38,
        ErrorLine = 41,
        DisabledLine = 42,
        UsageRequirement = 43,
        ItemSpellTriggerOnUse = 44,
        ItemSpellTriggerOnEquip = 45,
        ItemSpellTriggerOnProc = 46,
    },
    PowerType = { ComboPoints = 4 },
    CraftingReagentType = { Optional = 0, Basic = 1, Finishing = 2 },
    TradeskillRelativeDifficulty = { Optimal = 0, Medium = 1, Easy = 2, Trivial = 3 },
    QuestTag = { Group = 1, PvP = 41, Raid = 62, Dungeon = 81, Heroic = 85, Raid10 = 88, Raid25 = 89 },
    UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 },
    QuestClassification = {
        Important = 0,
        Legendary = 1,
        Campaign = 2,
        Calling = 3,
        Meta = 4,
        Recurring = 5,
        Questline = 6,
        Normal = 7,
        BonusObjective = 8,
        Threat = 9,
        WorldQuest = 10,
    },
    ItemClass = { Weapon = 2, Armor = 4, Projectile = 6, Questitem = 12, Miscellaneous = 15 },
    ItemWeaponSubclass = { Sword1H = 7, Dagger = 15, Fishingpole = 20 },
}
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5

local ItemLocationMixin = {}
ItemLocationMixin.__index = ItemLocationMixin

-- Like Blizzard's: IsValid asks DoesItemExist, which rejects a location that
-- is neither a bag slot nor an equipment slot (a buyback item's, seen in game).
function ItemLocationMixin:IsValid()
    return C_Item.DoesItemExist(self)
end

function ItemLocationMixin:HasAnyLocation()
    return self:IsBagAndSlot() or self:IsEquipmentSlot()
end

function ItemLocationMixin:IsBagAndSlot()
    return self.bagID ~= nil and self.slot ~= nil
end

function ItemLocationMixin:IsEquipmentSlot()
    return self.equipmentSlotIndex ~= nil
end

function ItemLocationMixin:GetBagAndSlot()
    return self.bagID, self.slot
end

ItemLocation = {}

function ItemLocation:CreateFromBagAndSlot(bagID, slot)
    return setmetatable({ bagID = bagID, slot = slot }, ItemLocationMixin)
end

-- Equipped items: world.equipped (see below).
function ItemLocation:CreateFromEquipmentSlot(equipmentSlotIndex)
    return setmetatable({ equipmentSlotIndex = equipmentSlotIndex }, ItemLocationMixin)
end

-- Bank bag slots: slot N of Characterbanktab holds the bag of bank tab N.
local function ItemAt(location)
    if location.equipmentSlotIndex then
        return world.equipped[location.equipmentSlotIndex]
    elseif location.bagID == Enum.BagIndex.Characterbanktab then
        return world.bankBags[location.slot]
    end
    local bag = world.bags[location.bagID]
    return bag and bag[location.slot]
end

local function ItemLink(guid)
    return "|cffffffff|Hitem:" .. guid .. "|h[" .. guid .. "]|h|r"
end

-- world.itemIcons[guid]: an item's icon (default: a made-up "Interface\Icons\<guid>").
world.itemIcons = {}
local function ItemIcon(guid)
    return world.itemIcons[guid] or "Interface\\Icons\\" .. guid
end

local function ItemQuality(guid)
    return world.quality[guid] or 2
end

-- Stacks: world.itemIDs[guid] (default: the GUID), world.counts[guid] (default
-- 1) and world.maxStacks[itemID] (default 1: not stackable).
local function ItemID(guid)
    return world.itemIDs[guid] or guid
end

local function StackCount(guid)
    return world.counts[guid] or 1
end

local function MaxStack(guid)
    return world.maxStacks[ItemID(guid)] or 1
end

C_Item = {
    DoesItemExist = function(location)
        assert(location:HasAnyLocation(), "Usage: local itemExists = C_Item.DoesItemExist(emptiableItemLocation)")
        return ItemAt(location) ~= nil
    end,
    GetItemGUID = ItemAt,
    GetItemLink = function(location)
        return ItemLink(ItemAt(location))
    end,
    GetItemIcon = function(location)
        return ItemIcon(ItemAt(location))
    end,
    GetItemQuality = function(location)
        return ItemQuality(ItemAt(location))
    end,
    GetItemMaxStackSize = function(location)
        return MaxStack(ItemAt(location))
    end,
    -- Bag type flags of the item (world.itemFamilies[itemID]), 0 for any bag.
    GetItemFamily = function(itemID)
        return world.itemFamilies[itemID] or 0
    end,
    -- Picks the item up by its ID, to put it in an action slot.
    PickupItem = function(itemID)
        world.cursorAction, world.cursorActionItem = itemID, true
        world:Fire("CURSOR_CHANGED")
    end,
    -- The bags (the reagent bag included); with includeBank, the bank's tabs
    -- too, open or not (the client knows what the bank holds away from it).
    GetItemCount = function(itemID, includeBank)
        local count = 0
        for bagID, bag in pairs(world.bags) do
            local isBag = bagID >= Enum.BagIndex.Backpack and bagID <= Enum.BagIndex.ReagentBag
            local isBank = bagID >= Enum.BagIndex.CharacterBankTab_1 and bagID <= Enum.BagIndex.CharacterBankTab_3
            if isBag or (isBank and includeBank) then
                for _, guid in pairs(bag) do
                    if ItemID(guid) == itemID then
                        count = count + StackCount(guid)
                    end
                end
            end
        end
        return count
    end,
    -- world.itemTypes[guid] = { itemType, itemSubType, equipLoc }; items are their own IDs.
    -- Items in world.questItems are of the quest class, those in
    -- world.weaponSubclasses weapons of that subclass, those in world.itemClasses
    -- of that class (Enum.ItemClass). Takes numeric item IDs too.
    GetItemInfoInstant = function(itemIDOrLink)
        local guid = type(itemIDOrLink) == "string" and itemIDOrLink:match("%[(.-)%]") or itemIDOrLink
        local itemType = world.itemTypes[guid] or { "Miscellaneous", "Other", "" }
        local classID = world.itemClasses[guid]
            or (world.questItems[guid] and Enum.ItemClass.Questitem or Enum.ItemClass.Miscellaneous)
        local subclassID = world.weaponSubclasses[guid]
        if subclassID then
            classID = Enum.ItemClass.Weapon
        end
        return guid, itemType[1], itemType[2], itemType[3], ItemIcon(guid), classID, subclassID or 0
    end,
    GetItemID = function(location)
        return ItemID(ItemAt(location))
    end,
    -- The location of the item with this GUID in the bags or bank, nil elsewhere.
    -- A buyback item (world.buyback[guid]) gets an invalid location, which
    -- IsBound rejects (seen in game; GetStackCount presumably too).
    GetItemLocation = function(guid)
        for bagID, bag in pairs(world.bags) do
            for slot = 1, BAG_SIZE do
                if bag[slot] == guid then
                    return ItemLocation:CreateFromBagAndSlot(bagID, slot)
                end
            end
        end
        if world.buyback[guid] then
            return setmetatable({}, ItemLocationMixin)
        end
    end,
    GetStackCount = function(location)
        assert(location:IsValid(), "Usage: local stackCount = C_Item.GetStackCount(itemLocation)")
        return StackCount(ItemAt(location))
    end,
    IsBound = function(location)
        assert(location:IsValid(), "Usage: local isBound = C_Item.IsBound(itemLocation)")
        return world.bound[ItemAt(location)] == true
    end,
    GetItemName = function(location)
        return ItemAt(location)
    end,
    -- Items are named after their ID; nothing for an item whose data hasn't loaded.
    GetItemNameByID = function(itemID)
        if not world.unloadedItems[itemID] then
            return itemID
        end
    end,
    GetItemIconByID = function(itemID)
        return ItemIcon(itemID)
    end,
    -- Only the sell price (11th return) is modelled: world.sellPrices[itemID], default 0.
    -- Nothing for an item whose data hasn't loaded yet (world.unloadedItems, see world:LoadItem).
    GetItemInfo = function(itemID)
        if world.unloadedItems[itemID] then
            return nil
        end
        return itemID, nil, nil, nil, nil, nil, nil, nil, nil, nil, world.sellPrices[itemID] or 0
    end,
}

-- Merchant ------------------------------------------------------------------------------------
-- The player has world.money copper. Selling an item removes it from the bag at once
-- (world.sold); the server credits its price later and fires PLAYER_MONEY.

local function SellItem(bagID, slot)
    local guid = world.bags[bagID][slot]
    table.insert(world.sold, guid)
    world.bags[bagID][slot] = nil
    local price = (world.sellPrices[ItemID(guid)] or 0) * StackCount(guid)
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world.money = world.money + price
        world:Fire("PLAYER_MONEY")
    end)
end

-- Blizzard's junk: poor quality items of the bags not excluded from Sell All Junk.
local function BlizzardJunkSlots()
    local slots = {}
    if not world.excludedFromJunkSell[0] then
        for slot = 1, BAG_SIZE do
            local guid = world.bags[0][slot]
            if guid and ItemQuality(guid) == Enum.ItemQuality.Poor then
                table.insert(slots, slot)
            end
        end
    end
    return slots
end

C_MerchantFrame = {
    IsSellAllJunkEnabled = function()
        return world.sellAllJunkEnabled
    end,
    GetNumJunkItems = function()
        return #BlizzardJunkSlots()
    end,
    -- Merchant items are their own item IDs and names (no name while unloaded).
    GetItemInfo = function(index)
        local itemID = world.merchantItems[index]
        return itemID and { name = not world.unloadedItems[itemID] and itemID or nil }
    end,
    -- Sells every poor-quality item of the bags not excluded from Sell All Junk.
    SellAllJunkItems = function()
        assert(MerchantFrame.shown, "SellAllJunkItems outside a merchant")
        world.sellAllJunkCalls = world.sellAllJunkCalls + 1
        for _, slot in ipairs(BlizzardJunkSlots()) do
            SellItem(0, slot)
        end
    end,
}

-- The merchant's items: world.merchantItems, a list of item IDs.
function GetMerchantNumItems()
    return #world.merchantItems
end

function GetMerchantItemID(index)
    return world.merchantItems[index]
end

function GetMoney()
    return world.money
end

-- Plain copper amounts are enough to compare messages.
function GetMoneyString(money)
    return tostring(money) .. "c"
end

-- A whole number with the client's thousands separator, as a string ("1,200").
function BreakUpLargeNumbers(number)
    local text = tostring(math.floor(number))
    local separated = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (separated:gsub("^,", ""))
end

function CanMerchantRepair()
    return MerchantFrame.shown and world.merchantCanRepair
end

function GetRepairAllCost()
    return world.repairCost, world.repairCost > 0
end

function CanGuildBankRepair()
    return world.guildRepair.allowed
end

function GetGuildBankWithdrawMoney()
    return world.guildRepair.withdrawLimit
end

-- world.repairs logs "guild <cost>" or "player <cost>". The player must afford it.
function RepairAllItems(guildBank)
    assert(CanMerchantRepair(), "RepairAllItems without a repair merchant")
    local cost = world.repairCost
    if guildBank then
        table.insert(world.repairs, "guild " .. cost)
    else
        assert(world.money >= cost, "RepairAllItems without enough money")
        world.money = world.money - cost
        table.insert(world.repairs, "player " .. cost)
    end
    world.repairCost = 0
    for _, durability in pairs(world.durability) do
        durability[1] = durability[2]
    end
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world:Fire("UPDATE_INVENTORY_DURABILITY")
    end)
end

-- Equipped items' durability: world.durability[inventory slot] = { current, maximum }.
function GetInventoryItemDurability(slot)
    local durability = world.durability[slot]
    if durability then
        return durability[1], durability[2]
    end
end

C_Texture = {
    GetAtlasInfo = function(atlas)
        local sizes = {
            ["QuestSharing-Padlock"] = { width = 24, height = 29 },
            ["bankslot-icon-lock"] = { width = 54, height = 54 },
            ["Skillbar_Fill_Flipbook_Poisons"] = { width = 1712, height = 1020 },
        }
        local info = sizes[atlas]
        if info then
            info.file = "Interface\\" .. atlas
            info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord = 0, 1, 0, 1
        end
        return info
    end,
}

C_Cursor = {
    GetCursorItem = function()
        return world.cursor
    end,
}

function CursorHasItem()
    return world.cursor ~= nil
end

function ClearCursor()
    world.cursor = nil
    world.cursorSplit = nil
    world.cursorAction = nil
    world.cursorActionItem = nil
    world:Fire("CURSOR_CHANGED")
end

function IsAltKeyDown()
    return world.alt
end

function IsShiftKeyDown()
    return world.shift == true
end

function IsControlKeyDown()
    return world.ctrl == true
end

local function IsBankTab(bagID)
    return bagID >= Enum.BagIndex.CharacterBankTab_1 and bagID <= Enum.BagIndex.CharacterBankTab_3
end

-- A drop the server confirms: the bag update follows SERVER_CONFIRM_SECONDS
-- later. The slots show the move at once, or with world.lateMoves only with
-- that update (measured: slots unlock before positions update, so a bag update
-- coming in between, e.g. the bank's own on opening, shows the old positions).
local function DeliverMove(apply)
    if not world.lateMoves then
        apply()
    end
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        if world.lateMoves then
            apply()
        end
        world:Fire("BAG_UPDATE_DELAYED")
    end)
end

C_Container = {
    GetContainerNumSlots = function(bagID)
        if not world.bags[bagID] or (IsBankTab(bagID) and not world.bankOpen) then
            return 0
        end
        return world.bagSizes[bagID] or BAG_SIZE
    end,
    GetContainerItemInfo = function(bagID, slot)
        if IsBankTab(bagID) and not world.bankOpen then
            return nil
        end
        local guid = world.bags[bagID][slot]
        return guid
            and {
                quality = ItemQuality(guid),
                hasNoValue = world.noValue[guid] == true,
                isLocked = false,
                isBound = world.bound[guid] == true,
                hyperlink = ItemLink(guid),
                itemName = guid,
                itemID = ItemID(guid),
                iconFileID = ItemIcon(guid),
                stackCount = StackCount(guid),
            }
    end,
    -- The item's cooldown (world.itemCooldowns: item ID -> when it ends) from
    -- now, else 0, 0, as the client gives it (enable a number).
    GetContainerItemCooldown = function(bagID, slot)
        local guid = world.bags[bagID][slot]
        local ends = guid and world.itemCooldowns[ItemID(guid)]
        if ends and world.now < ends then
            return world.now, ends - world.now, 1
        end
        return 0, 0, 1
    end,
    -- Items in world.startsQuest start that quest; active while it is in the log.
    GetContainerItemQuestInfo = function(bagID, slot)
        local guid = world.bags[bagID][slot]
        local itemID = guid and ItemID(guid)
        local questID = itemID and world.startsQuest[itemID]
        return {
            isQuestItem = itemID ~= nil and world.questItems[itemID] == true,
            questID = questID,
            isActive = questID ~= nil and C_QuestLog.GetLogIndexForQuestID(questID) ~= nil,
        }
    end,
    -- Free slots and the bag type flags of the bag (world.bagFamilies), 0 for a normal bag.
    GetContainerNumFreeSlots = function(bagID)
        local free = 0
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            if not world.bags[bagID][slot] then
                free = free + 1
            end
        end
        return free, world.bagFamilies[bagID] or 0
    end,
    -- Blizzard's bag search box calls this on every change.
    SetItemSearch = function(text)
        world.itemSearch = text
        world:Fire("INVENTORY_SEARCH_UPDATE")
    end,
    -- Empty cursor: pick up. Holding an item, onto its own slot: put it back.
    -- Onto the same item with room: merge up to the max stack, the rest stays in
    -- the source slot. Otherwise swap. Moves are confirmed by the server later.
    PickupContainerItem = function(bagID, slot)
        world.pickups = world.pickups + 1
        local from = world.cursor
        if not from then
            world.cursor = ItemLocation:CreateFromBagAndSlot(bagID, slot)
            world:Fire("CURSOR_CHANGED")
            return
        end
        -- A drop the client blocks (ADDON_ACTION_BLOCKED): the item stays on the cursor.
        if world.blockDrops then
            return
        end

        local split = world.cursorSplit
        if split then
            -- Onto an empty slot, or a stack of the same item with room for
            -- all of it; anything else is refused and keeps it on the cursor.
            local bags = world.bags
            local moving, target = bags[from.bagID][from.slot], bags[bagID][slot]
            if target then
                if ItemID(target) ~= ItemID(moving) or MaxStack(target) - StackCount(target) < split then
                    return
                end
            end
            world.cursor, world.cursorSplit = nil, nil
            DeliverMove(function()
                if target then
                    world.counts[target] = StackCount(target) + split
                else
                    local guid = moving
                    repeat
                        guid = guid .. "'"
                    until not world.itemIDs[guid]
                    world.itemIDs[guid] = ItemID(moving)
                    world.counts[guid] = split
                    bags[bagID][slot] = guid
                end
                world.counts[moving] = StackCount(moving) - split
            end)
            world:Fire("CURSOR_CHANGED")
            return
        end

        world.cursor = nil
        if from.bagID ~= bagID or from.slot ~= slot then
            local bags = world.bags
            local moving, target = bags[from.bagID][from.slot], bags[bagID][slot]
            DeliverMove(function()
                local room = target and ItemID(target) == ItemID(moving) and MaxStack(target) - StackCount(target) or 0
                if room > 0 then
                    local moved = math.min(room, StackCount(moving))
                    world.counts[target] = StackCount(target) + moved
                    if moved == StackCount(moving) then
                        bags[from.bagID][from.slot] = nil
                        world.counts[moving] = nil
                    else
                        world.counts[moving] = StackCount(moving) - moved
                    end
                else
                    bags[from.bagID][from.slot], bags[bagID][slot] = target, moving
                    table.insert(world.swapTimes, world.now)
                end
            end)
        end
        world:Fire("CURSOR_CHANGED")
    end,
    -- Picks up `count` of the stack (fewer than it holds): the next
    -- PickupContainerItem drops them (world.splits counts the splits).
    SplitContainerItem = function(bagID, slot, count)
        local guid = world.bags[bagID][slot]
        assert(not world.cursor and guid and count < StackCount(guid), "split of a stack with more than " .. count)
        world.splits = world.splits + 1
        world.cursor = ItemLocation:CreateFromBagAndSlot(bagID, slot)
        world.cursorSplit = count
        world:Fire("CURSOR_CHANGED")
    end,
    -- Only selling (merchant open) is modelled: the item leaves the bag.
    UseContainerItem = function(bagID, slot)
        assert(MerchantFrame.shown, "UseContainerItem outside a merchant")
        SellItem(bagID, slot)
    end,
    -- The bag menu's "exclude from Sell All Junk" option.
    GetBackpackSellJunkDisabled = function()
        return world.excludedFromJunkSell[0] == true
    end,
    GetBagSlotFlag = function(bagID, flag)
        if flag == Enum.BagSlotFlags.ExcludeJunkSell then
            return world.excludedFromJunkSell[bagID] == true
        end
        return world.bagFlags[bagID] ~= nil and world.bagFlags[bagID][flag] == true
    end,
    -- The backpack menu's "Ignore this bag" (cleanups).
    GetBackpackAutosortDisabled = function()
        return world.bagFlags[0] ~= nil and world.bagFlags[0][Enum.BagSlotFlags.DisableAutoSort] == true
    end,
    SortBags = function()
        world.sortRequested = true
    end,
    SortBank = function(bankType)
        table.insert(world.bankSorts, bankType)
    end,
    SortBankBags = NoOp,
    SortAccountBankBags = NoOp,
}

-- Quests ----------------------------------------------------------------------------------
-- world.questLog entries: { questID, title, distance (yards, nil = no location),
-- offContinent, onMap (true, or its position { x, y, mapID }: on that map only, or on any map
-- without mapID; 0.5, 0.5 on any map for true), waypoint (where the game sends the player
-- next: { x, y, mapID }, likewise), isMapIndicatorQuest,
-- isHeader, isHidden, isTask, isBounty, isWorldQuest,
-- tagID (Enum.QuestTag, nil = untagged),
-- objectives = { { text, finished, numFulfilled, numRequired }, ... } }.

local function FindQuest(questID)
    for _, quest in ipairs(world.questLog) do
        if quest.questID == questID then
            return quest
        end
    end
end

local function WatchIndex(questID)
    for index, watched in ipairs(world.watches) do
        if watched == questID then
            return index
        end
    end
end

Constants = { QuestWatchConsts = { MAX_QUEST_WATCHES = 25 } }

-- A quest's classification: the log's quest.classification, else Normal.
C_QuestInfoSystem = {
    GetQuestClassification = function(questID)
        for _, quest in ipairs(world.questLog) do
            if quest.questID == questID then
                return quest.classification or Enum.QuestClassification.Normal
            end
        end
        return Enum.QuestClassification.Normal
    end,
}

C_QuestLog = {
    -- Only the soft interact object is modelled (see Soft interact below).
    UnitIsRelatedToActiveQuest = function(unit)
        assert(unit == "softinteract", "only the soft interact object is modelled")
        return world.softInteract ~= nil and world.softInteract.quest == true
    end,
    GetNumQuestLogEntries = function()
        return #world.questLog, #world.questLog
    end,
    GetInfo = function(index)
        return world.questLog[index]
    end,
    -- Nil for a header (unmeasured: the client may return 0).
    GetQuestIDForLogIndex = function(index)
        local quest = world.questLog[index]
        return quest and not quest.isHeader and quest.questID or nil
    end,
    IsWorldQuest = function(questID)
        return FindQuest(questID).isWorldQuest == true
    end,
    -- Nil for an untagged quest. The tag name stands in for the client's localized one.
    GetQuestTagInfo = function(questID)
        local quest = FindQuest(questID)
        if quest and quest.tagID then
            return { tagID = quest.tagID, tagName = tostring(quest.tagID) }
        end
    end,
    -- Nothing in an instance, whatever the quest (measured in the Stockade).
    GetDistanceSqToQuest = function(questID)
        local quest = FindQuest(questID)
        if quest and quest.distance and not world.position.instanceID then
            return quest.distance * quest.distance, not quest.offContinent
        end
    end,
    -- Returns nothing while the client has no quest data for the map (seen
    -- after a zone change on a boat).
    GetQuestsOnMap = function(uiMapID)
        if world.mapQuestsUnavailable then
            return
        end
        local pois = {}
        for _, quest in ipairs(world.questLog) do
            local position = type(quest.onMap) == "table" and quest.onMap or { x = 0.5, y = 0.5 }
            if quest.onMap and (not position.mapID or position.mapID == uiMapID) then
                table.insert(pois, {
                    questID = quest.questID,
                    x = position.x,
                    y = position.y,
                    isMapIndicatorQuest = quest.isMapIndicatorQuest,
                })
            end
        end
        return pois
    end,
    GetQuestWatchType = function(questID)
        return WatchIndex(questID) and 0 or nil
    end,
    GetNumQuestWatches = function()
        return #world.watches
    end,
    GetQuestIDForQuestWatchIndex = function(index)
        return world.watches[index]
    end,
    -- Like the client, watch changes fire QUEST_WATCH_LIST_CHANGED synchronously,
    -- and a newly watched quest goes to the top of the list (measured in game).
    AddQuestWatch = function(questID)
        assert(not WatchIndex(questID), "quest already watched")
        assert(#world.watches < Constants.QuestWatchConsts.MAX_QUEST_WATCHES, "too many watches")
        table.insert(world.watches, 1, questID)
        world:Fire("QUEST_WATCH_LIST_CHANGED", questID, true)
        return true
    end,
    RemoveQuestWatch = function(questID)
        table.remove(world.watches, assert(WatchIndex(questID), "quest not watched"))
        world:Fire("QUEST_WATCH_LIST_CHANGED", questID, false)
        -- Blizzard's super tracking (Blizzard_QuestSuperTracking.lua) stops
        -- super-tracking a quest when it is untracked.
        if world.superTracked == questID then
            world.superTracked = 0
            world:Fire("SUPER_TRACKING_CHANGED")
        end
        return true
    end,
    SortQuestWatches = function()
        world.questSorts = world.questSorts + 1
    end,
    -- Nothing for a quest that isn't in the log or whose data hasn't loaded.
    GetQuestObjectives = function(questID)
        local quest = FindQuest(questID)
        return quest and quest.objectives
    end,
    GetTitleForQuestID = function(questID)
        local quest = FindQuest(questID)
        return quest and quest.title
    end,
    IsComplete = function(questID)
        local quest = FindQuest(questID)
        return quest and quest.isComplete or false
    end,
    GetLogIndexForQuestID = function(questID)
        for index, quest in ipairs(world.questLog) do
            if not quest.isHeader and quest.questID == questID then
                return index
            end
        end
    end,
    -- Quests in world.completedQuests; repeatable quests never are.
    IsQuestFlaggedCompleted = function(questID)
        return world.completedQuests[questID] == true
    end,
    -- The same quests, as a list (in no particular order).
    GetAllCompletedQuestIDs = function()
        local questIDs = {}
        for questID, completed in pairs(world.completedQuests) do
            if completed then
                table.insert(questIDs, questID)
            end
        end
        return questIDs
    end,
}

-- The quest window (world.questFrame = { questID, title, required = { itemIDs } }):
-- what the NPC shows, details or turn-in progress.
function GetQuestID()
    return world.questFrame and world.questFrame.questID or 0
end

function GetTitleText()
    return world.questFrame and world.questFrame.title or ""
end

function GetNumQuestItems()
    return world.questFrame and #(world.questFrame.required or {}) or 0
end

function GetQuestItemLink(itemType, index)
    assert(itemType == "required", "only required items are modelled")
    local itemID = world.questFrame.required[index]
    return itemID and ItemLink(itemID)
end

-- A quest of the log's description and objectives' summary (quest.description,
-- quest.objectivesText), by its log index, as the game's tooltips read them.
function GetQuestLogQuestText(logIndex)
    local quest = world.questLog[logIndex]
    if quest and not quest.isHeader then
        return quest.description or "", quest.objectivesText or ""
    end
end

function GetQuestLink(questID)
    local quest = FindQuest(questID)
    if quest and quest.title then
        return ("|cffffff00|Hquest:%d:10|h[%s]|h|r"):format(questID, quest.title)
    end
end

-- Group and chat ----------------------------------------------------------------------------

LE_PARTY_CATEGORY_HOME = 1
LE_PARTY_CATEGORY_INSTANCE = 2

function IsInGuild()
    return world.inGuild == true
end

-- world.guildMembers: the names of the guild's other members.
world.guildMembers = {}

C_GuildInfo = {
    MemberExistsByName = function(name)
        return world.inGuild == true and tContains(world.guildMembers, name)
    end,
}

function IsInGroup(category)
    if category == LE_PARTY_CATEGORY_HOME then
        return world.party
    elseif category == LE_PARTY_CATEGORY_INSTANCE then
        return world.instanceGroup
    end
    return world.party or world.instanceGroup
end

-- "Name-Realm" -> "Name" for players of the player's realm.
function Ambiguate(fullName, context)
    assert(context == "none", "only the none context is modelled")
    local name, realm = fullName:match("^(.-)%-(.+)$")
    if name and realm == world.player.realm then
        return name
    end
    return fullName
end

C_ChatInfo = {
    SendChatMessage = function(message, chatType)
        assert(#message <= 255, "chat message too long")
        assert(not message:find("|4"), "chat refuses grammar codes")
        table.insert(world.sentChat, { message = message, chatType = chatType })
    end,
}

-- Bubbles shown with the player's chat bubble options.
C_ChatBubbles = {
    GetAllChatBubbles = function(includeForbidden)
        local bubbles = {}
        for _, bubble in ipairs(world.chatBubbles) do
            if includeForbidden or not bubble.forbidden then
                table.insert(bubbles, bubble)
            end
        end
        return bubbles
    end,
}

function GetTime()
    return world.now
end

-- world.chatFilters[event] = { filter, ... }, in registration order, without duplicates.
ChatFrameUtil = {
    AddMessageEventFilter = function(event, filter)
        world.chatFilters[event] = world.chatFilters[event] or {}
        if not tContains(world.chatFilters[event], filter) then
            table.insert(world.chatFilters[event], filter)
        end
    end,
    RemoveMessageEventFilter = function(event, filter)
        local filters = world.chatFilters[event] or {}
        for index = #filters, 1, -1 do
            if filters[index] == filter then
                table.remove(filters, index)
            end
        end
    end,
}

-- The others in the party are world.partyMembers ({ name, surname, guid,
-- leader }); world.groupLeader is "player" when the player leads. Invites the
-- player sends go to world.invites. An invite received (world:ReceiveInvite) is
-- world.pendingInvite until joined or declined; AcceptGroup joins after
-- SERVER_CONFIRM_SECONDS (world.acceptedInvite), DeclineGroup drops it
-- (world.declinedInvite). world.leftGroups counts the groups left;
-- world.lfgListed: listed in the group finder.

world.invites = {}
world.leftGroups = 0
world.lfgListed = false

function IsInRaid()
    return false
end

function UnitIsGroupLeader(unit)
    if unit == "player" then
        return world.party and world.groupLeader == "player"
    end
    local index = unit:match("^party(%d)$")
    local member = index and world.partyMembers[tonumber(index)]
    return member ~= nil and member.leader == true
end

-- The party's other members (party1 to partyN).
function GetNumSubgroupMembers()
    return world.party and #world.partyMembers or 0
end

function GetNumGroupMembers()
    return world.party and #world.partyMembers + 1 or 0
end

local function MemberOf(fullName, leader)
    local name, surname = fullName:match("^(%S+) (.+)$")
    return { name = name or fullName, surname = surname, guid = "Player-1-" .. fullName, leader = leader }
end

local joinTimer

function AcceptGroup()
    local inviter = assert(world.pendingInvite, "no invite to accept")
    world.acceptedInvite = inviter
    joinTimer = C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world:JoinGroup(inviter)
    end)
end

function DeclineGroup()
    world.declinedInvite = world.pendingInvite
    world.pendingInvite = nil
    if joinTimer then
        joinTimer:Cancel()
        joinTimer = nil
    end
end

C_LFGList = {
    HasActiveEntryInfo = function()
        return world.lfgListed
    end,
}

-- Bank -----------------------------------------------------------------------------------

C_Bank = {
    CanViewBank = function(bankType)
        return world.bankOpen and bankType == Enum.BankType.Character
    end,
    -- Index N is bank tab N; tabs 2 and up are the bank bag slots.
    FetchPurchasedBankTabData = function(bankType)
        assert(bankType == Enum.BankType.Character, "only the character bank is modelled")
        local tabs = {}
        for index, bagID in ipairs(world.bankTabs) do
            tabs[index] = { ID = bagID, bankType = bankType }
        end
        return tabs
    end,
    FetchMaxNumBankTabs = function()
        return world.maxBankTabs
    end,
}

-- Player ----------------------------------------------------------------------------------

local function UnitGUIDOf(unit)
    if unit == "player" then
        return world.player.guid
    elseif unit == "target" then
        return world.target
    elseif unit == "mouseover" then
        return world.mouseover
    elseif unit == "softinteract" then
        return world.softInteract and world.softInteract.guid
    end
    local partyIndex = unit:match("^party(%d)$")
    if partyIndex then
        local member = world.partyMembers[tonumber(partyIndex)]
        return member and member.guid
    end
    local namePlate = assert(unit:match("^nameplate%d+$"), "unknown unit " .. unit) and world.namePlates[unit]
    return namePlate and namePlate.guid
end

function UnitGUID(unit)
    local guid = UnitGUIDOf(unit)
    if guid and world.secretIdentities[guid] then
        return world:Secret(guid)
    end
    return guid
end

-- The player, a party member (name, then surname, like Forever's), or the
-- trade partner ("NPC": name, and realm when not the player's).
function UnitName(unit)
    local partyIndex = unit:match("^party(%d)$")
    if partyIndex then
        local member = world.partyMembers[tonumber(partyIndex)]
        if member then
            return member.name, member.surname
        end
        return nil
    end
    if unit == "NPC" then
        local partner = world.tradePartner
        if partner then
            return partner.name, partner.realm
        end
        return nil
    end
    return world.player.name, world.player.surname
end

-- Base, positive and negative buffs: secret in combat, like Forever's.
function UnitAttackPower(unit)
    assert(unit == "player", "only the player's attack power is modelled")
    if world.inCombat then
        return world:Secret(world.player.attackPower), world:Secret(0), world:Secret(0)
    end
    return world.player.attackPower, 0, 0
end

-- Weapon damage (attack power included), speed and critical strike chance:
-- secret in combat, like Forever's (measured).
local function SecretInCombat(...)
    if not world.inCombat then
        return ...
    end
    local values = { ... }
    for index = 1, select("#", ...) do
        if values[index] ~= nil then
            values[index] = world:Secret(values[index])
        end
    end
    return unpack(values, 1, select("#", ...))
end

function UnitDamage(unit)
    assert(unit == "player", "only the player's damage is modelled")
    local main, off = world.player.weapons.main or {}, world.player.weapons.off or {}
    return SecretInCombat(main.low or 0, main.high or 0, off.low or 0, off.high or 0, 0, 0, 1)
end

-- No off hand speed without an off hand weapon.
function UnitAttackSpeed(unit)
    assert(unit == "player", "only the player's speed is modelled")
    local main, off = world.player.weapons.main or {}, world.player.weapons.off or {}
    return SecretInCombat(main.speed or 2, off.speed)
end

function GetCritChance()
    return SecretInCombat(world.player.critChance)
end

-- Equips a weapon in `hand` ("main", "off"), out of combat: its damage
-- (attack power included) and speed as the client reports them, a dagger
-- unless `subclass` (Enum.ItemWeaponSubclass) says otherwise.
function world:SetWeapon(hand, low, high, speed, subclass)
    assert(not self.inCombat, "modelled out of combat only")
    self.player.weapons[hand] = { low = low, high = high, speed = speed }
    local guid = "WEAPON_" .. hand
    self.weaponSubclasses[guid] = subclass or Enum.ItemWeaponSubclass.Dagger
    self.equipped[hand == "main" and INVSLOT_MAINHAND or INVSLOT_OFFHAND] = guid
end

function world:SetCritChance(percent)
    assert(not self.inCombat, "modelled out of combat only")
    self.player.critChance = percent
end

-- Spell power by school (2 holy to 7 arcane): secret in combat, like attack power.
function GetSpellBonusDamage(school)
    assert(school >= 2 and school <= 7, "no spell power for school " .. tostring(school))
    local power = world.player.spellPower[school] or 0
    return world.inCombat and world:Secret(power) or power
end

function world:SetSpellPower(school, power)
    assert(not self.inCombat, "modelled out of combat only")
    self.player.spellPower[school] = power
end

-- The talent tree (traits, like Forever's): world.player.talents, talent spell ID -> rank.
C_ClassTalents = {
    GetActiveConfigID = function()
        return 1
    end,
}

-- Every talent is a node of tree 1, its entry and definition numbered like it.
local function TalentNodes()
    local spellIDs = {}
    for spellID in pairs(world.player.talents) do
        table.insert(spellIDs, spellID)
    end
    table.sort(spellIDs)
    return spellIDs
end

C_Traits = {
    GetConfigInfo = function(configID)
        return configID == 1 and { treeIDs = { 1 } } or nil
    end,
    GetTreeNodes = function()
        local nodes = {}
        for index in ipairs(TalentNodes()) do
            nodes[index] = index
        end
        return nodes
    end,
    GetNodeInfo = function(_, nodeID)
        local spellID = TalentNodes()[nodeID]
        return { currentRank = world.player.talents[spellID], activeEntry = { entryID = nodeID } }
    end,
    GetEntryInfo = function(_, entryID)
        return { definitionID = entryID }
    end,
    GetDefinitionInfo = function(definitionID)
        return { spellID = TalentNodes()[definitionID] }
    end,
}

-- Learns a talent rank, out of combat like the client allows.
function world:LearnTalent(spellID, rank)
    assert(not self.inCombat, "talents don't change in combat")
    self.player.talents[spellID] = rank
    self:Fire("TRAIT_CONFIG_UPDATED", 1)
end

-- Out of combat like the client allows (gear, buffs).
function world:SetAttackPower(attackPower)
    assert(not self.inCombat, "modelled out of combat only")
    self.player.attackPower = attackPower
    self:Fire("UNIT_ATTACK_POWER", "player")
end

local CLASS_IDS =
    { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }

-- NPCs (by GUID) have a class like players (most are warriors), a level (the
-- player's unless set) and a classification.
world.npcClasses = {}
world.npcLevels = {}
world.npcClassifications = {}

-- An NPC's class, by its class file ("MAGE").
function world:SetNPCClass(guid, class)
    self.npcClasses[guid] = class
end

-- An NPC's level: -1 for a hidden one ("??").
function world:SetNPCLevel(guid, level)
    self.npcLevels[guid] = level
end

function world:SetNPCClassification(guid, classification)
    self.npcClassifications[guid] = classification
end

-- The player's class, or an NPC's: name (lowercase here), file and ID.
function UnitClass(unit)
    local class = world.player.class
    if unit and unit ~= "player" then
        local guid = UnitGUIDOf(unit)
        if not guid then
            return nil
        end
        class = world.npcClasses[guid] or "WARRIOR"
    end
    return class:lower(), class, CLASS_IDS[class]
end

-- The races players can be, by race ID (bit raceID - 1 of quests' race
-- masks): their file and their name in each language. Forever's Skyborne
-- (33) is the Alliance's own.
local RACES = {
    [1] = { file = "Human", enUS = "Human", frFR = "Humain" },
    [2] = { file = "Orc", enUS = "Orc", frFR = "Orc" },
    [3] = { file = "Dwarf", enUS = "Dwarf", frFR = "Nain" },
    [4] = { file = "NightElf", enUS = "Night Elf", frFR = "Elfe de la nuit" },
    [5] = { file = "Scourge", enUS = "Undead", frFR = "Mort-vivant" },
    [6] = { file = "Tauren", enUS = "Tauren", frFR = "Tauren" },
    [7] = { file = "Gnome", enUS = "Gnome", frFR = "Gnome" },
    [8] = { file = "Troll", enUS = "Troll", frFR = "Troll" },
    [33] = { file = "Skyborne", enUS = "Skyborne", frFR = "Céleste" },
}

-- The player's race: its name, file and ID (only the player is modelled).
function UnitRace(unit)
    assert(unit == "player", "only the player's race is modelled")
    for raceID, race in pairs(RACES) do
        if race.file == world.player.race then
            return race[TEST_LOCALE], race.file, raceID
        end
    end
end

-- The game's quest difficulty colors (GetQuestDifficultyColor) turn grey
-- this many levels below the player's.
function UnitQuestTrivialLevelRange(unit)
    assert(unit == "player", "only the player is modelled")
    return 8
end

function UnitLevel(unit)
    assert(not issecretvalue(unit), "secret values are only allowed during untainted execution")
    if unit == "mouseover" then
        return assert(world.mouseoverLevel, "no unit under the mouse")
    elseif unit == "player" then
        return world.player.level
    end
    local guid = UnitGUIDOf(unit)
    if not guid then
        return 0
    end
    return world.npcLevels[guid] or world.player.level
end

function UnitClassification(unit)
    local guid = UnitGUIDOf(unit)
    return guid and (world.npcClassifications[guid] or "normal") or ""
end

-- Forever's client gave its realms' internal names ("CAMWOWEU5Realm8PvP") until
-- November 2026 and an empty string since (seen in saved variables: the same
-- character, saved with one, then the other); the realm's ID is still in the
-- player's GUID. Tests of what depends on it set world.player.realm = "".
function GetNormalizedRealmName()
    return world.player.realm
end

function UnitFactionGroup(unit)
    assert(unit == "player", "only the player is modelled")
    return world.player.faction, world.player.faction
end

-- Whole seconds, moving with the clock.
function GetServerTime()
    return 1700000000 + math.floor(world.now)
end

-- world.playerControlled[guid]: a creature the player controls (a pet).
world.playerControlled = {}

-- Units the fake client doesn't model (focus, pet...) don't exist.
function UnitExists(unit)
    local modelled = unit == "player"
        or unit == "target"
        or unit == "mouseover"
        or unit:match("^party%d$")
        or unit:match("^nameplate%d+$")
    return modelled and (unit == "player" or UnitGUIDOf(unit) ~= nil) or false
end

-- The player, party members and units with a player GUID.
function UnitIsPlayer(unit)
    local guid = UnitGUIDOf(unit)
    return unit == "player" or unit:match("^party%d$") ~= nil or (guid ~= nil and guid:find("^Player") ~= nil)
end

function UnitPlayerControlled(unit)
    local guid = UnitGUIDOf(unit)
    return guid ~= nil and (world.playerControlled[guid] == true or guid:find("^Player") ~= nil)
end

-- Target, combo points and nameplates ---------------------------------------------------

local COMBO_POINT_CLASSES = { ROGUE = true, DRUID = true }

function UnitPowerMax(unit, powerType)
    assert(unit == "player" and powerType == Enum.PowerType.ComboPoints, "only combo points are modelled")
    return COMBO_POINT_CLASSES[world.player.class] and 5 or 0
end

local function NamePlateToken(guid)
    for token, namePlate in pairs(world.namePlates) do
        if namePlate.guid == guid then
            return token
        end
    end
end

-- The shown nameplate of a nameplate token ("nameplate1"), of the target (nil
-- while it has none), or of the soft interact object: nil while it has none,
-- or when world.softInteractPlateByUnit is false (then only its nameplate
-- token finds it).
local function NamePlateOf(unit)
    if unit == "target" then
        local token = world.target and NamePlateToken(world.target)
        return token and world.namePlates[token]
    elseif unit == "softinteract" then
        local object = world.softInteract
        local token = object and world.softInteractPlateByUnit ~= false and NamePlateToken(object.guid)
        return token and world.namePlates[token]
    end
    return assert(unit:match("^nameplate%d+$") and world.namePlates[unit], "unknown unit " .. unit)
end

function GetComboPoints(unit, target)
    assert(unit == "player", "only the player's points are modelled")
    if target == "target" then
        return world.comboPoints[world.target] or 0
    end
    return world.comboPoints[NamePlateOf(target).guid] or 0
end

-- Status bars keep their value within their range, like the client's. They
-- take secret values (addon code included); once given one, the bar's values
-- read back secret (its BarValue aspect).
function StatusBar:SetMinMaxValues(min, max)
    self.secret = self.secret or issecretvalue(min) or issecretvalue(max)
    self.minValue, self.maxValue = world:Reveal(min), world:Reveal(max)
    if self.value then
        self.value = math.max(self.minValue, math.min(self.maxValue, self.value))
    end
end

local function BarValue(bar, value)
    return bar.secret and world:Secret(value) or value
end

function StatusBar:GetMinMaxValues()
    return BarValue(self, self.minValue or 0), BarValue(self, self.maxValue or 1)
end

function StatusBar:SetValue(value)
    self.secret = self.secret or issecretvalue(value)
    self.value = math.max(self.minValue or 0, math.min(self.maxValue or 1, world:Reveal(value)))
end

function StatusBar:GetValue()
    return BarValue(self, self.value or 0)
end

function StatusBar:GetStatusBarTexture()
    self.statusBarTexture = self.statusBarTexture or self:CreateTexture()
    return self.statusBarTexture
end

-- A file or an atlas (a name without path separators, like Blizzard's mana
-- bars give it).
function StatusBar:SetStatusBarTexture(texture)
    if type(texture) == "string" and not texture:find("[\\/]") then
        self:GetStatusBarTexture():SetAtlas(texture)
    else
        self:GetStatusBarTexture():SetTexture(texture)
    end
end

function StatusBar:SetStatusBarColor(r, g, b, a)
    self.statusBarColor = { r, g, b, a }
end

function StatusBar:GetStatusBarColor()
    return unpack(self.statusBarColor or { 1, 1, 1, 1 })
end

function StatusBar:SetReverseFill(reverse)
    self.reverseFill = reverse
end

-- The target frame: the parts around its health bar.
TargetFrame = CreateFrame("Frame", "TargetFrame", UIParent)
do
    local content = CreateFrame("Frame", nil, TargetFrame)
    local main = CreateFrame("Frame", nil, content)
    local healthBars = CreateFrame("Frame", nil, main)
    -- Its health text is on the container, in the OVERLAY layer.
    healthBars.HealthBar = CreateFrame("StatusBar", nil, healthBars)
    healthBars.HealthBar:SetSize(126, 20)
    healthBars.HealthBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    healthBars.HealthBar:GetStatusBarTexture():SetDrawLayer("BACKGROUND", 0)
    healthBars.HealthBarMask = healthBars:CreateTexture()
    main.HealthBarsContainer = healthBars
    content.TargetFrameContentMain = main
    TargetFrame.TargetFrameContent = content
end

-- A unit's health, { current, max }: full at 100 unless set.
local function HealthOf(guid)
    return world.health[guid] or { current = 100, max = 100 }
end

-- Health is secret at all times on Forever, its bars' values with it.
local function ShowHealth(bar, guid)
    local health = HealthOf(guid)
    bar:SetMinMaxValues(0, world:Secret(health.max))
    bar:SetValue(world:Secret(health.current))
end

-- The health bars showing the unit: the target frame's, its nameplate's.
local function UpdateHealthBars(guid)
    if guid and world.target == guid then
        ShowHealth(TargetFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar, guid)
    end
    for _, namePlate in pairs(world.namePlates) do
        if namePlate.guid == guid then
            ShowHealth(namePlate.frame.UnitFrame.HealthBarsContainer.healthBar, guid)
        end
    end
end

function world:SetHealth(guid, current, max)
    self.health[guid] = { current = current, max = max or HealthOf(guid).max }
    UpdateHealthBars(guid)
end

function world:Kill(guid)
    self.dead[guid] = true
    self:SetHealth(guid, 0)
end

function UnitIsDead(unit)
    local guid = world:Reveal(UnitGUID(unit))
    return guid ~= nil and world.dead[guid] == true
end

-- The player's auras on units (readable out of combat only), by unit GUID
-- then spell name: { duration, expirationTime }.
function world:SetAura(guid, spellID, duration, expirationTime)
    local name = C_Spell.GetSpellName(spellID)
    self.auras[guid] = self.auras[guid] or {}
    self.auras[guid][name] = { name = name, duration = duration, expirationTime = expirationTime }
    self:Fire("UNIT_AURA", "target")
end

function world:RemoveAura(guid, spellID)
    (self.auras[guid] or {})[C_Spell.GetSpellName(spellID)] = nil
    self:Fire("UNIT_AURA", "target")
end

C_Secrets = {
    ShouldAurasBeSecret = function()
        return world.inCombat
    end,
}

C_UnitAuras = {
    -- Like the client's, nothing while auras are secret (RequiresNonSecretAura;
    -- GetAuraDataByIndex errors instead, unused).
    GetAuraDataBySpellName = function(unit, name, filter)
        assert(filter == "HARMFUL|PLAYER", "only the player's debuffs are modelled")
        if world.inCombat then
            return nil
        end
        local guid = world:Reveal(UnitGUID(unit))
        return guid and (world.auras[guid] or {})[name]
    end,
}

-- The target frame's health bar, and a nameplate's (its unit frame's).
function world:TargetHealthBar()
    return TargetFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar
end

function world:NamePlateHealthBar(plate)
    return plate.UnitFrame.HealthBarsContainer.healthBar
end

-- What a status bar drawn over the health bar's fill shows, or nil without
-- one: { value, range (its max), fromLeft, overFill (anchored to the fill's
-- corners), underText (on the bar's frame level, its fill drawn above the
-- bar's but below the OVERLAY layer of the health text), art (the animated
-- texture on it) and flare (the one at its end), when shown, color
-- ({ r, g, b, a }), fill (its fill texture), inner (a status bar shown inside
-- it, if any: { value, fromLeft, color, fill, marker and flash (the textures on
-- it, the lowest first), aboveFill (the marker drawn above the outer bar's
-- fill) }) }, secrets revealed.
function world:HealthBarOverlay(healthBar)
    for _, frame in ipairs(self.frames) do
        if frame.parent == healthBar and frame.frameType == "StatusBar" and frame:IsVisible() then
            local fill = healthBar:GetStatusBarTexture()
            local topLeft, topLeftTo = frame:GetPoint(1)
            local bottomRight, bottomRightTo = frame:GetPoint(2)
            local barLayer, barSubLevel = fill:GetDrawLayer()
            local layer, subLevel = frame:GetStatusBarTexture():GetDrawLayer()
            local art, flare
            for _, texture in ipairs(self.textures) do
                if texture.owner == frame and texture:IsShown() then
                    if texture.texCoord then
                        art = texture
                    elseif texture.atlas == "Skillbar_Flare_Poisons" then
                        flare = texture
                    end
                end
            end
            local inner
            for _, child in ipairs(self.frames) do
                if child.parent == frame and child.frameType == "StatusBar" and child:IsVisible() then
                    local textures = {}
                    for _, texture in ipairs(self.textures) do
                        if texture.owner == child and texture ~= child:GetStatusBarTexture() then
                            table.insert(textures, texture)
                        end
                    end
                    table.sort(textures, function(a, b)
                        return select(2, a:GetDrawLayer()) < select(2, b:GetDrawLayer())
                    end)
                    local innerLayer, innerSubLevel = textures[1]:GetDrawLayer()
                    inner = {
                        value = self:Reveal(child:GetValue()),
                        fromLeft = not child.reverseFill,
                        color = child.statusBarColor,
                        fill = child:GetStatusBarTexture(),
                        marker = textures[1],
                        flash = textures[2],
                        aboveFill = innerLayer == layer and innerSubLevel > subLevel,
                    }
                end
            end
            return {
                value = self:Reveal(frame:GetValue()),
                color = frame.statusBarColor,
                fill = frame:GetStatusBarTexture(),
                inner = inner,
                range = self:Reveal(select(2, frame:GetMinMaxValues())),
                fromLeft = not frame.reverseFill,
                overFill = topLeft == "TOPLEFT"
                    and topLeftTo == fill
                    and bottomRight == "BOTTOMRIGHT"
                    and bottomRightTo == fill,
                underText = frame.usingParentLevel == true
                    and layer == barLayer
                    and subLevel > barSubLevel
                    and layer ~= "OVERLAY",
                art = art,
                flare = flare,
            }
        end
    end
end

C_NamePlate = {
    GetNamePlateForUnit = function(unit)
        local namePlate = NamePlateOf(unit)
        return namePlate and namePlate.frame
    end,
    GetNamePlates = function()
        local frames = {}
        for _, namePlate in pairs(world.namePlates) do
            table.insert(frames, namePlate.frame)
        end
        return frames
    end,
}

-- Soft interact -------------------------------------------------------------------------
-- world.nearbyObject: what the Interact Key would act on, set with
-- world:SoftInteract({ guid, gameObject (default true; false for an NPC),
-- cursor ("Mine", "GatherHerbs", "Quest", "LootAll", ...), unable (the cursor's
-- "Unable" variant: can't use it now), inRange, quest }) or nil.
-- Like the client, the game picks it as the "softinteract" unit
-- (world.softInteract) only while SoftTargetInteract allows the keyboard (2 or
-- 3), and gives it a nameplate while SoftTargetNameplateInteract is on (a world
-- object only with SoftTargetIconGameObject on too). The game picks again at
-- once when the player moves, and on the next frame after a soft target CVar
-- changes; nameplates follow on the next frame.

-- The soft interact object, or a nameplate's unit.
function UnitIsGameObject(unit)
    if unit == "softinteract" then
        return world.softInteract ~= nil and world.softInteract.gameObject
    end
    local namePlate = world.namePlates[unit]
    return namePlate ~= nil and namePlate.gameObject
end

function UnitIsInInteractRange(unit)
    assert(unit == "softinteract" and world.softInteract, "only the soft interact object is modelled")
    return world.softInteract.inRange == true
end

-- Cursor files have file IDs, like the client's (GetTexture returns the ID).
local fileIDs, fileCount = {}, 0
function GetFileIDFromPath(path)
    local key = path:lower()
    if not fileIDs[key] then
        fileCount = fileCount + 1
        fileIDs[key] = 100000 + fileCount
    end
    return fileIDs[key]
end

-- The cursor the object shows on mouseover: by file ID, or by atlas when
-- world.cursorAtlases is set ("Cursor_Crosshair_UnableMine_64"; then
-- GetTexture gives no cursor file).
function SetUnitCursorTexture(texture, unit)
    assert(unit == "softinteract", "only the soft interact object is modelled")
    local object = world.softInteract
    if not object then
        return false
    end
    local name = (object.unable and "Unable" or "") .. object.cursor
    if world.cursorAtlases then
        texture:SetTexture(nil)
        texture:SetAtlas("Cursor_Crosshair_" .. name .. "_64")
    else
        texture:SetTexture(GetFileIDFromPath("Interface\\Cursor\\" .. name))
    end
    return true
end

local function PickSoftInteract()
    local enabled = world.cvars.softtargetinteract == "2" or world.cvars.softtargetinteract == "3"
    local old, new = world.softInteract, enabled and world.nearbyObject or nil
    if old == new then
        return
    end
    if old and NamePlateToken(old.guid) then
        world:HideNamePlate(old.guid)
    end
    world.softInteract = new
    world:Fire("PLAYER_SOFT_INTERACT_CHANGED", old and old.guid, new and new.guid)
end

local function UpdateSoftInteractNamePlate()
    local object = world.softInteract
    local shown = object and NamePlateToken(object.guid)
    local wanted = object ~= nil
        and world.cvars.softtargetnameplateinteract ~= "0"
        and (not object.gameObject or world.cvars.softtargeticongameobject ~= "0")
    if wanted and not shown then
        world:ShowNamePlate(object.guid, object.gameObject)
    elseif shown and not wanted then
        world:HideNamePlate(object.guid)
    end
end

local softInteractRefreshQueued = false
function world:QueueSoftInteractRefresh()
    if softInteractRefreshQueued then
        return
    end
    softInteractRefreshQueued = true
    table.insert(self.nextFrameCallbacks, function()
        softInteractRefreshQueued = false
        PickSoftInteract()
        UpdateSoftInteractNamePlate()
    end)
end

local objectCount = 0
function world:SoftInteract(object)
    if object then
        objectCount = objectCount + 1
        object.guid = object.guid or ("GameObject-0-" .. objectCount)
        object.gameObject = object.gameObject ~= false
    end
    self.nearbyObject = object
    PickSoftInteract()
    self:QueueSoftInteractRefresh()
end

C_SuperTrack = {
    GetSuperTrackedQuestID = function()
        return world.superTracked
    end,
    -- Blizzard's super tracking (Blizzard_QuestSuperTracking.lua) passes the event on to its EventRegistry callbacks.
    SetSuperTrackedQuestID = function(questID)
        world.superTracked = questID
        world:Fire("SUPER_TRACKING_CHANGED")
        EventRegistry:TriggerEvent("Supertracking.OnChanged")
    end,
    -- (the client fires SUPER_TRACKING_CHANGED on a change)
    SetSuperTrackedUserWaypoint = function(superTracked)
        local changed = (world.superTrackingWaypoint == true) ~= superTracked
        world.superTrackingWaypoint = superTracked
        if changed then
            world:Fire("SUPER_TRACKING_CHANGED")
        end
    end,
    IsSuperTrackingUserWaypoint = function()
        return world.superTrackingWaypoint == true
    end,
}

-- Maps are MAP_SIZE yards squares whose top left corner is the world origin of
-- their continent: map 1 is on continent 0, map 2 on continent 1.
local MAP_SIZE = 1000
local MAP_CONTINENTS = { [1] = 0, [2] = 1 }

-- The map tree under Azeroth (947): a zone on each continent, a dungeon, which
-- can't hold a pin, and Northshire, a starting area inside Elwynn Forest with its
-- own map. The player is on map 1 or 2 by continent, on 4 inside NORTHSHIRE (yards
-- on continent 0) and on 3 in an instance. Westfall (5) and Stormwind City (6, a
-- city: a zone that's its continent's child) are only on the world map.
-- `rect`: where Azeroth's map places each map ({ left, right, top, bottom },
-- normalized: C_Map.GetMapRectOnMap); every map's art is MAP_ART, so a map's rect
-- has the art's shape (700 / 1000 as tall as wide, in Azeroth's own art).
local MAPS = {
    [1] = {
        name = "Elwynn Forest",
        mapType = Enum.UIMapType.Zone,
        parentMapID = 10,
        rect = { 0.70, 0.80, 0.55, 0.65 },
    },
    [2] = { name = "Durotar", mapType = Enum.UIMapType.Zone, parentMapID = 11, rect = { 0.30, 0.40, 0.40, 0.50 } },
    [3] = { name = "The Deadmines", mapType = Enum.UIMapType.Dungeon, parentMapID = 1 },
    [4] = { name = "Northshire", mapType = Enum.UIMapType.Micro, parentMapID = 1, rect = { 0.78, 0.80, 0.55, 0.57 } },
    [5] = { name = "Westfall", mapType = Enum.UIMapType.Zone, parentMapID = 10, rect = { 0.60, 0.70, 0.55, 0.65 } },
    [6] = {
        name = "Stormwind City",
        mapType = Enum.UIMapType.Zone,
        parentMapID = 10,
        rect = { 0.74, 0.76, 0.57, 0.59 },
    },
    [947] = { name = "Azeroth", mapType = Enum.UIMapType.World, parentMapID = 0, rect = { 0, 1, 0, 1 } },
    [10] = {
        name = "Eastern Kingdoms",
        mapType = Enum.UIMapType.Continent,
        parentMapID = 947,
        rect = { 0.55, 0.95, 0.3, 0.7 },
    },
    [11] = { name = "Kalimdor", mapType = Enum.UIMapType.Continent, parentMapID = 947, rect = { 0.05, 0.45, 0.3, 0.7 } },
}
local MAP_ART = { width = 1000, height = 700, tile = 256 }

local NORTHSHIRE = { left = 800, top = 0, size = 200 }

local function InNorthshire(position)
    return not position.instanceID
        and position.continentID == 0
        and position.x >= NORTHSHIRE.left
        and position.x < NORTHSHIRE.left + NORTHSHIRE.size
        and position.y >= NORTHSHIRE.top
        and position.y < NORTHSHIRE.top + NORTHSHIRE.size
end

-- The client names maps in its own language: world.mapNames[mapID] is a map's name
-- there, when it isn't MAPS' English one (a French client's "Marche de l'Ouest").
world.mapNames = {}

local function GetMapInfo(uiMapID)
    local map = MAPS[uiMapID]
    if map then
        return {
            mapID = uiMapID,
            name = world.mapNames[uiMapID] or map.name,
            mapType = map.mapType,
            parentMapID = map.parentMapID,
        }
    end
end

local function IsDescendant(uiMapID, ancestorID)
    local parentID = MAPS[uiMapID].parentMapID
    while parentID ~= 0 do
        if parentID == ancestorID then
            return true
        end
        parentID = MAPS[parentID].parentMapID
    end
    return false
end

local INSTANCES_WITHOUT_MAP = { [34] = true }

-- Every instance is a 5-player dungeon on map 3. Outside one, the client
-- names the continent.
function IsInInstance()
    if world.position.instanceID then
        return true, "party"
    end
    return false, "none"
end

function GetInstanceInfo()
    local position = world.position
    if position.instanceID then
        return MAPS[3].name, "party", 1, "Normal", 5, 0, false, position.instanceID
    end
    local continent = position.continentID == 1 and MAPS[11] or MAPS[10]
    return continent.name, "none", 0, "", 0, 0, false, position.continentID
end

-- Where `unit` is: world.position for the player, a party member's own `position`
-- (same shape) for "partyN"; nil for a member without one.
local function UnitPositionOf(unit)
    if unit == nil or unit == "player" then
        return world.position
    end
    local index = unit:match("^party(%d)$")
    local member = index and world.partyMembers[tonumber(index)]
    return member and member.position
end

C_Map = {
    -- Nothing in an instance without a map (the Stockade, 34, on build 70888);
    -- the continent for a moment after a loading screen (world.onContinentMap).
    GetBestMapForUnit = function(unit)
        local position = UnitPositionOf(unit)
        if not position then
            return nil
        end
        if position.instanceID then
            if INSTANCES_WITHOUT_MAP[position.instanceID] then
                return nil
            end
            return 3
        end
        if world.onContinentMap then
            return position.continentID == 1 and 11 or 10
        end
        if InNorthshire(position) then
            return 4
        end
        return position.continentID == 1 and 2 or 1
    end,
    GetMapInfo = GetMapInfo,
    -- Forever's client has no art for dungeon maps: the world map shows the zone around
    -- the entrance in there (MapUtil.GetDisplayableMapForPlayer).
    MapHasArt = function(uiMapID)
        return MAPS[uiMapID] ~= nil and MAPS[uiMapID].mapType ~= Enum.UIMapType.Dungeon
    end,
    GetFallbackWorldMapID = function()
        return 947
    end,
    -- Sorted by map ID; direct children only unless allDescendants.
    GetMapChildrenInfo = function(uiMapID, mapType, allDescendants)
        local children = {}
        for childID, map in pairs(MAPS) do
            local related = map.parentMapID == uiMapID or (allDescendants and IsDescendant(childID, uiMapID))
            if related and (mapType == nil or map.mapType == mapType) then
                table.insert(children, GetMapInfo(childID))
            end
        end
        table.sort(children, function(a, b)
            return a.mapID < b.mapID
        end)
        return children
    end,
    CanSetUserWaypointOnMap = function(uiMapID)
        return MAPS[uiMapID] ~= nil and MAPS[uiMapID].mapType ~= Enum.UIMapType.Dungeon
    end,
    -- Nil off the player's continent and in an instance, like the client.
    GetPlayerMapPosition = function(uiMapID, unit)
        local position = UnitPositionOf(unit)
        if not position then
            return nil
        end
        if not position.instanceID and MAP_CONTINENTS[uiMapID] == position.continentID then
            return { x = position.x / MAP_SIZE, y = position.y / MAP_SIZE }
        end
        if uiMapID == 4 and InNorthshire(position) then
            return {
                x = (position.x - NORTHSHIRE.left) / NORTHSHIRE.size,
                y = (position.y - NORTHSHIRE.top) / NORTHSHIRE.size,
            }
        end
    end,
    SetUserWaypoint = function(point)
        world.waypoint = point
        world:Fire("USER_WAYPOINT_UPDATED")
        return true
    end,
    -- (super tracking left as it is: Blizzard's callers clear it themselves)
    ClearUserWaypoint = function()
        world.waypoint = nil
        world:Fire("USER_WAYPOINT_UPDATED")
    end,
    HasUserWaypoint = function()
        return world.waypoint ~= nil
    end,
    GetUserWaypoint = function()
        return world.waypoint
    end,
    GetUserWaypointHyperlink = function()
        local waypoint = world.waypoint
        return ("|cffffff00|Hworldmap:%d:%d:%d|h[Map Pin Location]|h|r"):format(
            waypoint.uiMapID,
            waypoint.position.x * 10000,
            waypoint.position.y * 10000
        )
    end,
    GetWorldPosFromMapPos = function(uiMapID, position)
        local continentID = MAP_CONTINENTS[uiMapID]
        if continentID then
            return continentID, { x = position.x * MAP_SIZE, y = position.y * MAP_SIZE }
        end
    end,
}

UiMapPoint = {
    CreateFromCoordinates = function(uiMapID, x, y)
        return { uiMapID = uiMapID, position = { x = x, y = y } }
    end,
}

MAP_PIN_INVALID_MAP = "Map pins can't be placed on this map."

function IsInInstance()
    if world.position.instanceID then
        return true, "party"
    end
    return false, "none"
end

-- World coordinates in yards, in the order of the matching world position
-- fields (x, y); nothing in an instance, like the client.
function UnitPosition(unit)
    assert(unit == "player", "only the player is modelled")
    local position = world.position
    if not position.instanceID then
        return position.x, position.y, 0, position.continentID
    end
end

function UnitOnTaxi()
    return world.onTaxi
end

function InCombatLockdown()
    return world.inCombat
end

-- True from PLAYER_LOGIN on (world:Fire sets it).
function IsLoggedIn()
    return world.loggedIn == true
end

-- Friends and addon messages -------------------------------------------------------------
-- world.friends: character friends { guid, name, className, connected } (name
-- without the realm for the player's realm, like the client; className
-- localized, as LocalizedClassList gives it). world.bnetFriends: Battle.net
-- friends, each a list of game accounts { gameAccountID, playerGuid, isOnline,
-- clientProgram, wowProjectID, characterName, classFilename }.
-- world.players[guid] = { name, realm, class } answers GetPlayerInfoByGUID (the
-- client's cache of players met this session), and world.groupGUIDs[guid] puts
-- one in the group (as being in world.partyMembers does; the player is in theirs).
--
-- Sent addon messages go to world.sentAddon ({ prefix, message, chatType,
-- target } for whispers, { prefix, message, gameAccountID } for Battle.net).
-- The client allows ADDON_MESSAGE_BURST messages per prefix, then one per
-- second, and returns AddonMessageThrottle past that. It refuses secret messages,
-- and all of them (AddOnMessageLockdown) while world.addonLockdown (dungeons,
-- raids).

local ADDON_MESSAGE_BURST = 10

world.friends = {}
world.bnetFriends = {}
world.players = {}
world.groupGUIDs = {}
world.sentAddon = {}
world.addonPrefixes = {}
world.addonAllowance = {}

BNET_CLIENT_WOW = "WoW"
WOW_PROJECT_ID = 16

Enum.SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8, AddOnMessageLockdown = 11 }
Enum.AddOnEnableState = { None = 0, Some = 1, All = 2 }

function GetTime()
    return world.now
end

-- The client's high-resolution clock, in milliseconds, for work paced by
-- time: here it moves world.profileTick ms each time it's read, so pacing is
-- the same on every machine (a pass reading it N times "takes" N ticks).
-- Frame budgets (ns:CreateFrameBudget) read it every 16 steps: about what
-- as many entries of the encyclopedia's index cost in game.
world.profileClock = 0
world.profileTick = 0.05
function debugprofilestop()
    world.profileClock = world.profileClock + world.profileTick
    return world.profileClock
end

-- The client's strsplit: splits on any character of `delimiters`, into at most
-- `pieces` parts (the last keeps the rest).
function strsplit(delimiters, text, pieces)
    local parts = {}
    local start = 1
    local pattern = "[" .. delimiters:gsub("%p", "%%%0") .. "]"
    while not pieces or #parts < pieces - 1 do
        local from, to = text:find(pattern, start)
        if not from then
            break
        end
        table.insert(parts, text:sub(start, from - 1))
        start = to + 1
    end
    table.insert(parts, text:sub(start))
    return table.unpack(parts)
end

function CreateVector2D(x, y)
    return {
        x = x,
        y = y,
        GetXY = function(self)
            return self.x, self.y
        end,
    }
end

function CreateFromMixins(...)
    return Mixin({}, ...)
end

local function SpendAllowance(prefix)
    local allowance = world.addonAllowance[prefix] or { tokens = ADDON_MESSAGE_BURST, at = world.now }
    allowance.tokens = math.min(ADDON_MESSAGE_BURST, allowance.tokens + (world.now - allowance.at))
    allowance.at = world.now
    world.addonAllowance[prefix] = allowance
    if allowance.tokens < 1 then
        return false
    end
    allowance.tokens = allowance.tokens - 1
    return true
end

local function SendAddon(prefix, record)
    assert(world.addonPrefixes[prefix], "unregistered prefix " .. prefix)
    assert(not issecretvalue(record.message), "secret addon message")
    assert(#record.message <= 255, "addon message too long")
    if world.addonLockdown then
        return Enum.SendAddonMessageResult.AddOnMessageLockdown
    end
    if not SpendAllowance(prefix) then
        return Enum.SendAddonMessageResult.AddonMessageThrottle
    end
    record.prefix = prefix
    table.insert(world.sentAddon, record)
    return Enum.SendAddonMessageResult.Success
end

C_ChatInfo.RegisterAddonMessagePrefix = function(prefix)
    assert(#prefix <= 16, "prefix too long")
    world.addonPrefixes[prefix] = true
    return true
end

-- Whispers, and group messages (PARTY, RAID, INSTANCE_CHAT: no target).
local GROUP_ADDON_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

C_ChatInfo.SendAddonMessage = function(prefix, message, chatType, target)
    assert(chatType == "WHISPER" and target or GROUP_ADDON_CHANNELS[chatType] and not target, "unmodelled chat type")
    return SendAddon(prefix, { message = message, chatType = chatType, target = target })
end

C_FriendList = {
    GetNumFriends = function()
        return #world.friends
    end,
    IsFriend = function(guid)
        for _, friend in ipairs(world.friends) do
            if friend.guid == guid then
                return true
            end
        end
        return false
    end,
    GetFriendInfoByIndex = function(index)
        local friend = world.friends[index]
        if friend then
            return {
                name = friend.name,
                guid = friend.guid,
                className = friend.className,
                connected = friend.connected ~= false,
            }
        end
    end,
}

function BNGetNumFriends()
    local online = 0
    for _, accounts in ipairs(world.bnetFriends) do
        for _, account in ipairs(accounts) do
            if account.isOnline ~= false then
                online = online + 1
                break
            end
        end
    end
    return #world.bnetFriends, online
end

C_BattleNet = {
    GetFriendNumGameAccounts = function(friendIndex)
        return #world.bnetFriends[friendIndex]
    end,
    GetFriendGameAccountInfo = function(friendIndex, accountIndex)
        local account = world.bnetFriends[friendIndex][accountIndex]
        if account then
            return {
                gameAccountID = account.gameAccountID,
                playerGuid = account.playerGuid,
                isOnline = account.isOnline ~= false,
                clientProgram = account.clientProgram or BNET_CLIENT_WOW,
                wowProjectID = account.wowProjectID or WOW_PROJECT_ID,
                characterName = account.characterName,
                classFilename = account.classFilename,
            }
        end
    end,
    SendGameData = function(gameAccountID, prefix, data)
        return SendAddon(prefix, { message = data, gameAccountID = gameAccountID })
    end,
}

C_PartyInfo = {
    IsGUIDInGroup = function(guid)
        for _, member in ipairs(world.party and world.partyMembers or {}) do
            if member.guid == guid then
                return true
            end
        end
        return world.groupGUIDs[guid] == true or (world.party and guid == world.player.guid)
    end,
    InviteUnit = function(name)
        table.insert(world.invites, name)
    end,
    LeaveParty = function()
        world:LeaveGroup()
    end,
}

function LocalizedClassList(isFemale)
    if isFemale then
        return { MAGE = "Magicienne", WARRIOR = "Guerrière" }
    end
    return { MAGE = "Mage", WARRIOR = "Guerrier" }
end

function GetPlayerInfoByGUID(guid)
    local player = world.players[guid]
    if player then
        return player.class:lower(), player.class, "Human", "Human", 2, player.name, player.realm
    end
end

-- The player search: the client runs an addon's search (SendWho) only from a
-- click or a key press (world.hardware). Searches go to world.whoQueries ({
-- text, origin, filters }); world:AnswerWho(rows) fires WHO_LIST_UPDATE with
-- rows { fullName, area, fullGuildName }. world.whoToUi follows SetWhoToUi.

world.whoQueries = {}
world.whoRows = {}
world.whoToUi = false

Enum.SocialWhoOrigin = { Unknown = 0, Social = 1, Chat = 2, Item = 3 }
WHO_TAG_ZONE = "z-"
ERR_CHAT_PLAYER_NOT_FOUND_S = ({
    enUS = "No player named '%s' is currently playing.",
    frFR = "Aucun joueur nommé '%s' n'est connecté.",
})[TEST_LOCALE]

C_FriendList.SendWho = function(text, origin, filters)
    assert(world.hardware > 0, "SendWho only runs from a click or a key press")
    table.insert(world.whoQueries, { text = text, origin = origin, filters = filters })
end
C_FriendList.SetWhoToUi = function(toUi)
    world.whoToUi = toUi == true
end
C_FriendList.GetNumWhoResults = function()
    return #world.whoRows, #world.whoRows
end
C_FriendList.GetWhoInfo = function(index)
    local row = world.whoRows[index]
    if row then
        return { fullName = row.fullName, area = row.area, fullGuildName = row.fullGuildName or "" }
    end
end

function world:AnswerWho(rows)
    self.whoRows = rows
    self:Fire("WHO_LIST_UPDATE")
end

-- Blizzard's who lists open their window on any search's answer: the group
-- finder's (Blizzard_GroupFinder_VanillaStyle, loaded here) and the Friends
-- frame's (while the social UI is off, as here).
for _, name in ipairs({ "FriendsFrame", "LFGWhoListFrame" }) do
    local list = CreateFrame("Frame", name)
    list:Hide()
    list:RegisterEvent("WHO_LIST_UPDATE")
    list:SetScript("OnEvent", function(self)
        self:Show()
    end)
end

-- World map ----------------------------------------------------------------------------------
-- WorldMapFrame is a map canvas showing WorldMapFrame.mapID. Like the canvas, it
-- refreshes its data providers when it opens, before their OnShow, and calls
-- their OnMapChanged when the shown map changes. Pins come from frame
-- templates, pooled per template; a new pin gets OnLoad from the canvas.

MapCanvasDataProviderMixin = {
    OnAdded = function(self, map)
        self.owningMap = map
    end,
    OnRemoved = function(self, map)
        assert(map == self.owningMap, "removed from another map")
        self.owningMap = nil
    end,
    RemoveAllData = NoOp,
    RefreshAllData = NoOp,
    OnShow = NoOp,
    OnHide = NoOp,
    GetMap = function(self)
        return self.owningMap
    end,
    OnMapChanged = function(self)
        self:RefreshAllData()
    end,
}

-- Optional data provider callbacks.
for _, name in ipairs({ "OnCanvasScaleChanged", "OnCanvasPanChanged", "OnCanvasSizeChanged" }) do
    MapCanvasDataProviderMixin[name] = NoOp
end

-- world.mouseInputs: { pin, method, inCombat } for each pin's mouse input setup
-- (CheckMouseButtonPassthrough, UpdateMousePropagation), which the canvas does as it
-- acquires a pin. The game blocks them in combat when the map's code runs tainted.
world.mouseInputs = {}

MapCanvasPinMixin = {
    OnLoad = NoOp,
    OnAcquired = NoOp,
    UseFrameLevelType = NoOp,
    SetScalingLimits = NoOp,
    SetPosition = function(self, x, y)
        self.position = { x = x, y = y }
    end,
    -- (the map it's on; none once let go)
    GetMap = function(self)
        return self.owningMap
    end,
    CheckMouseButtonPassthrough = function(self)
        table.insert(world.mouseInputs, { pin = self, method = "passthrough", inCombat = world.inCombat })
    end,
}

-- A pin the player can super-track sets whether its clicks go on to the map as it's put up.
SuperTrackablePinMixin = {
    OnAcquired = function(self)
        self:UpdateMousePropagation()
    end,
    UpdateMousePropagation = function(self)
        table.insert(world.mouseInputs, { pin = self, method = "propagation", inCombat = world.inCombat })
    end,
}

templates.SuperTrackablePinTemplate = function(frame)
    Mixin(frame, MapCanvasPinMixin, SuperTrackablePinMixin)
end

templates.ForeverEnhancedFriendPinTemplate = function(frame)
    frame.Dot = frame:CreateTexture()
    Mixin(frame, ForeverEnhanced:GetFeature("map", "friends").Map.PinMixin)
end

-- Blizzard's explored areas of the map shown: one pin, which Blizzard shows again on every map change.
templates.MapExplorationPinTemplate = function(frame)
    Mixin(frame, MapCanvasPinMixin)
end

-- Blizzard's quest pins (Blizzard_SharedMapDataProviders/QuestDataProvider.lua), the parts
-- the addon builds on: a refresh puts a pin of its template on each quest the game places
-- on the map that ShouldShowQuest keeps, which on a continent is only the super-tracked one.
-- While the map is shown it refreshes as super tracking changes, through an EventRegistry
-- callback it never drops (not even once off the map). The quest log's events, focus
-- waypoints, bounties and the pins' spacing aren't modelled.
QuestPinMixin = CreateFromMixins(MapCanvasPinMixin)
function QuestPinMixin:SetQuestID(questID)
    self.questID = questID
end
function QuestPinMixin:GetQuestID()
    return self.questID
end

templates.QuestPinTemplate = function(frame)
    Mixin(frame, QuestPinMixin)
end
templates.ForeverEnhancedQuestPinTemplate = function(frame)
    frame:EnableMouse(true)
    Mixin(frame, ForeverEnhanced:GetFeature("map", "seamless").Quests.PinMixin)
end

function QuestMapFrame_GetFocusedQuestID()
    return QuestMapFrame.DetailsFrame.questID
end

QuestDataProviderMixin = CreateFromMixins(MapCanvasDataProviderMixin)

function QuestDataProviderMixin:GetPinTemplate()
    return "QuestPinTemplate"
end

-- Blizzard's registers its events and callbacks as the map shows (RegisterEvents) and
-- drops them as it hides, all but the super tracking one.
function QuestDataProviderMixin:OnShow()
    self:RegisterEvents()
end

function QuestDataProviderMixin:OnHide()
    self:UnregisterEvents()
end

function QuestDataProviderMixin:RegisterEvents()
    self:GetMap():RegisterCallback("SetFocusedQuestID", self.RefreshAllData, self)
    self:GetMap():RegisterCallback("ClearFocusedQuestID", self.RefreshAllData, self)
    EventRegistry:RegisterCallback("Supertracking.OnChanged", function()
        self:RefreshAllData()
    end, self)
end

function QuestDataProviderMixin:UnregisterEvents()
    self:GetMap():UnregisterCallback("SetFocusedQuestID", self)
    self:GetMap():UnregisterCallback("ClearFocusedQuestID", self)
end

function QuestDataProviderMixin:OnCVarUpdate() end
function QuestDataProviderMixin:SetBounty() end
function QuestDataProviderMixin:OnPingQuestID() end
function QuestDataProviderMixin:OnHighlightedQuestPOIChange() end

function QuestDataProviderMixin:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(self:GetPinTemplate())
end

function QuestDataProviderMixin:RefreshAllData()
    self:RemoveAllData()
    local mapID = self:GetMap():GetMapID()
    if not mapID then
        return
    end
    local mapType = C_Map.GetMapInfo(mapID).mapType
    for _, info in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
        if self:ShouldShowQuest(info.questID, mapType, false, info.isMapIndicatorQuest) then
            local pin = self:GetMap():AcquirePin(self:GetPinTemplate())
            pin:SetQuestID(info.questID)
            pin:SetPosition(info.x, info.y)
        end
    end
end

function QuestDataProviderMixin:ShouldShowQuest(questID, mapType, _, isMapIndicatorQuest)
    local focusedQuestID = QuestMapFrame_GetFocusedQuestID()
    if focusedQuestID and focusedQuestID ~= questID then
        return false
    end
    if isMapIndicatorQuest then
        return false
    end
    if mapType == Enum.UIMapType.Continent and questID == C_SuperTrack.GetSuperTrackedQuestID() then
        return true
    end
    return mapType ~= Enum.UIMapType.World and mapType ~= Enum.UIMapType.Continent and mapType ~= Enum.UIMapType.Cosmic
end

MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_SMOOTH = 1
MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL = 2
MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE = 3

local function MapClamp(value, low, high)
    return math.min(math.max(value, low), high)
end

WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
WorldMapFrame.shown = false
WorldMapFrame.dataProviders = {}
WorldMapFrame.pins = {}
WorldMapFrame.freePins = {}
WorldMapFrame.pinPools = {}

-- The pin frame levels: Blizzard's, and what addons insert above them (false, like the
-- client, for one already there or above one that isn't).
local frameLevels = {
    levels = { PIN_FRAME_LEVEL_MAP_EXPLORATION = 100, PIN_FRAME_LEVEL_GROUP_MEMBER = 500 },
}
function frameLevels:InsertFrameLevelAbove(frameLevelType, relativeFrameLevelType)
    if self.levels[frameLevelType] or not self.levels[relativeFrameLevelType] then
        return false
    end
    self.levels[frameLevelType] = self.levels[relativeFrameLevelType] + 1
    return true
end
function frameLevels:GetValidFrameLevel(frameLevelType)
    return assert(self.levels[frameLevelType], "unknown frame level " .. frameLevelType)
end

function WorldMapFrame:GetPinFrameLevelsManager()
    return frameLevels
end

function WorldMapFrame:AddDataProvider(provider)
    self.dataProviders[provider] = true
    provider:OnAdded(self)
end

function WorldMapFrame:RemoveDataProvider(provider)
    provider:RemoveAllData()
    self.dataProviders[provider] = nil
    provider:OnRemoved(self)
end

-- The map's callbacks (CallbackRegistryMixin): event -> owner -> callback. Nothing triggers them here.
WorldMapFrame.mapCallbacks = {}
function WorldMapFrame:RegisterCallback(event, callback, owner)
    self.mapCallbacks[event] = self.mapCallbacks[event] or {}
    self.mapCallbacks[event][owner] = callback
end

function WorldMapFrame:UnregisterCallback(event, owner)
    if self.mapCallbacks[event] then
        self.mapCallbacks[event][owner] = nil
    end
end

function WorldMapFrame:GetMapID()
    return self.mapID
end

local function PinPool(template)
    local pool = WorldMapFrame.pinPools[template]
    if not pool then
        pool = {}
        function pool:EnumerateActive()
            local active = {}
            for _, pin in ipairs(WorldMapFrame.pins) do
                if pin.template == template then
                    active[pin] = true
                end
            end
            return pairs(active)
        end
        WorldMapFrame.pinPools[template] = pool
    end
    return pool
end

-- Like the canvas, sets the pin's mouse input as it puts it on the map.
function WorldMapFrame:AcquirePin(template, ...)
    PinPool(template)
    self.freePins[template] = self.freePins[template] or {}
    local pin = table.remove(self.freePins[template])
    if not pin then
        pin = CreateFrame("Frame", nil, self, template)
        pin:OnLoad()
    end
    pin.owningMap = self
    pin:Show()
    pin:OnAcquired(...)
    pin:CheckMouseButtonPassthrough("RightButton")
    table.insert(self.pins, pin)
    return pin
end

function WorldMapFrame:RemoveAllPinsByTemplate(template)
    for index = #self.pins, 1, -1 do
        local pin = self.pins[index]
        if pin.template == template then
            table.remove(self.pins, index)
            pin:Hide()
            pin.owningMap = nil
            table.insert(self.freePins[template], pin)
        end
    end
end

function WorldMapFrame:EnumeratePinsByTemplate(template)
    local index = 0
    return function()
        repeat
            index = index + 1
        until not self.pins[index] or self.pins[index].template == template
        return self.pins[index]
    end
end

local explorationPin = CreateFrame("Frame", nil, WorldMapFrame, "MapExplorationPinTemplate")
explorationPin.owningMap = WorldMapFrame
table.insert(WorldMapFrame.pins, explorationPin)

-- Blizzard's own quest pins.
WorldMapFrame:AddDataProvider(CreateFromMixins(QuestDataProviderMixin))

-- The map art's detail layers: one, shown again whenever the map refreshes them.
local detailLayer = CreateFrame("Frame", nil, WorldMapFrame)
WorldMapFrame.detailLayerPool = {
    EnumerateActive = function()
        return pairs({ [detailLayer] = true })
    end,
}
function WorldMapFrame:RefreshDetailLayers()
    detailLayer:Show()
end

local function CallProviders(map, method, ...)
    for provider in pairs(map.dataProviders) do
        provider[method](provider, ...)
    end
end

-- Like the canvas: the scroll container's map first (zoom levels, canvas size, view
-- reset), then the detail layers, then every data provider's OnMapChanged.
function WorldMapFrame:SetMapID(mapID)
    if self.mapID == mapID then
        return
    end
    self.mapID = mapID
    if QuestMapFrame.DetailsFrame.questMapID and QuestMapFrame.DetailsFrame.questMapID ~= mapID then
        QuestMapFrame.DetailsFrame.questMapID = nil
    end
    self.ScrollContainer:SetMapID(mapID)
    if self:IsShown() then
        self:RefreshDetailLayers()
    end
    explorationPin:Show()
    CallProviders(self, "OnMapChanged")
end

function WorldMapFrame:OnCanvasScaleChanged()
    CallProviders(self, "OnCanvasScaleChanged")
end

function WorldMapFrame:OnCanvasPanChanged()
    CallProviders(self, "OnCanvasPanChanged")
end

function WorldMapFrame:OnCanvasSizeChanged()
    CallProviders(self, "OnCanvasSizeChanged")
end

-- Canvas click handlers: higher priority first; one returning true handles the click.
function WorldMapFrame:AddCanvasClickHandler(handler, priority)
    table.insert(self.clickHandlers, { handler = handler, priority = priority or 0 })
    table.sort(self.clickHandlers, function(a, b)
        return a.priority > b.priority
    end)
end

function WorldMapFrame:ProcessCanvasClickHandlers(button, x, y)
    for _, entry in ipairs(self.clickHandlers) do
        if entry.handler(self, button, x, y) then
            return true
        end
    end
    return false
end

-- The map's pin button (Blizzard's WorldMapTrackingPinButton): while it's on, a click places a map pin.
WorldMapFrame.WorldMapTrackingPinButton = { isActive = false }

-- The quest log's toggle, in the canvas's corner, in the map's own strata (no frameStrata
-- of its own in Blizzard's template, unlike the map's other controls).
WorldMapFrame.SidePanelToggle = CreateFrame("Button", nil, WorldMapFrame)

-- Blizzard's map pins (WaypointLocationDataProvider, priority 90): Ctrl Click, or a click
-- with the pin button on, puts the pin on the map shown, where the cursor is on it.
WorldMapFrame.clickHandlers = {
    {
        priority = 90,
        handler = function(map, button, x, y)
            if button ~= "LeftButton" or not (map.WorldMapTrackingPinButton.isActive or IsControlKeyDown()) then
                return false
            end
            if C_Map.CanSetUserWaypointOnMap(map.mapID) then
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map.mapID, x, y))
            end
            return true
        end,
    },
}

-- Global pin mouse handlers (MapCanvasSecureUtil's registry): a write to Blizzard's map,
-- watched below.
WorldMapFrame.AddGlobalPinMouseActionHandler = NoOp

-- Blizzard's map pin (Blizzard_SharedMapDataProviders/WaypointLocationDataProvider.lua):
-- on the map it was placed on (not on its parents, unlike the game), put up again as it
-- changes. Its tooltip as the mouse comes on it, and a left click (Alt or not; Shift Click
-- and pin mode aren't modelled) turning its tracking on or off, as WaypointLocationPinMixin.
WaypointLocationPinMixin = CreateFromMixins(MapCanvasPinMixin)

function WaypointLocationPinMixin:OnMouseEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT", -16, -4)
    GameTooltip_SetTitle(GameTooltip, MAP_PIN_SHARING)
    GameTooltip_AddNormalLine(GameTooltip, MAP_PIN_SHARING_TOOLTIP)
    GameTooltip_AddColoredLine(GameTooltip, MAP_PIN_REMOVE, GREEN_FONT_COLOR)
    GameTooltip:Show()
end

function WaypointLocationPinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

-- (the canvas's OnPinMouseUp, then the pin's OnClick and OnMouseClickAction)
local function OnWaypointPinMouseUp(_, button, upInside)
    if button == "LeftButton" and upInside then
        world.superTrackingWaypoint = not world.superTrackingWaypoint
    end
end

templates.WaypointLocationPinTemplate = function(frame)
    Mixin(frame, WaypointLocationPinMixin)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", frame.OnMouseEnter)
    frame:SetScript("OnLeave", frame.OnMouseLeave)
    frame:SetScript("OnMouseUp", OnWaypointPinMouseUp)
end

-- Puts the mouse on Blizzard's map pin, on the open map: the pin gets a rect around it
-- (pins have none here otherwise), and its OnEnter runs.
function world:HoverMapPin()
    local pin = assert(WorldMapFrame:EnumeratePinsByTemplate("WaypointLocationPinTemplate")(), "no map pin")
    pin:SetSize(30, 30)
    pin:SetFrameLevel(2000) -- (over the canvas, as its pin frame levels)
    pin:ClearAllPoints()
    pin:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 500, 400)
    self.mouse = { x = 500, y = 400 }
    pin:RunScript("OnEnter")
    return pin
end

do
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)
    function provider:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate("WaypointLocationPinTemplate")
    end
    function provider:RefreshAllData()
        self:RemoveAllData()
        local waypoint = world.waypoint
        if waypoint and waypoint.uiMapID == self:GetMap():GetMapID() then
            self:GetMap()
                :AcquirePin("WaypointLocationPinTemplate")
                :SetPosition(waypoint.position.x, waypoint.position.y)
        end
    end
    WorldMapFrame:AddDataProvider(provider)
    local events = CreateFrame("Frame")
    events:RegisterEvent("USER_WAYPOINT_UPDATED")
    events:SetScript("OnEvent", function()
        if WorldMapFrame:IsShown() then
            provider:RefreshAllData()
        end
    end)
end

-- Blizzard's own click: into the map under the cursor.
function WorldMapFrame:NavigateToCursor()
    local x, y = self.ScrollContainer:GetNormalizedCursorPosition()
    local info = C_Map.GetMapInfoAtPosition(self.mapID, x, y)
    if info and info.mapID ~= self.mapID then
        self:SetMapID(info.mapID)
        return true
    end
    return false
end

function WorldMapFrame:NavigateToParentMap()
    local parent = MAPS[self.mapID].parentMapID
    if parent ~= 0 then
        self:SetMapID(parent)
    end
end

function WorldMapFrame:GetCanvas()
    return self.ScrollContainer.Child
end

function WorldMapFrame:GetCanvasContainer()
    return self.ScrollContainer
end

-- WorldMapMixin's panel: windowed ("minimized") on the left like other panels, or
-- maximized at the top of the screen, outside the panel layout. Its title bar is
-- on its border, the maximize button at the title bar's right end.
RegisterUIPanel(WorldMapFrame, { area = "left", maximizePoint = "TOP" })
WorldMapFrame.BorderFrame = CreateFrame("Frame", nil, WorldMapFrame, "PortraitFrameTemplate")
WorldMapFrame.BorderFrame.MaximizeMinimizeFrame = CreateFrame("Frame", nil, WorldMapFrame.BorderFrame)
WorldMapFrame.BorderFrame.MaximizeMinimizeFrame:SetSize(24, 24)
WorldMapFrame.isMaximized = false

function WorldMapFrame:IsMaximized()
    return self.isMaximized
end

function WorldMapFrame:Maximize()
    self.isMaximized = true
    UpdateUIPanelPositions(self) -- UpdateMaximizedSize
    MaximizeUIPanel(self) -- SynchronizeDisplayState
end

function WorldMapFrame:Minimize()
    self.isMaximized = false
    UpdateUIPanelPositions(self)
    RestoreUIPanelArea(self) -- SynchronizeDisplayState
end

WorldMapFrame:SetScript("OnShow", function(self)
    if self.isMaximized then
        MaximizeUIPanel(self) -- SynchronizeDisplayState
    end
    self:RefreshDetailLayers()
    for provider in pairs(self.dataProviders) do
        provider:RefreshAllData(true)
    end
    for provider in pairs(self.dataProviders) do
        provider:OnShow()
    end
end)

WorldMapFrame:SetScript("OnHide", function(self)
    for provider in pairs(self.dataProviders) do
        provider:OnHide()
    end
end)

-- The map's view: Blizzard's MapCanvasScrollControllerMixin, the parts the addon
-- touches. 1000 x 700 at (100, 100) from the screen's top left. Scrolls are
-- normalized on the canvas (the map's art), the view's middle; the canvas scale is
-- view px per canvas unit. Zoom levels come from the map's art layer like
-- Blizzard's (the widest fits the view), and the scroll extents keep the view on
-- the map. The world map zooms instantly (ShouldZoomInstantly): right after a
-- wheel notch, GetCanvasScale() already equals targetScale (measured in game).
local scroll = CreateFrame("ScrollFrame", nil, WorldMapFrame)
WorldMapFrame.ScrollContainer = scroll
scroll:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
scroll:SetSize(1000, 700)
scroll:EnableMouse(true)
scroll:EnableMouseWheel(true)
scroll.Child = CreateFrame("Frame", nil, scroll)
scroll.mouseButtonInfo = { LeftButton = { down = false }, RightButton = { down = false } }
scroll.mouseWheelZoomMode = MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL
scroll.scalingMode = "SCALING_MODE_TRANSLATE_FASTER_THAN_SCALE"
scroll.targetScrollX, scroll.targetScrollY = 0.5, 0.5
scroll.MarkAreaTriggersDirty = NoOp
scroll.MarkViewRectDirty = NoOp
scroll.MarkCanvasDirty = NoOp

function scroll:GetMap()
    return WorldMapFrame
end

function scroll:SetMapID(mapID)
    self.mapID = mapID
    self:OnCanvasSizeChanged()
end

function scroll:OnCanvasSizeChanged()
    if not self.mapID then
        return
    end
    self:CreateZoomLevels()
    local layer = C_Map.GetMapArtLayers(self.mapID)[1]
    self:SetCanvasSize(layer.layerWidth, layer.layerHeight)
    self:ResetZoom()
end

-- What CreateZoomLevels last built (fake only: for world:BlizzardMapWrites).
local builtZoomLevels, builtBaseScale

-- Blizzard's (MapCanvas_ScrollContainerMixin, `forever` branch): the scale fitting the
-- first layer in the view, then per layer 2 + additionalZoomSteps levels from minScale
-- to maxScale (one when they're equal), always increasing, each times that base scale.
function scroll:CreateZoomLevels()
    local layers = C_Map.GetMapArtLayers(self.mapID)
    self.baseScale = math.min(self:GetWidth() / layers[1].layerWidth, self:GetHeight() / layers[1].layerHeight)
    local currentScale = 0
    local MIN_SCALE_DELTA = 0.01
    self.zoomLevels = {}
    for layerIndex, layer in ipairs(layers) do
        local numZoomLevels, zoomDeltaPerStep
        local zoomDelta = layer.maxScale - layer.minScale
        if zoomDelta > 0 then
            numZoomLevels = 2 + layer.additionalZoomSteps
            zoomDeltaPerStep = zoomDelta / (numZoomLevels - 1)
        else
            numZoomLevels, zoomDeltaPerStep = 1, 1
        end
        for zoomLevelIndex = 0, numZoomLevels - 1 do
            currentScale = math.max(layer.minScale + zoomDeltaPerStep * zoomLevelIndex, currentScale + MIN_SCALE_DELTA)
            local desiredScale = currentScale * self.baseScale
            table.insert(self.zoomLevels, { scale = desiredScale == 0 and 1 or desiredScale, layerIndex = layerIndex })
        end
    end
    builtZoomLevels, builtBaseScale = self.zoomLevels, self.baseScale
end

function scroll:SetCanvasSize(width, height)
    self.Child:SetSize(width, height)
    self:CalculateScaleExtents()
    self:CalculateScrollExtents()
    self:GetMap():OnCanvasSizeChanged()
end

function scroll:CalculateScaleExtents()
    local zoomOut, zoomIn = self:GetCurrentZoomRange()
    self.targetScale = MapClamp(self.targetScale or zoomOut, zoomOut, zoomIn)
end

function scroll:CalculateScrollExtents()
    self.scrollXExtentsMin, self.scrollXExtentsMax, self.scrollYExtentsMin, self.scrollYExtentsMax =
        self:CalculateScrollExtentsAtScale(self:GetCanvasScale())
end

function scroll:CalculateScrollExtentsAtScale(scale)
    local xOffset = math.min(self:NormalizeHorizontalSize(self:GetWidth() * 0.5 / scale), 0.5)
    local yOffset = math.min(self:NormalizeVerticalSize(self:GetHeight() * 0.5 / scale), 0.5)
    return xOffset, 1 - xOffset, yOffset, 1 - yOffset
end

function scroll:GetZoomLevelIndexForScale(scale)
    local best = 1
    for index, level in ipairs(self.zoomLevels) do
        if scale >= level.scale then
            best = index
        else
            break
        end
    end
    return best
end

function scroll:GetCurrentZoomRange()
    local index = self:GetZoomLevelIndexForScale(self:GetCanvasScale())
    local out = self.zoomLevels[index - 1] or self.zoomLevels[index]
    local into = self.zoomLevels[index + 1] or self.zoomLevels[index]
    return out.scale, into.scale
end

function scroll:ResetZoom(ignoreScaleRatio)
    self:InstantPanAndZoom(self.zoomLevels[1].scale, 0.5, 0.5, ignoreScaleRatio)
end

function scroll:InstantPanAndZoom(scale, panX, panY, ignoreScaleRatio)
    if not ignoreScaleRatio then
        local ratio = self:GetCanvasScale() / scale
        panX = panX + ((self:GetCurrentScrollX() or 0.5) - panX) * ratio
        panY = panY + ((self:GetCurrentScrollY() or 0.5) - panY) * ratio
    end
    self.currentScale = scale
    self.targetScale = scale
    self.Child:SetScale(scale)
    self:CalculateScrollExtents()
    self.targetScrollX = MapClamp(panX, self.scrollXExtentsMin, self.scrollXExtentsMax)
    self.targetScrollY = MapClamp(panY, self.scrollYExtentsMin, self.scrollYExtentsMax)
    self.currentScrollX, self.currentScrollY = self.targetScrollX, self.targetScrollY
    self:GetMap():OnCanvasScaleChanged()
end

function scroll:ZoomIn()
    local _, zoomIn = self:GetCurrentZoomRange()
    if zoomIn > self:GetCanvasScale() then
        self:InstantPanAndZoom(zoomIn, self.targetScrollX, self.targetScrollY)
    end
end

function scroll:ZoomOut()
    local zoomOut = self:GetCurrentZoomRange()
    if zoomOut < self:GetCanvasScale() then
        self:InstantPanAndZoom(zoomOut, self.targetScrollX, self.targetScrollY)
    end
end

function scroll:ShouldZoomInstantly()
    return true
end

function scroll:SetPanTarget(x, y)
    self.targetScrollX, self.targetScrollY = x, y
end

function scroll:GetScaleForMinZoom()
    return self.zoomLevels[1].scale
end

function scroll:GetScaleForMaxZoom()
    return self.zoomLevels[#self.zoomLevels].scale
end

function scroll:IsAtMinZoom()
    return self:GetCanvasScale() == self:GetScaleForMinZoom()
end

function scroll:IsAtMaxZoom()
    return self:GetCanvasScale() == self:GetScaleForMaxZoom()
end

function scroll:IsZoomingIn()
    return self:GetCanvasScale() < self.targetScale
end

function scroll:IsZoomingOut()
    return self.targetScale < self:GetCanvasScale()
end

function scroll:CanPan()
    return self:GetCanvasScale() > self.baseScale
end

function scroll:GetCanvasScale()
    return self.currentScale or self.targetScale or 1
end

function scroll:GetCurrentScrollX()
    return self.currentScrollX or self.targetScrollX
end

function scroll:GetCurrentScrollY()
    return self.currentScrollY or self.targetScrollY
end

function scroll:NormalizeHorizontalSize(size)
    return size / self.Child.width
end

function scroll:NormalizeVerticalSize(size)
    return size / self.Child.height
end

function scroll:SetMouseWheelZoomMode(mode)
    self.mouseWheelZoomMode = mode
end

function scroll:SetScalingMode(mode)
    self.scalingMode = mode
end

function scroll:ScalingMode()
    return self.scalingMode
end

function scroll:GetCursorPosition()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

-- A point on screen on the canvas, normalized: unclamped (fake only, for tests), and
-- clamped to the map, as Blizzard's NormalizeUIPosition does (Saturate).
function scroll:CanvasPoint(x, y)
    local scale = self:GetCanvasScale()
    local left, bottom, width, height = self:GetScreenRect()
    return self:GetCurrentScrollX() + (x - left - width / 2) / scale / self.Child.width,
        self:GetCurrentScrollY() - (y - bottom - height / 2) / scale / self.Child.height
end

function scroll:NormalizeUIPosition(x, y)
    local cx, cy = self:CanvasPoint(x, y)
    return MapClamp(cx, 0, 1), MapClamp(cy, 0, 1)
end

function scroll:GetNormalizedCursorPosition()
    return self:NormalizeUIPosition(self:GetCursorPosition())
end

function WorldMapFrame:GetNormalizedCursorPosition()
    return self.ScrollContainer:GetNormalizedCursorPosition()
end

function WorldMapFrame:IsCanvasMouseFocus()
    return self.ScrollContainer:IsMouseMotionFocus()
end

-- Blizzard's area label (Blizzard_SharedMapDataProviders/AreaLabelDataProvider.lua): a frame
-- of its provider's over the canvas, naming the map under the cursor while the canvas has the
-- mouse, with its level range when the client has one (C_Map.GetMapLevels), as
-- AreaLabelFrameMixin:OnUpdate, every frame. A higher priority label (a map pin's, the area
-- poi's: world.mapPoiLabel) shows instead. Without the range's colour, the area names on a
-- zone and the battle pet levels.
AREA_NAME_FONT_COLOR = CreateColor(1, 0.9294, 0.7607)
AreaLabelDataProviderMixin = CreateFromMixins(MapCanvasDataProviderMixin)
AreaLabelDataProviderMixin.OnSetAreaLabel = NoOp
AreaLabelDataProviderMixin.OnClearAreaLabel = NoOp

do
    local provider = CreateFromMixins(AreaLabelDataProviderMixin)
    local label = CreateFrame("Frame", nil, scroll)
    label:SetScale(0.695)
    label.Name = label:CreateFontString(nil, "OVERLAY", "WorldMapTextFont")
    label.Description = label:CreateFontString(nil, "OVERLAY", "SubZoneTextFont")
    label:SetScript("OnUpdate", function(self)
        local name
        local map = WorldMapFrame
        if map:IsCanvasMouseFocus() then
            local mapID = map:GetMapID()
            local info = C_Map.GetMapInfoAtPosition(mapID, map:GetNormalizedCursorPosition())
            if info and info.mapID ~= mapID then
                name = info.name
                local low, high = C_Map.GetMapLevels(info.mapID)
                if low > 0 and high > 0 then
                    name = name .. " (" .. low .. "-" .. high .. ")"
                end
            end
        end
        self.Name:SetText(world.mapPoiLabel or name or "")
    end)
    provider.Label = label
    WorldMapFrame:AddDataProvider(provider)
end

function scroll:WouldCursorPositionBeClick(button, x, y)
    local info = self.mouseButtonInfo[button]
    if info and info.down then
        local dx, dy = x - info.startX, y - info.startY
        return dx * dx + dy * dy <= 20
    end
    return false
end

scroll:SetScript("OnMouseDown", function(self, button)
    local info = self.mouseButtonInfo[button]
    info.down = true
    info.startX, info.startY = self:GetCursorPosition()
end)

-- A click goes to the canvas click handlers first; unhandled, a click opens the map
-- under the cursor and a right click the map above.
scroll:SetScript("OnMouseUp", function(self, button)
    local x, y = self:GetCursorPosition()
    local isClick = self:WouldCursorPositionBeClick(button, x, y)
    if isClick and not self:GetMap():ProcessCanvasClickHandlers(button, self:GetNormalizedCursorPosition()) then
        if button == "LeftButton" then
            self:GetMap():NavigateToCursor()
        elseif button == "RightButton" then
            self:GetMap():NavigateToParentMap()
        end
    end
    self.mouseButtonInfo[button].down = false
end)

-- Blizzard's pan easing: the view closes in on its target by 15% of the way per 60th
-- of a second (FrameDeltaLerp), and lands on it once within 0.0001 (normalized).
-- From a drag's fling, that's most of a second (measured in game).
scroll:SetScript("OnUpdate", function(self, elapsed)
    local changed = false
    for _, axis in ipairs({ "X", "Y" }) do
        local current, target = self["currentScroll" .. axis], self["targetScroll" .. axis]
        if current and current ~= target then
            if math.abs(current - target) < 0.0001 then
                current = target
            else
                current = current + (target - current) * math.min(1, 0.15 * elapsed * 60)
            end
            self["currentScroll" .. axis] = current
            changed = true
        end
    end
    if changed then
        self:GetMap():OnCanvasPanChanged()
    end
end)

-- Blizzard's wheel in its world map's mode (full steps, zooming instantly): unless
-- already at the last level that way, the pan's target goes to the point under the
-- cursor, then the view zooms a level in or out about it (InstantPanAndZoom's scale
-- ratio keeps that point under the cursor). The smooth mode isn't modelled.
scroll:SetScript("OnMouseWheel", function(self, delta)
    local mode = self.mouseWheelZoomMode
    if mode == MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE then
        return
    end
    assert(mode == MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL, "unmodelled mouse wheel zoom mode")
    if not (delta > 0 and self:IsAtMaxZoom() or delta <= 0 and self:IsAtMinZoom()) then
        self:SetPanTarget(self:CanvasPoint(self:GetCursorPosition()))
    end
    if delta > 0 then
        self:ZoomIn()
    else
        self:ZoomOut()
    end
end)

-- Writes into Blizzard's map from addon code (fake only): world:BlizzardMapWrites()
-- lists them, for the invariant that an addon drawing its own map leaves Blizzard's
-- alone. Addon code is a function from the addon's files (chunks "@core/...",
-- "@modules/..."; not the debug addon's nor the tests'). Blizzard's methods that
-- change the map record "<owner>:<method>" when addon code is on the stack above the
-- newest secure boundary: C_Map.OpenWorldMap runs Blizzard's code inside one, so
-- what it does isn't the addon's (an addon function it calls back still is). The
-- player's own input runs no addon code underneath (addon post-hooks run after
-- Blizzard's, not around it). A tail call from addon code hides it from the stack.
local mapWrites = {}
local secureBoundaries = {}

-- The caller's depth from the stack's bottom (1).
local function StackDepth()
    local levels = 1
    while debug.getinfo(levels + 1, "") do
        levels = levels + 1
    end
    return levels - 1
end

local function IsAddonSource(source)
    return source:sub(1, 6) == "@core/" or source:sub(1, 9) == "@modules/"
end

local function AddonCodeAboveBoundary()
    local boundary = secureBoundaries[#secureBoundaries] or 0
    -- (this function sits at `depth` from the stack's bottom, the one at level L at
    -- depth - L + 1)
    local depth = StackDepth()
    local level = 2
    while depth - level + 1 > boundary do
        local info = debug.getinfo(level, "S")
        if not info then
            return false
        end
        if IsAddonSource(info.source) then
            return true
        end
        level = level + 1
    end
    return false
end

-- Runs func(...) as Blizzard's secure code: addon code below doesn't own its writes.
local function RunSecurely(func, ...)
    table.insert(secureBoundaries, StackDepth())
    local ok, err = xpcall(func, debug.traceback, ...)
    table.remove(secureBoundaries)
    if not ok then
        error(err, 0)
    end
end

local function RecordMapWrite(entry)
    if not mapWrites[entry] then
        mapWrites[entry] = true
        table.insert(mapWrites, entry)
    end
end

-- Wraps owner[method] (its own, or the Region method it inherits, looked up at call time).
local function WatchMapWrites(owner, ownerName, methods)
    for _, method in ipairs(methods) do
        local own = rawget(owner, method)
        owner[method] = function(self, ...)
            if AddonCodeAboveBoundary() then
                RecordMapWrite(ownerName .. ":" .. method)
            end
            if own then
                return own(self, ...)
            end
            return Region[method](self, ...)
        end
    end
end

WatchMapWrites(
    WorldMapFrame,
    "WorldMapFrame",
    { "SetMapID", "AddCanvasClickHandler", "AddGlobalPinMouseActionHandler", "RefreshDetailLayers" }
)
WatchMapWrites(scroll, "ScrollContainer", {
    "SetMapID",
    "InstantPanAndZoom",
    "ResetZoom",
    "ZoomIn",
    "ZoomOut",
    "SetMouseWheelZoomMode",
    "SetScalingMode",
    "CreateZoomLevels",
    "SetCanvasSize",
})
WatchMapWrites(frameLevels, "PinFrameLevels", { "InsertFrameLevelAbove" })
WatchMapWrites(detailLayer, "DetailLayer", { "Show", "Hide", "SetShown", "SetAlpha" })
WatchMapWrites(explorationPin, "ExplorationPin", { "Show", "Hide", "SetShown", "SetAlpha" })

-- Blizzard's functions as the client loaded them, against which replacements show.
local blizzardMapFunctions = {
    { scroll, "CalculateScrollExtentsAtScale", "ScrollContainer.CalculateScrollExtentsAtScale" },
    { MapCanvasPinMixin, "CheckMouseButtonPassthrough", "MapCanvasPinMixin.CheckMouseButtonPassthrough" },
    { SuperTrackablePinMixin, "UpdateMousePropagation", "SuperTrackablePinMixin.UpdateMousePropagation" },
}
for _, entry in ipairs(blizzardMapFunctions) do
    entry[4] = entry[1][entry[2]]
end

-- Whether func is original, or secure hooks around it.
local function IsHookedOriginal(func, original)
    while func and func ~= original do
        func = secureHookOriginals[func]
    end
    return func == original
end

-- The writes into Blizzard's map made from addon code so far, each once, in the order
-- first seen: "<owner>:<method>" for a call, "replaced <owner>.<name>" for a function
-- replaced (not secure post-hooked), "wrote zoomLevels" / "wrote baseScale" for zoom
-- levels other than Blizzard's CreateZoomLevels last built.
function world:BlizzardMapWrites()
    for _, entry in ipairs(blizzardMapFunctions) do
        if not IsHookedOriginal(entry[1][entry[2]], entry[4]) then
            RecordMapWrite("replaced " .. entry[3])
        end
    end
    if scroll.zoomLevels ~= builtZoomLevels then
        RecordMapWrite("wrote zoomLevels")
    end
    if scroll.baseScale ~= builtBaseScale then
        RecordMapWrite("wrote baseScale")
    end
    return { unpack(mapWrites) }
end

-- world.mouse: the cursor on screen, { x, y } from the bottom left.
world.mouse = { x = 0, y = 0 }
function GetCursorPosition()
    return world.mouse.x, world.mouse.y
end

function GetPlayerFacing()
    return world.facing
end

-- world.secretValues[value]: values the game keeps secret.
world.secretValues = {}
function issecretvalue(value)
    return value ~= nil and world.secretValues[value] == true
end

local function ReadSecret()
    error("attempt to read a secret value")
end

-- Like the client's, addon code can hold a secret value and hand it to the
-- client (a status bar), but arithmetic, ordering comparisons and concatenation
-- throw. Equality isn't modelled: Lua compares a table to a string as unequal.
local SecretValue = {
    __add = ReadSecret,
    __sub = ReadSecret,
    __mul = ReadSecret,
    __div = ReadSecret,
    __mod = ReadSecret,
    __pow = ReadSecret,
    __unm = ReadSecret,
    __concat = ReadSecret,
    __lt = ReadSecret,
    __le = ReadSecret,
    __tostring = function()
        return "<secret>"
    end,
}

function world:Secret(value)
    local secret = setmetatable({ revealed = value }, SecretValue)
    self.secretValues[secret] = true
    return secret
end

-- The value behind a secret, as the client reads it (any other value as is).
function world:Reveal(value)
    if type(value) == "table" and getmetatable(value) == SecretValue then
        return value.revealed
    end
    return value
end

function IsModifierKeyDown()
    return IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() == true
end

RED_FONT_COLOR = CreateColor(1, 0.1, 0.1)
ORANGE_FONT_COLOR = CreateColor(1, 0.5, 0.25)
YELLOW_FONT_COLOR = CreateColor(1, 1, 0)

-- The quest log beside the map. DetailsFrame.questMapID: the map of the quest whose
-- details are open (world:OpenQuestDetails); like the client, they close when the map
-- shown becomes another. Like the client's, it handles the quest watch and super
-- tracking events; world.questLogEvents lists what it handled.
QuestMapFrame = CreateFrame("Frame", "QuestMapFrame")
QuestMapFrame.DetailsFrame = {}
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "SUPER_TRACKING_CHANGED", "QUEST_POI_UPDATE" }) do
    QuestMapFrame:RegisterEvent(event)
end
QuestMapFrame:SetScript("OnEvent", function(_, event)
    table.insert(world.questLogEvents, event)
end)

-- Blizzard's objective tracker: its quest module, added to the tracker (its
-- events registered) before any addon loads; world.trackerEvents lists what it handled.
-- MarkDirty (the tracker's and its modules') flags them for the next frame's update.
-- Like Blizzard's (DirtiableMixin), the tracker's MarkDirty schedules its update
-- (dirtyCallback, RunNextFrame) only while dirty is clear, and dirtyCallback clears it
-- once the update returns. world.trackerUpdates counts the updates done. In combat an
-- update run with the taint of a tainted MarkDirty (dirty tainted, world:Taint)
-- throws (in game: the player's secret auras, ShouldShowMawBuffs); the game's error
-- handler gets it (world.trackerErrors), and dirty stays set.
ObjectiveTrackerFrame = CreateFrame("Frame", "ObjectiveTrackerFrame")
function ObjectiveTrackerFrame:Update()
    if world.inCombat and not issecurevariable(self, "dirty") then
        error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'ForeverEnhanced'")
    end
    world.trackerUpdates = world.trackerUpdates + 1
end
ObjectiveTrackerFrame.dirtyCallback = function()
    ObjectiveTrackerFrame:Update()
    ObjectiveTrackerFrame.dirty = nil
end
function ObjectiveTrackerFrame:MarkDirty()
    if not self.dirty then
        C_Timer.After(0, function()
            local ok, err = pcall(self.dirtyCallback)
            if not ok then
                table.insert(world.trackerErrors, err)
            end
        end)
    end
    self.dirty = true
end
QuestObjectiveTracker = CreateFrame("Frame", "QuestObjectiveTracker")
function QuestObjectiveTracker:MarkDirty()
    self.isDirty = true
    ObjectiveTrackerFrame:MarkDirty()
end
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "SUPER_TRACKING_CHANGED", "QUEST_POI_UPDATE" }) do
    QuestObjectiveTracker:RegisterEvent(event)
end
QuestObjectiveTracker:SetScript("OnEvent", function(_, event)
    table.insert(world.trackerEvents, event)
end)
ObjectiveTrackerManager = { moduleToContainerMap = { [QuestObjectiveTracker] = ObjectiveTrackerFrame } }

-- Its blocks, keyed by quest ID, each with a header button (where the mouse is
-- when its menu opens).
QuestObjectiveTracker.usedBlocks = {}
function QuestObjectiveTracker:GetExistingBlock(id)
    return self.usedBlocks[id]
end

-- The campaign's quests have a tracker of their own, as the others'.
CampaignQuestObjectiveTracker = CreateFrame("Frame", "CampaignQuestObjectiveTracker")
CampaignQuestObjectiveTracker.usedBlocks = {}
CampaignQuestObjectiveTracker.GetExistingBlock = QuestObjectiveTracker.GetExistingBlock

-- A tracked quest's block, shown in the quests' tracker, its header button
-- opening the quest's details (QuestMapFrame_OpenToQuestDetails, from
-- OnBlockHeaderClick): each opened goes in world.openedQuestDetails, with
-- whether Blizzard's code ran it untainted. A left click with
-- QUESTWATCHTOGGLE (Shift) untracks the quest instead.
world.openedQuestDetails = {}
function world:ShowTrackerBlock(questID)
    local block = CreateFrame("Frame", nil, QuestObjectiveTracker)
    block.id = questID
    block.HeaderButton = CreateFrame("Button", nil, block)
    block.HeaderButton:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" and IsModifiedClick("QUESTWATCHTOGGLE") then
            C_QuestLog.RemoveQuestWatch(questID)
            return
        end
        table.insert(world.openedQuestDetails, { questID = questID, secure = not AddonCodeAboveBoundary() })
    end)
    QuestObjectiveTracker.usedBlocks[questID] = block
    return block
end

-- The quest log's map of each quest (GetQuestUiMapID), 0 when unknown.
world.questUiMapIDs = {}
function GetQuestUiMapID(questID)
    return world.questUiMapIDs[questID] or 0
end

-- Right Click on the header of a tracked quest's block opens Blizzard's menu
-- (OnBlockHeaderClick), with the mouse over that header: its entries. The
-- menu's owner is the tracker, not the block.
function world:OpenQuestTrackerMenu(questID)
    local block = QuestObjectiveTracker.usedBlocks[questID]
    if not block then
        block = CreateFrame("Frame", nil, QuestObjectiveTracker)
        block.id = questID
        block.HeaderText = CreateFrame("Button", nil, block)
        QuestObjectiveTracker.usedBlocks[questID] = block
    end
    self.mouseFoci = { block.HeaderText }
    MenuUtil.CreateContextMenu(ObjectiveTrackerFrame, function(_, rootDescription)
        rootDescription:SetTag("MENU_QUEST_OBJECTIVE_TRACKER")
        rootDescription:CreateTitle(C_QuestLog.GetTitleForQuestID(questID))
        rootDescription:CreateButton("Abandon", NoOp)
    end)
    return self.contextMenu.root.children
end

-- Right Click on a quest's title in the quest log beside the world map
-- (QuestMapLogTitleButton_CreateContextMenu), or the quest details window's
-- options (`popup`): the menu's owner, that title or window, holds the quest
-- in its questID. Its entries.
function world:OpenQuestLogMenu(questID, popup)
    local owner = CreateFrame("Button")
    owner.questID = questID
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag(popup and "MENU_QUEST_LOG_POPUP_DETAIL_FRAME" or "MENU_QUEST_MAP_LOG_TITLE")
        rootDescription:CreateButton("Abandon", NoOp)
    end)
    return self.contextMenu.root.children
end

-- The map position of a world position (yards on a continent), like the
-- client: outside 0..1 when it's off the map, nil when the map is elsewhere.
C_Map.GetMapPosFromWorldPos = function(continentID, worldPosition, uiMapID)
    if MAP_CONTINENTS[uiMapID] == continentID then
        return uiMapID, { x = worldPosition.x / MAP_SIZE, y = worldPosition.y / MAP_SIZE }
    end
    if uiMapID == 4 and continentID == 0 then
        return uiMapID,
            {
                x = (worldPosition.x - NORTHSHIRE.left) / NORTHSHIRE.size,
                y = (worldPosition.y - NORTHSHIRE.top) / NORTHSHIRE.size,
            }
    end
end

-- Map art and places on Azeroth's map: MAPS' rect, every map's art MAP_ART in tiles.

-- The map's rect on topMapID's (left, right, top, bottom); an error for a map that has no place there.
C_Map.GetMapRectOnMap = function(uiMapID, topMapID)
    local rect = MAPS[uiMapID] and MAPS[uiMapID].rect
    local top = MAPS[topMapID] and MAPS[topMapID].rect
    if not rect or not top then
        error(("map %s isn't on map %s"):format(tostring(uiMapID), tostring(topMapID)))
    end
    local width, height = top[2] - top[1], top[4] - top[3]
    return (rect[1] - top[1]) / width,
        (rect[2] - top[1]) / width,
        (rect[3] - top[3]) / height,
        (rect[4] - top[3]) / height
end

-- The child map of uiMapID at (x, y) on it (the smallest), or uiMapID itself.
C_Map.GetMapInfoAtPosition = function(uiMapID, x, y)
    local top = MAPS[uiMapID].rect
    if not top then
        return GetMapInfo(uiMapID) -- (a dungeon: no child maps)
    end
    local u, v = top[1] + x * (top[2] - top[1]), top[3] + y * (top[4] - top[3])
    local best, bestArea
    for childID, map in pairs(MAPS) do
        local rect = map.rect
        if map.parentMapID == uiMapID and rect and u >= rect[1] and u <= rect[2] and v >= rect[3] and v <= rect[4] then
            local area = (rect[2] - rect[1]) * (rect[4] - rect[3])
            if not bestArea or area < bestArea then
                best, bestArea = childID, area
            end
        end
    end
    return GetMapInfo(best or uiMapID)
end

-- One art layer per map; world.mapMaxScale[uiMapID] sets how far in its view zooms
-- (1, the default: one zoom level, the map fitting the view).
world.mapMaxScale = {}

C_Map.GetMapArtLayers = function(uiMapID)
    if MAPS[uiMapID] then
        return {
            {
                layerWidth = MAP_ART.width,
                layerHeight = MAP_ART.height,
                tileWidth = MAP_ART.tile,
                tileHeight = MAP_ART.tile,
                minScale = 1,
                maxScale = world.mapMaxScale[uiMapID] or 1,
                additionalZoomSteps = 0,
            },
        }
    end
end

-- Measured in game: from addon code, out of combat, it opens the map like the player
-- would, without taint (Blizzard's code runs it: ShowUIPanel if the map is closed,
-- then SetMapID, which shows the map's widest view). In combat the game refuses it
-- (ADDON_ACTION_BLOCKED) and the map doesn't change. world.openWorldMapCalls lists
-- the calls: { mapID, hardware } (whether from a click or a key press).
world.openWorldMapCalls = {}

C_Map.OpenWorldMap = function(uiMapID)
    if world.inCombat then
        table.insert(world.forbidden, "OpenWorldMap")
        return
    end
    table.insert(world.openWorldMapCalls, { mapID = uiMapID, hardware = world.hardware > 0 })
    RunSecurely(function()
        if not WorldMapFrame:IsShown() then
            ShowUIPanel(WorldMapFrame)
        end
        if uiMapID then
            WorldMapFrame:SetMapID(uiMapID)
        end
    end)
end

-- The art's tiles, row-major: file IDs uiMapID * 100 + 1, + 2, ...
C_Map.GetMapArtLayerTextures = function(uiMapID)
    local files = {}
    local count = math.ceil(MAP_ART.width / MAP_ART.tile) * math.ceil(MAP_ART.height / MAP_ART.tile)
    for i = 1, count do
        files[i] = uiMapID * 100 + i
    end
    return files
end

-- Each map's art: uiMapID * 10.
C_Map.GetMapArtID = function(uiMapID)
    return uiMapID * 10
end

-- world.areaNames[areaID]: an area's name (AreaTable), in the client's language.
world.areaNames = {}
C_Map.GetAreaInfo = function(areaID)
    return world.areaNames[areaID]
end

-- A creature's portrait on a texture: texture.portraitDisplayID.
function SetPortraitTextureFromCreatureDisplayID(texture, displayID)
    assert(type(displayID) == "number", "a display ID")
    texture.texture = nil
    texture.portraitDisplayID = displayID
end

ITEM_UNIQUE = "Unique"
PROFESSIONS_FISHING = "Fishing"
ITEM_UNIQUE_EQUIPPABLE = "Unique-Equipped"
ITEM_BIND_ON_PICKUP = "Binds when picked up"
ITEM_BIND_ON_EQUIP = "Binds when equipped"
ITEM_BIND_ON_USE = "Binds when used"
ITEM_BIND_QUEST = "Quest Item"
ITEM_BIND_TO_ACCOUNT = "Binds to Account"
ITEM_BIND_TO_BNETACCOUNT = "Binds to Account"

-- An item's tooltip data: world.itemTooltipLines[itemID] (lines as the client
-- gives them: { type, leftText, rightText, leftColor, rightColor, price }),
-- else its name alone.
world.itemTooltipLines = {}
C_TooltipInfo = C_TooltipInfo or {}
function C_TooltipInfo.GetItemByID(itemID)
    local lines = world.itemTooltipLines[itemID]
        or { { type = Enum.TooltipDataLineType.ItemName, leftText = C_Item.GetItemNameByID(itemID) } }
    return { type = Enum.TooltipDataType.Item, id = itemID, lines = lines }
end

-- Whether the item's data has loaded (world.unloadedItems: not yet).
function C_Item.IsItemDataCachedByID(itemID)
    return not world.unloadedItems[itemID]
end

-- The encyclopedia's pins on the world map.
templates.ForeverEnhancedEncyclopediaPinTemplate = function(frame)
    Mixin(frame, ForeverEnhanced:GetFeature("interface", "encyclopedia").Places.PinMixin)
end

-- Creature families (Wolf, Bear...): { name } by ID, world.creatureFamilies[id], else "Family <id>".
world.creatureFamilies = {}
-- Classes' names, by class ID (Forever's: no Death Knight nor Monk).
local CLASS_NAMES = {
    enUS = {
        [1] = "Warrior",
        [2] = "Paladin",
        [3] = "Hunter",
        [4] = "Rogue",
        [5] = "Priest",
        [7] = "Shaman",
        [8] = "Mage",
        [9] = "Warlock",
        [11] = "Druid",
    },
    frFR = {
        [1] = "Guerrier",
        [2] = "Paladin",
        [3] = "Chasseur",
        [4] = "Voleur",
        [5] = "Prêtre",
        [7] = "Chaman",
        [8] = "Mage",
        [9] = "Démoniste",
        [11] = "Druide",
    },
}
C_CreatureInfo = {
    GetCreatureFamilyInfo = function(familyID)
        return { name = world.creatureFamilies[familyID] or ("Family " .. familyID) }
    end,
    -- nil for a class the client doesn't have.
    GetClassInfo = function(classID)
        local name = CLASS_NAMES[TEST_LOCALE][classID]
        return name and { className = name, classFile = CLASS_NAMES.enUS[classID]:upper(), classID = classID }
    end,
    -- nil for a race the client doesn't have.
    GetRaceInfo = function(raceID)
        local race = RACES[raceID]
        return race and { raceName = race[TEST_LOCALE], clientFileString = race.file, raceID = raceID }
    end,
}
-- The factions' names (FACTION_ALLIANCE, FACTION_HORDE), the same in both languages.
FACTION_ALLIANCE = "Alliance"
FACTION_HORDE = "Horde"

-- world.factions[factionID]: a faction the client knows, { name, currentStanding } (its
-- raw standing: Neutral 0, Friendly 3000, Exalted 42000).
world.factions = {}
C_Reputation = {
    GetFactionDataByID = function(factionID)
        local faction = world.factions[factionID]
        return faction
            and {
                factionID = factionID,
                name = faction.name,
                currentStanding = faction.currentStanding or 0,
            }
    end,
}
-- The standings' names, Hated to Exalted, in the client's language.
local STANDING_LABELS = {
    enUS = { "Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted" },
    frFR = { "Détesté", "Hostile", "Inamical", "Neutre", "Amical", "Honoré", "Révéré", "Exalté" },
}
for index, label in ipairs(STANDING_LABELS[TEST_LOCALE]) do
    _G["FACTION_STANDING_LABEL" .. index] = label
end

-- world.exploredMapTextures[uiMapID]: the explored-area pieces the client lists for the
-- map, { fileDataIDs, offsetX, offsetY, textureWidth, textureHeight, isShownByMouseOver }.
world.exploredMapTextures = {}
C_MapExplorationInfo = {
    GetExploredMapTextures = function(uiMapID)
        return world.exploredMapTextures[uiMapID] or {}
    end,
}

-- UI globals ---------------------------------------------------------------------------

-- world.tooltipOwner: the frame owning it (SetOwner, or a test hovering one: world:HoverZoneText);
-- world.tooltipShown: whether it shows.
GameTooltip = {
    SetOwner = function(_, owner)
        world.tooltipOwner = owner
    end,
    SetBagItem = NoOp,
    SetItemByID = function(_, itemID)
        world.tooltip = itemID
    end,
    SetHyperlink = function(_, link)
        world.tooltip = link
    end,
    -- world.tooltipColors[n]: line n's colour, { r, g, b } (the title's: world.tooltipColor).
    SetText = function(_, text, r, g, b)
        world.tooltip = text
        world.tooltipColor = { r, g, b }
        world.tooltipLines = {}
        world.tooltipColors = {}
    end,
    AddLine = function(_, text, r, g, b)
        table.insert(world.tooltipLines, text)
        world.tooltipColors = world.tooltipColors or {}
        world.tooltipColors[#world.tooltipLines] = { r, g, b }
    end,
    -- One line: "left: right", in the left side's colour.
    AddDoubleLine = function(_, left, right, r, g, b)
        table.insert(world.tooltipLines, left .. ": " .. right)
        world.tooltipColors = world.tooltipColors or {}
        world.tooltipColors[#world.tooltipLines] = { r, g, b }
    end,
    NumLines = function()
        return #world.tooltipLines
    end,
    GetName = function()
        return "GameTooltip"
    end,
    Show = function()
        world.tooltipShown = true
    end,
    Hide = function()
        world.tooltipShown = false
        world.tooltipOwner = nil
    end,
    IsOwned = function(_, owner)
        return world.tooltipOwner ~= nil and world.tooltipOwner == owner
    end,
    -- name, unit token: the unit under the mouse while a unit tooltip shows,
    -- both secret at times (world.secretTooltipUnit).
    GetUnit = function()
        if world.mouseoverLevel and world.secretTooltipUnit then
            return world:Secret("Unit"), world:Secret("mouseover")
        elseif world.mouseoverLevel then
            return "Unit", "mouseover"
        end
        return nil
    end,
}
GameTooltip_Hide = NoOp

-- The font strings of its lines (SharedTooltipTemplates' $parentTextLeft<n>).
for index = 1, 30 do
    _G["GameTooltipTextLeft" .. index] = {
        GetText = function()
            return world.tooltipLines[index]
        end,
        SetText = function(_, text)
            world.tooltipLines[index] = text
        end,
    }
end

function GameTooltip_AddNormalLine(tooltip, text)
    tooltip:AddLine(text)
end

-- In red, as Blizzard's (GameTooltip_AddColoredLine with RED_FONT_COLOR).
function GameTooltip_AddErrorLine(tooltip, text)
    tooltip:AddLine(text, RED_FONT_COLOR:GetRGB())
end

function GameTooltip_AddInstructionLine(tooltip, text)
    tooltip:AddLine(text)
end

function GameTooltip_AddHighlightLine(tooltip, text)
    tooltip:AddLine(text)
end

-- Plain copper amounts are enough to compare tooltip lines.
GameTooltipMoneyFormat = {}
MoneyFormatterUtil = {
    FormatMoney = function(copper, config)
        assert(config == GameTooltipMoneyFormat, "tooltip money format")
        return tostring(copper) .. "c"
    end,
}

UIErrorsFrame = {
    AddMessage = function(_, message)
        table.insert(world.errors, message)
    end,
    AddExternalErrorMessage = function(_, message)
        table.insert(world.errors, message)
    end,
    AddExternalWarningMessage = function(_, message)
        table.insert(world.warnings, message)
    end,
}

NAVIGATION_DESTINATION_REACHED_MESSAGE = "You have reached your destination."

SOUNDKIT = setmetatable({}, {
    __index = function(_, name)
        return name
    end,
})

-- world.sounds: the sounds played, by SOUNDKIT name.
world.sounds = {}
PlaySound = function(sound)
    table.insert(world.sounds, sound)
end

-- The world map's own: its quest objectives filter (questPOI), its map pin rule, its
-- cursor (world.mapCursor), the corpse (world.corpse: mapID -> { x, y }), a map's level
-- range (world.mapLevels: mapID -> { low, high }), the area named at a zone's point
-- (world.areaNames: mapID -> name), and the quest the quest log's hovered entry lights up
-- (world.logHighlight).
world.cvars.questpoi = "1"
world.corpse = {}
world.mapLevels = {}
world.areaNames = {}

function GetCVarBool(name)
    return C_CVar.GetCVar(name) == "1"
end

Enum.GameRule = { WorldMapTrackingPinDisabled = 1 }
C_GameRules = {
    IsGameRuleActive = function()
        return false
    end,
}

function SetCursor(cursor)
    world.mapCursor = cursor
end

function ResetCursor()
    world.mapCursor = nil
end

C_DeathInfo = {
    GetCorpseMapPosition = function(mapID)
        local corpse = world.corpse[mapID]
        return corpse and CreateVector2D(corpse.x, corpse.y)
    end,
}

C_Map.GetMapLevels = function(mapID)
    local levels = world.mapLevels[mapID]
    if levels then
        return levels[1], levels[2], 0, 0
    end
    return 0, 0, 0, 0
end

MapUtil = {
    FindBestAreaNameAtMouse = function(mapID)
        return world.areaNames[mapID]
    end,
    -- The map the world map opens on (Blizzard's MapUtil): the player's best map, else
    -- the nearest of its parents with art, else the fallback world map.
    GetDisplayableMapForPlayer = function()
        local mapID = C_Map.GetBestMapForUnit("player")
        while mapID and mapID ~= 0 do
            if C_Map.MapHasArt(mapID) then
                return mapID
            end
            local info = C_Map.GetMapInfo(mapID)
            mapID = info and info.parentMapID or 0
        end
        return C_Map.GetFallbackWorldMapID()
    end,
}

-- Difficulty colours by level against the player's, as DifficultyUtil's (enough to tell apart).
QuestDifficultyColors = {
    impossible = CreateColor(1, 0.1, 0.1),
    difficult = CreateColor(1, 0.82, 0),
    standard = CreateColor(0.25, 0.75, 0.25),
    trivial = CreateColor(0.5, 0.5, 0.5),
}
function GetQuestDifficultyColor(level)
    local difference = level - world.player.level
    if difference >= 5 then
        return QuestDifficultyColors.impossible
    elseif difference >= -2 then
        return QuestDifficultyColors.difficult
    elseif difference >= -8 then
        return QuestDifficultyColors.standard
    end
    return QuestDifficultyColors.trivial
end

function RGBTableToColorCode(color)
    local r, g, b = color:GetRGB()
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

FONT_COLOR_CODE_CLOSE = "|r"

POIButtonHighlightManager = {
    GetQuestID = function()
        return world.logHighlight
    end,
}

-- Quest tooltips (QuestPinMixin's lines): world.questLog entries' `waypoint` ({ x, y } on
-- any map: where the game sends the player next) and `waypointText`; `noData` (its data
-- not loaded), `isBonus` (a bonus objective).
function HaveQuestData(questID)
    local quest = FindQuest(questID)
    return quest ~= nil and not quest.noData
end

function QuestUtils_IsQuestBonusObjective(questID)
    local quest = FindQuest(questID)
    return quest ~= nil and quest.isBonus == true
end

function QuestUtils_IsQuestWatched(questID)
    return WatchIndex(questID) ~= nil
end

function SetQuestTitleLevelAndDifficultyColor(_, title)
    return title
end

QuestUtils_AddQuestTypeToTooltip = NoOp
GameTooltip_CheckAddQuestTimeToTooltip = NoOp

C_QuestLog.GetNextWaypointText = function(questID)
    local quest = FindQuest(questID)
    return quest and quest.waypointText
end

C_QuestLog.GetNextWaypointForMap = function(questID, uiMapID)
    local quest = FindQuest(questID)
    if quest and quest.waypoint and (not quest.waypoint.mapID or quest.waypoint.mapID == uiMapID) then
        return quest.waypoint.x, quest.waypoint.y
    end
end

function GetNumQuestItemDrops()
    return 0
end

function GetNumQuestLeaderBoards(logIndex)
    local quest = world.questLog[logIndex]
    return quest and quest.objectives and #quest.objectives or 0
end

function GetQuestLogLeaderBoard(index, logIndex)
    local objective = world.questLog[logIndex].objectives[index]
    return objective.text, "monster", objective.finished
end

GetQuestLogItemDrop = GetQuestLogLeaderBoard

QUEST_DASH = "- "
GREEN_FONT_COLOR = CreateColor(0.1, 1, 0.1)
MAP_PIN_SHARING = "Map Pin"
MAP_PIN_SHARING_TOOLTIP = "<Shift Click to Share>"
MAP_PIN_REMOVE = "<Ctrl Click to Remove>"
FLIGHT_MAP_CLICK_TO_ZOOM_IN = "<Click to Zoom In>"
CORPSE_RED = "|cffff2020Corpse|r"
MAX_PARTY_MEMBERS = 4
MAX_RAID_MEMBERS = 40

function GameTooltip_SetTitle(tooltip, text)
    tooltip:SetText(text)
end

function GameTooltip_AddColoredLine(tooltip, text)
    tooltip:AddLine(text)
end

function UnitInSubgroup()
    return true
end

QuestUtil = {
    CanRemoveQuestWatch = function()
        return true
    end,
}

-- A quest's link put in chat by Shift Click, while the chat edit box is open (world.chatBoxOpen).
function ChatFrameUtil.TryInsertQuestLinkForQuestID(questID)
    if IsModifiedClick("CHATLINK") and world.chatBoxOpen then
        table.insert(world.chatLinks, "quest:" .. questID)
        return true
    end
    return false
end

-- Slash commands, as in the client: addons fill SlashCmdList and SLASH_<KEY>n, and
-- every chat line moves them into hash_SlashCmdList (keyed by the uppercase
-- command) and into the proxy table behind SlashCmdList.
SlashCmdList = setmetatable({}, { __index = {} })
hash_SlashCmdList = {}
hash_ChatTypeInfoList = {}

local function ImportSlashCommands()
    local proxy = getmetatable(SlashCmdList).__index
    for key, handler in pairs(SlashCmdList) do
        local i = 1
        local tag = _G["SLASH_" .. key .. i]
        while tag do
            hash_SlashCmdList[tag:upper()] = handler
            hash_ChatTypeInfoList[tag:upper()] = key
            i = i + 1
            tag = _G["SLASH_" .. key .. i]
        end
        proxy[key] = handler
    end
    wipe(SlashCmdList)
end

-- Chat tabs, as the client sets them up: ChatFrame1 (General) shows system
-- messages, ChatFrame2 (Combat Log) doesn't; ChatFrame3 is a tab the player
-- made for conversations, so what players say shows in two windows.
-- world.prints lists ChatFrame1's lines (text only); each frame's `lines`
-- keeps { text, r, g, b, id }.
ChatTypeInfo = { SYSTEM = { r = 1, g = 1, b = 0, id = 1 } }

local ChatFrameMethods = {}

function ChatFrameMethods:AddMessage(text, r, g, b, id)
    table.insert(self.lines, { text = text, r = r, g = g, b = b, id = id })
    if self == DEFAULT_CHAT_FRAME then
        table.insert(world.prints, text)
    end
end

function ChatFrameMethods:ContainsMessageGroup(group)
    return tContains(self.messageTypeList, group)
end

local function CreateChatFrame(name, groups)
    _G[name] = setmetatable({ lines = {}, messageTypeList = groups }, { __index = ChatFrameMethods })
    return _G[name]
end

local CONVERSATION_GROUPS = { "SAY", "YELL", "EMOTE", "PARTY", "RAID", "INSTANCE_CHAT", "WHISPER", "CHANNEL" }

CHAT_FRAMES = { "ChatFrame1", "ChatFrame2", "ChatFrame3" }
DEFAULT_CHAT_FRAME = CreateChatFrame("ChatFrame1", { "GUILD", "SYSTEM", "LOOT", unpack(CONVERSATION_GROUPS) })
CreateChatFrame("ChatFrame2", { "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN" })
CreateChatFrame("ChatFrame3", CONVERSATION_GROUPS)

-- world.chatLinks: links put in the chat edit box (Shift Click on a link).
function ChatFrameUtil.InsertLink(link)
    table.insert(world.chatLinks, link)
    return true
end

function ChatFrameUtil.ForEachChatFrame(func)
    for _, frameName in pairs(CHAT_FRAMES) do
        func(_G[frameName])
    end
end

-- world.eventRegistry[event] = { [owner] = callback }, nil once empty.
EventRegistry = {
    RegisterCallback = function(_, event, callback, owner)
        world.eventRegistry[event] = world.eventRegistry[event] or {}
        world.eventRegistry[event][owner] = callback
    end,
    UnregisterCallback = function(_, event, owner)
        local callbacks = world.eventRegistry[event]
        if callbacks then
            callbacks[owner] = nil
            if next(callbacks) == nil then
                world.eventRegistry[event] = nil
            end
        end
    end,
    TriggerEvent = function(_, event, ...)
        for owner, callback in pairs(world.eventRegistry[event] or {}) do
            callback(owner, ...)
        end
    end,
}

ACCEPT = "Accept"
DECLINE = "Decline"
OKAY = "Okay"
NONE = "None"
CANCEL = "Cancel"
CLOSE = "Close"

function strtrim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Name completion for edit boxes (Blizzard_AutoComplete): dialogs only declare it.
C_AutoComplete = {
    GetAutoCompleteResults = function()
        return {}
    end,
}
AUTOCOMPLETE_LIST = { MAIL = { include = 1, exclude = 0 } }

-- Named dialogs (StaticPopupDialogs): the last one shown is world.dialog. Its
-- edit box, when it has one, is a child EditBox; OnShow runs once shown, like the client.
StaticPopupDialogs = {
    PARTY_INVITE = { text = "%s" },
}

function StaticPopup_Show(which, textArg1, textArg2, data)
    local info = assert(StaticPopupDialogs[which], "Dialog " .. which .. " does not exist.")
    local dialog = NewRegion({ frameType = "Frame", which = which, info = info, data = data })
    dialog.text = info.text:format(textArg1, textArg2)
    if info.hasEditBox then
        local editBox = NewRegion({ frameType = "EditBox", parent = dialog })
        function dialog.GetEditBox()
            return editBox
        end
    end
    world.dialog = dialog
    if info.OnShow then
        info.OnShow(dialog, data)
    end
    return dialog
end

function StaticPopup_StandardEditBoxOnEscapePressed(editBox)
    editBox:GetParent():Hide()
end

function StaticPopup_Hide(which)
    table.insert(world.hiddenPopups, which)
    -- The invite dialog declines an invite still pending when hidden (its OnHide).
    if which == "PARTY_INVITE" and world.pendingInvite then
        DeclineGroup()
    end
    if world.dialog and world.dialog.which == which then
        world.dialog:Hide()
    end
end

-- Records the popup data ({ text, text_arg1, text_arg2, callback }); tests accept it by calling callback.
function StaticPopup_ShowCustomGenericConfirmation(data)
    table.insert(world.popups, data)
end

function ReloadUI()
    world.reloaded = true
end

-- Item and world object tooltip post-calls, in registration order.
world.tooltipPostCalls = {}
world.objectTooltipPostCalls = {}
world.unitTooltipPostCalls = {}
world.sellPriceLinePostCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(dataType, callback)
        if dataType == Enum.TooltipDataType.Object then
            table.insert(world.objectTooltipPostCalls, callback)
            return
        end
        if dataType == Enum.TooltipDataType.Unit then
            table.insert(world.unitTooltipPostCalls, callback)
            return
        end
        assert(dataType == Enum.TooltipDataType.Item, "only item, unit and object tooltips are modelled")
        table.insert(world.tooltipPostCalls, callback)
    end,
    AddLinePostCall = function(lineType, callback)
        assert(lineType == Enum.TooltipDataLineType.SellPrice, "only the sell price line is modelled")
        table.insert(world.sellPriceLinePostCalls, callback)
    end,
}

NORMAL_FONT_COLOR = CreateColor(1, 0.82, 0)
GRAY_FONT_COLOR = CreateColor(0.5, 0.5, 0.5)
HIGHLIGHT_FONT_COLOR = CreateColor(1, 1, 1)
DISABLED_FONT_COLOR = CreateColor(0.498, 0.498, 0.498)
UNKNOWN = "Unknown"
PARENS_TEMPLATE = "(%s)"
KEY_ENTER = "Enter"
KEY_ESCAPE = "Escape"
BACK = "Back"
QUESTS_LABEL = "Quests"
DUNGEONS = "Dungeons"
RAIDS = "Raids"
FILTER = "Filter"
CATEGORIES = "Categories"
OTHER = ({ enUS = "Other", frFR = "Autre" })[TEST_LOCALE]
CHECK_ALL = "Check All"
UNCHECK_ALL = "Uncheck All"
RAID_FRAME_SORT_LABEL = "Sort By"
STATUS = "Status"
LEVEL = "Level"
-- Blizzard_Menu's responses a menu entry's callback returns.
MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }

-- Blizzard frames ------------------------------------------------------------------------

ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags")
ContainerFrameCombinedBags:SetSize(400, 300)

world.buttons = {}
for slot = 1, BAG_SIZE do
    local button = CreateFrame("Button", nil, ContainerFrameCombinedBags)
    button.id = slot
    function button:GetBagID()
        return 0
    end
    world.buttons[slot] = button
end

function ContainerFrameCombinedBags:EnumerateValidItems()
    return ipairs(world.buttons)
end
ContainerFrameCombinedBags.UpdateItems = NoOp

-- Separate bag frames, used when bags aren't combined: the backpack (its own
-- buttons, world.backpackButtons), then a bag (no slots).
world.backpackButtons = {}
for index = 1, 2 do
    local frame = CreateFrame("Frame", "ContainerFrame" .. index)
    frame.shown = false
    frame:SetSize(200, 150)
    local buttons = index == 1 and world.backpackButtons or {}
    if index == 1 then
        for slot = 1, BAG_SIZE do
            local button = CreateFrame("Button", nil, frame)
            button.id = slot
            function button:GetBagID()
                return 0
            end
            buttons[slot] = button
        end
    end
    function frame:EnumerateValidItems()
        return ipairs(buttons)
    end
    function frame:MatchesBagID(bagID)
        return bagID == index - 1
    end
    frame.UpdateItems = NoOp
end

function ContainerFrameCombinedBags:MatchesBagID(bagID)
    return bagID >= Enum.BagIndex.Backpack and bagID <= NUM_TOTAL_EQUIPPED_BAG_SLOTS
end

ContainerFrameContainer = { ContainerFrames = { ContainerFrame1, ContainerFrame2 } }

-- Blizzard's own bag redraws (ContainerFrame.lua): BAG_UPDATE marks the shown
-- frames holding the bag dirty, and an OnUpdate cleans them (Update, then
-- UpdateItems once their items have loaded: here at once). BAG_NEW_ITEMS_UPDATED
-- updates a shown frame at once, QUEST_ACCEPTED and UNIT_QUEST_LOG_CHANGED
-- ("player") too (UpdateIfShown).
do
    local bagFrames = { ContainerFrameCombinedBags, ContainerFrame1, ContainerFrame2 }
    local dirty = {}
    local updater = CreateFrame("Frame")
    for _, event in ipairs({ "BAG_UPDATE", "BAG_NEW_ITEMS_UPDATED", "QUEST_ACCEPTED", "UNIT_QUEST_LOG_CHANGED" }) do
        updater:RegisterEvent(event)
    end
    updater:SetScript("OnEvent", function(_, event, arg)
        for _, frame in ipairs(bagFrames) do
            if frame:IsShown() then
                if event == "BAG_UPDATE" then
                    if frame:MatchesBagID(arg) and not tContains(dirty, frame) then
                        table.insert(dirty, frame)
                    end
                elseif event ~= "UNIT_QUEST_LOG_CHANGED" or arg == "player" then
                    frame:UpdateItems()
                end
            end
        end
    end)
    updater:SetScript("OnUpdate", function()
        local frames = dirty
        dirty = {}
        for _, frame in ipairs(frames) do
            frame:UpdateItems()
        end
    end)
end

-- Re-anchors every open bag frame, wherever the player put it: the first one to
-- the screen at BAG_ANCHOR, each other one on top of the one before it.
world.BAG_ANCHOR = { "BOTTOMRIGHT", "BOTTOMRIGHT", -4, 100 }
world.BAG_SPACING = 5
function UpdateContainerFrameAnchors()
    local point, relativePoint, x, y = unpack(world.BAG_ANCHOR)
    local previousBag
    for _, frame in ipairs({ ContainerFrameCombinedBags, unpack(ContainerFrameContainer.ContainerFrames) }) do
        if frame:IsShown() then
            frame:ClearAllPoints()
            if previousBag then
                frame:SetPoint("BOTTOMRIGHT", previousBag, "TOPRIGHT", 0, world.BAG_SPACING)
            else
                frame:SetPoint(point, UIParent, relativePoint, x, y)
            end
            previousBag = frame
        end
    end
end

ERR_NOT_IN_COMBAT = "You can't do that while in combat"
OBJECTIVES_VIEW_IN_QUESTLOG = "Open Quest Details"
QUEST_LOG = "Quest Log"
SEARCH = "Search"

-- A few UI panels: CharacterFrame (left), CinematicFrame (full screen), LootFrame (Edit Mode).
for name, area in pairs({ CharacterFrame = "left", CinematicFrame = "full", LootFrame = "left" }) do
    local frame = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
    frame.shown = false
    RegisterUIPanel(frame, { area = area })
end

-- BagSearch_OnTextChanged
BagItemSearchBox = CreateFrame("EditBox")
BagItemSearchBox:SetScript("OnTextChanged", function(box)
    C_Container.SetItemSearch(box:GetText())
end)

BankFrame = CreateFrame("Frame")
BankFrame.shown = false

-- Shown with the bank, on its first tab: its buttons (world.bankButtons) hold
-- the slots of CharacterBankTab_1.
BankPanel = CreateFrame("Frame")
BankPanel.shown = false
world.bankButtons = {}
for slot = 1, BAG_SIZE do
    local button = CreateFrame("Button", nil, BankPanel)
    function button:GetItemLocation()
        return ItemLocation:CreateFromBagAndSlot(Enum.BagIndex.CharacterBankTab_1, slot)
    end
    world.bankButtons[slot] = button
end
-- Like the button pool it enumerates: the buttons are the keys.
local bankButtonSet = {}
for _, button in ipairs(world.bankButtons) do
    bankButtonSet[button] = true
end
function BankPanel:EnumerateValidItems()
    return pairs(bankButtonSet)
end
BankPanel.GenerateItemSlotsForSelectedTab = NoOp
BankPanel.RefreshAllItemsForSelectedTab = NoOp

-- The Send Mail tab: its To box, and its attachments, world.mailAttachments
-- (item IDs by attachment index, with gaps like the client's).
ATTACHMENTS_MAX_SEND = 12
SendMailNameEditBox = CreateFrame("EditBox")

function HasSendMailItem(index)
    return world.mailAttachments[index] ~= nil
end

-- name, itemID, texture, count, quality: the name is the item ID.
function GetSendMailItem(index)
    local itemID = world.mailAttachments[index]
    if itemID then
        return itemID, itemID, nil, 1, 1
    end
end

for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame" }) do
    _G[name] = CreateFrame("Frame")
    _G[name].shown = false
end

-- The merchant's Sell All Junk button: `enabled`, and its icon desaturated while disabled.
MerchantSellAllJunkButton = CreateFrame("Button")
MerchantSellAllJunkButton.Icon = MerchantSellAllJunkButton:CreateTexture()
MerchantSellAllJunkButton:SetEnabled(false)

-- The merchant's items tab (selectedTab 1; 2 is buyback) shows world.merchantItems
-- MERCHANT_ITEMS_PER_PAGE per page, from index (page - 1) * 10 + 1, in
-- MerchantItem1..10 (the slot's `itemID`, nil when empty). The page arrows show
-- past one page and are enabled toward other pages. The filter dropdown is
-- hidden, as on Forever (the MerchantFilterDisabled game rule).
MERCHANT_ITEMS_PER_PAGE = 10
MerchantFrame.page = 1
MerchantFrame.selectedTab = 1
MerchantFrame.FilterDropdown = CreateFrame("DropdownButton", nil, MerchantFrame)
MerchantFrame.FilterDropdown:Hide()
for slot = 1, MERCHANT_ITEMS_PER_PAGE do
    CreateFrame("Frame", "MerchantItem" .. slot, MerchantFrame)
end
MerchantPrevPageButton = CreateFrame("Button", nil, MerchantFrame)
MerchantNextPageButton = CreateFrame("Button", nil, MerchantFrame)
-- Shown on the items tab of a merchant who can repair, like MerchantFrame_UpdateRepairButtons.
MerchantRepairAllButton = CreateFrame("Button", nil, MerchantFrame)
MerchantFrame_CloseStackSplitFrame = NoOp

local function UpdateMerchantInfo()
    local numItems = GetMerchantNumItems()
    for slot = 1, MERCHANT_ITEMS_PER_PAGE do
        local index = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE + slot
        _G["MerchantItem" .. slot].itemID = world.merchantItems[index]
    end
    local paged = numItems > MERCHANT_ITEMS_PER_PAGE
    MerchantPrevPageButton:SetShown(paged)
    MerchantPrevPageButton:SetEnabled(paged and MerchantFrame.page > 1)
    MerchantNextPageButton:SetShown(paged)
    MerchantNextPageButton:SetEnabled(paged and MerchantFrame.page < math.ceil(numItems / MERCHANT_ITEMS_PER_PAGE))
end

-- Runs when the merchant opens, on page turns, tab clicks and bag changes.
-- Enables Sell All Junk with poor items only.
function MerchantFrame_Update()
    if MerchantFrame.selectedTab == 1 then
        UpdateMerchantInfo()
    end
    MerchantRepairAllButton:SetShown(MerchantFrame.selectedTab == 1 and CanMerchantRepair())
    local hasJunkItems = C_MerchantFrame.GetNumJunkItems() > 0
    MerchantSellAllJunkButton.Icon:SetDesaturated(not hasJunkItems)
    MerchantSellAllJunkButton:SetEnabled(hasJunkItems)
end

-- The zone name above the minimap; hovering it fills GameTooltip through
-- Minimap_SetTooltip, like Blizzard_Minimap.
MinimapCluster = { ZoneTextButton = CreateFrame("Button") }

function Minimap_SetTooltip()
    if GameTooltip:IsOwned(MinimapCluster.ZoneTextButton) then
        GameTooltip:SetText(GetRealZoneText())
        GameTooltip:Show()
    end
end

-- The lines of the zone name's tooltip.
function world:HoverZoneText()
    self.tooltipOwner = MinimapCluster.ZoneTextButton
    Minimap_SetTooltip()
    self.tooltipOwner = nil
    return self.tooltipLines
end

-- World API for tests ------------------------------------------------------------------------

function world:Fire(event, ...)
    if event == "PLAYER_LOGIN" then
        self.loggedIn = true
    end
    for _, frame in ipairs(self.frames) do
        if (frame.events[event] or frame.allEvents) and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

-- Runs the callbacks queued for the next frame, then the OnUpdate scripts (and their
-- hooks) of visible frames, `elapsed` seconds after the last frame (none by default).
function world:NextFrame(elapsed)
    local callbacks = self.nextFrameCallbacks
    self.nextFrameCallbacks = {}
    for _, callback in ipairs(callbacks) do
        callback()
    end
    for _, frame in ipairs(self.frames) do
        if (frame.scripts.OnUpdate or frame.hooks.OnUpdate) and frame:IsVisible() then
            frame:RunScript("OnUpdate", elapsed or 0)
        end
    end
end

-- Runs `seconds` of frames at 30 a second, the clock moving with them (timers don't run).
function world:RunFrames(seconds)
    local step = 1 / 30
    for _ = 1, math.ceil(seconds / step - 1e-9) do
        self.now = self.now + step
        self:NextFrame(step)
    end
end

-- Advances the clock by `seconds`, running due timers in order (and a frame after each).
function world:Elapse(seconds)
    local target = self.now + seconds
    while true do
        local nextTimer
        for _, timer in ipairs(self.timers) do
            if not timer.cancelled and not timer.ran and timer.at <= target then
                if not nextTimer or timer.at < nextTimer.at then
                    nextTimer = timer
                end
            end
        end
        if not nextTimer then
            self.now = target
            return
        end
        self.now = nextTimer.at
        if nextTimer.interval then
            nextTimer.at = nextTimer.at + nextTimer.interval
        else
            nextTimer.ran = true
        end
        nextTimer.callback()
        self:NextFrame()
    end
end

-- Like the client, PLAYER_REGEN_DISABLED fires just before the combat lockdown starts.
function world:EnterCombat()
    self:Fire("PLAYER_REGEN_DISABLED")
    self.inCombat = true
end

function world:LeaveCombat()
    self.inCombat = false
    self:Fire("PLAYER_REGEN_ENABLED")
end

-- Tickers still running, every feature's.
function world:TickerCount()
    local count = 0
    for _, timer in ipairs(self.timers) do
        if timer.interval and not timer.cancelled then
            count = count + 1
        end
    end
    return count
end

function world:Setting(path)
    return assert(self.settings["ForeverEnhanced." .. path], "no setting " .. path)
end

-- The settings row of `setting`: its initializer.
local function SettingRow(setting)
    for _, category in ipairs(world.categories) do
        for _, item in ipairs(category.items) do
            if item.setting == setting then
                return item
            end
        end
    end
    error("no row for setting " .. setting.name)
end

-- The settings row of the setting at `path`: its initializer.
function world:SettingRow(path)
    return SettingRow(self:Setting(path))
end

-- Checks (or unchecks) the option labeled `label` in the checkbox dropdown of
-- the setting at `path`, like a click in its menu (Blizzard's
-- Settings.CreateDropdownOptionInserter: the option's bit flips in the mask).
function world:CheckSettingOption(path, label, checked)
    local setting = self:Setting(path)
    for _, option in ipairs(SettingRow(setting).options) do
        if option.checkbox and option.label == label then
            local flag = math.floor(2 ^ (option.value - 1))
            local mask = setting:GetValue()
            if (bit.band(mask, flag) ~= 0) ~= checked then
                setting:SetValue(checked and mask + flag or mask - flag)
            end
            return
        end
    end
    error("no option " .. label .. " in " .. path)
end

-- The settings panel's button row labeled `label`: its initializer (`data.buttonClick`,
-- `predicate`) and the category it's on.
-- The checkbox labeled `label` that has a button beside it.
function world:SettingsButton(label)
    for _, category in ipairs(self.categories) do
        for _, item in ipairs(category.items) do
            if item.data and item.data.OnButtonClick and item.data.name == label then
                return item, category
            end
        end
    end
    error("no settings button " .. tostring(label))
end

function world:SetAlt(down)
    self.alt = down
    self:Fire("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end

-- Our click shield over a bag button, if one was ever created.
function world:Shield(slot)
    for _, frame in ipairs(self.frames) do
        if frame.parent == self.buttons[slot] and frame.itemButton then
            return frame
        end
    end
end

function world:IsShielded(slot)
    local shield = self:Shield(slot)
    return shield ~= nil and shield.shown
end

function world:ClickShield(slot, mouseButton)
    local shield = assert(self:Shield(slot), "no shield on slot " .. slot)
    shield.scripts.OnClick(shield, mouseButton)
end

function world:AltClick(slot)
    self:SetAlt(true)
    self:ClickShield(slot, "LeftButton")
    self:SetAlt(false)
end

-- Returns the entries of the item menu it opened, or nil.
function world:AltRightClick(slot)
    self.contextMenu = nil
    self:SetAlt(true)
    self:ClickShield(slot, "RightButton")
    self:SetAlt(false)
    return self.contextMenu and self:ContextMenu()
end

-- The entry of `menu` (a list of entries) with this text.
function world:MenuEntry(menu, text)
    for _, entry in ipairs(menu) do
        if entry.text == text then
            return entry
        end
    end
end

-- The shown dialog (StaticPopup_Show), or nil.
function world:Dialog()
    local dialog = self.dialog
    return dialog and dialog.shown and dialog or nil
end

local function ShownDialog()
    return assert(world:Dialog(), "no dialog shown")
end

-- Replaces the text of the dialog's edit box, as the player typing.
function world:TypeInDialog(text)
    ShownDialog():GetEditBox().text = text
end

-- Enter in the dialog's edit box.
function world:PressEnterInDialog()
    local dialog = ShownDialog()
    dialog.info.EditBoxOnEnterPressed(dialog:GetEditBox(), dialog.data)
end

-- Clicks the dialog's first (accept) or second (cancel) button; both hide it.
function world:ClickDialogButton(index)
    local dialog = ShownDialog()
    local handler = index == 1 and dialog.info.OnAccept or dialog.info.OnCancel
    if handler then
        handler(dialog, dialog.data)
    end
    dialog:Hide()
end

-- Our frame laid over a bag button holding a texture with one of `atlases`, if any.
local function OverlayWith(slot, atlases)
    for _, texture in ipairs(world.textures) do
        local owner = texture.owner
        if atlases[texture.atlas] and owner.parent == world.buttons[slot] then
            return owner
        end
    end
end

local LOCK_ATLASES = { ["QuestSharing-Padlock"] = true, ["bankslot-icon-lock"] = true }

-- Whether a bag button shows our junk coin.
function world:JunkCoin(slot)
    local holder = OverlayWith(slot, { ["bags-junkcoin"] = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows our auction house mark.
function world:AuctionMark(slot)
    local holder = OverlayWith(slot, { auctioneer = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows one of our mark glows (auction house, bank, mail), pulsing.
function world:Glow(slot)
    for _, texture in ipairs(self.textures) do
        local owner = texture.owner
        if
            texture.atlas == "bags-glow-orange"
            and owner.parent == self.buttons[slot]
            and owner.shown
            and owner.animationGroups[1].playing
        then
            return true
        end
    end
    return false
end

-- Whether a bag button shows our leftover quest item mark.
function world:LeftoverMark(slot)
    local holder = OverlayWith(slot, { ["UI-LFG-ReadyMark"] = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows our bank mark.
function world:BankMark(slot)
    local holder = OverlayWith(slot, { banker = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows our mail mark.
function world:MailMark(slot)
    local holder = OverlayWith(slot, { mailbox = true })
    return holder ~= nil and holder.shown
end

-- Describes the lock indicator on a bag button: "" (never drawn), "hidden",
-- or "<atlas> <width>x<height> <anchor>[+shadow]".
function world:Indicator(slot)
    local holder = OverlayWith(slot, LOCK_ATLASES)
    if not holder then
        return ""
    end
    if not holder.shown then
        return "hidden"
    end

    local glyph, shadow
    for _, texture in ipairs(self.textures) do
        if texture.owner == holder and texture.atlas then
            if texture.desaturated then
                shadow = texture.shown and texture or nil
            else
                glyph = texture
            end
        end
    end
    return ("%s %dx%d %s%s"):format(
        glyph.atlas,
        math.floor(glyph.width),
        math.floor(glyph.height),
        glyph.point,
        shadow and "+shadow" or ""
    )
end

-- Applies a requested sort: new slot i receives the item of old slot permutation[i].
function world:ApplySort(permutation)
    assert(self.sortRequested, "no sort was requested")
    self.sortRequested = false
    local old = self.bags[0]
    local sorted = {}
    for slot = 1, BAG_SIZE do
        sorted[slot] = old[permutation[slot]]
    end
    self.bags[0] = sorted
end

function world:OpenMerchant()
    MerchantFrame.shown = true
    MerchantFrame.page = 1
    MerchantFrame.selectedTab = 1
    MerchantSellAllJunkButton:SetShown(C_MerchantFrame.IsSellAllJunkEnabled())
    MerchantFrame_Update()
    self:Fire("MERCHANT_SHOW")
end

-- Whether the merchant's Sell All Junk button can be clicked.
function world:IsSellAllJunkEnabled()
    return MerchantSellAllJunkButton.enabled and not MerchantSellAllJunkButton.Icon.desaturated
end

function world:CloseMerchant()
    MerchantFrame.shown = false
    self:Fire("MERCHANT_CLOSED")
end

-- Whether an addon frame laid over `frame` (a child of it) is shown.
local function HasShownOverlay(frame)
    for _, child in ipairs(world.frames) do
        if child.parent == frame and child:IsShown() then
            return true
        end
    end
    return false
end

-- The items of the merchant's page, e.g. "~M1 M2 ~M3": ~ marks a dimmed item.
function world:MerchantSlots()
    local slots = {}
    for slot = 1, MERCHANT_ITEMS_PER_PAGE do
        local item = _G["MerchantItem" .. slot]
        if item.itemID then
            table.insert(slots, (HasShownOverlay(item) and "~" or "") .. item.itemID)
        end
    end
    return table.concat(slots, " ")
end

-- Whether an addon glow shows on the merchant's Repair All button.
function world:IsRepairAllGlowing()
    for _, child in ipairs(world.frames) do
        if child.parent == MerchantRepairAllButton and child:IsVisible() then
            return true
        end
    end
    return false
end

-- The page arrows lit by an addon: "", "prev", "next" or "prev next".
function world:MerchantArrowGlows()
    local lit = {}
    if HasShownOverlay(MerchantPrevPageButton) then
        table.insert(lit, "prev")
    end
    if HasShownOverlay(MerchantNextPageButton) then
        table.insert(lit, "next")
    end
    return table.concat(lit, " ")
end

-- The player clicks a page arrow (delta -1 or 1), like MerchantNextPageButton_OnClick.
function world:TurnMerchantPage(delta)
    MerchantFrame.page = MerchantFrame.page + delta
    MerchantFrame_Update()
end

-- The player clicks the merchant's items tab (1) or buyback tab (2).
function world:SelectMerchantTab(tab)
    MerchantFrame.selectedTab = tab
    MerchantFrame_Update()
end

function world:MerchantSearchBox()
    for _, frame in ipairs(self.frames) do
        if frame.template == "SearchBoxTemplate" and frame.parent == MerchantFrame then
            return frame
        end
    end
end

-- The player types in the merchant's search box.
function world:SearchMerchant(text)
    local box = assert(self:MerchantSearchBox(), "no merchant search box")
    box.text = text
    box:RunScript("OnTextChanged", true)
end

-- The auction house UI is load-on-demand: AuctionHouseFrame exists once opened.
-- The game shows the frame before addons see AUCTION_HOUSE_SHOW.
function world:OpenAuctionHouse()
    AuctionHouseFrame = AuctionHouseFrame or CreateFrame("Frame")
    AuctionHouseFrame.shown = true
    self:Fire("AUCTION_HOUSE_SHOW")
end

function world:CloseAuctionHouse()
    AuctionHouseFrame.shown = false
    self:Fire("AUCTION_HOUSE_CLOSED")
end

-- Auctions: world.auctions = { { itemID, count, buyout }, ... }, what the
-- server lists. ReplicateItems sends them all a moment later (the list
-- REPLICATE_ITEM_LIST_UPDATE announces, read 0-based); browse and search
-- results arrive through world:ReceiveBrowseResults and its siblings.
local REPLICATE_SECONDS = 2

C_AuctionHouse = {
    ReplicateItems = function()
        world.replicateRequests = world.replicateRequests + 1
        C_Timer.NewTimer(REPLICATE_SECONDS, function()
            world:ReceiveReplicateList(world.auctions)
        end)
    end,
    GetNumReplicateItems = function()
        return #world.replicateList
    end,
    -- name, texture, count, qualityID, usable, level, levelType, minBid,
    -- minIncrement, buyoutPrice, bidAmount, highBidder, bidderFullName, owner,
    -- ownerFullName, saleStatus, itemID, hasAllInfo
    GetReplicateItemInfo = function(index)
        world.replicateReads = world.replicateReads + 1
        local auction = assert(world.replicateList[index + 1], "replicate index out of range")
        local itemID, count, buyout = auction[1], auction[2], auction[3]
        return nil, nil, count, 1, true, 1, "", buyout, 0, buyout, 0, nil, nil, nil, nil, 0, itemID, false
    end,
    GetBrowseResults = function()
        return world.browseResults
    end,
    GetNumCommoditySearchResults = function(itemID)
        return #(world.commodityResults[itemID] or {})
    end,
    GetCommoditySearchResultInfo = function(itemID, index)
        return world.commodityResults[itemID][index]
    end,
    GetNumItemSearchResults = function(itemKey)
        return #(world.itemResults[itemKey.itemID] or {})
    end,
    GetItemSearchResultInfo = function(itemKey, index)
        return world.itemResults[itemKey.itemID][index]
    end,
}

-- The full scan's list arrives: { { itemID, count, buyout }, ... }.
function world:ReceiveReplicateList(auctions)
    self.replicateList = auctions
    self:Fire("REPLICATE_ITEM_LIST_UPDATE")
end

-- Browse results arrive: { { itemKey = { itemID = 1 }, minPrice = 100 }, ... }.
function world:ReceiveBrowseResults(results)
    self.browseResults = results
    self:Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
end

-- A commodity's search results arrive: { { unitPrice = 100, quantity = 5 }, ... }.
function world:ReceiveCommodityResults(itemID, results)
    self.commodityResults[itemID] = results
    self:Fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemID)
end

-- An item's search results arrive: { { buyoutAmount = 100, quantity = 1 }, ... }.
function world:ReceiveItemResults(itemKey, results)
    self.itemResults[itemKey.itemID] = results
    self:Fire("ITEM_SEARCH_RESULTS_UPDATED", itemKey)
end

-- Clicks the merchant's Sell All Junk button: Blizzard shows its confirmation, then notifies.
function world:ClickSellAllJunk()
    EventRegistry:TriggerEvent("MerchantFrame.SellAllJunkButtonClicked")
end

-- Replaces the quest log: { { questID = 1, distance = 100, ... }, ... } (see Quests above).
-- A header with an `areaID` is filed under that area: its sort key holds the
-- area ID with bit 30 set, like the client's.
function world:SetQuests(quests)
    for _, quest in ipairs(quests) do
        if quest.isHeader and quest.areaID then
            quest.headerSortKey = 2 ^ 30 + quest.areaID
        end
    end
    self.questLog = quests
end

-- Places the map pin at (x, y) yards on map 1 (or uiMapID), like a Ctrl Click on the map.
function world:SetWaypoint(x, y, uiMapID)
    C_Map.SetUserWaypoint({ uiMapID = uiMapID or 1, position = { x = x / MAP_SIZE, y = y / MAP_SIZE } })
end

-- Moves the player to (x, y) yards on continent 0 (or continentID), or into an instance.
function world:StandAt(x, y, continentID, instanceID)
    self.position = { x = x, y = y, continentID = continentID or 0, instanceID = instanceID }
end

-- The player moved: { [questID] = new distance }.
function world:MoveTo(distances)
    for questID, distance in pairs(distances) do
        FindQuest(questID).distance = distance
    end
end

-- The player tracks or untracks a quest from the quest log or the tracker.
function world:TrackQuest(questID)
    C_QuestLog.AddQuestWatch(questID)
end

function world:UntrackQuest(questID)
    C_QuestLog.RemoveQuestWatch(questID)
end

-- The player accepts a quest: Blizzard's autoQuestWatch watches it from its
-- own QUEST_ACCEPTED handler, which runs before ours.
function world:AcceptQuest(quest)
    table.insert(self.questLog, quest)
    C_QuestLog.AddQuestWatch(quest.questID)
    self:Fire("QUEST_ACCEPTED", quest.questID)
end

-- An NPC shows a quest's details ({ questID, title }), as before accepting it.
function world:ShowQuestDetail(quest)
    self.questFrame = { questID = quest.questID, title = quest.title }
    self:Fire("QUEST_DETAIL")
end

-- An NPC shows a quest's turn-in progress, with the items it takes.
function world:ShowQuestProgress(quest, required)
    self.questFrame = { questID = quest.questID, title = quest.title, required = required }
    self:Fire("QUEST_PROGRESS")
end

-- The quest window closes (accepting or declining hides it first, like the client).
function world:CloseQuestFrame()
    self.questFrame = nil
    self:Fire("QUEST_FINISHED")
end

-- The player turns a quest in: it leaves the log, completed.
function world:TurnInQuest(questID)
    for index, quest in ipairs(self.questLog) do
        if quest.questID == questID then
            table.remove(self.questLog, index)
            break
        end
    end
    self.completedQuests[questID] = true
    self:Fire("QUEST_TURNED_IN", questID, 0, 0)
    self:Fire("QUEST_REMOVED", questID)
    self:Fire("QUEST_LOG_UPDATE")
end

-- The player abandons a quest: it leaves the log and the watch list, not completed.
function world:AbandonQuest(questID)
    if C_QuestLog.GetQuestWatchType(questID) then
        C_QuestLog.RemoveQuestWatch(questID)
    end
    for index, quest in ipairs(self.questLog) do
        if quest.questID == questID then
            table.remove(self.questLog, index)
            break
        end
    end
    self:Fire("QUEST_REMOVED", questID)
    self:Fire("QUEST_LOG_UPDATE")
end

-- An objective's text as the client words it, from QUEST_ITEMS_NEEDED: "3/10
-- Crispy Bat Wing", "Steak de loup : 3/10". WoW's format takes positional
-- arguments ("%2$d"), Lua's doesn't: substitute them here.
local function ObjectiveText(name, numFulfilled, numRequired)
    local args, nextArg = { name, numFulfilled, numRequired }, 0
    return (
        QUEST_ITEMS_NEEDED:gsub("%%(%d*)%$?[sd]", function(position)
            nextArg = nextArg + 1
            return tostring(args[tonumber(position) or nextArg])
        end)
    )
end

-- Objective `index` of a quest now has `numFulfilled` (and the objective text
-- `text`, if given; it stays in sync with the count otherwise), then the
-- client fires QUEST_WATCH_UPDATE for the quest and QUEST_LOG_UPDATE, like
-- the retail client (unmeasured on Forever).
function world:Progress(questID, index, numFulfilled, text)
    local objective = FindQuest(questID).objectives[index]
    if not text and objective.name then
        text = ObjectiveText(objective.name, numFulfilled, objective.numRequired)
    end
    objective.numFulfilled = numFulfilled
    objective.finished = numFulfilled >= objective.numRequired
    objective.text = text or objective.text
    self:Fire("QUEST_WATCH_UPDATE", questID)
    self:Fire("UNIT_QUEST_LOG_CHANGED", "player")
    self:Fire("QUEST_LOG_UPDATE")
end

-- A counted objective, like the client's: "0/8 Kobold Vermin slain" ("Kobold
-- Vermin slain : 0/8" in French). `type` is the client's objective type
-- ("item", "monster", "object"...), "item" by default.
function world:Objective(name, numRequired, numFulfilled, type)
    numFulfilled = numFulfilled or 0
    return {
        name = name,
        type = type or "item",
        text = ObjectiveText(name, numFulfilled, numRequired),
        finished = numFulfilled >= numRequired,
        numFulfilled = numFulfilled,
        numRequired = numRequired,
    }
end

-- The player sends `text` from the chat edit box. Returns false when it names no
-- slash command (the client then prints its help hint).
function world:Chat(text)
    local command, message = text:match("^(/%S+)%s*(.-)$")
    ImportSlashCommands()
    local handler = hash_SlashCmdList[command:upper()]
    if not handler then
        return false
    end
    handler(strtrim(message))
    return true
end

-- The message group of a chat event, as chat windows list them
-- (CHAT_MSG_PARTY_LEADER: "PARTY").
local function ChatGroup(event)
    return (event:gsub("^CHAT_MSG_", ""):gsub("_LEADER$", ""))
end

-- A chat message from `author` ("Name-Realm", or "First Surname"); true when
-- the filters hid it. Either may be secret (world:Secret); the bubble shows
-- the text all the same. `info` gives the event's other arguments: { guid,
-- flags ("GM"), channel (its name), zoneChannelID, channelIndex }; each
-- message gets the next line ID (world.chatLineID).
-- Like the client's chat frames (ChatFrameMixin:MessageEventHandler), every
-- chat window showing the event's group runs the filters, with the same
-- arguments: windows that don't agree on a message are an error here.
function world:ReceiveChat(event, message, author, info)
    info = info or {}
    self.chatLineID = self.chatLineID + 1
    local arguments = {
        message,
        author,
        "",
        info.channel and (info.channelIndex or 1) .. ". " .. info.channel or "",
        "",
        info.flags or "",
        info.zoneChannelID or 0,
        info.channelIndex or 0,
        info.channel or "",
        0,
        self.chatLineID,
        info.guid or "",
    }
    self:Fire(event, unpack(arguments, 1, 12))
    self:ShowChatBubble(self:Reveal(message))
    local group, hidden = ChatGroup(event), nil
    for _, frameName in ipairs(CHAT_FRAMES) do
        local frame = _G[frameName]
        if frame:ContainsMessageGroup(group) then
            local hiddenHere = false
            for _, filter in ipairs(self.chatFilters[event] or {}) do
                if filter(frame, event, unpack(arguments, 1, 12)) then
                    hiddenHere = true
                    break
                end
            end
            assert(hidden == nil or hidden == hiddenHere, "chat windows disagree on a message")
            hidden = hiddenHere
        end
    end
    return hidden == true
end

-- The text a bubble shows for a chat message, as measured: links by their
-- name, without brackets or color, and {rt1} as the star icon.
local function BubbleText(message)
    return (
        message
            :gsub("|c%x%x%x%x%x%x%x%x|H.-|h%[(.-)%]|h|r", "%1")
            :gsub("|H.-|h%[(.-)%]|h", "%1")
            :gsub("{rt1}", "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t")
    )
end

-- Shows `message` in a chat bubble (a ChatBubbleTemplate under the client's
-- frame), reusing a hidden one like the client.
function world:ShowChatBubble(message)
    local bubble
    for _, candidate in ipairs(self.chatBubbles) do
        if not candidate:IsShown() and candidate.forbidden == self.bubblesForbidden then
            bubble = candidate
            break
        end
    end
    if not bubble then
        bubble = CreateFrame("Frame")
        bubble.forbidden = self.bubblesForbidden
        local content = CreateFrame("Frame", nil, bubble)
        content.String = content:CreateFontString()
        function bubble:GetChildren()
            return content
        end
        table.insert(self.chatBubbles, bubble)
    end
    bubble:GetChildren().String:SetText(BubbleText(message))
    bubble:Show()
end

-- Hides every bubble, as when their messages time out.
function world:ExpireChatBubbles()
    for _, bubble in ipairs(self.chatBubbles) do
        bubble:Hide()
    end
end

-- Whether the player sees a bubble for this chat message.
function world:IsChatBubbleVisible(message)
    for _, bubble in ipairs(self.chatBubbles) do
        local content = bubble:GetChildren()
        if bubble:IsShown() and content.String:GetText() == BubbleText(message) and content:GetAlpha() > 0 then
            return true
        end
    end
    return false
end

-- Watched quest IDs, sorted: "1 3 4".
function world:Watched()
    local watched = {}
    for index, questID in ipairs(self.watches) do
        watched[index] = questID
    end
    table.sort(watched)
    return table.concat(watched, " ")
end

-- Watched quest IDs in watch list order, the order the tracker shows: "4 1 3".
function world:WatchOrder()
    return table.concat(self.watches, " ")
end

function world:Bag()
    local bag = self.bags[0]
    local slots = {}
    for slot = 1, BAG_SIZE do
        slots[slot] = bag[slot] or "-"
    end
    return table.concat(slots, " ")
end

-- A container's slots with stack counts, open or not: "L1(15) - L3".
function world:Slots(bagID)
    local bag = self.bags[bagID]
    local slots = {}
    for slot = 1, self.bagSizes[bagID] or BAG_SIZE do
        local guid = bag[slot]
        local count = guid and StackCount(guid) or 1
        slots[slot] = guid and (count > 1 and ("%s(%d)"):format(guid, count) or guid) or "-"
    end
    return table.concat(slots, " ")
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

-- Achievements: world.achievements[id] = { { type, asset, id, completed }, ... },
-- its criteria (type: Criteria.Type, 0 an NPC killed; id: the criteria ID).
world.achievements = {}
C_AchievementInfo = {
    IsValidAchievement = function(achievementID)
        return world.achievements[achievementID] ~= nil
    end,
}

function GetAchievementNumCriteria(achievementID)
    return #world.achievements[achievementID]
end

function GetAchievementCriteriaInfo(achievementID, index)
    local criterion = world.achievements[achievementID][index]
    local completed = criterion.completed == true
    return "", criterion.type, completed, completed and 1 or 0, 1, "", 0, criterion.asset, "", criterion.id, true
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

-- The player points at a world object (a herb or ore node) named `name`: the
-- lines of its tooltip. Like the client, its data lines are the name, then the
-- profession it needs (`profession`, optional), in GameTooltip; the post-calls
-- add theirs.
function world:ObjectTooltip(name, profession)
    local data = { type = Enum.TooltipDataType.Object, lines = { { leftText = name } } }
    if profession then
        table.insert(data.lines, { leftText = profession })
    end
    self.tooltipLines = {}
    for _, line in ipairs(data.lines) do
        GameTooltip:AddLine(line.leftText)
    end
    for _, callback in ipairs(self.objectTooltipPostCalls) do
        callback(GameTooltip, data)
    end
    return self.tooltipLines
end

-- The player points at a unit of that level (-1 for "??") whose tooltip has
-- these lines (name, level, "Corpse", UNIT_SKINNABLE_LEATHER, ...), in
-- GameTooltip; the unit post-calls add theirs.
function world:UnitTooltip(level, lines)
    local data = { type = Enum.TooltipDataType.Unit, lines = {} }
    self.tooltipLines = {}
    for _, text in ipairs(lines) do
        table.insert(data.lines, { leftText = text })
        GameTooltip:AddLine(text)
    end
    self.mouseoverLevel = level
    for _, callback in ipairs(self.unitTooltipPostCalls) do
        callback(GameTooltip, data)
    end
    self.mouseoverLevel = nil
    return self.tooltipLines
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

world.recipeNames = {}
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

PROFESSIONS_TRACKER_REAGENT_FORMAT = "%s %s"
PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT = "%d/%d"
PROFESSIONS_UNTRACK_RECIPE = "Untrack Recipe"
OBJECTIVE_DASH_STYLE_SHOW = 1
OBJECTIVE_DASH_STYLE_HIDE = 2
OBJECTIVE_TRACKER_COLOR = {
    Normal = { r = 0.8, g = 0.8, b = 0.8 },
    NormalHighlight = { r = 1, g = 1, b = 1 },
    Complete = { r = 0.6, g = 0.6, b = 0.6 },
    CompleteHighlight = { r = 1, g = 1, b = 1 },
    Header = { r = 1, g = 0.82, b = 0 },
}
OBJECTIVE_TRACKER_COLOR.Normal.reverse = OBJECTIVE_TRACKER_COLOR.NormalHighlight
OBJECTIVE_TRACKER_COLOR.Complete.reverse = OBJECTIVE_TRACKER_COLOR.CompleteHighlight

-- Blizzard's recipe tracker module (Blizzard_ProfessionsRecipeTracker.lua,
-- Blizzard_ObjectiveTracker loaded at startup): the parts the addon touches.
-- Its events mark it dirty, and the tracker's next update lays it out again:
-- BeginLayout, AddRecipe for each tracked recipe (blocks keyed by recipe ID,
-- lines by reagent slot), then the blocks not added again are freed. Like
-- ObjectiveTrackerBlockMixin, lines come from one pool shared by every module
-- (world.trackerLinePool) and keep the dash and color style last drawn on them
-- (dashStyle, Text.colorStyle): only a different style is drawn again.
-- world.recipeTrackerEvents: the events it handled.
world.trackerLinePool = {}
world.recipeTrackerEvents = {}
ProfessionsRecipeTracker = CreateFrame("Frame", "ProfessionsRecipeTracker")
ProfessionsRecipeTracker.usedBlocks = {}
ObjectiveTrackerManager.moduleToContainerMap[ProfessionsRecipeTracker] = ObjectiveTrackerFrame
world.loadedAddOns.Blizzard_ObjectiveTracker = true
for _, event in ipairs({ "TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED" }) do
    ProfessionsRecipeTracker:RegisterEvent(event)
end
ProfessionsRecipeTracker:SetScript("OnEvent", function(self, event)
    table.insert(world.recipeTrackerEvents, event)
    self.isDirty = true
    ObjectiveTrackerFrame:MarkDirty()
end)

local updateTracker = ObjectiveTrackerFrame.Update
function ObjectiveTrackerFrame:Update()
    updateTracker(self)
    if ProfessionsRecipeTracker.isDirty then
        ProfessionsRecipeTracker.isDirty = nil
        ProfessionsRecipeTracker:Update()
    end
end

local function SetStringText(fontString, text, colorStyle)
    fontString:SetText(text)
    if fontString.colorStyle ~= colorStyle then
        fontString:SetTextColor(colorStyle.r, colorStyle.g, colorStyle.b)
        fontString.colorStyle = colorStyle
    end
end

local TrackerBlock = {}

function TrackerBlock:GetExistingLine(key)
    return self.usedLines[key]
end

function TrackerBlock:AddObjective(key, text, _, _, dashStyle, colorStyle)
    local line = self.usedLines[key]
    if not line then
        line = table.remove(world.trackerLinePool)
        if not line then
            line = CreateFrame("Frame")
            line.Text = line:CreateFontString()
            line.Dash = line:CreateFontString()
            line.Icon = line:CreateTexture()
        end
        line:SetParent(self)
        line:Show()
        self.usedLines[key] = line
    end
    line.used = true
    if line.dashStyle ~= dashStyle then
        line.Dash:SetShown(dashStyle == OBJECTIVE_DASH_STYLE_SHOW)
        line.dashStyle = dashStyle
    end
    SetStringText(line.Text, text, colorStyle)
    return line
end

function ProfessionsRecipeTracker:GetExistingBlock(id)
    return self.usedBlocks[id]
end

function ProfessionsRecipeTracker:BeginLayout()
    for _, block in pairs(self.usedBlocks) do
        block.used = false
    end
end

function ProfessionsRecipeTracker:AddRecipe(recipeID, isRecraft)
    local schematic = ProfessionsUtil.GetRecipeSchematic(recipeID, isRecraft)
    local block = self.usedBlocks[recipeID]
    if not block then
        block = Mixin(CreateFrame("Frame", nil, self), TrackerBlock)
        block.HeaderText = block:CreateFontString()
        block.usedLines = {}
        block.id = recipeID
        self.usedBlocks[recipeID] = block
    end
    block.used = true
    SetStringText(block.HeaderText, schematic.name, OBJECTIVE_TRACKER_COLOR.Header)
    for slotIndex, slot in ipairs(schematic.reagentSlotSchematics) do
        if ProfessionsUtil.IsReagentSlotBasicRequired(slot) then
            local reagent = slot.reagents[1]
            local needed = slot:GetQuantityRequired(reagent)
            local have = ProfessionsUtil.AccumulateReagentsInPossession(slot.reagents)
            local text = PROFESSIONS_TRACKER_REAGENT_FORMAT:format(
                PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT:format(have, needed),
                C_Item.GetItemNameByID(reagent.itemID)
            )
            local done = have >= needed
            local line = block:AddObjective(
                slotIndex,
                text,
                nil,
                nil,
                done and OBJECTIVE_DASH_STYLE_HIDE or OBJECTIVE_DASH_STYLE_SHOW,
                OBJECTIVE_TRACKER_COLOR[done and "Complete" or "Normal"]
            )
            line.Icon:SetShown(done)
            if done then
                line.Icon:SetAtlas("ui-questtracker-tracker-check")
            end
        end
    end
    return true
end

-- Frees the blocks not added again, their lines back to the shared pool.
function ProfessionsRecipeTracker:EndLayout()
    for id, block in pairs(self.usedBlocks) do
        if not block.used then
            for _, line in pairs(block.usedLines) do
                line:Hide()
                line:SetParent(nil)
                table.insert(world.trackerLinePool, line)
            end
            block.usedLines = {}
            block.HeaderText:SetText("")
            block:Hide()
            self.usedBlocks[id] = nil
        end
    end
end

function ProfessionsRecipeTracker:Update()
    self:BeginLayout()
    for _, recipeID in ipairs(C_TradeSkillUI.GetRecipesTracked(false)) do
        self:AddRecipe(recipeID, false)
    end
    self:EndLayout()
end

-- Right Click on the header of a tracked recipe's block opens Blizzard's menu
-- (OnBlockHeaderClick), with the mouse over that block: its entries.
function world:OpenRecipeTrackerMenu(recipeID)
    local block = assert(ProfessionsRecipeTracker:GetExistingBlock(recipeID), "no block for " .. recipeID)
    self.mouseFoci = { block }
    MenuUtil.CreateContextMenu(ObjectiveTrackerFrame, function(_, rootDescription)
        rootDescription:SetTag("MENU_PROFESSIONS_RECIPE_TRACKER")
        rootDescription:CreateButton(PROFESSIONS_UNTRACK_RECIPE, function()
            C_TradeSkillUI.SetRecipeTracked(recipeID, false, false)
        end)
    end)
    return self.contextMenu.root.children
end

-- A tracker line as shown: "- " for the dash, " [check]" for the check mark,
-- " [done]" for the done color.
local function DescribeTrackerLine(line)
    local color = line.Text.textColor
    local done = color and color.r == OBJECTIVE_TRACKER_COLOR.Complete.r
    return (line.Dash.shown and "- " or "")
        .. line.Text:GetText()
        .. ((line.Icon.shown and line.Icon:GetAtlas()) and " [check]" or "")
        .. (done and " [done]" or "")
end

-- A tracked recipe in the tracker: its header, and its lines by reagent slot
-- (DescribeTrackerLine); nil when it has no block.
function world:RecipeTrackerBlock(recipeID)
    local block = ProfessionsRecipeTracker:GetExistingBlock(recipeID)
    if not block then
        return nil
    end
    local keys = {}
    for key in pairs(block.usedLines) do
        table.insert(keys, key)
    end
    table.sort(keys)
    local lines = {}
    for _, key in ipairs(keys) do
        table.insert(lines, DescribeTrackerLine(block.usedLines[key]))
    end
    return { header = block.HeaderText:GetText(), lines = lines }
end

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

-- Item tooltips as shown frames (GameTooltip, ItemRefTooltip): what they show,
-- their owner, and how many times something rebuilt them (RefreshData).
local function ModelItemTooltip(tooltip)
    tooltip.refreshes = 0
    tooltip.IsShown = function(self)
        return self.shownData ~= nil
    end
    tooltip.IsTooltipType = function(self, tooltipType)
        return self.shownData ~= nil and tooltipType == Enum.TooltipDataType.Item
    end
    tooltip.GetOwner = function(self)
        return self.owner
    end
    tooltip.GetPrimaryTooltipData = function(self)
        return self.shownData
    end
    tooltip.RefreshData = function(self)
        self.refreshes = self.refreshes + 1
    end
end

ModelItemTooltip(GameTooltip)
ItemRefTooltip = {}
ModelItemTooltip(ItemRefTooltip)

-- `tooltip` shows item `data` ({ id }) for `owner` (a table; give it an
-- UpdateTooltip function for owners that rebuild their tooltip themselves).
function world:ShowItemOn(tooltip, data, owner)
    tooltip.shownData = data
    tooltip.owner = owner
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

-- Text without its color codes (|cAARRGGBB, named ones like |cnIQ1:, |r).
local function StripColors(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""))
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

-- Shows an item tooltip ({ guid, id, lines }): the lines it shows, those of its
-- data first (lines = { { leftText }, { type = SellPrice, price }, ... }; none
-- by default), then those the post-calls added. Like the client, Blizzard's
-- line post-call draws the sell price ("Sell Price: 5c"), then the addons' run.
-- Without their color codes, unless `colored`.
function world:ItemTooltip(data, colored)
    data.type = Enum.TooltipDataType.Item
    local lines = {}
    local tooltip = {
        AddLine = function(_, text)
            table.insert(lines, text)
        end,
        GetProcessingTooltipInfo = function()
            return { tooltipData = data }
        end,
        GetName = function()
            return "TestItemTooltip"
        end,
        NumLines = function()
            return #lines
        end,
    }
    -- Its lines' font strings (TestItemTooltipTextLeft<n>), for post-calls rewriting a line.
    for index = 1, 30 do
        _G["TestItemTooltipTextLeft" .. index] = {
            GetText = function()
                return lines[index]
            end,
            SetText = function(_, text)
                lines[index] = text
            end,
        }
    end
    for _, line in ipairs(data.lines or {}) do
        if line.leftText then
            tooltip:AddLine(line.leftText)
        end
        if line.type == Enum.TooltipDataLineType.SellPrice then
            tooltip:AddLine("Sell Price: " .. line.price .. "c")
            for _, callback in ipairs(self.sellPriceLinePostCalls) do
                callback(tooltip, line)
            end
        end
    end
    for _, callback in ipairs(self.tooltipPostCalls) do
        callback(tooltip, data)
    end
    if not colored then
        for index, text in ipairs(lines) do
            lines[index] = StripColors(text)
        end
    end
    return lines
end

-- Bags: the combined bags frame fires Blizzard's OpenBag / CloseBag callbacks.
-- Like the client: ContainerFrame_GenerateFrame shows the frame, then updates its items.
function world:OpenBags()
    if not ContainerFrameCombinedBags:IsShown() then
        ContainerFrameCombinedBags:Show()
        UpdateContainerFrameAnchors()
        ContainerFrameCombinedBags:UpdateItems()
        EventRegistry:TriggerEvent("ContainerFrame.OpenBag", ContainerFrameCombinedBags)
    end
end

function world:CloseBags()
    if ContainerFrameCombinedBags:IsShown() then
        ContainerFrameCombinedBags:Hide()
        EventRegistry:TriggerEvent("ContainerFrame.CloseBag", ContainerFrameCombinedBags)
    end
end

-- Like the client: Blizzard's handler shows BankFrame, which opens the bags,
-- before addons see BANKFRAME_OPENED.
function world:OpenBank()
    self.bankOpen = true
    BankFrame:Show()
    BankPanel:Show()
    self:OpenBags()
    self:Fire("BANKFRAME_OPENED")
end

function world:CloseBank()
    self.bankOpen = false
    BankFrame:Hide()
    BankPanel:Hide()
    self:CloseBags()
    self:Fire("BANKFRAME_CLOSED")
end

-- Like the client: Blizzard shows MailFrame (opening the bags) from
-- PLAYER_INTERACTION_MANAGER_FRAME_SHOW, which addons can see after MAIL_SHOW
-- (marks once missed their mailbox glow); closing, likewise after MAIL_CLOSED.
-- The player looks a frame later.
function world:OpenMailbox()
    self:Fire("MAIL_SHOW")
    MailFrame:Show()
    self:OpenBags()
    self:NextFrame()
end

function world:CloseMailbox()
    self:Fire("MAIL_CLOSED")
    MailFrame:Hide()
    self:NextFrame()
end

-- The player attaches the item in bag slot `slot` to the mail (the first free
-- attachment), or removes attachment `index`: either fires MAIL_SEND_INFO_UPDATE.
function world:AttachToMail(slot)
    local index = 1
    while self.mailAttachments[index] do
        index = index + 1
    end
    self.mailAttachments[index] = ItemID(assert(self.bags[0][slot], "an item to attach"))
    self:Fire("MAIL_SEND_INFO_UPDATE")
end

function world:RemoveMailAttachment(index)
    self.mailAttachments[index] = nil
    self:Fire("MAIL_SEND_INFO_UPDATE")
end

-- The player types `text` in the To box.
function world:TypeMailRecipient(text)
    SendMailNameEditBox.text = text
    SendMailNameEditBox:RunScript("OnTextChanged", true)
end

-- The mail goes out: its attachments leave, then Blizzard clears the To box
-- (SendMailFrame_Reset, on MAIL_SEND_SUCCESS).
function world:SendMail()
    self.mailAttachments = {}
    self:Fire("MAIL_SEND_INFO_UPDATE")
    SendMailNameEditBox:SetText("")
    self:Fire("MAIL_SEND_SUCCESS")
end

-- Trading with `name` (of `realm`, nil for the player's): like the mailbox,
-- Blizzard's handler shows TradeFrame before addons see TRADE_SHOW.
function world:OpenTrade(name, realm)
    self.tradePartner = { name = name, realm = realm }
    TradeFrame:Show()
    self:Fire("TRADE_SHOW")
end

function world:CloseTrade()
    self.tradePartner = nil
    TradeFrame:Hide()
    self:Fire("TRADE_CLOSED")
end

-- The player types in the bags' search box.
function world:SearchBags(text)
    BagItemSearchBox.text = text
    BagItemSearchBox:RunScript("OnTextChanged", true)
end

-- Saved Bank frames ---------------------------------------------------------------------

local function FindFrame(predicate)
    for _, frame in ipairs(world.frames) do
        if predicate(frame) then
            return frame
        end
    end
end

function world:SavedBank()
    return ForeverEnhancedSavedBankFrame
end

function world:IsSavedBankShown()
    local frame = self:SavedBank()
    return frame ~= nil and frame:IsShown()
end

-- The side tab on the bags.
function world:BankSideTab()
    return FindFrame(function(frame)
        return frame.template == "LargeSideTabButtonTemplate"
            and frame.parent ~= self:SavedBank()
            and frame.parent ~= _G.ForeverEnhancedEncyclopediaFrame
    end)
end

-- A left click on a side tab (LargeSideTabButtonTemplate): released over it.
function world:ClickSideTab(tab)
    self.hardware = self.hardware + 1
    tab:RunScript("OnMouseUp", "LeftButton", true)
    self.hardware = self.hardware - 1
end

local function FindTexture(owner, atlas)
    for _, texture in ipairs(world.textures) do
        if texture.owner == owner and texture.atlas == atlas then
            return texture
        end
    end
end

-- Shown item buttons of the saved bank: bank slots, or bank bag slots (bag background).
local function SavedBankButtons(isBag)
    local buttons = {}
    for _, frame in ipairs(world.frames) do
        if frame.frameType == "ItemButton" and frame.parent == world:SavedBank() and frame.shown then
            if (FindTexture(frame, "bank-frame-bag-slot-bg") ~= nil) == isBag then
                table.insert(buttons, frame)
            end
        end
    end
    return buttons
end

-- The saved bank's visible item slots: "B1 - B2(20) ~B3", "~" when dimmed by the search.
function world:SavedBankSlots()
    local slots = {}
    for _, button in ipairs(SavedBankButtons(false)) do
        local slot = button.icon and button.icon:gsub("^Interface\\Icons\\", "") or "-"
        if button.count and button.count > 1 then
            slot = slot .. "(" .. button.count .. ")"
        end
        if button.matchesSearch == false then
            slot = "~" .. slot
        end
        table.insert(slots, slot)
    end
    return table.concat(slots, " ")
end

function world:SavedBankButton(index)
    return SavedBankButtons(false)[index]
end

-- The saved bank's bag slots: "GBAG -", "x" for a slot not purchased.
function world:SavedBankBags()
    local slots = {}
    for _, button in ipairs(SavedBankButtons(true)) do
        local slot = button.icon and button.icon:gsub("^Interface\\Icons\\", "") or "-"
        table.insert(slots, FindTexture(button, "bankslot-icon-lock").shown and "x" or slot)
    end
    return table.concat(slots, " ")
end

-- Runs a menu generator: the list of its top-level entries.
local function RunMenuGenerator(owner, generator)
    local root = NewMenuDescription()
    generator(owner, root)
    return root.children
end

-- The top-level entries of a dropdown's menu.
function world:DropdownMenu(dropdown)
    return RunMenuGenerator(dropdown, dropdown.menuGenerator)
end

-- Picks an entry of a dropdown's menu (a radio, a checkbox or a button), a
-- click: then, like DropdownButtonMixin's OnMenuResponse, a filter
-- dropdown checks whether its reset button shows.
function world:PickDropdownEntry(dropdown, entry)
    self.hardware = self.hardware + 1
    if entry.kind == "button" then
        entry.callback()
    else
        assert(entry.enabled, "a greyed entry can't be picked")
        entry.select()
    end
    self.hardware = self.hardware - 1
    if dropdown.ValidateResetState then
        dropdown:ValidateResetState()
    end
end

-- The saved bank's character dropdown menu.
function world:SavedBankMenu()
    local dropdown = FindFrame(function(frame)
        if frame.template ~= "WowStyle1DropdownTemplate" then
            return false
        end
        -- (other windows have such dropdowns too: map.dungeons' floors)
        local parent = frame.parent
        while parent and parent ~= ForeverEnhancedSavedBankFrame do
            parent = parent.parent
        end
        return parent ~= nil
    end)
    return RunMenuGenerator(dropdown, dropdown.menuGenerator)
end

-- The entries of the last context menu opened.
function world:ContextMenu()
    return RunMenuGenerator(self.contextMenu.owner, self.contextMenu.generator)
end

-- Deposit and Withdraw buttons: the Deposit or Withdraw button on the bank frame.
function world:TransferButton(direction)
    return FindFrame(function(frame)
        return frame.template == "UIPanelButtonTemplate" and frame.text == self.L["inventory.transfers." .. direction]
    end)
end

-- Hovers the Deposit or Withdraw button: its tooltip's text and added lines.
-- A disabled button runs OnEnter only with motion scripts while disabled.
function world:TransferTooltip(direction)
    local button = self:TransferButton(direction)
    self.tooltip, self.tooltipLines = nil, {}
    if button:IsEnabled() or button.motionScriptsWhileDisabled then
        button:RunScript("OnEnter")
    end
    return self.tooltip, self.tooltipLines
end

-- Clicks the Deposit or Withdraw button, a frame after the last action like a
-- player: the entries of the menu it opens.
function world:TransferMenu(direction)
    self:NextFrame()
    local button = self:TransferButton(direction)
    assert(button:IsEnabled(), "a disabled button takes no click")
    button.scripts.OnClick(button, "LeftButton")
    return RunMenuGenerator(self.contextMenu.owner, self.contextMenu.generator)
end

-- Whether the saved bank shows this text.
function world:SavedBankShowsText(text)
    for _, fontString in ipairs(self.fontStrings) do
        if fontString.owner == self:SavedBank() and fontString.shown and fontString.text == text then
            return true
        end
    end
    return false
end

function world:SavedBankSearchBox()
    return FindFrame(function(frame)
        return frame.template == "SearchBoxTemplate" and frame.parent ~= MerchantFrame
    end)
end

-- Windows ------------------------------------------------------------------------------

-- Holds or releases "shift", "ctrl" or "alt".
function world:SetModifier(key, down)
    self[key] = down
end

-- Our drag handle on the frame's title bar, if one was ever created.
function world:TitleHandle(frame)
    return FindFrame(function(candidate)
        return candidate.parent == frame and candidate.scripts.OnDragStart ~= nil
    end)
end

-- Whether the player sees a drag handle on the frame's title bar.
function world:HasTitleHandle(frame)
    local handle = self:TitleHandle(frame)
    return handle ~= nil and handle.shown and frame:IsShown()
end

-- The player drags the frame's title bar and drops the frame at (x, y) from
-- UIParent's bottom left. Nothing happens without a visible handle.
function world:DragTitle(frame, x, y)
    if not self:HasTitleHandle(frame) then
        return
    end
    local handle = self:TitleHandle(frame)
    self.dropAt = { x = x, y = y }
    handle:RunScript("OnDragStart", "LeftButton")
    handle:RunScript("OnDragStop")
end

function world:ShiftRightClickTitle(frame)
    local handle = assert(self:TitleHandle(frame), "no title handle")
    self.shift = true
    handle:RunScript("OnClick", "RightButton")
    self.shift = false
end

-- Where the frame stands on screen: "left,bottom".
function world:Position(frame)
    local left, bottom = frame:GetBottomLeftCorner()
    return ("%s,%s"):format(left, bottom)
end

-- The bags' contents changed (edit world.bags first): BAG_UPDATE for each bag,
-- then BAG_UPDATE_DELAYED. Blizzard redraws the open bags on the next frame.
function world:BagsChanged(...)
    for _, bagID in ipairs({ ... }) do
        self:Fire("BAG_UPDATE", bagID)
    end
    self:Fire("BAG_UPDATE_DELAYED")
end

-- The data of an item in world.unloadedItems arrives.
function world:LoadItem(itemID)
    self.unloadedItems[itemID] = nil
    self:Fire("GET_ITEM_INFO_RECEIVED", itemID, true)
    -- The answer to C_Item.RequestLoadItemDataByID: only for an item asked for.
    if self.pendingItemData[itemID] then
        self.pendingItemData[itemID] = nil
        self:Fire("ITEM_DATA_LOAD_RESULT", itemID, true)
    end
end

-- The server doesn't know the item: a request for its data fails.
function world:FailItemLoad(itemID)
    if self.pendingItemData[itemID] then
        self.pendingItemData[itemID] = nil
        self:Fire("ITEM_DATA_LOAD_RESULT", itemID, false)
    end
end

-- The bag menu's "exclude from Sell All Junk" option.
function world:ExcludeFromJunkSell(bagID, excluded)
    self.excludedFromJunkSell[bagID] = excluded
    self:Fire("BAG_SLOT_FLAGS_UPDATED", bagID)
end

-- Opens the separate bags (bags not combined), the way the client lays them out.
function world:OpenSeparateBags()
    ContainerFrameCombinedBags:Hide()
    ContainerFrame1:Show()
    ContainerFrame2:Show()
    UpdateContainerFrameAnchors()
end

-- The frame's anchors: "TOPLEFT UIParent BOTTOMLEFT 300 400", joined with "; ".
function world:Anchor(frame)
    local parts = {}
    for index = 1, frame:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = frame:GetPoint(index)
        local relativeName = relativeTo == UIParent and "UIParent" or tostring(relativeTo and relativeTo.name)
        table.insert(parts, ("%s %s %s %s %s"):format(point, relativeName, relativePoint, x, y))
    end
    return table.concat(parts, "; ")
end

-- A layer is the <server> of creature GUIDs; world:Transfer(announced) is the
-- game moving the player to another layer (SHARD_TRANSFER, after
-- SHARD_TRANSFER_IMMINENT for a world refresh it announced).
local creatureCount = 0

-- Creature-0-<server>-<map>-<zoneUID>-<npc>-<spawn>
function world:Creature(server, zoneUID)
    creatureCount = creatureCount + 1
    return ("Creature-0-%d-0-%d-299-%010X"):format(server, zoneUID, creatureCount)
end

function world:Mouseover(guid)
    self.mouseover = guid
    self:Fire("UPDATE_MOUSEOVER_UNIT")
end

function world:Transfer(announced)
    if announced then
        self:Fire("SHARD_TRANSFER_IMMINENT")
    end
    self:Fire("SHARD_TRANSFER")
end

-- An invite from `name` ("First Surname" or "Name").
function world:ReceiveInvite(name)
    self.pendingInvite = name
    StaticPopup_Show("PARTY_INVITE", name)
    self:Fire("PARTY_INVITE_REQUEST", name, false, false, false, false, false, nil, false)
end

-- Joins the group `name` leads (the invite of `name` accepted).
function world:JoinGroup(name)
    self.pendingInvite = nil
    joinTimer = nil
    self.party = true
    self.groupLeader = "party1"
    self.partyMembers = { MemberOf(name, true) }
    self:Fire("GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    self:Fire("GROUP_ROSTER_UPDATE")
end

function world:LeaveGroup()
    if not self.party then
        return
    end
    self.party = false
    self.groupLeader = nil
    self.partyMembers = {}
    self.leftGroups = self.leftGroups + 1
    self:Fire("GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
    self:Fire("GROUP_ROSTER_UPDATE")
end

-- `name` accepts the player's invite: the player leads.
function world:GuestJoins(name)
    local forming = not self.party
    self.party = true
    self.groupLeader = "player"
    table.insert(self.partyMembers, MemberOf(name, false))
    if forming then
        self:Fire("GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    end
    self:Fire("GROUP_ROSTER_UPDATE")
end

function world:GuestLeaves(name)
    for index, member in ipairs(self.partyMembers) do
        if member.guid == "Player-1-" .. name then
            table.remove(self.partyMembers, index)
            break
        end
    end
    if #self.partyMembers == 0 then
        self:LeaveGroup()
    else
        self:Fire("GROUP_ROSTER_UPDATE")
    end
end

function world:Target(guid)
    self.target = guid
    UpdateHealthBars(guid)
    self:Fire("PLAYER_TARGET_CHANGED")
end

-- Builds or spends points on the target; other units keep theirs.
function world:SetComboPoints(count)
    assert(self.target, "no target")
    self.comboPoints[self.target] = count > 0 and count or nil
    self:Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end

-- Plate frames are recycled, like the client's: a removed plate's frame is the
-- next one shown.
local freeNamePlates = {}
local namePlateCount = 0

world.CAST_BARS_HEIGHT = 10
world.CAST_BAR_SPACING = 2
world.HIGHLIGHT_OVERFLOW = 4

-- The unit frame stacks, from the bottom: the cast bar area (its cast bar
-- hidden until the unit casts), then the health bar, narrower to leave room
-- for the level badge on its right. Like the client's, its regions can't be
-- measured in combat.
-- Like the client's, unit frames are pooled apart from plates: a plate takes
-- one as its unit is added and gives it back as it's removed, so a unit frame
-- (and its health bar) moves from plate to plate.
local freeUnitFrames = {}

local function NewUnitFrame()
    local unitFrame = CreateFrame("Button", nil, UIParent)
    unitFrame:SetSize(120, 40)
    local castBars = CreateFrame("Frame", nil, unitFrame)
    castBars:SetSize(120, world.CAST_BARS_HEIGHT)
    castBars:SetPoint("BOTTOMLEFT", unitFrame, "BOTTOMLEFT", 0, 0)
    castBars.castBar = CreateFrame("StatusBar", nil, castBars)
    castBars.castBar:Hide()
    local healthBars = CreateFrame("Frame", nil, unitFrame)
    healthBars:SetSize(96, 12)
    healthBars:SetPoint("BOTTOMLEFT", castBars, "TOPLEFT", 0, world.CAST_BAR_SPACING)
    -- The target highlight around the health bar's border, past its frame.
    healthBars.healthBar = CreateFrame("StatusBar", nil, healthBars)
    local highlight = healthBars.healthBar:CreateTexture()
    highlight:SetSize(96 + 2 * world.HIGHLIGHT_OVERFLOW, 12 + 2 * world.HIGHLIGHT_OVERFLOW)
    highlight:SetPoint("CENTER", healthBars, "CENTER", 0, 0)
    healthBars.healthBar.selectedBorder = highlight
    unitFrame.CastBarsContainer = castBars
    unitFrame.HealthBarsContainer = healthBars
    return unitFrame
end

local function NewNamePlate()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.restrictedInCombat = true
    frame:SetSize(120, 40)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    -- NamePlateBaseMixin
    function frame:GetUnit()
        return self.unitToken
    end
    return frame
end

-- `gameObject`: the plate of a world object (the soft interact one).
function world:ShowNamePlate(guid, gameObject)
    namePlateCount = namePlateCount + 1
    local frame = table.remove(freeNamePlates) or NewNamePlate()
    local unitFrame = table.remove(freeUnitFrames) or NewUnitFrame()
    unitFrame:SetParent(frame)
    unitFrame:ClearAllPoints()
    unitFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    unitFrame:Show()
    frame.UnitFrame = unitFrame
    local token = "nameplate" .. namePlateCount
    frame.unitToken = token
    self.namePlates[token] = { guid = guid, frame = frame, gameObject = gameObject == true }
    UpdateHealthBars(guid)
    self:Fire("NAME_PLATE_UNIT_ADDED", token)
    return frame
end

-- Like the client, the plate gives its unit frame back before addons hear
-- of it (Blizzard's handler runs first), while the plate is still listed.
function world:HideNamePlate(guid)
    local token = assert(NamePlateToken(guid), "no nameplate for " .. guid)
    local frame = self.namePlates[token].frame
    frame.unitToken = nil
    frame.UnitFrame:Hide()
    table.insert(freeUnitFrames, frame.UnitFrame)
    frame.UnitFrame = nil
    self:Fire("NAME_PLATE_UNIT_REMOVED", token)
    table.insert(freeNamePlates, frame)
    self.namePlates[token] = nil
end

-- Shows or hides the cast bar on the unit's plate, picked up on the next frame.
function world:SetCasting(guid, casting)
    local frame = assert(self.namePlates[NamePlateToken(guid)], "no nameplate for " .. guid).frame
    frame.UnitFrame.CastBarsContainer.castBar:SetShown(casting)
    self:NextFrame()
end

-- The shown combo point bars: frames holding RogueComboPointTemplate points.
local function ComboPointBars()
    local bars, seen = {}, {}
    for _, frame in ipairs(world.frames) do
        local bar = frame.template == "RogueComboPointTemplate" and frame.parent
        if bar and bar.shown and not seen[bar] then
            seen[bar] = true
            table.insert(bars, bar)
        end
    end
    return bars
end

-- How many combo point bars are shown, on any plate.
function world:ComboPointBarCount()
    return #ComboPointBars()
end

-- The combo point bar on the plate, or nil when it has none:
-- { slots (points shown), active (points filled), animated (the last change
-- played the fill animation) }, and the bar's frame.
function world:ComboPoints(plate)
    local bar
    for _, candidate in ipairs(ComboPointBars()) do
        if candidate.parent == plate then
            assert(not bar, "two combo point bars on one plate")
            bar = candidate
        end
    end
    if not bar then
        return nil
    end
    local state = { slots = 0, active = 0, animated = false }
    for _, frame in ipairs(self.frames) do
        if frame.template == "RogueComboPointTemplate" and frame.parent == bar and frame.shown then
            state.slots = state.slots + 1
            if frame.active then
                state.active = state.active + 1
            end
            state.animated = state.animated or frame.animated
        end
    end
    return state, bar
end

-- Opens the world map on uiMapID (the player's map by default).
function world:OpenMap(uiMapID)
    WorldMapFrame:SetMapID(uiMapID or MapUtil.GetDisplayableMapForPlayer())
    WorldMapFrame:Show()
end

-- Switches the open map to uiMapID.
function world:ShowMap(uiMapID)
    WorldMapFrame:SetMapID(uiMapID)
end

-- The world map's view: its middle on Azeroth's map (normalized) and the share of
-- Azeroth's width it shows, from the map shown, its scroll and its scale.
function world:MapView()
    local scroll = WorldMapFrame.ScrollContainer
    local rect = MAPS[WorldMapFrame.mapID].rect
    local u = rect[1] + scroll:GetCurrentScrollX() * (rect[2] - rect[1])
    local v = rect[3] + scroll:GetCurrentScrollY() * (rect[4] - rect[3])
    local shown = scroll:GetWidth() / scroll:GetCanvasScale() / scroll.Child.width * (rect[2] - rect[1])
    return u, v, shown
end

-- Puts the mouse over the point (u, v) of Azeroth's map, as the world map shows it now.
function world:PointMouseAt(u, v)
    local scroll = WorldMapFrame.ScrollContainer
    local rect = MAPS[WorldMapFrame.mapID].rect
    local x = (u - rect[1]) / (rect[2] - rect[1])
    local y = (v - rect[3]) / (rect[4] - rect[3])
    local scale = scroll:GetCanvasScale()
    local left, bottom, width, height = scroll:GetScreenRect()
    self.mouse = {
        x = left + width / 2 + (x - scroll:GetCurrentScrollX()) * scroll.Child.width * scale,
        y = bottom + height / 2 - (y - scroll:GetCurrentScrollY()) * scroll.Child.height * scale,
    }
end

-- Whether Blizzard's own art of the map shown is drawn: its detail layers and its explored areas.
function world:IsBlizzardMapArtShown()
    return detailLayer:IsShown() and explorationPin:IsShown()
end

-- Opens a quest's details in the map's quest log: the map shows the quest's map.
function world:OpenQuestDetails(uiMapID)
    WorldMapFrame:SetMapID(uiMapID)
    QuestMapFrame.DetailsFrame.questMapID = uiMapID
end

-- Moves a map on Azeroth's to `rect` ({ left, right, top, bottom }), before the addon first
-- reads it: in game a zone's map reaches well past its border, over its neighbours' land.
-- Where maps overlap, the land is the smaller one's.
function world:SetMapRect(mapID, rect)
    MAPS[mapID].rect = rect
end

-- The mouse over the world map: the frame under world.mouse that gets the input, among
-- WorldMapFrame's descendants. Like the client: a visible frame taking that input
-- (EnableMouse for clicks, not passing the button through; EnableMouseWheel for the
-- wheel) whose rect holds the mouse, the topmost (frame level, then the latest
-- created). Frames without a rect (pins have none here, but Blizzard's map pin under
-- world:HoverMapPin) are skipped, and scales aren't applied (GetScreenRect); nil with none
-- (the mouse off the map). With `motion`, the frame getting the mouse's motion (OnEnter)
-- instead of the click: frames with clicks off count. Turning a frame's motion off isn't
-- modelled (measured: it still took the mouse from Blizzard's map pin under it).
local function MapFrameUnderMouse(button, motion)
    local best
    for _, frame in ipairs(world.frames) do
        local ancestor = frame.parent
        while ancestor and ancestor ~= WorldMapFrame do
            ancestor = ancestor.parent
        end
        local takes
        if button then
            takes = frame.mouseEnabled
                and not (frame.passThroughButtons and frame.passThroughButtons[button])
                and not (not motion and frame.mouseClickDisabled)
        else
            takes = frame.mouseWheelEnabled
        end
        if ancestor and takes and frame:IsVisible() then
            local ok, left, bottom, width, height = pcall(frame.GetScreenRect, frame)
            local x, y = world.mouse.x, world.mouse.y
            if
                ok
                and left
                and width > 0
                and height > 0
                and x >= left
                and x <= left + width
                and y >= bottom
                and y <= bottom + height
                and (not best or frame:GetFrameLevel() >= best:GetFrameLevel())
            then
                best = frame
            end
        end
    end
    return best
end

-- The frame a click or the wheel from `helper` goes to: one must be under the mouse.
local function InputFrameUnderMouse(button, helper)
    return assert(MapFrameUnderMouse(button), helper .. ": the mouse isn't over the world map")
end

-- Runs a frame's script from a click or a turn of the wheel (world.hardware).
local function DeliverMouse(frame, script, ...)
    world.hardware = world.hardware + 1
    frame:RunScript(script, ...)
    world.hardware = world.hardware - 1
end

-- The frame the mouse is over on the world map, for a click of `button` or, without
-- one, for the wheel (or its motion, with `motion`).
function world:MapFrameUnderMouse(button, motion)
    return MapFrameUnderMouse(button, motion)
end

-- A mouse button going down where the mouse is: the frame under it gets OnMouseDown,
-- and keeps the mouse until the button goes up (like the client).
world.mouseDownFrames = {}

function world:MouseDown(button)
    button = button or "LeftButton"
    local frame = InputFrameUnderMouse(button, "MouseDown")
    self.mouseDownFrames[button] = frame
    DeliverMouse(frame, "OnMouseDown", button)
end

-- Moves the mouse to (x, y) on screen (GetCursorPosition's units, from the bottom
-- left), then runs a frame, so OnUpdate scripts following the cursor see it.
function world:MoveMouse(x, y)
    self.mouse = { x = x, y = y }
    self:NextFrame()
end

-- The button going up: OnMouseUp to the frame that got it going down.
function world:MouseUp(button)
    button = button or "LeftButton"
    local frame = self.mouseDownFrames[button] or InputFrameUnderMouse(button, "MouseUp")
    self.mouseDownFrames[button] = nil
    DeliverMouse(frame, "OnMouseUp", button, MapFrameUnderMouse(button) == frame)
end

local function AssertBlizzardMapUnderMouse(helper)
    local frame = MapFrameUnderMouse("LeftButton")
    assert(
        frame == WorldMapFrame.ScrollContainer,
        helper .. " drives Blizzard's map, but the mouse is over another frame: use MouseDown, MoveMouse and MouseUp"
    )
end

-- Drags the world map so its view's middle is at (u, v) on Azeroth's map: like
-- Blizzard's drag, the scroll follows the mouse within the scroll extents. Only over
-- Blizzard's own map (its scroll container under the mouse).
function world:DragMap(u, v)
    local scroll = WorldMapFrame.ScrollContainer
    local rect = MAPS[WorldMapFrame.mapID].rect
    local fromU, fromV = self:MapView()
    self:PointMouseAt(fromU, fromV)
    AssertBlizzardMapUnderMouse("DragMap")
    DeliverMouse(scroll, "OnMouseDown", "LeftButton")
    local x, y = (u - rect[1]) / (rect[2] - rect[1]), (v - rect[3]) / (rect[4] - rect[3])
    scroll:InstantPanAndZoom(scroll:GetCanvasScale(), x, y, true)
    self.mouse = { x = self.mouse.x + 100, y = self.mouse.y }
    DeliverMouse(scroll, "OnMouseUp", "LeftButton")
end

-- Turns the mouse wheel where the mouse is over the world map (up: delta 1): the
-- frame under it taking the wheel gets OnMouseWheel.
function world:MapWheel(delta)
    DeliverMouse(InputFrameUnderMouse(nil, "MapWheel"), "OnMouseWheel", delta)
end

-- Clicks the world map where the mouse is: OnMouseDown, then OnMouseUp, both to the
-- frame under the mouse.
function world:MapClick(button)
    button = button or "LeftButton"
    local frame = InputFrameUnderMouse(button, "MapClick")
    DeliverMouse(frame, "OnMouseDown", button)
    DeliverMouse(frame, "OnMouseUp", button, true)
end

-- Clicks a map pin of ours whose OnMouseUp handles the click (pins have no rect here, so
-- the mouse can't be put over them): the button let go over it, unless `upInside` is false.
function world:ClickOwnPin(pin, button, upInside)
    DeliverMouse(pin, "OnMouseUp", button or "LeftButton", upInside ~= false)
end

local function IsDrawn(region)
    if not region.shown or region.alpha == 0 then
        return false
    end
    local frame = region.owner or region.parent
    while frame do
        if not frame.shown or frame.alpha == 0 then
            return false
        end
        frame = frame.parent
    end
    return true
end

-- The vertex colour ({ r, g, b }) of the first texture with `file`.
function world:MapArtTint(file)
    for _, texture in ipairs(self.textures) do
        if texture.texture == file then
            local tint = texture.tint
            return (tint == nil or tint == "white") and { 1, 1, 1 } or tint == "blue" and { 0.5, 0.5, 1 } or tint
        end
    end
end

-- Whether `region` is drawn: shown, not transparent, and so is every frame it's on.
function world:IsRegionDrawn(region)
    return IsDrawn(region)
end

-- Whether a texture with `file` is drawn anywhere.
function world:IsDrawn(file)
    for _, texture in ipairs(self.textures) do
        if texture.texture == file and IsDrawn(texture) then
            return true
        end
    end
    return false
end

function world:CloseMap()
    WorldMapFrame:Hide()
end

-- The friend pins on the map: { guid, x, y }, sorted by GUID.
function world:FriendPins()
    local pins = {}
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedFriendPinTemplate" then
            table.insert(pins, { guid = pin.guid, x = pin.position.x, y = pin.position.y, frame = pin })
        end
    end
    table.sort(pins, function(a, b)
        return a.guid < b.guid
    end)
    return pins
end

-- The prefix of the addon's own friends protocol, the default of the two below.
local FRIENDS_PREFIX = "FEFriends"

-- An addon message whispered by `sender` ("Name-Realm"), on the addon's prefix by default.
function world:ReceiveWhisperAddon(message, sender, prefix)
    self:Fire("CHAT_MSG_ADDON", prefix or FRIENDS_PREFIX, message, "WHISPER", sender, "", 0, 0, "", 0)
end

-- An addon message `sender` ("Name-Realm") sent to the group on `chatType`
-- (PARTY, RAID, INSTANCE_CHAT). Any of them may be secret (world:Secret).
function world:ReceiveGroupAddon(prefix, message, chatType, sender)
    self:Fire("CHAT_MSG_ADDON", prefix, message, chatType, sender, "", 0, 0, "", 0)
end

-- Battle.net game data from the friend playing on `gameAccountID`.
function world:ReceiveGameData(message, gameAccountID, prefix)
    self:Fire("BN_CHAT_MSG_ADDON", prefix or FRIENDS_PREFIX, message, "WHISPER", gameAccountID)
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

function Region:IsEventRegistered(event)
    return self.events[event] == true
end

function Region:GetSize()
    return self:GetWidth(), self:GetHeight()
end

function Region:GetButtonState()
    return self.buttonState or "NORMAL"
end

-- Not protected: addons may set it in combat.
function Region:SetButtonState(state)
    self.buttonState = state
end

-- self.tint: "white" or "blue" for Blizzard's usable and short of power icon
-- colors, else { r, g, b }. self.tintAlpha: the color's alpha, when given.
function Region:SetVertexColor(r, g, b, a)
    self.tintAlpha = a
    if r == 1 and g == 1 and b == 1 then
        self.tint = "white"
    elseif r == 0.5 and g == 0.5 and b == 1 then
        self.tint = "blue"
    else
        self.tint = { r, g, b }
    end
end

Region.SetMouseMotionEnabled = NoOp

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

Settings.GetValue = function(name)
    assert(name == "lockActionBars", "unmodelled setting " .. name)
    return world.lockActionBars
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

-- The clicks a frame takes ("AnyUp", "LeftButtonDown"...) from keys: without
-- any registered, every click (the cosmetic default).
function Region:RegisterForClicks(...)
    self.registeredClicks = { ... }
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

SettingsPanel = CreateFrame("Frame", "SettingsPanel")

-- Options' pages, top-level ones only: the Game tab's, then the AddOns tab's
-- (Settings.RegisterAddOnCategory, world:InstallAddOnPage).
world.settingsPages = {
    {
        GetID = function()
            return 1
        end,
        GetName = function()
            return "Controls"
        end,
        GetCategorySet = function()
            return Settings.CategorySet.Game
        end,
        GetSubcategories = function()
            return {}
        end,
        GetQualifiedName = function()
            return "Controls"
        end,
    },
}

function SettingsPanel:GetAllCategories()
    return world.settingsPages
end

-- Blizzard_SettingsLayouts.lua's layout types.
SettingsLayoutMixin = { LayoutType = { Vertical = 1, Canvas = 2 } }

-- The Game tab's lists of rows, by category (world:AddGameOption).
world.gameLayouts = {}
function SettingsPanel:GetLayout(category)
    return world.gameLayouts[category]
end

-- The Game tab's categories, by name.
local gameCategories = {}

-- Like Blizzard's SettingsCategoryMixin, for the Game tab's categories.
local function GameCategory(name, parent)
    local category = {
        subcategories = {},
        GetID = function()
            return name
        end,
        GetName = function()
            return name
        end,
        GetCategorySet = function()
            return Settings.CategorySet.Game
        end,
        GetSubcategories = function(self)
            return self.subcategories
        end,
        GetQualifiedName = function()
            return parent and ("%s (%s)"):format(name, parent:GetName()) or name
        end,
    }
    world.gameLayouts[category] = {
        initializers = {},
        GetLayoutType = function()
            return SettingsLayoutMixin.LayoutType.Vertical
        end,
        GetInitializers = function(self)
            return self.initializers
        end,
    }
    if parent then
        table.insert(parent.subcategories, category)
    else
        table.insert(world.settingsPages, #world.settingsPages, category)
    end
    gameCategories[name] = category
    return category
end

-- One of the game's options, labeled `label`, on the Game tab's page
-- `categoryName` (created, under `parentName` if given): a row as Blizzard's
-- layouts hold it ({ data = { name, setting } }).
function world:AddGameOption(categoryName, label, parentName)
    local parent = parentName and (gameCategories[parentName] or GameCategory(parentName))
    local category = gameCategories[categoryName] or GameCategory(categoryName, parent)
    table.insert(world.gameLayouts[category].initializers, { data = { name = label, setting = {} } })
end

-- Another addon's page of Options, named `name` (color codes and all).
function world:InstallAddOnPage(name)
    Settings.RegisterAddOnCategory(Settings.RegisterVerticalLayoutCategory(name))
end

-- Blizzard_AddOnList, loaded with the UI: the game menu's AddOns button shows it.
AddonList = CreateFrame("Frame", "AddonList")
AddonList:Hide()

function GameTooltip:SetSpellByID(spellID)
    world.tooltip = spellID
    world.tooltipLines = {}
end

templates.UIMenuButtonStretchTemplate = NoOp
-- TooltipBackdropTemplateMixin
templates.TooltipBackdropTemplate = function(frame)
    frame.SetBackdropColor = NoOp
    frame.SetBackdropBorderColor = NoOp
end

function Region:CreateMaskTexture()
    return NewRegion({ owner = self })
end

function Region:AddMaskTexture(mask)
    self.masks = self.masks or {}
    table.insert(self.masks, mask)
end

-- Wraps nothing: one line.
function Region:GetStringHeight()
    return 12
end
function Region:SetFrameStrata(strata)
    self.strata = strata
end
function Region:GetFrameStrata()
    return self.strata or "MEDIUM"
end
-- Brought above the frames of its strata: self.raised counts how often.
function Region:Raise()
    self.raised = (self.raised or 0) + 1
end

-- Blizzard's table and function utilities.
function tIndexOf(tbl, item)
    for index, value in ipairs(tbl) do
        if value == item then
            return index
        end
    end
    return nil
end

function GenerateClosure(func, ...)
    local args = { ... }
    return function(...)
        local all = { unpack(args) }
        for _, value in ipairs({ ... }) do
            table.insert(all, value)
        end
        return func(unpack(all))
    end
end

-- Equipped items: world.equipped[inventory slot] = item GUID.
INVSLOT_FIRST_EQUIPPED = 1
INVSLOT_MAINHAND = 16
INVSLOT_OFFHAND = 17
INVSLOT_LAST_EQUIPPED = 19
world.equipped = {}

function GetInventoryItemID(unit, slot)
    assert(unit == "player", "unmodelled unit")
    local guid = world.equipped[slot]
    return guid and ItemID(guid)
end

function GetInventoryItemTexture(unit, slot)
    assert(unit == "player", "unmodelled unit")
    local guid = world.equipped[slot]
    return guid and ItemIcon(guid)
end

-- Equipping a weapon from the bags (C_Item.EquipItemByName, by link or item
-- ID): the server swaps it in a moment later, then PLAYER_EQUIPMENT_CHANGED
-- fires for each hand that changed. The weapon taken off takes the bag slot
-- of the one put on; a two-handed weapon (world.twoHanded[guid]) going on, or
-- coming off for an off hand, puts the other hand's in the first free
-- backpack slot. world.equips lists the calls ({ guid, slot }).
world.twoHanded = {}
world.equips = {}
-- world.itemLevels[guid] (default 1), world.unusableItems[itemID] (C_PlayerInfo.CanUseItem).
world.itemLevels = {}
world.unusableItems = {}

local function FindBagItem(item)
    for bagID = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, BAG_SIZE do
            local guid = world.bags[bagID] and world.bags[bagID][slot]
            if guid and (ItemLink(guid) == item or ItemID(guid) == item) then
                return bagID, slot
            end
        end
    end
end

local function FreeBackpackSlot()
    for slot = 1, BAG_SIZE do
        if not world.bags[0][slot] then
            return slot
        end
    end
end

function C_Item.EquipItemByName(item, slot)
    local bagID, bagSlot = FindBagItem(item)
    assert(bagID, "no such item in the bags: " .. tostring(item))
    assert(slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND, "only weapons are modelled")
    local guid = world.bags[bagID][bagSlot]
    table.insert(world.equips, { guid = guid, slot = slot })
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        if world.bags[bagID][bagSlot] ~= guid then
            return
        end
        local changed = { [slot] = true }
        world.bags[bagID][bagSlot] = world.equipped[slot]
        world.equipped[slot] = guid
        local otherSlot = slot == INVSLOT_MAINHAND and INVSLOT_OFFHAND or INVSLOT_MAINHAND
        local other = world.equipped[otherSlot]
        if other and (world.twoHanded[guid] or world.twoHanded[other]) then
            world.bags[0][assert(FreeBackpackSlot(), "no free bag slot")] = other
            world.equipped[otherSlot] = nil
            changed[otherSlot] = true
        end
        for _, hand in ipairs({ INVSLOT_MAINHAND, INVSLOT_OFFHAND }) do
            if changed[hand] then
                world:Fire("PLAYER_EQUIPMENT_CHANGED", hand, world.equipped[hand] ~= nil)
            end
        end
        world:Fire("BAG_UPDATE_DELAYED")
    end)
end

function C_Item.GetCurrentItemLevel(location)
    local guid = C_Item.GetItemGUID(location)
    return guid and (world.itemLevels[guid] or 1)
end

C_PlayerInfo = {
    CanUseItem = function(itemID)
        return not world.unusableItems[itemID]
    end,
}

-- Items are named after their item IDs (world.itemNames[itemID] if set);
-- nothing while their data hasn't loaded (world.unloadedItems).
function C_Item.GetItemNameByID(itemID)
    if world.unloadedItems[itemID] then
        return nil
    end
    return world.itemNames[itemID] or tostring(itemID)
end

-- By ID: world.quality[itemID] (2, uncommon, by default); nil while its
-- data hasn't loaded (world.unloadedItems).
function C_Item.GetItemQualityByID(itemID)
    if world.unloadedItems[itemID] then
        return nil
    end
    return world.quality[itemID] or 2
end

-- The colors of the quality levels: r, g, b, hex.
function C_Item.GetItemQualityColor(quality)
    local colors = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 } }
    local color = colors[quality] or colors[1]
    local hex = ("ff%02x%02x%02x"):format(
        math.floor(color[1] * 255),
        math.floor(color[2] * 255),
        math.floor(color[3] * 255)
    )
    return color[1], color[2], color[3], hex
end

-- The data of an unloaded item arrives with world:LoadItem.
function C_Item.RequestLoadItemDataByID(itemID)
    table.insert(world.itemDataRequests, itemID)
    world.pendingItemData[itemID] = true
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
Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 18 }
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
