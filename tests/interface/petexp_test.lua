-- Pet experience bar: the bar under the pet frame's mana bar, following the pet's experience,
-- only for a pet that gains some, and the experience line of the pet frame's tooltip.

local PET = "Creature-0-0-0-0-3122-0000000001"

local function Bar(world)
    return world.ns:GetFeature("interface", "petexp").Bar:GetFrame()
end

local function Shown(world)
    local bar = Bar(world)
    return bar ~= nil and bar:IsVisible()
end

local function XPLine(current, nextXP)
    return XP_STATUS_BAR_TEXT:format(current, nextXP)
end

local function HasLine(lines, text)
    for _, line in ipairs(lines or {}) do
        if line == text then
            return true
        end
    end
    return false
end

test("a pet gaining experience shows it on a bar under the pet frame's mana bar", function(world)
    world:SetPetExperience(120, 400)
    world:SetPet(PET)
    expect(Shown(world), "shown with the pet")
    local bar = Bar(world)
    equal(bar:GetParent(), PetFrame, "on the pet frame")
    equal(
        world:Anchor(bar),
        "TOPLEFT PetFrameManaBar BOTTOMLEFT 0 -1; TOPRIGHT PetFrameManaBar BOTTOMRIGHT 0 -1",
        "under the mana bar"
    )
    equal(select(2, bar:GetMinMaxValues()), 400, "what the next level needs")
    equal(bar:GetValue(), 120, "its experience")
end)

test("the bar follows the pet's experience", function(world)
    world:SetPetExperience(120, 400)
    world:SetPet(PET)
    world:SetPetExperience(380, 400)
    equal(Bar(world):GetValue(), 380, "gained")
    world:SetPetExperience(10, 550)
    equal(Bar(world):GetValue(), 10, "the next level's")
    equal(select(2, Bar(world):GetMinMaxValues()), 550, "the next level's need")
end)

test("no bar without a pet, or for one that gains no experience", function(world)
    expect(not Shown(world), "no pet")
    world:SetPet(PET)
    expect(not Shown(world), "a pet gaining none")
    world:SetPetExperience(50, 400)
    expect(Shown(world), "once it gains some")
    world:SetPet(nil)
    expect(not Shown(world), "dismissed")
end)

test("the pet frame's tooltip shows the pet's experience", function(world)
    world:SetPetExperience(120, 400)
    world:SetPet(PET)
    expect(HasLine(world:HoverPetFrame(), XPLine(120, 400)), "the experience line")
end)

test("turning the feature off hides the bar and the tooltip line", function(world)
    world:SetPetExperience(120, 400)
    world:SetPet(PET)
    world:Setting("interface.petexp.enabled"):SetValue(false)
    expect(not Shown(world), "hidden")
    world:SetPetExperience(200, 400)
    equal(Bar(world):GetValue(), 120, "no longer updated")
    expect(not HasLine(world:HoverPetFrame(), XPLine(200, 400)), "no tooltip line")
    world:Setting("interface.petexp.enabled"):SetValue(true)
    expect(Shown(world), "shown again")
    equal(Bar(world):GetValue(), 200, "up to date")
end)
