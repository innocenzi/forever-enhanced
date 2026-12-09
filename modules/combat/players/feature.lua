-- Enemy Players: a faction crest beside the health bar of each nameplate of a
-- player of the other faction, to tell players from creatures at a glance.
-- Players of the player's own faction get none, even in a duel: their crest
-- would tell nothing.
-- Blizzard's plates only tell them apart by the health bar's class color,
-- which can read like a creature's (a rogue's yellow, a neutral's).
--
-- Files of this slice:
--   feature.lua  registration and lifecycle (this file)
--   locales.lua  strings
--   crests.lua   the crest on each enemy player's nameplate

local _, ns = ...

local Players = ns:RegisterFeature("combat", "players", {
    page = "combat",
    order = 3,
})

function Players:OnEnable()
    self.Crests:Enable()
end

function Players:OnDisable()
    self.Crests:Disable()
end
