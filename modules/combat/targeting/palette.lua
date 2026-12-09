-- The command palette's Target by name plugin ("@" by default, after its prefix
-- only), and its actions on other plugins' NPCs.
--
-- With text: first what the player typed, found by part of a name (a mob
-- never met, or every mob whose name holds it), then the NPCs the
-- encyclopedia knows by that name, those spawning near the player first
-- (Encyclopedia:GetNPCResults, none while it's off), each found by its whole
-- name, under its own grey line (where it is).
-- Enter makes it the only mob the key looks for (Target); Add to
-- targets, among its actions, adds it to them.
-- After its prefix alone: the mobs the key looks for, each found by its whole
-- name or by part of it; Enter removes one, an action switches how it's
-- found, and with two or more, a last row clears them all. The palette stays
-- open on them.
--
-- NPCs other plugins list (the encyclopedia's, Nearby's) get Target and
-- Add to targets among their actions, by their subject's name.
--
-- Targeting:OpenList opens the palette on this plugin (Palette:OpenPlugin):
-- Choose names in Options.
--
-- The Look for your current target command makes what's targeted the only
-- mob the key looks for, by its whole name (Targeting:LookForTarget),
-- offered while something the key can look for is targeted.

local _, ns = ...

local Targeting = ns:GetFeature("combat", "targeting")

local STRINGS = "combat.targeting."
local ICON = "Interface\\Icons\\Ability_Hunter_SniperShot"
local CLEAR_ICON = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
-- The encyclopedia's NPCs listed under what's typed.
local MAX_NPCS = 10

-- Our own results' actions take the ids of those added to other plugins'
-- NPCs below, so an NPC's aren't listed twice.
local SET_ACTION = Targeting:GetLocaleKey("actions.set")
local ADD_ACTION = Targeting:GetLocaleKey("actions.add")

local function SetAction(name, exact)
    return {
        id = SET_ACTION,
        title = ns.L[SET_ACTION],
        run = function()
            Targeting:Target(name, exact)
        end,
    }
end

-- Target, then Add to targets while there's room.
local function Actions(name, exact)
    local actions = { SetAction(name, exact) }
    if Targeting:CanAdd(name) then
        table.insert(actions, {
            id = ADD_ACTION,
            title = ns.L[ADD_ACTION],
            run = function()
                Targeting:Add(name, exact)
            end,
        })
    end
    return actions
end

local function HowFound(exact)
    return ns.L[STRINGS .. (exact and "exact" or "partial")]
end

-- The mobs the key looks for, then a row clearing them.
local function ListMobs()
    local found = {}
    local mobs = Targeting:GetMobs()
    for index, mob in ipairs(mobs) do
        table.insert(found, {
            id = "mob." .. ns:FoldSearchText(mob.name),
            title = mob.name,
            subtitle = HowFound(mob.exact),
            icon = ICON,
            actions = {
                {
                    id = "remove",
                    title = ns.L[STRINGS .. "actions.remove"],
                    keepOpen = true,
                    run = function()
                        Targeting:Remove(index)
                    end,
                },
                {
                    id = "switch",
                    title = ns.L[STRINGS .. (mob.exact and "actions.partial" or "actions.exact")],
                    keepOpen = true,
                    run = function()
                        Targeting:SetExact(index, not mob.exact)
                    end,
                },
            },
        })
    end
    -- One mob: Remove does it.
    if #mobs > 1 then
        local clear = {
            id = "clear",
            title = ns.L[STRINGS .. "actions.clear"],
            keepOpen = true,
            run = function()
                Targeting:Clear()
            end,
        }
        table.insert(found, { id = "clear", title = clear.title, icon = CLEAR_ICON, actions = { clear } })
    end
    return found
end

-- What's typed, by part of its name, then the encyclopedia's NPCs by their
-- whole name; the encyclopedia's added once its search is done.
local function Find(text)
    local found = {
        { id = "typed", title = text, subtitle = HowFound(false), icon = ICON, actions = Actions(text, false) },
    }
    local npcs = ns:GetFeature("interface", "encyclopedia"):GetNPCResults(text, MAX_NPCS) or {}
    for _, result in ipairs(npcs) do
        local name = result.subject.name
        result.id = "npc." .. result.subject.id
        result.score = nil
        result.actions = Actions(name, true)
        table.insert(found, result)
    end
    return found
end

local plugin = ns:AddPalettePlugin(Targeting, {
    id = "targets",
    order = 38,
    prefix = "@",
    root = false,
    -- A result is what's typed, or a mob already chosen: nothing to hide.
    hideable = false,
    Search = function(query, context)
        if query == "" then
            return ListMobs()
        end
        local text = strtrim(context.text or "")
        if text == "" then
            return ListMobs()
        end
        return Find(text)
    end,
})

local function Palette()
    return ns:GetFeature("interface", "palette")
end

-- Opens the palette on the list (Choose names); returns whether it opened:
-- not in combat, nor without the palette or this plugin.
function Targeting:OpenList()
    return self:IsActive() and Palette():OpenPlugin(plugin)
end

-- What choosing mobs needs and is off ("Requires Command palette."), or nil.
function Targeting:GetListNeeds()
    local palette = Palette()
    local title = ns.L[palette:GetLocaleKey("title")]
    if not palette:IsActive() then
        return ns.L["core.needs"]:format(title)
    elseif not palette:IsPluginOn(plugin) then
        return ns.L["core.needsSetting"]:format(ns.L[plugin.key], title)
    end
end

-- Target and Add to targets, on other plugins' NPCs.
local function HasName(subject)
    return type(subject.name) == "string" and subject.name ~= ""
end

ns:AddPaletteAction(Targeting, {
    id = "set",
    order = 40,
    kinds = { npc = true },
    IsShown = HasName,
    run = function(subject)
        Targeting:Target(subject.name, true)
    end,
})

ns:AddPaletteAction(Targeting, {
    id = "add",
    order = 41,
    kinds = { npc = true },
    IsShown = function(subject)
        return HasName(subject) and Targeting:CanAdd(subject.name)
    end,
    run = function(subject)
        Targeting:Add(subject.name, true)
    end,
})

-- Look for your current target: what's targeted, the only mob the key looks for.
ns:AddCommand(Targeting, {
    id = "lookForTarget",
    icon = ICON,
    IsAvailable = function()
        return Targeting:GetTargetName() ~= nil
    end,
    run = function()
        Targeting:LookForTarget()
    end,
})
