-- Auction house prices: the full scan, recorded browse and search results, and
-- the tooltip lines. The fake bag holds G1 G2 - GJUNK, the bank B1 - B2(20);
-- items are their own IDs. Prices are copper, shown as "120c".

local HOUR = 60 * 60
local DAY = 24 * HOUR

local function Auction(world)
    return world.ns:GetFeature("inventory", "auction")
end

-- "120c", in `color` if any.
local function Money(price, color)
    local text = price .. "c"
    return color and color:WrapTextInColorCode(text) or text
end

local function PriceLine(world, price, age, color)
    if age then
        return world.L["inventory.auction.priceAge"]:format(age, Money(price, color))
    end
    return world.L["inventory.auction.price"]:format(Money(price, color))
end

local function UnitLine(world, price, color)
    return world.L["inventory.auction.unitPrice"]:format(Money(price, color))
end

-- Tooltip lines compared as one text.
local function same(lines, expected, message)
    equal(table.concat(lines, "\n"), table.concat(expected, "\n"), message)
end

local function Tooltip(world, guid)
    return world:ItemTooltip({ guid = guid, id = guid })
end

-- A chat link or the auction house list: no GUID.
local function LinkTooltip(world, itemID)
    return world:ItemTooltip({ id = itemID })
end

-- Opens the auction house and lets the full scan's list arrive and be read.
local function Scan(world)
    world:OpenAuctionHouse()
    world:Elapse(2)
end

-- Full scan ------------------------------------------------------------------------------------

test("opening the auction house scans every auction and keeps the lowest price per unit", function(world)
    world.auctions = { { "G1", 1, 500 }, { "G1", 1, 300 }, { "B2", 5, 600 }, { "B2", 10, 1000 } }
    Scan(world)
    equal(world.replicateRequests, 1, "one full scan")
    same(Tooltip(world, "G1"), { PriceLine(world, 300) }, "lowest buyout")
    same(LinkTooltip(world, "B2"), { PriceLine(world, 100) }, "per unit")
    same(Tooltip(world, "G2"), {}, "nothing for an item never listed")
end)

test("the full scan is read a slice per frame and saved once read", function(world)
    Auction(world).Scan.AUCTIONS_PER_FRAME = 2
    world.auctions = { { "G2", 1, 900 }, { "G2", 1, 800 }, { "G2", 1, 700 }, { "G1", 1, 50 }, { "G1", 1, 40 } }
    world:OpenAuctionHouse()
    world:Elapse(2)
    equal(world.replicateReads, 4, "first slice, and the second in the frame after the list arrived")
    same(Tooltip(world, "G1"), {}, "nothing saved before the end")
    world:NextFrame()
    equal(world.replicateReads, 5, "last slice")
    same(Tooltip(world, "G1"), { PriceLine(world, 40) }, "saved")
    same(Tooltip(world, "G2"), { PriceLine(world, 700) }, "saved")
end)

test("the full scan runs at most every 15 minutes", function(world)
    world.auctions = { { "G1", 1, 300 } }
    Scan(world)
    world:CloseAuctionHouse()
    world:Elapse(10 * 60)
    Scan(world)
    equal(world.replicateRequests, 1, "not again within 15 minutes")
    world:CloseAuctionHouse()
    world:Elapse(5 * 60)
    world.auctions = { { "G1", 1, 250 } }
    Scan(world)
    equal(world.replicateRequests, 2, "again after 15 minutes")
    same(Tooltip(world, "G1"), { PriceLine(world, 250) }, "newer price")
end)

test("closing the auction house during a full scan saves nothing", function(world)
    Auction(world).Scan.AUCTIONS_PER_FRAME = 1
    world.auctions = { { "G1", 1, 300 }, { "G1", 1, 200 }, { "G1", 1, 100 } }
    world:OpenAuctionHouse()
    world:Elapse(2)
    world:CloseAuctionHouse()
    world:NextFrame()
    world:NextFrame()
    same(Tooltip(world, "G1"), {}, "nothing saved")
end)

test("a full scan another addon asked for is read too", function(world)
    world:Setting("inventory.auction.scan"):SetValue(false)
    world:OpenAuctionHouse()
    equal(world.replicateRequests, 0, "no scan of ours")
    world:ReceiveReplicateList({ { "G1", 1, 300 } })
    same(Tooltip(world, "G1"), { PriceLine(world, 300) }, "read")
    world:ReceiveReplicateList({ { "G1", 1, 100 } })
    same(Tooltip(world, "G1"), { PriceLine(world, 300) }, "not read again within 15 minutes")
end)

-- Browse and search results -----------------------------------------------------------------

test("records the browse results, the lowest of each item ID", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({
        { itemKey = { itemID = "G1", itemLevel = 10 }, minPrice = 400 },
        { itemKey = { itemID = "G1", itemLevel = 12 }, minPrice = 350 },
        { itemKey = { itemID = "G2" }, minPrice = 75 },
        { itemKey = { itemID = 82800, battlePetSpeciesID = 40 }, minPrice = 999 },
    })
    same(Tooltip(world, "G1"), { PriceLine(world, 350) }, "lowest of its item keys")
    same(Tooltip(world, "G2"), { PriceLine(world, 75) }, "G2")
    same(LinkTooltip(world, 82800), {}, "battle pets skipped")
end)

test("records a commodity's search results", function(world)
    world:OpenAuctionHouse()
    world:ReceiveCommodityResults("B2", { { unitPrice = 30, quantity = 50 }, { unitPrice = 35, quantity = 5 } })
    same(LinkTooltip(world, "B2"), { PriceLine(world, 30) }, "lowest unit price")
end)

test("records an item's search results, per unit", function(world)
    world:OpenAuctionHouse()
    world:ReceiveItemResults({ itemID = "G1" }, {
        { buyoutAmount = 1000, quantity = 4 },
        { buyoutAmount = 300, quantity = 1 },
        { bidAmount = 10, quantity = 1 },
    })
    same(Tooltip(world, "G1"), { PriceLine(world, 250) }, "lowest buyout per unit, bids ignored")
end)

test("newer results replace an older, lower price", function(world)
    world.auctions = { { "G1", 1, 100 } }
    Scan(world)
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G1" }, minPrice = 180 } })
    same(Tooltip(world, "G1"), { PriceLine(world, 180) }, "replaced")
end)

-- Tooltip ----------------------------------------------------------------------------------------

test("says how old the price is while Shift is held, which can be turned off", function(world)
    local L = world.L
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G1" }, minPrice = 120 } })
    world:CloseAuctionHouse()
    world:Elapse(HOUR - 1)
    same(Tooltip(world, "G1"), { PriceLine(world, 120) }, "no age without Shift")
    world:SetShift(true)
    same(Tooltip(world, "G1"), { PriceLine(world, 120, L["inventory.auction.underAnHourAgo"]) }, "within the hour")
    world:Elapse(2 * HOUR + 1)
    same(Tooltip(world, "G1"), { PriceLine(world, 120, L["inventory.auction.hoursAgo"]:format(3)) }, "hours")
    world:Elapse(2 * DAY)
    same(Tooltip(world, "G1"), { PriceLine(world, 120, L["inventory.auction.daysAgo"]:format(2)) }, "days")
    world:SetShift(false)
    same(Tooltip(world, "G1"), { PriceLine(world, 120) }, "no age once Shift is released")
    world:SetShift(true)
    world:Setting("inventory.auction.ageOnShift"):SetValue(false)
    same(Tooltip(world, "G1"), { PriceLine(world, 120) }, "no age when disabled")
end)

test("colors a price a day old or more by its age, which can be turned off", function(world)
    local function Colored(guid)
        return world:ItemTooltip({ guid = guid, id = guid }, true)
    end
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "B2" }, minPrice = 10 } })
    world:CloseAuctionHouse()
    world:Elapse(DAY - 1)
    same(Colored("B2"), { PriceLine(world, 200) }, "as the sell price within the day")
    world:Elapse(1)
    same(Colored("B2"), { PriceLine(world, 200, nil, YELLOW_FONT_COLOR) }, "a day")
    world:Elapse(2 * DAY)
    same(Colored("B2"), { PriceLine(world, 200, nil, ORANGE_FONT_COLOR) }, "three days")
    world:Elapse(4 * DAY)
    same(Colored("B2"), { PriceLine(world, 200, nil, RED_FONT_COLOR) }, "a week")

    world:SetShift(true)
    local age = GRAY_FONT_COLOR:WrapTextInColorCode(world.L["inventory.auction.daysAgo"]:format(7))
    same(
        Colored("B2"),
        { PriceLine(world, 200, age, RED_FONT_COLOR), UnitLine(world, 10, RED_FONT_COLOR) },
        "the unit price too, the age in grey"
    )
    world:SetShift(false)
    world:Setting("inventory.auction.color"):SetValue(false)
    same(Colored("B2"), { PriceLine(world, 200) }, "as the sell price when disabled")
end)

test("rebuilds a priced item's tooltip nothing else rebuilds when Shift changes, for its age", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G1" }, minPrice = 120 } })
    world:CloseAuctionHouse()
    world:ShowItemOn(GameTooltip, { id = "G1" }, {})
    world:SetShift(true)
    equal(GameTooltip.refreshes, 1, "pressed")
    world:ShowItemOn(GameTooltip, { id = "G2" }, {})
    world:SetShift(false)
    equal(GameTooltip.refreshes, 1, "not an item without a price")
    world:ShowItemOn(GameTooltip, { id = "G1" }, {})
    world:Setting("inventory.auction.ageOnShift"):SetValue(false)
    world:SetShift(true)
    equal(GameTooltip.refreshes, 1, "not without the age")
end)

test("a stack shows its whole price, and the unit price while Shift is held, which can be turned off", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({
        { itemKey = { itemID = "B2" }, minPrice = 10 },
        { itemKey = { itemID = "G1" }, minPrice = 50 },
    })
    world:CloseAuctionHouse()
    same(Tooltip(world, "B2"), { PriceLine(world, 200) }, "stack price only without Shift")
    world:Elapse(3 * HOUR)
    world:SetShift(true)
    local age = world.L["inventory.auction.hoursAgo"]:format(3)
    same(Tooltip(world, "B2"), { PriceLine(world, 200, age), UnitLine(world, 10) }, "and the unit price with Shift")
    same(Tooltip(world, "G1"), { PriceLine(world, 50, age) }, "no unit price for a single item")
    same(LinkTooltip(world, "B2"), { PriceLine(world, 10, age) }, "one item outside bags and bank")
    world:Setting("inventory.auction.unit"):SetValue(false)
    same(Tooltip(world, "B2"), { PriceLine(world, 200, age) }, "stack price only when disabled")
end)

test("bound items show no price", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G1" }, minPrice = 10 } })
    world.bound.G1 = true
    same(Tooltip(world, "G1"), {}, "bound copy")
    same(LinkTooltip(world, "G1"), { PriceLine(world, 10) }, "the link still shows it")
end)

test("buyback items show their price", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "SOLD" }, minPrice = 10 } })
    world.buyback.SOLD = true
    same(Tooltip(world, "SOLD"), { PriceLine(world, 10) }, "unit price")
end)

test("prices belong to the realm and faction they were seen in", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G1" }, minPrice = 10 } })
    world.player.faction = "Alliance"
    same(Tooltip(world, "G1"), {}, "other faction")
    world.player.faction = "Horde"
    world.player.guid = "Player-2-00000001"
    same(Tooltip(world, "G1"), {}, "other realm")
    world.player.guid = "Player-1-00000001"
    same(Tooltip(world, "G1"), { PriceLine(world, 10) }, "back")
    world.player.realm = ""
    same(Tooltip(world, "G1"), { PriceLine(world, 10) }, "the same realm once the client no longer names it")
end)

-- Earlier versions named houses after the realm, whose name the client stopped
-- giving: prices then went to a house without a realm.
local function SaveHouse(world, key, house)
    local store = Auction(world):GetAccountStore()
    store.houses = store.houses or {}
    store.houses[key] = house
end

test("prices saved without a realm name join the realm's, the price seen last kept", function(world)
    local now = GetServerTime()
    world.player.realm = ""
    SaveHouse(world, "1-Horde", {
        prices = { G1 = 10, G2 = 20 },
        seen = { G1 = now - 100, G2 = now - 300 },
        scanned = now - 3 * HOUR,
    })
    SaveHouse(world, "-Horde", {
        prices = { G1 = 99, G2 = 30, B2 = 5 },
        seen = { G1 = now - 200, G2 = now - 200, B2 = now - 200 },
        scanned = now - 60,
    })
    SaveHouse(world, "-Alliance", { prices = { G1 = 77 }, seen = { G1 = now - 200 } })

    same(Tooltip(world, "G1"), { PriceLine(world, 10) }, "the realm's price, seen last")
    same(Tooltip(world, "G2"), { PriceLine(world, 30) }, "the nameless house's price, seen last")
    same(LinkTooltip(world, "B2"), { PriceLine(world, 5) }, "a price only the nameless house had")
    local houses = Auction(world):GetAccountStore().houses
    equal(houses["-Horde"], nil, "the nameless house is gone")
    world.auctions = { { "G1", 1, 300 } }
    Scan(world)
    equal(world.replicateRequests, 0, "its full scan, less than 15 minutes ago, counts")

    expect(houses["-Alliance"], "the other faction's is left for its characters")
    world.player.faction = "Alliance"
    same(Tooltip(world, "G1"), { PriceLine(world, 77) }, "which get it")
    equal(houses["-Alliance"], nil, "gone too")
end)

test("prices saved under the realm's name join the realm's while the client gives that name", function(world)
    local now = GetServerTime()
    SaveHouse(world, "Forever-Horde", { prices = { G1 = 40 }, seen = { G1 = now - 200 }, scanned = now - 200 })
    world.player.realm = ""
    same(Tooltip(world, "G1"), {}, "not while the client gives no name")
    expect(Auction(world):GetAccountStore().houses["Forever-Horde"], "kept as it is")
    world.player.realm = "Forever"
    same(Tooltip(world, "G1"), { PriceLine(world, 40) }, "joined once it names the realm")
    equal(Auction(world):GetAccountStore().houses["Forever-Horde"], nil, "the named house is gone")
end)

test("disabling stops the scan, the recording and the tooltip lines", function(world)
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G1" }, minPrice = 10 } })
    world:CloseAuctionHouse()
    world:Setting("inventory.auction.enabled"):SetValue(false)
    same(Tooltip(world, "G1"), {}, "no line")
    world:Elapse(Auction(world).Scan.INTERVAL)
    local requests = world.replicateRequests
    world.auctions = { { "G2", 1, 300 } }
    Scan(world)
    world:ReceiveBrowseResults({ { itemKey = { itemID = "G2" }, minPrice = 20 } })
    equal(world.replicateRequests, requests, "no scan")
    world:CloseAuctionHouse()
    world:Setting("inventory.auction.enabled"):SetValue(true)
    same(Tooltip(world, "G1"), { PriceLine(world, 10) }, "saved price back")
    same(Tooltip(world, "G2"), {}, "nothing recorded while disabled")
end)

-- B1 is in the bank: once the bank is saved, its tooltip ends with the bank count.
local function SaveBankAndPriceB1(world)
    world:OpenBank()
    world:NextFrame()
    world:CloseBank()
    world:OpenAuctionHouse()
    world:ReceiveBrowseResults({ { itemKey = { itemID = "B1" }, minPrice = 10 } })
    world:SetShift(true)
end

test("the price lines come right under the sell price, before the item's next lines", function(world)
    world.counts.B1 = 3
    SaveBankAndPriceB1(world)
    local lines = world:ItemTooltip({
        guid = "B1",
        id = "B1",
        lines = {
            { leftText = "B1" },
            { type = Enum.TooltipDataLineType.SellPrice, price = 15 },
            { leftText = "You haven't collected this appearance" },
        },
    })
    same(lines, {
        "B1",
        "Sell Price: 15c",
        PriceLine(world, 30, world.L["inventory.auction.underAnHourAgo"]),
        UnitLine(world, 10),
        "You haven't collected this appearance",
        world.L["inventory.bank.countLine"]:format(3),
    }, "under the sell price")
end)

test("without a sell price, the price lines come before other features' lines", function(world)
    SaveBankAndPriceB1(world)
    local lines = world:ItemTooltip({ guid = "B1", id = "B1", lines = { { leftText = "B1" } } })
    local price = PriceLine(world, 10, world.L["inventory.auction.underAnHourAgo"])
    same(lines, { "B1", price, world.L["inventory.bank.countLine"]:format(1) }, "price, then bank count")
end)
