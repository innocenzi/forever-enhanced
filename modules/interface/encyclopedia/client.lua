-- The client's sources: what the client tells of items and spells, in its
-- language (which a German client has and our database hasn't).
--
-- Items: their icon and subtype without the client's cache, their name and
-- quality once cached. The client names only the items in its cache
-- (C_Item.GetItemNameByID, measured in game: most items it knows from its own
-- tables come back unnamed), so every item is listed and named by our
-- database (database.lua), and named here when the client can. The details
-- pane asks for the data of the item it shows; once it loads, the item's
-- merged record is forgotten and merged again with its name (loader.lua).
--
-- Spells: our database lists them (its SPELLS, without names) and how they
-- relate; the client names every one of them, with its icon (a recipe's:
-- what it makes) and rank ("Rank 3"), from its own tables, and so tells its
-- ranks: the spells of its skill line with its name
-- (Database:GetSpellRanks). What a spell does (its tooltip) loads like an
-- item's data (loader.lua).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Client = {
    id = "client",
    priority = 10,
    kinds = { item = true },
}
Encyclopedia.Client = Client

function Client:Get(kind, itemID)
    local _, _, subType, equipLoc, icon, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
    if not icon then
        return nil
    end
    local name = C_Item.GetItemNameByID(itemID)
    return {
        name = name,
        icon = icon,
        quality = name and C_Item.GetItemQualityByID(itemID) or nil,
        -- What it is, in the client's language ("Cloth", "One-Handed Swords").
        itemSubType = subType,
        -- Where it is worn, in the client's language ("Feet", "One-Hand"); nil for
        -- what isn't.
        itemSlot = equipLoc and equipLoc ~= "" and _G[equipLoc] or nil,
        -- Armor of no kind (a ring, a trinket): its slot says it all.
        plainArmor = classID == Enum.ItemClass.Armor and subclassID == 0 or nil,
        -- A quest item drops whenever its quest needs it: no chance to show.
        questItem = classID == Enum.ItemClass.Questitem or nil,
    }
end

Encyclopedia:RegisterSource(Client)

local ClientSpells = {
    id = "clientSpells",
    priority = 10,
    kinds = { spell = true },
}

-- Only the spells our database lists are searched: our data loads first.
function ClientSpells:IsAvailable()
    return Encyclopedia.Database:HasSpells()
end

-- Grouped by their skill line too: a warrior's Charge isn't a pet's.
function ClientSpells:ForEachName(_, callback)
    Encyclopedia.Database:ForEachSpell(function(spellID, skillLine)
        callback(spellID, C_Spell.GetSpellName(spellID), nil, skillLine)
    end, callback)
end

function ClientSpells:Get(_, spellID)
    local name = C_Spell.GetSpellName(spellID)
    if not name then
        return nil
    end
    local rank = C_Spell.GetSpellSubtext(spellID)
    -- Its ranks, itself included, when it has several.
    local ranks
    local rankIDs = Encyclopedia.Database:GetSpellRanks(spellID)
    if #rankIDs > 1 then
        ranks = {}
        for index, id in ipairs(rankIDs) do
            ranks[index] = { kind = "spell", id = id }
        end
    end
    -- A recipe's own icon is mostly a placeholder: what it makes, as the
    -- profession window shows it.
    local product = Encyclopedia.Database:GetRecipeProduct(spellID)
    return {
        name = name,
        icon = product and C_Item.GetItemIconByID(product) or C_Spell.GetSpellTexture(spellID),
        -- "Rank 3"; empty for a spell without ranks.
        spellRank = rank ~= "" and rank or nil,
        links = { ranks = ranks },
    }
end

Encyclopedia:RegisterSource(ClientSpells)
