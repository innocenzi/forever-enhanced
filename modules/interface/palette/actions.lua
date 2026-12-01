-- The picked result's actions: the palette key pressed again (or a Right
-- Click on a result) lists what can be done with it, its own actions then
-- those other features add for what it is (ns:AddPaletteAction), beside the
-- palette, the first picked. Up and Down pick, Enter runs the picked one
-- through the palette's Enter override (window.lua: from the key press);
-- the palette key again or Escape closes the list, typing closes it and
-- searches on. A value among others (an option of a dropdown) has a check
-- mark or its empty box before its title; a slider's value changes with
-- Left and Right.
--
-- A result with no action but Enter's lists nothing: the palette key then
-- closes the palette, as without the list.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")
local EntryRows = ns.EntryRows

local Actions = {}
Palette.Actions = Actions

local WIDTH = 220
local ROW_HEIGHT = 22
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

local function Window()
    return Palette.Window
end

local function OnRowEnter(row)
    Actions:Select(row.index)
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    local top = PADDING + (index - 1) * ROW_HEIGHT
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
    row:SetScript("OnEnter", OnRowEnter)
    -- A click only picks: Enter runs it (a click can't reach the bindings).
    row:SetScript("OnClick", OnRowEnter)
    return row
end

local function Create()
    frame = CreateFrame("Frame", nil, Window().frame, "TooltipBackdropTemplate")
    frame:Hide()
    frame:SetWidth(WIDTH)
    frame:SetPoint("TOPLEFT", Window().frame, "TOPRIGHT", GAP, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        Actions:Select(selected - delta)
    end)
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
    frame:SetHeight(shown * ROW_HEIGHT + PADDING * 2)
end

function Actions:IsShown()
    return frame ~= nil and frame:IsShown()
end

-- The picked action, while the list shows.
function Actions:GetSelected()
    return self:IsShown() and actions[selected] or nil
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
    Window():SyncOverride()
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

-- Lists the picked result's actions, `index` picked (default the value
-- chosen, else the first). Returns false when it has none but Enter's.
function Actions:Show(index)
    local picked = Window():GetSelected()
    local found = picked and Window():GetActions(picked) or {}
    if #found <= 1 then
        return false
    end
    if not frame then
        Create()
    end
    entry, actions, offset = picked, found, 0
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

-- The palette key: lists the actions, or hides them. Returns false when
-- there is nothing to list (the palette closes instead).
function Actions:Toggle()
    if self:IsShown() then
        self:Hide()
        Window():SyncOverride()
        return true
    end
    return self:Show()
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
        Window():Refresh()
        return true
    end
    return false
end

-- The entry listed (Window:Refresh shows its actions again).
function Actions:GetEntry()
    return entry
end

-- The titles of the actions listed, and the picked one's index (for tests).
function Actions:GetTitles()
    local titles = {}
    for index, action in ipairs(actions) do
        titles[index] = action.title
    end
    return titles, self:IsShown() and selected or nil
end

-- Link in chat, among the actions of anything with a link (an item, a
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
