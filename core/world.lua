-- Places on the world: a map's point and the player's position in the same
-- coordinates (yards on a continent), to measure distances across zones (the
-- encyclopedia's spawns, the palette's nearest NPCs). Nothing compares across
-- continents, and the game gives no position inside an instance.

local _, ns = ...

-- A map's point (x and y from 0 to 100) on the world: its continent, and x
-- and y there (C_Map.GetWorldPosFromMapPos's); nil off any continent.
function ns:MapPointToWorld(mapID, x, y)
    local continentID, position = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x / 100, y / 100))
    if continentID and position then
        return continentID, position.x, position.y
    end
end

-- Where the player is on the world: { continentID, x, y }, as
-- ns:MapPointToWorld's (UnitPosition's first and second returns); nil inside
-- an instance.
function ns:GetPlayerWorldPosition()
    local x, y, _, instanceID = UnitPosition("player")
    if x and y then
        return { continentID = instanceID, x = x, y = y }
    end
end
