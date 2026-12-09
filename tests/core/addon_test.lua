-- Core helpers (core/addon.lua).

test("GetNPCID reads a creature's or vehicle's GUID, nothing else", function(world)
    local ns = world.ns
    equal(ns:GetNPCID("Creature-0-5250-0-12-2850-0000ABCDEF"), 2850, "creature")
    equal(ns:GetNPCID("Vehicle-0-5250-0-12-28670-0000ABCDEF"), 28670, "vehicle")
    equal(ns:GetNPCID("Pet-0-5250-0-12-165189-0100ABCDEF"), nil, "a player's pet")
    equal(ns:GetNPCID("Player-5250-0ABCDEF1"), nil, "player")
    equal(ns:GetNPCID(nil), nil, "no GUID")
    equal(ns:GetNPCID(world:Secret("Creature-0-5250-0-12-2850-0000ABCDEF")), nil, "secret")
end)
