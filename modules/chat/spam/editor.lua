-- The list windows: one for the words, one for the players, each a window over
-- the settings panel (opened by the button beside its checkbox) with an edit
-- box to add to the list (Enter, or the Add button), then the list, the last
-- added first, each row with a button to remove it. Past ROWS rows the list
-- scrolls with the mouse wheel. A window closes with Escape and with the
-- settings panel, and moves like the other windows (interface.windows).

local _, ns = ...

local L = ns.L

local Spam = ns:GetFeature("chat", "spam")

local Editor = {}
Spam.Editor = Editor

local WIDTH = 340
local MARGIN = 12 -- between the window's edges and its content
local HINT_LEFT = 66 -- right of the portrait
local PORTRAIT_BOTTOM = 58
local INPUT_HEIGHT = 22
local ROW_HEIGHT = 24
local ROWS = 12
local LIST_PADDING = 6
local THUMB_WIDTH = 4
local THUMB_MIN_HEIGHT = 16

-- Each window: its frame's name (UISpecialFrames needs one), its list, and
-- once built its frame.
local editors = {
    words = { frameName = "ForeverEnhancedSpamWordsEditor", list = Spam.Words },
    players = { frameName = "ForeverEnhancedSpamPlayersEditor", list = Spam.Players },
}

local function Key(editor, suffix)
    return "chat.spam.editor." .. editor.id .. "." .. suffix
end

-- The list's texts, the last added first.
local function GetItems(editor)
    local saved = editor.list:Get()
    local items = {}
    for index = #saved, 1, -1 do
        table.insert(items, saved[index])
    end
    return items
end

local function CreateRow(editor, index)
    local frame = editor.frame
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
        editor.list:Remove(row.text)
        Editor:Refresh(editor.id)
    end)

    row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.Text:SetPoint("LEFT", 6, 0)
    row.Text:SetPoint("RIGHT", row.Remove, "LEFT", -6, 0)
    row.Text:SetJustifyH("LEFT")
    row.Text:SetWordWrap(false)

    frame.Rows[index] = row
    return row
end

-- Where the rows shown sit in the list, along its right edge.
local function DrawThumb(editor, count, shown)
    local frame = editor.frame
    if count <= shown then
        frame.Thumb:Hide()
        return
    end
    local track = shown * ROW_HEIGHT
    local height = math.max(THUMB_MIN_HEIGHT, track * shown / count)
    local top = (track - height) * editor.offset / (count - shown)
    frame.Thumb:SetHeight(height)
    frame.Thumb:ClearAllPoints()
    frame.Thumb:SetPoint("TOPRIGHT", frame.List, "TOPRIGHT", -LIST_PADDING, -LIST_PADDING - top)
    frame.Thumb:Show()
end

local function Refresh(editor)
    local frame = editor.frame
    local items = GetItems(editor)
    local shown = math.min(#items, ROWS)
    editor.offset = math.max(0, math.min(editor.offset, #items - shown))
    for index = 1, shown do
        local row = frame.Rows[index] or CreateRow(editor, index)
        row.text = items[editor.offset + index]
        row.Text:SetText(row.text)
        row:Show()
    end
    for index = shown + 1, #frame.Rows do
        frame.Rows[index]:Hide()
    end
    frame.Empty:SetShown(#items == 0)
    DrawThumb(editor, #items, shown)

    -- An empty list keeps a row's height, for its "empty" line.
    local listHeight = math.max(shown, 1) * ROW_HEIGHT + 2 * LIST_PADDING
    frame.List:SetHeight(listHeight)
    frame:SetHeight(frame.listTop + listHeight + MARGIN)
end

-- Adds the edit box's text to the list: a text already on it, or one too
-- many, is refused with an error; a blank one does nothing.
local function Add(editor)
    local box = editor.frame.Input
    local added, why = editor.list:Add(box:GetText())
    if added then
        box:SetText("")
        editor.offset = 0
        Refresh(editor)
    elseif why == "duplicate" then
        ns:Error(L[Key(editor, "duplicate")])
    elseif why == "full" then
        ns:Error(L["chat.spam.editor.full"])
    end
end

local function Create(editor)
    local frame = CreateFrame("Frame", editor.frameName, SettingsPanel, "PortraitFrameTemplate")
    editor.frame = frame
    editor.offset = 0
    frame:Hide()
    frame:SetWidth(WIDTH)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetTitle(L[Key(editor, "title")])
    frame:SetPortraitToClassIcon(select(2, UnitClass("player")))
    table.insert(UISpecialFrames, editor.frameName)

    local hint = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    hint:SetPoint("TOPLEFT", HINT_LEFT, -32)
    hint:SetWidth(WIDTH - HINT_LEFT - 16)
    hint:SetJustifyH("LEFT")
    hint:SetText(L[Key(editor, "hint")])
    local inputTop = math.max(PORTRAIT_BOTTOM, 32 + hint:GetStringHeight()) + 10

    frame.Add = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    frame.Add:SetHeight(INPUT_HEIGHT)
    frame.Add:SetText(L["chat.spam.editor.add"])
    frame.Add:FitToText()
    frame.Add:SetPoint("TOPRIGHT", -MARGIN, -inputTop)
    frame.Add:SetScript("OnClick", function()
        Add(editor)
    end)

    frame.Input = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    frame.Input:SetHeight(INPUT_HEIGHT)
    -- The template's left cap hangs 5 px out of the box.
    frame.Input:SetPoint("TOPLEFT", MARGIN + 5, -inputTop)
    frame.Input:SetPoint("RIGHT", frame.Add, "LEFT", -6, 0)
    frame.Input:SetAutoFocus(false)
    frame.Input:SetMaxLetters(Spam.MAX_LETTERS)
    frame.Input:SetScript("OnEnterPressed", function()
        Add(editor)
    end)
    frame.Input:SetScript("OnEscapePressed", function(box)
        box:ClearFocus()
    end)
    frame.listTop = inputTop + INPUT_HEIGHT + 8

    -- Blizzard's click binding list.
    frame.List = CreateFrame("Frame", nil, frame, "TooltipBackdropTemplate")
    frame.List:SetPoint("TOPLEFT", MARGIN, -frame.listTop)
    frame.List:SetPoint("RIGHT", -MARGIN, 0)
    frame.List:SetBackdropBorderColor(0.4, 0.4, 0.4)
    frame.List:SetBackdropColor(0, 0, 0)
    frame.List:EnableMouseWheel(true)
    frame.List:SetScript("OnMouseWheel", function(_, delta)
        editor.offset = editor.offset - delta
        Refresh(editor)
    end)

    frame.Empty = frame.List:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    frame.Empty:SetPoint("CENTER")
    frame.Empty:SetText(L[Key(editor, "empty")])

    frame.Thumb = frame.List:CreateTexture(nil, "OVERLAY")
    frame.Thumb:SetColorTexture(1, 1, 1, 0.3)
    frame.Thumb:SetWidth(THUMB_WIDTH)

    frame.Rows = {}
    frame:SetScript("OnShow", function()
        editor.offset = 0
        Refresh(editor)
    end)
    frame:SetScript("OnHide", function()
        frame.Input:SetText("")
    end)
    ns:GetFeature("interface", "windows"):AddWindow(frame)
end

local function GetFrame(editor)
    if not editor.frame then
        Create(editor)
    end
    return editor.frame
end

-- `id`: "words" or "players".
function Editor:Toggle(id)
    local frame = GetFrame(editors[id])
    frame:SetShown(not frame:IsShown())
end

function Editor:Hide(id)
    local frame = editors[id].frame
    if frame then
        frame:Hide()
    end
end

-- Redraws the window if it's open: its list changed elsewhere (a name's menu).
function Editor:Refresh(id)
    local editor = editors[id]
    if editor.frame and editor.frame:IsShown() then
        Refresh(editor)
    end
end

-- The command palette opens a window like its button in Options, while its
-- checkbox is checked. The windows sit on the settings panel: Options open
-- with them, on the feature's page.
for _, id in ipairs({ "players", "words" }) do
    local editor = editors[id]
    editor.id = id
    ns:AddCommand(Spam, {
        id = id,
        run = function()
            if not SettingsPanel:IsShown() then
                ns.SettingsPanel:OpenPage(Spam.page.id)
            end
            GetFrame(editor):Show()
        end,
        IsAvailable = function()
            return Spam.db[id] == true
        end,
    })
end
