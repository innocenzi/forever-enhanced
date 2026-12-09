-- Target by name: a key the player binds targets what they look for (a mob,
-- an NPC, anything with a name), puts a skull on an enemy found ("mark") and
-- says what it found ("announce"). Each character keeps its own list of
-- names, up to MAX_MOBS, set from the command palette (palette.lua): what the
-- player types targets by part of a name (/target), an NPC they pick by its
-- whole name (/targetexact), so a mob never met is found too; a hunter's wishlist
-- beast adds itself by its whole name as it comes in view (Targeting:Add,
-- interface.encyclopedia's pets/alerts.lua). The palette
-- opens on that list from Choose names (the feature's button in Options);
-- without the palette (or the plugin off), Options says what it needs. With
-- the list empty, the key looks for what's targeted instead, by its whole
-- name (LookForTarget), as does the palette's Look for your current target;
-- with nothing targeted either, it says so (button.lua). Its settings are
-- on the Around you page; its code stays in the combat module (and its saved
-- variables with it).
--
-- Targeting needs secure code: the key clicks our secure button (a click
-- binding in Bindings.xml), whose macro has a line per mob (button.lua). Its
-- text can't change in combat: a change made then (the settings panel, a
-- reload, the group) waits for combat's end; the palette doesn't open in combat.
--
-- Measured: /target finds dead mobs too ("skipDead" lets them go: button.lua).
--
-- Unmeasured, to check in game (the default lines' order relies on the first two):
--   * a line finding no mob leaves the target as it is;
--   * the last line finding one wins, so the lines go last mob first and the
--     first mob of the list wins;
--   * whether /target takes the nearest match, a dead one before a living one
--     farther away (then "skipDead" ends with no target while it's there), or
--     goes on to the next match when pressed again;
--   * /target finds a name holding the text anywhere, case aside, and skips
--     players and friendly NPCs (the skull doesn't go on them: button.lua);
--   * /target and /targetexact work in the French client, and find accented
--     names.
--
-- Files of this slice:
--   feature.lua  registration, schema, the character's mobs and lifecycle (this file)
--   locales.lua  strings
--   button.lua   the secure button the key clicks, its macro, the skull, the key's name
--   palette.lua  the command palette's Target by name plugin, its actions on
--                NPCs, the palette opened on the list, the command looking
--                for the current target

local _, ns = ...

-- The key binding the player sets (here, or in Key Bindings), clicking our button (Bindings.xml).
local BUTTON_NAME = "ForeverEnhancedTargetButton"
local BINDING = "CLICK " .. BUTTON_NAME .. ":LeftButton"

local Targeting = ns:RegisterFeature("combat", "targeting", {
    page = "around",
    order = 1,
    settings = {
        { key = "key", type = "binding", binding = BINDING },
        { key = "skipDead", type = "toggle", default = true },
        { key = "mark", type = "toggle", default = true },
        { key = "announce", type = "toggle", default = true },
    },
    -- Choose names: the palette opened on the list (palette.lua).
    action = "choose",
})

Targeting.BUTTON_NAME = BUTTON_NAME
Targeting.BINDING = BINDING
-- The most mobs the key looks for: a line each in its macro.
Targeting.MAX_MOBS = 8

-- A name as a macro line takes it: one line (control characters out), no
-- ";" (it would end the name: macro options), trimmed; nil when nothing is left.
local function CleanName(name)
    if type(name) ~= "string" then
        return nil
    end
    name = strtrim((name:gsub("[%c;]", " ")))
    return name ~= "" and name or nil
end

-- The mob listed under `name` (case and accents aside, as IsLookedFor
-- compares), and its index.
local function Find(mobs, name)
    local wanted = ns:FoldSearchText(name)
    for index, mob in ipairs(mobs) do
        if ns:FoldSearchText(mob.name) == wanted then
            return mob, index
        end
    end
end

-- The character's saved mobs: { { name, exact } }, the first winning. What
-- the saved variables hold is checked: entries without a usable name, the
-- same name twice and those past MAX_MOBS are dropped.
local function Saved()
    local store = Targeting:GetCharacterStore()
    local mobs = {}
    for _, mob in ipairs(type(store.mobs) == "table" and store.mobs or {}) do
        local name = type(mob) == "table" and CleanName(mob.name)
        if name and #mobs < Targeting.MAX_MOBS and not Find(mobs, name) then
            table.insert(mobs, { name = name, exact = mob.exact == true })
        end
    end
    store.mobs = mobs
    return mobs
end

-- The list changed: the key's macro follows, and the palette.
local function Changed()
    if Targeting:IsActive() then
        Targeting.Button:Refresh()
        ns:RefreshPalettePlugins()
    end
end

-- The mobs the key looks for, a copy: { { name, exact } }, the first winning.
function Targeting:GetMobs()
    local copy = {}
    for _, mob in ipairs(Saved()) do
        table.insert(copy, { name = mob.name, exact = mob.exact })
    end
    return copy
end

-- Whether Add would add `name`: the list has room, or holds it already.
function Targeting:CanAdd(name)
    name = CleanName(name)
    local mobs = Saved()
    return name ~= nil and (#mobs < self.MAX_MOBS or Find(mobs, name) ~= nil)
end

-- The key looks for `name` alone: its whole name when `exact`, else part of it.
function Targeting:Target(name, exact)
    name = CleanName(name)
    if not name then
        return
    end
    self:GetCharacterStore().mobs = { { name = name, exact = exact == true } }
    Changed()
end

-- The key looks for `name` too, last; a name listed already only changes how
-- it's found. Nothing past MAX_MOBS.
function Targeting:Add(name, exact)
    name = CleanName(name)
    if not name or not self:CanAdd(name) then
        return
    end
    local mobs = Saved()
    local mob = Find(mobs, name)
    if mob then
        mob.exact = exact == true
    else
        table.insert(mobs, { name = name, exact = exact == true })
    end
    Changed()
end

-- The key stops looking for the mob at `index`.
function Targeting:Remove(index)
    if table.remove(Saved(), index) then
        Changed()
    end
end

-- The mob at `index` found by its whole name, or by part of it.
function Targeting:SetExact(index, exact)
    local mob = Saved()[index]
    if mob then
        mob.exact = exact == true
        Changed()
    end
end

-- The name of what's targeted, for the key to look for; nil with no
-- target, a player (/target skips players: unmeasured) or a secret name.
function Targeting:GetTargetName()
    local exists, isPlayer, name = UnitExists("target"), UnitIsPlayer("target"), UnitName("target")
    if ns:IsAnySecret(exists, isPlayer, name) or not exists or isPlayer then
        return nil
    end
    return CleanName(name)
end

-- The key looks for what's targeted alone, by its whole name, and says so at
-- the top of the screen; nothing without a target it can look for.
function Targeting:LookForTarget()
    local name = self:GetTargetName()
    if name then
        self:Target(name, true)
        ns:Warning(ns.L["combat.targeting.lookingFor"]:format(name))
    end
end

function Targeting:Clear()
    self:GetCharacterStore().mobs = {}
    Changed()
end

-- Whether `name` (a unit's) is one of the mobs looked for: the whole name, or
-- holding the text of one found by part of its name, case and accents aside
-- (folded: Lua's lower() leaves "É" as it is).
function Targeting:IsLookedFor(name)
    if type(name) ~= "string" then
        return false
    end
    local folded = ns:FoldSearchText(name)
    for _, mob in ipairs(Saved()) do
        local wanted = ns:FoldSearchText(mob.name)
        if folded == wanted or (not mob.exact and folded:find(wanted, 1, true)) then
            return true
        end
    end
    return false
end

-- Ends the feature's tooltip in Options (core/settings.lua): the mobs looked
-- for, then what choosing them needs, when it's off.
function Targeting:GetStatusText()
    local names = {}
    for _, mob in ipairs(Saved()) do
        table.insert(names, mob.name)
    end
    local status = #names == 0 and ns.L["combat.targeting.statusNone"]
        or ns.L["combat.targeting.status"]:format(table.concat(names, ", "))
    local needs = self:GetListNeeds()
    return needs and status .. "\n\n" .. needs or status
end

-- The palette opened on the list, or Blizzard's red error text saying why it
-- can't: what it needs, or combat.
function Targeting:ChooseMobs()
    if not self:OpenList() then
        ns:Error(self:GetListNeeds() or ERR_NOT_IN_COMBAT)
    end
end

-- Choose names, beside the feature's checkbox in Options.
function Targeting:OnAction(key)
    if key == "choose" then
        self:ChooseMobs()
    end
end

function Targeting:OnEnable()
    self.Button:Enable()
end

function Targeting:OnDisable()
    self.Button:Disable()
end

-- "skipDead" and "mark" change the macro ("announce" is read at each press).
function Targeting:OnSettingChanged()
    self.Button:Refresh()
end
