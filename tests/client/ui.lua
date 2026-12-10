-- The fake client's tooltips, errors, sounds, dialogs, the game's strings and colors.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local NoOp = client.NoOp
local NewRegion = client.NewRegion
local StripColors = client.StripColors

RED_FONT_COLOR = CreateColor(1, 0.1, 0.1)
ORANGE_FONT_COLOR = CreateColor(1, 0.5, 0.25)
YELLOW_FONT_COLOR = CreateColor(1, 1, 0)

-- Tooltips -----------------------------------------------------------------------------

-- world.tooltipOwner: the frame owning it (SetOwner, or a test hovering one: world:HoverZoneText);
-- world.tooltipShown: whether it shows.
GameTooltip = {
    SetOwner = function(_, owner)
        world.tooltipOwner = owner
    end,
    SetBagItem = NoOp,
    SetItemByID = function(_, itemID)
        world.tooltip = itemID
    end,
    SetHyperlink = function(_, link)
        world.tooltip = link
    end,
    -- world.tooltipColors[n]: line n's colour, { r, g, b } (the title's: world.tooltipColor).
    SetText = function(_, text, r, g, b)
        world.tooltip = text
        world.tooltipColor = { r, g, b }
        world.tooltipLines = {}
        world.tooltipColors = {}
    end,
    AddLine = function(_, text, r, g, b)
        table.insert(world.tooltipLines, text)
        world.tooltipColors = world.tooltipColors or {}
        world.tooltipColors[#world.tooltipLines] = { r, g, b }
    end,
    -- One line: "left: right", in the left side's colour.
    AddDoubleLine = function(_, left, right, r, g, b)
        table.insert(world.tooltipLines, left .. ": " .. right)
        world.tooltipColors = world.tooltipColors or {}
        world.tooltipColors[#world.tooltipLines] = { r, g, b }
    end,
    NumLines = function()
        return #world.tooltipLines
    end,
    GetName = function()
        return "GameTooltip"
    end,
    Show = function()
        world.tooltipShown = true
    end,
    Hide = function()
        world.tooltipShown = false
        world.tooltipOwner = nil
    end,
    IsOwned = function(_, owner)
        return world.tooltipOwner ~= nil and world.tooltipOwner == owner
    end,
    -- name, unit token: the unit under the mouse while a unit tooltip shows,
    -- both secret at times (world.secretTooltipUnit).
    GetUnit = function()
        if world.mouseoverLevel and world.secretTooltipUnit then
            return world:Secret("Unit"), world:Secret("mouseover")
        elseif world.mouseoverLevel then
            return "Unit", "mouseover"
        end
        return nil
    end,
}
GameTooltip_Hide = NoOp

-- The font strings of its lines (SharedTooltipTemplates' $parentTextLeft<n>).
for index = 1, 30 do
    _G["GameTooltipTextLeft" .. index] = {
        GetText = function()
            return world.tooltipLines[index]
        end,
        SetText = function(_, text)
            world.tooltipLines[index] = text
        end,
    }
end

function GameTooltip_AddNormalLine(tooltip, text)
    tooltip:AddLine(text)
end

-- In red, as Blizzard's (GameTooltip_AddColoredLine with RED_FONT_COLOR).
function GameTooltip_AddErrorLine(tooltip, text)
    tooltip:AddLine(text, RED_FONT_COLOR:GetRGB())
end

function GameTooltip_AddInstructionLine(tooltip, text)
    tooltip:AddLine(text)
end

function GameTooltip_AddHighlightLine(tooltip, text)
    tooltip:AddLine(text)
end

-- Plain copper amounts are enough to compare tooltip lines.
GameTooltipMoneyFormat = {}
MoneyFormatterUtil = {
    FormatMoney = function(copper, config)
        assert(config == GameTooltipMoneyFormat, "tooltip money format")
        return tostring(copper) .. "c"
    end,
}

UIErrorsFrame = {
    AddMessage = function(_, message)
        table.insert(world.errors, message)
    end,
    AddExternalErrorMessage = function(_, message)
        table.insert(world.errors, message)
    end,
    AddExternalWarningMessage = function(_, message)
        table.insert(world.warnings, message)
    end,
}

NAVIGATION_DESTINATION_REACHED_MESSAGE = "You have reached your destination."

SOUNDKIT = setmetatable({}, {
    __index = function(_, name)
        return name
    end,
})

-- world.sounds: the sounds played, by SOUNDKIT name.
world.sounds = {}
PlaySound = function(sound)
    table.insert(world.sounds, sound)
end

ACCEPT = "Accept"
DECLINE = "Decline"
OKAY = "Okay"
NONE = "None"
CANCEL = "Cancel"
CLOSE = "Close"

function strtrim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Name completion for edit boxes (Blizzard_AutoComplete): dialogs only declare it.
C_AutoComplete = {
    GetAutoCompleteResults = function()
        return {}
    end,
}
AUTOCOMPLETE_LIST = { MAIL = { include = 1, exclude = 0 } }

-- Named dialogs (StaticPopupDialogs): the last one shown is world.dialog. Its
-- edit box, when it has one, is a child EditBox; OnShow runs once shown, like the client.
StaticPopupDialogs = {
    PARTY_INVITE = { text = "%s" },
}

function StaticPopup_Show(which, textArg1, textArg2, data)
    local info = assert(StaticPopupDialogs[which], "Dialog " .. which .. " does not exist.")
    local dialog = NewRegion({ frameType = "Frame", which = which, info = info, data = data })
    dialog.text = info.text:format(textArg1, textArg2)
    if info.hasEditBox then
        local editBox = NewRegion({ frameType = "EditBox", parent = dialog })
        function dialog.GetEditBox()
            return editBox
        end
    end
    world.dialog = dialog
    if info.OnShow then
        info.OnShow(dialog, data)
    end
    return dialog
end

function StaticPopup_StandardEditBoxOnEscapePressed(editBox)
    editBox:GetParent():Hide()
end

function StaticPopup_Hide(which)
    table.insert(world.hiddenPopups, which)
    -- The invite dialog declines an invite still pending when hidden (its OnHide).
    if which == "PARTY_INVITE" and world.pendingInvite then
        DeclineGroup()
    end
    if world.dialog and world.dialog.which == which then
        world.dialog:Hide()
    end
end

-- Records the popup data ({ text, text_arg1, text_arg2, callback }); tests accept it by calling callback.
function StaticPopup_ShowCustomGenericConfirmation(data)
    table.insert(world.popups, data)
end

function ReloadUI()
    world.reloaded = true
end

-- Item and world object tooltip post-calls, in registration order.
world.tooltipPostCalls = {}
world.objectTooltipPostCalls = {}
world.unitTooltipPostCalls = {}
world.sellPriceLinePostCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(dataType, callback)
        if dataType == Enum.TooltipDataType.Object then
            table.insert(world.objectTooltipPostCalls, callback)
            return
        end
        if dataType == Enum.TooltipDataType.Unit then
            table.insert(world.unitTooltipPostCalls, callback)
            return
        end
        assert(dataType == Enum.TooltipDataType.Item, "only item, unit and object tooltips are modelled")
        table.insert(world.tooltipPostCalls, callback)
    end,
    AddLinePostCall = function(lineType, callback)
        assert(lineType == Enum.TooltipDataLineType.SellPrice, "only the sell price line is modelled")
        table.insert(world.sellPriceLinePostCalls, callback)
    end,
}

NORMAL_FONT_COLOR = CreateColor(1, 0.82, 0)
GRAY_FONT_COLOR = CreateColor(0.5, 0.5, 0.5)
HIGHLIGHT_FONT_COLOR = CreateColor(1, 1, 1)
DISABLED_FONT_COLOR = CreateColor(0.498, 0.498, 0.498)
UNKNOWN = "Unknown"
PARENS_TEMPLATE = "(%s)"
KEY_ENTER = "Enter"
KEY_ESCAPE = "Escape"
BACK = "Back"
QUESTS_LABEL = "Quests"
DUNGEONS = "Dungeons"
PETS = "Pets"
RAIDS = "Raids"
FILTER = "Filter"
CATEGORIES = "Categories"
OTHER = ({ enUS = "Other", frFR = "Autre" })[TEST_LOCALE]
CHECK_ALL = "Check All"
UNCHECK_ALL = "Uncheck All"
RAID_FRAME_SORT_LABEL = "Sort By"
TRACKER_SORT_PROXIMITY = "Proximity"
STATUS = "Status"
LEVEL = "Level"
NAME = "Name"
DEAD = "Dead"
-- Blizzard_Menu's responses a menu entry's callback returns.
MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }

ERR_NOT_IN_COMBAT = "You can't do that while in combat"
XP_STATUS_BAR_TEXT = ({ enUS = "XP: %d/%d", frFR = "EXP : %d/%d" })[TEST_LOCALE]
OBJECTIVES_VIEW_IN_QUESTLOG = "Open Quest Details"
QUEST_LOG = "Quest Log"
SEARCH = "Search"

-- The shown dialog (StaticPopup_Show), or nil.
function world:Dialog()
    local dialog = self.dialog
    return dialog and dialog.shown and dialog or nil
end

local function ShownDialog()
    return assert(world:Dialog(), "no dialog shown")
end

-- Replaces the text of the dialog's edit box, as the player typing.
function world:TypeInDialog(text)
    ShownDialog():GetEditBox().text = text
end

-- Enter in the dialog's edit box.
function world:PressEnterInDialog()
    local dialog = ShownDialog()
    dialog.info.EditBoxOnEnterPressed(dialog:GetEditBox(), dialog.data)
end

-- Clicks the dialog's first (accept) or second (cancel) button; both hide it.
function world:ClickDialogButton(index)
    local dialog = ShownDialog()
    local handler = index == 1 and dialog.info.OnAccept or dialog.info.OnCancel
    if handler then
        handler(dialog, dialog.data)
    end
    dialog:Hide()
end

-- The player points at a world object (a herb or ore node) named `name`: the
-- lines of its tooltip. Like the client, its data lines are the name, then the
-- profession it needs (`profession`, optional), in GameTooltip; the post-calls
-- add theirs.
function world:ObjectTooltip(name, profession)
    local data = { type = Enum.TooltipDataType.Object, lines = { { leftText = name } } }
    if profession then
        table.insert(data.lines, { leftText = profession })
    end
    self.tooltipLines = {}
    for _, line in ipairs(data.lines) do
        GameTooltip:AddLine(line.leftText)
    end
    for _, callback in ipairs(self.objectTooltipPostCalls) do
        callback(GameTooltip, data)
    end
    return self.tooltipLines
end

-- The player points at a unit of that level (-1 for "??") whose tooltip has
-- these lines (name, level, "Corpse", UNIT_SKINNABLE_LEATHER, ...), in
-- GameTooltip; the unit post-calls add theirs.
function world:UnitTooltip(level, lines)
    local data = { type = Enum.TooltipDataType.Unit, lines = {} }
    self.tooltipLines = {}
    for _, text in ipairs(lines) do
        table.insert(data.lines, { leftText = text })
        GameTooltip:AddLine(text)
    end
    self.mouseoverLevel = level
    for _, callback in ipairs(self.unitTooltipPostCalls) do
        callback(GameTooltip, data)
    end
    self.mouseoverLevel = nil
    return self.tooltipLines
end

-- Item tooltips as shown frames (GameTooltip, ItemRefTooltip): what they show,
-- their owner, and how many times something rebuilt them (RefreshData).
local function ModelItemTooltip(tooltip)
    tooltip.refreshes = 0
    tooltip.IsShown = function(self)
        return self.shownData ~= nil
    end
    tooltip.IsTooltipType = function(self, tooltipType)
        return self.shownData ~= nil and tooltipType == Enum.TooltipDataType.Item
    end
    tooltip.GetOwner = function(self)
        return self.owner
    end
    tooltip.GetPrimaryTooltipData = function(self)
        return self.shownData
    end
    tooltip.RefreshData = function(self)
        self.refreshes = self.refreshes + 1
    end
end

ModelItemTooltip(GameTooltip)
ItemRefTooltip = {}
ModelItemTooltip(ItemRefTooltip)

-- `tooltip` shows item `data` ({ id }) for `owner` (a table; give it an
-- UpdateTooltip function for owners that rebuild their tooltip themselves).
function world:ShowItemOn(tooltip, data, owner)
    tooltip.shownData = data
    tooltip.owner = owner
end

-- Shows an item tooltip ({ guid, id, lines }): the lines it shows, those of its
-- data first (lines = { { leftText }, { type = SellPrice, price }, ... }; none
-- by default), then those the post-calls added. Like the client, Blizzard's
-- line post-call draws the sell price ("Sell Price: 5c"), then the addons' run.
-- Without their color codes, unless `colored`.
function world:ItemTooltip(data, colored)
    data.type = Enum.TooltipDataType.Item
    local lines = {}
    local tooltip = {
        AddLine = function(_, text)
            table.insert(lines, text)
        end,
        GetProcessingTooltipInfo = function()
            return { tooltipData = data }
        end,
        GetName = function()
            return "TestItemTooltip"
        end,
        -- The item's name, link and ID: data.link, the link the tooltip was set
        -- from (none by default).
        GetItem = function()
            return data.id, data.link, data.id
        end,
        NumLines = function()
            return #lines
        end,
    }
    -- Its lines' font strings (TestItemTooltipTextLeft<n>), for post-calls rewriting a line.
    for index = 1, 30 do
        _G["TestItemTooltipTextLeft" .. index] = {
            GetText = function()
                return lines[index]
            end,
            SetText = function(_, text)
                lines[index] = text
            end,
        }
    end
    for _, line in ipairs(data.lines or {}) do
        if line.leftText then
            tooltip:AddLine(line.leftText)
        end
        if line.type == Enum.TooltipDataLineType.SellPrice then
            tooltip:AddLine("Sell Price: " .. line.price .. "c")
            for _, callback in ipairs(self.sellPriceLinePostCalls) do
                callback(tooltip, line)
            end
        end
    end
    for _, callback in ipairs(self.tooltipPostCalls) do
        callback(tooltip, data)
    end
    if not colored then
        for index, text in ipairs(lines) do
            lines[index] = StripColors(text)
        end
    end
    return lines
end

function GameTooltip:SetSpellByID(spellID)
    world.tooltip = spellID
    world.tooltipLines = {}
end
