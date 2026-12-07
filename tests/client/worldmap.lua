-- The fake client's the world map: its frame, data providers and pins.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local NoOp = client.NoOp
local templates = client.templates
local MAPS = client.MAPS

-- World map ----------------------------------------------------------------------------------
-- WorldMapFrame is a map canvas showing WorldMapFrame.mapID. Like the canvas, it
-- refreshes its data providers when it opens, before their OnShow, and calls
-- their OnMapChanged when the shown map changes. Pins come from frame
-- templates, pooled per template; a new pin gets OnLoad from the canvas.

MapCanvasDataProviderMixin = {
    OnAdded = function(self, map)
        self.owningMap = map
    end,
    OnRemoved = function(self, map)
        assert(map == self.owningMap, "removed from another map")
        self.owningMap = nil
    end,
    RemoveAllData = NoOp,
    RefreshAllData = NoOp,
    OnShow = NoOp,
    OnHide = NoOp,
    GetMap = function(self)
        return self.owningMap
    end,
    OnMapChanged = function(self)
        self:RefreshAllData()
    end,
}

-- Optional data provider callbacks.
for _, name in ipairs({ "OnCanvasScaleChanged", "OnCanvasPanChanged", "OnCanvasSizeChanged" }) do
    MapCanvasDataProviderMixin[name] = NoOp
end

-- world.mouseInputs: { pin, method, inCombat } for each pin's mouse input setup
-- (CheckMouseButtonPassthrough, UpdateMousePropagation), which the canvas does as it
-- acquires a pin. The game blocks them in combat when the map's code runs tainted.
world.mouseInputs = {}

MapCanvasPinMixin = {
    OnLoad = NoOp,
    OnAcquired = NoOp,
    UseFrameLevelType = NoOp,
    SetScalingLimits = NoOp,
    SetPosition = function(self, x, y)
        self.position = { x = x, y = y }
    end,
    -- (the map it's on; none once let go)
    GetMap = function(self)
        return self.owningMap
    end,
    CheckMouseButtonPassthrough = function(self)
        table.insert(world.mouseInputs, { pin = self, method = "passthrough", inCombat = world.inCombat })
    end,
}

-- A pin the player can super-track sets whether its clicks go on to the map as it's put up.
SuperTrackablePinMixin = {
    OnAcquired = function(self)
        self:UpdateMousePropagation()
    end,
    UpdateMousePropagation = function(self)
        table.insert(world.mouseInputs, { pin = self, method = "propagation", inCombat = world.inCombat })
    end,
}

templates.SuperTrackablePinTemplate = function(frame)
    Mixin(frame, MapCanvasPinMixin, SuperTrackablePinMixin)
end

templates.ForeverEnhancedFriendPinTemplate = function(frame)
    frame.Dot = frame:CreateTexture()
    Mixin(frame, ForeverEnhanced:GetFeature("map", "friends").Map.PinMixin)
end

-- Blizzard's explored areas of the map shown: one pin, which Blizzard shows again on every map change.
templates.MapExplorationPinTemplate = function(frame)
    Mixin(frame, MapCanvasPinMixin)
end

-- Blizzard's quest pins (Blizzard_SharedMapDataProviders/QuestDataProvider.lua), the parts
-- the addon builds on: a refresh puts a pin of its template on each quest the game places
-- on the map that ShouldShowQuest keeps, which on a continent is only the super-tracked one.
-- While the map is shown it refreshes as super tracking changes, through an EventRegistry
-- callback it never drops (not even once off the map). The quest log's events, focus
-- waypoints, bounties and the pins' spacing aren't modelled.
QuestPinMixin = CreateFromMixins(MapCanvasPinMixin)
function QuestPinMixin:SetQuestID(questID)
    self.questID = questID
end
function QuestPinMixin:GetQuestID()
    return self.questID
end

templates.QuestPinTemplate = function(frame)
    Mixin(frame, QuestPinMixin)
end
templates.ForeverEnhancedQuestPinTemplate = function(frame)
    frame:EnableMouse(true)
    Mixin(frame, ForeverEnhanced:GetFeature("map", "seamless").Quests.PinMixin)
end

function QuestMapFrame_GetFocusedQuestID()
    return QuestMapFrame.DetailsFrame.questID
end

QuestDataProviderMixin = CreateFromMixins(MapCanvasDataProviderMixin)

function QuestDataProviderMixin:GetPinTemplate()
    return "QuestPinTemplate"
end

-- Blizzard's registers its events and callbacks as the map shows (RegisterEvents) and
-- drops them as it hides, all but the super tracking one.
function QuestDataProviderMixin:OnShow()
    self:RegisterEvents()
end

function QuestDataProviderMixin:OnHide()
    self:UnregisterEvents()
end

function QuestDataProviderMixin:RegisterEvents()
    self:GetMap():RegisterCallback("SetFocusedQuestID", self.RefreshAllData, self)
    self:GetMap():RegisterCallback("ClearFocusedQuestID", self.RefreshAllData, self)
    EventRegistry:RegisterCallback("Supertracking.OnChanged", function()
        self:RefreshAllData()
    end, self)
end

function QuestDataProviderMixin:UnregisterEvents()
    self:GetMap():UnregisterCallback("SetFocusedQuestID", self)
    self:GetMap():UnregisterCallback("ClearFocusedQuestID", self)
end

function QuestDataProviderMixin:OnCVarUpdate() end
function QuestDataProviderMixin:SetBounty() end
function QuestDataProviderMixin:OnPingQuestID() end
function QuestDataProviderMixin:OnHighlightedQuestPOIChange() end

function QuestDataProviderMixin:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(self:GetPinTemplate())
end

function QuestDataProviderMixin:RefreshAllData()
    self:RemoveAllData()
    local mapID = self:GetMap():GetMapID()
    if not mapID then
        return
    end
    local mapType = C_Map.GetMapInfo(mapID).mapType
    for _, info in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
        if self:ShouldShowQuest(info.questID, mapType, false, info.isMapIndicatorQuest) then
            local pin = self:GetMap():AcquirePin(self:GetPinTemplate())
            pin:SetQuestID(info.questID)
            pin:SetPosition(info.x, info.y)
        end
    end
end

function QuestDataProviderMixin:ShouldShowQuest(questID, mapType, _, isMapIndicatorQuest)
    local focusedQuestID = QuestMapFrame_GetFocusedQuestID()
    if focusedQuestID and focusedQuestID ~= questID then
        return false
    end
    if isMapIndicatorQuest then
        return false
    end
    if mapType == Enum.UIMapType.Continent and questID == C_SuperTrack.GetSuperTrackedQuestID() then
        return true
    end
    return mapType ~= Enum.UIMapType.World and mapType ~= Enum.UIMapType.Continent and mapType ~= Enum.UIMapType.Cosmic
end

MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_SMOOTH = 1
MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_FULL = 2
MAP_CANVAS_MOUSE_WHEEL_ZOOM_BEHAVIOR_NONE = 3

local function MapClamp(value, low, high)
    return math.min(math.max(value, low), high)
end

WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
WorldMapFrame.shown = false
WorldMapFrame.dataProviders = {}
WorldMapFrame.pins = {}
WorldMapFrame.freePins = {}
WorldMapFrame.pinPools = {}

-- The pin frame levels: Blizzard's, and what addons insert above them (false, like the
-- client, for one already there or above one that isn't).
local frameLevels = {
    levels = { PIN_FRAME_LEVEL_MAP_EXPLORATION = 100, PIN_FRAME_LEVEL_GROUP_MEMBER = 500 },
}
function frameLevels:InsertFrameLevelAbove(frameLevelType, relativeFrameLevelType)
    if self.levels[frameLevelType] or not self.levels[relativeFrameLevelType] then
        return false
    end
    self.levels[frameLevelType] = self.levels[relativeFrameLevelType] + 1
    return true
end
function frameLevels:GetValidFrameLevel(frameLevelType)
    return assert(self.levels[frameLevelType], "unknown frame level " .. frameLevelType)
end

function WorldMapFrame:GetPinFrameLevelsManager()
    return frameLevels
end

function WorldMapFrame:AddDataProvider(provider)
    self.dataProviders[provider] = true
    provider:OnAdded(self)
end

function WorldMapFrame:RemoveDataProvider(provider)
    provider:RemoveAllData()
    self.dataProviders[provider] = nil
    provider:OnRemoved(self)
end

-- The map's callbacks (CallbackRegistryMixin): event -> owner -> callback. Nothing triggers them here.
WorldMapFrame.mapCallbacks = {}
function WorldMapFrame:RegisterCallback(event, callback, owner)
    self.mapCallbacks[event] = self.mapCallbacks[event] or {}
    self.mapCallbacks[event][owner] = callback
end

function WorldMapFrame:UnregisterCallback(event, owner)
    if self.mapCallbacks[event] then
        self.mapCallbacks[event][owner] = nil
    end
end

function WorldMapFrame:GetMapID()
    return self.mapID
end

local function PinPool(template)
    local pool = WorldMapFrame.pinPools[template]
    if not pool then
        pool = {}
        function pool:EnumerateActive()
            local active = {}
            for _, pin in ipairs(WorldMapFrame.pins) do
                if pin.template == template then
                    active[pin] = true
                end
            end
            return pairs(active)
        end
        WorldMapFrame.pinPools[template] = pool
    end
    return pool
end

-- Like the canvas, sets the pin's mouse input as it puts it on the map.
function WorldMapFrame:AcquirePin(template, ...)
    PinPool(template)
    self.freePins[template] = self.freePins[template] or {}
    local pin = table.remove(self.freePins[template])
    if not pin then
        pin = CreateFrame("Frame", nil, self, template)
        pin:OnLoad()
    end
    pin.owningMap = self
    pin:Show()
    pin:OnAcquired(...)
    pin:CheckMouseButtonPassthrough("RightButton")
    table.insert(self.pins, pin)
    return pin
end

function WorldMapFrame:RemoveAllPinsByTemplate(template)
    for index = #self.pins, 1, -1 do
        local pin = self.pins[index]
        if pin.template == template then
            table.remove(self.pins, index)
            pin:Hide()
            pin.owningMap = nil
            table.insert(self.freePins[template], pin)
        end
    end
end

function WorldMapFrame:EnumeratePinsByTemplate(template)
    local index = 0
    return function()
        repeat
            index = index + 1
        until not self.pins[index] or self.pins[index].template == template
        return self.pins[index]
    end
end

local explorationPin = CreateFrame("Frame", nil, WorldMapFrame, "MapExplorationPinTemplate")
explorationPin.owningMap = WorldMapFrame
table.insert(WorldMapFrame.pins, explorationPin)

-- Blizzard's own quest pins.
WorldMapFrame:AddDataProvider(CreateFromMixins(QuestDataProviderMixin))

-- The map art's detail layers: one, shown again whenever the map refreshes them.
local detailLayer = CreateFrame("Frame", nil, WorldMapFrame)
WorldMapFrame.detailLayerPool = {
    EnumerateActive = function()
        return pairs({ [detailLayer] = true })
    end,
}
function WorldMapFrame:RefreshDetailLayers()
    detailLayer:Show()
end

local function CallProviders(map, method, ...)
    for provider in pairs(map.dataProviders) do
        provider[method](provider, ...)
    end
end

-- Like the canvas: the scroll container's map first (zoom levels, canvas size, view
-- reset), then the detail layers, then every data provider's OnMapChanged.
function WorldMapFrame:SetMapID(mapID)
    if self.mapID == mapID then
        return
    end
    self.mapID = mapID
    if QuestMapFrame.DetailsFrame.questMapID and QuestMapFrame.DetailsFrame.questMapID ~= mapID then
        QuestMapFrame.DetailsFrame.questMapID = nil
    end
    self.ScrollContainer:SetMapID(mapID)
    if self:IsShown() then
        self:RefreshDetailLayers()
    end
    explorationPin:Show()
    CallProviders(self, "OnMapChanged")
end

function WorldMapFrame:OnCanvasScaleChanged()
    CallProviders(self, "OnCanvasScaleChanged")
end

function WorldMapFrame:OnCanvasPanChanged()
    CallProviders(self, "OnCanvasPanChanged")
end

function WorldMapFrame:OnCanvasSizeChanged()
    CallProviders(self, "OnCanvasSizeChanged")
end

-- Canvas click handlers: higher priority first; one returning true handles the click.
function WorldMapFrame:AddCanvasClickHandler(handler, priority)
    table.insert(self.clickHandlers, { handler = handler, priority = priority or 0 })
    table.sort(self.clickHandlers, function(a, b)
        return a.priority > b.priority
    end)
end

function WorldMapFrame:ProcessCanvasClickHandlers(button, x, y)
    for _, entry in ipairs(self.clickHandlers) do
        if entry.handler(self, button, x, y) then
            return true
        end
    end
    return false
end

-- The map's pin button (Blizzard's WorldMapTrackingPinButton): while it's on, a click places a map pin.
WorldMapFrame.WorldMapTrackingPinButton = { isActive = false }

-- The quest log's toggle, in the canvas's corner, in the map's own strata (no frameStrata
-- of its own in Blizzard's template, unlike the map's other controls).
WorldMapFrame.SidePanelToggle = CreateFrame("Button", nil, WorldMapFrame)

-- Blizzard's map pins (WaypointLocationDataProvider, priority 90): Ctrl Click, or a click
-- with the pin button on, puts the pin on the map shown, where the cursor is on it.
WorldMapFrame.clickHandlers = {
    {
        priority = 90,
        handler = function(map, button, x, y)
            if button ~= "LeftButton" or not (map.WorldMapTrackingPinButton.isActive or IsControlKeyDown()) then
                return false
            end
            if C_Map.CanSetUserWaypointOnMap(map.mapID) then
                C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map.mapID, x, y))
            end
            return true
        end,
    },
}

-- Global pin mouse handlers (MapCanvasSecureUtil's registry): a write to Blizzard's map,
-- watched below.
WorldMapFrame.AddGlobalPinMouseActionHandler = NoOp

-- Blizzard's map pin (Blizzard_SharedMapDataProviders/WaypointLocationDataProvider.lua):
-- on the map it was placed on (not on its parents, unlike the game), put up again as it
-- changes. Its tooltip as the mouse comes on it, and a left click (Alt or not; Shift Click
-- and pin mode aren't modelled) turning its tracking on or off, as WaypointLocationPinMixin.
WaypointLocationPinMixin = CreateFromMixins(MapCanvasPinMixin)

function WaypointLocationPinMixin:OnMouseEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT", -16, -4)
    GameTooltip_SetTitle(GameTooltip, MAP_PIN_SHARING)
    GameTooltip_AddNormalLine(GameTooltip, MAP_PIN_SHARING_TOOLTIP)
    GameTooltip_AddColoredLine(GameTooltip, MAP_PIN_REMOVE, GREEN_FONT_COLOR)
    GameTooltip:Show()
end

function WaypointLocationPinMixin:OnMouseLeave()
    GameTooltip:Hide()
end

-- (the canvas's OnPinMouseUp, then the pin's OnClick and OnMouseClickAction)
local function OnWaypointPinMouseUp(_, button, upInside)
    if button == "LeftButton" and upInside then
        world.superTrackingWaypoint = not world.superTrackingWaypoint
    end
end

templates.WaypointLocationPinTemplate = function(frame)
    Mixin(frame, WaypointLocationPinMixin)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", frame.OnMouseEnter)
    frame:SetScript("OnLeave", frame.OnMouseLeave)
    frame:SetScript("OnMouseUp", OnWaypointPinMouseUp)
end

-- Puts the mouse on Blizzard's map pin, on the open map: the pin gets a rect around it
-- (pins have none here otherwise), and its OnEnter runs.
function world:HoverMapPin()
    local pin = assert(WorldMapFrame:EnumeratePinsByTemplate("WaypointLocationPinTemplate")(), "no map pin")
    pin:SetSize(30, 30)
    pin:SetFrameLevel(2000) -- (over the canvas, as its pin frame levels)
    pin:ClearAllPoints()
    pin:SetPoint("CENTER", UIParent, "BOTTOMLEFT", 500, 400)
    self.mouse = { x = 500, y = 400 }
    pin:RunScript("OnEnter")
    return pin
end

do
    local provider = CreateFromMixins(MapCanvasDataProviderMixin)
    function provider:RemoveAllData()
        self:GetMap():RemoveAllPinsByTemplate("WaypointLocationPinTemplate")
    end
    function provider:RefreshAllData()
        self:RemoveAllData()
        local waypoint = world.waypoint
        if waypoint and waypoint.uiMapID == self:GetMap():GetMapID() then
            self:GetMap()
                :AcquirePin("WaypointLocationPinTemplate")
                :SetPosition(waypoint.position.x, waypoint.position.y)
        end
    end
    WorldMapFrame:AddDataProvider(provider)
    local events = CreateFrame("Frame")
    events:RegisterEvent("USER_WAYPOINT_UPDATED")
    events:SetScript("OnEvent", function()
        if WorldMapFrame:IsShown() then
            provider:RefreshAllData()
        end
    end)
end

-- Blizzard's own click: into the map under the cursor.
function WorldMapFrame:NavigateToCursor()
    local x, y = self.ScrollContainer:GetNormalizedCursorPosition()
    local info = C_Map.GetMapInfoAtPosition(self.mapID, x, y)
    if info and info.mapID ~= self.mapID then
        self:SetMapID(info.mapID)
        return true
    end
    return false
end

function WorldMapFrame:NavigateToParentMap()
    local parent = MAPS[self.mapID].parentMapID
    if parent ~= 0 then
        self:SetMapID(parent)
    end
end

function WorldMapFrame:GetCanvas()
    return self.ScrollContainer.Child
end

function WorldMapFrame:GetCanvasContainer()
    return self.ScrollContainer
end

-- WorldMapMixin's panel: windowed ("minimized") on the left like other panels, or
-- maximized at the top of the screen, outside the panel layout. Its title bar is
-- on its border, the maximize button at the title bar's right end.
RegisterUIPanel(WorldMapFrame, { area = "left", maximizePoint = "TOP" })
WorldMapFrame.BorderFrame = CreateFrame("Frame", nil, WorldMapFrame, "PortraitFrameTemplate")
WorldMapFrame.BorderFrame.MaximizeMinimizeFrame = CreateFrame("Frame", nil, WorldMapFrame.BorderFrame)
WorldMapFrame.BorderFrame.MaximizeMinimizeFrame:SetSize(24, 24)
WorldMapFrame.isMaximized = false

function WorldMapFrame:IsMaximized()
    return self.isMaximized
end

function WorldMapFrame:Maximize()
    self.isMaximized = true
    UpdateUIPanelPositions(self) -- UpdateMaximizedSize
    MaximizeUIPanel(self) -- SynchronizeDisplayState
end

function WorldMapFrame:Minimize()
    self.isMaximized = false
    UpdateUIPanelPositions(self)
    RestoreUIPanelArea(self) -- SynchronizeDisplayState
end

WorldMapFrame:SetScript("OnShow", function(self)
    if self.isMaximized then
        MaximizeUIPanel(self) -- SynchronizeDisplayState
    end
    self:RefreshDetailLayers()
    for provider in pairs(self.dataProviders) do
        provider:RefreshAllData(true)
    end
    for provider in pairs(self.dataProviders) do
        provider:OnShow()
    end
end)

WorldMapFrame:SetScript("OnHide", function(self)
    for provider in pairs(self.dataProviders) do
        provider:OnHide()
    end
end)

-- The encyclopedia's pins on the world map.
templates.ForeverEnhancedEncyclopediaPinTemplate = function(frame)
    Mixin(frame, ForeverEnhanced:GetFeature("interface", "encyclopedia").Places.PinMixin)
end

client.MapClamp = MapClamp
client.frameLevels = frameLevels
client.explorationPin = explorationPin
client.detailLayer = detailLayer
