-- The fake client's items: locations, C_Item, item data loading, equipment.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local BAG_SIZE = client.BAG_SIZE
local SERVER_CONFIRM_SECONDS = client.SERVER_CONFIRM_SECONDS

-- Items -----------------------------------------------------------------------------

NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5

local ItemLocationMixin = {}
ItemLocationMixin.__index = ItemLocationMixin

-- Like Blizzard's: IsValid asks DoesItemExist, which rejects a location that
-- is neither a bag slot nor an equipment slot (a buyback item's, seen in game).
function ItemLocationMixin:IsValid()
    return C_Item.DoesItemExist(self)
end

function ItemLocationMixin:HasAnyLocation()
    return self:IsBagAndSlot() or self:IsEquipmentSlot()
end

function ItemLocationMixin:IsBagAndSlot()
    return self.bagID ~= nil and self.slot ~= nil
end

function ItemLocationMixin:IsEquipmentSlot()
    return self.equipmentSlotIndex ~= nil
end

function ItemLocationMixin:GetBagAndSlot()
    return self.bagID, self.slot
end

ItemLocation = {}

function ItemLocation:CreateFromBagAndSlot(bagID, slot)
    return setmetatable({ bagID = bagID, slot = slot }, ItemLocationMixin)
end

-- Equipped items: world.equipped (see below).
function ItemLocation:CreateFromEquipmentSlot(equipmentSlotIndex)
    return setmetatable({ equipmentSlotIndex = equipmentSlotIndex }, ItemLocationMixin)
end

-- Bank bag slots: slot N of Characterbanktab holds the bag of bank tab N.
local function ItemAt(location)
    if location.equipmentSlotIndex then
        return world.equipped[location.equipmentSlotIndex]
    elseif location.bagID == Enum.BagIndex.Characterbanktab then
        return world.bankBags[location.slot]
    end
    local bag = world.bags[location.bagID]
    return bag and bag[location.slot]
end

local function ItemLink(guid)
    return "|cffffffff|Hitem:" .. guid .. "|h[" .. guid .. "]|h|r"
end

-- world.itemIcons[guid]: an item's icon (default: a made-up "Interface\Icons\<guid>").
world.itemIcons = {}
local function ItemIcon(guid)
    return world.itemIcons[guid] or "Interface\\Icons\\" .. guid
end

local function ItemQuality(guid)
    return world.quality[guid] or 2
end

-- Stacks: world.itemIDs[guid] (default: the GUID), world.counts[guid] (default
-- 1) and world.maxStacks[itemID] (default 1: not stackable).
local function ItemID(guid)
    return world.itemIDs[guid] or guid
end

local function StackCount(guid)
    return world.counts[guid] or 1
end

local function MaxStack(guid)
    return world.maxStacks[ItemID(guid)] or 1
end

C_Item = {
    DoesItemExist = function(location)
        assert(location:HasAnyLocation(), "Usage: local itemExists = C_Item.DoesItemExist(emptiableItemLocation)")
        return ItemAt(location) ~= nil
    end,
    GetItemGUID = ItemAt,
    GetItemLink = function(location)
        return ItemLink(ItemAt(location))
    end,
    GetItemIcon = function(location)
        return ItemIcon(ItemAt(location))
    end,
    GetItemQuality = function(location)
        return ItemQuality(ItemAt(location))
    end,
    GetItemMaxStackSize = function(location)
        return MaxStack(ItemAt(location))
    end,
    -- Bag type flags of the item (world.itemFamilies[itemID]), 0 for any bag.
    GetItemFamily = function(itemID)
        return world.itemFamilies[itemID] or 0
    end,
    -- Picks the item up by its ID, to put it in an action slot.
    PickupItem = function(itemID)
        world.cursorAction, world.cursorActionItem = itemID, true
        world:Fire("CURSOR_CHANGED")
    end,
    -- The bags (the reagent bag included); with includeBank, the bank's tabs
    -- too, open or not (the client knows what the bank holds away from it).
    GetItemCount = function(itemID, includeBank)
        local count = 0
        for bagID, bag in pairs(world.bags) do
            local isBag = bagID >= Enum.BagIndex.Backpack and bagID <= Enum.BagIndex.ReagentBag
            local isBank = bagID >= Enum.BagIndex.CharacterBankTab_1 and bagID <= Enum.BagIndex.CharacterBankTab_3
            if isBag or (isBank and includeBank) then
                for _, guid in pairs(bag) do
                    if ItemID(guid) == itemID then
                        count = count + StackCount(guid)
                    end
                end
            end
        end
        return count
    end,
    -- world.itemTypes[guid] = { itemType, itemSubType, equipLoc }; items are their own IDs.
    -- Items in world.questItems are of the quest class, those in
    -- world.weaponSubclasses weapons of that subclass, those in world.itemClasses
    -- of that class (Enum.ItemClass). Takes numeric item IDs too.
    GetItemInfoInstant = function(itemIDOrLink)
        local guid = type(itemIDOrLink) == "string" and itemIDOrLink:match("%[(.-)%]") or itemIDOrLink
        local itemType = world.itemTypes[guid] or { "Miscellaneous", "Other", "" }
        local classID = world.itemClasses[guid]
            or (world.questItems[guid] and Enum.ItemClass.Questitem or Enum.ItemClass.Miscellaneous)
        local subclassID = world.weaponSubclasses[guid]
        if subclassID then
            classID = Enum.ItemClass.Weapon
        end
        return guid, itemType[1], itemType[2], itemType[3], ItemIcon(guid), classID, subclassID or 0
    end,
    GetItemID = function(location)
        return ItemID(ItemAt(location))
    end,
    -- The location of the item with this GUID in the bags or bank, nil elsewhere.
    -- A buyback item (world.buyback[guid]) gets an invalid location, which
    -- IsBound rejects (seen in game; GetStackCount presumably too).
    GetItemLocation = function(guid)
        for bagID, bag in pairs(world.bags) do
            for slot = 1, BAG_SIZE do
                if bag[slot] == guid then
                    return ItemLocation:CreateFromBagAndSlot(bagID, slot)
                end
            end
        end
        if world.buyback[guid] then
            return setmetatable({}, ItemLocationMixin)
        end
    end,
    GetStackCount = function(location)
        assert(location:IsValid(), "Usage: local stackCount = C_Item.GetStackCount(itemLocation)")
        return StackCount(ItemAt(location))
    end,
    IsBound = function(location)
        assert(location:IsValid(), "Usage: local isBound = C_Item.IsBound(itemLocation)")
        return world.bound[ItemAt(location)] == true
    end,
    GetItemName = function(location)
        return ItemAt(location)
    end,
    -- Items are named after their ID; nothing for an item whose data hasn't loaded.
    GetItemNameByID = function(itemID)
        if not world.unloadedItems[itemID] then
            return itemID
        end
    end,
    GetItemIconByID = function(itemID)
        return ItemIcon(itemID)
    end,
    -- Only the level needed to equip it (5th return: world.itemMinLevels[itemID],
    -- default 0) and the sell price (11th: world.sellPrices[itemID], default 0)
    -- are modelled. Nothing for an item whose data hasn't loaded yet
    -- (world.unloadedItems, see world:LoadItem).
    GetItemInfo = function(itemID)
        if world.unloadedItems[itemID] then
            return nil
        end
        local minLevel = world.itemMinLevels[itemID] or 0
        return itemID, nil, nil, nil, minLevel, nil, nil, nil, nil, nil, world.sellPrices[itemID] or 0
    end,
    -- An item's stats by link, keyed like the client's (measured):
    -- world.itemStats[guid] = { ITEM_MOD_AGILITY_SHORT = 4, RESISTANCE0_NAME = 33, ... }
    -- (default: none). A copy, as the client gives a new table.
    GetItemStats = function(link)
        local guid = link:match("%[(.-)%]")
        local stats = {}
        for key, value in pairs(world.itemStats[guid] or {}) do
            stats[key] = value
        end
        return stats
    end,
}

ITEM_UNIQUE = "Unique"
PROFESSIONS_FISHING = "Fishing"
ITEM_UNIQUE_EQUIPPABLE = "Unique-Equipped"
ITEM_BIND_ON_PICKUP = "Binds when picked up"
ITEM_BIND_ON_EQUIP = "Binds when equipped"
ITEM_BIND_ON_USE = "Binds when used"
ITEM_BIND_QUEST = "Quest Item"
ITEM_BIND_TO_ACCOUNT = "Binds to Account"
ITEM_BIND_TO_BNETACCOUNT = "Binds to Account"

-- An item's tooltip data: world.itemTooltipLines[itemID] (lines as the client
-- gives them: { type, leftText, rightText, leftColor, rightColor, price }),
-- else its name alone.
world.itemTooltipLines = {}
C_TooltipInfo = C_TooltipInfo or {}
function C_TooltipInfo.GetItemByID(itemID)
    local lines = world.itemTooltipLines[itemID]
        or { { type = Enum.TooltipDataLineType.ItemName, leftText = C_Item.GetItemNameByID(itemID) } }
    return { type = Enum.TooltipDataType.Item, id = itemID, lines = lines }
end

-- Whether the item's data has loaded (world.unloadedItems: not yet).
function C_Item.IsItemDataCachedByID(itemID)
    return not world.unloadedItems[itemID]
end

-- The data of an item in world.unloadedItems arrives.
function world:LoadItem(itemID)
    self.unloadedItems[itemID] = nil
    self:Fire("GET_ITEM_INFO_RECEIVED", itemID, true)
    -- The answer to C_Item.RequestLoadItemDataByID: only for an item asked for.
    if self.pendingItemData[itemID] then
        self.pendingItemData[itemID] = nil
        self:Fire("ITEM_DATA_LOAD_RESULT", itemID, true)
    end
end

-- The server doesn't know the item: a request for its data fails.
function world:FailItemLoad(itemID)
    if self.pendingItemData[itemID] then
        self.pendingItemData[itemID] = nil
        self:Fire("ITEM_DATA_LOAD_RESULT", itemID, false)
    end
end

-- Equipped items: world.equipped[inventory slot] = item GUID.
INVSLOT_FIRST_EQUIPPED = 1
INVSLOT_HEAD = 1
INVSLOT_NECK = 2
INVSLOT_SHOULDER = 3
INVSLOT_BODY = 4
INVSLOT_CHEST = 5
INVSLOT_WAIST = 6
INVSLOT_LEGS = 7
INVSLOT_FEET = 8
INVSLOT_WRIST = 9
INVSLOT_HAND = 10
INVSLOT_FINGER1 = 11
INVSLOT_FINGER2 = 12
INVSLOT_TRINKET1 = 13
INVSLOT_TRINKET2 = 14
INVSLOT_BACK = 15
INVSLOT_MAINHAND = 16
INVSLOT_OFFHAND = 17
INVSLOT_RANGED = 18
INVSLOT_TABARD = 19
INVSLOT_LAST_EQUIPPED = 19
world.equipped = {}

function GetInventoryItemID(unit, slot)
    assert(unit == "player", "unmodelled unit")
    local guid = world.equipped[slot]
    return guid and ItemID(guid)
end

function GetInventoryItemLink(unit, slot)
    assert(unit == "player", "unmodelled unit")
    local guid = world.equipped[slot]
    return guid and ItemLink(guid)
end

function GetInventoryItemTexture(unit, slot)
    assert(unit == "player", "unmodelled unit")
    local guid = world.equipped[slot]
    return guid and ItemIcon(guid)
end

-- Equipping a weapon from the bags (C_Item.EquipItemByName, by link or item
-- ID): the server swaps it in a moment later, then PLAYER_EQUIPMENT_CHANGED
-- fires for each hand that changed. The weapon taken off takes the bag slot
-- of the one put on; a two-handed weapon (world.twoHanded[guid]) going on, or
-- coming off for an off hand, puts the other hand's in the first free
-- backpack slot. world.equips lists the calls ({ guid, slot }).
world.twoHanded = {}
world.equips = {}
-- world.itemLevels[guid] (default 1), world.unusableItems[itemID] (C_PlayerInfo.CanUseItem).
world.itemLevels = {}
world.unusableItems = {}
-- See C_Item.GetItemInfo and C_Item.GetItemStats.
world.itemMinLevels = {}
world.itemStats = {}
-- Whether the player can dual wield (CanDualWield).
world.canDualWield = false

local function FindBagItem(item)
    for bagID = Enum.BagIndex.Backpack, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        for slot = 1, BAG_SIZE do
            local guid = world.bags[bagID] and world.bags[bagID][slot]
            if guid and (ItemLink(guid) == item or ItemID(guid) == item) then
                return bagID, slot
            end
        end
    end
end

local function FreeBackpackSlot()
    for slot = 1, BAG_SIZE do
        if not world.bags[0][slot] then
            return slot
        end
    end
end

function C_Item.EquipItemByName(item, slot)
    local bagID, bagSlot = FindBagItem(item)
    assert(bagID, "no such item in the bags: " .. tostring(item))
    assert(slot == INVSLOT_MAINHAND or slot == INVSLOT_OFFHAND, "only weapons are modelled")
    local guid = world.bags[bagID][bagSlot]
    table.insert(world.equips, { guid = guid, slot = slot })
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        if world.bags[bagID][bagSlot] ~= guid then
            return
        end
        local changed = { [slot] = true }
        world.bags[bagID][bagSlot] = world.equipped[slot]
        world.equipped[slot] = guid
        local otherSlot = slot == INVSLOT_MAINHAND and INVSLOT_OFFHAND or INVSLOT_MAINHAND
        local other = world.equipped[otherSlot]
        if other and (world.twoHanded[guid] or world.twoHanded[other]) then
            world.bags[0][assert(FreeBackpackSlot(), "no free bag slot")] = other
            world.equipped[otherSlot] = nil
            changed[otherSlot] = true
        end
        for _, hand in ipairs({ INVSLOT_MAINHAND, INVSLOT_OFFHAND }) do
            if changed[hand] then
                world:Fire("PLAYER_EQUIPMENT_CHANGED", hand, world.equipped[hand] ~= nil)
            end
        end
        world:Fire("BAG_UPDATE_DELAYED")
    end)
end

function C_Item.GetCurrentItemLevel(location)
    local guid = C_Item.GetItemGUID(location)
    return guid and (world.itemLevels[guid] or 1)
end

-- Like the client, refuses an item of the wrong type (world.unusableItems)
-- and one above the player's level alike (measured).
C_PlayerInfo = {
    CanUseItem = function(itemID)
        return not world.unusableItems[itemID] and (world.itemMinLevels[itemID] or 0) <= world.player.level
    end,
}

function CanDualWield()
    return world.canDualWield
end

-- Puts on (or, with nil, takes off) an item in an equipment slot, as from the
-- character window: PLAYER_EQUIPMENT_CHANGED fires for the slot.
function world:Equip(slot, guid)
    self.equipped[slot] = guid
    self:Fire("PLAYER_EQUIPMENT_CHANGED", slot, guid ~= nil)
end

-- Items are named after their item IDs (world.itemNames[itemID] if set);
-- nothing while their data hasn't loaded (world.unloadedItems).
function C_Item.GetItemNameByID(itemID)
    if world.unloadedItems[itemID] then
        return nil
    end
    return world.itemNames[itemID] or tostring(itemID)
end

-- By ID: world.quality[itemID] (2, uncommon, by default); nil while its
-- data hasn't loaded (world.unloadedItems).
function C_Item.GetItemQualityByID(itemID)
    if world.unloadedItems[itemID] then
        return nil
    end
    return world.quality[itemID] or 2
end

-- The colors of the quality levels: r, g, b, hex.
function C_Item.GetItemQualityColor(quality)
    local colors = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 } }
    local color = colors[quality] or colors[1]
    local hex = ("ff%02x%02x%02x"):format(
        math.floor(color[1] * 255),
        math.floor(color[2] * 255),
        math.floor(color[3] * 255)
    )
    return color[1], color[2], color[3], hex
end

-- The data of an unloaded item arrives with world:LoadItem.
function C_Item.RequestLoadItemDataByID(itemID)
    table.insert(world.itemDataRequests, itemID)
    world.pendingItemData[itemID] = true
end

client.ItemLink = ItemLink
client.ItemIcon = ItemIcon
client.ItemQuality = ItemQuality
client.ItemID = ItemID
client.StackCount = StackCount
client.MaxStack = MaxStack
