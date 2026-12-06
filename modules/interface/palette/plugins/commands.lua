-- The Commands plugin (">" by default): every command offered now
-- (ns:AddCommand, core/commands.lua), each with its icon, a grey line saying
-- what it is (a window, a profession, the feature it belongs to), and the
-- key bound to it on the right.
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
-- run, then to the commands' order. Without text: every command, the
-- recently run first.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Commands = {}
Palette.Commands = Commands

local DEFAULT_ICON = "Interface\\Icons\\INV_Misc_Gear_01"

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
            table.insert(aliases, ns:FoldSearchText(alias))
        end
    end
    return aliases
end

-- The key bound to the command, as the Key Bindings show it, or nil.
local function GetKeyText(command)
    local binding = command.binding or (command.click and "CLICK " .. command.click .. ":LeftButton")
    local key = binding and GetBindingKey(binding)
    return key and GetBindingText(key, 1) or nil
end

-- What Enter does: the command itself.
local function GetAction(command)
    return {
        id = "run",
        title = ns.L["interface.palette.actions.run"],
        binding = command.binding,
        click = command.click,
        spell = command.spellID,
        run = command.run,
    }
end

-- How well folded `query` matches the title or aliases: 0 for no match.
function Commands:Score(query, title, aliases)
    if query == "" then
        return 0
    end
    return ns:ScoreSearchWithAliases(query, ns:FoldSearchText(title), aliases, true)
end

-- The commands offered now matching folded `query`, best first; lastRun[key]:
-- how recently each was run. Without text: all of them, the recently run first.
function Commands:Search(query, lastRun)
    local found, scores = {}, {}
    for _, command in ipairs(ns:GetCommands()) do
        local title = GetTitle(command)
        local score = self:Score(query, title, GetAliases(command))
        if query == "" or score > 0 then
            local result = {
                id = command.key,
                title = title,
                subtitle = ns.L[command.subtitle],
                icon = command.icon or DEFAULT_ICON,
                value = GetKeyText(command),
                valueColor = ns.EntryRows.SUBTITLE_COLOR,
                score = score,
                order = command.order,
                actions = { GetAction(command) },
            }
            scores[result] = score
            table.insert(found, result)
        end
    end
    table.sort(found, function(a, b)
        if scores[a] ~= scores[b] then
            return scores[a] > scores[b]
        end
        local aRun, bRun = lastRun[a.id] or 0, lastRun[b.id] or 0
        if aRun ~= bRun then
            return aRun > bRun
        end
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.id < b.id
    end)
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "commands",
    order = 10,
    prefix = ">",
    rootLimit = 6,
    -- Without text: every command, the recently run first.
    listsWithoutText = true,
    remember = true,
    Search = function(query, context)
        return Commands:Search(query, context.lastRun)
    end,
})
