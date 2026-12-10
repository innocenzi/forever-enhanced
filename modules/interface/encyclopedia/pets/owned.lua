-- The hunter's pets: the beasts they own, active or in the stable, saved per character
-- (the encyclopedia's character store, `ownedPets`: { [npcID] = "active" | "stabled" }), on
-- hunters only. Drawn as a check in the corner of the beast's portrait, wherever it is
-- drawn (Describe:DrawFramedIcon), and listed in the Pets tab's Your pets section.
--
-- Read from the stable's lists (C_StableInfo.GetActivePetList, GetStabledPetList: each
-- pet's creatureID, the wild beast tamed). The active pets (those Call Pet summons) are
-- read again at login, as the pet comes or goes (UNIT_PET) and as the stable changes
-- (PET_STABLE_UPDATE), and replace those saved. The stabled ones are read only at the stable
-- master (PET_STABLE_SHOW, PET_STABLE_UPDATE there), and kept from one visit to the next.
-- A beast newly owned leaves the wishlist (Wishlist:Tamed).
--
-- Measured (build 71346): a pet tamed with Tame Beast is in the active list at once, away
-- from the stable (UNIT_PET and PET_STABLE_UPDATE fire as the channel ends), creatureID the
-- wild beast's (an Elder Nightsaber, 2033), its name its family's until renamed; it stays
-- listed across reloads. A Taming Rod's pet is in neither list. Unmeasured: whether a dead
-- pet stays listed (it is still the hunter's, until abandoned), the stabled list away from
-- the stable.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local OwnedPets = {}
Encyclopedia.OwnedPets = OwnedPets

local changeCallbacks = {}

local WHERE = { active = true, stabled = true }

local function Saved()
    local store = Encyclopedia:GetCharacterStore()
    local saved = type(store.ownedPets) == "table" and store.ownedPets or {}
    for npcID, where in pairs(saved) do
        if type(npcID) ~= "number" or not WHERE[where] then
            saved[npcID] = nil
        end
    end
    store.ownedPets = saved
    return saved
end

-- Whether the hunter owns a pet tamed from the beast `npcID`, active or stabled.
function OwnedPets:IsOwned(npcID)
    local store = Encyclopedia:GetCharacterStore()
    return npcID ~= nil and type(store.ownedPets) == "table" and WHERE[store.ownedPets[npcID]] == true
end

-- The beast the pet out was tamed from: its NPC ID, nil if unknown. A pet tamed with Tame
-- Beast has a Pet GUID without it: read from the active list, the pets of its name and
-- level (each pet's name its family's until renamed, so two pets may share one: then
-- only if they were tamed from the same beast). Measured (build 71346): a pet renamed
-- (Lucie, an owl) has its new name in the list, as UnitName gives it.
function OwnedPets:GetPetNPCID()
    local name, level = UnitName("pet"), UnitLevel("pet")
    if not name or ns:IsAnySecret(name, level) then
        return nil
    end
    local npcID
    for _, pet in ipairs(C_StableInfo.GetActivePetList() or {}) do
        if pet.name == name and pet.level == level then
            if npcID and npcID ~= pet.creatureID then
                return nil
            end
            npcID = pet.creatureID
        end
    end
    return npcID
end

-- callback(added): the pets owned changed; `added`, the beasts newly owned ({ [npcID] = true }).
function OwnedPets:OnChange(callback)
    table.insert(changeCallbacks, callback)
end

-- The beasts of one of the stable's lists: { [npcID] = true }.
local function Listed(pets)
    local listed = {}
    for _, pet in ipairs(pets or {}) do
        if type(pet.creatureID) == "number" and pet.creatureID > 0 then
            listed[pet.creatureID] = true
        end
    end
    return listed
end

-- `atStable`: the stabled list read too.
local function Read(atStable)
    if not Encyclopedia.Wishlist:IsHunter() then
        return
    end
    local saved = Saved()
    local now = {}
    for npcID, where in pairs(saved) do
        if where == "stabled" and not atStable then
            now[npcID] = where
        end
    end
    if atStable then
        for npcID in pairs(Listed(C_StableInfo.GetStabledPetList())) do
            now[npcID] = "stabled"
        end
    end
    for npcID in pairs(Listed(C_StableInfo.GetActivePetList())) do
        now[npcID] = "active"
    end
    local added, changed = {}, false
    for npcID, where in pairs(now) do
        if not saved[npcID] then
            added[npcID] = true
        end
        changed = changed or saved[npcID] ~= where
    end
    for npcID in pairs(saved) do
        changed = changed or not now[npcID]
    end
    if not changed then
        return
    end
    Encyclopedia:GetCharacterStore().ownedPets = now
    for _, callback in ipairs(changeCallbacks) do
        securecallfunction(callback, added)
    end
end

local listener = ns:CreateEventListener({
    PET_STABLE_SHOW = function()
        Read(true)
    end,
    PET_STABLE_UPDATE = function()
        Read(C_StableInfo.IsAtStableMaster())
    end,
    UNIT_PET = function(_, unit)
        if unit == "player" then
            Read(false)
        end
    end,
})

function OwnedPets:Enable()
    listener:Start()
    Read(false)
end

function OwnedPets:Disable()
    listener:Stop()
end

-- A beast tamed leaves the wishlist; the checks and the Pets tab's sections follow.
OwnedPets:OnChange(function(added)
    for npcID in pairs(added) do
        Encyclopedia.Wishlist:Tamed(npcID)
    end
    if Encyclopedia.Details:GetShown() then
        Encyclopedia.Details:Redraw()
    end
    Encyclopedia.Window:Redraw()
end)
