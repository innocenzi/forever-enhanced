-- The Pets tab's state, saved per character (the encyclopedia's character store, `pets`):
-- its scope and filters, as the player left them.
--
--   scope    "zone" (the current zone, following the player), "everywhere", or "map" (a
--            zone picked, `id` its map, kept until the player picks the current zone again)
--   picked   the beast shown last (its NPC ID), shown again as the tab first shows
--   folded   { [familyID] = true }: the families collapsed, the Wishlist section (0) and
--            the Your pets one (-1)
--   filters  { [key] = true }: FILTERS' keys, all off by default:
--              wishlist only beasts on the hunter's wishlist (wishlist.lua)
--              level    only beasts the character can tame at its level
--              teaches  only beasts teaching an ability
--              rare     only rare beasts
--   hidden   { [familyID] = true }: the families left out
--   sort     how each section's beasts are ordered (SORTS): "level" (the default), "name",
--            "speed" (fastest first, unknown last) or "proximity" (nearest first: tab.lua);
--            the filters' reset leaves it
-- Read values a newer or older version left are put back to their defaults. The search
-- box's text isn't saved: it lasts the session (tab.lua).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local PetsTab = Encyclopedia.PetsTab

local State = {}
PetsTab.State = State

-- The filters, as the dropdown lists them.
State.FILTERS = { "wishlist", "level", "teaches", "rare" }

-- The orders, as the Sort By submenu lists them.
State.SORTS = { "level", "name", "speed", "proximity" }

local SCOPES = { zone = false, everywhere = false, map = true } -- true: with an id

-- { [number] = true } of what `saved` holds of it.
local function IDs(saved)
    local ids = {}
    if type(saved) == "table" then
        for id, value in pairs(saved) do
            if type(id) == "number" and value == true then
                ids[id] = true
            end
        end
    end
    return ids
end

-- The saved state read back, kept while it is the one saved.
local checked

-- The saved state, read back into a known shape: change it in place.
function State:Get()
    local store = Encyclopedia:GetCharacterStore()
    local saved = store.pets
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
    local filters = {}
    for _, key in ipairs(self.FILTERS) do
        filters[key] = type(saved.filters) == "table" and saved.filters[key] == true
    end
    local state = {
        scope = scope,
        id = SCOPES[scope] and saved.id or nil,
        picked = type(saved.picked) == "number" and saved.picked or nil,
        folded = IDs(saved.folded),
        filters = filters,
        hidden = IDs(saved.hidden),
        sort = tContains(self.SORTS, saved.sort) and saved.sort or "level",
    }
    store.pets = state
    checked = state
    return state
end

function State:SetScope(scope, id)
    local state = self:Get()
    state.scope = scope
    state.id = SCOPES[scope] and id or nil
end

-- The filter dropdown's reset: its filters and families (the scope stays).
function State:ResetFilters()
    local state = self:Get()
    for _, key in ipairs(self.FILTERS) do
        state.filters[key] = false
    end
    state.hidden = {}
end

-- Whether the filters are their defaults (the reset button hides).
function State:IsDefault()
    local state = self:Get()
    for _, key in ipairs(self.FILTERS) do
        if state.filters[key] then
            return false
        end
    end
    return next(state.hidden) == nil
end
