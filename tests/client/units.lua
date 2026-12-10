-- The fake client's units: the target, the pet frame, targeting by name, other players, raid
-- marks, combo points, health, auras, nameplates, soft interact, layers.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The player can target a unit (world.target, a GUID), or one of the
-- creatures around (world:AddUnit) by name (macros, secure.lua), that may have a
-- nameplate (world.namePlates). Like Forever, combo points are held per unit
-- (world.comboPoints, by GUID): a unit keeps its points when the player
-- targets another or builds points on another. Units have health
-- (world.health, by GUID), shown on the target frame and their nameplates.
-- The soft interact target (what the Interact Key would act on) is
-- world.softInteract, picked from world.nearbyObject while the soft target
-- CVars allow it.

local world, client = ...
local StatusBar = client.StatusBar
local AddonCodeAboveBoundary = client.AddonCodeAboveBoundary

-- Target, combo points and nameplates ---------------------------------------------------

local COMBO_POINT_CLASSES = { ROGUE = true, DRUID = true }

function UnitPowerMax(unit, powerType)
    assert(unit == "player" and powerType == Enum.PowerType.ComboPoints, "only combo points are modelled")
    return COMBO_POINT_CLASSES[world.player.class] and 5 or 0
end

local function NamePlateToken(guid)
    for token, namePlate in pairs(world.namePlates) do
        if namePlate.guid == guid then
            return token
        end
    end
end

-- The shown nameplate of a nameplate token ("nameplate1"), of the target (nil
-- while it has none), or of the soft interact object: nil while it has none,
-- or when world.softInteractPlateByUnit is false (then only its nameplate
-- token finds it).
local function NamePlateOf(unit)
    if unit == "target" then
        local token = world.target and NamePlateToken(world.target)
        return token and world.namePlates[token]
    elseif unit == "softinteract" then
        local object = world.softInteract
        local token = object and world.softInteractPlateByUnit ~= false and NamePlateToken(object.guid)
        return token and world.namePlates[token]
    end
    return assert(unit:match("^nameplate%d+$") and world.namePlates[unit], "unknown unit " .. unit)
end

function GetComboPoints(unit, target)
    assert(unit == "player", "only the player's points are modelled")
    if target == "target" then
        return world.comboPoints[world.target] or 0
    end
    return world.comboPoints[NamePlateOf(target).guid] or 0
end

-- Status bars keep their value within their range, like the client's. They
-- take secret values (addon code included); once given one, the bar's values
-- read back secret (its BarValue aspect).
function StatusBar:SetMinMaxValues(min, max)
    self.secret = self.secret or issecretvalue(min) or issecretvalue(max)
    self.minValue, self.maxValue = world:Reveal(min), world:Reveal(max)
    if self.value then
        self.value = math.max(self.minValue, math.min(self.maxValue, self.value))
    end
end

local function BarValue(bar, value)
    return bar.secret and world:Secret(value) or value
end

function StatusBar:GetMinMaxValues()
    return BarValue(self, self.minValue or 0), BarValue(self, self.maxValue or 1)
end

function StatusBar:SetValue(value)
    self.secret = self.secret or issecretvalue(value)
    self.value = math.max(self.minValue or 0, math.min(self.maxValue or 1, world:Reveal(value)))
end

function StatusBar:GetValue()
    return BarValue(self, self.value or 0)
end

function StatusBar:GetStatusBarTexture()
    self.statusBarTexture = self.statusBarTexture or self:CreateTexture()
    return self.statusBarTexture
end

-- A file or an atlas (a name without path separators, like Blizzard's mana
-- bars give it).
function StatusBar:SetStatusBarTexture(texture)
    if type(texture) == "string" and not texture:find("[\\/]") then
        self:GetStatusBarTexture():SetAtlas(texture)
    else
        self:GetStatusBarTexture():SetTexture(texture)
    end
end

function StatusBar:SetStatusBarColor(r, g, b, a)
    self.statusBarColor = { r, g, b, a }
end

function StatusBar:GetStatusBarColor()
    return unpack(self.statusBarColor or { 1, 1, 1, 1 })
end

function StatusBar:SetReverseFill(reverse)
    self.reverseFill = reverse
end

-- The target frame: the parts around its health bar.
TargetFrame = CreateFrame("Frame", "TargetFrame", UIParent)
do
    local content = CreateFrame("Frame", nil, TargetFrame)
    local main = CreateFrame("Frame", nil, content)
    local healthBars = CreateFrame("Frame", nil, main)
    -- Its health text is on the container, in the OVERLAY layer.
    healthBars.HealthBar = CreateFrame("StatusBar", nil, healthBars)
    healthBars.HealthBar:SetSize(126, 20)
    healthBars.HealthBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    healthBars.HealthBar:GetStatusBarTexture():SetDrawLayer("BACKGROUND", 0)
    healthBars.HealthBarMask = healthBars:CreateTexture()
    main.HealthBarsContainer = healthBars
    content.TargetFrameContentMain = main
    TargetFrame.TargetFrameContent = content
end

-- The pet frame (Blizzard_UnitFrame's PetFrame.xml): shown while the player has a pet (the
-- client's unit watch, on UNIT_PET), its mana bar under its health bar, the pet's buffs
-- 42 px under its top (AuraFrameContainer). Hovering it shows the pet's tooltip
-- (UnitFrame_OnEnter): world:HoverPetFrame() returns its lines.
PetFrame = CreateFrame("Button", "PetFrame", UIParent)
PetFrame:SetSize(120, 49)
PetFrame:Hide()
PetFrameManaBar = CreateFrame("StatusBar", "PetFrameManaBar", PetFrame)
PetFrameManaBar:SetSize(77, 4)
PetFrame.AuraFrameContainer = CreateFrame("Frame", "PetFrameAuraFrameContainer", PetFrame)
PetFrame.AuraFrameContainer:SetPoint("TOPLEFT", PetFrame, "TOPLEFT", 48, -42)
-- Its tooltip is the pet's unit tooltip (UnitFrame_OnEnter: GameTooltip:SetUnit), which the
-- client builds again as the unit's data refreshes, a few ms after it shows (measured, build
-- 71346: a line added once after OnEnter was gone at once): each build clears the lines and
-- runs the unit post-calls again, not OnEnter's hooks.
local function BuildPetTooltip()
    GameTooltip:SetText(UnitName("pet"))
    local data = { type = Enum.TooltipDataType.Unit, lines = { { leftText = UnitName("pet") } } }
    for _, callback in ipairs(world.unitTooltipPostCalls) do
        callback(GameTooltip, data)
    end
end
PetFrame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self)
    GameTooltip.owner = self
    BuildPetTooltip()
    GameTooltip:Show()
end)
PetFrame:SetScript("OnLeave", function()
    GameTooltip:Hide()
    GameTooltip.owner = nil
end)
do
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("UNIT_PET")
    watch:SetScript("OnEvent", function()
        PetFrame:SetShown(world.pet ~= nil)
    end)
end

-- The pet frame's tooltip lines, once the client built it again after it showed.
function world:HoverPetFrame()
    PetFrame:RunScript("OnEnter")
    BuildPetTooltip()
    local lines = self.tooltipLines
    PetFrame:RunScript("OnLeave")
    return lines
end

-- A unit's health, { current, max }: full at 100 unless set.
local function HealthOf(guid)
    return world.health[guid] or { current = 100, max = 100 }
end

-- Health is secret at all times on Forever, its bars' values with it.
local function ShowHealth(bar, guid)
    local health = HealthOf(guid)
    bar:SetMinMaxValues(0, world:Secret(health.max))
    bar:SetValue(world:Secret(health.current))
end

-- The health bars showing the unit: the target frame's, its nameplate's.
local function UpdateHealthBars(guid)
    if guid and world.target == guid then
        ShowHealth(TargetFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar, guid)
    end
    for _, namePlate in pairs(world.namePlates) do
        if namePlate.guid == guid then
            ShowHealth(namePlate.frame.UnitFrame.HealthBarsContainer.healthBar, guid)
        end
    end
end

function world:SetHealth(guid, current, max)
    self.health[guid] = { current = current, max = max or HealthOf(guid).max }
    UpdateHealthBars(guid)
end

function world:Kill(guid)
    self.dead[guid] = true
    self:SetHealth(guid, 0)
end

function UnitIsDead(unit)
    local guid = world:Reveal(UnitGUID(unit))
    return guid ~= nil and world.dead[guid] == true
end

-- The player's auras on units (readable out of combat only), by unit GUID
-- then spell name: { duration, expirationTime }.
function world:SetAura(guid, spellID, duration, expirationTime)
    local name = C_Spell.GetSpellName(spellID)
    self.auras[guid] = self.auras[guid] or {}
    self.auras[guid][name] = { name = name, duration = duration, expirationTime = expirationTime }
    self:Fire("UNIT_AURA", "target")
end

function world:RemoveAura(guid, spellID)
    (self.auras[guid] or {})[C_Spell.GetSpellName(spellID)] = nil
    self:Fire("UNIT_AURA", "target")
end

C_Secrets = {
    ShouldAurasBeSecret = function()
        return world.inCombat
    end,
}

C_UnitAuras = {
    -- Like the client's, nothing while auras are secret (RequiresNonSecretAura;
    -- GetAuraDataByIndex errors instead, unused).
    GetAuraDataBySpellName = function(unit, name, filter)
        assert(filter == "HARMFUL|PLAYER", "only the player's debuffs are modelled")
        if world.inCombat then
            return nil
        end
        local guid = world:Reveal(UnitGUID(unit))
        return guid and (world.auras[guid] or {})[name]
    end,
}

-- The target frame's health bar, and a nameplate's (its unit frame's).
function world:TargetHealthBar()
    return TargetFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar
end

function world:NamePlateHealthBar(plate)
    return plate.UnitFrame.HealthBarsContainer.healthBar
end

-- What a status bar drawn over the health bar's fill shows, or nil without
-- one: { value, range (its max), fromLeft, overFill (anchored to the fill's
-- corners), underText (on the bar's frame level, its fill drawn above the
-- bar's but below the OVERLAY layer of the health text), art (the animated
-- texture on it) and flare (the one at its end), when shown, color
-- ({ r, g, b, a }), fill (its fill texture), inner (a status bar shown inside
-- it, if any: { value, fromLeft, color, fill, marker and flash (the textures on
-- it, the lowest first), aboveFill (the marker drawn above the outer bar's
-- fill) }) }, secrets revealed.
function world:HealthBarOverlay(healthBar)
    for _, frame in ipairs(self.frames) do
        if frame.parent == healthBar and frame.frameType == "StatusBar" and frame:IsVisible() then
            local fill = healthBar:GetStatusBarTexture()
            local topLeft, topLeftTo = frame:GetPoint(1)
            local bottomRight, bottomRightTo = frame:GetPoint(2)
            local barLayer, barSubLevel = fill:GetDrawLayer()
            local layer, subLevel = frame:GetStatusBarTexture():GetDrawLayer()
            local art, flare
            for _, texture in ipairs(self.textures) do
                if texture.owner == frame and texture:IsShown() then
                    if texture.texCoord then
                        art = texture
                    elseif texture.atlas == "Skillbar_Flare_Poisons" then
                        flare = texture
                    end
                end
            end
            local inner
            for _, child in ipairs(self.frames) do
                if child.parent == frame and child.frameType == "StatusBar" and child:IsVisible() then
                    local textures = {}
                    for _, texture in ipairs(self.textures) do
                        if texture.owner == child and texture ~= child:GetStatusBarTexture() then
                            table.insert(textures, texture)
                        end
                    end
                    table.sort(textures, function(a, b)
                        return select(2, a:GetDrawLayer()) < select(2, b:GetDrawLayer())
                    end)
                    local innerLayer, innerSubLevel = textures[1]:GetDrawLayer()
                    inner = {
                        value = self:Reveal(child:GetValue()),
                        fromLeft = not child.reverseFill,
                        color = child.statusBarColor,
                        fill = child:GetStatusBarTexture(),
                        marker = textures[1],
                        flash = textures[2],
                        aboveFill = innerLayer == layer and innerSubLevel > subLevel,
                    }
                end
            end
            return {
                value = self:Reveal(frame:GetValue()),
                color = frame.statusBarColor,
                fill = frame:GetStatusBarTexture(),
                inner = inner,
                range = self:Reveal(select(2, frame:GetMinMaxValues())),
                fromLeft = not frame.reverseFill,
                overFill = topLeft == "TOPLEFT"
                    and topLeftTo == fill
                    and bottomRight == "BOTTOMRIGHT"
                    and bottomRightTo == fill,
                underText = frame.usingParentLevel == true
                    and layer == barLayer
                    and subLevel > barSubLevel
                    and layer ~= "OVERLAY",
                art = art,
                flare = flare,
            }
        end
    end
end

C_NamePlate = {
    GetNamePlateForUnit = function(unit)
        local namePlate = NamePlateOf(unit)
        return namePlate and namePlate.frame
    end,
    GetNamePlates = function()
        local frames = {}
        for _, namePlate in pairs(world.namePlates) do
            table.insert(frames, namePlate.frame)
        end
        return frames
    end,
}

-- Soft interact -------------------------------------------------------------------------
-- world.nearbyObject: what the Interact Key would act on, set with
-- world:SoftInteract({ guid, gameObject (default true; false for an NPC),
-- cursor ("Mine", "GatherHerbs", "Quest", "LootAll", ...), unable (the cursor's
-- "Unable" variant: can't use it now), inRange, quest }) or nil.
-- Like the client, the game picks it as the "softinteract" unit
-- (world.softInteract) only while SoftTargetInteract allows the keyboard (2 or
-- 3), and gives it a nameplate while SoftTargetNameplateInteract is on (a world
-- object only with SoftTargetIconGameObject on too). The game picks again at
-- once when the player moves, and on the next frame after a soft target CVar
-- changes; nameplates follow on the next frame.

-- The soft interact object, or a nameplate's unit.
function UnitIsGameObject(unit)
    if unit == "softinteract" then
        return world.softInteract ~= nil and world.softInteract.gameObject
    end
    local namePlate = world.namePlates[unit]
    return namePlate ~= nil and namePlate.gameObject
end

function UnitIsInInteractRange(unit)
    assert(unit == "softinteract" and world.softInteract, "only the soft interact object is modelled")
    return world.softInteract.inRange == true
end

-- Cursor files have file IDs, like the client's (GetTexture returns the ID).
local fileIDs, fileCount = {}, 0
function GetFileIDFromPath(path)
    local key = path:lower()
    if not fileIDs[key] then
        fileCount = fileCount + 1
        fileIDs[key] = 100000 + fileCount
    end
    return fileIDs[key]
end

-- The cursor the object shows on mouseover: by file ID, or by atlas when
-- world.cursorAtlases is set ("Cursor_Crosshair_UnableMine_64"; then
-- GetTexture gives no cursor file).
function SetUnitCursorTexture(texture, unit)
    assert(unit == "softinteract", "only the soft interact object is modelled")
    local object = world.softInteract
    if not object then
        return false
    end
    local name = (object.unable and "Unable" or "") .. object.cursor
    if world.cursorAtlases then
        texture:SetTexture(nil)
        texture:SetAtlas("Cursor_Crosshair_" .. name .. "_64")
    else
        texture:SetTexture(GetFileIDFromPath("Interface\\Cursor\\" .. name))
    end
    return true
end

local function PickSoftInteract()
    local enabled = world.cvars.softtargetinteract == "2" or world.cvars.softtargetinteract == "3"
    local old, new = world.softInteract, enabled and world.nearbyObject or nil
    if old == new then
        return
    end
    if old and NamePlateToken(old.guid) then
        world:HideNamePlate(old.guid)
    end
    world.softInteract = new
    world:Fire("PLAYER_SOFT_INTERACT_CHANGED", old and old.guid, new and new.guid)
end

local function UpdateSoftInteractNamePlate()
    local object = world.softInteract
    local shown = object and NamePlateToken(object.guid)
    local wanted = object ~= nil
        and world.cvars.softtargetnameplateinteract ~= "0"
        and (not object.gameObject or world.cvars.softtargeticongameobject ~= "0")
    if wanted and not shown then
        world:ShowNamePlate(object.guid, object.gameObject)
    elseif shown and not wanted then
        world:HideNamePlate(object.guid)
    end
end

local softInteractRefreshQueued = false
function world:QueueSoftInteractRefresh()
    if softInteractRefreshQueued then
        return
    end
    softInteractRefreshQueued = true
    table.insert(self.nextFrameCallbacks, function()
        softInteractRefreshQueued = false
        PickSoftInteract()
        UpdateSoftInteractNamePlate()
    end)
end

local objectCount = 0
function world:SoftInteract(object)
    if object then
        objectCount = objectCount + 1
        object.guid = object.guid or ("GameObject-0-" .. objectCount)
        object.gameObject = object.gameObject ~= false
    end
    self.nearbyObject = object
    PickSoftInteract()
    self:QueueSoftInteractRefresh()
end

-- A layer is the <server> of creature GUIDs; world:Transfer(announced) is the
-- game moving the player to another layer (SHARD_TRANSFER, after
-- SHARD_TRANSFER_IMMINENT for a world refresh it announced).
local creatureCount = 0

-- Creature-0-<server>-<map>-<zoneUID>-<npc>-<spawn>
function world:Creature(server, zoneUID)
    creatureCount = creatureCount + 1
    return ("Creature-0-%d-0-%d-299-%010X"):format(server, zoneUID, creatureCount)
end

function world:Mouseover(guid)
    self.mouseover = guid
    self:Fire("UPDATE_MOUSEOVER_UNIT")
end

function world:Transfer(announced)
    if announced then
        self:Fire("SHARD_TRANSFER_IMMINENT")
    end
    self:Fire("SHARD_TRANSFER")
end

-- How far each unit stands from the player, in yards (world.distances, by
-- GUID): units the test didn't place are next to the player.
world.distances = {}

function world:SetDistance(guid, yards)
    self.distances[guid] = yards
end

-- The interact distances' reach in yards, by index: 1 and 4 about 28, 2, 3
-- and 5 about 10 (measured: they turned true together, at the edge of Auto
-- Shot's 8 yd dead zone; the numbers are the classic client's, unmeasured).
-- Like the client (measured), checking a unit that doesn't exist in combat
-- is a blocked action.
local INTERACT_DISTANCES = { 28, 10, 10, 28, 10 }

function CheckInteractDistance(unit, index)
    local guid = world:Reveal(UnitGUID(unit))
    assert(guid or not world.inCombat, "ADDON_ACTION_BLOCKED: CheckInteractDistance")
    if not guid then
        return false
    end
    return (world.distances[guid] or 0) <= INTERACT_DISTANCES[index]
end

-- Like the client's, the target's plate shows its highlights (around the
-- health bar and the level badge), other plates don't.
local function UpdateTargetHighlights()
    for _, namePlate in pairs(world.namePlates) do
        local unitFrame = namePlate.frame.UnitFrame
        local targeted = namePlate.guid == world.target
        unitFrame.HealthBarsContainer.healthBar.selectedBorder:SetShown(targeted)
        unitFrame.PlayerLevelDiffFrame.selectedBorder:SetShown(targeted)
    end
end

-- Like the client's, a plate shows its raid mark while its unit is marked
-- (Blizzard's handler runs before addons hear of a mark).
local function UpdateRaidTargetFrames()
    for _, namePlate in pairs(world.namePlates) do
        namePlate.frame.UnitFrame.RaidTargetFrame:SetShown(world.raidTargets[namePlate.guid] ~= nil)
    end
end

function world:Target(guid)
    self.target = guid
    UpdateHealthBars(guid)
    UpdateTargetHighlights()
    self:Fire("PLAYER_TARGET_CHANGED")
end

-- Targeting by name ----------------------------------------------------------------------
-- The creatures around the player that /target and /targetexact find
-- (world:AddUnit), in the order the game would pick them (unmeasured: say
-- the nearest first); world.hostile[guid]: one the player can attack. Raid
-- target icons by GUID (world.raidTargets: 1 to 8, 8 the skull).

world.nearbyUnits = {}
world.hostile = {}
world.raidTargets = {}

-- A creature named `name` near the player, hostile unless `friendly`; returns its GUID.
function world:AddUnit(name, friendly)
    local guid = self:Creature(1, 1)
    self.unitNames[guid] = name
    self.hostile[guid] = not friendly
    table.insert(self.nearbyUnits, guid)
    return guid
end

local playerCount = 0

-- Another player named `name`, of `faction` ("Alliance" or "Horde"), that the
-- player can attack if `attackable` (flagged for PvP, a duel); returns its GUID.
function world:AddPlayer(name, faction, attackable)
    playerCount = playerCount + 1
    local guid = ("Player-1-%08X"):format(playerCount)
    self.unitNames[guid] = name
    self.unitFactions[guid] = faction
    self.hostile[guid] = attackable == true
    return guid
end

-- Like /target (part of a name, anywhere in it, case aside) and /targetexact
-- (the whole name, case aside), unmeasured: the first creature found becomes
-- the target, dead or alive (measured: dead ones too); none found leaves the
-- target as it is.
local function TargetByName(text, exact)
    local wanted = text:lower()
    for _, guid in ipairs(world.nearbyUnits) do
        local name = world.unitNames[guid]:lower()
        if name == wanted or (not exact and name:find(wanted, 1, true)) then
            world:Target(guid)
            return
        end
    end
end

function UnitCanAttack(unit, other)
    assert(unit == "player", "only the player attacking is modelled")
    local guid = world:Reveal(UnitGUID(other))
    return guid ~= nil and world.hostile[guid] == true
end

function GetRaidTargetIndex(unit)
    local guid = world:Reveal(UnitGUID(unit))
    return guid and world.raidTargets[guid]
end

-- Protected on Forever, in and out of combat (measured: ADDON_ACTION_FORBIDDEN
-- from an addon's code); a macro's /tm sets it (secure.lua). Like the
-- client's, an icon marks one unit at a time: set on another, it moves.
function SetRaidTarget(unit, index)
    assert(not AddonCodeAboveBoundary(), "ADDON_ACTION_FORBIDDEN: SetRaidTarget")
    world:SetRaidTarget(assert(world:Reveal(UnitGUID(unit)), "no unit " .. unit), index)
end

-- Marks the unit with a raid target icon (0: clears it), the way a macro's /tm would.
function world:SetRaidTarget(guid, index)
    for other, icon in pairs(self.raidTargets) do
        if icon == index then
            self.raidTargets[other] = nil
        end
    end
    self.raidTargets[guid] = index ~= 0 and index or nil
    UpdateRaidTargetFrames()
    self:Fire("RAID_TARGET_UPDATE")
end

-- Builds or spends points on the target; other units keep theirs.
function world:SetComboPoints(count)
    assert(self.target, "no target")
    self.comboPoints[self.target] = count > 0 and count or nil
    self:Fire("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
end

-- Plate frames are recycled, like the client's: a removed plate's frame is the
-- next one shown.
local freeNamePlates = {}
local namePlateCount = 0

world.CAST_BARS_HEIGHT = 10
world.CAST_BAR_SPACING = 2
world.HIGHLIGHT_OVERFLOW = 4

-- The unit frame stacks, from the bottom: the cast bar area (its cast bar
-- hidden until the unit casts), then the health bar, narrower to leave room
-- for the level badge on its right. Like the client's, its regions can't be
-- measured in combat.
-- Like the client's, unit frames are pooled apart from plates: a plate takes
-- one as its unit is added and gives it back as it's removed, so a unit frame
-- (and its health bar) moves from plate to plate.
local freeUnitFrames = {}

local function NewUnitFrame()
    local unitFrame = CreateFrame("Button", nil, UIParent)
    unitFrame:SetSize(120, 40)
    local castBars = CreateFrame("Frame", nil, unitFrame)
    castBars:SetSize(120, world.CAST_BARS_HEIGHT)
    castBars:SetPoint("BOTTOMLEFT", unitFrame, "BOTTOMLEFT", 0, 0)
    castBars.castBar = CreateFrame("StatusBar", nil, castBars)
    castBars.castBar:Hide()
    local healthBars = CreateFrame("Frame", nil, unitFrame)
    healthBars:SetSize(96, 12)
    healthBars:SetPoint("BOTTOMLEFT", castBars, "TOPLEFT", 0, world.CAST_BAR_SPACING)
    -- The target highlight around the health bar's border, past its frame.
    healthBars.healthBar = CreateFrame("StatusBar", nil, healthBars)
    local highlight = healthBars.healthBar:CreateTexture()
    highlight:SetAtlas("UI-HUD-CoolDownManager-Selected-yellow")
    highlight:SetSize(96 + 2 * world.HIGHLIGHT_OVERFLOW, 12 + 2 * world.HIGHLIGHT_OVERFLOW)
    highlight:SetPoint("CENTER", healthBars, "CENTER", 0, 0)
    healthBars.healthBar.selectedBorder = highlight
    -- The level badge right of the health bar (Blizzard's NameplateLevelFrame),
    -- shown on creatures' plates only.
    local badge = CreateFrame("Frame", nil, unitFrame)
    badge:SetSize(16, 14)
    badge:SetPoint("LEFT", healthBars.healthBar, "RIGHT", 5, 0)
    badge:Hide()
    badge.selectedBorder = badge:CreateTexture()
    badge.selectedBorder:SetAtlas("ui-hud-nameplates-levelindicator-rectangle-selected")
    badge.selectedBorder:SetPoint("TOPLEFT", badge, "TOPLEFT", -3, 3)
    badge.selectedBorder:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", 3, -4)
    unitFrame.PlayerLevelDiffFrame = badge
    -- The raid mark, left of the health bar, shown only while the unit has one.
    local raidTarget = CreateFrame("Frame", nil, unitFrame)
    raidTarget:SetSize(22, 22)
    raidTarget:SetPoint("RIGHT", healthBars, "LEFT", 0, 0)
    raidTarget:Hide()
    unitFrame.RaidTargetFrame = raidTarget
    unitFrame.CastBarsContainer = castBars
    unitFrame.HealthBarsContainer = healthBars
    return unitFrame
end

local function NewNamePlate()
    local frame = CreateFrame("Frame", nil, UIParent)
    frame.restrictedInCombat = true
    frame:SetSize(120, 40)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    -- NamePlateBaseMixin
    function frame:GetUnit()
        return self.unitToken
    end
    return frame
end

-- `gameObject`: the plate of a world object (the soft interact one).
function world:ShowNamePlate(guid, gameObject)
    namePlateCount = namePlateCount + 1
    local frame = table.remove(freeNamePlates) or NewNamePlate()
    local unitFrame = table.remove(freeUnitFrames) or NewUnitFrame()
    unitFrame:SetParent(frame)
    unitFrame:ClearAllPoints()
    unitFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    unitFrame:Show()
    unitFrame.PlayerLevelDiffFrame:SetShown(gameObject ~= true)
    frame.UnitFrame = unitFrame
    local token = "nameplate" .. namePlateCount
    frame.unitToken = token
    self.namePlates[token] = { guid = guid, frame = frame, gameObject = gameObject == true }
    UpdateHealthBars(guid)
    UpdateTargetHighlights()
    UpdateRaidTargetFrames()
    self:Fire("NAME_PLATE_UNIT_ADDED", token)
    return frame
end

-- Like the client, the plate gives its unit frame back before addons hear
-- of it (Blizzard's handler runs first), while the plate is still listed.
function world:HideNamePlate(guid)
    local token = assert(NamePlateToken(guid), "no nameplate for " .. guid)
    local frame = self.namePlates[token].frame
    frame.unitToken = nil
    frame.UnitFrame:Hide()
    table.insert(freeUnitFrames, frame.UnitFrame)
    frame.UnitFrame = nil
    self:Fire("NAME_PLATE_UNIT_REMOVED", token)
    table.insert(freeNamePlates, frame)
    self.namePlates[token] = nil
end

-- Shows or hides the cast bar on the unit's plate, picked up on the next frame.
function world:SetCasting(guid, casting)
    local frame = assert(self.namePlates[NamePlateToken(guid)], "no nameplate for " .. guid).frame
    frame.UnitFrame.CastBarsContainer.castBar:SetShown(casting)
    self:NextFrame()
end

-- The shown combo point bars: frames holding RogueComboPointTemplate points.
local function ComboPointBars()
    local bars, seen = {}, {}
    for _, frame in ipairs(world.frames) do
        local bar = frame.template == "RogueComboPointTemplate" and frame.parent
        if bar and bar.shown and not seen[bar] then
            seen[bar] = true
            table.insert(bars, bar)
        end
    end
    return bars
end

-- How many combo point bars are shown, on any plate.
function world:ComboPointBarCount()
    return #ComboPointBars()
end

-- The combo point bar on the plate, or nil when it has none:
-- { slots (points shown), active (points filled), animated (the last change
-- played the fill animation) }, and the bar's frame.
function world:ComboPoints(plate)
    local bar
    for _, candidate in ipairs(ComboPointBars()) do
        if candidate.parent == plate then
            assert(not bar, "two combo point bars on one plate")
            bar = candidate
        end
    end
    if not bar then
        return nil
    end
    local state = { slots = 0, active = 0, animated = false }
    for _, frame in ipairs(self.frames) do
        if frame.template == "RogueComboPointTemplate" and frame.parent == bar and frame.shown then
            state.slots = state.slots + 1
            if frame.active then
                state.active = state.active + 1
            end
            state.animated = state.animated or frame.animated
        end
    end
    return state, bar
end

client.TargetByName = TargetByName
