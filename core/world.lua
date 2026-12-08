-- Places on the world: a map's point and the player's position in the same
-- coordinates (yards on a continent), to measure distances across zones (the
-- encyclopedia's spawns, the palette's nearest NPCs). Nothing compares across
-- continents, and the game gives no position inside an instance.
--
-- A map lies on its continent as a rectangle, so its points' world positions
-- are a linear function of their map positions (HereBeDragons relies on it
-- too; unmeasured on Forever): each map is asked of the game three times,
-- once, and every point after is arithmetic. Searches measure thousands of
-- spawns a keystroke (combat.targeting's NPCs), which a call to the game and a
-- vector each would slow down.

local _, ns = ...

-- [mapID] = { continentID, origin x, y, x and y per map x, per map y }, false
-- for a map on no continent.
local transforms = {}

local function WorldPosition(mapID, x, y)
    local continentID, position = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
    if continentID and position then
        return continentID, position.x, position.y
    end
end

local function Transform(mapID)
    local transform = transforms[mapID]
    if transform == nil then
        local continentID, originX, originY = WorldPosition(mapID, 0, 0)
        local _, rightX, rightY = WorldPosition(mapID, 1, 0)
        local _, downX, downY = WorldPosition(mapID, 0, 1)
        if continentID and rightX and downX then
            transform = {
                continentID,
                originX,
                originY,
                rightX - originX,
                rightY - originY,
                downX - originX,
                downY - originY,
            }
        end
        transform = transform or false
        transforms[mapID] = transform
    end
    return transform
end

-- A map's point (x and y from 0 to 100) on the world: its continent, and x
-- and y there (C_Map.GetWorldPosFromMapPos's); nil off any continent.
function ns:MapPointToWorld(mapID, x, y)
    local transform = Transform(mapID)
    if transform then
        x, y = x / 100, y / 100
        return transform[1],
            transform[2] + x * transform[4] + y * transform[6],
            transform[3] + x * transform[5] + y * transform[7]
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
