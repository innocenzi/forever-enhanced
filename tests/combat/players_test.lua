-- Enemy Players: a faction icon beside the health bar of each nameplate of a
-- player of the other faction, in the raid mark's slot, or the
-- classification's while the unit is marked; none on creatures, nor on
-- players of the player's faction (even in a duel), nor when disabled; it
-- follows plates as they're recycled.

local PLAYERS = "combat.players"

-- The shown faction icon on the plate, if any: a texture of ours on a frame
-- child of its unit frame, other than Blizzard's own.
local function Crest(world, plate)
    local unitFrame = plate.UnitFrame
    local blizzard = {
        [unitFrame.HealthBarsContainer] = true,
        [unitFrame.CastBarsContainer] = true,
        [unitFrame.PlayerLevelDiffFrame] = true,
        [unitFrame.RaidTargetFrame] = true,
    }
    local crest
    for _, frame in ipairs(world.frames) do
        if frame:GetParent() == unitFrame and not blizzard[frame] and frame:IsVisible() then
            assert(not crest, "two crests on the plate")
            crest = frame
        end
    end
    if not crest then
        return nil
    end
    for _, texture in ipairs(world.textures) do
        if texture.owner == crest and texture.shown then
            return texture, crest
        end
    end
end

-- How far left of the health bar the crest stands, at its height.
local function Offset(crest, plate)
    local point, relativeTo, relativePoint, x = crest:GetPoint(1)
    equal(point, "CENTER", "centered")
    equal(relativeTo, plate.UnitFrame.HealthBarsContainer.healthBar, "beside the health bar")
    equal(relativePoint, "LEFT", "at its left end")
    return -x
end

test("shows the faction icon on players of the other faction", function(world)
    local guid = world:AddPlayer("Arthas", "Alliance")
    local plate = world:ShowNamePlate(guid)
    local icon, crest = Crest(world, plate)
    expect(icon, "shown")
    equal(icon:GetAtlas(), "UI-HUD-UnitFrame-SmallCircle-Alliance", "the target frame's faction icon")
    expect(Offset(crest, plate) > crest:GetWidth() / 2, "left of the bar, clear of it")
end)

test("shows the Horde's icon to Alliance players", function(world)
    world.player.faction = "Alliance"
    local icon = Crest(world, world:ShowNamePlate(world:AddPlayer("Thrall", "Horde")))
    expect(icon, "shown")
    equal(icon:GetAtlas(), "UI-HUD-UnitFrame-SmallCircle-Horde", "their faction's")
end)

test("shows nothing on players of the player's faction, even in a duel", function(world)
    local friend = world:ShowNamePlate(world:AddPlayer("Thrall", "Horde"))
    local duel = world:ShowNamePlate(world:AddPlayer("Garrosh", "Horde", true))
    expect(not Crest(world, friend), "friendly")
    expect(not Crest(world, duel), "in a duel")
end)

test("shows nothing on creatures", function(world)
    local hostile = world:ShowNamePlate(world:AddUnit("Defias Thug"))
    local friendly = world:ShowNamePlate(world:AddUnit("Guard", true))
    expect(not Crest(world, hostile), "hostile")
    expect(not Crest(world, friendly), "friendly")
end)

test("moves beside a raid mark", function(world)
    local guid = world:AddPlayer("Arthas", "Alliance", true)
    local plate = world:ShowNamePlate(guid)
    local _, crest = Crest(world, plate)
    local beside = Offset(crest, plate)
    local markWidth = plate.UnitFrame.RaidTargetFrame:GetWidth()

    -- Offsets are kept as the client's floats.
    local function Near(a, b)
        return math.abs(a - b) < 0.001
    end

    world:SetRaidTarget(guid, 8)
    expect(Near(Offset(crest, plate), beside + markWidth), "left of the raid mark")

    world:SetRaidTarget(guid, 0)
    expect(Near(Offset(crest, plate), beside), "back beside the health bar")

    world:SetRaidTarget(guid, 1)
    world:HideNamePlate(guid)
    plate = world:ShowNamePlate(guid)
    _, crest = Crest(world, plate)
    expect(Near(Offset(crest, plate), beside + markWidth), "marked as its plate is shown")
end)

test("follows plates as they're recycled", function(world)
    local player = world:AddPlayer("Arthas", "Alliance")
    local plate = world:ShowNamePlate(player)
    expect(Crest(world, plate), "on the player's plate")
    world:HideNamePlate(player)

    local creature = world:AddUnit("Defias Thug")
    plate = world:ShowNamePlate(creature)
    expect(not Crest(world, plate), "not on the creature given the player's unit frame")

    plate = world:ShowNamePlate(player)
    expect(Crest(world, plate), "back with the player's plate")
end)

test("hides the icons when disabled, and shows them again when enabled", function(world)
    local plate = world:ShowNamePlate(world:AddPlayer("Arthas", "Alliance"))
    world:Setting(PLAYERS .. ".enabled"):SetValue(false)
    expect(not Crest(world, plate), "hidden")
    world:Fire("UNIT_FACTION", "player")
    expect(not Crest(world, plate), "stays hidden")

    world:Setting(PLAYERS .. ".enabled"):SetValue(true)
    expect(Crest(world, plate), "shown again")
end)
