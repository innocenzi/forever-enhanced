-- The picked result's actions: the palette key pressed again (or a Right
-- Click on a result) lists what can be done with it, its own actions then
-- those other features add for what it is (ns:AddPaletteAction), then Hide
-- (hidden.lua), the first picked (or the value chosen, for a dropdown's
-- choices). It opens beside the picked result's row, titled with the
-- result's name. A result with Enter's action alone lists it too: the
-- palette key does the same on every result.
--
-- Up, Down, the mouse wheel and a click pick (the mouse over an action only
-- lights it), Enter runs the picked one through the palette's Enter
-- override (window.lua: from the key press); the palette key again or
-- Escape closes the list, typing closes it and searches on. A value among
-- others (an option of a dropdown) has a check mark or its empty box before
-- its title; a slider's value changes with Left and Right.
--
-- The window owns the list's lifecycle (Show, Hide); the list tells it when
-- the picked action changes (Window:SyncOverride) or a value stepped
-- (Window:Refresh).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")
local Window = Palette.Window
local EntryRows = ns.EntryRows

local Actions = {}
Palette.Actions = Actions

-- Link to chat, which the palette adds to anything with a link: its id,
-- for a result naming it as Enter's (`primary`).
Actions.LINK = Palette:GetLocaleKey("actions.link")
-- Hide, the last action of a result the player can hide (Window:GetActions,
-- hidden.lua): its id.
Actions.HIDE = Palette:GetLocaleKey("actions.hide")

local WIDTH = 220
local ROW_HEIGHT = 22
-- The result's name, above its actions.
local TITLE_HEIGHT = 20
local ICON_SIZE = 16
local PADDING = 6
local MAX_ROWS = 12
-- Between the palette and the list.
local GAP = 2
local CHECK = "Interface\\Buttons\\UI-CheckBox-Check"
local BOX = "Interface\\Buttons\\UI-CheckBox-Up"
local STEP_KEYS = { LEFT = -1, RIGHT = 1 }

local frame
local rows = {}
-- The entry whose actions are listed, the actions, the picked one's index
-- and the first shown.
local entry, actions, selected, offset = nil, {}, 1, 0

-- A click picks the action (Enter runs it: a click can't reach the
-- bindings); the mouse over it only lights it, as over the results.
local function OnRowClick(row)
    Actions:Select(row.index)
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    local top = PADDING + TITLE_HEIGHT + (index - 1) * ROW_HEIGHT
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -top)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING, -top)
    row:SetHighlightTexture(EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    EntryRows:AddSelectedTexture(row)
    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(ICON_SIZE, ICON_SIZE)
    row.Icon:SetPoint("LEFT", row, "LEFT", 4, 0)
    row.Check = row:CreateTexture(nil, "OVERLAY")
    row.Check:SetAllPoints(row.Icon)
    row.Check:SetTexture(CHECK)
    row.Title = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Title:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0)
    row.Title:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.Title:SetJustifyH("LEFT")
    row.Title:SetWordWrap(false)
    row:SetScript("OnClick", OnRowClick)
    return row
end

local function Create()
    frame = CreateFrame("Frame", nil, Window.frame, "TooltipBackdropTemplate")
    frame:Hide()
    frame:SetWidth(WIDTH)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        Actions:Select(selected - delta)
    end)
    frame.Title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    frame.Title:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING + 4, -PADDING)
    frame.Title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING - 4, -PADDING)
    frame.Title:SetHeight(TITLE_HEIGHT)
    frame.Title:SetJustifyH("LEFT")
    frame.Title:SetWordWrap(false)
    for index = 1, MAX_ROWS do
        rows[index] = CreateRow(index)
    end
end

local function Draw()
    local shown = math.min(#actions, MAX_ROWS)
    for index, row in ipairs(rows) do
        local action = actions[offset + index]
        row:SetShown(action ~= nil)
        if action then
            row.index = offset + index
            row.Title:SetText(action.title or "")
            local checkable = action.checked ~= nil
            row.Icon:SetTexture(checkable and BOX or action.icon)
            row.Icon:SetShown(checkable or action.icon ~= nil)
            row.Check:SetShown(action.checked == true)
            row.Selected:SetShown(offset + index == selected)
        end
    end
    frame:SetHeight(TITLE_HEIGHT + shown * ROW_HEIGHT + PADDING * 2)
end

-- The first action checked (the value chosen), else the first.
local function DefaultIndex(found)
    for index, action in ipairs(found) do
        if action.checked == true then
            return index
        end
    end
    return 1
end

function Actions:IsShown()
    return frame ~= nil and frame:IsShown()
end

-- The entry whose actions are listed, while the list shows.
function Actions:GetEntry()
    return self:IsShown() and entry or nil
end

-- The picked action, and its index, while the list shows.
function Actions:GetSelected()
    if self:IsShown() then
        return actions[selected], selected
    end
end

function Actions:Select(index)
    if not self:IsShown() or #actions == 0 then
        return
    end
    selected = (index - 1) % #actions + 1
    if selected <= offset then
        offset = selected - 1
    elseif selected > offset + MAX_ROWS then
        offset = selected - MAX_ROWS
    end
    Draw()
    Window:SyncOverride()
end

-- Lists `found`, the actions of `shownEntry` (Window:GetActions), `index`
-- picked (default: the value chosen, else the first), its first action
-- level with `anchor` (the result's row), else at the palette's top: Enter's
-- alone too, so the palette key always does the same. Returns false, listing
-- nothing, when there are none.
function Actions:Show(shownEntry, found, index, anchor)
    if not shownEntry or #found == 0 then
        return false
    end
    if not frame then
        Create()
    end
    entry, actions, offset = shownEntry, found, 0
    frame.Title:SetText(shownEntry.result.title or "")
    frame:ClearAllPoints()
    if anchor then
        frame:SetPoint("TOPLEFT", anchor, "TOPRIGHT", Window.PADDING + GAP, PADDING + TITLE_HEIGHT)
    else
        frame:SetPoint("TOPLEFT", Window.frame, "TOPRIGHT", GAP, 0)
    end
    frame:Show()
    self:Select(index or DefaultIndex(found))
    return true
end

function Actions:Hide()
    if frame then
        frame:Hide()
    end
    entry, actions = nil, {}
end

-- The list's keys while it shows; returns whether it took the key.
function Actions:OnKeyDown(key)
    if key == "UP" or (key == "TAB" and IsShiftKeyDown()) then
        self:Select(selected - 1)
        return true
    elseif key == "DOWN" or key == "TAB" then
        self:Select(selected + 1)
        return true
    end
    local action = actions[selected]
    if STEP_KEYS[key] and action and action.OnStep then
        -- An error is reported, and the value stays.
        securecallfunction(action.OnStep, STEP_KEYS[key])
        Window:Refresh()
        return true
    end
    return false
end

-- The titles of the actions listed, and the picked one's index (for tests).
function Actions:GetTitles()
    local titles = {}
    for index, action in ipairs(actions) do
        titles[index] = action.title
    end
    return titles, self:IsShown() and selected or nil
end

-- Link to chat, among the actions of anything with a link (an item, a
-- quest): Enter opens the chat box (the game's OPENCHAT, from the key press:
-- opened from our code, it would run tainted), then the link goes in it.
ns:AddPaletteAction(Palette, {
    id = "link",
    order = 10,
    IsShown = function(subject)
        return type(subject.link) == "string"
    end,
    binding = "OPENCHAT",
    after = function(subject)
        ChatFrameUtil.InsertLink(subject.link)
    end,
})
