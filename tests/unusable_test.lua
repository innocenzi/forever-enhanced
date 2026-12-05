-- Unusable equipment: the weapons and armor of the bags and bank whose tooltip
-- shows their slot or type in red are tinted red. The fake bag starts as:
-- G1 G2 - GJUNK, the first bank tab as: B1 - B2 -.

-- The tooltip's colors (test files load before the fake client: made when used).
local RED, WHITE = "red", "white"
local function Color(name)
    if name == RED then
        return CreateColor(1, 0.125, 0.125)
    end
    return CreateColor(1, 1, 1)
end

-- Makes `item` a piece of equipment whose tooltip names its slot and type in
-- these colors.
local function Equipment(world, item, slotColor, typeColor, class)
    world.itemClasses[item] = class or Enum.ItemClass.Armor
    world.itemTooltipLines[item] = {
        { type = Enum.TooltipDataLineType.ItemName, leftText = item },
        {
            type = Enum.TooltipDataLineType.EquipSlot,
            leftText = "Feet",
            rightText = "Mail",
            leftColor = Color(slotColor),
            rightColor = Color(typeColor),
        },
        { type = Enum.TooltipDataLineType.None, leftText = "34 Armor", leftColor = Color(WHITE) },
    }
end

-- Whether our tint shows on the button: a texture of the button itself.
local function IsTinted(world, button)
    for _, texture in ipairs(world.textures) do
        if texture.owner == button and texture.shown and texture.color and texture.color[1] == 0.9 then
            return true
        end
    end
    return false
end

-- The tinted slots of `buttons`: "1 4".
local function Tinted(world, buttons)
    local slots = {}
    for slot, button in ipairs(buttons or world.buttons) do
        if IsTinted(world, button) then
            table.insert(slots, slot)
        end
    end
    return table.concat(slots, " ")
end

test("on by default: tints the equipment whose type is red in its tooltip", function(world)
    Equipment(world, "G1", WHITE, RED)
    Equipment(world, "G2", WHITE, WHITE)
    world:BagsChanged(0)
    equal(Tinted(world), "1", "the mail boots alone")
end)

test("tints an item whose slot is red too", function(world)
    Equipment(world, "G2", RED, WHITE, Enum.ItemClass.Weapon)
    world:BagsChanged(0)
    equal(Tinted(world), "2", "an off-hand weapon without dual wield")
end)

test("leaves alone what isn't equipment, and requirements unmet", function(world)
    -- A recipe of another profession: red lines, but nothing to equip.
    world.itemTooltipLines.G1 = {
        { type = Enum.TooltipDataLineType.ItemName, leftText = "G1" },
        {
            type = Enum.TooltipDataLineType.UsageRequirement,
            leftText = "Requires Tailoring (75)",
            leftColor = Color(RED),
        },
    }
    -- Boots of the right type, above the character's level.
    Equipment(world, "G2", WHITE, WHITE)
    table.insert(world.itemTooltipLines.G2, {
        type = Enum.TooltipDataLineType.UsageRequirement,
        leftText = "Requires Level 40",
        leftColor = Color(RED),
    })
    world:BagsChanged(0)
    equal(Tinted(world), "", "nothing tinted")
end)

test("follows the items as the bags change", function(world)
    Equipment(world, "G1", WHITE, RED)
    world:BagsChanged(0)
    world.bags[0][3], world.bags[0][1] = "G1", nil
    world:BagsChanged(0)
    equal(Tinted(world), "3", "moved")

    world.bags[0][3] = nil
    world:BagsChanged(0)
    equal(Tinted(world), "", "gone")
end)

test("tints the bank's items", function(world)
    Equipment(world, "B2", WHITE, RED)
    world:OpenBank()
    equal(Tinted(world, world.bankButtons), "3", "bank")
    equal(Tinted(world), "", "bags")
end)

test("learning to use a type untints its items", function(world)
    Equipment(world, "G1", WHITE, RED)
    Equipment(world, "G2", WHITE, RED)
    world:BagsChanged(0)
    equal(Tinted(world), "1 2", "both unusable")

    Equipment(world, "G1", WHITE, WHITE)
    world:Fire("SPELLS_CHANGED")
    equal(Tinted(world), "1 2", "read again next frame only")
    world:NextFrame()
    equal(Tinted(world), "2", "mail learned")

    Equipment(world, "G2", WHITE, WHITE)
    world:Fire("SKILL_LINES_CHANGED")
    world:NextFrame()
    equal(Tinted(world), "", "a weapon skill learned")
end)

test("an item whose data hasn't loaded is tinted once it has", function(world)
    Equipment(world, "G1", WHITE, RED)
    world.unloadedItems.G1 = true
    world:BagsChanged(0)
    equal(Tinted(world), "", "not loaded")

    world:LoadItem("G1")
    world:NextFrame()
    equal(Tinted(world), "1", "loaded")
end)

test("turning it off removes the tint", function(world)
    Equipment(world, "G1", WHITE, RED)
    world:BagsChanged(0)
    world:Setting("inventory.unusable.enabled"):SetValue(false)
    equal(Tinted(world), "", "off")

    world:Fire("SPELLS_CHANGED")
    world:NextFrame()
    equal(Tinted(world), "", "stays off")

    world:Setting("inventory.unusable.enabled"):SetValue(true)
    equal(Tinted(world), "1", "on again")
end)
