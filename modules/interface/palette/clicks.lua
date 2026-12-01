-- Mouse clicks on results: a Left Click runs what Enter would, a Right
-- Click lists the result's actions.
--
-- Our own code (`run`) runs from the row's click. A spell, an item or a
-- click of a frame can't (it would run tainted, or be refused): while the
-- mouse is over a result whose Enter does one of those, a secure button is
-- laid over its row (SecureActionButtonTemplate, its attributes set to that
-- action), so the click is the player's own on it and the game does it, as
-- the encyclopedia's quest log button does (actions/questlog.lua). A mouse
-- click on a secure button acts on its release. The secure button is
-- UIParent's (a protected child would make the palette protected), and laid
-- only out of combat, when the palette is open anyway. A key binding can't
-- be run from a click at all: its row is picked and Enter's key cap in the
-- footer lights up.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")
local Window = Palette.Window

local Clicks = {}
Palette.Clicks = Clicks

-- What each kind of action sets on the secure button, for the left button only.
local SECURE = {
    spell = { type = "spell", attribute = "spell" },
    item = { type = "item", attribute = "item" },
    clickButton = { type = "click", attribute = "clickbutton" },
    click = { type = "click", attribute = "clickbutton" },
}
local ABOVE_ROW = 5

local overlay

-- The secure button's value for `action`: a named button's frame for `click`.
local function SecureValue(action, kind)
    if kind == "click" then
        return _G[action.click]
    end
    return action[kind]
end

-- Whether a click on the result runs `action` through the secure button.
function Clicks:IsSecure(action)
    local kind = action and ns:GetPaletteActionKind(action)
    return kind ~= nil and SECURE[kind] ~= nil and SecureValue(action, kind) ~= nil
end

local function OnEnter(self)
    local row = self.row
    if row then
        row:LockHighlight()
        local result = row.entry and row.entry.result
        if result and result.OnEnter then
            securecallfunction(result.OnEnter, row)
        end
    end
end

local function OnLeave()
    GameTooltip_Hide()
    Clicks:Hide()
end

-- After the game ran Enter's action (left), or for the actions (right).
local function PostClick(self, button)
    local row, action = self.row, self.action
    Clicks:Hide()
    if not row or not row.entry then
        return
    end
    if button == "RightButton" then
        Window:OnRowRightClick(row)
    else
        Window:OnSecureClick(row.entry, action)
    end
end

local function Create()
    overlay = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    overlay:Hide()
    overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    overlay:SetScript("OnEnter", OnEnter)
    overlay:SetScript("OnLeave", OnLeave)
    overlay:SetScript("PostClick", PostClick)
    overlay:EnableMouseWheel(true)
    overlay:SetScript("OnMouseWheel", function(_, delta)
        Clicks:Hide()
        Window:OnMouseWheel(delta)
    end)
end

-- Lays the secure button over `row`, set to `action` (Enter's on its
-- result), when a click must go through it; else takes it away.
function Clicks:Place(row, action)
    if InCombatLockdown() or not self:IsSecure(action) then
        self:Hide()
        return
    end
    if not overlay then
        Create()
    end
    local kind = ns:GetPaletteActionKind(action)
    overlay:SetAttribute("type1", SECURE[kind].type)
    overlay:SetAttribute(SECURE[kind].attribute .. "1", SecureValue(action, kind))
    overlay.row, overlay.action = row, action
    overlay:ClearAllPoints()
    overlay:SetAllPoints(row)
    overlay:SetFrameStrata(row:GetFrameStrata())
    overlay:SetFrameLevel(row:GetFrameLevel() + ABOVE_ROW)
    overlay:Show()
    OnEnter(overlay)
end

-- Takes the secure button away (out of combat only: it's only laid then).
function Clicks:Hide()
    if not overlay or InCombatLockdown() then
        return
    end
    if overlay.row then
        overlay.row:UnlockHighlight()
    end
    overlay.row, overlay.action = nil, nil
    for _, secure in pairs(SECURE) do
        overlay:SetAttribute(secure.attribute .. "1", nil)
    end
    overlay:SetAttribute("type1", nil)
    overlay:Hide()
    overlay:ClearAllPoints()
end

-- The secure button, while laid (for tests).
function Clicks:GetOverlay()
    return overlay and overlay:IsShown() and overlay or nil
end
