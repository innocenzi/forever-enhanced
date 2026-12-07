-- Tracking after death: the tracking spells that were on when the player died
-- are turned back on when they come back to life, and only those.

local FLIGHT_MASTER, FIND_HERBS, FIND_MINERALS = 1, 2, 3

local function IsOn(index)
    return C_Minimap.GetTrackingInfo(index).active
end

-- Turns a tracking spell on from the minimap's menu, past its global cooldown.
local function TurnOn(world, index)
    C_Minimap.SetTracking(index, true)
    world:Elapse(2)
    expect(IsOn(index), "turned on from the menu")
    world.trackingCasts = {}
end

-- Back to life, and the time a tracking spell takes to be on.
local function Resurrect(world)
    world:Resurrect()
    world:Elapse(0.5)
end

test("turns the tracking spell back on after a corpse run", function(world)
    TurnOn(world, FIND_HERBS)
    world:Die()
    equal(IsOn(FIND_HERBS), false, "death ends it")
    world:Elapse(5)
    world:ReleaseSpirit()
    world:Elapse(30)
    equal(#world.trackingCasts, 0, "nothing cast as a ghost")
    Resurrect(world)
    equal(IsOn(FIND_HERBS), true)
    equal(IsOn(FIND_MINERALS), false, "the other was off")
    equal(world:TickerCount(), 0, "stops trying once it's on")
    world:Elapse(30)
    equal(#world.trackingCasts, 1, "cast once")
end)

test("turns it back on when resurrected on the spot", function(world)
    TurnOn(world, FIND_MINERALS)
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    equal(IsOn(FIND_MINERALS), true)
end)

test("tries again when the cast is refused", function(world)
    TurnOn(world, FIND_HERBS)
    world:Die()
    world:Elapse(5)
    -- The global cooldown of a spell cast right at the resurrection.
    world.gcdUntil = world.now + 1.5
    Resurrect(world)
    equal(IsOn(FIND_HERBS), false, "refused during the global cooldown")
    world:Elapse(2)
    equal(IsOn(FIND_HERBS), true)
    equal(world:TickerCount(), 0, "stops trying")
end)

test("turns both back on, one cast after the other", function(world)
    TurnOn(world, FIND_HERBS)
    TurnOn(world, FIND_MINERALS)
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    world:Elapse(10)
    equal(IsOn(FIND_HERBS), true)
    equal(IsOn(FIND_MINERALS), true)
    -- Still both the next time.
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    world:Elapse(10)
    equal(IsOn(FIND_HERBS), true, "herbs again")
    equal(IsOn(FIND_MINERALS), true, "minerals again")
end)

test("gives up when the game keeps refusing", function(world)
    TurnOn(world, FIND_HERBS)
    world:Die()
    world:Elapse(5)
    world.gcdUntil = math.huge
    Resurrect(world)
    world:Elapse(60)
    equal(#world.trackingCasts, 0, "refused every time")
    equal(world:TickerCount(), 0)
    -- What was on isn't forgotten.
    world.gcdUntil = -math.huge
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    equal(IsOn(FIND_HERBS), true)
end)

test("leaves off the tracking the player turned off", function(world)
    TurnOn(world, FIND_HERBS)
    C_Minimap.SetTracking(FIND_HERBS, false)
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    world:Elapse(10)
    equal(IsOn(FIND_HERBS), false)
    equal(#world.trackingCasts, 0)
end)

test("follows the tracking the player changes right after coming back", function(world)
    TurnOn(world, FIND_HERBS)
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    C_Minimap.SetTracking(FIND_HERBS, false)
    world:Elapse(10)
    equal(IsOn(FIND_HERBS), false, "left off")
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    equal(IsOn(FIND_HERBS), false, "and not turned on the next time")
end)

test("leaves the menu's filters alone", function(world)
    expect(IsOn(FLIGHT_MASTER), "a filter on, which death leaves on")
    world:Die()
    world:Elapse(5)
    C_Minimap.SetTracking(FLIGHT_MASTER, false)
    Resurrect(world)
    world:Elapse(10)
    equal(IsOn(FLIGHT_MASTER), false, "turned off while dead: not turned back on like a spell")
end)

test("remembers the tracking on when the feature is turned on", function(world)
    world:Setting("professions.tracking.enabled"):SetValue(false)
    world:NextFrame()
    C_Minimap.SetTracking(FIND_HERBS, true)
    world:Elapse(2)
    world:Setting("professions.tracking.enabled"):SetValue(true)
    world:NextFrame()
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    equal(IsOn(FIND_HERBS), true)
end)

test("does nothing while disabled", function(world)
    TurnOn(world, FIND_HERBS)
    world:Setting("professions.tracking.enabled"):SetValue(false)
    world:NextFrame()
    world:Die()
    world:Elapse(5)
    Resurrect(world)
    world:Elapse(10)
    equal(IsOn(FIND_HERBS), false)
    equal(world:TickerCount(), 0)
end)

test("turns it back on for a player who logged in as a ghost", function(world)
    equal(IsOn(FIND_MINERALS), false, "ended by the death, a session ago")
    world:Elapse(5)
    Resurrect(world)
    equal(IsOn(FIND_MINERALS), true)
end, {
    characterSavedVariables = function()
        return { professions = { tracking = { spells = { [2580] = true } } } }
    end,
    before = function(world)
        world.playerGhost = true
    end,
})
