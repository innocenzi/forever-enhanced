-- Hidden results, for the whole account: { hidden = { saved, ... } }, the
-- last hidden last. A result the player hid (Hide, the last of its actions:
-- window.lua) is left out of every search (search.lua) until it's restored
-- from Options (editor.lua). It is hidden by its key in the list
-- ("<plugin>:<id>"): that row alone, not what it stands for in other plugins
-- (a spell's rank hidden in Spells leaves the spell's encyclopedia entry).
--
-- saved = { key, title, ... }: the result's title and what it was drawn with
-- when it was hidden (DRAWN), for the list in Options to show it without
-- searching for it again. The store is free-form: what isn't a saved result
-- is dropped when it's read.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Hidden = {}
Palette.Hidden = Hidden

-- The fields of a result kept (ns.EntryRows:Draw's), by the types saved.
local DRAWN = {
    subtitle = { string = true },
    icon = { number = true, string = true },
    atlas = { string = true },
    portrait = { number = true },
    round = { boolean = true },
    mark = { string = true },
    markTexture = { string = true },
}

-- The list read last, and the keys on it.
local list, byKey

local function Load()
    local store = Palette:GetAccountStore()
    if type(store.hidden) ~= "table" then
        store.hidden = {}
    end
    if store.hidden == list then
        return list
    end
    list, byKey = store.hidden, {}
    for index = #list, 1, -1 do
        local saved = list[index]
        local valid = type(saved) == "table" and type(saved.key) == "string" and type(saved.title) == "string"
        if not valid or byKey[saved.key] then
            table.remove(list, index)
        else
            byKey[saved.key] = true
        end
    end
    return list
end

-- A result shown again: the palette and the list in Options follow.
local function Restored()
    Palette.Window:Refresh()
    Palette.Editor:Refresh()
end

function Hidden:Has(key)
    Load()
    return byKey[key] == true
end

function Hidden:Count()
    return #Load()
end

-- The saved results, the last hidden first.
function Hidden:List()
    local saved = Load()
    local found = {}
    for index = #saved, 1, -1 do
        table.insert(found, saved[index])
    end
    return found
end

-- Hides `entry` of the palette's list ({ key, plugin, result }), from its
-- Hide action: the palette redraws once that action ran (keepOpen), the list
-- in Options here.
function Hidden:Add(entry)
    local saved = Load()
    if byKey[entry.key] then
        return
    end
    local result = entry.result
    local record = { key = entry.key, title = tostring(result.title) }
    for field, types in pairs(DRAWN) do
        if types[type(result[field])] then
            record[field] = result[field]
        end
    end
    table.insert(saved, record)
    byKey[entry.key] = true
    Palette.Editor:Refresh()
end

function Hidden:Remove(key)
    local saved = Load()
    if not byKey[key] then
        return
    end
    for index = #saved, 1, -1 do
        if saved[index].key == key then
            table.remove(saved, index)
        end
    end
    byKey[key] = nil
    Restored()
end

function Hidden:Clear()
    if #Load() == 0 then
        return
    end
    wipe(list)
    wipe(byKey)
    Restored()
end

-- The title of the plugin a saved result came from, or nil when no plugin
-- has its ID anymore.
function Hidden:GetPluginTitle(saved)
    local id = saved.key:match("^([^:]+):")
    for _, plugin in ns:EnumeratePalettePlugins() do
        if plugin.id == id then
            return ns.L[plugin.key]
        end
    end
end
