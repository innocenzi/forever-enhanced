-- The hidden results' window: a window over the settings panel (opened by
-- the button beside the palette's checkbox) listing the results the player
-- hid (hidden.lua), the last hidden first, each drawn as the palette drew it
-- with the plugin it came from on its right, and a button to show it again.
-- Restore all, under the list, shows them all again once confirmed. Past
-- ROWS rows the list scrolls with the mouse wheel. It closes with Escape and
-- with the settings panel, and moves like the other windows
-- (interface.windows).

local _, ns = ...

local L = ns.L

local Palette = ns:GetFeature("interface", "palette")
local EntryRows = ns.EntryRows

local Editor = {}
Palette.Editor = Editor

local FRAME_NAME = "ForeverEnhancedPaletteHiddenEditor" -- UISpecialFrames needs a name
local WIDTH = 380
local MARGIN = 12 -- between the window's edges and its content
local HINT_LEFT = 66 -- right of the portrait
local PORTRAIT_BOTTOM = 58
-- The palette's rows.
local ROW_HEIGHT = 36
local ICON_SIZE = 24
local ICON_X = 6
local ROWS = 8
local LIST_PADDING = 6
local THUMB_WIDTH = 4
local THUMB_MIN_HEIGHT = 16
local BUTTON_HEIGHT = 22
local BUTTON_GAP = 8 -- between the list and Restore all

local frame
local offset = 0

local function OnRemoveEnter(button)
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["interface.palette.hidden.restore"])
    GameTooltip:Show()
end

local function CreateRow(index)
    local row = CreateFrame("Frame", nil, frame.List)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", LIST_PADDING, -LIST_PADDING - (index - 1) * ROW_HEIGHT)
    row:SetPoint("RIGHT", -LIST_PADDING - THUMB_WIDTH, 0)
    if index % 2 == 0 then
        local stripe = row:CreateTexture(nil, "BACKGROUND")
        stripe:SetColorTexture(1, 1, 1, 0.04)
        stripe:SetAllPoints()
    end

    -- Blizzard's click binding delete button.
    row.Remove = CreateFrame("Button", nil, row, "UIMenuButtonStretchTemplate")
    row.Remove:SetSize(24, 22)
    row.Remove:SetPoint("RIGHT", -2, 0)
    local icon = row.Remove:CreateTexture(nil, "ARTWORK")
    icon:SetAtlas("groupfinder-icon-redx", true)
    icon:SetPoint("CENTER")
    row.Remove:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    row.Remove:SetScript("OnClick", function()
        GameTooltip_Hide()
        Palette.Hidden:Remove(row.key)
    end)
    row.Remove:SetScript("OnEnter", OnRemoveEnter)
    row.Remove:SetScript("OnLeave", GameTooltip_Hide)

    -- The result, as the palette drew it: nothing to click.
    row.Entry = EntryRows:CreateEntryRow(row, ICON_SIZE, ICON_X)
    row.Entry:SetPoint("TOPLEFT")
    row.Entry:SetPoint("BOTTOMLEFT")
    row.Entry:SetPoint("RIGHT", row.Remove, "LEFT", -6, 0)
    row.Entry:EnableMouse(false)

    frame.Rows[index] = row
    return row
end

-- Where the rows shown sit in the list, along its right edge.
local function DrawThumb(count, shown)
    if count <= shown then
        frame.Thumb:Hide()
        return
    end
    local track = shown * ROW_HEIGHT
    local height = math.max(THUMB_MIN_HEIGHT, track * shown / count)
    local top = (track - height) * offset / (count - shown)
    frame.Thumb:SetHeight(height)
    frame.Thumb:ClearAllPoints()
    frame.Thumb:SetPoint("TOPRIGHT", frame.List, "TOPRIGHT", -LIST_PADDING, -LIST_PADDING - top)
    frame.Thumb:Show()
end

-- What a row draws for a saved result: what the palette drew, and the
-- plugin it came from in place of its value.
local function RowData(saved)
    local data = CopyTable(saved)
    data.value = Palette.Hidden:GetPluginTitle(saved)
    data.valueColor = EntryRows.SUBTITLE_COLOR
    return data
end

local function Refresh()
    local items = Palette.Hidden:List()
    local shown = math.min(#items, ROWS)
    offset = math.max(0, math.min(offset, #items - shown))
    for index = 1, shown do
        local row = frame.Rows[index] or CreateRow(index)
        local saved = items[offset + index]
        row.key = saved.key
        EntryRows:Draw(row.Entry, RowData(saved))
        row:Show()
    end
    for index = shown + 1, #frame.Rows do
        frame.Rows[index]:Hide()
    end
    frame.Empty:SetShown(#items == 0)
    frame.RestoreAll:SetEnabled(#items > 0)
    DrawThumb(#items, shown)

    -- An empty list keeps a row's height, for its "empty" line.
    local listHeight = math.max(shown, 1) * ROW_HEIGHT + 2 * LIST_PADDING
    frame.List:SetHeight(listHeight)
    frame:SetHeight(frame.listTop + listHeight + BUTTON_GAP + BUTTON_HEIGHT + MARGIN)
end

local function ConfirmRestoreAll()
    StaticPopup_ShowCustomGenericConfirmation({
        text = L["interface.palette.hidden.restoreAllConfirm"],
        callback = function()
            Palette.Hidden:Clear()
        end,
    })
end

local function Create()
    frame = CreateFrame("Frame", FRAME_NAME, SettingsPanel, "PortraitFrameTemplate")
    frame:Hide()
    frame:SetWidth(WIDTH)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetTitle(L["interface.palette.hidden"])
    frame:SetPortraitToClassIcon(select(2, UnitClass("player")))
    table.insert(UISpecialFrames, FRAME_NAME)

    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", HINT_LEFT, -32)
    hint:SetWidth(WIDTH - HINT_LEFT - 16)
    hint:SetJustifyH("LEFT")
    hint:SetText(L["interface.palette.hidden.hint"])
    frame.listTop = math.max(PORTRAIT_BOTTOM, 32 + hint:GetStringHeight()) + 10

    -- Blizzard's click binding list.
    frame.List = CreateFrame("Frame", nil, frame, "TooltipBackdropTemplate")
    frame.List:SetPoint("TOPLEFT", MARGIN, -frame.listTop)
    frame.List:SetPoint("RIGHT", -MARGIN, 0)
    frame.List:SetBackdropBorderColor(0.4, 0.4, 0.4)
    frame.List:SetBackdropColor(0, 0, 0)
    frame.List:EnableMouseWheel(true)
    frame.List:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta
        Refresh()
    end)

    frame.Empty = frame.List:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetText(L["interface.palette.hidden.empty"])

    frame.Thumb = frame.List:CreateTexture(nil, "OVERLAY")
    frame.Thumb:SetColorTexture(1, 1, 1, 0.3)
    frame.Thumb:SetWidth(THUMB_WIDTH)

    frame.RestoreAll = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.RestoreAll:SetHeight(BUTTON_HEIGHT)
    frame.RestoreAll:SetText(L["interface.palette.hidden.restoreAll"])
    frame.RestoreAll:FitToText()
    frame.RestoreAll:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
    frame.RestoreAll:SetScript("OnClick", ConfirmRestoreAll)

    frame.Rows = {}
    frame:SetScript("OnShow", function()
        offset = 0
        Refresh()
    end)
    ns:GetFeature("interface", "windows"):AddWindow(frame)
end

function Editor:Toggle()
    if not frame then
        Create()
    end
    frame:SetShown(not frame:IsShown())
end

function Editor:Hide()
    if frame then
        frame:Hide()
    end
end

-- Redraws the window if it's open: the list changed (a result hidden from
-- the palette, or shown again here).
function Editor:Refresh()
    if frame and frame:IsShown() then
        Refresh()
    end
end
