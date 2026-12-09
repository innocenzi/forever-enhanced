-- Auto Attack Range: the target's nameplate highlight (the borders around its
-- health bar and level badge) turns red while none of the player's auto
-- attacks reaches the target: melee, Auto Shot (hunters) or a wand's Shoot.
-- Only on a target the player can attack and that's alive. The client tells
-- no melee range: within about 10 yd counts as in melee (reach.lua says why).
--
-- Files of this slice:
--   feature.lua    registration and lifecycle (this file)
--   locales.lua    strings
--   reach.lua      the player's auto attacks and whether one reaches a unit
--   highlight.lua  the red highlight on the target's nameplate

local _, ns = ...

local Range = ns:RegisterFeature("combat", "range", {
    page = "combat",
    order = 2,
})

function Range:OnEnable()
    self.Highlight:Enable()
end

function Range:OnDisable()
    self.Highlight:Disable()
end
