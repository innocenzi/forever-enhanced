-- The red target highlight: while no auto attack reaches the target, its
-- nameplate's highlight (the border around its health bar, and the one around
-- its level badge) turns red. Blizzard's own borders are tinted, the way
-- Blizzard tints the same yellow art orange for the focus target: a copy of
-- ours one frame level up hid the name (measured), and none can draw between
-- the two, since the name shares the border's frame level, draw layer and
-- sublevel (OVERLAY 0) and wins their tie.
-- Each border gets the color it had back as soon as the target is in range
-- again, is no longer the target, or its plate goes away (unit frames are
-- pooled apart from plates: a border would stay red on the next unit it
-- shows). Blizzard sets the health bar border's color again whenever the
-- target or focus changes, and the ticker tints it again.
-- Range changes without an event, so while the player has a target it is
-- checked on a short ticker. Tinting a plate's textures in combat: unmeasured.

local _, ns = ...

local Range = ns:GetFeature("combat", "range")

local Highlight = {}
Range.Highlight = Highlight

local TICK_SECONDS = 0.1

local ticker
-- The borders tinted, with the color each had before: { r, g, b, a }.
local tinted = {}

local function Restore()
    for texture, color in pairs(tinted) do
        texture:SetVertexColor(unpack(color))
    end
    wipe(tinted)
end

local function Tint(texture)
    if not texture then
        return
    end
    if not tinted[texture] then
        tinted[texture] = { texture:GetVertexColor() }
    end
    local color = RED_FONT_COLOR
    texture:SetVertexColor(color.r, color.g, color.b)
end

-- The target's highlight textures, on its plate.
local function Borders(plate)
    local unitFrame = plate.UnitFrame
    local badge = unitFrame.PlayerLevelDiffFrame
    return unitFrame.HealthBarsContainer.healthBar.selectedBorder, badge and badge.selectedBorder
end

local function Update()
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local outOfRange = plate ~= nil
        and plate.UnitFrame ~= nil
        and UnitCanAttack("player", "target")
        and not UnitIsDead("target")
        and not Range.Reach:Get("target")
    if not outOfRange then
        Restore()
        return
    end
    local bar, badge = Borders(plate)
    -- Borders of another plate (the target's previous one) get their color back.
    for texture in pairs(tinted) do
        if texture ~= bar and texture ~= badge then
            texture:SetVertexColor(unpack(tinted[texture]))
            tinted[texture] = nil
        end
    end
    Tint(bar)
    Tint(badge)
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
    -- The plate's unit frame has been given back: its borders get their color back.
    NAME_PLATE_UNIT_REMOVED = function()
        Restore()
        Update()
    end,
})

function Highlight:Enable()
    listener:Start()
    OnTargetChanged()
end

function Highlight:Disable()
    listener:Stop()
    StopTicker()
    Restore()
end
