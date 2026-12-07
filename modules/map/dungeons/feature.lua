-- Dungeon maps: the map of the dungeon or raid the player is in, shown over the world
-- map when it's opened there (the client has no dungeon maps: it shows the zone around
-- the entrance). Its floors, and its bosses as pins. Never the player's position: the
-- game keeps it from addons inside instances.
--
-- The data and the map widget aren't this feature's: they are ns.Dungeons, a service
-- the encyclopedia uses too, whether or not this feature is on (instances.lua's header
-- lists its files, in this folder).
--
-- TAINT: the map is a frame of ours over Blizzard's map. It only reads Blizzard's map
-- (its map ID) and never writes into it.
--
-- Files of this slice:
--   feature.lua   registration and lifecycle (this file)
--   locales.lua   strings (ns.Dungeons' too)
--   worldmap.lua  ns.Dungeons' widget over Blizzard's world map, inside a known instance

local _, ns = ...

local DungeonMaps = ns:RegisterFeature("map", "dungeons", {
    page = "map",
    order = 5,
})

function DungeonMaps:OnEnable()
    self.WorldMap:Enable()
end

function DungeonMaps:OnDisable()
    self.WorldMap:Disable()
end
