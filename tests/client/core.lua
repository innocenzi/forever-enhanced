-- The fake client's Lua and core helpers, Enum, Constants, the clock, timers, events, secret values.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The world has a fake clock (world.now): world:Elapse moves it, running the
-- timers due, world:RunFrames runs frames as it moves. Work paced by time
-- (ns:CreateFrameBudget, core/pacing.lua: the encyclopedia index's build and
-- searches, the Quests tab's catalog) reads debugprofilestop, the fake client's
-- clock: it moves world.profileTick ms per read (about what as many index entries
-- cost in game), so pacing is the same on every machine. A test waiting for such
-- work steps frames (world:NextFrame()). The player is in combat while
-- world.inCombat (world:EnterCombat, world:LeaveCombat).

local world, client = ...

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
    ItemWeaponSubclass = { Bows = 2, Sword1H = 7, Dagger = 15, Wand = 19, Fishingpole = 20 },
}
Constants = {
    QuestWatchConsts = { MAX_QUEST_WATCHES = 25 },
    MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 18 },
}

function InCombatLockdown()
    return world.inCombat
end

-- True from PLAYER_LOGIN on (world:Fire sets it).
function IsLoggedIn()
    return world.loggedIn == true
end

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

-- Events, frames and combat --------------------------------------------------------------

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

-- Text without its color codes (|cAARRGGBB, named ones like |cnIQ1:, |r).
local function StripColors(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""))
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

client.StripColors = StripColors
