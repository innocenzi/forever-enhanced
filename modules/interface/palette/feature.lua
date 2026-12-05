-- Command palette: a key the player binds opens a search box over what
-- plugins find (core/palette.lua): commands (Blizzard's windows, the
-- interface's toggles, other features' windows), the encyclopedia, the quest
-- log, options, bag items. Typing filters them, Up and Down pick one, Enter
-- runs it, and the palette key again lists what else can be done with it
-- (its actions).
--
-- The palette has an Options page of its own: its key, how long a search is
-- kept once it's closed (opened again in time, the palette still holds the
-- text, selected: typing replaces it), then for each plugin a dropdown
-- labeled with its title (in every search, its results in a section of their
-- own; after its prefix only, ">map", "?vancleef"; off), with its prefix and
-- its own settings nested under it, greyed while it's off. They are built
-- from the plugins registered (`settings` as a function, core/addon.lua).
--
-- Our code never opens Blizzard's windows (they would run tainted): while the
-- palette is open, an override binding maps Enter to the picked action's key
-- binding, and the palette lets Enter through to the bindings, so the game
-- runs it from the key press. The palette takes every other key. Override
-- bindings and key passthrough can't change in combat: the palette doesn't
-- open then, and closes as combat starts.
--
-- Files of this slice:
--   feature.lua   registration, schema (built from the plugins), lifecycle,
--                 each plugin's options (this file)
--   locales.lua   strings
--   blizzard.lua  Blizzard's commands (ns:AddCommand)
--   store.lua     recently run results (plugins that remember)
--   search.lua    what the typed text lists: a plugin's alone after its
--                 prefix, else every search's sections
--   footer.lua    the bar under the list: the prefixes, what Enter and the
--                 palette key do
--   window.lua    the palette: text, results, keys, the Enter override
--   actions.lua   the picked result's actions (the palette key again), and
--                 Link to chat for anything with a link
--   clicks.lua    mouse clicks: Left runs what Enter would (a secure button
--                 over the row for spells, items, frames), Right lists actions
--   plugins/      the palette's own plugins:
--     commands.lua  every command (ns:AddCommand): titles, search words, ranking
--     quests.lua    the quest log's quests: their details opened, tracked
--     options.lua   the addon's options, changed from the palette
--     bags.lua      bag items: shown in the bags, used, linked (Enter's a setting)
--     spells.lua    the spellbook's spells, its flyouts' too (teleports): cast

local _, ns = ...

local BINDING = "FOREVERENHANCED_PALETTE"

local Palette

-- "enter" -> "Enter": a plugin's own setting's key in the palette's schema
-- (<id><Key>).
local function PluginKey(plugin, key)
    return plugin.id .. key:sub(1, 1):upper() .. key:sub(2)
end

-- The feature (and part) a plugin needs, as `needs` names it; nil for ours.
local function PluginNeeds(plugin)
    if plugin.feature == Palette then
        return nil
    end
    local path = plugin.feature:GetLocaleKey()
    return plugin.part and path .. "." .. plugin.part or path
end

-- What the player does with a plugin: its results in every search, only
-- after its prefix, or never.
local MODES = { "root", "prefix", "off" }
-- The modes it is searched in, for the settings nested under its dropdown.
local SEARCHED = { "root", "prefix" }

-- The palette's key, how long it keeps a search, then for each plugin its mode (a dropdown labeled with
-- its title), its prefix and its own settings, nested under it.
local function BuildSettings()
    local settings = {
        { key = "key", type = "binding", binding = BINDING },
        -- Seconds the typed text outlives the palette (window.lua); 0: never.
        { key = "keepSearch", type = "slider", default = 3, min = 0, max = 30, step = 1 },
    }
    for _, plugin in ns:EnumeratePalettePlugins() do
        local requires = { [plugin.id] = SEARCHED }
        table.insert(settings, {
            key = plugin.id,
            type = "dropdown",
            default = plugin.root and "root" or "prefix",
            options = MODES,
            strings = plugin.key,
            optionStrings = "interface.palette.pluginMode",
            needs = PluginNeeds(plugin),
        })
        table.insert(settings, {
            key = plugin.id .. "Prefix",
            type = "text",
            default = plugin.prefix,
            strings = "interface.palette.pluginPrefix",
            requires = requires,
        })
        for _, entry in ipairs(plugin.settings) do
            local copy = CopyTable(entry)
            copy.key = PluginKey(plugin, entry.key)
            copy.strings = plugin.key .. "." .. entry.key
            copy.requires = requires
            table.insert(settings, copy)
        end
    end
    return settings
end

Palette = ns:RegisterFeature("interface", "palette", {
    page = "palette",
    order = 1,
    settings = BuildSettings,
})

Palette.BINDING = BINDING

-- A plugin's saved value of `key` in the palette's schema, or `default`:
-- a plugin registered after the options were built has none.
local function GetSaved(key, default)
    local value = Palette.db[key]
    if value == nil then
        return default
    end
    return value
end

-- What the player does with the plugin: "root", "prefix" or "off".
local function GetMode(plugin)
    return GetSaved(plugin.id, plugin.root and "root" or "prefix")
end

-- The values of the plugin's own settings, by their key ({ enter = "show" }).
function Palette:GetPluginSettings(plugin)
    local values = {}
    for _, entry in ipairs(plugin.settings) do
        values[entry.key] = GetSaved(PluginKey(plugin, entry.key), entry.default)
    end
    return values
end

-- Whether the player has the plugin on (and it is active).
function Palette:IsPluginOn(plugin)
    return ns:IsPalettePluginActive(plugin) and GetMode(plugin) ~= "off"
end

-- Whether the plugin's results are in every search (else only after its prefix).
function Palette:IsPluginInRoot(plugin)
    return GetMode(plugin) == "root"
end

-- The prefix listing only the plugin's results, the player's or its default.
function Palette:GetPluginPrefix(plugin)
    local prefix = self.db[plugin.id .. "Prefix"]
    if type(prefix) ~= "string" or not prefix:find("%S") then
        return plugin.prefix
    end
    return strtrim(prefix)
end

-- The key binding's action (Bindings.xml).
function Palette:OnBinding()
    if not self:IsActive() then
        return
    end
    if InCombatLockdown() then
        ns:Error(ERR_NOT_IN_COMBAT)
        return
    end
    self.Window:Toggle()
end

function Palette:OnDisable()
    self.Window:Close()
    self.Bags:Disable()
    self.Spells:Disable()
    ns:RefreshItemButtons()
end

-- The key binding's name, in the player's language once it's known.
ns:CreateEventListener({
    PLAYER_LOGIN = function(listener)
        listener:Unregister("PLAYER_LOGIN")
        _G["BINDING_NAME_" .. BINDING] = ns.L["interface.palette.binding"]
    end,
}):Start()
