-- Prices, in the account store so every character reads them, per auction
-- house: realm and faction.
--
-- houses["6950-Horde"] = {
--     prices = { [itemID] = copper per unit },
--     seen = { [itemID] = server time the price was seen },
--     scanned = server time of the last full scan,
-- }
--
-- The realm is its ID, the one in the player's GUID ("Player-6950-00AD2D5A").
-- Houses were named after the realm (GetNormalizedRealmName:
-- "CAMWOWEU5Realm8PvP-Horde") until the client stopped naming it: from
-- November 22, 2026 it gives an empty string, for characters it named a realm
-- for before, so every realm's prices went to houses["-Horde"]. The house
-- under the name the client gives now, that one included, joins the realm's
-- the first time a character of its faction reads or writes prices. A house
-- under a name the client no longer gives stays as it is, unread.

local _, ns = ...

local Auction = ns:GetFeature("inventory", "auction")

local Store = {}
Auction.Store = Store

-- Every battle pet is listed as a pet cage: its item ID says nothing of the pet.
local PET_CAGE_ITEM_ID = 82800

-- Adds the prices of `named` to `house`: an item in both keeps the price seen
-- last, and the house the later of their full scans.
local function MergeHouse(house, named)
    for itemID, price in pairs(named.prices) do
        local seen = named.seen[itemID]
        if not house.seen[itemID] or seen > house.seen[itemID] then
            house.prices[itemID] = price
            house.seen[itemID] = seen
        end
    end
    if named.scanned and (not house.scanned or named.scanned > house.scanned) then
        house.scanned = named.scanned
    end
end

local function GetHouse()
    local store = Auction:GetAccountStore()
    store.houses = store.houses or {}
    local houses = store.houses
    local faction = UnitFactionGroup("player")
    local _, realmID = strsplit("-", UnitGUID("player"))

    -- The house earlier versions saved to, taken out before the realm's is
    -- looked up: nothing is lost should both ever have the same key.
    local nameKey = GetNormalizedRealmName() .. "-" .. faction
    local named = houses[nameKey]
    houses[nameKey] = nil

    local key = realmID .. "-" .. faction
    local house = houses[key]
    if not house then
        house = { prices = {}, seen = {} }
        houses[key] = house
    end
    if named then
        MergeHouse(house, named)
    end
    return house
end

-- Copper per unit and the server time it was seen, or nil when never seen.
function Store:GetPrice(itemID)
    local house = GetHouse()
    local price = house.prices[itemID]
    if price then
        return price, house.seen[itemID]
    end
end

-- Public API: the item's copper per unit at the auction house, or nil when
-- never seen or while Auction prices is off.
function Auction:GetPrice(itemID)
    if self:IsActive() then
        return (Store:GetPrice(itemID))
    end
end

-- Puts a price per unit in prices = { [itemID] = copper } unless it holds a
-- lower one. Battle pets are left out.
function Store:KeepLowest(prices, itemID, price)
    if itemID ~= PET_CAGE_ITEM_ID and price and price > 0 and (not prices[itemID] or price < prices[itemID]) then
        prices[itemID] = price
    end
end

-- prices = { [itemID] = copper per unit }, all seen now.
function Store:SetPrices(prices)
    local house = GetHouse()
    local now = GetServerTime()
    for itemID, price in pairs(prices) do
        house.prices[itemID] = price
        house.seen[itemID] = now
    end
end

function Store:GetLastScan()
    return GetHouse().scanned
end

function Store:SetLastScan(time)
    GetHouse().scanned = time
end
