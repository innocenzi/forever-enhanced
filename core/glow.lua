-- Pulsing glows over Blizzard's buttons (bag items, the merchant's Repair
-- All): Blizzard's bag glow atlases, pulsing like its new item glow, on a
-- frame of ours laid over the button (never fields on Blizzard's frames:
-- callers keep their glows in weak-keyed tables).

local _, ns = ...

local PULSE_SECONDS = 0.5
local PULSE_LOW_ALPHA = 0.2

local GlowMixin = {}
GlowMixin.__index = GlowMixin

-- Shows the glow, pulsing, or hides it.
function GlowMixin:SetShown(shown)
    self.frame:SetShown(shown)
    if shown and not self.pulse:IsPlaying() then
        self.pulse:Play()
    end
end

-- A glow of `atlas` over `button`, hidden: { frame, texture, pulse }, with
-- SetShown. `levels`: how far above the button it sits (default 1).
function ns:CreatePulsingGlow(button, atlas, levels)
    local frame = CreateFrame("Frame", nil, button)
    frame:SetAllPoints()
    frame:SetFrameLevel(button:GetFrameLevel() + (levels or 1))
    frame:Hide()
    local texture = frame:CreateTexture(nil, "OVERLAY", nil, 2)
    texture:SetAtlas(atlas, TextureKitConstants.UseAtlasSize)
    texture:SetBlendMode("ADD")
    texture:SetPoint("CENTER")
    local pulse = frame:CreateAnimationGroup()
    pulse:SetLooping("REPEAT")
    for order, alphas in ipairs({ { 1, PULSE_LOW_ALPHA }, { PULSE_LOW_ALPHA, 1 } }) do
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetTarget(texture)
        fade:SetFromAlpha(alphas[1])
        fade:SetToAlpha(alphas[2])
        fade:SetDuration(PULSE_SECONDS)
        fade:SetOrder(order)
    end
    return setmetatable({ frame = frame, texture = texture, pulse = pulse }, GlowMixin)
end
