-- The fake client's the player: identity, stats, talents, classes, races, reputation, achievements.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...

-- Player ----------------------------------------------------------------------------------

local function UnitGUIDOf(unit)
    if unit == "player" then
        return world.player.guid
    elseif unit == "target" then
        return world.target
    elseif unit == "mouseover" then
        return world.mouseover
    elseif unit == "pet" then
        return world.pet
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

-- Creatures' names by GUID (world:AddUnit, units.lua).
world.unitNames = {}

-- The player, a party member (name, then surname, like Forever's), the
-- trade partner ("NPC": name, and realm when not the player's), or a
-- creature (world.unitNames).
function UnitName(unit)
    local guid = (unit == "target" or unit == "mouseover" or unit == "pet" or unit:match("^nameplate%d+$"))
        and UnitGUIDOf(unit)
    if guid and world.unitNames[guid] then
        return world.unitNames[guid]
    end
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
    -- The class's three trees, groups 101 to 103 of tree 1, named "Tree 1"
    -- to "Tree 3" (the client names them in its language), given last first
    -- (orderIndex says their order in the talent frame).
    GetGroupDisplayInfoByTreeID = function(treeID)
        assert(treeID == 1, "unmodelled tree")
        local groups = {}
        for index = 3, 1, -1 do
            table.insert(groups, {
                groupID = 100 + index,
                displayName = "Tree " .. index,
                orderIndex = index - 1,
                treeID = treeID,
            })
        end
        return groups
    end,
    -- Points spent per tree: world.player.treePoints = { first, second, third }.
    -- With no point spent, nothing (measured).
    GetGroupCurrencyInfo = function(configID, groupIDs)
        local infos = {}
        local points = world.player.treePoints or {}
        for _, groupID in ipairs(groupIDs) do
            local spent = points[groupID - 100] or 0
            if spent > 0 then
                table.insert(infos, { traitNodeGroupID = groupID, currencyInfos = { { spent = spent } } })
            end
        end
        return infos
    end,
}

-- Spends points in the trees ({ first, second, third } in all), like learning talents.
function world:SpendTreePoints(points)
    assert(not self.inCombat, "talents don't change in combat")
    self.player.treePoints = points
    self:Fire("TRAIT_CONFIG_UPDATED", 1)
end

-- Switches to the other dual spec, whose trees have these points.
function world:SwitchSpec(points)
    assert(not self.inCombat, "specs don't switch in combat")
    self.player.treePoints = points
    self:Fire("ACTIVE_TALENT_GROUP_CHANGED", 2, 1)
end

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

-- Other players' factions, by GUID (world:AddPlayer, units.lua); creatures have none.
world.unitFactions = {}

function UnitFactionGroup(unit)
    if unit == "player" then
        return world.player.faction, world.player.faction
    end
    local guid = UnitGUIDOf(unit)
    local faction = guid and world.unitFactions[guid]
    return faction, faction
end

-- Whole seconds, moving with the clock.
function GetServerTime()
    return 1700000000 + math.floor(world.now)
end

-- world.playerControlled[guid]: a creature the player controls (a pet).
world.playerControlled = {}

-- The player's pet (world.pet, a GUID): a tamed beast keeps the wild one's GUID, a
-- Creature one with its NPC ID (measured with the hunter quests' Taming Rod only, build
-- 71346; with Tame Beast, unmeasured). world:SetPet(guid) summons it, nil dismisses it
-- (UNIT_PET).
function world:SetPet(guid)
    self.pet = guid
    if guid then
        self.playerControlled[guid] = true
    end
    self:Fire("UNIT_PET", "player")
end

-- The pet's experience: GetPetExperience's current and needed for its next level, 0 and 0
-- without a pet or for one that gains none (like the client: Blizzard's PaperDollFrame.lua
-- hides the pet's bar then). world:SetPetExperience(current, nextXP) changes it
-- (UNIT_PET_EXPERIENCE).
world.petExperience = { 0, 0 }

function world:SetPetExperience(current, nextXP)
    self.petExperience = { current, nextXP }
    self:Fire("UNIT_PET_EXPERIENCE")
end

function GetPetExperience()
    if not world.pet then
        return 0, 0
    end
    return world.petExperience[1], world.petExperience[2]
end

-- The hunter's stable: world.stable.active and world.stable.stabled, the creature IDs of
-- the pets tamed (C_StableInfo's PetInfo, its creatureID), or { creatureID, name, level }
-- (the pet out's as UnitName and UnitLevel give them: world.unitNames, world.npcLevels). Measured (build 71346): a pet
-- tamed with Tame Beast is in the active list at once, away from the stable, with a "Pet-"
-- GUID (world:SetPet); a Taming Rod's pet is in neither list.
-- world:OpenStable(active, stabled) is the player at the stable master, the stable's lists
-- those (PET_STABLE_SHOW); world:CloseStable() leaves it (PET_STABLE_CLOSED).
world.stable = { active = {}, stabled = {}, open = false }

-- (each a creature ID, or { creatureID, name, level })
local function PetInfos(pets)
    local infos = {}
    for index, pet in ipairs(pets) do
        pet = type(pet) == "table" and pet or { creatureID = pet }
        infos[index] =
            { slotID = index, creatureID = pet.creatureID, name = pet.name or "Pet " .. index, level = pet.level or 1 }
    end
    return infos
end

C_StableInfo = {
    GetActivePetList = function()
        return PetInfos(world.stable.active)
    end,
    GetStabledPetList = function()
        return PetInfos(world.stable.stabled)
    end,
    IsAtStableMaster = function()
        return world.stable.open
    end,
}

function world:OpenStable(active, stabled)
    self.stable = { active = active or {}, stabled = stabled or {}, open = true }
    self:Fire("PET_STABLE_SHOW")
end

function world:CloseStable()
    self.stable.open = false
    self:Fire("PET_STABLE_CLOSED")
end

-- Units the fake client doesn't model (focus...) don't exist.
function UnitExists(unit)
    local modelled = unit == "player"
        or unit == "pet"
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
