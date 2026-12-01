-- Palette plugins: what the command palette (interface.palette) searches,
-- each a plugin registered by any feature at file load, and offered only
-- while that feature (or part) is active and the player has the plugin on
-- in the palette's options: in every search (each plugin's results in a
-- section of their own) or only after its prefix (">map", "?vancleef"). The
-- palette's options hold a toggle, "In every search" and the prefix for each
-- plugin (interface/palette/feature.lua builds them from this registry).
--
-- A plugin is { id, order, part, prefix, root, rootLimit, settings, Prepare,
-- Search }:
--   id            unique among plugins, the same from one session to the
--                 next: its options' keys in the palette's settings.
--   order         its place among the sections and in the options.
--   prefix        the default prefix; root: whether it is in every search by
--                 default (true when nil).
--   rootLimit     how many of its results a section of every search shows
--                 (default 4; nil text aside: see Search).
--   settings      more schema entries, nested under its toggle in the
--                 palette's options, keyed <id><Key> there (Bags: what Enter
--                 does); read with plugin:GetSetting(key).
--   Prepare()     readies what Search needs, the first time it searches after
--                 the palette opened (the encyclopedia builds its index).
--   Search(query, context)
--                 the results for `query` (folded, the prefix left out; ""
--                 for no text: what the plugin lists then, often nothing),
--                 best first, or nil while it isn't ready (its data loading).
--                 context.root: searching for every search (its results are
--                 cut to rootLimit); context.lastRun[id]: how recently each
--                 result was run (higher: more recently).
-- Its strings, under <module>.<feature>.plugins.<id>: its title (its
-- section's label, its toggle's), .tooltip, and .placeholder (the palette's
-- empty text while only it is searched, saying what it finds).
-- ns:RefreshPalettePlugins() tells the palette when what Search finds
-- changed (its data loaded).
--
-- A result is { id, title, ... } (id: unique within the plugin, stable for
-- recently run results; all strings in the player's language, game names in
-- the client's):
--   titleColor, subtitle, subtitleColor   colors: ColorMixin or { r, g, b }
--   icon (a file ID or path) | atlas | portrait (a creature display ID)
--   round (the icon in a ring), borderColor (an item's quality), mark |
--                markTexture (an atlas or a texture drawn in place of the
--                icon, unframed; markDesaturated: grey), known (a check in
--                the icon's corner)
--   value, valueColor, note, noteColor    the right-hand side
--   control = { type = "toggle", checked, disabled }: a checkbox in place
--                of the value (the Options plugin); disabled = true: the
--                row greyed, for what can't be used now
--   score       an ns.SEARCH_MATCH value: sections of every search are
--                ordered by their best
--   subject = { kind, id, link }  what it is ("item", "quest"...), for the
--                actions other features add (ns:AddPaletteAction)
--   actions = { action, ... } or GetActions(): the first is Enter's, the
--                others listed by the palette key
--   primary     the id of the action Enter runs, put first, when it isn't
--                its own first (one other features add: Link in chat)
--   listsActions  Enter lists its actions instead of running the first
--                (a dropdown's choices)
--   Draw(row)   draws the result on its row instead (an EntryRows row: the
--                encyclopedia draws its own entries)
--   OnEnter(row) its tooltip
-- An action is { id, title, binding | click | spell | item | clickButton |
-- run, keepOpen }, run from the palette's Enter key press:
--   binding = command  a key binding Enter passes through to: the game runs it
--                      untainted (the way to open Blizzard's windows)
--   click = name       clicks a named button the same way
--   spell = spellID    casts it, item = "bag slot" uses that item, and
--                      clickButton = frame clicks it, through the palette's
--                      secure button
--   run = function     our own code, for our own windows only
--   keepOpen           (run only) the palette stays open and redraws
--   after = function   (binding, click and secure actions) our code, on the
--                      frame after the game ran it (Link in chat: the
--                      game's OPENCHAT, then the link put in the chat box)
--   checked            true or false: a check mark (or its empty box)
--                      before its title, for a value among others
--   OnStep(delta)      Left (-1) and Right (1) change its value, the
--                      palette redrawn (a slider's).

local _, ns = ...

local plugins = {}
local pluginsById = {}
local refreshCallbacks = {}

local PluginMixin = {}

-- The value of one of the plugin's own `settings`, from the palette's.
function PluginMixin:GetSetting(key)
    return self.getSetting(self, key)
end

local function ByOrder(a, b)
    if a.order ~= b.order then
        return a.order < b.order
    end
    return a.id < b.id
end

-- Returns the registered plugin.
function ns:AddPalettePlugin(feature, plugin)
    local id = assert(plugin.id, "a palette plugin needs an id")
    assert(plugin.Search, "a palette plugin needs Search: " .. id)
    assert(type(plugin.prefix) == "string" and plugin.prefix:find("%S"), "a palette plugin needs a prefix: " .. id)
    assert(not pluginsById[id], "palette plugin already registered: " .. id)
    local registered = Mixin({
        feature = feature,
        id = id,
        key = feature:GetLocaleKey("plugins." .. id),
        order = plugin.order or math.huge,
        part = plugin.part,
        prefix = plugin.prefix,
        root = plugin.root ~= false,
        rootLimit = plugin.rootLimit or 4,
        settings = plugin.settings or {},
        Prepare = plugin.Prepare,
        Search = plugin.Search,
        getSetting = function(self, key)
            return self.settingsByKey[key].default
        end,
        settingsByKey = {},
    }, PluginMixin)
    for _, entry in ipairs(registered.settings) do
        registered.settingsByKey[entry.key] = entry
    end
    pluginsById[id] = registered
    table.insert(plugins, registered)
    table.sort(plugins, ByOrder)
    return registered
end

-- The plugins in order (whether active or not).
function ns:EnumeratePalettePlugins()
    return ipairs(plugins)
end

-- Whether the plugin's feature (or part) is active.
function ns:IsPalettePluginActive(plugin)
    return plugin.feature:IsHandlerActive(plugin.part)
end

-- callback(): what plugins find may have changed.
function ns:OnPalettePluginsChanged(callback)
    table.insert(refreshCallbacks, callback)
end

function ns:RefreshPalettePlugins()
    for _, callback in ipairs(refreshCallbacks) do
        securecallfunction(callback)
    end
end

-- Actions added to results by other features ---------------------------------------
-- ns:AddPaletteAction(feature, { id, order, part, kinds, IsShown, text,
-- binding | click | spell | item | clickButton | run, keepOpen }): listed
-- after a result's own actions when its subject's kind is one of `kinds`
-- ({ [kind] = true }; nil: any) and IsShown(subject) (unset: always) says so,
-- e.g. Open in encyclopedia on items and quests. Each action field may be a
-- function of the subject (run(subject) is called with it). `text`: the
-- locale key of its title (default <module>.<feature>.actions.<id>). The
-- subject's `plugin` is the ID of the plugin whose result it is.

local ACTION_KINDS = { "binding", "click", "spell", "item", "clickButton", "run" }
ns.PALETTE_ACTION_KINDS = ACTION_KINDS

local actions = {}

function ns:AddPaletteAction(feature, action)
    local id = assert(action.id, "a palette action needs an id")
    local count = 0
    for _, kind in ipairs(ACTION_KINDS) do
        count = count + (action[kind] ~= nil and 1 or 0)
    end
    assert(count == 1, "a palette action needs exactly one of " .. table.concat(ACTION_KINDS, ", ") .. ": " .. id)
    table.insert(actions, {
        feature = feature,
        id = feature:GetLocaleKey("actions." .. id),
        order = action.order or math.huge,
        part = action.part,
        kinds = action.kinds,
        IsShown = action.IsShown,
        text = action.text or feature:GetLocaleKey("actions." .. id),
        keepOpen = action.keepOpen,
        fields = action,
    })
    table.sort(actions, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.id < b.id
    end)
end

-- One action resolved for `subject`, or nil when a function field returns nil.
local function Resolve(action, subject)
    local resolved = { id = action.id, title = ns.L[action.text], keepOpen = action.keepOpen }
    if action.fields.after then
        resolved.after = function()
            action.fields.after(subject)
        end
    end
    for _, kind in ipairs(ACTION_KINDS) do
        local field = action.fields[kind]
        if kind == "run" and field then
            resolved.run = function()
                field(subject)
            end
        elseif type(field) == "function" then
            resolved[kind] = field(subject)
            if resolved[kind] == nil then
                return nil
            end
        elseif field ~= nil then
            resolved[kind] = field
        end
    end
    return resolved
end

-- The actions other features add to a result about `subject`, in order.
function ns:GetPaletteActions(subject)
    local found = {}
    if not subject then
        return found
    end
    for _, action in ipairs(actions) do
        local shown = action.feature:IsHandlerActive(action.part)
            and (not action.kinds or action.kinds[subject.kind])
            -- An error is reported, and hides the action.
            and (not action.IsShown or securecallfunction(action.IsShown, subject) == true)
        if shown then
            local resolved = securecallfunction(Resolve, action, subject)
            if resolved then
                table.insert(found, resolved)
            end
        end
    end
    return found
end
