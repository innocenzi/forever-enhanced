-- The dungeon's map over Blizzard's world map: shown when the map opens on the
-- player's own map (the zone around the entrance, which is what the client shows
-- inside an instance) while they're in an instance we have a map for. Browsing to
-- another map hides it, and so does a right click (the zone map, as a right click
-- goes up on Blizzard's), until the map is opened again.
--
-- TAINT: a frame of ours, WorldMapFrame's child, over its scroll container and above
-- every pin (as map.seamless's view). A data provider tells us when Blizzard's map
-- shows, hides and changes (the canvas calls it from its own code); we read the map
-- ID and write nothing. Clicks and the wheel stop on our frame.

local _, ns = ...

local DungeonMaps = ns:GetFeature("map", "dungeons")
local Dungeons = ns.Dungeons

local WorldMap = {}
DungeonMaps.WorldMap = WorldMap

-- Above Blizzard's pins (at most 9000), as map.seamless's view.
local LEVEL = 9100
local TITLE_OFFSET = -12
local HINT_OFFSET = 10

local installed = false
local frame, view, title, hint
-- Hidden by a right click, until the map is opened again.
local dismissed = false
-- Blizzard's controls raised over the frame while it shows -> their own strata.
local raised = {}

-- Blizzard's map controls in the map's own strata (the quest log's toggle, the
-- coordinates panel), raised over the frame while it shows, put back after. (Their
-- strata is no Lua value of Blizzard's code: changing it taints nothing.)
local function RaiseControls()
    local map = WorldMapFrame
    local controls = { map.SidePanelToggle }
    for _, overlay in ipairs(map.overlayFrames or {}) do
        if overlay.CursorCoords then
            table.insert(controls, overlay)
        end
    end
    for _, control in ipairs(controls) do
        if not raised[control] then
            raised[control] = control:GetFrameStrata()
            control:SetFrameStrata("HIGH")
        end
    end
end

local function LowerControls()
    for control, strata in pairs(raised) do
        control:SetFrameStrata(strata)
    end
    wipe(raised)
end

local function Floors()
    local store = DungeonMaps:GetCharacterStore()
    store.floors = store.floors or {}
    return store.floors
end

-- The instance whose map belongs over Blizzard's now, or nil.
local function InstanceToShow()
    if dismissed or not DungeonMaps:IsActive() or not WorldMapFrame:IsShown() then
        return nil
    end
    local instanceID = Dungeons:GetCurrent()
    if not instanceID or not Dungeons:HasMap(instanceID) then
        return nil
    end
    -- (only over the map the client opens in there: not over one the player browsed to)
    if WorldMapFrame:GetMapID() ~= MapUtil.GetDisplayableMapForPlayer() then
        return nil
    end
    return instanceID
end

local function Refresh()
    local instanceID = InstanceToShow()
    if not instanceID then
        if frame:IsShown() then
            frame:Hide()
            LowerControls()
        end
        return
    end
    if view:GetInstance() ~= instanceID or not frame:IsShown() then
        view:SetInstance(instanceID, Floors()[instanceID])
        title:SetText(Dungeons:GetName(instanceID))
        hint:SetText(ns.L["map.dungeons.hint"])
    end
    frame:Show()
    RaiseControls()
end

local provider = CreateFromMixins(MapCanvasDataProviderMixin)

function provider:OnShow()
    dismissed = false
    Refresh()
end

function provider:OnHide()
    Refresh()
end

function provider:OnMapChanged()
    Refresh()
end

local listener = ns:CreateEventListener({
    PLAYER_ENTERING_WORLD = Refresh,
    ZONE_CHANGED_NEW_AREA = Refresh,
})

local function Install()
    installed = true
    local map = WorldMapFrame
    frame = CreateFrame("Frame", nil, map)
    frame:SetPoint("TOPLEFT", map.ScrollContainer, "TOPLEFT")
    frame:SetPoint("BOTTOMRIGHT", map.ScrollContainer, "BOTTOMRIGHT")
    frame:SetFrameLevel(LEVEL)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    -- (the wheel stops here: it would zoom Blizzard's map underneath)
    frame:SetScript("OnMouseWheel", function() end)
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            dismissed = true
            Refresh()
        end
    end)
    frame:Hide()
    local backdrop = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    backdrop:SetAllPoints()
    backdrop:SetColorTexture(0, 0, 0, 1)
    view = Dungeons:CreateView(frame, {
        OnFloorChanged = function(instanceID, floor)
            Floors()[instanceID] = floor
        end,
        OnBossClick = function(boss)
            -- (the encyclopedia loads after this file: asked for when clicked)
            ns:GetFeature("interface", "encyclopedia"):Open("npc", boss.npcs[1])
        end,
    })
    view.frame:SetAllPoints()
    local labels = CreateFrame("Frame", nil, frame)
    labels:SetAllPoints()
    labels:SetFrameLevel(view.frame:GetFrameLevel() + 20)
    title = labels:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("TOP", 0, TITLE_OFFSET)
    hint = labels:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", 0, HINT_OFFSET)
end

function WorldMap:Enable()
    if not installed then
        Install()
    end
    WorldMapFrame:AddDataProvider(provider)
    listener:Start()
    Refresh()
end

function WorldMap:Disable()
    listener:Stop()
    WorldMapFrame:RemoveDataProvider(provider)
    Refresh()
end

-- For the tests: the frame over the map (nil before the first enable) and its view.
function WorldMap:GetFrame()
    return frame, view
end
