-- Recently run results, per character: { recent = { "<plugin>:<id>", ... } },
-- the most recent first, at most MAX_RECENT. A key without a plugin (saved
-- before plugins) is a command's.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Store = {}
Palette.Store = Store

local MAX_RECENT = 20
local LEGACY_PLUGIN = "commands"

local function GetRecent()
    local store = Palette:GetCharacterStore()
    store.recent = store.recent or {}
    return store.recent
end

-- The plugin's ID and the result's in a saved key.
local function Split(key)
    local plugin, id = key:match("^([^:]+):(.+)$")
    if plugin then
        return plugin, id
    end
    return LEGACY_PLUGIN, key
end

-- How recently each result of the plugin ran: { [id] = rank }, higher for
-- more recent.
function Store:GetLastRun(pluginID)
    local lastRun = {}
    local recent = GetRecent()
    for index, key in ipairs(recent) do
        local plugin, id = Split(key)
        if plugin == pluginID then
            lastRun[id] = #recent - index + 1
        end
    end
    return lastRun
end

function Store:Remember(pluginID, id)
    local key = pluginID .. ":" .. id
    local recent = GetRecent()
    for index = #recent, 1, -1 do
        local plugin, saved = Split(recent[index])
        if plugin == pluginID and saved == id then
            table.remove(recent, index)
        end
    end
    table.insert(recent, 1, key)
    for index = #recent, MAX_RECENT + 1, -1 do
        recent[index] = nil
    end
end
