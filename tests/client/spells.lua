-- The fake client's spells: casting, cooldowns, the spellbook, refused casts, minimap tracking.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- Spells (world.spells, by ID, ranks pointing to their `base`) are cast by name
-- (the client casts the highest rank). A cast fails with UI_ERROR_MESSAGE when
-- the spell isn't usable (world.unusableSpells, world.noPowerSpells, by base
-- ID; world.noPowerRanks, by rank) or during the global cooldown
-- (GLOBAL_COOLDOWN seconds after a cast); spells marked `offGlobalCooldown`
-- neither wait for it nor start it.
-- Like the client, a refused cast reports its error at once. world.casts lists
-- the names cast; world.uiErrors the errors UIErrorsFrame showed.

local world, client = ...
local SERVER_CONFIRM_SECONDS = client.SERVER_CONFIRM_SECONDS
local PROFESSION_NAMES = client.PROFESSION_NAMES
local PROFESSION_SPELL_OFFSET = client.PROFESSION_SPELL_OFFSET
local PROFESSION_SPELL_STRIDE = client.PROFESSION_SPELL_STRIDE
local ProfessionOfSpell = client.ProfessionOfSpell
local GLOBAL_COOLDOWN = client.GLOBAL_COOLDOWN
local AssertAllowed = client.AssertAllowed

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

-- Spells ------------------------------------------------------------------------------

-- The reach of the ranged auto attacks, { min, max } in yards: Auto Shot
-- (measured: true from 8 to 35 yd, false in the dead zone under 8), Shoot
-- (wands, from the spell's data, unmeasured).
local SPELL_RANGES = { [75] = { 8, 35 }, [5019] = { 0, 30 } }
-- Like the client (measured), melee spells' range checks are true at any
-- distance (their range reads 0 to 0), and Attack's is nil ("Self Only").
local MELEE_SPELLS = { [2973] = true }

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
    -- Whether the unit (the target by default) stands within the spell's reach
    -- (world.distances, units.lua); nil without such a unit, or for a spell
    -- with no reach modelled or that the player doesn't know.
    IsSpellInRange = function(spellID, unit)
        local guid = world:Reveal(UnitGUID(unit or "target"))
        if not guid or not IsPlayerSpell(spellID) then
            return nil
        end
        if MELEE_SPELLS[spellID] then
            return true
        end
        local range = SPELL_RANGES[spellID]
        if not range then
            return nil
        end
        local yards = world.distances[guid] or 0
        return yards >= range[1] and yards <= range[2]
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

-- Spell cooldowns and the cursor ------------------------------------------------------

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

client.BaseSpell = BaseSpell
client.DeliverErrors = DeliverErrors
