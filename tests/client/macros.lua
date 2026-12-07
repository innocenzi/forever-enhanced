-- The fake client's macros and the macro window.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local FindFrame = client.FindFrame

-- The macro icon picker (Blizzard_MacroUI, load-on-demand): MacroPopupFrame,
-- an IconSelectorPopupFrameTemplate. Its icons: world.macroIcons, by icon type
-- (the client's GetMacroIcons and GetMacroItemIcons, with repeats), the
-- spellbook's first; a few are paths, like GetLooseMacroIcons'.
world.macroIcons = {
    Spell = {
        [[INTERFACE\ICONS\INV_MISC_QUESTIONMARK]],
        132090, -- ability_backstab (Backstab)
        136189, -- spell_shadow_ritualofsacrifice (Sinister Strike)
        135807, -- spell_fire_fireball
        135808, -- spell_fire_fireball02
        135809, -- spell_fire_firebolt
        132090,
    },
    Item = {
        135807,
        134414, -- inv_misc_rune_01
        133784, -- inv_misc_coin_01
    },
}
local ICON_TYPES = { "Spell", "Item" }

-- Macros, per tab: { name, icon, body, shownIcon }. `icon` is the one the
-- player picked (C_Macro.GetSelectedMacroIcon), `shownIcon` what GetMacroInfo
-- shows instead, like a question mark macro showing its spell's icon. The
-- client keeps each tab sorted by name. Indexes: account macros first, then
-- character macros after MAX_ACCOUNT_MACROS.
world.macros = { account = {}, character = {} }
CLICK_BINDING_BUTTON_DISABLED = "Disabled while in click binding mode"

function InClickBindingMode()
    return world.clickBinding == true
end

local function MacroAt(index)
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    if index > base then
        return world.macros.character[index - base]
    end
    return world.macros.account[index]
end

function GetNumMacros()
    return #world.macros.account, #world.macros.character
end

function GetMacroInfo(index)
    local macro = MacroAt(index)
    if macro then
        return macro.name, macro.shownIcon or macro.icon, macro.body
    end
end

C_Macro = {}

function C_Macro.GetSelectedMacroIcon(index)
    local macro = MacroAt(index)
    return macro and macro.icon
end

-- After the macros of the same name, like a stable sort.
function CreateMacro(name, icon, body, perCharacter)
    assert(not world.inCombat, "ADDON_ACTION_BLOCKED: CreateMacro")
    local macros = perCharacter and world.macros.character or world.macros.account
    local max = perCharacter and Constants.MacroConsts.MAX_CHARACTER_MACROS or Constants.MacroConsts.MAX_ACCOUNT_MACROS
    assert(#macros < max, "no room for another macro")
    local position = #macros + 1
    for index, macro in ipairs(macros) do
        if macro.name > name then
            position = index
            break
        end
    end
    table.insert(macros, position, { name = name, icon = icon, body = body or "" })
    world:Fire("UPDATE_MACROS")
    return position + (perCharacter and Constants.MacroConsts.MAX_ACCOUNT_MACROS or 0)
end

function EditMacro(index, name, icon, body)
    assert(not world.inCombat, "ADDON_ACTION_BLOCKED: EditMacro")
    local macro = assert(MacroAt(index), "no macro")
    macro.name = name or macro.name
    macro.icon = icon or macro.icon
    macro.body = body or macro.body
    world:Fire("UPDATE_MACROS")
    return index
end

function PanelTemplates_GetSelectedTab(frame)
    return frame.selectedTab
end

-- MacroFrame (MacroFrameMixin): its tabs, the selected macro, its text and the
-- buttons along the bottom.
local function LoadMacroFrame()
    local frame = CreateFrame("Frame", "MacroFrame", UIParent)
    frame:Hide()
    frame.MacroSelector = CreateFrame("Frame", nil, frame)
    function frame.MacroSelector:SetSelectedIndex(index)
        self.selectedIndex = index
    end
    function frame.MacroSelector:GetSelectedIndex()
        return self.selectedIndex
    end
    local text = CreateFrame("EditBox", "MacroFrameText", frame)
    text:HookScript("OnTextChanged", function(_, userInput)
        if userInput then
            frame.textChanged = true
        end
    end)
    -- The buttons, at their XML anchors.
    local background = CreateFrame("Frame", "MacroFrameSelectedMacroBackground", frame)
    background:SetPoint("TOPLEFT", 5, -218)
    local scrollFrame = CreateFrame("ScrollFrame", "MacroFrameScrollFrame", frame)
    scrollFrame:SetPoint("TOPLEFT", background, "BOTTOMLEFT", 11, -13)
    local function AddButton(name, ...)
        local button = CreateFrame("Button", name, frame, "UIPanelButtonTemplate")
        button:SetPoint(...)
    end
    AddButton("MacroEditButton", "TOPLEFT", background, "TOPLEFT", 55, -30)
    AddButton("MacroCancelButton", "BOTTOMRIGHT", scrollFrame, "TOPRIGHT", 25, 10)
    AddButton("MacroSaveButton", "BOTTOM", MacroCancelButton, "TOP", 0, 15)
    AddButton("MacroDeleteButton", "BOTTOMLEFT", frame, "BOTTOMLEFT", 4, 4)
    AddButton("MacroNewButton", "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -82, 4)
    AddButton("MacroExitButton", "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 4)

    function frame:ChangeTab(tab)
        self:SaveMacro()
        self.selectedTab = tab
        self.macroBase = tab == 1 and 0 or Constants.MacroConsts.MAX_ACCOUNT_MACROS
        self.macroMax = tab == 1 and Constants.MacroConsts.MAX_ACCOUNT_MACROS
            or Constants.MacroConsts.MAX_CHARACTER_MACROS
        self:Update()
        self:SelectMacro(1, true)
    end
    function frame:GetMacroDataIndex(index)
        return self.macroBase + index
    end
    function frame:GetSelectedIndex()
        return self.MacroSelector:GetSelectedIndex()
    end
    function frame:Update()
        self:UpdateButtons()
    end
    -- MacroFrameMixin:UpdateButtons shows the selected macro's details, or hides them.
    function frame:UpdateButtons()
        MacroEditButton:SetShown(self:GetSelectedIndex() ~= nil)
        local numMacros = select(self.selectedTab, GetNumMacros())
        MacroNewButton:SetEnabled(numMacros < self.macroMax and not InClickBindingMode())
        local editable = self:GetSelectedIndex() ~= nil and not MacroPopupFrame:IsShown() and not InClickBindingMode()
        MacroEditButton:SetEnabled(editable)
        MacroDeleteButton:SetEnabled(editable)
    end
    function frame:SelectMacro(index)
        local count = select(self.selectedTab, GetNumMacros())
        if not index or index > count then
            index = count > 0 and 1 or nil
        end
        self.MacroSelector:SetSelectedIndex(index)
        if index then
            local _, _, body = GetMacroInfo(self:GetMacroDataIndex(index))
            MacroFrameText:SetText(body)
        end
        self:UpdateButtons()
    end
    function frame:SaveMacro()
        local index = self:GetSelectedIndex()
        if self.textChanged and index then
            EditMacro(self:GetMacroDataIndex(index), nil, nil, MacroFrameText:GetText())
            self:SelectMacro(index)
            self.textChanged = nil
        end
    end
    frame:SetScript("OnShow", function(self)
        self:RegisterEvent("UPDATE_MACROS")
        self:ChangeTab(1)
    end)
    frame:SetScript("OnHide", function(self)
        MacroPopupFrame:Hide()
        self:UnregisterEvent("UPDATE_MACROS")
        self:SaveMacro()
    end)
    frame:SetScript("OnEvent", function(self, event)
        if event == "UPDATE_MACROS" then
            self:Update()
            self:SelectMacro(self.MacroSelector:GetSelectedIndex())
        end
    end)
end

local function LoadMacroUI()
    LoadMacroFrame()
    local popup = CreateFrame("Frame", "MacroPopupFrame", UIParent)
    popup:Hide()
    popup.iconFilter = "All"
    popup.BorderBox = CreateFrame("Frame", nil, popup)
    popup.BorderBox.IconTypeDropdown = CreateFrame("DropdownButton", nil, popup.BorderBox, "WowStyle1DropdownTemplate")
    local selectedArea = CreateFrame("Frame", nil, popup.BorderBox)
    popup.BorderBox.SelectedIconArea = selectedArea
    selectedArea.SelectedIconButton = CreateFrame("Button", nil, selectedArea)
    function selectedArea.SelectedIconButton:SetIconTexture(icon)
        self.icon = icon
    end
    function selectedArea.SelectedIconButton:GetIconTexture()
        return self.icon
    end

    -- ScrollBoxSelectorMixin: `scrolledTo` is the index scrolled to.
    local selector = CreateFrame("Frame", nil, popup)
    popup.IconSelector = selector
    selector.ScrollBox = CreateFrame("Frame", nil, selector)
    function selector.ScrollBox:ScrollToBegin()
        selector.scrolledTo = 1
    end
    function selector:SetSelectionsDataProvider(getSelectionByIndex, getNumSelections)
        self.getSelectionByIndex = getSelectionByIndex
        self.getNumSelections = getNumSelections
    end
    function selector:GetNumSelections()
        return self.getNumSelections and self.getNumSelections() or 0
    end
    function selector:GetSelection(index)
        return self.getSelectionByIndex(index)
    end
    function selector:SetSelectedIndex(index)
        self.selectedIndex = index
    end
    function selector:GetSelectedIndex()
        return self.selectedIndex
    end
    function selector:ScrollToSelectedIndex()
        self.scrolledTo = self.selectedIndex or 1
    end
    -- A click on the button showing `index`.
    function selector:OnSelection(index)
        selectedArea.SelectedIconButton:SetIconTexture(self:GetSelection(index))
        self:SetSelectedIndex(index)
    end

    -- IconSelectorPopupFrameTemplateMixin and MacroPopupFrameMixin.
    local function RequestedIcons()
        local icons = {}
        for _, iconType in ipairs(ICON_TYPES) do
            if popup.iconFilter == "All" or popup.iconFilter == iconType then
                for _, icon in ipairs(world.macroIcons[iconType]) do
                    table.insert(icons, icon)
                end
            end
        end
        return icons
    end
    function popup:GetNumIcons()
        return #RequestedIcons()
    end
    function popup:GetIconByIndex(index)
        return RequestedIcons()[index]
    end
    function popup:GetIndexOfIcon(icon)
        return tIndexOf(RequestedIcons(), icon)
    end
    function popup:ReevaluateSelectedIcon()
        selector:SetSelectedIndex(self:GetIndexOfIcon(selectedArea.SelectedIconButton:GetIconTexture()))
    end
    function popup:SetIconFilterInternal(filter)
        if self.iconFilter ~= filter then
            self.iconFilter = filter
            self:ReevaluateSelectedIcon()
        end
    end
    -- The player dropped a spell or an item showing `icon` on the picker.
    function popup:SetIconFromMouse(icon)
        selector:SetSelectedIndex(self:GetIndexOfIcon(icon))
        selector:ScrollToSelectedIndex()
        selectedArea.SelectedIconButton:SetIconTexture(icon)
    end
    function popup:Update()
        selector:SetSelectedIndex(self:GetIndexOfIcon(selectedArea.SelectedIconButton:GetIconTexture()))
        selector:SetSelectionsDataProvider(
            GenerateClosure(self.GetIconByIndex, self),
            GenerateClosure(self.GetNumIcons, self)
        )
        selector:ScrollToSelectedIndex()
    end
    -- MacroPopupFrameMixin enables and disables MacroFrame's buttons itself.
    popup:SetScript("OnShow", function(self)
        self:SetIconFilterInternal("All")
        self:Update()
        MacroEditButton:Disable()
        MacroDeleteButton:Disable()
        MacroNewButton:Disable()
    end)
    popup:SetScript("OnHide", function()
        MacroEditButton:Enable()
        MacroDeleteButton:Enable()
        MacroNewButton:SetEnabled(select(MacroFrame.selectedTab or 1, GetNumMacros()) < (MacroFrame.macroMax or 0))
    end)

    world.loadedAddOns.Blizzard_MacroUI = true
    world:Fire("ADDON_LOADED", "Blizzard_MacroUI")
end

-- The player edits a macro whose icon is `icon` (default: the first one).
function world:OpenMacroIcons(icon)
    if not MacroPopupFrame then
        LoadMacroUI()
    end
    MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:SetIconTexture(icon or self.macroIcons.Spell[1])
    MacroPopupFrame:Show()
end

function world:CloseMacroIcons()
    MacroPopupFrame:Hide()
end

function world:MacroIconSearchBox()
    for _, frame in ipairs(self.frames) do
        if frame.template == "SearchBoxTemplate" and frame.parent == MacroPopupFrame.BorderBox.IconTypeDropdown then
            return frame
        end
    end
end

-- The player types in the picker's search box.
function world:SearchMacroIcons(text)
    local box = assert(self:MacroIconSearchBox(), "no macro icon search box")
    box.text = text
    box:RunScript("OnTextChanged", true)
end

-- The icons the grid shows, the selected one in brackets: "132090 [135807]".
function world:MacroIcons()
    local selector = MacroPopupFrame.IconSelector
    local icons = {}
    for index = 1, selector:GetNumSelections() do
        local icon = tostring(selector:GetSelection(index))
        table.insert(icons, index == selector:GetSelectedIndex() and "[" .. icon .. "]" or icon)
    end
    return table.concat(icons, " ")
end

function world:ClickMacroIcon(index)
    MacroPopupFrame.IconSelector:OnSelection(index)
end

-- The player picks "All", "Spell" or "Item" in the icon type dropdown.
function world:ChooseMacroIconType(filter)
    MacroPopupFrame:SetIconFilterInternal(filter)
end

function world:SelectedMacroIcon()
    return MacroPopupFrame.BorderBox.SelectedIconArea.SelectedIconButton:GetIconTexture()
end

-- The player opens the macro window on its General tab (1) or its character tab (2).
function world:OpenMacros(tab)
    if not MacroFrame then
        LoadMacroUI()
    end
    MacroFrame:Show()
    if tab and tab ~= 1 then
        MacroFrame:ChangeTab(tab)
    end
end

-- The player clicks the macro at `index` in the open tab.
function world:SelectMacro(index)
    MacroFrame:SaveMacro()
    MacroFrame:SelectMacro(index)
end

-- The player types `text` as the selected macro's text.
function world:TypeMacroText(text)
    MacroFrameText.text = text
    MacroFrameText:RunScript("OnTextChanged", true)
end

-- The player clicks Save (MacroFrameSaveButton_OnClick).
function world:ClickMacroSave()
    MacroFrame:SaveMacro()
    MacroFrame:Update()
end

-- The open tab's macro names, the selected one in brackets: "A [B] B".
function world:MacroNames()
    local macros = MacroFrame.selectedTab == 1 and self.macros.account or self.macros.character
    local names = {}
    for index, macro in ipairs(macros) do
        table.insert(names, index == MacroFrame:GetSelectedIndex() and "[" .. macro.name .. "]" or macro.name)
    end
    return table.concat(names, " ")
end

function world:DuplicateMacroButton()
    return FindFrame(function(frame)
        return frame.template == "UIPanelButtonTemplate"
            and frame.parent == MacroFrame
            and frame.text == self.L["interface.macros.duplicate.button"]
    end)
end

-- A button's anchors, "POINT Relative RELATIVEPOINT x y" each, joined by ", ";
-- the Duplicate button is "Duplicate".
function world:MacroButtonAnchors(button)
    local anchors = {}
    for index = 1, button:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = button:GetPoint(index)
        local relativeName = relativeTo == self:DuplicateMacroButton() and "Duplicate" or relativeTo.name
        table.insert(anchors, table.concat({ point, relativeName, relativePoint, x, y }, " "))
    end
    return table.concat(anchors, ", ")
end

-- Clicks the Duplicate button: the client runs OnClick only while it's enabled.
function world:DuplicateMacro()
    local button = assert(self:DuplicateMacroButton(), "no duplicate macro button")
    if button:IsEnabled() then
        button:RunScript("OnClick", "LeftButton")
    end
end

-- Hovers the Duplicate button: its tooltip's text and added lines.
function world:DuplicateMacroTooltip()
    local button = self:DuplicateMacroButton()
    self.tooltip, self.tooltipLines = nil, {}
    if button:IsEnabled() or button.motionScriptsWhileDisabled then
        button:RunScript("OnEnter")
    end
    return self.tooltip, self.tooltipLines
end
