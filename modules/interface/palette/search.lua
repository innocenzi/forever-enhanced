-- What the palette lists for each command (ns:AddCommand, core/commands.lua),
-- matching typed text against it, and its order.
--
-- A command's title is the game's own name, in the client's language, for a
-- binding (its name in the Key Bindings) and a spell (the one its function
-- gave, a profession's, else the spell's), the one an `each` value gave,
-- its key's string otherwise (<module>.<feature>.commands.<id>). Its
-- aliases, found in every language: its English name, the enUS string of its
-- key (for a command the game names, written in enUS only: never shown), and
-- the space-separated words of <...>.commands.<id>.keywords, in English and
-- in the player's language (an `each` value's: its command's).
--
-- Text is matched by ns:ScoreSearch (core/search.lua): folded, from a prefix
-- down to letters in order. Aliases (the English name, keywords) count too,
-- just below the title, letters in order aside. Ties go to the most recently
-- run, then to the commands' order.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Search = {}
Palette.Search = Search

local function GetTitle(command)
    if command.binding then
        return GetBindingName(command.binding)
    elseif command.spellID then
        return command.title or C_Spell.GetSpellName(command.spellID) or ns.L[command.key]
    end
    return command.title or ns.L[command.key]
end

local function GetAliases(command)
    local candidates = {
        ns:GetLocaleString("enUS", command.strings),
        ns:GetLocaleString("enUS", command.strings .. ".keywords"),
        rawget(ns.L, command.strings .. ".keywords"),
    }
    local aliases, seen = {}, {}
    for index = 1, 3 do
        local alias = candidates[index]
        if alias and not seen[alias] then
            seen[alias] = true
            table.insert(aliases, alias)
        end
    end
    return aliases
end

-- The commands offered right now (ns:GetCommands), as entries: { key, title,
-- aliases, order, command }.
function Search:GetEntries()
    local entries = {}
    for _, command in ipairs(ns:GetCommands()) do
        table.insert(entries, {
            key = command.key,
            title = GetTitle(command),
            aliases = GetAliases(command),
            order = command.order,
            command = command,
        })
    end
    return entries
end

-- What the command provider whose prefix starts `text` finds for the rest
-- ("?vancleef"), as entries in its order, and why there are none, if so
-- ("prompt", "loading": ns:SearchCommandProviders); nil when no prefix starts
-- it (the palette lists commands).
function Search:GetProvidedEntries(text)
    local found, status = ns:SearchCommandProviders(text)
    if not found then
        return nil
    end
    local entries = {}
    for _, command in ipairs(found) do
        table.insert(entries, { key = command.key, title = command.title, provided = true, command = command })
    end
    return entries, status
end

-- How well typed `text` matches the entry ({ title, aliases }): 0 for no match.
function Search:Score(entry, text)
    local query = ns:FoldSearchText(text)
    if query == "" then
        return 0
    end
    local aliases = {}
    for index, alias in ipairs(entry.aliases or {}) do
        aliases[index] = ns:FoldSearchText(alias)
    end
    return ns:ScoreSearchWithAliases(query, ns:FoldSearchText(entry.title), aliases, true)
end

-- The entries ({ key, title, aliases, order }) matching `text`, best first;
-- lastRun[key]: how recently each was run (higher: more recently). With no
-- text: all of them, the recently run first.
function Search:Rank(entries, text, lastRun)
    local empty = ns:FoldSearchText(text) == ""
    local ranked, scores = {}, {}
    for _, entry in ipairs(entries) do
        local score = empty and 0 or self:Score(entry, text)
        if empty or score > 0 then
            scores[entry] = score
            table.insert(ranked, entry)
        end
    end
    table.sort(ranked, function(a, b)
        if scores[a] ~= scores[b] then
            return scores[a] > scores[b]
        end
        local aRun, bRun = lastRun[a.key] or 0, lastRun[b.key] or 0
        if aRun ~= bRun then
            return aRun > bRun
        end
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.key < b.key
    end)
    return ranked
end
