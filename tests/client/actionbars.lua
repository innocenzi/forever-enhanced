-- The fake client's model of Blizzard's action bars and buttons.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The action bar is world.actionBar: { page (1-6), bonus (0, or the stance's
-- bonus bar, 1 for Stealth), vehicle }. Blizzard's main bar buttons
-- (ActionButton1-12) show slot (page - 1) * 12 + i, or the bonus bar's on page
-- 1; MultiBarBottomLeft shows slots 61-72. world.actions[slot] is the spell ID
-- in a slot.

local world, client = ...
local NUM_ACTION_BUTTONS = client.NUM_ACTION_BUTTONS
local BaseSpell = client.BaseSpell
local AssertAllowed = client.AssertAllowed
local SetDriverState = client.SetDriverState

function GetActionInfo(slot)
    if world.actions[slot] then
        return world.actionItems[slot] and "item" or "spell", world.actions[slot]
    end
end

function PickupAction(slot)
    AssertAllowed("PickupAction")
    world.cursorAction, world.cursorActionItem = world.actions[slot], world.actionItems[slot]
    world.actions[slot], world.actionItems[slot] = nil, nil
    world:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

function PlaceAction(slot)
    AssertAllowed("PlaceAction")
    world.actions[slot], world.cursorAction = world.cursorAction, world.actions[slot]
    world.actionItems[slot], world.cursorActionItem = world.cursorActionItem, world.actionItems[slot]
    world:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

-- Blizzard's action buttons ------------------------------------------------------------

-- A spell newly put on a bar is marked (world.newActions, by slot) and its
-- buttons show NewActionTexture until used or hovered.
world.newActions = {}

function GetNewActionHighlightMark(slot)
    return world.newActions[slot]
end

function ClearNewActionHighlight(slot)
    world.newActions[slot] = nil
end

-- Every action bar button registers with it (ActionBarButtonEventsFrameMixin).
ActionBarButtonEventsFrame = CreateFrame("Frame", "ActionBarButtonEventsFrame")
ActionBarButtonEventsFrame.frames = {}

function ActionBarButtonEventsFrame:ForEachFrame(func)
    for _, frame in pairs(self.frames) do
        func(frame)
    end
end

-- Name: the macro name label (ActionBarActionButtonMixin:Update sets its text only).
local function ActionButton(name, bindingAction, bar)
    local button = CreateFrame("CheckButton", name, bar)
    table.insert(ActionBarButtonEventsFrame.frames, button)
    button.protected = true
    button.bindingAction = bindingAction
    button.Name = button:CreateFontString()
    button.icon = button:CreateTexture()
    button.NewActionTexture = button:CreateTexture()
    button.NewActionTexture:Hide()
    button:SetSize(45, 45)
    function button:UpdateHighlightMark()
        self.NewActionTexture:SetShown(GetNewActionHighlightMark(self.action) == true)
    end
    return button
end

-- What SecureActionButton_OnClick runs for an action button (SECURE_ACTIONS.action).
function UseAction(slot)
    CastSpellByName(C_Spell.GetSpellName(world.actions[slot]))
end

-- Blizzard's TryUseActionButton: casts the button's spell and clears its new mark.
local function UseActionButton(button)
    UseAction(button.action)
    if GetNewActionHighlightMark(button.action) then
        ClearNewActionHighlight(button.action)
        button:UpdateHighlightMark()
    end
end

-- Blizzard's action bars (ActionBarMixin): each makes its 12 buttons
-- (actionButtons, each with its `bar` and its `index`) and shows the first
-- numButtonsShowable of them (Edit Mode's count), the empty ones hidden but
-- while something is dragged (not modelled: the buttons stay shown). The main
-- bar and Action Bar 2 are shown; Action Bars 3 to 8, off in Options, are
-- hidden (world:ShowActionBar). The main bar's slots follow its page
-- (UpdateMainBar); the others have their own.
local function ActionBar(name, buttonPrefix, bindingPrefix, firstSlot, shown)
    local bar = CreateFrame("Frame", name, UIParent)
    bar.actionButtons = {}
    bar.numButtonsShowable = NUM_ACTION_BUTTONS
    bar:SetShown(shown)
    for i = 1, NUM_ACTION_BUTTONS do
        local button = ActionButton(buttonPrefix .. i, bindingPrefix .. i, bar)
        button.bar, button.index = bar, i
        button.action = firstSlot and firstSlot + i - 1
        bar.actionButtons[i] = button
    end
end

ActionBar("MainActionBar", "ActionButton", "ACTIONBUTTON", nil, true)
ActionBar("MultiBarBottomLeft", "MultiBarBottomLeftButton", "MULTIACTIONBAR1BUTTON", 61, true)
ActionBar("MultiBarBottomRight", "MultiBarBottomRightButton", "MULTIACTIONBAR2BUTTON", 49, false)
ActionBar("MultiBarRight", "MultiBarRightButton", "MULTIACTIONBAR3BUTTON", 25, false)
ActionBar("MultiBarLeft", "MultiBarLeftButton", "MULTIACTIONBAR4BUTTON", 37, false)
ActionBar("MultiBar5", "MultiBar5Button", "MULTIACTIONBAR5BUTTON", 145, false)
ActionBar("MultiBar6", "MultiBar6Button", "MULTIACTIONBAR6BUTTON", 157, false)
ActionBar("MultiBar7", "MultiBar7Button", "MULTIACTIONBAR7BUTTON", 169, false)

-- Shows or hides an action bar, as its checkbox in Options does.
function world:ShowActionBar(name, shown)
    _G[name]:SetShown(shown)
end

-- What ActionBarController does on a page or bonus bar change.
local function UpdateMainBar()
    local bar = world.actionBar
    local page = (bar.bonus > 0 and bar.page == 1) and 6 + bar.bonus or bar.page
    for i = 1, NUM_ACTION_BUTTONS do
        _G["ActionButton" .. i].action = (page - 1) * NUM_ACTION_BUTTONS + i
    end
end
UpdateMainBar()

local function UpdateStateDrivers()
    for frame, drivers in pairs(world.stateDrivers) do
        for state, driver in pairs(drivers) do
            SetDriverState(frame, state, driver)
        end
    end
end

-- Puts the spell in an action slot, like dragging it from the spellbook.
function world:PlaceSpell(slot, spellID)
    self.actions[slot] = spellID
    self.actionItems[slot] = nil
    self:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

-- Puts the item in an action slot, like dragging it from the bags.
function world:PlaceItem(slot, itemID)
    self.actions[slot] = itemID
    self.actionItems[slot] = true
    self:Fire("ACTIONBAR_SLOT_CHANGED", slot)
end

-- The item ID in an action slot, nil when it holds a spell or nothing.
function world:ActionItem(slot)
    return self.actionItems[slot] and self.actions[slot] or nil
end

-- The player reaching `level` (PLAYER_LEVEL_UP comes before UnitLevel gives it,
-- PLAYER_LEVEL_CHANGED after: the order unmeasured).
function world:LevelUp(level)
    local oldLevel = self.player.level
    self:Fire("PLAYER_LEVEL_UP", level)
    self.player.level = level
    self:Fire("PLAYER_LEVEL_CHANGED", oldLevel, level, true)
end

-- A trainer teaching the spell (a new rank keeps its name): the player knows
-- it (IsPlayerSpell), then the spellbook changes.
function world:LearnSpell(spellID)
    self.playerSpells[spellID] = true
    self:Fire("LEARNED_SPELL_IN_SKILL_LINE", spellID, 1, false)
    self:Fire("SPELLS_CHANGED")
end

-- Like learning a new rank: the game marks the slot new, and its buttons show it.
function world:MarkNewAction(slot)
    self.newActions[slot] = true
    for _, frame in ipairs(self.frames) do
        if frame.UpdateHighlightMark and frame.action == slot then
            frame:UpdateHighlightMark()
        end
    end
end

function world:Bind(key, command)
    self.bindings[key] = command
    self:Fire("UPDATE_BINDINGS")
end

-- Stealth and the like: the main bar shows the stance's bonus bar (0: none).
function world:SetBonusBar(bonus)
    self.actionBar.bonus = bonus
    UpdateMainBar()
    UpdateStateDrivers()
    self:Fire("UPDATE_BONUS_ACTIONBAR")
end

function world:SetActionBarPage(page)
    self.actionBar.page = page
    UpdateMainBar()
    UpdateStateDrivers()
    self:Fire("ACTIONBAR_PAGE_CHANGED")
end

function world:SetSpellUsable(spellID, usable)
    self.unusableSpells[BaseSpell(spellID)] = not usable or nil
    self:Fire("SPELL_UPDATE_USABLE")
end

-- Energy running short of (or back up to) the spell's cost: only the power
-- event fires, as for a spell on a bar page out of view.
function world:SetShortOfPower(spellID, short)
    self.noPowerSpells[BaseSpell(spellID)] = short or nil
    self:Fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
end

-- Learns `rank` of a spell, which costs more than the player has.
function world:LearnCostlyRank(rank)
    self.highestRanks[BaseSpell(rank)] = rank
    self.noPowerRanks[rank] = true
    self:Fire("SPELLS_CHANGED")
end

client.UseActionButton = UseActionButton
