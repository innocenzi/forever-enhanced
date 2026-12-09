-- Auto Attack Range: the target's highlight (Blizzard's borders around its
-- health bar and level badge) turns red while no auto attack reaches it
-- (melee, approximated by the duel distance, about 10 yd; Auto Shot with a
-- ranged weapon; Shoot with a wand), and gets its color back in range, on a
-- target that can't be attacked or is dead, when the plate goes away and
-- when disabled.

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

local function IsRed(texture)
    local r, g, b = texture:GetVertexColor()
    local red = RED_FONT_COLOR
    return r == red.r and g == red.g and b == red.b
end

-- The borders of a unit frame's target highlight.
local function Borders(unitFrame)
    return unitFrame.HealthBarsContainer.healthBar.selectedBorder, unitFrame.PlayerLevelDiffFrame.selectedBorder
end

-- Whether the plate's target highlight is red (both its borders).
local function Highlight(plate)
    local bar, badge = Borders(plate.UnitFrame)
    equal(IsRed(bar), IsRed(badge), "both borders together")
    return IsRed(bar)
end

local function Move(world, guid, yards)
    world:SetDistance(guid, yards)
    world:Elapse(TICK)
end

test("turns the highlight red while the target is out of melee range", function(world)
    local guid, plate = Target(world, 3)
    expect(not Highlight(plate), "in melee range")

    Move(world, guid, 8)
    expect(not Highlight(plate), "melee is approximated by the duel distance")

    Move(world, guid, 12)
    expect(Highlight(plate), "out of melee range")

    Move(world, guid, 4)
    expect(not Highlight(plate), "back in melee range")
    for _, border in ipairs({ Borders(plate.UnitFrame) }) do
        equal(table.concat({ border:GetVertexColor() }, " "), "1 1 1 1", "the color it had")
    end
end)

test("counts Auto Shot for hunters", function(world)
    Hunter(world)
    local guid, plate = Target(world, 20)
    expect(not Highlight(plate), "in Auto Shot range")

    Move(world, guid, 6)
    expect(not Highlight(plate), "the dead zone can't be told from melee")

    Move(world, guid, 2)
    expect(not Highlight(plate), "in melee range")

    Move(world, guid, 40)
    expect(Highlight(plate), "past Auto Shot range")
end)

test("counts Auto Shot only with a ranged weapon", function(world)
    Hunter(world)
    world.equipped[INVSLOT_RANGED] = nil
    local _, plate = Target(world, 20)
    world:Elapse(TICK)
    expect(Highlight(plate), "nothing to shoot with")
end)

test("counts a wand's Shoot only with a wand", function(world)
    Priest(world)
    local guid, plate = Target(world, 20)
    expect(Highlight(plate), "no wand")

    EquipRanged(world, Enum.ItemWeaponSubclass.Wand)
    world:Elapse(TICK)
    expect(not Highlight(plate), "in wand range")

    Move(world, guid, 34)
    expect(Highlight(plate), "past wand range")
end)

test("shows nothing on a target that can't be attacked or is dead", function(world)
    local friend = world:AddUnit("Guard", true)
    local friendPlate = world:ShowNamePlate(friend)
    world:SetDistance(friend, 20)
    world:Target(friend)
    expect(not Highlight(friendPlate), "friendly")

    local guid, plate = Target(world, 20)
    expect(Highlight(plate), "hostile")
    world:Kill(guid)
    world:Elapse(TICK)
    expect(not Highlight(plate), "dead")
end)

test("follows the target to another plate", function(world)
    local first, firstPlate = Target(world, 20)
    local _, secondPlate = Target(world, 20)
    expect(not Highlight(firstPlate), "left the old target")
    expect(Highlight(secondPlate), "on the new target")

    world:Target(first)
    expect(Highlight(firstPlate), "back on the first")
    expect(not Highlight(secondPlate), "only on the target")
end)

test("gives the borders their color back when the plate goes away", function(world)
    local guid, plate = Target(world, 20)
    local unitFrame = plate.UnitFrame
    world:HideNamePlate(guid)
    for _, border in ipairs({ Borders(unitFrame) }) do
        expect(not IsRed(border), "the unit frame goes on to another unit")
    end

    local newPlate = world:ShowNamePlate(guid)
    world:Elapse(TICK)
    expect(Highlight(newPlate), "back with the plate")
end)

test("hides the red highlight when disabled", function(world)
    local _, plate = Target(world, 20)
    expect(Highlight(plate), "shown")
    world:Setting(RANGE .. ".enabled"):SetValue(false)
    expect(not Highlight(plate), "hidden")
    world:Elapse(TICK)
    expect(not Highlight(plate), "stays hidden")

    world:Setting(RANGE .. ".enabled"):SetValue(true)
    expect(Highlight(plate), "shown again")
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
