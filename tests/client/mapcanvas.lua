-- The fake client's the world map's canvas: zoom, pan, mouse input, writes into Blizzard's map.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local secureHookOriginals = client.secureHookOriginals
local Region = client.Region
local NoOp = client.NoOp
local MAPS = client.MAPS
local MapClamp = client.MapClamp
local frameLevels = client.frameLevels
local explorationPin = client.explorationPin
local detailLayer = client.detailLayer
local AddonCodeAboveBoundary = client.AddonCodeAboveBoundary

-- The map's view: Blizzard's MapCanvasScrollControllerMixin, the parts the addon
-- touches. 1000 x 700 at (100, 100) from the screen's top left. Scrolls are
-- normalized on the canvas (the map's art), the view's middle; the canvas scale is
-- view px per canvas unit. Zoom levels come from the map's art layer like
-- Blizzard's (the widest fits the view), and the scroll extents keep the view on
-- the map. The world map zooms instantly (ShouldZoomInstantly): right after a
-- wheel notch, GetCanvasScale() already equals targetScale (measured in game).
local scroll = CreateFrame("ScrollFrame", nil, WorldMapFrame)
WorldMapFrame.ScrollContainer = scroll
scroll:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 100, -100)
scroll:SetSize(1000, 700)
scroll:EnableMouse(true)
scroll:EnableMouseWheel(true)
scroll.Child = CreateFrame("Frame", nil, scroll)
scroll.mouseButtonInfo = { LeftButton = { down = false }, RightButton = { down = false } }
scroll.mouseWheelZoomMode = MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL
scroll.scalingMode = "SCALING_MODE_TRANSLATE_FASTER_THAN_SCALE"
scroll.targetScrollX, scroll.targetScrollY = 0.5, 0.5
scroll.MarkAreaTriggersDirty = NoOp
scroll.MarkViewRectDirty = NoOp
scroll.MarkCanvasDirty = NoOp

function scroll:GetMap()
    return WorldMapFrame
end

function scroll:SetMapID(mapID)
    self.mapID = mapID
    self:OnCanvasSizeChanged()
end

function scroll:OnCanvasSizeChanged()
    if not self.mapID then
        return
    end
    self:CreateZoomLevels()
    local layer = C_Map.GetMapArtLayers(self.mapID)[1]
    self:SetCanvasSize(layer.layerWidth, layer.layerHeight)
    self:ResetZoom()
end

-- What CreateZoomLevels last built (fake only: for world:BlizzardMapWrites).
local builtZoomLevels, builtBaseScale

-- Blizzard's (MapCanvas_ScrollContainerMixin, `forever` branch): the scale fitting the
-- first layer in the view, then per layer 2 + additionalZoomSteps levels from minScale
-- to maxScale (one when they're equal), always increasing, each times that base scale.
function scroll:CreateZoomLevels()
    local layers = C_Map.GetMapArtLayers(self.mapID)
    self.baseScale = math.min(self:GetWidth() / layers[1].layerWidth, self:GetHeight() / layers[1].layerHeight)
    local currentScale = 0
    local MIN_SCALE_DELTA = 0.01
    self.zoomLevels = {}
    for layerIndex, layer in ipairs(layers) do
        local numZoomLevels, zoomDeltaPerStep
        local zoomDelta = layer.maxScale - layer.minScale
        if zoomDelta > 0 then
            numZoomLevels = 2 + layer.additionalZoomSteps
            zoomDeltaPerStep = zoomDelta / (numZoomLevels - 1)
        else
            numZoomLevels, zoomDeltaPerStep = 1, 1
        end
        for zoomLevelIndex = 0, numZoomLevels - 1 do
            currentScale = math.max(layer.minScale + zoomDeltaPerStep * zoomLevelIndex, currentScale + MIN_SCALE_DELTA)
            local desiredScale = currentScale * self.baseScale
            table.insert(self.zoomLevels, { scale = desiredScale == 0 and 1 or desiredScale, layerIndex = layerIndex })
        end
    end
    builtZoomLevels, builtBaseScale = self.zoomLevels, self.baseScale
end

function scroll:SetCanvasSize(width, height)
    self.Child:SetSize(width, height)
    self:CalculateScaleExtents()
    self:CalculateScrollExtents()
    self:GetMap():OnCanvasSizeChanged()
end

function scroll:CalculateScaleExtents()
    local zoomOut, zoomIn = self:GetCurrentZoomRange()
    self.targetScale = MapClamp(self.targetScale or zoomOut, zoomOut, zoomIn)
end

function scroll:CalculateScrollExtents()
    self.scrollXExtentsMin, self.scrollXExtentsMax, self.scrollYExtentsMin, self.scrollYExtentsMax =
        self:CalculateScrollExtentsAtScale(self:GetCanvasScale())
end

function scroll:CalculateScrollExtentsAtScale(scale)
    local xOffset = math.min(self:NormalizeHorizontalSize(self:GetWidth() * 0.5 / scale), 0.5)
    local yOffset = math.min(self:NormalizeVerticalSize(self:GetHeight() * 0.5 / scale), 0.5)
    return xOffset, 1 - xOffset, yOffset, 1 - yOffset
end

function scroll:GetZoomLevelIndexForScale(scale)
    local best = 1
    for index, level in ipairs(self.zoomLevels) do
        if scale >= level.scale then
            best = index
        else
            break
        end
    end
    return best
end

function scroll:GetCurrentZoomRange()
    local index = self:GetZoomLevelIndexForScale(self:GetCanvasScale())
    local out = self.zoomLevels[index - 1] or self.zoomLevels[index]
    local into = self.zoomLevels[index + 1] or self.zoomLevels[index]
    return out.scale, into.scale
end

function scroll:ResetZoom(ignoreScaleRatio)
    self:InstantPanAndZoom(self.zoomLevels[1].scale, 0.5, 0.5, ignoreScaleRatio)
end

function scroll:InstantPanAndZoom(scale, panX, panY, ignoreScaleRatio)
    if not ignoreScaleRatio then
        local ratio = self:GetCanvasScale() / scale
        panX = panX + ((self:GetCurrentScrollX() or 0.5) - panX) * ratio
        panY = panY + ((self:GetCurrentScrollY() or 0.5) - panY) * ratio
    end
    self.currentScale = scale
    self.targetScale = scale
    self.Child:SetScale(scale)
    self:CalculateScrollExtents()
    self.targetScrollX = MapClamp(panX, self.scrollXExtentsMin, self.scrollXExtentsMax)
    self.targetScrollY = MapClamp(panY, self.scrollYExtentsMin, self.scrollYExtentsMax)
    self.currentScrollX, self.currentScrollY = self.targetScrollX, self.targetScrollY
    self:GetMap():OnCanvasScaleChanged()
end

function scroll:ZoomIn()
    local _, zoomIn = self:GetCurrentZoomRange()
    if zoomIn > self:GetCanvasScale() then
        self:InstantPanAndZoom(zoomIn, self.targetScrollX, self.targetScrollY)
    end
end

function scroll:ZoomOut()
    local zoomOut = self:GetCurrentZoomRange()
    if zoomOut < self:GetCanvasScale() then
        self:InstantPanAndZoom(zoomOut, self.targetScrollX, self.targetScrollY)
    end
end

function scroll:ShouldZoomInstantly()
    return true
end

function scroll:SetPanTarget(x, y)
    self.targetScrollX, self.targetScrollY = x, y
end

function scroll:GetScaleForMinZoom()
    return self.zoomLevels[1].scale
end

function scroll:GetScaleForMaxZoom()
    return self.zoomLevels[#self.zoomLevels].scale
end

function scroll:IsAtMinZoom()
    return self:GetCanvasScale() == self:GetScaleForMinZoom()
end

function scroll:IsAtMaxZoom()
    return self:GetCanvasScale() == self:GetScaleForMaxZoom()
end

function scroll:IsZoomingIn()
    return self:GetCanvasScale() < self.targetScale
end

function scroll:IsZoomingOut()
    return self.targetScale < self:GetCanvasScale()
end

function scroll:CanPan()
    return self:GetCanvasScale() > self.baseScale
end

function scroll:GetCanvasScale()
    return self.currentScale or self.targetScale or 1
end

function scroll:GetCurrentScrollX()
    return self.currentScrollX or self.targetScrollX
end

function scroll:GetCurrentScrollY()
    return self.currentScrollY or self.targetScrollY
end

function scroll:NormalizeHorizontalSize(size)
    return size / self.Child.width
end

function scroll:NormalizeVerticalSize(size)
    return size / self.Child.height
end

function scroll:SetMouseWheelZoomMode(mode)
    self.mouseWheelZoomMode = mode
end

function scroll:SetScalingMode(mode)
    self.scalingMode = mode
end

function scroll:ScalingMode()
    return self.scalingMode
end

function scroll:GetCursorPosition()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

-- A point on screen on the canvas, normalized: unclamped (fake only, for tests), and
-- clamped to the map, as Blizzard's NormalizeUIPosition does (Saturate).
function scroll:CanvasPoint(x, y)
    local scale = self:GetCanvasScale()
    local left, bottom, width, height = self:GetScreenRect()
    return self:GetCurrentScrollX() + (x - left - width / 2) / scale / self.Child.width,
        self:GetCurrentScrollY() - (y - bottom - height / 2) / scale / self.Child.height
end

function scroll:NormalizeUIPosition(x, y)
    local cx, cy = self:CanvasPoint(x, y)
    return MapClamp(cx, 0, 1), MapClamp(cy, 0, 1)
end

function scroll:GetNormalizedCursorPosition()
    return self:NormalizeUIPosition(self:GetCursorPosition())
end

function WorldMapFrame:GetNormalizedCursorPosition()
    return self.ScrollContainer:GetNormalizedCursorPosition()
end

function WorldMapFrame:IsCanvasMouseFocus()
    return self.ScrollContainer:IsMouseMotionFocus()
end

-- Blizzard's area label (Blizzard_SharedMapDataProviders/AreaLabelDataProvider.lua): a frame
-- of its provider's over the canvas, naming the map under the cursor while the canvas has the
-- mouse, with its level range when the client has one (C_Map.GetMapLevels), as
-- AreaLabelFrameMixin:OnUpdate, every frame. A higher priority label (a map pin's, the area
-- poi's: world.mapPoiLabel) shows instead. Without the range's colour, the area names on a
-- zone and the battle pet levels.
AREA_NAME_FONT_COLOR = CreateColor(1, 0.9294, 0.7607)
AreaLabelDataProviderMixin = CreateFromMixins(MapCanvasDataProviderMixin)
AreaLabelDataProviderMixin.OnSetAreaLabel = NoOp
AreaLabelDataProviderMixin.OnClearAreaLabel = NoOp

do
    local provider = CreateFromMixins(AreaLabelDataProviderMixin)
    local label = CreateFrame("Frame", nil, scroll)
    label:SetScale(0.695)
    label.Name = label:CreateFontString(nil, "OVERLAY", "WorldMapTextFont")
    label.Description = label:CreateFontString(nil, "OVERLAY", "SubZoneTextFont")
    label:SetScript("OnUpdate", function(self)
        local name
        local map = WorldMapFrame
        if map:IsCanvasMouseFocus() then
            local mapID = map:GetMapID()
            local info = C_Map.GetMapInfoAtPosition(mapID, map:GetNormalizedCursorPosition())
            if info and info.mapID ~= mapID then
                name = info.name
                local low, high = C_Map.GetMapLevels(info.mapID)
                if low > 0 and high > 0 then
                    name = name .. " (" .. low .. "-" .. high .. ")"
                end
            end
        end
        self.Name:SetText(world.mapPoiLabel or name or "")
    end)
    provider.Label = label
    WorldMapFrame:AddDataProvider(provider)
end

function scroll:WouldCursorPositionBeClick(button, x, y)
    local info = self.mouseButtonInfo[button]
    if info and info.down then
        local dx, dy = x - info.startX, y - info.startY
        return dx * dx + dy * dy <= 20
    end
    return false
end

scroll:SetScript("OnMouseDown", function(self, button)
    local info = self.mouseButtonInfo[button]
    info.down = true
    info.startX, info.startY = self:GetCursorPosition()
end)

-- A click goes to the canvas click handlers first; unhandled, a click opens the map
-- under the cursor and a right click the map above.
scroll:SetScript("OnMouseUp", function(self, button)
    local x, y = self:GetCursorPosition()
    local isClick = self:WouldCursorPositionBeClick(button, x, y)
    if isClick and not self:GetMap():ProcessCanvasClickHandlers(button, self:GetNormalizedCursorPosition()) then
        if button == "LeftButton" then
            self:GetMap():NavigateToCursor()
        elseif button == "RightButton" then
            self:GetMap():NavigateToParentMap()
        end
    end
    self.mouseButtonInfo[button].down = false
end)

-- Blizzard's pan easing: the view closes in on its target by 15% of the way per 60th
-- of a second (FrameDeltaLerp), and lands on it once within 0.0001 (normalized).
-- From a drag's fling, that's most of a second (measured in game).
scroll:SetScript("OnUpdate", function(self, elapsed)
    local changed = false
    for _, axis in ipairs({ "X", "Y" }) do
        local current, target = self["currentScroll" .. axis], self["targetScroll" .. axis]
        if current and current ~= target then
            if math.abs(current - target) < 0.0001 then
                current = target
            else
                current = current + (target - current) * math.min(1, 0.15 * elapsed * 60)
            end
            self["currentScroll" .. axis] = current
            changed = true
        end
    end
    if changed then
        self:GetMap():OnCanvasPanChanged()
    end
end)

-- Blizzard's wheel in its world map's mode (full steps, zooming instantly): unless
-- already at the last level that way, the pan's target goes to the point under the
-- cursor, then the view zooms a level in or out about it (InstantPanAndZoom's scale
-- ratio keeps that point under the cursor). The smooth mode isn't modelled.
scroll:SetScript("OnMouseWheel", function(self, delta)
    local mode = self.mouseWheelZoomMode
    if mode == MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE then
        return
    end
    assert(mode == MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL, "unmodelled mouse wheel zoom mode")
    if not (delta > 0 and self:IsAtMaxZoom() or delta <= 0 and self:IsAtMinZoom()) then
        self:SetPanTarget(self:CanvasPoint(self:GetCursorPosition()))
    end
    if delta > 0 then
        self:ZoomIn()
    else
        self:ZoomOut()
    end
end)

-- Writes into Blizzard's map from addon code (fake only): world:BlizzardMapWrites()
-- lists them, for the invariant that an addon drawing its own map leaves Blizzard's
-- alone. Addon code is a function from the addon's files (chunks "@core/...",
-- "@modules/..."; not the debug addon's nor the tests'). Blizzard's methods that
-- change the map record "<owner>:<method>" when addon code is on the stack above the
-- newest secure boundary: C_Map.OpenWorldMap runs Blizzard's code inside one, so
-- what it does isn't the addon's (an addon function it calls back still is). The
-- player's own input runs no addon code underneath (addon post-hooks run after
-- Blizzard's, not around it). A tail call from addon code hides it from the stack.
local mapWrites = {}
local function RecordMapWrite(entry)
    if not mapWrites[entry] then
        mapWrites[entry] = true
        table.insert(mapWrites, entry)
    end
end

-- Wraps owner[method] (its own, or the Region method it inherits, looked up at call time).
local function WatchMapWrites(owner, ownerName, methods)
    for _, method in ipairs(methods) do
        local own = rawget(owner, method)
        owner[method] = function(self, ...)
            if AddonCodeAboveBoundary() then
                RecordMapWrite(ownerName .. ":" .. method)
            end
            if own then
                return own(self, ...)
            end
            return Region[method](self, ...)
        end
    end
end

WatchMapWrites(
    WorldMapFrame,
    "WorldMapFrame",
    { "SetMapID", "AddCanvasClickHandler", "AddGlobalPinMouseActionHandler", "RefreshDetailLayers" }
)
WatchMapWrites(scroll, "ScrollContainer", {
    "SetMapID",
    "InstantPanAndZoom",
    "ResetZoom",
    "ZoomIn",
    "ZoomOut",
    "SetMouseWheelZoomMode",
    "SetScalingMode",
    "CreateZoomLevels",
    "SetCanvasSize",
})
WatchMapWrites(frameLevels, "PinFrameLevels", { "InsertFrameLevelAbove" })
WatchMapWrites(detailLayer, "DetailLayer", { "Show", "Hide", "SetShown", "SetAlpha" })
WatchMapWrites(explorationPin, "ExplorationPin", { "Show", "Hide", "SetShown", "SetAlpha" })

-- Blizzard's functions as the client loaded them, against which replacements show.
local blizzardMapFunctions = {
    { scroll, "CalculateScrollExtentsAtScale", "ScrollContainer.CalculateScrollExtentsAtScale" },
    { MapCanvasPinMixin, "CheckMouseButtonPassthrough", "MapCanvasPinMixin.CheckMouseButtonPassthrough" },
    { SuperTrackablePinMixin, "UpdateMousePropagation", "SuperTrackablePinMixin.UpdateMousePropagation" },
}
for _, entry in ipairs(blizzardMapFunctions) do
    entry[4] = entry[1][entry[2]]
end

-- Whether func is original, or secure hooks around it.
local function IsHookedOriginal(func, original)
    while func and func ~= original do
        func = secureHookOriginals[func]
    end
    return func == original
end

-- The writes into Blizzard's map made from addon code so far, each once, in the order
-- first seen: "<owner>:<method>" for a call, "replaced <owner>.<name>" for a function
-- replaced (not secure post-hooked), "wrote zoomLevels" / "wrote baseScale" for zoom
-- levels other than Blizzard's CreateZoomLevels last built.
function world:BlizzardMapWrites()
    for _, entry in ipairs(blizzardMapFunctions) do
        if not IsHookedOriginal(entry[1][entry[2]], entry[4]) then
            RecordMapWrite("replaced " .. entry[3])
        end
    end
    if scroll.zoomLevels ~= builtZoomLevels then
        RecordMapWrite("wrote zoomLevels")
    end
    if scroll.baseScale ~= builtBaseScale then
        RecordMapWrite("wrote baseScale")
    end
    return { unpack(mapWrites) }
end

-- Opens the world map on uiMapID (the player's map by default).
function world:OpenMap(uiMapID)
    WorldMapFrame:SetMapID(uiMapID or MapUtil.GetDisplayableMapForPlayer())
    WorldMapFrame:Show()
end

-- Switches the open map to uiMapID.
function world:ShowMap(uiMapID)
    WorldMapFrame:SetMapID(uiMapID)
end

-- The world map's view: its middle on Azeroth's map (normalized) and the share of
-- Azeroth's width it shows, from the map shown, its scroll and its scale.
function world:MapView()
    local scroll = WorldMapFrame.ScrollContainer
    local rect = MAPS[WorldMapFrame.mapID].rect
    local u = rect[1] + scroll:GetCurrentScrollX() * (rect[2] - rect[1])
    local v = rect[3] + scroll:GetCurrentScrollY() * (rect[4] - rect[3])
    local shown = scroll:GetWidth() / scroll:GetCanvasScale() / scroll.Child.width * (rect[2] - rect[1])
    return u, v, shown
end

-- Puts the mouse over the point (u, v) of Azeroth's map, as the world map shows it now.
function world:PointMouseAt(u, v)
    local scroll = WorldMapFrame.ScrollContainer
    local rect = MAPS[WorldMapFrame.mapID].rect
    local x = (u - rect[1]) / (rect[2] - rect[1])
    local y = (v - rect[3]) / (rect[4] - rect[3])
    local scale = scroll:GetCanvasScale()
    local left, bottom, width, height = scroll:GetScreenRect()
    self.mouse = {
        x = left + width / 2 + (x - scroll:GetCurrentScrollX()) * scroll.Child.width * scale,
        y = bottom + height / 2 - (y - scroll:GetCurrentScrollY()) * scroll.Child.height * scale,
    }
end

-- Whether Blizzard's own art of the map shown is drawn: its detail layers and its explored areas.
function world:IsBlizzardMapArtShown()
    return detailLayer:IsShown() and explorationPin:IsShown()
end

-- Opens a quest's details in the map's quest log: the map shows the quest's map.
function world:OpenQuestDetails(uiMapID)
    WorldMapFrame:SetMapID(uiMapID)
    QuestMapFrame.DetailsFrame.questMapID = uiMapID
end

-- Moves a map on Azeroth's to `rect` ({ left, right, top, bottom }), before the addon first
-- reads it: in game a zone's map reaches well past its border, over its neighbours' land.
-- Where maps overlap, the land is the smaller one's.
function world:SetMapRect(mapID, rect)
    MAPS[mapID].rect = rect
end

-- The mouse over the world map: the frame under world.mouse that gets the input, among
-- WorldMapFrame's descendants. Like the client: a visible frame taking that input
-- (EnableMouse for clicks, not passing the button through; EnableMouseWheel for the
-- wheel) whose rect holds the mouse, the topmost (frame level, then the latest
-- created). Frames without a rect (pins have none here, but Blizzard's map pin under
-- world:HoverMapPin) are skipped, and scales aren't applied (GetScreenRect); nil with none
-- (the mouse off the map). With `motion`, the frame getting the mouse's motion (OnEnter)
-- instead of the click: frames with clicks off count. Turning a frame's motion off isn't
-- modelled (measured: it still took the mouse from Blizzard's map pin under it).
local function MapFrameUnderMouse(button, motion)
    local best
    for _, frame in ipairs(world.frames) do
        local ancestor = frame.parent
        while ancestor and ancestor ~= WorldMapFrame do
            ancestor = ancestor.parent
        end
        local takes
        if button then
            takes = frame.mouseEnabled
                and not (frame.passThroughButtons and frame.passThroughButtons[button])
                and not (not motion and frame.mouseClickDisabled)
        else
            takes = frame.mouseWheelEnabled
        end
        if ancestor and takes and frame:IsVisible() then
            local ok, left, bottom, width, height = pcall(frame.GetScreenRect, frame)
            local x, y = world.mouse.x, world.mouse.y
            if
                ok
                and left
                and width > 0
                and height > 0
                and x >= left
                and x <= left + width
                and y >= bottom
                and y <= bottom + height
                and (not best or frame:GetFrameLevel() >= best:GetFrameLevel())
            then
                best = frame
            end
        end
    end
    return best
end

-- The frame a click or the wheel from `helper` goes to: one must be under the mouse.
local function InputFrameUnderMouse(button, helper)
    return assert(MapFrameUnderMouse(button), helper .. ": the mouse isn't over the world map")
end

-- Runs a frame's script from a click or a turn of the wheel (world.hardware).
local function DeliverMouse(frame, script, ...)
    world.hardware = world.hardware + 1
    frame:RunScript(script, ...)
    world.hardware = world.hardware - 1
end

-- The frame the mouse is over on the world map, for a click of `button` or, without
-- one, for the wheel (or its motion, with `motion`).
function world:MapFrameUnderMouse(button, motion)
    return MapFrameUnderMouse(button, motion)
end

-- A mouse button going down where the mouse is: the frame under it gets OnMouseDown,
-- and keeps the mouse until the button goes up (like the client).
world.mouseDownFrames = {}

function world:MouseDown(button)
    button = button or "LeftButton"
    local frame = InputFrameUnderMouse(button, "MouseDown")
    self.mouseDownFrames[button] = frame
    DeliverMouse(frame, "OnMouseDown", button)
end

-- Moves the mouse to (x, y) on screen (GetCursorPosition's units, from the bottom
-- left), then runs a frame, so OnUpdate scripts following the cursor see it.
function world:MoveMouse(x, y)
    self.mouse = { x = x, y = y }
    self:NextFrame()
end

-- The button going up: OnMouseUp to the frame that got it going down.
function world:MouseUp(button)
    button = button or "LeftButton"
    local frame = self.mouseDownFrames[button] or InputFrameUnderMouse(button, "MouseUp")
    self.mouseDownFrames[button] = nil
    DeliverMouse(frame, "OnMouseUp", button, MapFrameUnderMouse(button) == frame)
end

local function AssertBlizzardMapUnderMouse(helper)
    local frame = MapFrameUnderMouse("LeftButton")
    assert(
        frame == WorldMapFrame.ScrollContainer,
        helper .. " drives Blizzard's map, but the mouse is over another frame: use MouseDown, MoveMouse and MouseUp"
    )
end

-- Drags the world map so its view's middle is at (u, v) on Azeroth's map: like
-- Blizzard's drag, the scroll follows the mouse within the scroll extents. Only over
-- Blizzard's own map (its scroll container under the mouse).
function world:DragMap(u, v)
    local scroll = WorldMapFrame.ScrollContainer
    local rect = MAPS[WorldMapFrame.mapID].rect
    local fromU, fromV = self:MapView()
    self:PointMouseAt(fromU, fromV)
    AssertBlizzardMapUnderMouse("DragMap")
    DeliverMouse(scroll, "OnMouseDown", "LeftButton")
    local x, y = (u - rect[1]) / (rect[2] - rect[1]), (v - rect[3]) / (rect[4] - rect[3])
    scroll:InstantPanAndZoom(scroll:GetCanvasScale(), x, y, true)
    self.mouse = { x = self.mouse.x + 100, y = self.mouse.y }
    DeliverMouse(scroll, "OnMouseUp", "LeftButton")
end

-- Turns the mouse wheel where the mouse is over the world map (up: delta 1): the
-- frame under it taking the wheel gets OnMouseWheel.
function world:MapWheel(delta)
    DeliverMouse(InputFrameUnderMouse(nil, "MapWheel"), "OnMouseWheel", delta)
end

-- Clicks the world map where the mouse is: OnMouseDown, then OnMouseUp, both to the
-- frame under the mouse.
function world:MapClick(button)
    button = button or "LeftButton"
    local frame = InputFrameUnderMouse(button, "MapClick")
    DeliverMouse(frame, "OnMouseDown", button)
    DeliverMouse(frame, "OnMouseUp", button, true)
end

-- Clicks a map pin of ours whose OnMouseUp handles the click (pins have no rect here, so
-- the mouse can't be put over them): the button let go over it, unless `upInside` is false.
function world:ClickOwnPin(pin, button, upInside)
    DeliverMouse(pin, "OnMouseUp", button or "LeftButton", upInside ~= false)
end

local function IsDrawn(region)
    if not region.shown or region.alpha == 0 then
        return false
    end
    local frame = region.owner or region.parent
    while frame do
        if not frame.shown or frame.alpha == 0 then
            return false
        end
        frame = frame.parent
    end
    return true
end

-- The vertex colour ({ r, g, b }) of the first texture with `file`.
function world:MapArtTint(file)
    for _, texture in ipairs(self.textures) do
        if texture.texture == file then
            local tint = texture.tint
            return (tint == nil or tint == "white") and { 1, 1, 1 } or tint == "blue" and { 0.5, 0.5, 1 } or tint
        end
    end
end

-- Whether `region` is drawn: shown, not transparent, and so is every frame it's on.
function world:IsRegionDrawn(region)
    return IsDrawn(region)
end

-- Whether a texture with `file` is drawn anywhere.
function world:IsDrawn(file)
    for _, texture in ipairs(self.textures) do
        if texture.texture == file and IsDrawn(texture) then
            return true
        end
    end
    return false
end

function world:CloseMap()
    WorldMapFrame:Hide()
end
