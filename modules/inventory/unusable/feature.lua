-- Unusable equipment: the weapons and armor of the bags and bank this character
-- can't equip because of what they are (mail on a rogue, a sword before its
-- skill is learned, an off-hand weapon without dual wield) get the red tint
-- merchants give their unusable wares. Only the type counts: an item whose
-- level, class or reputation requirement isn't met keeps its colors.
--
-- Files of this slice:
--   feature.lua    registration and lifecycle (this file)
--   locales.lua    strings
--   usability.lua  which items the character can't equip, from their tooltip
--                  (ns.Usability, a service inventory.upgrades uses too)
--   buttons.lua    the tint drawn on item buttons

local _, ns = ...

local Unusable = ns:RegisterFeature("inventory", "unusable", {
    page = "bags",
    order = 5,
})

function Unusable:OnEnable()
    ns:RefreshItemButtons()
end

function Unusable:OnDisable()
    self.Buttons:Disable()
    ns:RefreshItemButtons()
end
