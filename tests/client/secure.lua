-- The fake client's secure frames: protected actions, restricted snippets, macro conditions, state drivers.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local Region = client.Region
local templates = client.templates
local RunSecurely = client.RunSecurely
local TargetByName = client.TargetByName

-- Secure frames ----------------------------------------------------------------------------
-- Frames made from secure templates are protected: in combat, insecure code
-- can't show, hide or set attributes on them, nor change bindings or state
-- drivers (the client blocks the action). Restricted snippets (secure
-- handlers) can, and run in a small environment through frame handles.
--
-- The state of the action bar, the key bindings and casting starts here, where
-- protected actions read it: actionbars.lua, input.lua and spells.lua model them.

local GLOBAL_COOLDOWN = 1.5
local NUM_ACTION_BUTTONS = 12

world.restricted = 0
world.actionBar = { page = 1, bonus = 0, vehicle = false }
-- Slot -> spell ID, or item ID for the slots in world.actionItems (like the
-- client, an item stays in its slot when the bags run out of it).
world.actions = {}
world.actionItems = {}
world.bindings = {}
world.overrides = {}
world.stateDrivers = {}
world.casts = {}
world.uiErrors = {}
world.gcdUntil = -math.huge
world.lockActionBars = true
world.unusableSpells = { [8676] = true, [703] = true }
world.noPowerSpells = {}
world.noPowerRanks = {}
world.highestRanks = {} -- spell (base) -> the highest rank known, when not the base
world.cooldowns = {} -- spell (base) -> when its own cooldown ends
world.itemCooldowns = {} -- item ID -> when its cooldown ends

local function AssertAllowed(action)
    assert(
        not (world.inCombat and world.restricted == 0),
        "ADDON_ACTION_BLOCKED: " .. action .. " is protected in combat"
    )
end

local function CheckSecure(frame, action)
    if frame.secure then
        AssertAllowed(action)
    end
end

local RegionShow, RegionHide = Region.Show, Region.Hide

function Region:Show()
    CheckSecure(self, "Show")
    RegionShow(self)
end

function Region:Hide()
    CheckSecure(self, "Hide")
    RegionHide(self)
end

function Region:SetAttribute(name, value)
    CheckSecure(self, "SetAttribute")
    self.attributes = self.attributes or {}
    self.attributes[name] = value
    self:RunScript("OnAttributeChanged", name, value)
end

-- Runs a restricted snippet: `signature` names its arguments ("self,stateid,newstate",
-- or "self,..."), `self` being the frame's handle.
local RunSnippet

local function Handle(frame)
    local handle = {}
    function handle:GetName()
        return frame:GetName()
    end
    function handle:GetAttribute(name)
        return frame:GetAttribute(name)
    end
    function handle:SetAttribute(name, value)
        frame:SetAttribute(name, value)
    end
    function handle:Show()
        frame:Show()
    end
    function handle:Hide()
        frame:Hide()
    end
    function handle:ClearBindings()
        ClearOverrideBindings(frame)
    end
    function handle:SetBindingClick(priority, key, name, button)
        SetOverrideBindingClick(frame, priority, key, name, button)
    end
    function handle:RunAttribute(name, ...)
        return RunSnippet(frame, "self,...", assert(frame:GetAttribute(name), "no snippet " .. name), ...)
    end
    return handle
end

function RunSnippet(frame, signature, body, ...)
    local env = {
        tonumber = tonumber,
        tostring = tostring,
        select = select,
        format = string.format,
        math = math,
        string = string,
    }
    local source
    if signature:find("%.%.%.") then
        source = "local self = ...\nreturn (function(...)\n" .. body .. "\nend)(select(2, ...))"
    else
        source = "local " .. signature .. " = ...\n" .. body
    end
    local chunk = assert(load(source, "snippet", "t", env))
    world.restricted = world.restricted + 1
    local results = table.pack(pcall(chunk, Handle(frame), ...))
    world.restricted = world.restricted - 1
    assert(results[1], results[2])
    return table.unpack(results, 2, results.n)
end

-- SecureButton_GetModifiedAttribute, without modifiers: "<name>1" for the left
-- button, "<name>-<button>" for others, then the bare name.
world.itemUses = {}
world.macroRuns = {}

local function ButtonAttribute(frame, name, button)
    local suffix = button == "LeftButton" and "1" or "-" .. button
    local value = frame:GetAttribute(name .. suffix)
    if value == nil then
        value = frame:GetAttribute(name)
    end
    return value
end

-- Like Blizzard's /tm (SlashCommands.lua, forever branch): the marker on the
-- target when its conditions hold; "!8" leaves the unit alone when it has
-- that marker already (8 again would take it off).
local function TargetMarker(text)
    local marker = SecureCmdOptionParse(text)
    if not marker then
        return
    end
    if marker:find("^!") then
        marker = tonumber(marker:match("%d+"))
        if GetRaidTargetIndex("target") == marker then
            return
        end
    else
        marker = tonumber(marker)
    end
    if marker then
        SetRaidTarget("target", marker)
    end
end

local function PerformAction(frame, actionType, button)
    if actionType == "spell" then
        -- Like SECURE_ACTIONS.spell: a number is a spell ID.
        local spell = ButtonAttribute(frame, "spell", button)
        if tonumber(spell) then
            CastSpellByID(tonumber(spell))
        else
            CastSpellByName(spell)
        end
    elseif actionType == "click" then
        -- Like SECURE_ACTIONS.click: the delegate clicked from Blizzard's code.
        local delegate = ButtonAttribute(frame, "clickbutton", button)
        if delegate then
            RunSecurely(function()
                delegate:Click(button)
            end)
        end
    elseif actionType == "macro" then
        -- Like SECURE_ACTIONS.macro with macrotext (RunMacroText): its lines
        -- run in order (world.macroRuns: each text run). Only targeting by
        -- name (units.lua), /cleartarget and /tm are modelled, with their
        -- conditions (like Blizzard's SlashCommands.lua: the command runs when
        -- SecureCmdOptionParse gives a value).
        local text = ButtonAttribute(frame, "macrotext", button)
        table.insert(world.macroRuns, text)
        for line in text:gmatch("[^\n]+") do
            local command, rest = line:match("^(/%S+)%s*(.-)%s*$")
            if command == "/target" or command == "/targetexact" then
                local name = SecureCmdOptionParse(rest)
                if name then
                    TargetByName(name, command == "/targetexact")
                end
            elseif command == "/cleartarget" then
                if SecureCmdOptionParse(rest) then
                    world:Target(nil)
                end
            elseif command == "/tm" then
                TargetMarker(rest)
            else
                error("unmodelled macro line " .. line)
            end
        end
    elseif actionType == "item" then
        -- Like SECURE_ACTIONS.item: "bag slot" used (world.itemUses).
        table.insert(world.itemUses, ButtonAttribute(frame, "item", button))
    elseif actionType ~= nil then
        error("unmodelled action type " .. tostring(actionType))
    end
end

-- SecureActionButton_OnClick, for clicks that aren't Blizzard's own action
-- buttons': a hardware mouse click (not `isKeyPress`, `isSecureAction`) acts
-- on its release, whatever the attribute or CVar. A key press (a click
-- binding) or Button:Click() (no extra arguments) acts on key down with
-- useOnKeyDown (the attribute, else the ActionButtonUseKeyDown CVar, on) or
-- pressAndHoldAction, where `downbutton` remaps the down and `typerelease`
-- acts on the release; on the release with useOnKeyDown false.
local function SecureActionButtonOnClick(frame, button, down, isKeyPress, isSecureAction)
    local pressAndHold = frame:GetAttribute("pressAndHoldAction")
    local useOnKeyDown = frame:GetAttribute("useOnKeyDown")
    if useOnKeyDown == nil then
        useOnKeyDown = GetCVarBool("ActionButtonUseKeyDown")
    end
    local isSecureMousePress = not isKeyPress and isSecureAction
    useOnKeyDown = not isSecureMousePress and (useOnKeyDown or pressAndHold)
    if down and useOnKeyDown then
        local remapped = ButtonAttribute(frame, "downbutton", button) or button
        PerformAction(frame, ButtonAttribute(frame, "type", remapped), remapped)
    elseif not down and not useOnKeyDown then
        PerformAction(frame, ButtonAttribute(frame, "type", button), button)
    elseif not down and pressAndHold then
        PerformAction(frame, ButtonAttribute(frame, "typerelease", button), button)
    end
end

templates.SecureActionButtonTemplate = function(frame)
    frame.secure = true
    frame.protected = true
    frame.scripts.OnClick = SecureActionButtonOnClick
end

templates.SecureHandlerStateTemplate = function(frame)
    frame.secure = true
    frame.protected = true
    function frame:Execute(body)
        RunSnippet(self, "self", body)
    end
    frame.scripts.OnAttributeChanged = function(self, name, value)
        local stateID = name:match("^state%-(.+)$")
        local body = stateID and self:GetAttribute("_onstate-" .. stateID)
        if body then
            RunSnippet(self, "self,stateid,newstate", body, stateID, value)
        end
    end
end

-- ActionButtonSpellAlertMixin: `ProcStartAnim.playing` tells whether the glow played.
templates.ActionButtonSpellAlertTemplate = function(frame)
    frame.ProcStartAnim = {
        Play = function(self)
            self.playing = true
        end,
        Stop = function(self)
            self.playing = false
        end,
    }
end

-- Macro conditions -----------------------------------------------------------------

local function ConditionHolds(condition)
    local name, argument = condition:match("^%s*(%a+):?(%d*)%s*$")
    argument = tonumber(argument)
    local bar = world.actionBar
    if name == "vehicleui" then
        return bar.vehicle
    elseif name == "possessbar" or name == "overridebar" or name == "shapeshift" then
        return false
    elseif name == "bonusbar" then
        return argument and bar.bonus == argument or (not argument and bar.bonus > 0)
    elseif name == "actionbar" then
        return bar.page == argument
    elseif name == "harm" then
        return UnitExists("target") and UnitCanAttack("player", "target")
    elseif name == "nodead" then
        return UnitExists("target") and not UnitIsDead("target")
    elseif name == "dead" then
        return UnitIsDead("target")
    elseif name == "exists" then
        return UnitExists("target")
    elseif name == "noexists" then
        return not UnitExists("target")
    end
    error("unmodelled macro condition " .. condition)
end

-- No text: "", which a command takes as "go" (/cleartarget alone).
function SecureCmdOptionParse(text)
    if text:match("^%s*$") then
        return ""
    end
    for clause in text:gmatch("[^;]+") do
        local groups, value = clause:match("^%s*(%[.*%])%s*(.-)%s*$")
        if not groups then
            return (clause:match("^%s*(.-)%s*$"))
        end
        for group in groups:gmatch("%[(.-)%]") do
            local holds = true
            for condition in group:gmatch("[^,]+") do
                holds = holds and ConditionHolds(condition)
            end
            if holds then
                return value
            end
        end
    end
    return nil
end

-- State drivers: like the client, registering one sets its state at once,
-- and numeric states arrive as numbers ("nil" as nil).
local function SetDriverState(frame, state, driver)
    local value = SecureCmdOptionParse(driver)
    if value == "nil" then
        value = nil
    else
        value = tonumber(value) or value
    end
    if frame:GetAttribute("state-" .. state) ~= value then
        world.restricted = world.restricted + 1
        frame:SetAttribute("state-" .. state, value)
        world.restricted = world.restricted - 1
    end
end

function RegisterStateDriver(frame, state, driver)
    AssertAllowed("RegisterStateDriver")
    world.stateDrivers[frame] = world.stateDrivers[frame] or {}
    world.stateDrivers[frame][state] = driver
    SetDriverState(frame, state, driver)
end

function UnregisterStateDriver(frame, state)
    AssertAllowed("UnregisterStateDriver")
    if world.stateDrivers[frame] then
        world.stateDrivers[frame][state] = nil
    end
end

client.GLOBAL_COOLDOWN = GLOBAL_COOLDOWN
client.NUM_ACTION_BUTTONS = NUM_ACTION_BUTTONS
client.AssertAllowed = AssertAllowed
client.SetDriverState = SetDriverState
