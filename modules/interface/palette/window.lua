-- The palette: the typed text over what it lists (search.lua), the picked
-- result highlighted. Each result is a row like the encyclopedia's: its icon,
-- its title and a grey line under it, a value (a command's key) or a toggle
-- on the right; every search's sections are labeled with their plugin's
-- title. While a prefix limits the search to one plugin, its title shows at
-- the right of the typed text. A thin thumb on the right says where the rows
-- shown sit when there are more; Page Up and Page Down move a page. The
-- box's empty text is just "Search": the footer (footer.lua) names the
-- prefixes while nothing is typed, then what Enter does on the picked
-- result and that the palette key lists its actions (Escape goes back from
-- them), and goes when it has nothing to say. The palette key with nothing
-- picked closes the palette. Clicks (clicks.lua): Left Click runs what Enter
-- would, Right Click lists the actions.
--
-- The text is an edit box with the keyboard focus while the palette shows:
-- it types, repeats held keys, selects, cuts and pastes on its own, and
-- every key stays its own except Enter, which passes through to the bindings
-- (SetPropagateKeyboardInput from OnKeyDown; measured: the bindings run it
-- after OnEnterPressed). An override binding of Enter, kept on the picked
-- action (a result's first, or the one picked among its actions), makes the
-- game run it from that key press: a binding command, a click of a named
-- button, or a click of our secure button casting a spell, using an item or
-- clicking a frame (its attributes set as the action is picked). An action
-- running our own code (`run`) is called from the key press instead, the
-- palette closed first (or redrawn, for one keeping it open). Otherwise the
-- palette closes on the next frame, and its overrides go once Enter is
-- released (buttons may click on the release): measured, the release of a
-- key let through goes to the bindings too, never to the edit box, and
-- IsKeyDown tells instead. The edit box losing the focus (a click
-- elsewhere) closes the palette.
--
-- The palette opens empty, unless it was closed less than the keepSearch
-- setting's seconds ago, however it closed: it then still holds its text,
-- selected (typing replaces it), and lists what that finds now.
--
-- Override bindings, key passthrough and secure attributes can't change in
-- combat: combat closes the palette as it starts (PLAYER_REGEN_DISABLED
-- comes just before the lockdown).
--
-- The keyboard, measured in game:
--   * a focused edit box of ours, or a plain frame with EnableKeyboard(true),
--     gets every key: OnKeyDown with the key alone (modifiers come as their
--     own keys, LCTRL; read them with IsControlKeyDown()), then OnChar with
--     the character the layout types (accents included);
--   * SetPropagateKeyboardInput(true) from OnKeyDown lets that key through to
--     the bindings, override bindings included (from an edit box, Enter runs
--     OnEnterPressed first, then the binding), and its release then goes to
--     the bindings too, never to the frame (IsKeyDown tells when it's up);
--   * a binding command reached that way runs as Blizzard's own code from the
--     key press, untainted ([TOGGLEQUESTLOG] at the stack's root): the way to
--     open Blizzard's windows;
--   * both calls above, and override bindings, are refused in combat;
--   * type into an edit box, not a plain frame: only an edit box repeats held
--     keys (a plain frame gets one OnKeyDown per press), selects (Ctrl A),
--     cuts and pastes (one OnChar per pasted character, then one
--     OnTextChanged; no API reads the clipboard), and a plain frame gets a
--     control character as OnChar for Ctrl Backspace.

local _, ns = ...
local L = ns.L

local Palette = ns:GetFeature("interface", "palette")
local EntryRows = ns.EntryRows

local Window = {}
Palette.Window = Window

local WIDTH = 460
local INPUT_HEIGHT = 28
-- Between the typed text and the rows.
local INPUT_GAP = 4
-- From the left of the rows to the text, typed or listed.
local TEXT_INSET = 8
local ROW_HEIGHT = 36
local ROW_ICON_SIZE = 24
local ROW_ICON_X = 6
local LABEL_HEIGHT = 18
-- The rows' room: eight results.
local LIST_HEIGHT = ROW_HEIGHT * 8
local PADDING = 8
Window.PADDING = PADDING
-- Between the rows and the footer (footer.lua), and from the footer to
-- the palette's border.
local FOOTER_GAP = 6
local FOOTER_INSET = 4
-- The scroll thumb, in the padding right of the rows.
local THUMB_WIDTH = 3
local THUMB_MIN_HEIGHT = 16
-- How many results Page Up and Page Down move.
local PAGE = 8
-- Between the typed text and the searched plugin's title.
local SCOPE_GAP = 8
local MAX_LETTERS = 60
local ENTER_KEYS = { ENTER = true, NUMPADENTER = true }
local RELEASE_TIMEOUT = 1
-- How often the rows counting a time down (valueEnds, noteEnds) are drawn
-- again: often enough that seconds don't lag.
local COUNTDOWN_SECONDS = 0.25
-- The secure button running spell, item and click actions (click bindings
-- need a global name).
local SECURE_BUTTON = "ForeverEnhancedPaletteSecureButton"
-- The secure button's attributes for each action kind.
local SECURE_TYPES = {
    spell = { type = "spell", attribute = "spell" },
    item = { type = "item", attribute = "item" },
    clickButton = { type = "click", attribute = "clickbutton" },
}

local frame, input, secureButton, status, scope, thumb, footer
-- How tall the rows drawn are (Resize).
local listHeight = 0
local resultRows, labelRows = {}, {}
-- The list: entries { key, plugin, result } and labels { label = true, text }.
local items = {}
local selected = nil
-- Whether the player picked it (moved to it, clicked it, opened its actions,
-- ran an action keeping the palette open): until then the pick is the list's
-- first result, whatever it becomes.
local pickedByPlayer = false
local offset = 0
-- Why nothing is listed ("prompt": a prefix alone; "loading"), and the
-- plugin searched alone, if any.
local emptyStatus, searchedPlugin
-- Set from the key press that opened the palette until the next frame: the
-- character that key typed isn't ours.
local justOpened = false
-- The text the palette opened with: a search kept from the last time (the
-- keepSearch setting), selected, else "", or the text it was opened on
-- (Window:Open's), not selected: typing goes on after it. And when it was
-- last hidden.
local openedText = ""
local openedSelected = true
local hiddenAt
-- Enter ran a binding or secure action: the palette closes on the next frame.
local closing = false
-- After that, the Enter key whose release the overrides wait for, and until when.
local releaseKey
local releaseDeadline = 0
local releaseWatcher
-- What an action passed through to the game runs once it did (its `after`).
local pendingAfter
-- While the palette shows: draws the rows counting down again.
local countdownTicker
-- Drawing it clears a pooled row before a result draws itself (its Draw).
local BLANK = {}

local listener

local function HeightOf(item)
    return item.label and LABEL_HEIGHT or ROW_HEIGHT
end

local function GetSelected()
    return selected and items[selected]
end

-- Whether a result's own action is well formed: one kind, or none with
-- OnStep (ns:GetPaletteActionKind). An error is reported.
local function IsValidAction(action)
    local ok = false
    securecallfunction(function()
        ns:GetPaletteActionKind(action)
        ok = true
    end)
    return ok
end

-- The entry's actions, resolved now (what they do can change while the
-- palette is open: a quest tracked, the tracker's header shown): its
-- result's own (a malformed one left out), then those other features add
-- for its subject (ns:GetPaletteActions), unless one of its own already
-- stands for them (the same id); then Hide (hidden.lua), for a plugin whose
-- results can be hidden: last, and only after another, so it's never Enter's.
function Window:GetActions(entry)
    local result = entry.result
    local found, ids = {}, {}
    local own = result.actions
    if not own and result.GetActions then
        -- An error is reported, and leaves it without actions of its own.
        own = securecallfunction(result.GetActions, result)
    end
    for _, action in ipairs(own or {}) do
        if IsValidAction(action) then
            table.insert(found, action)
            ids[action.id] = true
        end
    end
    for _, action in ipairs(ns:GetPaletteActions(result.subject)) do
        if not ids[action.id] then
            table.insert(found, action)
        end
    end
    -- The one the result names first (the player's choice for Enter).
    for index, action in ipairs(found) do
        if result.primary and action.id == result.primary and index > 1 then
            table.insert(found, 1, table.remove(found, index))
            break
        end
    end
    if entry.plugin.hideable and #found > 0 and not result.listsActions then
        table.insert(found, {
            id = Palette.Actions.HIDE,
            title = L["interface.palette.actions.hide"],
            keepOpen = true,
            run = function()
                Palette.Hidden:Add(entry)
            end,
        })
    end
    return found
end

-- Lists the picked result's actions, `index` picked (actions.lua); returns
-- false when it has none but Enter's.
function Window:ShowActions(index)
    local entry = GetSelected()
    if not entry then
        return false
    end
    pickedByPlayer = true
    -- Beside the picked row (shown: it's scrolled to).
    local anchor
    for _, row in ipairs(resultRows) do
        if row:IsShown() and row.entry == entry then
            anchor = row
        end
    end
    return Palette.Actions:Show(entry, self:GetActions(entry), index, anchor)
end

-- The action Enter runs now: the one picked among the actions while they
-- show, else the picked result's first.
local function GetEnterAction()
    if Palette.Actions:IsShown() then
        return (Palette.Actions:GetSelected()), Palette.Actions:GetEntry()
    end
    local entry = GetSelected()
    return entry and Window:GetActions(entry)[1], entry
end

-- The palette key's name, as the Key Bindings show it, or nil.
local function PaletteKeyText()
    local key = GetBindingKey(Palette.BINDING)
    return key and GetBindingText(key)
end

-- The prefixes of the plugins left out of every search, for the footer
-- while nothing is typed: { { key, text } }, in the plugins' order.
local function GetPrefixes()
    local prefixes = {}
    if input:GetText() ~= "" then
        return prefixes
    end
    for _, plugin in ipairs(Palette.Search:GetPrefixOnlyPlugins()) do
        table.insert(prefixes, { key = Palette:GetPluginPrefix(plugin), text = L[plugin.key] })
    end
    return prefixes
end

-- The footer for the pick: its plugin (the prefixes instead while nothing
-- is typed), what Enter does, and the palette key's actions (Escape back
-- from them while they show).
local function DrawFooter(action, entry)
    local prefixes = GetPrefixes()
    -- Nothing picked and no prefix to name: no footer at all.
    footer:SetShown(entry ~= nil or #prefixes > 0)
    Window:Resize()
    if not entry then
        Palette.Footer:Set(nil, nil, nil, nil, nil, prefixes)
        return
    end
    local from = L[entry.plugin.key]
    local enterText = action and ns:GetPaletteActionKind(action) and action.title or nil
    if Palette.Actions:IsShown() then
        Palette.Footer:Set(from, enterText, KEY_ENTER, BACK, L["interface.palette.keys.escape"], prefixes)
        return
    end
    if entry.result.listsActions then
        enterText = L["interface.palette.footer.choose"]
    end
    local key = PaletteKeyText()
    Palette.Footer:Set(from, enterText, KEY_ENTER, key and L["interface.palette.footer.actions"], key, prefixes)
end

-- Enter runs the picked action: the game's binding or click, from the key
-- press. The footer follows.
function Window:SyncOverride()
    ClearOverrideBindings(frame)
    local action, entry = GetEnterAction()
    DrawFooter(action, entry)
    if not action or action.run then
        return
    end
    local click = action.click
    for kind, secure in pairs(SECURE_TYPES) do
        if action[kind] ~= nil then
            secureButton:SetAttribute("type", secure.type)
            secureButton:SetAttribute(secure.attribute, action[kind])
            click = SECURE_BUTTON
        end
    end
    for key in pairs(ENTER_KEYS) do
        if action.binding then
            SetOverrideBinding(frame, true, key, action.binding)
        elseif click then
            SetOverrideBindingClick(frame, true, key, click, "LeftButton")
        end
    end
end

-- Rows ------------------------------------------------------------------------------

-- The mouse over a row lights it and shows its tooltip, but never moves the
-- pick: rows drawn under a still mouse (the palette opening, the list
-- changing as the player types) would take it from the keyboard. A click
-- picks it.
local function OnRowEnter(row)
    local entry = row.entry
    if not entry then
        return
    end
    if not Palette.Actions:IsShown() then
        -- A click on it runs what Enter would: through a secure button for
        -- a spell, an item or a frame's click (clicks.lua).
        local actions = entry.result.listsActions and {} or Window:GetActions(entry)
        Palette.Clicks:Place(row, actions[1])
    end
    if entry.result.OnEnter then
        securecallfunction(entry.result.OnEnter, row)
    end
end

local function OnRowClick(row, mouseButton)
    if not row.entry then
        return
    end
    if mouseButton == "RightButton" then
        Window:OnRowRightClick(row)
    else
        Window:RunByMouse(row)
    end
end

local function CreateResultRow()
    local row = EntryRows:CreateEntryRow(frame, ROW_ICON_SIZE, ROW_ICON_X)
    row:SetHeight(ROW_HEIGHT)
    EntryRows:AddSelectedTexture(row)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", OnRowClick)
    return row
end

local function CreateLabelRow()
    local row = CreateFrame("Frame", nil, frame)
    row:SetHeight(LABEL_HEIGHT)
    row.Text = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.Text:SetPoint("LEFT", row, "LEFT", TEXT_INSET, 0)
    row.Text:SetPoint("RIGHT", row, "RIGHT", -TEXT_INSET, 0)
    row.Text:SetJustifyH("LEFT")
    return row
end

local function Place(row, y)
    local top = PADDING + INPUT_HEIGHT + INPUT_GAP + y
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -top)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING, -top)
    row:Show()
end

local function DrawEntry(row, entry)
    local result = entry.result
    if result.Draw then
        EntryRows:Draw(row, BLANK)
        -- An error is reported, and leaves the row blank.
        securecallfunction(result.Draw, row)
    else
        EntryRows:Draw(row, result)
    end
end

-- The rows shown counting a time down are drawn again, the rest left alone.
local function DrawCountdowns()
    -- Gone already, waiting for Enter's release.
    if not frame:IsShown() then
        return
    end
    for _, row in ipairs(resultRows) do
        local result = row:IsShown() and row.entry and row.entry.result
        if result and not result.Draw and (result.valueEnds or result.noteEnds) then
            DrawEntry(row, row.entry)
        end
    end
end

-- The empty list's text.
local function GetEmptyText()
    if emptyStatus == "loading" then
        return L["interface.palette.loading"]
    elseif emptyStatus == "prompt" then
        return rawget(L, searchedPlugin.key .. ".placeholder") or L["interface.palette.typeToSearch"]
    end
    return L["interface.palette.noResults"]
end

-- Where the rows shown sit among the items, when they don't all fit.
local function DrawThumb()
    local total, above = 0, 0
    for index, item in ipairs(items) do
        total = total + HeightOf(item)
        if index <= offset then
            above = above + HeightOf(item)
        end
    end
    if total <= LIST_HEIGHT then
        thumb:Hide()
        return
    end
    local height = math.max(THUMB_MIN_HEIGHT, LIST_HEIGHT * LIST_HEIGHT / total)
    local top = (LIST_HEIGHT - height) * math.min(1, above / (total - LIST_HEIGHT))
    thumb:SetHeight(height)
    thumb:ClearAllPoints()
    thumb:SetPoint(
        "TOPRIGHT",
        frame,
        "TOPRIGHT",
        -(PADDING - THUMB_WIDTH) / 2,
        -(PADDING + INPUT_HEIGHT + INPUT_GAP + top)
    )
    thumb:Show()
end

-- The palette as tall as its rows, and its footer when shown.
function Window:Resize()
    local height = PADDING + INPUT_HEIGHT + INPUT_GAP + listHeight
    if footer:IsShown() then
        height = height + FOOTER_GAP + Palette.Footer.HEIGHT + FOOTER_INSET
    else
        height = height + PADDING
    end
    frame:SetHeight(height)
end

local function Draw()
    -- Rows may show other results now: the secure button goes with them.
    Palette.Clicks:Hide()
    local y, results, labels = 0, 0, 0
    local index = offset + 1
    while items[index] do
        local item = items[index]
        if y + HeightOf(item) > LIST_HEIGHT then
            break
        end
        local row
        if item.label then
            labels = labels + 1
            labelRows[labels] = labelRows[labels] or CreateLabelRow()
            row = labelRows[labels]
            row.Text:SetText(item.text)
        else
            results = results + 1
            resultRows[results] = resultRows[results] or CreateResultRow()
            row = resultRows[results]
            row.entry, row.index = item, index
            DrawEntry(row, item)
            row.Selected:SetShown(index == selected)
        end
        Place(row, y)
        y = y + HeightOf(item)
        index = index + 1
    end
    for unused = results + 1, #resultRows do
        resultRows[unused].entry = nil
        resultRows[unused]:Hide()
    end
    for unused = labels + 1, #labelRows do
        labelRows[unused]:Hide()
    end
    status:SetShown(#items == 0)
    if #items == 0 then
        status:SetText(GetEmptyText())
        y = ROW_HEIGHT
    end
    DrawThumb()
    listHeight = y
    Window:Resize()
    frame.Placeholder:SetShown(input:GetText() == "")
end

-- Picking ------------------------------------------------------------------------------

-- The first entry from `index` on, going `step` (1 or -1); nil past the ends.
local function NextEntry(index, step)
    while items[index] do
        if not items[index].label then
            return index
        end
        index = index + step
    end
end

-- Keeps the item at `index` among the rows shown, with its section's label
-- when it's the section's first entry.
local function ScrollTo(index)
    local top = index
    if items[index - 1] and items[index - 1].label then
        top = index - 1
    end
    if top <= offset then
        offset = top - 1
        return
    end
    local used = 0
    for shown = offset + 1, index do
        used = used + HeightOf(items[shown])
    end
    while used > LIST_HEIGHT do
        offset = offset + 1
        used = used - HeightOf(items[offset])
    end
end

function Window:Select(index)
    if not index or not items[index] or items[index].label then
        return
    end
    selected = index
    pickedByPlayer = true
    ScrollTo(index)
    Draw()
    self:SyncOverride()
end

-- Page Up (-PAGE) and Page Down (PAGE): that many results, stopping at
-- the first or the last.
local function MoveBy(count)
    if not selected then
        return
    end
    local step = count > 0 and 1 or -1
    local target = selected
    for _ = 1, math.abs(count) do
        local nextIndex = NextEntry(target + step, step)
        if not nextIndex then
            break
        end
        target = nextIndex
    end
    Window:Select(target)
end

-- Up (-1) and Down (1), wrapping around.
local function Move(step)
    if not selected then
        return
    end
    local target = NextEntry(selected + step, step)
    if not target then
        target = step > 0 and NextEntry(1, 1) or NextEntry(#items, -1)
    end
    Window:Select(target)
end

-- The list for the typed text, its best result picked. `keepPicked`: the
-- entry the player picked stays picked if still listed (what a plugin finds
-- changed, or an action kept the palette open), and the list stays where it
-- was; no longer listed (the player hid it), the result now in its place is
-- picked, the last one after the last. A pick the player didn't make goes to
-- the best result again (a plugin answering late, its section above the
-- others).
local function Update(keepPicked)
    if not keepPicked then
        pickedByPlayer = false
    end
    local picked = keepPicked and pickedByPlayer and GetSelected()
    local keptIndex, keptOffset = selected, offset
    -- An action keeping the palette open leaves its list open, on it.
    local _, keptAction = Palette.Actions:GetSelected()
    keptAction = keepPicked and keptAction
    Palette.Actions:Hide()
    items, emptyStatus, searchedPlugin = Palette.Search:Find(input:GetText())
    -- The plugin searched alone, named at the right of the typed text.
    scope:SetText(searchedPlugin and L[searchedPlugin.key] or "")
    scope:SetShown(searchedPlugin ~= nil)
    local right = searchedPlugin and scope:GetStringWidth() + SCOPE_GAP or 0
    input:SetTextInsets(TEXT_INSET, TEXT_INSET + right, 0, 0)
    selected, offset = NextEntry(1, 1), 0
    local kept
    for index, item in ipairs(picked and items or {}) do
        if item.key == picked.key then
            kept = index
        end
    end
    if picked and not kept then
        kept = NextEntry(keptIndex, 1) or NextEntry(#items, -1)
    end
    if kept then
        selected, offset = kept, math.min(keptOffset, kept - 1)
    end
    if selected then
        ScrollTo(selected)
    end
    Draw()
    if keptAction and picked and GetSelected() and GetSelected().key == picked.key then
        if Window:ShowActions(keptAction) then
            return
        end
    end
    Window:SyncOverride()
end

-- Redraws the list from the plugins, keeping the pick (an action kept the
-- palette open).
function Window:Refresh()
    if self:IsShown() and not closing then
        Update(true)
    end
end

-- Keys --------------------------------------------------------------------------------

-- The key as bindings name it, with the modifiers held ("CTRL-K").
local function WithModifiers(key)
    return (IsAltKeyDown() and "ALT-" or "")
        .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "")
        .. key
end

local function IsPaletteKey(key)
    local pressed = WithModifiers(key)
    for _, bound in ipairs({ GetBindingKey(Palette.BINDING) }) do
        if bound == pressed then
            return true
        end
    end
    return false
end

local function HasModifier()
    return IsAltKeyDown() or IsControlKeyDown() or IsShiftKeyDown()
end

-- The overrides go once the Enter key that ran the action is up (or after
-- RELEASE_TIMEOUT, a release missed).
local function WatchRelease()
    if IsKeyDown(releaseKey) and GetTime() < releaseDeadline then
        return
    end
    Window:Close()
end

-- After Enter ran a binding or secure action: the palette goes, the
-- overrides stay until the key is up.
local function HideForRelease()
    if not closing then
        return
    end
    frame:Hide() -- closing still set: the edit box losing the focus leaves the overrides
    closing = false
    releaseWatcher:Show()
    if pendingAfter then
        local after = pendingAfter
        pendingAfter = nil
        -- An error is reported.
        securecallfunction(after)
    end
end

local function Remember(entry)
    if entry.plugin.remember then
        Palette.Store:Remember(entry.plugin.id, tostring(entry.result.id))
    end
end

-- Runs our own code (a `run` action), from a key press or a click: the
-- palette closes first, or redraws for an action keeping it open.
local function RunOwn(entry, action)
    -- Hiding a result isn't running it.
    if action.id ~= Palette.Actions.HIDE then
        Remember(entry)
    end
    if action.keepOpen then
        pickedByPlayer = true
        -- An error is reported, and the palette stays.
        securecallfunction(action.run)
        Window:Refresh()
        return
    end
    Window:Close()
    securecallfunction(action.run)
end

-- Enter: the game runs a binding or secure action once the key passes
-- through, our own code runs from here. Returns whether the key passes.
local function Run(key)
    local action, entry = GetEnterAction()
    entry = entry or GetSelected()
    if not action or not entry then
        return false
    end
    -- A dropdown's choices: Enter lists them.
    if entry.result.listsActions and not Palette.Actions:IsShown() then
        Window:ShowActions()
        return false
    end
    -- A slider's value: Left and Right change it, Enter leaves it.
    if ns:GetPaletteActionKind(action) == nil then
        return false
    end
    if action.run then
        RunOwn(entry, action)
        return false
    end
    Remember(entry)
    closing = true
    pendingAfter = action.after
    releaseKey = key
    releaseDeadline = GetTime() + RELEASE_TIMEOUT
    C_Timer.After(0, HideForRelease)
    return true
end

-- Held keys come again as they repeat.
local function OnKeyDown(self, key)
    local passThrough = false
    local actions = Palette.Actions
    if closing then
        passThrough = false
    elseif ENTER_KEYS[key] and not HasModifier() then
        passThrough = Run(key)
    elseif IsPaletteKey(key) then
        -- Again: the picked result's actions (closed again); with nothing
        -- picked, the palette closes.
        if actions:IsShown() then
            actions:Hide()
            Window:SyncOverride()
        elseif not Window:ShowActions() then
            Window:Close()
        end
    elseif actions:IsShown() and actions:OnKeyDown(key) then
        passThrough = false
    elseif key == "PAGEUP" then
        MoveBy(-PAGE)
    elseif key == "PAGEDOWN" then
        MoveBy(PAGE)
    elseif key == "UP" or (key == "TAB" and IsShiftKeyDown()) then
        Move(-1)
    elseif key == "DOWN" or key == "TAB" then
        Move(1)
    end
    self:SetPropagateKeyboardInput(passThrough)
end

local function OnTextChanged(self, userInput)
    if not userInput then
        return
    end
    if justOpened then
        -- Typed over the text it opened with: back as it was.
        self:SetText(openedText)
        if openedSelected then
            self:HighlightText()
        end
    end
    Update()
end

local function OnEscapePressed()
    if Palette.Actions:IsShown() then
        Palette.Actions:Hide()
        Window:SyncOverride()
        return
    end
    Window:Close()
end

local function OnFocusLost()
    if Window:IsShown() and not closing then
        Window:Close()
    end
end

-- The wheel picks among the actions while they show.
local function OnMouseWheel(_, delta)
    Palette.Clicks:Hide()
    local actions = Palette.Actions
    if actions:IsShown() then
        actions:Select(select(2, actions:GetSelected()) - delta)
    else
        Move(-delta)
    end
end

local function Create()
    frame = CreateFrame("Frame", nil, UIParent, "TooltipBackdropTemplate")
    frame:Hide()
    frame:SetWidth(WIDTH)
    frame:SetPoint("TOP", UIParent, "TOP", 0, -160)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", OnMouseWheel)
    frame:SetScript("OnHide", function()
        hiddenAt = GetTime()
    end)
    Window.frame = frame

    -- The typed text, in the rows' font, centered in its band and lined up
    -- with the rows' titles.
    input = CreateFrame("EditBox", nil, frame)
    input:SetHeight(INPUT_HEIGHT)
    input:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -PADDING)
    input:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING, -PADDING)
    input:SetFontObject(GameFontHighlight)
    input:SetTextInsets(TEXT_INSET, TEXT_INSET, 0, 0)
    input:SetAutoFocus(false)
    input:SetMaxLetters(MAX_LETTERS)
    input:SetScript("OnKeyDown", OnKeyDown)
    input:SetScript("OnTextChanged", OnTextChanged)
    input:SetScript("OnEscapePressed", OnEscapePressed)
    input:SetScript("OnEditFocusLost", OnFocusLost)

    local placeholder = input:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    placeholder:SetPoint("LEFT", input, "LEFT", TEXT_INSET + 2, 0)
    placeholder:SetPoint("RIGHT", input, "RIGHT", -TEXT_INSET, 0)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetWordWrap(false)
    placeholder:SetText(L["interface.palette.placeholder"])
    frame.Placeholder = placeholder

    -- Why nothing is listed, where the first row would be.
    status = frame:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    status:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING + TEXT_INSET, -(PADDING + INPUT_HEIGHT + INPUT_GAP))
    status:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PADDING, -(PADDING + INPUT_HEIGHT + INPUT_GAP))
    status:SetHeight(ROW_HEIGHT)
    status:SetJustifyH("LEFT")

    scope = input:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scope:SetPoint("RIGHT", input, "RIGHT", -TEXT_INSET, 0)
    scope:Hide()

    -- Gold like the encyclopedia list's thumb, faint.
    thumb = frame:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(THUMB_WIDTH)
    thumb:SetColorTexture(1, 0.82, 0, 0.35)
    thumb:Hide()

    -- Along the palette's bottom, inside its border.
    footer = Palette.Footer:Create(frame)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", FOOTER_INSET, FOOTER_INSET)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -FOOTER_INSET, FOOTER_INSET)
    -- For tests.
    Window.scope, Window.thumb = scope, thumb

    releaseWatcher = CreateFrame("Frame", nil, UIParent)
    releaseWatcher:Hide()
    releaseWatcher:SetScript("OnUpdate", WatchRelease)

    -- Built out of combat, as the palette only opens then; never shown: a
    -- click binding needs no visible button. Acts on Enter going down.
    secureButton = CreateFrame("Button", SECURE_BUTTON, UIParent, "SecureActionButtonTemplate")
    secureButton:RegisterForClicks("LeftButtonDown")
    secureButton:SetAttribute("useOnKeyDown", true)
end

function Window:IsShown()
    return frame ~= nil and frame:IsShown()
end

-- The keys of the results listed ("<plugin>:<id>"), best first, and the
-- picked one's (for tests).
function Window:GetResults()
    local keys = {}
    for _, item in ipairs(items) do
        if not item.label then
            table.insert(keys, item.key)
        end
    end
    local picked = GetSelected()
    return keys, picked and picked.key
end

-- The items listed: entries and labels (for tests).
function Window:GetItems()
    return items
end

-- The result rows shown, top to bottom (row.entry; for tests).
function Window:GetRows()
    local shown = {}
    for _, row in ipairs(resultRows) do
        if row:IsShown() and row.entry then
            table.insert(shown, row)
        end
    end
    table.sort(shown, function(a, b)
        return a.index < b.index
    end)
    return shown
end

-- The picked entry (actions.lua).
function Window:GetSelected()
    return GetSelected()
end

-- Opens the palette (`text`: on it, typing going on after it; open already,
-- its text replaced). Not in combat.
function Window:Open(text)
    if InCombatLockdown() or (self:IsShown() and not text) then
        return
    end
    if self:IsShown() then
        Palette.Actions:Hide()
        input:SetText(text)
        Update()
        self:SyncOverride()
        return
    end
    if not frame then
        Create()
    end
    self:Close() -- overrides still waiting for a release
    closing = false
    if text then
        openedText, openedSelected = text, false
    else
        -- Opened again soon enough, the palette still holds its search,
        -- selected: typing replaces it.
        local seconds = Palette.db.keepSearch
        local keep = seconds > 0 and hiddenAt and GetTime() - hiddenAt <= seconds
        openedText, openedSelected = keep and input:GetText() or "", true
    end
    input:SetText(openedText)
    Palette.Search:Reset()
    Update()
    frame:Show()
    input:SetFocus()
    if openedSelected then
        input:HighlightText()
    end
    justOpened = true
    C_Timer.After(0, function()
        justOpened = false
    end)
    listener:Start()
    countdownTicker = C_Timer.NewTicker(COUNTDOWN_SECONDS, DrawCountdowns)
end

-- Closes the palette, or ends the wait for Enter's release: the overrides go.
function Window:Close()
    closing = false
    if not frame or not (frame:IsShown() or releaseWatcher:IsShown()) then
        return
    end
    listener:Stop()
    if countdownTicker then
        countdownTicker:Cancel()
        countdownTicker = nil
    end
    releaseWatcher:Hide()
    Palette.Actions:Hide()
    Palette.Clicks:Hide()
    ClearOverrideBindings(frame)
    frame:Hide()
    input:ClearFocus()
    items, selected, pickedByPlayer = {}, nil, false
end

-- Clicks (clicks.lua) -------------------------------------------------------------

-- Right Click: the row picked, its actions listed.
function Window:OnRowRightClick(row)
    Palette.Actions:Hide()
    self:Select(row.index)
    self:ShowActions()
end

-- Left Click on a row the secure button doesn't cover: our own code runs, a
-- dropdown's choices are listed; a key binding, which only Enter can run,
-- lights Enter's key cap up.
function Window:RunByMouse(row)
    local entry = row.entry
    Palette.Actions:Hide()
    self:Select(row.index)
    if entry.result.listsActions then
        self:ShowActions()
        return
    end
    local action = self:GetActions(entry)[1]
    if action and action.run then
        RunOwn(entry, action)
    elseif action then
        Palette.Footer:FlashEnter()
    end
end

-- The secure button ran Enter's action from the player's click: the palette
-- closes, then the action's own code after it, if any.
function Window:OnSecureClick(entry, action)
    Remember(entry)
    self:Close()
    if action and action.after then
        -- An error is reported.
        securecallfunction(action.after)
    end
end

-- The wheel over the secure button, as over the palette.
function Window:OnMouseWheel(delta)
    OnMouseWheel(nil, delta)
end

function Window:Toggle()
    if self:IsShown() then
        self:Close()
    else
        self:Open()
    end
end

-- What plugins find changed (their data loaded): the list follows.
ns:OnPalettePluginsChanged(function()
    Window:Refresh()
end)

listener = ns:CreateEventListener({
    PLAYER_REGEN_DISABLED = function()
        Window:Close()
    end,
    -- The palette takes the movement keys: moving by mouse (both buttons,
    -- click to move) leaves it.
    PLAYER_STARTED_MOVING = function()
        Window:Close()
    end,
    LOADING_SCREEN_ENABLED = function()
        Window:Close()
    end,
})
