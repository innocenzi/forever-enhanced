-- The fake client's CreateFrame, Blizzard's templates, status bars, pools, item button helpers.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local Region = client.Region
local NoOp = client.NoOp
local NewRegion = client.NewRegion

function SetItemButtonTexture(button, texture)
    button.icon = texture
end

function SetItemButtonCount(button, count)
    button.count = count
end

function SetItemButtonQuality(button, quality)
    button.quality = quality
end

function HandleModifiedItemClick(link)
    table.insert(world.modifiedClicks, link)
end

TextureKitConstants = { UseAtlasSize = true, IgnoreAtlasSize = false }

NineSliceUtil = { ApplyLayoutByName = NoOp }

-- A LargeSideTabButtonTemplate's size, from its art (assumed: not measured).
world.SIDE_TAB_WIDTH, world.SIDE_TAB_HEIGHT = 43, 50

-- The Blizzard templates the addon uses: the parts it touches.
local templates = {
    -- setAllPoints="true": it covers its parent.
    NineSlicePanelTemplate = function(frame)
        frame.allPointsOnParent = true
    end,
    -- The insets of Blizzard's windows (Bg and a NineSlice child), placed and sized freely.
    InsetFrameTemplate = NoOp,
    -- Sized to its text by FitToText: its width, the text's and some room.
    UIPanelButtonTemplate = function(frame)
        function frame:FitToText()
            -- As UIButtonFitToTextBehaviorMixin: the text's width and 40 of padding.
            self:SetWidth(#(self.text or "") * 6 + 40)
        end
    end,
    BankPanelEdgeShadowTemplate = NoOp,
    -- An edit box with Blizzard's border.
    InputBoxTemplate = NoOp,
    -- Its clear button (SearchBoxTemplateClearButton_OnClick): empties the
    -- box (OnTextChanged follows) and takes the keyboard from it. Its
    -- Instructions: the grey text an empty box says ("Search").
    SearchBoxTemplate = function(frame)
        frame.Instructions = frame:CreateFontString()
        frame.Instructions:SetText(SEARCH)
        frame.clearButton = CreateFrame("Button", nil, frame)
        frame.clearButton:SetScript("OnClick", function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            frame:SetText("")
            frame:ClearFocus()
        end)
    end,
    PortraitFrameTemplate = function(frame)
        frame.TitleContainer = CreateFrame("Frame", nil, frame)
        function frame:SetTitle(title)
            self.title = title
        end
        function frame:SetPortraitToClassIcon(class)
            self.portraitClass = class
        end
        function frame:SetPortraitToAsset(texture)
            self.portrait = texture
        end
    end,
    -- A tooltip of the addon's own (SharedTooltipTemplates): what it shows, and its owner.
    GameTooltipTemplate = function(frame)
        function frame:SetOwner(owner, anchor)
            self.owner, self.anchor = owner, anchor
        end
        function frame:SetItemByID(itemID)
            self.itemID = itemID
            self.height = 120
        end
    end,
    -- SidePanelTabButtonMixin: sized to its art as it loads (common-sidetab,
    -- Camelot's), its tooltip its tooltipText; SetChecked shows its selected
    -- art; a button's release plays the tab sound for the left button, then
    -- calls the custom handler (button, upInside).
    LargeSideTabButtonTemplate = function(frame)
        for _, key in ipairs({ "Background", "Icon", "Mask", "SelectedTexture", "TabGlow", "HighlightTexture" }) do
            frame[key] = frame:CreateTexture()
        end
        frame:SetSize(world.SIDE_TAB_WIDTH, world.SIDE_TAB_HEIGHT)
        function frame:SetChecked(checked)
            self.checked = checked
            self.SelectedTexture:SetShown(checked)
        end
        function frame:SetCustomOnMouseUpHandler(handler)
            self.customMouseUpHandler = handler
        end
        function frame:SetFillToInterior(fillToInterior)
            self.fillToInterior = fillToInterior
        end
        frame:SetScript("OnMouseUp", function(self, button, upInside)
            if button == "LeftButton" then
                PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
            end
            if self.customMouseUpHandler then
                self.customMouseUpHandler(self, button, upInside)
            end
        end)
        frame:SetScript("OnEnter", function(self)
            if self.tooltipText then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.tooltipText)
                GameTooltip:Show()
            end
        end)
        frame:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        function frame:GetIconAnchorOffsetsForTabArt()
            return -3, 0
        end
        function frame:InitializeIconAnchoring()
            self.iconOffsetX = self:GetFinalIconAnchorOffsets()
        end
        frame.GetFinalIconAnchorOffsets = frame.GetIconAnchorOffsetsForTabArt
    end,
    -- RogueComboPointMixin: `animated` tells whether the last change played the fill animation.
    RogueComboPointTemplate = function(frame)
        function frame:Setup()
            self.active = false
            self:Show()
        end
        function frame:SetActive(active)
            if self.active ~= active then
                self.active = active
                self.animated = true
            end
        end
        function frame:SetActiveNoAnimation(active)
            self.active = active
            self.animated = false
        end
    end,
    -- Sized as the template (120 x 25).
    WowStyle1DropdownTemplate = function(frame)
        frame:SetSize(120, 25)
        function frame:SetupMenu(generator)
            self.menuGenerator = generator
        end
        frame.GenerateMenu = NoOp
        -- DropdownSelectionTextMixin: its text set, the selection's no longer shown.
        function frame:OverrideText(text)
            if text then
                self:SetText(text)
            end
        end
    end,
    -- WowStyle1FilterDropdownMixin: its text the game's "Filter", and
    -- WowDropdownFilterBehaviorMixin's reset button, shown by
    -- ValidateResetState (as the dropdown shows, and after its menu's
    -- responses) while the filters aren't their defaults; its click resets
    -- them and hides it. 18 tall, as wide as its text and 60 (resizeToText,
    -- resizeToTextPadding).
    WowStyle1FilterDropdownTemplate = function(frame)
        frame.text = FILTER
        frame:SetSize(#FILTER * 6 + 60, 18)
        function frame:SetupMenu(generator)
            self.menuGenerator = generator
        end
        frame.GenerateMenu = NoOp
        function frame:SetDefaultCallback(callback)
            self.defaultCallback = callback
        end
        function frame:SetIsDefaultCallback(callback)
            self.isDefaultCallback = callback
        end
        function frame:ValidateResetState()
            if self.isDefaultCallback then
                self.ResetButton:SetShown(not self.isDefaultCallback())
            end
        end
        frame.ResetButton = CreateFrame("Button", nil, frame)
        frame.ResetButton:Hide()
        frame.ResetButton:SetScript("OnClick", function()
            if frame.defaultCallback then
                frame.defaultCallback()
            end
            frame.ResetButton:Hide()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end)
        frame:SetScript("OnShow", function(self)
            self:ValidateResetState()
        end)
    end,
    -- ListHeaderVisualMixin (ListTemplates): its title in ButtonText, grey,
    -- white while the mouse is over the header (CheckHighlightTitle, also
    -- run as the text is set); CollapseButton's Icon, a minus or a plus.
    ListHeaderVisualTemplate = function(frame)
        local collapseButton = CreateFrame("Button", nil, frame)
        collapseButton.Icon = collapseButton:CreateTexture()
        function collapseButton:UpdateCollapsedState(collapsed)
            self.collapsed = collapsed
            self.Icon:SetAtlas(collapsed and "common-button-list-plus" or "common-button-list-minus")
        end
        frame.CollapseButton = collapseButton
        frame.ButtonText = frame:CreateFontString()
        function frame:CheckHighlightTitle(isMouseOver)
            if isMouseOver == nil then
                isMouseOver = self:IsMouseMotionFocus()
            end
            local color = isMouseOver and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR
            self.ButtonText:SetTextColor(color:GetRGB())
        end
        function frame:SetHeaderText(text)
            self.ButtonText:SetText(text)
            self:CheckHighlightTitle(nil)
        end
    end,
    -- ListHeaderMixin, after ListHeaderVisualTemplate: its scripts (a click
    -- runs the click handler, the mouse colors the title; the tooltip of a
    -- cut title and the pressed offsets aren't modelled).
    ListHeaderCodeTemplate = function(frame)
        function frame:SetClickHandler(handler)
            self.customClickHandler = handler
        end
        function frame:UpdateCollapsedState(collapsed)
            self.CollapseButton:UpdateCollapsedState(collapsed)
        end
        frame:SetScript("OnClick", function(self, button)
            if self.customClickHandler then
                self.customClickHandler(self, button)
            end
        end)
        frame:SetScript("OnEnter", function(self)
            self:CheckHighlightTitle(true)
        end)
        frame:SetScript("OnLeave", function(self)
            self:CheckHighlightTitle(false)
        end)
        frame:CheckHighlightTitle(false)
    end,
}

-- Status bars: Region's methods, and their own (defined with the health bars).
local StatusBar = setmetatable({}, { __index = Region })
StatusBar.__index = StatusBar

function CreateFrame(frameType, name, parent, template)
    local frame = NewRegion({ frameType = frameType, name = name, parent = parent, template = template })
    if frameType == "StatusBar" then
        setmetatable(frame, StatusBar)
    end
    -- Like the client, several templates apply in order ("A, B").
    for each in (template or ""):gmatch("[^,%s]+") do
        assert(templates[each], "unknown template " .. each)(frame)
    end
    if name then
        _G[name] = frame
    end
    table.insert(world.frames, frame)
    return frame
end

UIParent = CreateFrame("Frame")
UIParent:SetSize(1920, 1080)

-- Blizzard's object pools (Blizzard_SharedXMLBase/Pools.lua): Acquire takes the
-- object released last, else creates one and resets it at once (regions: hidden,
-- anchors cleared), and returns it and whether it is new; Release resets it.
local ObjectPool = {}
ObjectPool.__index = ObjectPool

function CreateObjectPool(createFunc, resetFunc)
    return setmetatable(
        { createFunc = createFunc, resetFunc = resetFunc or NoOp, active = {}, inactive = {}, count = 0 },
        ObjectPool
    )
end

function ObjectPool:Acquire()
    local object = table.remove(self.inactive)
    local new = object == nil
    if new then
        object = self.createFunc(self)
        self.resetFunc(self, object, new)
    end
    self.active[object] = true
    self.count = self.count + 1
    return object, new
end

function ObjectPool:Release(object)
    if not self.active[object] then
        return false
    end
    self.resetFunc(self, object)
    table.insert(self.inactive, object)
    self.active[object] = nil
    self.count = self.count - 1
    return true
end

function ObjectPool:ReleaseAll()
    for object in pairs(self.active) do
        self:Release(object)
    end
end

function ObjectPool:EnumerateActive()
    return pairs(self.active)
end

function ObjectPool:IsActive(object)
    return self.active[object] ~= nil
end

function ObjectPool:GetNumActive()
    return self.count
end

function Pool_HideAndClearAnchors(_, region)
    region:Hide()
    region:ClearAllPoints()
end

function CreateFramePool(frameType, parent, template, resetFunc, _, postCreate)
    return CreateObjectPool(function()
        local frame = CreateFrame(frameType, nil, parent, template)
        if postCreate then
            postCreate(frame)
        end
        return frame
    end, resetFunc or Pool_HideAndClearAnchors)
end

function CreateTexturePool(parent, layer, subLayer, template, resetFunc)
    return CreateObjectPool(function()
        return parent:CreateTexture(nil, layer, template, subLayer)
    end, resetFunc or Pool_HideAndClearAnchors)
end

function CreateFontStringPool(parent, layer, subLayer, template, resetFunc)
    return CreateObjectPool(function()
        return parent:CreateFontString(nil, layer, template, subLayer)
    end, resetFunc or Pool_HideAndClearAnchors)
end

C_Texture = {
    GetAtlasInfo = function(atlas)
        local sizes = {
            ["QuestSharing-Padlock"] = { width = 24, height = 29 },
            ["bankslot-icon-lock"] = { width = 54, height = 54 },
            ["Skillbar_Fill_Flipbook_Poisons"] = { width = 1712, height = 1020 },
        }
        local info = sizes[atlas]
        if info then
            info.file = "Interface\\" .. atlas
            info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord = 0, 1, 0, 1
        end
        return info
    end,
}

local function FindFrame(predicate)
    for _, frame in ipairs(world.frames) do
        if predicate(frame) then
            return frame
        end
    end
end

templates.UIMenuButtonStretchTemplate = NoOp
-- TooltipBackdropTemplateMixin
templates.TooltipBackdropTemplate = function(frame)
    frame.SetBackdropColor = NoOp
    frame.SetBackdropBorderColor = NoOp
end

client.templates = templates
client.StatusBar = StatusBar
client.FindFrame = FindFrame
