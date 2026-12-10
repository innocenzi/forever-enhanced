-- The pet's experience bar, hanging under the pet frame (Blizzard_UnitFrame's PetFrame.xml,
-- forever branch), and its numbers in the pet frame's tooltip.
--
-- The frame's art leaves it no room (its atlas, ui-hud-unitframe-targetoftarget-portraiton-c60,
-- 120 by 49, read from the game files, build 71346): the mana (focus) bar, 4 px tall, sits on
-- a 4 px gold border, the frame's bottom edge, and only the portrait's ring goes lower. So the
-- bar hangs right under that border, as wide as the mana bar, drawn like Forever's own
-- experience bar: its background, fill and frame (Blizzard_StatusTrackingBar's PetExpBar.lua and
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

-- Forever's experience bar art (read from the game files, build 71346): a dark rounded
-- background, the purple fill, and a bevelled frame over both, all 1020 by 13, the -c60
-- atlases. Those can't be named (measured: C_Texture.GetAtlasInfo knows no -c60 name, and a
-- status bar given one drew nothing): Blizzard's code names the plain atlases, which the
-- client draws with Forever's art (GetAtlasInfo: 1020 by 13, from file 8143695), and so do
-- we; the fill follows the value (measured, build 71346).
local FILL_ATLAS = "UI-HUD-ExperienceBar-Fill-Experience"
local BACKGROUND_ATLAS = "UI-HUD-ExperienceBar-Background"
-- The frame's -c60 art in its file (8141489, 1024 by 256): x 1 to 1021, y 181 to 194 (drawn
-- in game). In three pieces, its rounded ends (CAP px of the art) kept, its middle stretched.
local FRAME_FILE = 8141489
local FRAME_LEFT, FRAME_RIGHT, FRAME_TOP, FRAME_BOTTOM = 1, 1021, 181, 194
local FILE_WIDTH, FILE_HEIGHT = 1024, 256
local ART_HEIGHT = 13
local CAP = 6
-- The frame's bottom border, under the mana bar.
local BORDER = 4
-- The bar's height: the art scaled down from 13 px.
local HEIGHT = 9
-- How far the pet's buffs move down: to 1 px under the bar.
local BUFFS_SHIFT = HEIGHT - 1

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

-- A piece of the frame's art, x from `left` to `right` in the atlas's file.
local function FramePiece(parent, left, right)
    local piece = parent:CreateTexture(nil, "OVERLAY")
    piece:SetTexture(FRAME_FILE)
    piece:SetTexCoord(left / FILE_WIDTH, right / FILE_WIDTH, FRAME_TOP / FILE_HEIGHT, FRAME_BOTTOM / FILE_HEIGHT)
    return piece
end

local function Create()
    holder = CreateFrame("Frame", nil, PetFrame)
    holder:SetFrameLevel(PetFrameManaBar:GetFrameLevel())
    holder:SetPoint("TOPLEFT", PetFrameManaBar, "BOTTOMLEFT", 0, -BORDER)
    holder:SetPoint("TOPRIGHT", PetFrameManaBar, "BOTTOMRIGHT", 0, -BORDER)
    holder:SetHeight(HEIGHT)
    holder:EnableMouse(false)

    bar = CreateFrame("StatusBar", nil, holder)
    bar:SetAllPoints()
    bar:SetStatusBarTexture(FILL_ATLAS)
    bar:EnableMouse(false)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAtlas(BACKGROUND_ATLAS)
    background:SetAllPoints()

    -- The frame over the fill.
    local frame = CreateFrame("Frame", nil, holder)
    frame:SetFrameLevel(bar:GetFrameLevel() + 1)
    frame:SetAllPoints()
    local capWidth = CAP * HEIGHT / ART_HEIGHT
    local left = FramePiece(frame, FRAME_LEFT, FRAME_LEFT + CAP)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(capWidth)
    local right = FramePiece(frame, FRAME_RIGHT - CAP, FRAME_RIGHT)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT")
    right:SetWidth(capWidth)
    local middle = FramePiece(frame, FRAME_LEFT + CAP, FRAME_RIGHT - CAP)
    middle:SetPoint("TOPLEFT", left, "TOPRIGHT")
    middle:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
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
