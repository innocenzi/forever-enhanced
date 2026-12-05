-- The Quests tab's state, saved per character (the encyclopedia's character
-- store, `quests`): its scope and filters, as the player left them.
--
--   scope  "zone" (the current zone, following the player), "everywhere",
--          "map" (a zone picked, `id` its map, kept until the player picks
--          the current zone again) or "category" (`id` its SORTS ID)
--   show   { [status] = true }: the statuses listed (Available alone by default)
--   kinds  { [kind] = true }: the kinds of quests listed (dungeon, raid and
--          elite ones by default; PvP, low-level, repeatable, holiday,
--          world event, reputation and special ones left out)
--   sort   "status" (sections by status) or "level" (one list by level)
--   everyStep  true: every step of quest chains listed; false (the
--          default): a chain listed as its first step listed (query.lua)
-- Read values a newer or older version left are put back to their defaults.
-- The search box's text isn't saved: it lasts the session (tab.lua).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local QuestsTab = Encyclopedia.QuestsTab

local State = {}
QuestsTab.State = State

-- The statuses, in the order of their sections (available.lua's).
State.STATUSES = { "available", "inLog", "notYet", "completed", "never" }
-- The kinds of quests the filter keeps or leaves out, as it lists them.
State.KINDS = { "dungeon", "raid", "elite", "pvp", "grey", "repeatable", "holiday", "event", "reputation", "special" }
State.SORTS = { "status", "level" }

local DEFAULT_SHOW = { available = true }
local DEFAULT_KINDS = { dungeon = true, raid = true, elite = true }
local SCOPES = { zone = false, everywhere = false, map = true, category = true } -- true: with an id

local function Flags(saved, keys, defaults)
    local flags = {}
    for _, key in ipairs(keys) do
        local value
        if type(saved) == "table" then
            value = saved[key]
        end
        if type(value) == "boolean" then
            flags[key] = value
        else
            flags[key] = defaults[key] == true
        end
    end
    return flags
end

local function IsSort(sort)
    for _, known in ipairs(State.SORTS) do
        if known == sort then
            return true
        end
    end
    return false
end

-- The saved state read back, kept while it is the one saved.
local checked

-- The saved state, read back into a known shape: change it in place.
function State:Get()
    local store = Encyclopedia:GetCharacterStore()
    local saved = store.quests
    if saved ~= nil and saved == checked then
        return saved
    end
    if type(saved) ~= "table" then
        saved = {}
    end
    local scope = saved.scope
    local withID = SCOPES[scope]
    if withID == nil or (withID and type(saved.id) ~= "number") then
        scope = "zone"
    end
    local state = {
        scope = scope,
        id = SCOPES[scope] and saved.id or nil,
        show = Flags(saved.show, self.STATUSES, DEFAULT_SHOW),
        kinds = Flags(saved.kinds, self.KINDS, DEFAULT_KINDS),
        sort = IsSort(saved.sort) and saved.sort or "status",
        everyStep = saved.everyStep == true,
    }
    store.quests = state
    checked = state
    return state
end

function State:SetScope(scope, id)
    local state = self:Get()
    state.scope = scope
    state.id = SCOPES[scope] and id or nil
end

-- The filter dropdown's reset: what's shown, its kinds, chains and order (the scope stays).
function State:ResetFilters()
    local state = self:Get()
    state.show = Flags(nil, self.STATUSES, DEFAULT_SHOW)
    state.kinds = Flags(nil, self.KINDS, DEFAULT_KINDS)
    state.sort = "status"
    state.everyStep = false
end

-- Whether the filters are their defaults (the reset button hides).
function State:IsDefault()
    local state = self:Get()
    for _, status in ipairs(self.STATUSES) do
        if state.show[status] ~= (DEFAULT_SHOW[status] == true) then
            return false
        end
    end
    for _, kind in ipairs(self.KINDS) do
        if state.kinds[kind] ~= (DEFAULT_KINDS[kind] == true) then
            return false
        end
    end
    return state.sort == "status" and not state.everyStep
end
