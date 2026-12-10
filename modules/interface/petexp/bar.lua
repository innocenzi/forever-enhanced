-- The pet's experience bar, under the pet frame's mana bar (Blizzard_UnitFrame's
-- PetFrame.xml, forever branch: PetFrameManaBar, the pet's buffs a few pixels under it).
--
-- Our own status bar, parented to PetFrame so it shows, hides and moves with it (edit mode
-- included), as wide as the mana bar, drawn with the experience bar's own art
-- (Blizzard_StatusTrackingBar's PetExpBar.lua and StatusTrackingBarTemplate.xml). Nothing
-- is set on Blizzard's frames: PetFrame is a protected unit button. The bar takes no mouse:
-- it lies inside PetFrame's hit rect, and would take the clicks targeting the pet. Its
-- numbers are a line of the pet frame's tooltip instead, in the experience bar's own words
-- (XP_STATUS_BAR_TEXT), added after its OnEnter.
--
-- GetPetExperience gives the experience and what the next level needs, 0 and 0 without a
-- pet or for one that gains none (Blizzard's PaperDollFrame.lua hides the pet's bar then):
-- the bar shows only while the second is above 0. Unmeasured: whether the values are secret
-- in combat. The bar takes them as they are (status bars accept secret values), and keeps
-- whether it shows until they can be read.

local _, ns = ...

local PetExp = ns:GetFeature("interface", "petexp")

local Bar = {}
PetExp.Bar = Bar

local FILL_ATLAS = "UI-HUD-ExperienceBar-Fill-Experience"
local BACKGROUND_ATLAS = "UI-HUD-ExperienceBar-Background"
local HEIGHT = 4
-- The gap under the mana bar.
local GAP = 1

local bar
local hooked = false

-- The pet's experience and what its next level needs; nil while secret.
local function Experience()
    local current, nextXP = GetPetExperience()
    if ns:IsAnySecret(current, nextXP) then
        return nil
    end
    return current, nextXP
end

local function Update()
    local current, nextXP = GetPetExperience()
    bar:SetMinMaxValues(0, nextXP)
    bar:SetValue(current)
    if not ns:IsAnySecret(nextXP) then
        bar:SetShown(nextXP > 0)
    end
end

local function Create()
    bar = CreateFrame("StatusBar", nil, PetFrame)
    bar:SetFrameLevel(PetFrameManaBar:GetFrameLevel())
    bar:SetPoint("TOPLEFT", PetFrameManaBar, "BOTTOMLEFT", 0, -GAP)
    bar:SetPoint("TOPRIGHT", PetFrameManaBar, "BOTTOMRIGHT", 0, -GAP)
    bar:SetHeight(HEIGHT)
    bar:SetStatusBarTexture(FILL_ATLAS)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAtlas(BACKGROUND_ATLAS)
    background:SetAllPoints()
    bar:EnableMouse(false)
    bar:Hide()
end

-- The pet frame's tooltip: the experience line, for a pet that gains some.
local function AddTooltipLine()
    if not PetExp:IsActive() then
        return
    end
    local current, nextXP = Experience()
    if current and nextXP > 0 then
        GameTooltip:AddLine(XP_STATUS_BAR_TEXT:format(current, nextXP))
        GameTooltip:Show()
    end
end

local listener = ns:CreateEventListener({
    UNIT_PET = function(_, unit)
        if unit == "player" then
            Update()
        end
    end,
    UNIT_PET_EXPERIENCE = Update,
    UNIT_LEVEL = function(_, unit)
        if unit == "pet" then
            Update()
        end
    end,
    PLAYER_ENTERING_WORLD = Update,
})

function Bar:Enable()
    if not bar then
        Create()
    end
    if not hooked then
        hooked = true
        PetFrame:HookScript("OnEnter", function()
            securecallfunction(AddTooltipLine)
        end)
    end
    listener:Start()
    Update()
end

function Bar:Disable()
    listener:Stop()
    if bar then
        bar:Hide()
    end
end

-- The bar, for tests.
function Bar:GetFrame()
    return bar
end
