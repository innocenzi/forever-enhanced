-- The journal window, laid out as Blizzard's Professions window: icon tabs
-- hanging off its right edge (LargeSideTabButtonTemplate, as the Professions
-- overview tab; each tab's title in its tooltip, every available tab shown,
-- even alone), and each tab a page of its own: on the left, the tab's pane
-- (the left inset: its controls, its search, its list); on the right, the
-- entry chosen (details.lua), its Back above it, and under it a button bar
-- (Professions' Create row): the entry's Wowhead link on the right, its
-- actions left of it. The window's title and portrait are the selected
-- tab's.
--
-- A page is the same in every tab: the bar's buttons are the entry's, not
-- the tab's. An action (Show on map, the quest log: actions/) registers
-- itself at file load, after this file, and shows under every entry it is
-- for, in whichever tab shows it:
--
--   Window:RegisterAction({
--       id = "questLog", order = 1,               -- its place from the right, after the
--                                                 -- Wowhead link (by order, those shown
--                                                 -- side by side, a third of the details
--                                                 -- wide each, as the quest log's buttons)
--       text = function(action, record) return QUEST_LOG end, -- its label, read again
--                                                 -- with IsShown (`record` nil when built)
--       IsShown = function(action, record) end,   -- whether it shows under the entry shown
--                                                 -- (its record, Details:GetShown())
--       OnClick = function(action, record) end,   -- clicked, on the entry shown
--       Create = function(action, button) end,    -- optional: once, its button built (a
--                                                 -- tooltip, a secure button over it)
--   })
--   Window:RefreshActions()           -- what an action's IsShown or text reads changed
--                                     -- (the details showing another entry refreshes them)
--   Window:GetActionButton(id)        -- its button (for tests)
--
-- An action opening a Blizzard window closes this one, out of combat, so
-- that window comes to the front (Window:Close).
--
-- Each tab keeps its own details: the entry picked in its list, the entry
-- shown (a link followed opens in the same tab) and its Back history.
-- Switching tabs shows each as it was left, its page scrolled where it was;
-- before a pick the details pane says the tab's empty text. A tab no longer
-- available forgets them (its pick unmarked).
--
-- A tab registers itself at file load, after this file (search.lua, the
-- Encyclopedia tab; quests/tab.lua, the Quests tab):
--
--   Window:RegisterTab({
--       id = "quests", order = 2,                 -- its place among the tabs
--       title = function() return QUESTS_LABEL end, -- the window's title and the tab's
--                                                 -- tooltip (read when built: L is filled
--                                                 -- at ADDON_LOADED)
--       icon = "Interface\\Icons\\...",           -- its side tab's icon and the portrait
--       IsAvailable = function() return true end, -- optional: else its side tab is hidden
--       emptyText = function() end,               -- optional: the details pane's text before
--                                                 -- a pick (nil: the window's own)
--       -- Called once, as the window is built (or the tab registered after):
--       -- `pane`, the frame covering the left inset (its controls and its
--       -- List go there, list.lua), shown while the tab is selected.
--       Create = function(tab, pane) end,
--       OnShow = function(tab) end, OnHide = function(tab) end, -- optional: shown (selected,
--                                                 -- the window shown), or hidden or left
--       SetPicked = function(tab, entry) end,     -- optional: its entry picked changed (its row marked)
--       OnEntryShown = function(tab, entry) end,  -- optional: its details show another entry
--                                                 -- ({ kind, id, ids }, or nil): picked, a link
--                                                 -- followed, Back, the tab shown again
--       Redraw = function(tab, kind, id) end,     -- optional: rows drawn again (those of entry `id`
--                                                 -- of `kind`, or all without), progress or data changed
--       MovePick = function(tab, step) end,       -- optional: Up (-1) or Down (1) in its search box
--       PickCurrent = function(tab) end,          -- optional: Enter in its search box
--       FocusSearch = function(tab) end,          -- optional: the keyboard put in its search box
--                                                 -- (Window:FocusSearchBox), opened by a key that
--                                                 -- searches (the Encyclopedia key)
--       binding = "FOREVERENHANCED_...",          -- optional: its own key (see Keys)
--   })
--   Window:SelectTab(id)              -- shows the tab, and the window if hidden
--   Window:GetSelectedTab()           -- its id
--   Window:RefreshTabs()              -- a tab's availability changed
--   Window:Open(kind, id, ids, focus, tabID), Window:Toggle(focus, tabID)
--   Window:Pick(entry)                -- the selected tab's list's pick: shown, its history started anew
--   Window:HookSearchBox(tab, box)    -- a tab's search box: its keys (below); without a
--                                     -- tab, the details' own (the tabs' keys only)
--   Window:FocusSearchBox(box)        -- the keyboard put there, its text selected
--
-- Opened from elsewhere (Open without a tab: other features, the palette's
-- entries, the Encyclopedia key), the window shows the first tab by order,
-- the Encyclopedia tab: an entry opened there starts its history anew, its
-- list and search text kept.
--
-- Searches are per tab, never across tabs: a tab's search box searches its
-- own list.
--
-- Keys. In a tab's search box (HookSearchBox), Up and Down move through the
-- tab's list and Enter picks; a tab's own key (the Encyclopedia tab's is the
-- window's key) shows that tab, or closes the window when that tab is
-- already shown. The keyboard goes back to the game, but for a tab that
-- searches (FocusSearch): its box then takes it. Focused by a key press, a
-- box keeps the text it had (the key's own character isn't typed: the
-- palette drops what is typed on that frame the same way), selected, so
-- typing replaces it.
--
-- It is a UI panel (left area, closes on Escape), which needs a global frame
-- name; the panel manager does nothing in combat, so the frame is then shown
-- and hidden directly. It is built as it first opens, every tab registered by
-- then.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local Window = {}
Encyclopedia.Window = Window

local FRAME_NAME = "ForeverEnhancedEncyclopediaFrame"
local WIDTH, HEIGHT = 780, 540
-- Where the panel manager puts a left panel, from UIParent's top left.
local LEFT, TOP_OFFSET = 16, -116
local LIST_WIDTH = 300
-- The insets' top, from the frame's: under the portrait.
local TOP = 60
-- From the frame's sides and bottom to the insets, and between them.
local SIDE = 6
-- The button bar's height, under the details inset.
local BUTTON_BAR = 30
-- The bar's buttons: equal slots across the details, side by side, as the
-- quest log details' Abandon, Share and Track; the Wowhead link in the right
-- one, the entry's actions filling the others from the right.
local BUTTON_SLOTS = 3
-- A slot's: a third of the details' width (the frame's, but the list's and
-- the three margins).
local BUTTON_WIDTH = (WIDTH - LIST_WIDTH - SIDE * 3) / BUTTON_SLOTS
local BUTTON_HEIGHT = 22
local BUTTON_Y = -3
-- The first side tab, from the frame's top right, the next ones under it
-- (ProfessionsFrame's tabs).
local TAB_Y = -60
local TAB_GAP = 2

local frame, listInset, detailsPane, wowheadButton
-- Registered tabs, by order, and by id.
local tabs, tabsByID = {}, {}
-- Each built tab's frames: { pane, button (its side tab) }.
local parts = {}
-- Registered actions, by order, and by id; each built one's button.
local actions, actionsByID, actionButtons = {}, {}, {}
-- Each tab's details: { picked, shown, history, view }: the entry picked in
-- its list (which links lead on from), the entry shown, those shown before
-- it, and while the tab is left, how its page was seen (Details:GetView).
local states = {}
-- The tab shown (once the window is built).
local shownTab
-- The box a key press focused, until the next frame; its text then.
local focusedBox
local textWhenFocused = ""

local function IsAvailable(tab)
    return not tab.IsAvailable or tab:IsAvailable()
end

-- The first tab available, by order: the window's own (the Encyclopedia tab).
local function FirstAvailable()
    for _, tab in ipairs(tabs) do
        if IsAvailable(tab) then
            return tab
        end
    end
end

local function StateOf(tab)
    local state = states[tab]
    if not state then
        state = { history = {} }
        states[tab] = state
    end
    return state
end

-- Details ---------------------------------------------------------------------

-- The shown tab's details show `entry`, its actions following, the tab told
-- (OnEntryShown).
local function ShowEntry(entry)
    StateOf(shownTab).shown = entry
    Encyclopedia.Details:Show(entry and entry.kind, entry and entry.id, entry and entry.ids)
    wowheadButton:SetShown(entry ~= nil and Encyclopedia.Wowhead:HasPage(entry.kind))
    Window:RefreshActions()
    if shownTab.OnEntryShown then
        shownTab:OnEntryShown(entry)
    end
end

-- A link in the details, followed in the same tab: the entry shown goes in
-- its history.
local function OpenLink(kind, id)
    local state = StateOf(shownTab)
    if state.shown then
        table.insert(state.history, state.shown)
    end
    ShowEntry({ kind = kind, id = id })
end

local function GoBack()
    local previous = table.remove(StateOf(shownTab).history)
    if previous then
        ShowEntry(previous)
    end
end

-- The name of the entry Back returns to, or nil.
local function BackName()
    local history = shownTab and StateOf(shownTab).history or {}
    local previous = history[#history]
    if not previous then
        return nil
    end
    local record = Encyclopedia.Sources:GetGroup(previous.kind, previous.ids or { previous.id })
    return Describe:GetName(record)
end

local function ShowWowheadLink()
    local record = Encyclopedia.Details:GetShown()
    if not record then
        return
    end
    local title = record.name
    if record.kind == "item" then
        title = select(2, C_Item.GetItemInfo(record.id)) or title
    end
    Encyclopedia.Wowhead:ShowLink(record.kind, record.id, title or tostring(record.id))
end

-- Tabs --------------------------------------------------------------------------

-- The side tabs of the tabs available, one under the other, the shown one checked.
local function LayOutSideTabs()
    local previous
    for _, tab in ipairs(tabs) do
        local button = parts[tab] and parts[tab].button
        if button then
            local available = IsAvailable(tab)
            button:SetShown(available)
            button:SetChecked(tab == shownTab)
            if available then
                button:ClearAllPoints()
                if previous then
                    button:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -TAB_GAP)
                else
                    button:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, TAB_Y)
                end
                previous = button
            end
        end
    end
end

-- Shows the tab (available, built): its frames, the window's title and
-- portrait, its details as it left them; the tab it replaces hidden (each
-- told while the window shows).
local function ShowTab(tab)
    if tab ~= shownTab then
        local old = shownTab
        local visible = frame:IsShown()
        if old then
            -- Its page kept as seen: scrolled, its quests led to expanded.
            StateOf(old).view = Encyclopedia.Details:GetView()
            parts[old].pane:Hide()
            if visible and old.OnHide then
                old:OnHide()
            end
        end
        shownTab = tab
        parts[tab].pane:Show()
        frame:SetTitle(tab:title())
        frame:SetPortraitToAsset(tab.icon)
        Encyclopedia.Details:SetEmptyText(tab.emptyText and tab:emptyText() or nil)
        local state = StateOf(tab)
        ShowEntry(state.shown)
        Encyclopedia.Details:Restore(state.view)
        state.view = nil
        if visible and tab.OnShow then
            tab:OnShow()
        end
    end
    LayOutSideTabs()
end

local function BuildTab(tab)
    local pane = CreateFrame("Frame", nil, listInset)
    pane:SetPoint("TOPLEFT", listInset, "TOPLEFT")
    pane:SetPoint("BOTTOMRIGHT", listInset, "BOTTOMRIGHT")
    pane:Hide()

    -- As Professions' tabs: the icon filling the tab's art, a left click
    -- released over it selecting it (the template plays the tab sound).
    local button = CreateFrame("Frame", nil, frame, "LargeSideTabButtonTemplate")
    button:SetFillToInterior(true)
    button.Icon:SetTexture(tab.icon)
    button.tooltipText = tab:title()
    button:SetCustomOnMouseUpHandler(function(_, mouseButton, upInside)
        if mouseButton == "LeftButton" and upInside then
            Window:SelectTab(tab.id)
        end
    end)

    parts[tab] = { pane = pane, button = button }
    tab:Create(pane)
end

-- Actions -----------------------------------------------------------------------

-- A button of the bar, laid out by LayOutBar.
local function CreateBarButton()
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
    button:Hide()
    return button
end

-- The bar's buttons shown, side by side from the details' right: the
-- Wowhead link, then the actions by order.
local function LayOutBar()
    local right
    local function Place(button)
        button:ClearAllPoints()
        if button:IsShown() then
            if right then
                button:SetPoint("TOPRIGHT", right, "TOPLEFT")
            else
                button:SetPoint("TOPRIGHT", detailsPane, "BOTTOMRIGHT", 0, BUTTON_Y)
            end
            right = button
        end
    end
    Place(wowheadButton)
    for _, action in ipairs(actions) do
        Place(actionButtons[action])
    end
end

local function BuildAction(action)
    local button = CreateBarButton()
    button:SetText(action:text())
    button:SetScript("OnClick", function()
        local record = Encyclopedia.Details:GetShown()
        if record then
            action:OnClick(record)
        end
    end)
    actionButtons[action] = button
    if action.Create then
        action:Create(button)
    end
end

-- Keys --------------------------------------------------------------------------

-- The key as bindings name it, with the modifiers held ("CTRL-J").
local function WithModifiers(key)
    return (IsAltKeyDown() and "ALT-" or "")
        .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "")
        .. key
end

local function IsBoundTo(pressed, binding)
    for _, bound in ipairs({ GetBindingKey(binding) }) do
        if bound == pressed then
            return true
        end
    end
    return false
end

-- The available tab whose own key `pressed` is, or nil.
local function TabOfKey(pressed)
    for _, tab in ipairs(tabs) do
        if tab.binding and IsAvailable(tab) and IsBoundTo(pressed, tab.binding) then
            return tab
        end
    end
end

-- Window ------------------------------------------------------------------------

-- A pane like the Blizzard windows' insets: InsetFrameTemplate (NineSlicePanelTemplate
-- alone sets all its points on its parent, so it can't be sized).
local function CreateInset()
    return CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
end

local function CreateWindow()
    assert(FirstAvailable(), "the window has a tab")
    frame = CreateFrame("Frame", FRAME_NAME, UIParent, "PortraitFrameTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", LEFT, TOP_OFFSET)
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    table.insert(UISpecialFrames, FRAME_NAME)

    listInset = CreateInset()
    listInset:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDE, -TOP)
    listInset:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", SIDE, SIDE)
    listInset:SetWidth(LIST_WIDTH)

    detailsPane = CreateInset()
    detailsPane:SetPoint("TOPLEFT", listInset, "TOPRIGHT", SIDE, 0)
    detailsPane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -SIDE, BUTTON_BAR)
    Window.DetailsPane = detailsPane
    Encyclopedia.Details:Create(detailsPane, { open = OpenLink, back = GoBack, backName = BackName })
    Window:HookSearchBox(nil, Encyclopedia.Details.SearchBox)

    -- In the button bar, on the right: shown with an entry only.
    wowheadButton = CreateBarButton()
    wowheadButton:SetText(L["interface.encyclopedia.wowhead"])
    wowheadButton:SetScript("OnClick", ShowWowheadLink)
    Window.WowheadButton = wowheadButton
    for _, action in ipairs(actions) do
        BuildAction(action)
    end

    for _, tab in ipairs(tabs) do
        BuildTab(tab)
    end
    -- Its width counts the side tabs (as ProfessionsFrame's), so a panel
    -- opened beside it isn't put under them.
    local tabWidth = parts[tabs[1]].button:GetWidth()
    RegisterUIPanel(frame, { area = "left", pushable = 1, width = WIDTH + tabWidth })

    -- Hooked: the template's own OnShow stays.
    frame:HookScript("OnShow", function()
        if shownTab.OnShow then
            shownTab:OnShow()
        end
        if Encyclopedia.Progress:TakeChanges() then
            Encyclopedia.Details:Redraw()
        end
        -- What they read may have changed while it was hidden (actions
        -- refresh while it shows only).
        Window:RefreshActions()
    end)
    frame:HookScript("OnHide", function()
        if shownTab.OnHide then
            shownTab:OnHide()
        end
    end)
end

-- Adds a tab (see the header). Registered after the window is built, it is
-- built at once.
function Window:RegisterTab(tab)
    assert(type(tab.id) == "string" and not tabsByID[tab.id], "a tab needs a new id")
    assert(type(tab.order) == "number", "a tab needs an order")
    assert(type(tab.title) == "function" and tab.icon and tab.Create, "a tab needs a title, an icon and Create")
    tabsByID[tab.id] = tab
    table.insert(tabs, tab)
    table.sort(tabs, function(a, b)
        return a.order < b.order
    end)
    if frame then
        BuildTab(tab)
        self:RefreshTabs()
    end
end

-- Shows the tab `id`, and the window if it is hidden. Does nothing for a tab
-- not available.
function Window:SelectTab(id)
    local tab = tabsByID[id]
    if not (tab and IsAvailable(tab)) then
        return
    end
    if self:IsShown() then
        ShowTab(tab)
    else
        self:Open(nil, nil, nil, nil, id)
    end
end

function Window:GetSelectedTab()
    local tab = shownTab and IsAvailable(shownTab) and shownTab or FirstAvailable()
    return tab and tab.id
end

-- A tab's availability changed: the selected one left, the first available
-- takes its place; the side tabs follow. A tab gone forgets its details.
function Window:RefreshTabs()
    if frame then
        ShowTab(IsAvailable(shownTab) and shownTab or FirstAvailable())
    end
    for _, tab in ipairs(tabs) do
        if states[tab] and not IsAvailable(tab) then
            states[tab] = nil
            if tab.SetPicked then
                tab:SetPicked(nil)
            end
        end
    end
end

-- The tab's side tab (for tests).
function Window:GetTabButton(id)
    local tab = tabsByID[id]
    return tab and parts[tab] and parts[tab].button
end

-- Adds an entry's action (see the header). Registered after the window is
-- built, it is built at once.
function Window:RegisterAction(action)
    assert(type(action.id) == "string" and not actionsByID[action.id], "an action needs a new id")
    assert(type(action.order) == "number", "an action needs an order")
    assert(
        type(action.text) == "function" and action.IsShown and action.OnClick,
        "an action needs text, IsShown and OnClick"
    )
    actionsByID[action.id] = action
    table.insert(actions, action)
    table.sort(actions, function(a, b)
        return a.order < b.order
    end)
    if frame then
        BuildAction(action)
        self:RefreshActions()
    end
end

-- The actions shown under the entry shown, laid out again.
function Window:RefreshActions()
    if not frame then
        return
    end
    local record = Encyclopedia.Details:GetShown()
    for _, action in ipairs(actions) do
        local button = actionButtons[action]
        local shown = record ~= nil and action:IsShown(record) == true
        if shown then
            button:SetText(action:text(record))
        end
        button:SetShown(shown)
    end
    LayOutBar()
end

-- The action's button, once the window is built (for tests).
function Window:GetActionButton(id)
    local action = actionsByID[id]
    return action and actionButtons[action]
end

-- Whether the window shows the tab `id`.
function Window:IsTabShown(id)
    return self:IsShown() and shownTab ~= nil and shownTab == tabsByID[id]
end

-- An entry picked in the selected tab's list (or opened from elsewhere):
-- shown, the tab's history started anew, the tab told (its row marked).
function Window:Pick(entry)
    local state = StateOf(shownTab)
    state.picked = entry
    wipe(state.history)
    ShowEntry(entry)
    if shownTab.SetPicked then
        shownTab:SetPicked(entry)
    end
end

-- The entry picked in the selected tab.
function Window:GetPicked()
    return shownTab and StateOf(shownTab).picked
end

function Window:IsShown()
    return frame ~= nil and frame:IsShown()
end

-- Opens the window on the tab `tabID` (else the first, the Encyclopedia
-- tab), on the entry `id` of `kind` if given (`ids`: every ID of a grouped
-- name), its history started anew. `focus`: the keyboard goes to the tab's
-- search box (opened to search: the Encyclopedia key or the palette's
-- command; not on an entry or another tab, where it would keep the movement
-- keys from the game).
function Window:Open(kind, id, ids, focus, tabID)
    if not frame then
        CreateWindow()
    end
    local tab = tabID and tabsByID[tabID]
    if not (tab and IsAvailable(tab)) then
        tab = FirstAvailable()
    end
    ShowTab(tab)
    if kind then
        self:Pick({ kind = kind, id = id, ids = ids })
    end
    -- In front, wherever it's opened from: above the world map (a marker's
    -- click) while that is shown, its panels' strata otherwise.
    frame:SetFrameStrata(WorldMapFrame:IsShown() and "HIGH" or "MEDIUM")
    if not frame:IsShown() then
        ShowUIPanel(frame)
        if not frame:IsShown() then
            frame:Show()
        end
    end
    frame:Raise()
    if focus and tab.FocusSearch then
        tab:FocusSearch()
    end
end

function Window:Close()
    if self:IsShown() then
        HideUIPanel(frame)
        if frame:IsShown() then
            frame:Hide()
        end
    end
end

-- `focus`: see Open. Closed when shown on the tab `tabID` (any tab without
-- one), else opened on it.
function Window:Toggle(focus, tabID)
    if self:IsShown() and (tabID == nil or self:IsTabShown(tabID)) then
        self:Close()
    else
        self:Open(nil, nil, nil, focus, tabID)
    end
end

-- Puts the keyboard in a tab's search box, from a key press: its text kept
-- (the key's character typed on this frame is undone) and selected, typing
-- replacing it.
function Window:FocusSearchBox(box)
    textWhenFocused = box:GetText()
    box:SetFocus()
    box:HighlightText()
    focusedBox = box
    C_Timer.After(0, function()
        focusedBox = nil
    end)
end

-- A tab's search box (SearchBoxTemplate), hooked: Up, Down and Enter go to
-- the tab's list (MovePick, PickCurrent); a tab's key (the window's key, the
-- Encyclopedia tab's) shows that tab, or closes the window when it shows it.
-- Without a tab (the details' own box, searching the page), the tabs' keys only.
function Window:HookSearchBox(tab, box)
    box:HookScript("OnKeyDown", function(self, key)
        local target = TabOfKey(WithModifiers(key))
        if target then
            self:ClearFocus()
            if Window:IsTabShown(target.id) then
                Window:Close()
            else
                Window:Open(nil, nil, nil, true, target.id)
            end
        elseif (key == "UP" or key == "DOWN") and tab and tab.MovePick then
            tab:MovePick(key == "UP" and -1 or 1)
        end
    end)
    box:HookScript("OnEnterPressed", function()
        if tab and tab.PickCurrent then
            tab:PickCurrent()
        end
    end)
    box:HookScript("OnTextChanged", function(self, userInput)
        if userInput and focusedBox == self then
            -- Changed back to it, selected again.
            self:SetText(textWhenFocused)
            self:HighlightText()
        end
    end)
end

-- The shown tab's rows are drawn again: all of them, the player's progress
-- changed (progress.lua); with `kind`, those showing the entry `id` of `kind`,
-- its data loaded (loader.lua).
function Window:Redraw(kind, id)
    if self:IsShown() and shownTab.Redraw then
        shownTab:Redraw(kind, id)
    end
end

-- The command palette opens it, like its key, ready to search (shown: the
-- keyboard put in the search box).
ns:AddCommand(Encyclopedia, {
    id = "open",
    run = function()
        Window:Open(nil, nil, nil, true)
    end,
})
