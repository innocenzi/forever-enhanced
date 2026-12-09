-- The crest on each enemy player's nameplate: the faction icon Forever's own
-- target frame shows for a player flagged for PvP (Camelot's
-- UnitFramePvPIndicatorStyle on the forever branch).
--
-- Where: left of the health bar, where Blizzard's plate shows a raid mark
-- (RaidTargetFrame, 22 wide, right against the bar), and left of the raid
-- mark while the unit has one (the classification's slot, an elite's dragon
-- or a battleground flag carrier's flag, hidden then), from
-- Blizzard_NamePlates.xml and NamePlateUnitFrameMixin:UpdateAnchors on the
-- forever branch. The crest is centered on the health bar (not on its border
-- art, which reaches farther below the bar than above), raised by half the
-- art's empty rows above it (measured on screenshots: centered as a whole, it
-- sat about 3 px low). Anchored only: plate regions can't be measured in
-- combat.
--
-- Unit frames are pooled apart from plates: a plate's unit frame is released
-- as its unit is removed, before we hear of it, then shows another unit on
-- another plate. So a crest is a child of a unit frame, kept with it, and the
-- unit frames shown are tracked by nameplate token, from the plates' events
-- (like combat.dots' overlays).
--
-- What a unit is (a player, its faction) is checked for secret values
-- (unmeasured on plates, battlegrounds may hide them): a unit we can't tell
-- about gets no crest. Updated as plates come and go, on UNIT_FACTION and on
-- RAID_TARGET_UPDATE.

local _, ns = ...

local Players = ns:GetFeature("combat", "players")

local Crests = {}
Players.Crests = Crests

-- The icons' art is 24 by 27 (UiTextureAtlasMember, build 71346), the crest
-- under about 3 empty rows (measured on screenshots), drawn at the target
-- frame's scale (0.8, Camelot's PvpBackgroundIconTemplate).
local SCALE = 0.8
local WIDTH, HEIGHT, EMPTY_TOP = 24 * SCALE, 27 * SCALE, 3 * SCALE
-- Between the icon and the health bar: its border art and the target's
-- highlight spill past it, and the icon touched them right against it.
local GAP = 6
-- The raid mark's width (Blizzard_NamePlates.xml), right against the bar.
local RAID_MARK = 22

local ATLASES = {
    Alliance = "UI-HUD-UnitFrame-SmallCircle-Alliance",
    Horde = "UI-HUD-UnitFrame-SmallCircle-Horde",
}

-- Crests, by the unit frame they're on: { frame, icon }.
local crests = setmetatable({}, { __mode = "k" })
-- Nameplate token -> its unit frame.
local unitFrames = {}

-- The crest's atlas for the unit, if it's a player of the other faction.
local function GetAtlas(unit)
    local isPlayer = UnitIsPlayer(unit)
    local faction = UnitFactionGroup(unit)
    if ns:IsAnySecret(isPlayer, faction) or not isPlayer or faction == UnitFactionGroup("player") then
        return nil
    end
    return faction and ATLASES[faction]
end

local function IsMarked(unit, unitFrame)
    local index = GetRaidTargetIndex(unit)
    if ns:IsAnySecret(index) then
        return unitFrame.RaidTargetFrame:IsShown()
    end
    return index ~= nil
end

local function GetCrest(unitFrame)
    local crest = crests[unitFrame]
    if not crest then
        local frame = CreateFrame("Frame", nil, unitFrame)
        frame:SetSize(WIDTH, HEIGHT)
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        crest = { frame = frame, icon = icon }
        crests[unitFrame] = crest
    end
    return crest
end

local function HideCrest(unitFrame)
    local crest = crests[unitFrame]
    if crest then
        crest.frame:Hide()
    end
end

local function Update(unit)
    local unitFrame = unitFrames[unit]
    if not unitFrame then
        return
    end
    local atlas = GetAtlas(unit)
    if not atlas then
        HideCrest(unitFrame)
        return
    end
    local crest = GetCrest(unitFrame)
    crest.icon:SetAtlas(atlas)
    local x = -(WIDTH / 2 + GAP + (IsMarked(unit, unitFrame) and RAID_MARK or 0))
    crest.frame:ClearAllPoints()
    crest.frame:SetPoint("CENTER", unitFrame.HealthBarsContainer.healthBar, "LEFT", x, EMPTY_TOP / 2)
    crest.frame:Show()
end

local function UpdateAll()
    for unit in pairs(unitFrames) do
        Update(unit)
    end
end

local function Track(unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    unitFrames[unit] = plate and plate.UnitFrame
end

local listener = ns:CreateEventListener({
    NAME_PLATE_UNIT_ADDED = function(_, unit)
        Track(unit)
        Update(unit)
    end,
    -- The plate's unit frame is already released.
    NAME_PLATE_UNIT_REMOVED = function(_, unit)
        local unitFrame = unitFrames[unit]
        unitFrames[unit] = nil
        if unitFrame then
            HideCrest(unitFrame)
        end
    end,
    UNIT_FACTION = function()
        UpdateAll()
    end,
    RAID_TARGET_UPDATE = function()
        UpdateAll()
    end,
})

function Crests:Enable()
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate:GetUnit()
        if unit then
            Track(unit)
        end
    end
    listener:Start()
    UpdateAll()
end

function Crests:Disable()
    listener:Stop()
    unitFrames = {}
    for _, crest in pairs(crests) do
        crest.frame:Hide()
    end
end
