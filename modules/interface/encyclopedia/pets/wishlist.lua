-- The hunter's wishlist: the tameable beasts they want, saved per character (the
-- encyclopedia's character store, `wishlist`), on hunters only. A beast is added or removed
-- under its page (actions/wishlist.lua); the Pets tab stars it on its rows and filters on
-- it (pets/tab.lua); the alerts watch for it (pets/alerts.lua).
--
-- Each beast keeps what the alerts need, so they never load our database (7 MB, loaded on
-- demand: database.lua) at login: { [npcID] = { name, points } }, its name in the client's
-- language and its spawns as world points (Places:GetWorldPoints: four numbers a spawn,
-- none for a beast in a dungeon). Both are taken as the beast is added, and taken again
-- as the Pets tab's catalog is built (pets/catalog.lua, which reads every beast's record),
-- so data generated anew reaches beasts added before.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Wishlist = {}
Encyclopedia.Wishlist = Wishlist

local changeCallbacks = {}

-- Hunters only: no other class tames a beast.
function Wishlist:IsHunter()
    local _, class = UnitClass("player")
    return class == "HUNTER"
end

-- The saved beasts, read back into a known shape: { [npcID] = { name, points } }.
function Wishlist:GetAll()
    local store = Encyclopedia:GetCharacterStore()
    local saved = type(store.wishlist) == "table" and store.wishlist or {}
    for npcID, entry in pairs(saved) do
        if type(npcID) ~= "number" or type(entry) ~= "table" or type(entry.name) ~= "string" then
            saved[npcID] = nil
        elseif type(entry.points) ~= "table" then
            entry.points = {}
        end
    end
    store.wishlist = saved
    return saved
end

function Wishlist:IsWished(npcID)
    local store = Encyclopedia:GetCharacterStore()
    return type(store.wishlist) == "table" and npcID ~= nil and store.wishlist[npcID] ~= nil
end

-- Whether the beast (its record) can be wished for: a tameable beast, on a hunter.
function Wishlist:CanWish(record)
    return record ~= nil and record.kind == "npc" and record.tameable == true and self:IsHunter()
end

local function Changed(npcID)
    for _, callback in ipairs(changeCallbacks) do
        securecallfunction(callback, npcID)
    end
end

-- Takes the beast's name and spawns again from its record (the database's or a merged
-- one: Sources:Get), if wished for.
function Wishlist:Update(npcID, record)
    local entry = self:IsWished(npcID) and self:GetAll()[npcID]
    if entry then
        entry.name = record.name or entry.name
        entry.points = Encyclopedia.Places:GetWorldPoints(record)
    end
end

-- Adds the beast (its record) or removes it.
function Wishlist:Toggle(record)
    local wishlist = self:GetAll()
    if wishlist[record.id] then
        wishlist[record.id] = nil
    elseif self:CanWish(record) then
        wishlist[record.id] = { name = record.name or ("#" .. record.id), points = {} }
        self:Update(record.id, record)
    else
        return
    end
    Changed(record.id)
end

-- callback(npcID): a beast was added or removed.
function Wishlist:OnChange(callback)
    table.insert(changeCallbacks, callback)
end
