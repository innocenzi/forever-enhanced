-- Commands: what the command palette (interface.palette) offers, registered
-- by any feature at file load and offered only while that feature (or part)
-- is active.
--
-- A command does one of four things, run from the palette's Enter key press:
--   binding = command  runs a key binding ("TOGGLECHARACTER0", or one of our
--                      Bindings.xml): Enter passes through to it, so the game
--                      runs it from the key press, untainted. The way to open
--                      Blizzard's windows.
--   click = name       clicks a named button the same way (a secure button of
--                      ours, a micro button).
--   spell = spellID    casts the spell the same way, through the palette's
--                      secure button (a profession's, to open its window). A
--                      function returns the spell to cast now (nil hides the
--                      command) and, when the spell's name isn't the right
--                      one, the game's own name for the command, in the
--                      client's language (a profession's, its spell being
--                      another's).
--   run = function     our own code, for our own windows only: Blizzard's
--                      would run tainted.
-- With `each = function`, a run command is offered once per value that
-- function returns now, a list of { id, title, ... }: run(value) is its code,
-- title (in the player's language) its title, and <key>.<id> its own key
-- (id: unique among them, the same from one session to the next), e.g. one
-- per addon settings page.
-- Its strings, under its key <module>.<feature>.commands.<id>, are the
-- palette's (titles and search words: interface/palette/search.lua).

local _, ns = ...

local commands = {}
local keys = {}

local ACTIONS = { "binding", "click", "spell", "run" }

-- command: { id, binding | click | spell | run, each, order, part,
-- IsAvailable }. id is unique within the feature; order (spaced by tens)
-- sorts the palette's empty list and breaks ties; part: the toggle key of the
-- part the command belongs to; IsAvailable(): true while it's offered
-- (unset: always), e.g. only in a guild.
function ns:AddCommand(feature, command)
    local actions = 0
    for _, action in ipairs(ACTIONS) do
        actions = actions + (command[action] and 1 or 0)
    end
    assert(actions == 1, "a command needs exactly one of binding, click, spell and run: " .. tostring(command.id))
    assert(not command.each or command.run, "a command with each needs run: " .. tostring(command.id))
    local key = feature:GetLocaleKey("commands." .. assert(command.id, "a command needs an id"))
    assert(not keys[key], "command already registered: " .. key)
    keys[key] = true
    table.insert(commands, {
        feature = feature,
        key = key,
        binding = command.binding,
        click = command.click,
        spell = command.spell,
        run = command.run,
        each = command.each,
        order = command.order or math.huge,
        part = command.part,
        IsAvailable = command.IsAvailable,
    })
end

-- The spell a command casts now and its name from the game, if it has one.
-- An error is reported, and hides the command.
local function ResolveSpell(command)
    if type(command.spell) == "function" then
        return securecallfunction(command.spell)
    end
    return command.spell
end

-- Adds one record per value of a command with each, sharing its strings.
local function OfferEach(command, offered)
    -- An error is reported, and offers none.
    for _, value in ipairs(securecallfunction(command.each) or {}) do
        table.insert(offered, {
            key = command.key .. "." .. value.id,
            strings = command.key,
            title = value.title,
            run = function()
                command.run(value)
            end,
            order = command.order,
        })
    end
end

-- Adds the command to `offered` as offered now, if it is.
local function Offer(command, offered)
    if not command.feature:IsHandlerActive(command.part) then
        return
    end
    -- An error is reported, and hides the command.
    if command.IsAvailable and securecallfunction(command.IsAvailable) ~= true then
        return
    end
    if command.each then
        OfferEach(command, offered)
        return
    end
    local spellID, title = ResolveSpell(command)
    if command.spell and not spellID then
        return
    end
    table.insert(offered, {
        key = command.key,
        strings = command.key,
        binding = command.binding,
        click = command.click,
        spellID = spellID,
        title = title,
        run = command.run,
        order = command.order,
    })
end

-- The commands offered right now, each a record: { key, strings, binding |
-- click | spellID | run, title, order } (key: <module>.<feature>.commands.<id>,
-- plus .<id> of each value for a command with each; strings: the key of its
-- strings, the command's; title: the game's name for a spell command, if its
-- function gave one, or each value's).
function ns:GetCommands()
    local offered = {}
    for _, command in ipairs(commands) do
        Offer(command, offered)
    end
    return offered
end

-- Command providers: commands found from the typed text rather than listed
-- ahead (the encyclopedia's entries), offered only while their feature (or
-- part) is active, and only when the text starts with the provider's prefix
-- ("?vancleef"): the palette then lists what it finds, in its order, instead
-- of commands. A provider is { id, prefix, part, Prepare, Search }:
--   Prepare()     readies what Search needs, the first time the text starts
--                 with the prefix after the palette opened (the encyclopedia
--                 builds its index).
--   Search(text)  the commands matching `text` (folded, the prefix left out,
--                 never ""), best first, each { id, title, label, run }
--                 (label, in the player's language, shown where a key would
--                 be; run(), our own code, as a run command's), or nil while
--                 it isn't ready (its data loading).
-- Its strings, under its key <module>.<feature>.providers.<id>: .placeholder,
-- the palette's empty text while it is active (saying the prefix).
-- ns:RefreshCommandProviders() tells the palette when what Search finds
-- changed (its data loaded).

local providers = {}
local refreshCallbacks = {}
-- The providers prepared since the palette opened.
local prepared = {}
-- What Collect returns for a provider that isn't ready.
local LOADING = {}

-- Whether one prefix starts the other: the palette couldn't tell their text apart.
local function Overlap(a, b)
    return a:sub(1, #b) == b or b:sub(1, #a) == a
end

function ns:AddCommandProvider(feature, provider)
    assert(provider.id and provider.prefix and provider.Search, "a command provider needs an id, a prefix and Search")
    assert(provider.prefix ~= "", "a command provider's prefix can't be empty: it would hide every command")
    local key = feature:GetLocaleKey("providers." .. provider.id)
    assert(not keys[key], "command provider already registered: " .. key)
    for _, other in ipairs(providers) do
        assert(not Overlap(provider.prefix, other.prefix), "prefix taken by " .. other.key .. ": " .. provider.prefix)
    end
    keys[key] = true
    table.insert(providers, {
        feature = feature,
        key = key,
        prefix = provider.prefix,
        part = provider.part,
        Prepare = provider.Prepare,
        Search = provider.Search,
    })
end

local function IsProviderActive(provider)
    return provider.feature:IsHandlerActive(provider.part)
end

-- The palette opened: each provider is prepared again once its prefix is typed.
function ns:ResetCommandProviders()
    wipe(prepared)
end

-- The active provider whose prefix starts the typed `text`, and the text
-- after it; nil when none (the palette lists commands).
local function FindProvider(text)
    for _, provider in ipairs(providers) do
        if IsProviderActive(provider) and text:sub(1, #provider.prefix) == provider.prefix then
            return provider, text:sub(#provider.prefix + 1)
        end
    end
end

-- What the provider finds for `query`, as records { key, title, label, run }
-- (key: the provider's, then .<id>), or LOADING.
local function Collect(provider, query)
    local results = provider.Search(query)
    if results == nil then
        return LOADING
    end
    local found = {}
    for _, result in ipairs(results) do
        assert(result.id and result.title and result.run, "a provider's result needs an id, a title and run")
        table.insert(found, {
            key = provider.key .. "." .. result.id,
            title = result.title,
            label = result.label,
            run = result.run,
        })
    end
    return found
end

-- What the provider whose prefix starts the typed `text` finds for the rest:
-- its records ({ key, title, label, run }), and why there are none, if so:
-- "prompt" for the prefix alone, "loading" while it isn't ready. Nil when no
-- active provider's prefix starts the text (the palette lists commands).
function ns:SearchCommandProviders(text)
    local provider, rest = FindProvider(text)
    if not provider then
        return nil
    end
    if provider.Prepare and not prepared[provider] then
        prepared[provider] = true
        -- An error is reported, and Search still runs.
        securecallfunction(provider.Prepare)
    end
    local query = ns:FoldSearchText(rest)
    if query == "" then
        return {}, "prompt"
    end
    -- An error (a malformed result too) is reported, and finds nothing.
    local found = securecallfunction(Collect, provider, query)
    if found == LOADING then
        return {}, "loading"
    end
    return found or {}
end

-- The palette's empty text: the first active provider's (saying its prefix), or nil.
function ns:GetCommandProviderPlaceholder()
    for _, provider in ipairs(providers) do
        if IsProviderActive(provider) then
            return ns.L[provider.key .. ".placeholder"]
        end
    end
end

-- callback(): what providers find may have changed.
function ns:OnCommandProvidersChanged(callback)
    table.insert(refreshCallbacks, callback)
end

function ns:RefreshCommandProviders()
    for _, callback in ipairs(refreshCallbacks) do
        securecallfunction(callback)
    end
end
