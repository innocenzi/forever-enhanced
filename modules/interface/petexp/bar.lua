-- The pet's experience bar, hanging under the pet frame (Blizzard_UnitFrame's PetFrame.xml,
-- forever branch), and its numbers in the pet frame's tooltip.
--
-- The frame's art leaves it no room (its atlas, ui-hud-unitframe-targetoftarget-portraiton-c60,
-- 120 by 49, read from the game files, build 71346): the mana (focus) bar, 4 px tall, sits on
-- a 4 px gold border, the frame's bottom edge, and only the portrait's ring goes lower. So the
-- bar hangs right under that border, as wide as the mana bar, a dark edge around the
-- experience bar's own art (Blizzard_StatusTrackingBar's PetExpBar.lua and
-- StatusTrackingBarTemplate.xml). The pet's buffs (PetFrame.AuraFrameContainer, a plain
-- frame, anchored 42 px under the frame's top) would lie under it: while the bar shows,
-- they move down by its height, and back when it hides or the feature turns off. Their
-- anchor is the only thing set on Blizzard's frames, out of combat only (moved once combat
-- ends): PetFrame is a protected unit button.
--
-- Our frames are parented to PetFrame, so they show, hide and move with it (edit mode
-- included), and take no mouse: they lie inside PetFrame's hit rect, and would take the
-- clicks targeting the pet. The numbers are a line of the pet frame's tooltip instead, in
-- the experience bar's own words (XP_STATUS_BAR_TEXT), from a unit tooltip post-call when
-- the tooltip's owner is PetFrame. Not from a hook on its OnEnter: the client builds the
-- pet's unit tooltip again as its data refreshes, a few ms after it shows, and a line added
-- once is gone (measured, build 71346); each build runs the post-calls.
--
-- GetPetExperience gives the experience and what the next level needs, 0 and 0 without a
-- pet or for one that gains none (Blizzard's PaperDollFrame.lua hides the pet's bar then):
-- the bar shows only while the second is above 0. Measured (build 71346): both readable in
-- combat, and UNIT_PET_EXPERIENCE fires on a kill, in combat.

local _, ns = ...

local PetExp = ns:GetFeature("interface", "petexp")

local Bar = {}
PetExp.Bar = Bar

local FILL_ATLAS = "UI-HUD-ExperienceBar-Fill-Experience"
local BACKGROUND_ATLAS = "UI-HUD-ExperienceBar-Background"
-- The frame's bottom border, under the mana bar.
local BORDER = 4
-- The bar's height, its dark edge included (1 px around).
local HEIGHT = 6
-- How far the pet's buffs move down: to 1 px under the bar.
local BUFFS_SHIFT = 5

local holder, bar
local hooked = false
-- The buffs' anchor before we moved them, while moved.
local buffsAnchor

local SyncBuffs

local afterCombat = ns:CreateEventListener({
    PLAYER_REGEN_ENABLED = function(listener)
        listener:Stop()
        SyncBuffs()
    end,
})

-- The pet's buffs lower while the bar shows, where Blizzard put them otherwise.
function SyncBuffs()
    local lower = PetExp:IsActive() and holder ~= nil and holder:IsShown()
    if lower == (buffsAnchor ~= nil) then
        return
    end
    if InCombatLockdown() then
        afterCombat:Start()
        return
    end
    local buffs = PetFrame.AuraFrameContainer
    if lower then
        buffsAnchor = { buffs:GetPoint(1) }
        local point, relativeTo, relativePoint, x, y = unpack(buffsAnchor)
        buffs:ClearAllPoints()
        buffs:SetPoint(point, relativeTo, relativePoint, x, y - BUFFS_SHIFT)
    else
        buffs:ClearAllPoints()
        buffs:SetPoint(unpack(buffsAnchor))
        buffsAnchor = nil
    end
end

local function Update()
    local current, nextXP = GetPetExperience()
    bar:SetMinMaxValues(0, nextXP)
    bar:SetValue(current)
    holder:SetShown(nextXP > 0)
    SyncBuffs()
end

local function Create()
    holder = CreateFrame("Frame", nil, PetFrame)
    holder:SetFrameLevel(PetFrameManaBar:GetFrameLevel())
    holder:SetPoint("TOPLEFT", PetFrameManaBar, "BOTTOMLEFT", 0, -BORDER)
    holder:SetPoint("TOPRIGHT", PetFrameManaBar, "BOTTOMRIGHT", 0, -BORDER)
    holder:SetHeight(HEIGHT)
    holder:EnableMouse(false)
    local edge = holder:CreateTexture(nil, "BACKGROUND")
    edge:SetColorTexture(0, 0, 0, 0.85)
    edge:SetAllPoints()

    bar = CreateFrame("StatusBar", nil, holder)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(FILL_ATLAS)
    bar:EnableMouse(false)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAtlas(BACKGROUND_ATLAS)
    background:SetAllPoints()
    holder:Hide()
end

-- The pet frame's tooltip, each time the client builds it: the experience line, for a pet
-- that gains some.
local function AddTooltipLine(tooltip)
    if not PetExp:IsActive() or tooltip ~= GameTooltip or tooltip:GetOwner() ~= PetFrame then
        return
    end
    local current, nextXP = GetPetExperience()
    if nextXP > 0 then
        tooltip:AddLine(XP_STATUS_BAR_TEXT:format(current, nextXP))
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
    if not holder then
        Create()
    end
    if not hooked then
        hooked = true
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, AddTooltipLine)
    end
    listener:Start()
    Update()
end

-- Called once the feature is off (IsActive false): the buffs go back.
function Bar:Disable()
    listener:Stop()
    if holder then
        holder:Hide()
    end
    SyncBuffs()
end

-- The experience bar, for tests.
function Bar:GetFrame()
    return bar
end
