-- Whether one of the player's auto attacks reaches a unit: melee (every
-- class), Auto Shot with a ranged weapon that isn't a wand (hunters), Shoot
-- with a wand.
--
-- Measured in game (build 71346, a level 5 hunter):
-- - C_Spell.IsSpellInRange is nil for Attack (6603: its range is "Self
--   Only"), and true at any distance for melee spells (Raptor Strike's range
--   reads 0 to 0, its action button's check too): no spell tells melee range.
-- - So melee is approximated by CheckInteractDistance(unit, 3) (the duel
--   distance, about 10 yd): interact distances 2, 3 and 5 turned true
--   together, at the edge of Auto Shot's dead zone (too close to shoot, too
--   far to hit), so between about 5 and 10 yd melee counts as in range, and
--   the dead zone isn't told apart from melee. The distance is the units'
--   centers', while melee reaches a large creature from farther (unmeasured).
--   Readable in combat on a hostile target; called on no unit in combat, it
--   is a blocked action: only ever call it on a unit that exists.
-- - Auto Shot's check is true from 8 to 35 yd, false otherwise (the dead
--   zone too), not secret in combat. Shoot's (a wand's, 30 yd) is unmeasured.

local _, ns = ...

local Range = ns:GetFeature("combat", "range")

local Reach = {}
Range.Reach = Reach

local AUTO_SHOT = 75
local SHOOT = 5019
local DUEL_DISTANCE = 3

-- The ranged auto attack the equipped ranged weapon allows, if the player knows it.
local function RangedAttack()
    local itemID = GetInventoryItemID("player", INVSLOT_RANGED)
    if not itemID then
        return nil
    end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if classID ~= Enum.ItemClass.Weapon then
        return nil
    end
    local spellID = subclassID == Enum.ItemWeaponSubclass.Wand and SHOOT or AUTO_SHOT
    return IsPlayerSpell(spellID) and spellID or nil
end

-- Whether an auto attack reaches the unit, which must exist.
function Reach:Get(unit)
    if CheckInteractDistance(unit, DUEL_DISTANCE) then
        return true
    end
    local ranged = RangedAttack()
    return ranged ~= nil and C_Spell.IsSpellInRange(ranged, unit) == true
end
