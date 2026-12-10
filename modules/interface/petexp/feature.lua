-- Pet experience bar: the pet's experience, always in view, on a thin bar under the pet
-- frame's mana bar, and its numbers in the pet frame's tooltip. Only for a pet that gains
-- experience (a hunter's): GetPetExperience says none for another.
--
-- Not stacked with the experience and reputation bars: Blizzard stacks the bottom action
-- bars right on top of them (Blizzard_EditMode's GetBottomActionBars, forever branch), and
-- our code can't push those up without tainting them.
--
-- Files of this slice:
--   feature.lua  registration and lifecycle (this file)
--   locales.lua  strings
--   bar.lua      the bar under the pet frame's mana bar, and the tooltip line

local _, ns = ...

local PetExp = ns:RegisterFeature("interface", "petexp", {
    page = "interface",
    order = 4,
})

function PetExp:OnEnable()
    self.Bar:Enable()
end

function PetExp:OnDisable()
    self.Bar:Disable()
end
