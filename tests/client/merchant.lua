-- The fake client's the merchant (selling, repairs, junk) and the auction house.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- At a merchant, the player has world.money and gear to repair for
-- world.repairCost; sold items are credited after SERVER_CONFIRM_SECONDS.

local world, client = ...
local BAG_SIZE = client.BAG_SIZE
local SERVER_CONFIRM_SECONDS = client.SERVER_CONFIRM_SECONDS
local NoOp = client.NoOp
local ItemQuality = client.ItemQuality
local ItemID = client.ItemID
local StackCount = client.StackCount

-- Merchant ------------------------------------------------------------------------------------
-- The player has world.money copper. Selling an item removes it from the bag at once
-- (world.sold); the server credits its price later and fires PLAYER_MONEY.

local function SellItem(bagID, slot)
    local guid = world.bags[bagID][slot]
    table.insert(world.sold, guid)
    world.bags[bagID][slot] = nil
    local price = (world.sellPrices[ItemID(guid)] or 0) * StackCount(guid)
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world.money = world.money + price
        world:Fire("PLAYER_MONEY")
    end)
end

-- Blizzard's junk: poor quality items of the bags not excluded from Sell All Junk.
local function BlizzardJunkSlots()
    local slots = {}
    if not world.excludedFromJunkSell[0] then
        for slot = 1, BAG_SIZE do
            local guid = world.bags[0][slot]
            if guid and ItemQuality(guid) == Enum.ItemQuality.Poor then
                table.insert(slots, slot)
            end
        end
    end
    return slots
end

C_MerchantFrame = {
    IsSellAllJunkEnabled = function()
        return world.sellAllJunkEnabled
    end,
    GetNumJunkItems = function()
        return #BlizzardJunkSlots()
    end,
    -- Merchant items are their own item IDs and names (no name while unloaded).
    GetItemInfo = function(index)
        local itemID = world.merchantItems[index]
        return itemID and { name = not world.unloadedItems[itemID] and itemID or nil }
    end,
    -- Sells every poor-quality item of the bags not excluded from Sell All Junk.
    SellAllJunkItems = function()
        assert(MerchantFrame.shown, "SellAllJunkItems outside a merchant")
        world.sellAllJunkCalls = world.sellAllJunkCalls + 1
        for _, slot in ipairs(BlizzardJunkSlots()) do
            SellItem(0, slot)
        end
    end,
}

-- The merchant's items: world.merchantItems, a list of item IDs.
function GetMerchantNumItems()
    return #world.merchantItems
end

function GetMerchantItemID(index)
    return world.merchantItems[index]
end

function GetMoney()
    return world.money
end

-- Plain copper amounts are enough to compare messages.
function GetMoneyString(money)
    return tostring(money) .. "c"
end

-- A whole number with the client's thousands separator, as a string ("1,200").
function BreakUpLargeNumbers(number)
    local text = tostring(math.floor(number))
    local separated = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (separated:gsub("^,", ""))
end

function CanMerchantRepair()
    return MerchantFrame.shown and world.merchantCanRepair
end

function GetRepairAllCost()
    return world.repairCost, world.repairCost > 0
end

function CanGuildBankRepair()
    return world.guildRepair.allowed
end

function GetGuildBankWithdrawMoney()
    return world.guildRepair.withdrawLimit
end

-- world.repairs logs "guild <cost>" or "player <cost>". The player must afford it.
function RepairAllItems(guildBank)
    assert(CanMerchantRepair(), "RepairAllItems without a repair merchant")
    local cost = world.repairCost
    if guildBank then
        table.insert(world.repairs, "guild " .. cost)
    else
        assert(world.money >= cost, "RepairAllItems without enough money")
        world.money = world.money - cost
        table.insert(world.repairs, "player " .. cost)
    end
    world.repairCost = 0
    for _, durability in pairs(world.durability) do
        durability[1] = durability[2]
    end
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world:Fire("UPDATE_INVENTORY_DURABILITY")
    end)
end

-- Equipped items' durability: world.durability[inventory slot] = { current, maximum }.
function GetInventoryItemDurability(slot)
    local durability = world.durability[slot]
    if durability then
        return durability[1], durability[2]
    end
end

-- The merchant's Sell All Junk button: `enabled`, and its icon desaturated while disabled.
MerchantSellAllJunkButton = CreateFrame("Button")
MerchantSellAllJunkButton.Icon = MerchantSellAllJunkButton:CreateTexture()
MerchantSellAllJunkButton:SetEnabled(false)

-- The merchant's items tab (selectedTab 1; 2 is buyback) shows world.merchantItems
-- MERCHANT_ITEMS_PER_PAGE per page, from index (page - 1) * 10 + 1, in
-- MerchantItem1..10 (the slot's `itemID`, nil when empty). The page arrows show
-- past one page and are enabled toward other pages. The filter dropdown is
-- hidden, as on Forever (the MerchantFilterDisabled game rule).
MERCHANT_ITEMS_PER_PAGE = 10
MerchantFrame.page = 1
MerchantFrame.selectedTab = 1
MerchantFrame.FilterDropdown = CreateFrame("DropdownButton", nil, MerchantFrame)
MerchantFrame.FilterDropdown:Hide()
for slot = 1, MERCHANT_ITEMS_PER_PAGE do
    CreateFrame("Frame", "MerchantItem" .. slot, MerchantFrame)
end
MerchantPrevPageButton = CreateFrame("Button", nil, MerchantFrame)
MerchantNextPageButton = CreateFrame("Button", nil, MerchantFrame)
-- Shown on the items tab of a merchant who can repair, like MerchantFrame_UpdateRepairButtons.
MerchantRepairAllButton = CreateFrame("Button", nil, MerchantFrame)
MerchantFrame_CloseStackSplitFrame = NoOp

local function UpdateMerchantInfo()
    local numItems = GetMerchantNumItems()
    for slot = 1, MERCHANT_ITEMS_PER_PAGE do
        local index = (MerchantFrame.page - 1) * MERCHANT_ITEMS_PER_PAGE + slot
        _G["MerchantItem" .. slot].itemID = world.merchantItems[index]
    end
    local paged = numItems > MERCHANT_ITEMS_PER_PAGE
    MerchantPrevPageButton:SetShown(paged)
    MerchantPrevPageButton:SetEnabled(paged and MerchantFrame.page > 1)
    MerchantNextPageButton:SetShown(paged)
    MerchantNextPageButton:SetEnabled(paged and MerchantFrame.page < math.ceil(numItems / MERCHANT_ITEMS_PER_PAGE))
end

-- Runs when the merchant opens, on page turns, tab clicks and bag changes.
-- Enables Sell All Junk with poor items only.
function MerchantFrame_Update()
    if MerchantFrame.selectedTab == 1 then
        UpdateMerchantInfo()
    end
    MerchantRepairAllButton:SetShown(MerchantFrame.selectedTab == 1 and CanMerchantRepair())
    local hasJunkItems = C_MerchantFrame.GetNumJunkItems() > 0
    MerchantSellAllJunkButton.Icon:SetDesaturated(not hasJunkItems)
    MerchantSellAllJunkButton:SetEnabled(hasJunkItems)
end

function world:OpenMerchant()
    MerchantFrame.shown = true
    MerchantFrame.page = 1
    MerchantFrame.selectedTab = 1
    MerchantSellAllJunkButton:SetShown(C_MerchantFrame.IsSellAllJunkEnabled())
    MerchantFrame_Update()
    self:Fire("MERCHANT_SHOW")
end

-- Whether the merchant's Sell All Junk button can be clicked.
function world:IsSellAllJunkEnabled()
    return MerchantSellAllJunkButton.enabled and not MerchantSellAllJunkButton.Icon.desaturated
end

function world:CloseMerchant()
    MerchantFrame.shown = false
    self:Fire("MERCHANT_CLOSED")
end

-- Whether an addon frame laid over `frame` (a child of it) is shown.
local function HasShownOverlay(frame)
    for _, child in ipairs(world.frames) do
        if child.parent == frame and child:IsShown() then
            return true
        end
    end
    return false
end

-- The items of the merchant's page, e.g. "~M1 M2 ~M3": ~ marks a dimmed item.
function world:MerchantSlots()
    local slots = {}
    for slot = 1, MERCHANT_ITEMS_PER_PAGE do
        local item = _G["MerchantItem" .. slot]
        if item.itemID then
            table.insert(slots, (HasShownOverlay(item) and "~" or "") .. item.itemID)
        end
    end
    return table.concat(slots, " ")
end

-- Whether an addon glow shows on the merchant's Repair All button.
function world:IsRepairAllGlowing()
    for _, child in ipairs(world.frames) do
        if child.parent == MerchantRepairAllButton and child:IsVisible() then
            return true
        end
    end
    return false
end

-- The page arrows lit by an addon: "", "prev", "next" or "prev next".
function world:MerchantArrowGlows()
    local lit = {}
    if HasShownOverlay(MerchantPrevPageButton) then
        table.insert(lit, "prev")
    end
    if HasShownOverlay(MerchantNextPageButton) then
        table.insert(lit, "next")
    end
    return table.concat(lit, " ")
end

-- The player clicks a page arrow (delta -1 or 1), like MerchantNextPageButton_OnClick.
function world:TurnMerchantPage(delta)
    MerchantFrame.page = MerchantFrame.page + delta
    MerchantFrame_Update()
end

-- The player clicks the merchant's items tab (1) or buyback tab (2).
function world:SelectMerchantTab(tab)
    MerchantFrame.selectedTab = tab
    MerchantFrame_Update()
end

function world:MerchantSearchBox()
    for _, frame in ipairs(self.frames) do
        if frame.template == "SearchBoxTemplate" and frame.parent == MerchantFrame then
            return frame
        end
    end
end

-- The player types in the merchant's search box.
function world:SearchMerchant(text)
    local box = assert(self:MerchantSearchBox(), "no merchant search box")
    box.text = text
    box:RunScript("OnTextChanged", true)
end

-- The auction house UI is load-on-demand: AuctionHouseFrame exists once opened.
-- The game shows the frame before addons see AUCTION_HOUSE_SHOW.
function world:OpenAuctionHouse()
    AuctionHouseFrame = AuctionHouseFrame or CreateFrame("Frame")
    AuctionHouseFrame.shown = true
    self:Fire("AUCTION_HOUSE_SHOW")
end

function world:CloseAuctionHouse()
    AuctionHouseFrame.shown = false
    self:Fire("AUCTION_HOUSE_CLOSED")
end

-- Auctions: world.auctions = { { itemID, count, buyout }, ... }, what the
-- server lists. ReplicateItems sends them all a moment later (the list
-- REPLICATE_ITEM_LIST_UPDATE announces, read 0-based); browse and search
-- results arrive through world:ReceiveBrowseResults and its siblings.
local REPLICATE_SECONDS = 2

C_AuctionHouse = {
    ReplicateItems = function()
        world.replicateRequests = world.replicateRequests + 1
        C_Timer.NewTimer(REPLICATE_SECONDS, function()
            world:ReceiveReplicateList(world.auctions)
        end)
    end,
    GetNumReplicateItems = function()
        return #world.replicateList
    end,
    -- name, texture, count, qualityID, usable, level, levelType, minBid,
    -- minIncrement, buyoutPrice, bidAmount, highBidder, bidderFullName, owner,
    -- ownerFullName, saleStatus, itemID, hasAllInfo
    GetReplicateItemInfo = function(index)
        world.replicateReads = world.replicateReads + 1
        local auction = assert(world.replicateList[index + 1], "replicate index out of range")
        local itemID, count, buyout = auction[1], auction[2], auction[3]
        return nil, nil, count, 1, true, 1, "", buyout, 0, buyout, 0, nil, nil, nil, nil, 0, itemID, false
    end,
    GetBrowseResults = function()
        return world.browseResults
    end,
    GetNumCommoditySearchResults = function(itemID)
        return #(world.commodityResults[itemID] or {})
    end,
    GetCommoditySearchResultInfo = function(itemID, index)
        return world.commodityResults[itemID][index]
    end,
    GetNumItemSearchResults = function(itemKey)
        return #(world.itemResults[itemKey.itemID] or {})
    end,
    GetItemSearchResultInfo = function(itemKey, index)
        return world.itemResults[itemKey.itemID][index]
    end,
}

-- The full scan's list arrives: { { itemID, count, buyout }, ... }.
function world:ReceiveReplicateList(auctions)
    self.replicateList = auctions
    self:Fire("REPLICATE_ITEM_LIST_UPDATE")
end

-- Browse results arrive: { { itemKey = { itemID = 1 }, minPrice = 100 }, ... }.
function world:ReceiveBrowseResults(results)
    self.browseResults = results
    self:Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
end

-- A commodity's search results arrive: { { unitPrice = 100, quantity = 5 }, ... }.
function world:ReceiveCommodityResults(itemID, results)
    self.commodityResults[itemID] = results
    self:Fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemID)
end

-- An item's search results arrive: { { buyoutAmount = 100, quantity = 1 }, ... }.
function world:ReceiveItemResults(itemKey, results)
    self.itemResults[itemKey.itemID] = results
    self:Fire("ITEM_SEARCH_RESULTS_UPDATED", itemKey)
end

-- Clicks the merchant's Sell All Junk button: Blizzard shows its confirmation, then notifies.
function world:ClickSellAllJunk()
    EventRegistry:TriggerEvent("MerchantFrame.SellAllJunkButtonClicked")
end

client.SellItem = SellItem
