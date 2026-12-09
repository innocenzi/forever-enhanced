-- The red target highlight: while no auto attack reaches the target, its
-- nameplate's highlight (the border around its health bar, and the one around
-- its level badge) turns red, the way Blizzard tints the focus target's
-- orange (FOCUS_TARGET_BORDER_COLOR over the same yellow art). Blizzard's own
-- textures are left alone: ours, with the same atlases, are laid over them
-- and tinted. Range changes without an event, so while the player has a
-- target it is checked on a short ticker.
-- The overlay is parented to the plate and anchored to its unit frame, which
-- Blizzard pools apart from plates: it is given back to UIParent as the
-- plate's unit is removed, before the unit frame can move on to another plate.
-- Anchors only: plate regions can't be measured in combat.

local _, ns = ...

local Range = ns:GetFeature("combat", "range")

local Highlight = {}
Range.Highlight = Highlight

local TICK_SECONDS = 0.1

local frame, barBorder, badgeBorder, ticker
-- The plate the overlay is on.
local plate

local function Build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:Hide()
    local color = RED_FONT_COLOR
    barBorder = frame:CreateTexture(nil, "OVERLAY")
    barBorder:SetVertexColor(color.r, color.g, color.b)
    badgeBorder = frame:CreateTexture(nil, "OVERLAY")
    badgeBorder:SetVertexColor(color.r, color.g, color.b)
end

local function Detach()
    if not plate then
        return
    end
    frame:Hide()
    for _, texture in ipairs({ barBorder, badgeBorder }) do
        texture:ClearAllPoints()
    end
    frame:SetParent(UIParent)
    plate = nil
end

-- Our copy of one of Blizzard's highlight textures, over it; hidden while theirs is.
local function Cover(texture, original)
    local shown = original ~= nil and original:IsVisible()
    texture:SetShown(shown)
    if shown then
        texture:SetAtlas(original:GetAtlas(), false)
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", original, "TOPLEFT")
        texture:SetPoint("BOTTOMRIGHT", original, "BOTTOMRIGHT")
    end
end

local function Attach(targetPlate)
    local unitFrame = targetPlate.UnitFrame
    local healthBar = unitFrame.HealthBarsContainer.healthBar
    local badge = unitFrame.PlayerLevelDiffFrame
    if targetPlate ~= plate then
        plate = targetPlate
        frame:SetParent(plate)
        frame:SetAllPoints(unitFrame)
        -- Over the health bar and the level badge (which has a level of its own).
        frame:SetFrameLevel(math.max(healthBar:GetFrameLevel(), badge and badge:GetFrameLevel() or 0) + 1)
    end
    Cover(barBorder, healthBar.selectedBorder)
    Cover(badgeBorder, badge and badge.selectedBorder)
end

local function Update()
    local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    local shown = targetPlate ~= nil
        and targetPlate.UnitFrame ~= nil
        and UnitCanAttack("player", "target")
        and not UnitIsDead("target")
        and not Range.Reach:Get("target")
    if not shown then
        Detach()
        return
    end
    Attach(targetPlate)
    frame:Show()
end

local function StopTicker()
    if ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local function OnTargetChanged()
    if UnitExists("target") then
        ticker = ticker or C_Timer.NewTicker(TICK_SECONDS, Update)
    else
        StopTicker()
    end
    Update()
end

local listener = ns:CreateEventListener({
    PLAYER_TARGET_CHANGED = OnTargetChanged,
    NAME_PLATE_UNIT_ADDED = function()
        Update()
    end,
    -- The plate is about to be recycled, and its unit frame given back.
    NAME_PLATE_UNIT_REMOVED = function(_, unit)
        if plate and C_NamePlate.GetNamePlateForUnit(unit) == plate then
            Detach()
        end
    end,
})

function Highlight:Enable()
    if not frame then
        Build()
    end
    listener:Start()
    OnTargetChanged()
end

function Highlight:Disable()
    listener:Stop()
    StopTicker()
    if frame then
        Detach()
    end
end
