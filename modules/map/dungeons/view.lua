-- The map widget: one floor of an instance, its art fitted to the widget's frame and
-- centered, a dropdown to pick the floor when there are several (Blizzard's, in its top
-- left corner), the bosses of that floor as pins, each the boss's face (its display in
-- the data; a skull without one), and where players arrive on it (the data's arrivals)
-- as the game's own mark of a dungeon's or a raid's entrance, under the bosses' pins.
--
--   local view = Dungeons.View:Create(parent, callbacks)
--   view.frame                       the widget's frame: the owner sizes and anchors it
--   view:SetInstance(id[, floor])    shows an instance (nil: nothing), on a floor (1)
--   view:SetFloor(floor)
--   view:GetInstance(), view:GetFloor()
--   view:GetPins()                   the pins shown (pin.boss: the data's entry)
--   view:GetEntrancePins()           the entrances shown (pin.place: the data's arrival)
--
-- callbacks (all optional):
--   OnFloorChanged(instanceID, floor)  the player picked a floor
--   OnBossClick(boss, instanceID)      a pin's left click
--
-- The art is Cataclysm Classic's dungeon map tiles, by file ID (data.lua): a floor's
-- tiles are squares laid row by row, the last row and column running past the art's
-- own size, clipped. A dungeon Cataclysm Classic has no map of has either a drawn map,
-- a texture of the addon's own (media/, named instead of a file ID), or the client's
-- minimap of it: tiles too, but the floor starts `left`, `top` pixels into its first
-- tile, and has no tile (0) where the minimap has none.

local _, ns = ...

local Dungeons = ns:GetFeature("map", "dungeons")

local View = {}
Dungeons.View = View

local PIN_SIZE = 30
local PIN_ICON_SIZE = 22
local ENTRANCE_SIZE = 24
-- The game's marks of an instance's entrance on the world map (its atlases, in Forever's
-- UiTextureAtlasMember; unmeasured in game).
local ENTRANCE_ATLAS = { dungeon = "dungeon", raid = "raid" }
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local DROPDOWN_WIDTH = 190
local DROPDOWN_OFFSET = 8
local MEDIA = "Interface\\AddOns\\ForeverEnhanced\\modules\\map\\dungeons\\media\\"

local Methods = {}
Methods.__index = Methods

local function Floor(view)
    local instance = view.instanceID and Dungeons:GetInstance(view.instanceID)
    return instance and instance.floors[view.floor], instance
end

-- The art fitted to the frame, and the pins put where their bosses are on it.
local function Layout(view)
    local floor = Floor(view)
    local width, height = view.frame:GetSize()
    if not floor or width <= 0 or height <= 0 then
        return
    end
    local scale = math.min(width / floor.width, height / floor.height)
    view.clip:SetSize(floor.width * scale, floor.height * scale)
    view.canvas:SetScale(scale)
    local function Place(pin, place)
        pin:SetPoint("CENTER", view.clip, "TOPLEFT", place.x * floor.width * scale, -place.y * floor.height * scale)
    end
    for _, pin in ipairs(view.pins) do
        if pin:IsShown() then
            Place(pin, pin.boss)
        end
    end
    for _, pin in ipairs(view.entrancePins) do
        if pin:IsShown() then
            Place(pin, pin.place)
        end
    end
end

local function ShowTooltip(pin)
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:SetText(Dungeons:GetBossName(pin.boss), HIGHLIGHT_FONT_COLOR:GetRGB())
    GameTooltip:Show()
end

local function CreatePin(view)
    local pin = CreateFrame("Button", nil, view.pinFrame)
    pin:SetSize(PIN_SIZE, PIN_SIZE)
    ns.EntryRows:CreateFramedIcon(pin, PIN_ICON_SIZE)
    pin:SetScript("OnEnter", ShowTooltip)
    pin:SetScript("OnLeave", GameTooltip_Hide)
    pin:SetScript("OnClick", function(self)
        if view.callbacks.OnBossClick then
            view.callbacks.OnBossClick(self.boss, view.instanceID)
        end
    end)
    return pin
end

local function ShowEntranceTooltip(pin)
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.L["map.dungeons.entrance"], HIGHLIGHT_FONT_COLOR:GetRGB())
    GameTooltip:Show()
end

-- An entrance's mark: under the bosses' pins, so a boss by the door keeps its click.
local function CreateEntrancePin(view)
    local pin = CreateFrame("Frame", nil, view.entranceFrame)
    pin:SetSize(ENTRANCE_SIZE, ENTRANCE_SIZE)
    pin.Icon = pin:CreateTexture(nil, "ARTWORK")
    pin.Icon:SetAllPoints()
    pin:EnableMouse(true)
    pin:SetScript("OnEnter", ShowEntranceTooltip)
    pin:SetScript("OnLeave", GameTooltip_Hide)
    return pin
end

-- A pin's icon, in the ring (as the game's map pins): the boss's face, a skull for one
-- the data has no display of.
local function DrawPin(pin, boss)
    ns.EntryRows:SetIconFrame(pin, true, false)
    ns.EntryRows:SetRound(pin.Icon, true)
    if boss.display then
        SetPortraitTextureFromCreatureDisplayID(pin.Icon, boss.display)
        ns.EntryRows:SetMark(pin, nil, nil)
    else
        pin.Icon:SetTexture(nil)
        ns.EntryRows:SetMark(pin, nil, SKULL)
    end
end

-- A floor's name: the game's own when it has one (a global string, "Detention Block",
-- or the area it is), else ours for a drawn level, else its number.
local function FloorName(instance, floor)
    local data = instance.floors[floor]
    local name = data.name and _G[data.name] or data.area and C_Map.GetAreaInfo(data.area)
    if not name and data.label then
        name = ns.L["map.dungeons.levels." .. data.label]
    end
    return name or ns.L["map.dungeons.floor"]:format(floor)
end

local function Draw(view)
    local floor, instance = Floor(view)
    view.clip:SetShown(floor ~= nil)
    view.pinFrame:SetShown(floor ~= nil)
    view.entranceFrame:SetShown(floor ~= nil)
    view.dropdown:SetShown(instance ~= nil and #instance.floors > 1)
    for _, pin in ipairs(view.pins) do
        pin:Hide()
    end
    for _, pin in ipairs(view.entrancePins) do
        pin:Hide()
    end
    if not floor then
        for _, tile in ipairs(view.tiles) do
            tile:Hide()
        end
        return
    end
    view.canvas:SetSize(floor.width, floor.height)
    local left, top = floor.left or 0, floor.top or 0
    local columns = math.ceil((floor.width + left) / floor.tile)
    for index, fileID in ipairs(floor.tiles) do
        local tile = view.tiles[index]
        if not tile then
            tile = view.canvas:CreateTexture(nil, "ARTWORK")
            view.tiles[index] = tile
        end
        tile:SetSize(floor.tile, floor.tile)
        tile:ClearAllPoints()
        tile:SetPoint(
            "TOPLEFT",
            ((index - 1) % columns) * floor.tile - left,
            top - math.floor((index - 1) / columns) * floor.tile
        )
        tile:SetTexture(type(fileID) == "string" and MEDIA .. fileID or fileID)
        tile:SetShown(fileID ~= 0)
    end
    for index = #floor.tiles + 1, #view.tiles do
        view.tiles[index]:Hide()
    end
    local used = 0
    for _, boss in ipairs(instance.bosses) do
        if boss.floor == view.floor then
            used = used + 1
            local pin = view.pins[used]
            if not pin then
                pin = CreatePin(view)
                view.pins[used] = pin
            end
            pin.boss = boss
            DrawPin(pin, boss)
            pin:Show()
        end
    end
    used = 0
    for _, arrival in ipairs(instance.arrivals or {}) do
        if arrival.floor == view.floor then
            used = used + 1
            local pin = view.entrancePins[used]
            if not pin then
                pin = CreateEntrancePin(view)
                view.entrancePins[used] = pin
            end
            pin.place = arrival
            pin.Icon:SetAtlas(instance.raid and ENTRANCE_ATLAS.raid or ENTRANCE_ATLAS.dungeon)
            pin:Show()
        end
    end
    view.dropdown:OverrideText(FloorName(instance, view.floor))
    Layout(view)
end

function Methods:SetInstance(instanceID, floor)
    local instance = instanceID and Dungeons:GetInstance(instanceID)
    self.instanceID = instance and instanceID or nil
    self.floor = instance and instance.floors[floor or 1] and (floor or 1) or 1
    Draw(self)
end

function Methods:SetFloor(floor)
    local _, instance = Floor(self)
    if instance and instance.floors[floor] and floor ~= self.floor then
        self.floor = floor
        Draw(self)
    end
end

function Methods:GetInstance()
    return self.instanceID
end

function Methods:GetFloor()
    return self.floor
end

function Methods:GetPins()
    local shown = {}
    for _, pin in ipairs(self.pins) do
        if pin:IsShown() then
            table.insert(shown, pin)
        end
    end
    return shown
end

function Methods:GetEntrancePins()
    local shown = {}
    for _, pin in ipairs(self.entrancePins) do
        if pin:IsShown() then
            table.insert(shown, pin)
        end
    end
    return shown
end

-- The floors, as radios.
local function GenerateFloorMenu(view, root)
    local _, instance = Floor(view)
    for floor = 1, instance and #instance.floors or 0 do
        root:CreateRadio(FloorName(instance, floor), function()
            return view.floor == floor
        end, function()
            if floor ~= view.floor then
                view:SetFloor(floor)
                if view.callbacks.OnFloorChanged then
                    view.callbacks.OnFloorChanged(view.instanceID, floor)
                end
            end
        end)
    end
end

function View:Create(parent, callbacks)
    local view =
        setmetatable({ callbacks = callbacks or {}, tiles = {}, pins = {}, entrancePins = {}, floor = 1 }, Methods)
    local frame = CreateFrame("Frame", nil, parent)
    view.frame = frame
    view.clip = CreateFrame("Frame", nil, frame)
    view.clip:SetPoint("CENTER")
    view.clip:SetClipsChildren(true)
    view.clip:Hide()
    view.canvas = CreateFrame("Frame", nil, view.clip)
    view.canvas:SetPoint("TOPLEFT")
    -- (over the art, at their own size whatever the art's scale: the entrances, then
    -- the bosses over them)
    view.entranceFrame = CreateFrame("Frame", nil, frame)
    view.entranceFrame:SetAllPoints()
    view.entranceFrame:SetFrameLevel(view.clip:GetFrameLevel() + 3)
    view.entranceFrame:Hide()
    view.pinFrame = CreateFrame("Frame", nil, frame)
    view.pinFrame:SetAllPoints()
    view.pinFrame:SetFrameLevel(view.clip:GetFrameLevel() + 5)
    view.pinFrame:Hide()
    view.dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    view.dropdown:SetWidth(DROPDOWN_WIDTH)
    view.dropdown:SetPoint("TOPLEFT", DROPDOWN_OFFSET, -DROPDOWN_OFFSET)
    view.dropdown:SetFrameLevel(view.pinFrame:GetFrameLevel() + 5)
    view.dropdown:SetupMenu(function(_, root)
        GenerateFloorMenu(view, root)
    end)
    view.dropdown:Hide()
    frame:SetScript("OnSizeChanged", function()
        Layout(view)
    end)
    return view
end
