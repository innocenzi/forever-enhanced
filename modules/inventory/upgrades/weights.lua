-- What each stat of an item is worth to a character, per class and talent tree
-- (in the talent frame's order, see talents.lua), in points of what the tree
-- values most. Hand-written from the classic game's conversions (a rogue's
-- agility gives attack power and critical strike, its strength attack power
-- alone; a point of weapon damage per second is worth 14 attack power), not
-- measured on Forever: tune them here.
--
-- C_Item.GetItemStats gives an item's stats keyed by their global string's name
-- (measured, build 71346): primary stats (ITEM_MOD_AGILITY_SHORT, ...), armor
-- (RESISTANCE0_NAME), a weapon's damage per second
-- (ITEM_MOD_DAMAGE_PER_SECOND_SHORT, unrounded) and its Equip bonuses as
-- ratings (attack power, critical strike and hit rating, Devilsaur Gauntlets'
-- 14 critical strike rating; spell power, spell damage and healing apart,
-- mana every 5 seconds, defense rating). Equip effects that are spells
-- (Blackhand's Breadth's 2% critical strike) aren't stats: they count for
-- nothing. Random-suffix stats: unmeasured.

local _, ns = ...

local Upgrades = ns:GetFeature("inventory", "upgrades")

local Weights = {}
Upgrades.Weights = Weights

-- GetItemStats keys -> our stat names (any other stat counts for nothing:
-- resistances, for one). "dps" becomes "rangedDps" on a ranged weapon.
Weights.STATS = {
    ITEM_MOD_STRENGTH_SHORT = "str",
    ITEM_MOD_AGILITY_SHORT = "agi",
    ITEM_MOD_STAMINA_SHORT = "sta",
    ITEM_MOD_INTELLECT_SHORT = "int",
    ITEM_MOD_SPIRIT_SHORT = "spi",
    RESISTANCE0_NAME = "armor",
    ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "dps",
    ITEM_MOD_ATTACK_POWER_SHORT = "ap",
    ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "rap",
    ITEM_MOD_CRIT_RATING_SHORT = "crit",
    ITEM_MOD_CRIT_MELEE_RATING_SHORT = "crit",
    ITEM_MOD_CRIT_RANGED_RATING_SHORT = "crit",
    ITEM_MOD_CRIT_SPELL_RATING_SHORT = "spellCrit",
    ITEM_MOD_HIT_RATING_SHORT = "hit",
    ITEM_MOD_HIT_MELEE_RATING_SHORT = "hit",
    ITEM_MOD_HIT_RANGED_RATING_SHORT = "hit",
    ITEM_MOD_HIT_SPELL_RATING_SHORT = "spellHit",
    -- Spell power raises damage and healing alike; the other two one of them.
    ITEM_MOD_SPELL_POWER_SHORT = "sp",
    ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "spellDamage",
    ITEM_MOD_SPELL_HEALING_DONE_SHORT = "healing",
    ITEM_MOD_MANA_REGENERATION_SHORT = "mp5",
    ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "def",
    ITEM_MOD_DODGE_RATING_SHORT = "dodge",
    ITEM_MOD_PARRY_RATING_SHORT = "parry",
    ITEM_MOD_BLOCK_RATING_SHORT = "block",
    ITEM_MOD_BLOCK_VALUE_SHORT = "blockValue",
}

-- Armor's worth when a tree doesn't say: enough to prefer, between two items
-- of equal stats, the sturdier one, and to rank the first statless pieces.
local ARMOR = 0.01

-- Physical damage: melee (str and agi as the class converts them).
local function Melee(weights)
    weights.ap = weights.ap or 0.5
    weights.crit = weights.crit or 1
    weights.hit = weights.hit or 1.1
    weights.dps = weights.dps or 7
    return weights
end

-- Spell damage: what raises damage, the rest for mana.
local function Caster(weights)
    weights.sp = weights.sp or 1
    weights.spellDamage = weights.spellDamage or weights.sp
    weights.spellCrit = weights.spellCrit or 0.7
    weights.spellHit = weights.spellHit or 0.9
    return weights
end

-- Healing: what raises healing, the rest for mana.
local function Healer(weights)
    weights.healing = weights.healing or 1
    weights.sp = weights.sp or weights.healing
    weights.spellDamage = weights.spellDamage or 0.1
    weights.spellCrit = weights.spellCrit or 0.6
    return weights
end

-- Tanking: staying alive first, threat second.
local function Tank(weights)
    weights.def = weights.def or 1
    weights.dodge = weights.dodge or 1
    weights.parry = weights.parry or 0.9
    weights.block = weights.block or 0.6
    weights.blockValue = weights.blockValue or 0.4
    return weights
end

-- Class file -> { default = the tree of a character with no point spent,
-- [1..3] = weights per tree } (one table for all three when the class values
-- the same stats in each).
local CLASSES = {
    WARRIOR = {
        default = 1,
        Melee({ str = 1, agi = 0.7, sta = 0.4 }), -- Arms
        Melee({ str = 1, agi = 0.7, sta = 0.4 }), -- Fury
        Tank({ sta = 1, armor = 0.06, agi = 0.6, str = 0.5, hit = 0.4, dps = 3 }), -- Protection
    },
    PALADIN = {
        default = 3,
        Healer({ int = 1, mp5 = 2, spi = 0.4, sta = 0.3 }), -- Holy
        Tank({ sta = 1, armor = 0.05, sp = 0.7, spellDamage = 0.7, str = 0.5, int = 0.4, dps = 2 }), -- Protection
        Melee({ str = 1, agi = 0.6, sta = 0.4, int = 0.3, sp = 0.3, spellDamage = 0.3 }), -- Retribution
    },
    HUNTER = {
        default = 1,
        all = Melee({ agi = 1, rap = 0.4, ap = 0.1, int = 0.3, sta = 0.35, rangedDps = 6, dps = 0.5 }),
    },
    ROGUE = {
        default = 1,
        all = Melee({ agi = 1, str = 0.55, sta = 0.35, rangedDps = 0.5 }),
    },
    PRIEST = {
        default = 3,
        Healer({ int = 1, spi = 0.8, mp5 = 2, sta = 0.3, rangedDps = 1 }), -- Discipline
        Healer({ int = 1, spi = 0.8, mp5 = 2, sta = 0.3, rangedDps = 1 }), -- Holy
        Caster({ int = 0.6, spi = 0.5, sta = 0.4, mp5 = 1, rangedDps = 1 }), -- Shadow
    },
    SHAMAN = {
        default = 2,
        Caster({ int = 0.8, mp5 = 1.5, sta = 0.3 }), -- Elemental
        Melee({ str = 1, agi = 0.7, sta = 0.4, int = 0.3 }), -- Enhancement
        Healer({ int = 1, mp5 = 2.5, spi = 0.4, sta = 0.3 }), -- Restoration
    },
    MAGE = {
        default = 1,
        all = Caster({ int = 0.6, spi = 0.4, sta = 0.35, mp5 = 1, rangedDps = 1 }),
    },
    WARLOCK = {
        default = 1,
        all = Caster({ sta = 0.6, int = 0.5, spi = 0.3, rangedDps = 1 }),
    },
    DRUID = {
        default = 2,
        Caster({ int = 0.7, spi = 0.4, mp5 = 1.5, sta = 0.3 }), -- Balance
        -- Shapeshifted: strength and agility are attack power, the weapon's damage nothing.
        Melee({ str = 1, agi = 0.9, sta = 0.6, armor = 0.02, dodge = 0.8, dps = 0 }), -- Feral
        Healer({ int = 1, spi = 0.6, mp5 = 2, sta = 0.3 }), -- Restoration
    },
}

for _, class in pairs(CLASSES) do
    for tree = 1, 3 do
        class[tree] = class[tree] or class.all
        class[tree].armor = class[tree].armor or ARMOR
    end
end

-- The tree a character of this class with no point spent is taken to follow.
function Weights:GetDefaultTree(classFile)
    local class = CLASSES[classFile]
    return class and class.default or 1
end

-- { [stat name] = worth } for the class and tree; nil for a class unknown.
function Weights:Get(classFile, tree)
    local class = CLASSES[classFile]
    return class and class[tree]
end
