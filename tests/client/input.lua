-- The fake client's input: modifier keys, the mouse, key bindings, clicks and key presses.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- Clicks and key presses: the fake client counts those running
-- (world.hardware: world:ClickFrame and the other click helpers,
-- world:ClickMenuEntry, key presses such as world:PressKey), and the calls
-- the client only runs from one (C_FriendList.SendWho) assert it.
-- tests/run.lua loads Bindings.xml: a key bound to one of its bindings
-- (world:Bind, world:PressKey) runs its body (world.bindingCommands).
-- world.bindings maps keys to binding commands; override bindings
-- (world.overrides) take precedence, priority ones first.

local world, client = ...
local Region = client.Region
local AssertAllowed = client.AssertAllowed
local DeliverErrors = client.DeliverErrors
local UseActionButton = client.UseActionButton

function IsAltKeyDown()
    return world.alt
end

function IsShiftKeyDown()
    return world.shift == true
end

function IsControlKeyDown()
    return world.ctrl == true
end

-- world.mouse: the cursor on screen, { x, y } from the bottom left.
world.mouse = { x = 0, y = 0 }
function GetCursorPosition()
    return world.mouse.x, world.mouse.y
end

function GetPlayerFacing()
    return world.facing
end

function IsModifierKeyDown()
    return IsShiftKeyDown() or IsControlKeyDown() or IsAltKeyDown() == true
end

function world:SetAlt(down)
    self.alt = down
    self:Fire("MODIFIER_STATE_CHANGED", "LALT", down and 1 or 0)
end

-- The world's mouse focus (GetMouseFoci): world.mouseFoci.
world.mouseFoci = {}
function GetMouseFoci()
    return world.mouseFoci
end

function world:SetShift(down)
    self.shift = down
    self:Fire("MODIFIER_STATE_CHANGED", "LSHIFT", down and 1 or 0)
end

-- Holds or releases "shift", "ctrl" or "alt".
function world:SetModifier(key, down)
    self[key] = down
end

-- Bindings ---------------------------------------------------------------------------
-- world.bindingCommands[name]: the body of the addon's Bindings.xml binding
-- `name` (loaded by tests/run.lua), run when a key bound to it goes down.

world.bindingCommands = {}

function GetBindingKey(command)
    local keys = {}
    for key, bound in pairs(world.bindings) do
        if bound == command then
            table.insert(keys, key)
        end
    end
    table.sort(keys)
    return unpack(keys)
end

-- The player's bindings (world.bindings), set like the Keybindings page does:
-- SetBinding(key) unbinds the key; world.savedBindings counts SaveBindings calls.
world.savedBindings = 0
KEY_UNBOUND_ERROR = "|cffff0000Action %s is Now Unbound!|r"
NOT_BOUND = "Not Bound"

function SetBinding(key, command)
    AssertAllowed("SetBinding")
    world.bindings[key] = command
    world:Fire("UPDATE_BINDINGS")
    return true
end

function GetBindingAction(key)
    return world.bindings[key] or ""
end

function GetCurrentBindingSet()
    return 2 -- Enum.BindingSet.Character
end

function SaveBindings(which)
    assert(which == 1 or which == 2, "unknown binding set")
    world.savedBindings = world.savedBindings + 1
end

-- Like Blizzard's (BindingUtil.lua): the BINDING_NAME_ global, or the command.
function GetBindingName(command)
    return _G["BINDING_NAME_" .. command] or command
end

-- Like Blizzard's (BindingUtil.lua) for unmodified keys: the key's name.
function GetBindingText(key)
    return key
end

-- Replaces the owner's override of `key` by `override` (nil: none).
local function SetOverride(owner, key, override)
    for i = #world.overrides, 1, -1 do
        local existing = world.overrides[i]
        if existing.owner == owner and existing.key == key then
            table.remove(world.overrides, i)
        end
    end
    if override then
        table.insert(world.overrides, override)
    end
    world:Fire("UPDATE_BINDINGS")
end

function SetOverrideBindingClick(owner, priority, key, name, button)
    AssertAllowed("SetOverrideBindingClick")
    SetOverride(owner, key, name and {
        owner = owner,
        priority = priority,
        key = key,
        name = name,
        button = button or "LeftButton",
    })
end

-- To a binding command ("INTERACTTARGET").
function SetOverrideBinding(owner, priority, key, command)
    AssertAllowed("SetOverrideBinding")
    SetOverride(owner, key, command and { owner = owner, priority = priority, key = key, command = command })
end

function ClearOverrideBindings(owner)
    AssertAllowed("ClearOverrideBindings")
    for i = #world.overrides, 1, -1 do
        if world.overrides[i].owner == owner then
            table.remove(world.overrides, i)
        end
    end
    world:Fire("UPDATE_BINDINGS")
end

-- The override binding a key runs, or nil: priority ones first, then the latest.
local function OverrideFor(key)
    local found
    for _, override in ipairs(world.overrides) do
        if override.key == key and (not found or override.priority or not found.priority) then
            found = override
        end
    end
    return found
end

function IsModifiedClick(action)
    return world.modifiedClick == action
end

local function TakesClick(frame, button, down)
    if not frame.registeredClicks then
        return true
    end
    local suffix = down and "Down" or "Up"
    for _, click in ipairs(frame.registeredClicks) do
        if click == "Any" .. suffix or click == button .. suffix then
            return true
        end
    end
    return false
end

-- Binding commands the game runs itself, on key down: world.interactions
-- lists those run (INTERACTTARGET acts on the soft interact object, else on
-- the target; INTERACTMOUSEOVER on the mouseover).
world.interactions = {}
local GAME_COMMANDS = { INTERACTTARGET = true, INTERACTMOUSEOVER = true }
-- Every other binding command a key runs (Blizzard's TOGGLECHARACTER0...,
-- whose bodies the fake client doesn't have), on key down, in order: the
-- game runs them from the key press, as its own code.
world.ranBindings = {}

-- One click of a frame (the mouse, or a click binding: `isKeyPress`), with its
-- pre and post clicks, then the errors of the casts it made. OnClick gets
-- the client's extra arguments (SecureActionButton_OnClick's isKeyPress and
-- isSecureAction).
local function ClickFrame(frame, button, down, isKeyPress)
    if not TakesClick(frame, button, down) then
        return
    end
    world.hardware = world.hardware + 1
    frame:RunScript("PreClick", button, down)
    frame:RunScript("OnClick", button, down, isKeyPress == true, true)
    frame:RunScript("PostClick", button, down)
    world.hardware = world.hardware - 1
    DeliverErrors()
end

-- A mouse click of one of the addon's buttons (a hardware event).
function world:ClickFrame(frame)
    ClickFrame(frame, "LeftButton", false)
end

-- A mouse click as the client sends it to a frame registered for both: the
-- press, then the release (a secure action button acts on the release).
function world:MouseClick(frame)
    ClickFrame(frame, "LeftButton", true)
    ClickFrame(frame, "LeftButton", false)
end

-- Button:Click(): its click scripts run, not a hardware event of its own.
function Region:Click(button)
    self:RunScript("PreClick", button or "LeftButton", false)
    self:RunScript("OnClick", button or "LeftButton", false)
    self:RunScript("PostClick", button or "LeftButton", false)
end

-- What the key runs now: "CLICK <frame>" for an override click binding, the
-- binding command otherwise (nil when unbound).
local function KeyTarget(key)
    local override = OverrideFor(key)
    if override then
        return override.command or "CLICK " .. override.name
    end
    return world.bindings[key]
end

-- A key going down or up. An override click binding clicks its frame; a
-- Blizzard action button binding runs ActionButtonDown / ActionButtonUp: the
-- button shows pushed while held and casts its slot's spell on the press
-- (ActionButtonUseKeyDown). Measured in game: when the key's binding changes
-- while it's held, the release goes nowhere, neither to the old binding nor to
-- the new one.
world.heldKeys = {}

local function RunKey(key, down)
    local target = KeyTarget(key)
    if down then
        world.heldKeys[key] = target
    else
        local held = world.heldKeys[key]
        world.heldKeys[key] = nil
        if held ~= target then
            return
        end
    end
    local override = OverrideFor(key)
    if override and override.name then
        ClickFrame(assert(_G[override.name], "no frame " .. override.name), override.button, down, true)
        return
    end
    -- A click binding (Bindings.xml's CLICK bindings, set by the player).
    local clicked, clickButton = (target or ""):match("^CLICK ([^:]+):(.+)$")
    if clicked then
        ClickFrame(assert(_G[clicked], "no frame " .. clicked), clickButton, down, true)
        return
    end
    if target and GAME_COMMANDS[target] then
        if down then
            table.insert(world.interactions, target)
        end
        return
    end
    local command = target and world.bindingCommands[target]
    if command then
        if down then
            command()
        end
        return
    end
    if target and down then
        table.insert(world.ranBindings, target)
    end
    for _, frame in ipairs(world.frames) do
        if target and frame.bindingAction == target then
            if down then
                if frame:GetButtonState() == "NORMAL" then
                    frame:SetButtonState("PUSHED")
                end
                if frame.action and world.actions[frame.action] then
                    UseActionButton(frame)
                end
            elseif frame:GetButtonState() == "PUSHED" then
                frame:SetButtonState("NORMAL")
            end
        end
    end
end

-- The edit box with the focus gets every key before the bindings: OnKeyDown
-- / OnKeyUp with the key alone, its modifiers held ("CTRL-K": K with Ctrl
-- down). Then, on the key going down, it types the key's character (OnChar,
-- then OnTextChanged with userInput true; at the text's end only), deletes
-- the last character on Backspace, and runs OnEnterPressed, OnEscapePressed
-- or OnTabPressed. The key goes on to the bindings only when the edit box
-- lets it through (SetPropagateKeyboardInput, off by default); measured,
-- Enter let through still runs OnEnterPressed first, and the release of a
-- key let through goes to the bindings too, never to the edit box. The whole
-- text selected from code (HighlightText) is typed over (unmeasured). Not
-- modelled (measured: they work): held keys repeating, selecting by hand,
-- cutting and pasting. IsKeyDown(key): whether the key (as SendKey names it) is held.
world.keysDown = {}
local passedKeys = {}

function IsKeyDown(key)
    return world.keysDown[key] == true
end

function Region:SetPropagateKeyboardInput(propagate)
    AssertAllowed("SetPropagateKeyboardInput")
    self.propagateKeyboardInput = propagate == true
end

local MODIFIERS = { ALT = "alt", CTRL = "ctrl", SHIFT = "shift" }

-- The key without its modifiers, and the modifier flags it holds.
local function SplitModifiers(key)
    local held = {}
    while true do
        local modifier, rest = key:match("^(%u+)%-(.+)$")
        if not MODIFIERS[modifier] then
            return key, held
        end
        held[MODIFIERS[modifier]] = true
        key = rest
    end
end

local EDIT_BOX_SCRIPTS =
    { ENTER = "OnEnterPressed", NUMPADENTER = "OnEnterPressed", ESCAPE = "OnEscapePressed", TAB = "OnTabPressed" }

-- What a focused edit box does with a key going down.
local function EditBoxKey(editBox, key, char)
    if EDIT_BOX_SCRIPTS[key] then
        editBox:RunScript(EDIT_BOX_SCRIPTS[key])
    elseif key == "BACKSPACE" then
        local text = editBox:GetText()
        if text ~= "" then
            editBox.text = editBox.highlighted and "" or text:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
            editBox.highlighted = nil
            editBox:RunScript("OnTextChanged", true)
        end
    elseif char then
        -- Typed over the selected text.
        local text = editBox.highlighted and "" or editBox:GetText()
        editBox.highlighted = nil
        local limit = editBox.maxLetters or 0
        local _, length = text:gsub("[^\128-\191]", "")
        if limit == 0 or length < limit then
            editBox.text = text .. char
            editBox:RunScript("OnChar", char)
            editBox:RunScript("OnTextChanged", true)
        end
    end
end

-- Whether the focused edit box kept the key from the bindings.
local function EditBoxTakes(key, down, char)
    if not down and passedKeys[key] then
        passedKeys[key] = nil
        return false
    end
    local editBox = world.focus
    if not (editBox and editBox:IsVisible()) then
        return false
    end
    local base, held = SplitModifiers(key)
    local alt, ctrl, shift = world.alt, world.ctrl, world.shift
    for flag in pairs(held) do
        world[flag] = true
    end
    editBox:RunScript(down and "OnKeyDown" or "OnKeyUp", base)
    local propagate = editBox.propagateKeyboardInput == true
    if down and editBox:HasFocus() then
        EditBoxKey(editBox, base, char)
    end
    world.alt, world.ctrl, world.shift = alt, ctrl, shift
    passedKeys[key] = down and propagate or nil
    return not propagate
end

-- The key, then the errors of the casts it made.
local function SendKey(key, down, char)
    world.keysDown[key] = down or nil
    world.hardware = world.hardware + 1
    if not EditBoxTakes(key, down, char) then
        local focus = world.focus
        RunKey(key, down)
        -- A binding that put the keyboard in an edit box: the key's character
        -- is then typed in it (which the palette undoes for its own key).
        if down and char and world.focus and world.focus ~= focus then
            EditBoxKey(world.focus, "", char)
        end
    end
    world.hardware = world.hardware - 1
    DeliverErrors()
end

-- Types `text`, a key press per character (UTF-8), in the same frame.
function world:Type(text)
    for char in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        local key = char == " " and "SPACE" or char:upper()
        SendKey(key, true, char)
        SendKey(key, false)
    end
end

function world:KeyDown(key)
    SendKey(key, true)
end

function world:KeyUp(key)
    SendKey(key, false)
end

-- A key press spans frames: the release comes a frame after the press.
function world:PressKey(key)
    SendKey(key, true)
    self:NextFrame()
    SendKey(key, false)
end

-- A left click on whatever lies on top of the button: our overlay when shown.
function world:ClickButton(button)
    local target = button
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.secure and frame:IsShown() then
            target = frame
        end
    end
    if target == button then
        UseActionButton(button)
        DeliverErrors()
        return
    end
    -- Like a key press, the release comes a frame after the press. Clicked as
    -- a key press: unmeasured whether the game passes a mouse click on our
    -- overlay as a secure mouse press, acting on the release with its `type`
    -- (which it doesn't set) instead of pressAndHoldAction's down and up.
    ClickFrame(target, "LeftButton", true, true)
    self:NextFrame()
    ClickFrame(target, "LeftButton", false, true)
end

-- The replacement shown on the button: its icon and whether its glow played, or
-- nil.
function world:SwapShown(button)
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.Glow and frame:IsShown() then
            return frame.Icon.texture, frame.Glow.ProcStartAnim.playing
        end
    end
end

-- Whether the replacement shown on the button covers the button's cooldown
-- swipe (which like the client's uses the button's frame level).
function world:SwapCoversCooldown(button)
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.Glow and frame:IsShown() then
            return frame:GetFrameLevel() > button:GetFrameLevel()
        end
    end
end

-- The overlay frame (our secure button) on the button, shown or not.
function world:Overlay(button)
    for _, frame in ipairs(self.frames) do
        if frame.parent == button and frame.secure then
            return frame
        end
    end
end
