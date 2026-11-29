-- The journal window: the search box, the type filter and the results on the
-- left, the entry chosen on the right (details.lua), its Back above it, the
-- results' count and the entry's Wowhead link under them.
--
-- A result row (Describe:CreateEntryRow): the entry's icon (its shape says
-- the kind: an NPC's round portrait, an item's square icon), its name, a grey
-- line saying what or where it is, and on the right an NPC's or a quest's
-- level colored by difficulty, an NPC's rank under it (a quest's faction, for
-- one of the other faction only, listed after the player's). A quest's mark and a
-- spell's check say the player's progress (progress.lua; a spell's when a
-- rank is known). The row of the result the shown entry was opened from stays
-- marked while links lead on.
--
-- Keys, in the search box: Up and Down move through the results, showing
-- each; Enter shows the one picked (the first by default). Opened by its key,
-- the window puts the keyboard in the search box (the key's own character
-- isn't typed: the text it had is put back, as the palette drops what is
-- typed on that frame), its last search still there.
--
-- It is a UI panel (left area, closes on Escape), which needs a global frame
-- name; the panel manager does nothing in combat, so the frame is then shown
-- and hidden directly. Results come from the search index (index.lua), built
-- as the window first opens; a search runs on the frame after the last
-- keystroke. Rows are our own buttons, scrolled with the mouse wheel.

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
-- The insets' top and bottom, from the frame's: below the search box, above the bottom bar.
local TOP, BOTTOM = 60, 28
-- From the frame's sides to the insets, and between them.
local SIDE = 6
-- The search box, after the portrait, and the type filter after it.
local SEARCH_X, SEARCH_Y = 66, -33
local SEARCH_WIDTH, SEARCH_HEIGHT = 170, 20
local DROPDOWN_GAP, DROPDOWN_WIDTH = 8, 120
local LIST_INSET = 4
local SCROLL_WIDTH = 6
local SCROLL_THUMB_MIN_HEIGHT = 16
local ROW_HEIGHT = 36
local ROW_ICON_SIZE = 26
-- The icon, centered on the row's left this far in.
local ROW_ICON_X = 8
local LEVEL_WIDTH = 44
-- The status text's margins in the list; the count's, under it.
local STATUS_MARGIN = 20
local COUNT_X = 6
local WOWHEAD_HEIGHT = 22
local WOWHEAD_Y = -3
local PORTRAIT = "Interface\\Icons\\INV_Misc_Book_09"

local frame, searchBox, dropdown, list, scrollThumb, countText, listEmptyText, wowheadButton
-- Each row's entry, { kind, id, ids }, is row.entry.
local rows = {}

local kindFilter -- nil: every kind
local results, total = {}, 0
local offset = 0
-- The result picked in the list ({ kind, id, ids }), which links lead on from.
local picked
-- The entry shown in the details, and those shown before it from links.
local shownEntry
local history = {}
local searchQueued = false
-- Set from the key press that opened the window until the next frame; the
-- search box's text then.
local justOpened = false
local textWhenOpened = ""

local function VisibleRows()
    return math.floor((HEIGHT - TOP - BOTTOM - LIST_INSET * 2) / ROW_HEIGHT)
end

local DrawScrollThumb

-- Results ---------------------------------------------------------------------

local function SameEntry(a, b)
    return a ~= nil and b ~= nil and a.kind == b.kind and a.id == b.id
end

local function DrawRows()
    for index, row in ipairs(rows) do
        local entry = results[offset + index]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry then
            local record, subtitle
            if entry.kind == "spell" then
                -- Every rank in one entry: the first's record, under its skill line, not a rank.
                record = Encyclopedia.Sources:Get(entry.kind, entry.id)
                subtitle = record and (record.skillName or "")
            else
                record = Encyclopedia.Sources:GetGroup(entry.kind, entry.ids or { entry.id })
            end
            local level, color, rank
            if record and (entry.kind == "npc" or entry.kind == "quest") then
                level, color = Describe:GetLevel(record)
            end
            if record and entry.kind == "npc" then
                rank = Describe:GetRank(record)
            elseif record and entry.kind == "quest" then
                rank = Describe:GetOtherFaction(record)
            end
            Describe:DrawEntryRow(row, entry.kind, record, level, color, rank, subtitle)
            if record and entry.kind == "spell" then
                Describe:ShowKnown(row, Encyclopedia.Progress:IsAnyRankKnown(record))
            end
            row.Selected:SetShown(SameEntry(entry, picked))
        end
    end
    DrawScrollThumb()
end

local function ListStatus()
    local text = searchBox:GetText()
    -- Without our data addon (missing), nothing is named: nothing to find.
    if not Encyclopedia.Database:IsAvailable() then
        return L["interface.encyclopedia.noData"]
    elseif ns:FoldSearchText(text) == "" then
        return L["interface.encyclopedia.typeToSearch"]
    elseif total == 0 then
        return Encyclopedia.Index:IsReady() and L["interface.encyclopedia.noResults"]
            or L["interface.encyclopedia.loading"]
    end
end

local function DrawList()
    DrawRows()
    local status = ListStatus()
    listEmptyText:SetShown(status ~= nil)
    listEmptyText:SetText(status or "")
    countText:SetShown(total > 0)
    countText:SetText(L["interface.encyclopedia.results"]:format(total))
end

local function Search()
    searchQueued = false
    if not frame or not frame:IsShown() then
        return
    end
    results, total = Encyclopedia.Index:Search(searchBox:GetText(), kindFilter)
    offset = 0
    DrawList()
end

-- On the frame after the last keystroke.
local function QueueSearch()
    if not searchQueued then
        searchQueued = true
        C_Timer.After(0, Search)
    end
end

local function Scroll(delta)
    local maxOffset = math.max(0, #results - VisibleRows())
    offset = math.max(0, math.min(maxOffset, offset - delta))
    DrawRows()
end

-- Keeps the result at `index` among the rows shown.
local function ScrollTo(index)
    if index <= offset then
        offset = index - 1
    elseif index > offset + VisibleRows() then
        offset = index - VisibleRows()
    end
end

-- Details ---------------------------------------------------------------------

local function ShowEntry(entry)
    shownEntry = entry
    Encyclopedia.Details:Show(entry and entry.kind, entry and entry.id, entry and entry.ids)
    wowheadButton:SetShown(entry ~= nil)
    DrawRows()
end

-- A result picked in the list: shown, its history started anew.
local function Pick(entry)
    picked = entry
    wipe(history)
    ShowEntry(entry)
end

-- A link in the details: the entry shown goes in the history.
local function OpenLink(kind, id)
    if shownEntry then
        table.insert(history, shownEntry)
    end
    ShowEntry({ kind = kind, id = id })
end

local function GoBack()
    local previous = table.remove(history)
    if previous then
        ShowEntry(previous)
    end
end

-- The name of the entry Back returns to, or nil.
local function BackName()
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

-- Keys --------------------------------------------------------------------------

local function PickedIndex()
    for index, entry in ipairs(results) do
        if SameEntry(entry, picked) then
            return index
        end
    end
end

local function MovePick(step)
    if #results == 0 then
        return
    end
    local index = PickedIndex()
    index = index and math.max(1, math.min(#results, index + step)) or 1
    ScrollTo(index)
    Pick(results[index])
end

-- The key as bindings name it, with the modifiers held ("CTRL-J").
local function WithModifiers(key)
    return (IsAltKeyDown() and "ALT-" or "")
        .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "")
        .. key
end

-- The window's own key, which the search box takes while it has the keyboard.
local function IsWindowKey(key)
    local pressed = WithModifiers(key)
    for _, bound in ipairs({ GetBindingKey(Encyclopedia.BINDING) }) do
        if bound == pressed then
            return true
        end
    end
    return false
end

local function OnSearchKeyDown(self, key)
    if key == "UP" then
        MovePick(-1)
    elseif key == "DOWN" then
        MovePick(1)
    elseif IsWindowKey(key) then
        self:ClearFocus()
        Window:Close()
    end
end

local function OnSearchEnter()
    if #results > 0 then
        Pick(results[PickedIndex() or 1])
    end
end

local function OnSearchTextChanged(self, userInput)
    if userInput and justOpened then
        self:SetText(textWhenOpened)
        return
    end
    QueueSearch()
end

-- Frame -----------------------------------------------------------------------

local function OnRowClick(row)
    if row.entry then
        Pick(row.entry)
    end
end

local function OnRowEnter(row)
    local entry = row.entry
    if entry then
        Describe:SetEntryTooltip(row, entry.kind, entry.id)
    end
end

local function CreateRow(index)
    local row = Describe:CreateEntryRow(list, ROW_ICON_SIZE, ROW_ICON_X, LEVEL_WIDTH)
    row:SetHeight(ROW_HEIGHT)
    local top = -LIST_INSET - (index - 1) * ROW_HEIGHT
    row:SetPoint("TOPLEFT", list, "TOPLEFT", LIST_INSET, top)
    row:SetPoint("TOPRIGHT", list, "TOPRIGHT", -LIST_INSET - SCROLL_WIDTH, top)
    Describe:AddSelectedTexture(row)
    row:SetScript("OnClick", OnRowClick)
    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- A pane like the Blizzard windows' insets: InsetFrameTemplate (NineSlicePanelTemplate
-- alone sets all its points on its parent, so it can't be sized).
local function CreateInset()
    return CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
end

-- Where the rows shown sit among the results, along the list's right edge.
function DrawScrollThumb()
    local visible = VisibleRows()
    if #results <= visible then
        scrollThumb:Hide()
        return
    end
    local track = list:GetHeight() - LIST_INSET * 2
    local height = math.max(SCROLL_THUMB_MIN_HEIGHT, track * visible / #results)
    local top = (track - height) * offset / (#results - visible)
    scrollThumb:SetHeight(height)
    scrollThumb:ClearAllPoints()
    scrollThumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -LIST_INSET, -LIST_INSET - top)
    scrollThumb:Show()
end

local function GenerateKindMenu(_, rootDescription)
    rootDescription:CreateRadio(L["interface.encyclopedia.allKinds"], function()
        return kindFilter == nil
    end, function()
        Window:SetKindFilter(nil)
    end)
    for _, kind in ipairs(Encyclopedia.Kinds:List()) do
        if Encyclopedia.Sources:HasNames(kind.id) then
            rootDescription:CreateRadio(Encyclopedia.Kinds:GetName(kind.id), function()
                return kindFilter == kind.id
            end, function()
                Window:SetKindFilter(kind.id)
            end)
        end
    end
end

local function CreateWindow()
    frame = CreateFrame("Frame", FRAME_NAME, UIParent, "PortraitFrameTemplate")
    frame:Hide()
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", LEFT, TOP_OFFSET)
    frame:SetToplevel(true)
    frame:EnableMouse(true)
    frame:SetTitle(L["interface.encyclopedia.title"])
    frame:SetPortraitToAsset(PORTRAIT)
    RegisterUIPanel(frame, { area = "left", pushable = 1, width = WIDTH })
    table.insert(UISpecialFrames, FRAME_NAME)

    searchBox = CreateFrame("EditBox", nil, frame, "SearchBoxTemplate")
    searchBox:SetSize(SEARCH_WIDTH, SEARCH_HEIGHT)
    searchBox:SetPoint("TOPLEFT", SEARCH_X, SEARCH_Y)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", OnSearchTextChanged)
    searchBox:HookScript("OnKeyDown", OnSearchKeyDown)
    searchBox:HookScript("OnEnterPressed", OnSearchEnter)
    Window.SearchBox = searchBox

    dropdown = CreateFrame("DropdownButton", nil, frame, "WowStyle1DropdownTemplate")
    dropdown:SetWidth(DROPDOWN_WIDTH)
    dropdown:SetPoint("LEFT", searchBox, "RIGHT", DROPDOWN_GAP, 0)
    dropdown:SetupMenu(GenerateKindMenu)
    Window.Dropdown = dropdown

    list = CreateInset()
    list:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDE, -TOP)
    list:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", SIDE, BOTTOM)
    list:SetWidth(LIST_WIDTH)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        Scroll(delta)
    end)
    Window.List = list
    for index = 1, VisibleRows() do
        rows[index] = CreateRow(index)
    end
    scrollThumb = list:CreateTexture(nil, "OVERLAY")
    scrollThumb:SetWidth(SCROLL_WIDTH - 2)
    scrollThumb:SetColorTexture(1, 0.82, 0, 0.35)
    scrollThumb:Hide()
    listEmptyText = list:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    listEmptyText:SetPoint("CENTER")
    listEmptyText:SetWidth(LIST_WIDTH - STATUS_MARGIN * 2)

    countText = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    countText:SetPoint("LEFT", list, "BOTTOMLEFT", COUNT_X, -BOTTOM / 2)

    local detailsPane = CreateInset()
    detailsPane:SetPoint("TOPLEFT", list, "TOPRIGHT", SIDE, 0)
    detailsPane:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -SIDE, BOTTOM)
    Window.DetailsPane = detailsPane
    Encyclopedia.Details:Create(detailsPane, { open = OpenLink, back = GoBack, backName = BackName })

    -- In the bottom bar, under the details: shown with an entry only.
    wowheadButton = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    wowheadButton:SetHeight(WOWHEAD_HEIGHT)
    wowheadButton:SetText(L["interface.encyclopedia.wowhead"])
    wowheadButton:FitToText()
    wowheadButton:SetPoint("TOPRIGHT", detailsPane, "BOTTOMRIGHT", 0, WOWHEAD_Y)
    wowheadButton:SetScript("OnClick", ShowWowheadLink)
    wowheadButton:Hide()
    Window.WowheadButton = wowheadButton

    -- Hooked: the template's own OnShow stays.
    frame:HookScript("OnShow", function()
        Encyclopedia.Index:Build()
        QueueSearch()
        if Encyclopedia.Progress:TakeChanges() then
            Encyclopedia.Details:Redraw()
        end
    end)
end

-- Built: results found while it loaded now find everything.
Encyclopedia.Index:OnReady(function()
    if frame and frame:IsShown() then
        QueueSearch()
    end
end)

function Window:IsShown()
    return frame ~= nil and frame:IsShown()
end

-- Opens the window, on the entry `id` of `kind` if given (`ids`: every ID of
-- a grouped name). `focus`: the keyboard goes to the search box (opened to
-- search: by the window's key or the palette's command; not on an entry,
-- where it would keep the movement keys from the game).
function Window:Open(kind, id, ids, focus)
    if not frame then
        CreateWindow()
    end
    if kind then
        Pick({ kind = kind, id = id, ids = ids })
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
    if focus then
        textWhenOpened = searchBox:GetText()
        searchBox:SetFocus()
        justOpened = true
        C_Timer.After(0, function()
            justOpened = false
        end)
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

-- `focus`: see Open.
function Window:Toggle(focus)
    if self:IsShown() then
        self:Close()
    else
        self:Open(nil, nil, nil, focus)
    end
end

function Window:SetKindFilter(kind)
    kindFilter = kind
    if dropdown then
        dropdown:GenerateMenu()
    end
    Search()
end

-- The entry `id` of `kind` changed (an item's data loaded): the rows showing
-- it are drawn again.
function Window:RedrawEntry(kind, id)
    if not self:IsShown() then
        return
    end
    for _, row in ipairs(rows) do
        if row.entry and row.entry.kind == kind and row.entry.id == id then
            DrawRows()
            return
        end
    end
end

-- The rows shown are drawn again: the player's progress changed (progress.lua).
function Window:RedrawRows()
    if self:IsShown() then
        DrawRows()
    end
end

-- The entries listed, best first, and how many match (for tests).
function Window:GetResults()
    return results, total
end

-- The rows shown, in order (for tests).
function Window:GetRows()
    local shown = {}
    for _, row in ipairs(rows) do
        if row:IsShown() then
            table.insert(shown, row)
        end
    end
    return shown
end

function Window:GetListStatus()
    return listEmptyText:IsShown() and listEmptyText:GetText() or nil
end

-- The command palette opens it, like its key, ready to search.
ns:AddCommand(Encyclopedia, {
    id = "open",
    run = function()
        Window:Toggle(true)
    end,
})
