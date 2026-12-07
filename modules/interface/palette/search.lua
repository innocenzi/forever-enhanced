-- What the typed text lists: when it starts with the prefix of a plugin the
-- player has on, that plugin's results alone, all of them, in its order (the
-- longest prefix wins, then the plugins' order: the player's prefixes may
-- share a start); otherwise every search, the results of each plugin in it
-- in a section of their own, at most its rootLimit while text is typed,
-- sections ordered by their best match (a result's score), then by the
-- plugins' order. A section is labeled with its plugin's title when there
-- are several.
--
-- A plugin is prepared the first time it searches after the palette opened
-- (with text, in every search: its data may be costly); one not ready yet
-- says the list is loading after its prefix, and is left out of every search.
-- Without text, every search lists only the plugins that list something then
-- (listsWithoutText: Commands). A plugin's results are listed by score, its
-- own order kept between equal scores.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Search = {}
Palette.Search = Search

-- The plugins prepared since the palette opened.
local prepared = {}

-- The palette opened: each plugin is prepared again when it first searches.
function Search:Reset()
    wipe(prepared)
end

local function Prepare(plugin)
    if plugin.Prepare and not prepared[plugin] then
        prepared[plugin] = true
        -- An error is reported, and Search still runs.
        securecallfunction(plugin.Prepare)
    end
end

local NOT_READY = {}

local function CallSearch(plugin, query, context)
    return plugin.Search(query, context) or NOT_READY
end

-- The best score first, the plugin's order kept between equal ones.
local function SortByScore(results)
    local order = {}
    for index, result in ipairs(results) do
        order[result] = index
    end
    table.sort(results, function(a, b)
        local aScore, bScore = a.score or 0, b.score or 0
        if aScore ~= bScore then
            return aScore > bScore
        end
        return order[a] < order[b]
    end)
end

-- A result's key in the list, and on the list of hidden results (hidden.lua).
local function Key(plugin, result)
    return plugin.id .. ":" .. tostring(result.id)
end

-- The plugin's results for folded `query` (`text` as typed), by score, or nil
-- while it isn't ready: but those the player hid (hidden.lua), left out
-- before any limit, so the next ones take their place. An error is reported,
-- and finds nothing.
local function Collect(plugin, query, text, root)
    local context = {
        text = text,
        root = root,
        settings = Palette:GetPluginSettings(plugin),
        lastRun = plugin.remember and Palette.Store:GetLastRun(plugin.id) or {},
    }
    local results = securecallfunction(CallSearch, plugin, query, context)
    if results == NOT_READY then
        return nil
    end
    local hides = plugin.hideable and Palette.Hidden:Count() > 0
    local valid = {}
    for _, result in ipairs(type(results) == "table" and results or {}) do
        if result.id ~= nil and result.title and not (hides and Palette.Hidden:Has(Key(plugin, result))) then
            table.insert(valid, result)
        end
    end
    SortByScore(valid)
    return valid
end

-- An entry of the list: { key, plugin, result }.
local function Entry(plugin, result)
    return { key = Key(plugin, result), plugin = plugin, result = result }
end

-- The plugin the player has on whose prefix starts `text`, and the text
-- after it; nil when none.
function Search:FindPrefixPlugin(text)
    local found, foundPrefix
    for _, plugin in ns:EnumeratePalettePlugins() do
        if Palette:IsPluginOn(plugin) then
            local prefix = Palette:GetPluginPrefix(plugin)
            if text:sub(1, #prefix) == prefix and (not found or #prefix > #foundPrefix) then
                found, foundPrefix = plugin, prefix
            end
        end
    end
    if found then
        return found, text:sub(#foundPrefix + 1)
    end
end

-- The plugins in every search, in order.
local function RootPlugins()
    local found = {}
    for _, plugin in ns:EnumeratePalettePlugins() do
        if Palette:IsPluginOn(plugin) and Palette:IsPluginInRoot(plugin) then
            table.insert(found, plugin)
        end
    end
    return found
end

-- The plugins the player has on but only after their prefix, in order.
function Search:GetPrefixOnlyPlugins()
    local found = {}
    for _, plugin in ns:EnumeratePalettePlugins() do
        if Palette:IsPluginOn(plugin) and not Palette:IsPluginInRoot(plugin) then
            table.insert(found, plugin)
        end
    end
    return found
end

local function SearchPlugin(plugin, rest)
    Prepare(plugin)
    local query = ns:FoldSearchText(rest)
    local results = Collect(plugin, query, rest, false)
    if not results then
        return {}, "loading", plugin
    end
    local items = {}
    for _, result in ipairs(results) do
        table.insert(items, Entry(plugin, result))
    end
    if #items == 0 and query == "" then
        return items, "prompt", plugin
    end
    return items, nil, plugin
end

local function SearchRoot(text)
    local query = ns:FoldSearchText(text)
    local sections = {}
    for _, plugin in ipairs(RootPlugins()) do
        local results
        if query ~= "" or plugin.listsWithoutText then
            Prepare(plugin)
            results = Collect(plugin, query, text, true)
        end
        if results and #results > 0 then
            local limit = query == "" and #results or math.min(#results, plugin.rootLimit)
            local section = { plugin = plugin, best = results[1].score or 0, entries = {} }
            for index = 1, limit do
                table.insert(section.entries, Entry(plugin, results[index]))
            end
            table.insert(sections, section)
        end
    end
    table.sort(sections, function(a, b)
        if a.best ~= b.best then
            return a.best > b.best
        end
        if a.plugin.order ~= b.plugin.order then
            return a.plugin.order < b.plugin.order
        end
        return a.plugin.id < b.plugin.id
    end)
    local items = {}
    for _, section in ipairs(sections) do
        if #sections > 1 then
            table.insert(items, { label = true, text = ns.L[section.plugin.key] })
        end
        for _, entry in ipairs(section.entries) do
            table.insert(items, entry)
        end
    end
    return items
end

-- What `text` lists: items (entries { key, plugin, result } and section
-- labels { label = true, text }), why there are no entries if so ("prompt":
-- a prefix alone; "loading"), and the plugin searched alone after its
-- prefix, if any.
function Search:Find(text)
    local plugin, rest = self:FindPrefixPlugin(text)
    if plugin then
        return SearchPlugin(plugin, rest)
    end
    return SearchRoot(text)
end
