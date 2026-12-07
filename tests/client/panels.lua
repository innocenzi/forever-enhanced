-- The fake client's UI panels: the panel manager, Blizzard's panels, dragging windows.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local FindFrame = client.FindFrame

-- UI panels. The panel manager does nothing in combat (CheckProtectedFunctionsAllowed).
-- Every re-layout re-anchors each open panel (ignoring where the player put it),
-- the one being shown included, before it is shown.
UIPanelWindows = {}
UISpecialFrames = {}
world.PANEL_ANCHOR = { "TOPLEFT", "TOPLEFT", 16, -116 }

function RegisterUIPanel(frame, attributes)
    UIPanelWindows[assert(frame.name, "UI panels need a name")] = attributes
end

function UpdateUIPanelPositions(shownFrame)
    local point, relativePoint, x, y = unpack(world.PANEL_ANCHOR)
    for name, attributes in pairs(UIPanelWindows) do
        local frame = _G[name]
        local laidOut = frame and attributes.area ~= "full" and frame ~= world.maximizedPanel
        if laidOut and (frame:IsShown() or frame == shownFrame) then
            frame:ClearAllPoints()
            frame:SetPoint(point, UIParent, relativePoint, x, y)
        end
    end
end

-- Shows "Interface action failed because of an AddOn" in chat, once per session
-- (ChatFrameUtilOverrides.lua); not modelled beyond the call.
function DisplayInterfaceActionBlockedMessage() end

-- In combat the panel manager refuses addon code and shows the blocked message
-- (CheckProtectedFunctionsAllowed in UIParentPanelManager.lua).
function ShowUIPanel(frame)
    if world.inCombat then
        DisplayInterfaceActionBlockedMessage()
        return
    end
    UpdateUIPanelPositions(frame)
    frame:Show()
end

function HideUIPanel(frame)
    if world.inCombat then
        DisplayInterfaceActionBlockedMessage()
        return
    end
    frame:Hide()
    UpdateUIPanelPositions()
end

-- The World Map's one-off flow: maximized, it leaves the panel layout for its
-- maximizePoint; restored, it is a panel of its area again.
function MaximizeUIPanel(frame)
    world.maximizedPanel = frame
    frame:ClearAllPoints()
    frame:SetPoint(UIPanelWindows[frame:GetName()].maximizePoint)
end

function RestoreUIPanelArea(frame)
    world.maximizedPanel = nil
    UpdateUIPanelPositions(frame)
end

-- A few UI panels: CharacterFrame (left), CinematicFrame (full screen), LootFrame (Edit Mode).
for _, panel in ipairs({ { "CharacterFrame", "left" }, { "CinematicFrame", "full" }, { "LootFrame", "left" } }) do
    local name, area = panel[1], panel[2]
    local frame = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
    frame.shown = false
    RegisterUIPanel(frame, { area = area })
end

for _, name in ipairs({ "MerchantFrame", "MailFrame", "TradeFrame" }) do
    _G[name] = CreateFrame("Frame")
    _G[name].shown = false
end

-- Our drag handle on the frame's title bar, if one was ever created.
function world:TitleHandle(frame)
    return FindFrame(function(candidate)
        return candidate.parent == frame and candidate.scripts.OnDragStart ~= nil
    end)
end

-- Whether the player sees a drag handle on the frame's title bar.
function world:HasTitleHandle(frame)
    local handle = self:TitleHandle(frame)
    return handle ~= nil and handle.shown and frame:IsShown()
end

-- The player drags the frame's title bar and drops the frame at (x, y) from
-- UIParent's bottom left. Nothing happens without a visible handle.
function world:DragTitle(frame, x, y)
    if not self:HasTitleHandle(frame) then
        return
    end
    local handle = self:TitleHandle(frame)
    self.dropAt = { x = x, y = y }
    handle:RunScript("OnDragStart", "LeftButton")
    handle:RunScript("OnDragStop")
end

function world:ShiftRightClickTitle(frame)
    local handle = assert(self:TitleHandle(frame), "no title handle")
    self.shift = true
    handle:RunScript("OnClick", "RightButton")
    self.shift = false
end

-- Where the frame stands on screen: "left,bottom".
function world:Position(frame)
    local left, bottom = frame:GetBottomLeftCorner()
    return ("%s,%s"):format(left, bottom)
end

-- Blizzard_AddOnList, loaded with the UI: the game menu's AddOns button shows it.
AddonList = CreateFrame("Frame", "AddonList")
AddonList:Hide()
