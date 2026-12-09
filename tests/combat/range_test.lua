-- Auto Attack Range: the target's highlight (around its health bar and level
-- badge) turns red while no auto attack reaches it (melee, approximated by the duel distance, about 10 yd;
-- Auto Shot with a ranged weapon; Shoot with a wand), hidden in range, on a
-- target that can't be attacked or is dead, and when disabled; it follows the
-- target and its plate.

local RANGE = "combat.range"
local TICK = 0.1

-- A hostile creature with its nameplate shown, targeted at `yards`.
local function Target(world, yards)
    local guid = world:AddUnit("Defias Thug")
    local plate = world:ShowNamePlate(guid)
    world:SetDistance(guid, yards)
    world:Target(guid)
    return guid, plate
end

-- Equips a ranged weapon of that subclass (Enum.ItemWeaponSubclass).
local function EquipRanged(world, subclass)
    local guid = "RANGED" .. subclass
    world.weaponSubclasses[guid] = subclass
    world.equipped[INVSLOT_RANGED] = guid
end

local function Hunter(world)
    world.player.class = "HUNTER"
    world.playerSpells[75] = true
    EquipRanged(world, Enum.ItemWeaponSubclass.Bows)
end

local function Priest(world)
    world.player.class = "PRIEST"
    world.playerSpells[5019] = true
end

-- The red highlight on the plate, if shown: the textures of ours covering
-- Blizzard's highlights, { bar = (the health bar's), badge = (the level
-- badge's) }, each nil when not shown.
local function Highlight(world, plate)
    local frame
    for _, candidate in ipairs(world.frames) do
        if candidate:GetParent() == plate and candidate ~= plate.UnitFrame and candidate:IsVisible() then
            assert(not frame, "two frames on the plate")
            frame = candidate
        end
    end
    if not frame then
        return nil
    end
    local unitFrame = plate.UnitFrame
    local originals = {
        bar = unitFrame.HealthBarsContainer.healthBar.selectedBorder,
        badge = unitFrame.PlayerLevelDiffFrame.selectedBorder,
    }
    local covers = {}
    for _, texture in ipairs(world.textures) do
        if texture.owner == frame and texture.shown then
            local _, relativeTo = texture:GetPoint(1)
            for key, original in pairs(originals) do
                if relativeTo == original then
                    assert(not covers[key], "two textures over one highlight")
                    covers[key] = texture
                end
            end
        end
    end
    return covers
end

local function Move(world, guid, yards)
    world:SetDistance(guid, yards)
    world:Elapse(TICK)
end

test("turns the highlight red while the target is out of melee range", function(world)
    local guid, plate = Target(world, 3)
    expect(not Highlight(world, plate), "in melee range")

    Move(world, guid, 8)
    expect(not Highlight(world, plate), "melee is approximated by the duel distance")

    Move(world, guid, 12)
    local highlight = Highlight(world, plate)
    expect(highlight, "out of melee range")
    for key, original in pairs({
        bar = plate.UnitFrame.HealthBarsContainer.healthBar.selectedBorder,
        badge = plate.UnitFrame.PlayerLevelDiffFrame.selectedBorder,
    }) do
        local cover = highlight[key]
        expect(cover, key .. ": covered")
        equal(cover:GetAtlas(), original:GetAtlas(), key .. ": Blizzard's art")
        equal(cover.tint[1], RED_FONT_COLOR.r, key .. ": tinted red")
        equal(cover.tint[2], RED_FONT_COLOR.g, key .. ": tinted red")
        local _, _, relativePoint = cover:GetPoint(1)
        equal(relativePoint, "TOPLEFT", key .. ": from its corner")
        local _, relativeTo, bottomRight = cover:GetPoint(2)
        equal(relativeTo, original, key .. ": to the other corner")
        equal(bottomRight, "BOTTOMRIGHT", key .. ": to the other corner")
    end

    Move(world, guid, 4)
    expect(not Highlight(world, plate), "back in melee range")
end)

test("counts Auto Shot for hunters", function(world)
    Hunter(world)
    local guid, plate = Target(world, 20)
    expect(not Highlight(world, plate), "in Auto Shot range")

    Move(world, guid, 6)
    expect(not Highlight(world, plate), "the dead zone can't be told from melee")

    Move(world, guid, 2)
    expect(not Highlight(world, plate), "in melee range")

    Move(world, guid, 40)
    expect(Highlight(world, plate), "past Auto Shot range")
end)

test("counts Auto Shot only with a ranged weapon", function(world)
    Hunter(world)
    world.equipped[INVSLOT_RANGED] = nil
    local _, plate = Target(world, 20)
    world:Elapse(TICK)
    expect(Highlight(world, plate), "nothing to shoot with")
end)

test("counts a wand's Shoot only with a wand", function(world)
    Priest(world)
    local guid, plate = Target(world, 20)
    expect(Highlight(world, plate), "no wand")

    EquipRanged(world, Enum.ItemWeaponSubclass.Wand)
    world:Elapse(TICK)
    expect(not Highlight(world, plate), "in wand range")

    Move(world, guid, 34)
    expect(Highlight(world, plate), "past wand range")
end)

test("shows nothing on a target that can't be attacked or is dead", function(world)
    local friend = world:AddUnit("Guard", true)
    local friendPlate = world:ShowNamePlate(friend)
    world:SetDistance(friend, 20)
    world:Target(friend)
    expect(not Highlight(world, friendPlate), "friendly")

    local guid, plate = Target(world, 20)
    expect(Highlight(world, plate), "hostile")
    world:Kill(guid)
    world:Elapse(TICK)
    expect(not Highlight(world, plate), "dead")
end)

test("follows the target to another plate", function(world)
    local first, firstPlate = Target(world, 20)
    local _, secondPlate = Target(world, 20)
    expect(not Highlight(world, firstPlate), "left the old target")
    expect(Highlight(world, secondPlate), "on the new target")

    world:Target(first)
    expect(Highlight(world, firstPlate), "back on the first")
    expect(not Highlight(world, secondPlate), "only on the target")
end)

test("leaves a plate removed, and comes back with it", function(world)
    local guid, plate = Target(world, 20)
    world:HideNamePlate(guid)
    world:Elapse(TICK)
    for _, frame in ipairs(world.frames) do
        expect(not (frame:IsVisible() and frame:GetParent() == plate), "nothing left on the recycled plate")
    end

    local newPlate = world:ShowNamePlate(guid)
    world:Elapse(TICK)
    expect(Highlight(world, newPlate), "back with the plate")
end)

test("covers only the health bar without a level badge", function(world)
    local _, plate = Target(world, 20)
    plate.UnitFrame.PlayerLevelDiffFrame:Hide()
    world:Elapse(TICK)
    local highlight = Highlight(world, plate)
    expect(highlight.bar, "the health bar's")
    expect(not highlight.badge, "no badge to cover")
end)

test("hides the red highlight when disabled", function(world)
    local _, plate = Target(world, 20)
    expect(Highlight(world, plate), "shown")
    world:Setting(RANGE .. ".enabled"):SetValue(false)
    expect(not Highlight(world, plate), "hidden")
    world:Elapse(TICK)
    expect(not Highlight(world, plate), "stays hidden")

    world:Setting(RANGE .. ".enabled"):SetValue(true)
    expect(Highlight(world, plate), "shown again")
end)

test("checks no range once the target is gone in combat", function(world)
    local guid = Target(world, 20)
    world:EnterCombat()
    world:Kill(guid)
    world:Elapse(TICK)
    world:Target(nil)
    world:Elapse(TICK)
    world:HideNamePlate(guid)
    world:Elapse(TICK)
end)
