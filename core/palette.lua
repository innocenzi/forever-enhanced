-- Palette plugins: what the command palette (interface.palette) searches,
-- each a plugin registered by any feature at file load, and offered only
-- while that feature (or part) is active and the player hasn't turned it
-- off. On the palette's own Options page (interface/palette/feature.lua
-- builds it from this registry), the player puts each plugin in every search
-- (its results in a section of its own, the sections ordered by their best
-- result's score), after its prefix only (">map", "?vancleef"), or off, and
-- can change its prefix.
--
-- A plugin is { id, order, part, prefix, root, rootLimit, listsWithoutText,
-- remember, hideable, settings, Prepare, Search }:
--   id            unique among plugins, the same from one session to the
--                 next: its options' keys in the palette's settings.
--   order         its place on the options page, and among the sections
--                 whose best results score the same.
--   part          the toggle key of the feature's part it belongs to: offered
--                 only while that part runs (as handlers).
--   prefix        its default prefix; root: in every search by default (true
--                 when nil), else after its prefix only.
--   rootLimit     how many of its results a section of every search shows
--                 while text is typed (default 4).
--   listsWithoutText  what it lists for no text shows in every search too
--                 (Commands: every command); else only after its prefix.
--   remember      the palette remembers the results the player runs, for
--                 context.lastRun (Commands: the recently run first).
--   hideable      the player can hide its results, Hide the last of their
--                 actions (true when nil; false for Options: a setting's
--                 actions are its values). The palette leaves the hidden
--                 ones out of what Search finds, by their id.
--   settings      more schema entries, nested under it on the options page
--                 (Bags: what Enter does); their values in context.settings.
--   Prepare()     readies what Search needs, the first time it searches after
--                 the palette opened (the encyclopedia builds its index).
--   Search(query, context)
--                 the results for `query` (folded, the prefix left out; ""
--                 for no text), in its order, or nil while it isn't ready
--                 (its data loading). The palette lists them by `score`,
--                 their order kept between equal scores. context.text:
--                 the text as typed, unfolded (the prefix left out), for
--                 what keeps the player's own letters (combat.targeting's
--                 names); context.root:
--                 searching for every search; context.settings[key]: its
--                 own settings' values; context.lastRun[id]: how recently
--                 each result ran, ids as strings (higher: more recently).
-- Its strings, under <module>.<feature>.plugins.<id>: its title (its
-- section's label, its dropdown's), .tooltip, and .placeholder (the empty
-- list after its prefix alone, saying what it finds).
-- ns:RefreshPalettePlugins() tells the palette when what Search finds
-- changed (its data loaded).
--
-- A result is { id, title, ... } (id: unique within the plugin, stable for
-- remembered results; all strings in the player's language, game names in
-- the client's), drawn by ns.EntryRows:Draw (core/rows.lua):
--   titleColor, subtitle, subtitleColor   colors: ColorMixin or { r, g, b }
--   icon (a file ID or path) | atlas | portrait (a creature display ID)
--   round (the icon in a ring), borderColor (an item's quality), mark |
--                markTexture (an atlas or a texture drawn in place of the
--                icon, unframed; markDesaturated: grey), known (a check in
--                the icon's corner)
--   value, valueColor, note, noteColor    the right-hand side
--   valueEnds | noteEnds  a GetTime() time: the time left until then in
--                place of the value or the note, counting down while shown
--                (a cooldown)
--   checked     true or false: a checkbox in place of the value (Options)
--   disabled    the row grey: what can't be changed now
--   score       an ns.SEARCH_MATCH value (0 for no text)
--   subject = { kind, id, link, name }  what it is ("item", "quest"...), for
--                the actions other features add (ns:AddPaletteAction); name:
--                an NPC's, in the client's language (combat.targeting's
--                actions need it)
--   actions = { action, ... } or GetActions(): the first is Enter's, the
--                others listed by the palette key
--   primary     the id of the action Enter runs, put first, when it isn't
--                its own first (one other features add: Link to chat)
--   listsActions  Enter lists its actions instead of running the first
--                (a dropdown's choices)
--   Draw(row)   draws the result on its row instead (the encyclopedia draws
--                its own entries, as in its window)
--   OnEnter(row) its tooltip
-- An action is { id, title, icon, kind = value, keepOpen, after, checked,
-- OnStep }, with one of these kinds, run from the palette's Enter key press:
--   binding = command  a key binding Enter passes through to: the game runs it
--                      untainted (the way to open Blizzard's windows)
--   click = name       clicks a named button the same way
--   spell = spellID    casts it, item = "bag slot" uses that item, and
--                      clickButton = frame clicks it, through the palette's
--                      secure button
--   run = function     our own code, for our own windows only
-- or none, for an action Enter leaves alone (a slider's value, OnStep).
--   keepOpen           (run only) the palette stays open and redraws
--   after = function   (binding, click and secure actions) our code, on the
--                      frame after the game ran it (Link to chat: the
--                      game's OPENCHAT, then the link put in the chat box)
--   checked            true or false: a check mark (or its empty box)
--                      before its title, for a value among others
--   OnStep(delta)      Left (-1) and Right (1) change its value, the
--                      palette redrawn (a slider's).
-- Actions are resolved each time they're shown, never cached: what they do
-- can change while the palette is open (a quest tracked, the tracker's
-- header shown).
-- A plugin never offers an action using a bag item (item = "bag slot") while
-- ns:IsItemUseRedirected() (core/itembuttons.lua): a window would take the
-- item instead (merchant, bank, mail, trade, auction house).
-- An action's id is its own; an action a feature adds (ns:AddPaletteAction)
-- has <module>.<feature>.actions.<id>, which a result's own action may take
-- to stand for it (the encyclopedia's results open themselves): the added
-- one is then left out.

local _, ns = ...

local plugins = {}
local pluginsById = {}
local refreshCallbacks = {}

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
    local registered = {
        feature = feature,
        id = id,
        key = feature:GetLocaleKey("plugins." .. id),
        order = plugin.order or math.huge,
        part = plugin.part,
        prefix = plugin.prefix,
        root = plugin.root ~= false,
        rootLimit = plugin.rootLimit or 4,
        listsWithoutText = plugin.listsWithoutText == true,
        remember = plugin.remember == true,
        hideable = plugin.hideable ~= false,
        settings = plugin.settings or {},
        Prepare = plugin.Prepare,
        Search = plugin.Search,
    }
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

-- Actions ------------------------------------------------------------------------

local ACTION_KINDS = { "binding", "click", "spell", "item", "clickButton", "run" }

-- The kind of an action (nil for none: an OnStep action's); an error for
-- several, or none without OnStep.
function ns:GetPaletteActionKind(action)
    local found
    for _, kind in ipairs(ACTION_KINDS) do
        if action[kind] ~= nil then
            assert(not found, "a palette action has one kind: " .. tostring(action.id))
            found = kind
        end
    end
    assert(found or action.OnStep, "a palette action needs a kind: " .. tostring(action.id))
    return found
end

-- Actions added to results by other features:
-- ns:AddPaletteAction(feature, { id, order, part, kinds, IsShown, text,
-- <kind> = value, keepOpen, after }): listed after a result's own actions
-- when its subject's kind is one of `kinds` ({ [kind] = true }; nil: any)
-- and IsShown(subject) (unset: always) says so, e.g. Open in encyclopedia on
-- items, quests, spells, NPCs and objects, Link to chat on anything with a
-- link. Its kind's value, and `after`, may be a function
-- of the subject (run(subject) and after(subject) are called with it;
-- another returning nil leaves the action out). `text`: the locale key of its
-- title (default its id, <module>.<feature>.actions.<id>).

local actions = {}

function ns:AddPaletteAction(feature, action)
    local id = feature:GetLocaleKey("actions." .. assert(action.id, "a palette action needs an id"))
    local kind = self:GetPaletteActionKind(action)
    assert(kind, "an added palette action needs a kind: " .. id)
    table.insert(actions, {
        feature = feature,
        id = id,
        kind = kind,
        order = action.order or math.huge,
        part = action.part,
        kinds = action.kinds,
        IsShown = action.IsShown,
        text = action.text or id,
        keepOpen = action.keepOpen,
        fields = action,
    })
    table.sort(actions, ByOrder)
end

-- The action resolved for `subject`, or nil when its kind's function returns nil.
local function Resolve(action, subject)
    local resolved = { id = action.id, title = ns.L[action.text], keepOpen = action.keepOpen }
    local value, after = action.fields[action.kind], action.fields.after
    if action.kind == "run" then
        resolved.run = function()
            value(subject)
        end
    elseif type(value) == "function" then
        resolved[action.kind] = value(subject)
        if resolved[action.kind] == nil then
            return nil
        end
    else
        resolved[action.kind] = value
    end
    if after then
        resolved.after = function()
            after(subject)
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
