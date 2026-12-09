-- Hunter pets' source: what pets/data.lua knows, added to the records of our
-- database's NPCs and spells (sources.lua: fields our database lacks, and links).
--   A tameable beast (an NPC):
--     tameable        true
--     petFamily       its family (CreatureFamily), when known
--     petSpeed        the pet's seconds between attacks, when known
--     petSpeedPassive the speed passive the pet keeps (Faster or Slower Attack), if any
--     links.tamedAbilities   the pet's spells it teaches once tamed, each a rank
--     links.familyAbilities  its family's own abilities, each by the first rank the
--                            family learns
--   A pet's spell:
--     trainingSpell   the hunter's copy of it: known once the hunter can teach it
--     petFamilies     the families learning the ability (any of its ranks), by ID
--     links.tamedFrom the beasts teaching this rank, by level

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local PetData = Encyclopedia.PetData

-- After our database (20): its fields stand, ours are added.
local Source = { id = "pets", priority = 25, kinds = { npc = true, spell = true } }
Encyclopedia.PetSource = Source

function Source:IsAvailable()
    return PetData:IsAvailable()
end

local function Links(kind, ids)
    local links = {}
    for index, id in ipairs(ids) do
        links[index] = { kind = kind, id = id }
    end
    return #links > 0 and links or nil
end

local function Beast(npcID)
    local beast = PetData:GetBeast(npcID)
    if not beast then
        return nil
    end
    local family = beast.family and PetData:GetFamily(beast.family)
    return {
        tameable = true,
        petFamily = beast.family,
        petSpeed = beast.speed,
        petSpeedPassive = beast.passive,
        links = {
            tamedAbilities = Links("spell", beast.teaches),
            familyAbilities = family and Links("spell", family.abilities),
        },
    }
end

-- The families learning a spell's ability: those listing one of its ranks.
local function Families(spellID)
    local families, listed = {}, {}
    for _, rankID in ipairs(Encyclopedia.Database:GetSpellRanks(spellID)) do
        for _, familyID in ipairs(PetData:GetFamiliesOfAbility(rankID) or {}) do
            if not listed[familyID] then
                listed[familyID] = true
                families[#families + 1] = familyID
            end
        end
    end
    table.sort(families)
    return #families > 0 and families or nil
end

local function Spell(spellID)
    local spell = PetData:GetSpell(spellID)
    local families = Families(spellID)
    if not spell and not families then
        return nil
    end
    return {
        trainingSpell = spell and spell.training,
        petFamilies = families,
        links = { tamedFrom = spell and Links("npc", spell.beasts) },
    }
end

function Source:Get(kind, id)
    if kind == "npc" then
        return Beast(id)
    end
    return Spell(id)
end

Encyclopedia:RegisterSource(Source)
