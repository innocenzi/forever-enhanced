-- The hunter's pets: the beasts they own, active or in the stable, saved per character
-- (the encyclopedia's character store, `ownedPets`: { [npcID] = true }), on hunters only.
-- Drawn as a check in the corner of the beast's portrait, wherever it is drawn
-- (Describe:DrawFramedIcon): the Pets tab's rows, its page.
--
-- Read from the stable's lists (C_StableInfo.GetActivePetList, GetStabledPetList: each
-- pet's creatureID, the wild beast tamed, from Blizzard's API documentation on the forever
-- branch). At the stable master (PET_STABLE_SHOW, PET_STABLE_UPDATE) they hold every pet:
-- what they list then replaces what was saved, so a pet abandoned or released leaves.
-- Elsewhere (at login, UNIT_PET) what they list is only added.
--
-- Measured (build 71346): with a Taming Rod's pet out, away from the stable, both lists
-- were empty, so the hunter quests' temporary pets aren't counted. Unmeasured: what the
-- lists hold for a pet tamed with Tame Beast, at the stable and away from it.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local OwnedPets = {}
Encyclopedia.OwnedPets = OwnedPets

local changeCallbacks = {}

local function Saved()
    local store = Encyclopedia:GetCharacterStore()
    local saved = type(store.ownedPets) == "table" and store.ownedPets or {}
    for npcID, value in pairs(saved) do
        if type(npcID) ~= "number" or value ~= true then
            saved[npcID] = nil
        end
    end
    store.ownedPets = saved
    return saved
end

-- Whether the hunter owns a pet tamed from the beast `npcID`.
function OwnedPets:IsOwned(npcID)
    local store = Encyclopedia:GetCharacterStore()
    return npcID ~= nil and type(store.ownedPets) == "table" and store.ownedPets[npcID] == true
end

-- callback(): the pets owned changed.
function OwnedPets:OnChange(callback)
    table.insert(changeCallbacks, callback)
end

-- The pets the stable's lists hold: { [npcID] = true }.
local function Listed()
    local listed = {}
    for _, pets in ipairs({ C_StableInfo.GetActivePetList(), C_StableInfo.GetStabledPetList() }) do
        for _, pet in ipairs(pets or {}) do
            if type(pet.creatureID) == "number" and pet.creatureID > 0 then
                listed[pet.creatureID] = true
            end
        end
    end
    return listed
end

-- `atStable`: the lists hold every pet, and replace what was saved.
local function Read(atStable)
    if not Encyclopedia.Wishlist:IsHunter() then
        return
    end
    local saved, listed = Saved(), Listed()
    local changed = false
    for npcID in pairs(listed) do
        if not saved[npcID] then
            saved[npcID], changed = true, true
        end
    end
    if atStable then
        for npcID in pairs(saved) do
            if not listed[npcID] then
                saved[npcID], changed = nil, true
            end
        end
    end
    if changed then
        for _, callback in ipairs(changeCallbacks) do
            securecallfunction(callback)
        end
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

-- The checks follow: the page shown and the tab's rows drawn again.
OwnedPets:OnChange(function()
    if Encyclopedia.Details:GetShown() then
        Encyclopedia.Details:Redraw()
    end
    Encyclopedia.Window:Redraw()
end)
