-- The tooltip lines, right under the sell price and drawn like it. Like the sell
-- price, the price is the whole stack's for a stack in the bags or bank:
-- "Auction price: 24g". While Shift is held, it says how old the price is,
-- "Auction price (3 days ago): 24g" ("ageOnShift"), and a stack adds "Auction
-- unit price: 1g 20s" ("unit"). A price a day old or more is colored by its age
-- ("color"). Bound items can't be sold there and show nothing, nor do
-- comparison tooltips, which have no sell price either.
--
-- Bag and bank buttons rebuild their tooltip when Shift changes; core rebuilds
-- the others for the age (core/tooltips.lua).

local _, ns = ...

local Auction = ns:GetFeature("inventory", "auction")
local Store = Auction.Store

local HOUR = 60 * 60
local DAY = 24 * HOUR

-- "3 days ago".
local function FormatAge(seconds)
    if seconds >= DAY then
        return ns.L["inventory.auction.daysAgo"]:format(math.floor(seconds / DAY))
    elseif seconds >= HOUR then
        return ns.L["inventory.auction.hoursAgo"]:format(math.floor(seconds / HOUR))
    end
    return ns.L["inventory.auction.underAnHourAgo"]
end

-- The color of a price that old, or nil while it is less than a day old: it
-- stays white, like the sell price.
local function AgeColor(seconds)
    if seconds >= 7 * DAY then
        return RED_FONT_COLOR
    elseif seconds >= 3 * DAY then
        return ORANGE_FONT_COLOR
    elseif seconds >= DAY then
        return YELLOW_FONT_COLOR
    end
end

-- Like the client's sell price line (GameTooltip_OnTooltipAddMoney): the coins
-- are textures, which a color code leaves alone.
local function FormatMoney(copper, color)
    local text = MoneyFormatterUtil.FormatMoney(copper, GameTooltipMoneyFormat)
    return color and color:WrapTextInColorCode(text) or text
end

-- How many items the tooltip's item is (1 outside bags and bank), or nil when
-- it is bound. A buyback item has a GUID, but its location is neither a bag
-- slot nor an equipment slot, which the item location APIs reject (IsValid
-- included: it calls C_Item.DoesItemExist).
local function StackCount(data)
    local location = data.guid and C_Item.GetItemLocation(data.guid)
    if not location or not location:HasAnyLocation() then
        return 1
    end
    if C_Item.IsBound(location) then
        return nil
    end
    return C_Item.GetStackCount(location)
end

ns:AddItemTooltipHandler(Auction, function(tooltip, data)
    if tooltip.isShopping then
        return
    end
    local price, seen = Store:GetPrice(data.id)
    if not price then
        return
    end
    local count = StackCount(data)
    if not count then
        return
    end

    local age = GetServerTime() - seen
    local color = Auction:GetSetting("color") and AgeColor(age) or nil
    local total = FormatMoney(price * count, color)
    local shift = IsShiftKeyDown()
    if shift and Auction:GetSetting("ageOnShift") then
        local text = GRAY_FONT_COLOR:WrapTextInColorCode(FormatAge(age))
        GameTooltip_AddHighlightLine(tooltip, ns.L["inventory.auction.priceAge"]:format(text, total))
    else
        GameTooltip_AddHighlightLine(tooltip, ns.L["inventory.auction.price"]:format(total))
    end
    if shift and count > 1 and Auction:GetSetting("unit") then
        GameTooltip_AddHighlightLine(tooltip, ns.L["inventory.auction.unitPrice"]:format(FormatMoney(price, color)))
    end
end, {
    price = true,
    shift = function(data)
        return Auction:GetSetting("ageOnShift") and Store:GetPrice(data.id) ~= nil
    end,
})
