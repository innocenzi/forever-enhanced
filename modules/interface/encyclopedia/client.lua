-- The client's source: what the client tells of an item without its cache,
-- its icon and subtype, and its name and quality once cached (in the client's
-- language, which a German client has and our database hasn't).
--
-- The client names only the items in its cache (C_Item.GetItemNameByID,
-- measured in game: most items it knows from its own tables come back
-- unnamed), so every item is listed and named by our database
-- (database.lua), and named here when the client can. The details pane asks
-- for the data of the item it shows; once it loads, the item's merged record
-- is forgotten and merged again with its name (itemblock.lua).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Client = {
    id = "client",
    priority = 10,
    kinds = { item = true },
}
Encyclopedia.Client = Client

function Client:Get(kind, itemID)
    local _, _, subType, _, icon, classID = C_Item.GetItemInfoInstant(itemID)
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
        -- A quest item drops whenever its quest needs it: no chance to show.
        questItem = classID == Enum.ItemClass.Questitem or nil,
    }
end

Encyclopedia:RegisterSource(Client)
