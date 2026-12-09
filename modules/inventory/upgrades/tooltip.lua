-- The tooltip line of an upgrade (part "tooltip"): what it would replace and
-- how much better it is, green, or blue with the level it needs for an upgrade
-- for later. On any item tooltip: the bags' and bank's (read from the item,
-- with its enchant), and those set from a link (the saved bank, merchants,
-- quest rewards, chat links: the tooltip's item). Never on a worn item's.

local _, ns = ...

local Upgrades = ns:GetFeature("inventory", "upgrades")

-- The line's text; key.later with the level first for an upgrade for later.
local function Text(upgrade)
    local L = ns.L
    local key
    if not upgrade.replaced then
        key = "inventory.upgrades.line.empty"
    elseif upgrade.gain then
        key = "inventory.upgrades.line.gain"
    else
        key = "inventory.upgrades.line.over"
    end
    local args = {}
    if upgrade.level then
        key = key .. ".later"
        table.insert(args, upgrade.level)
    end
    if upgrade.replaced then
        table.insert(args, upgrade.replaced:match("%[(.-)%]") or upgrade.replaced)
    end
    if upgrade.gain then
        table.insert(args, math.max(1, math.floor(upgrade.gain * 100 + 0.5)))
    end
    return L[key]:format(unpack(args))
end

-- The link of the tooltip's item; nil for a worn item.
local function GetLink(tooltip, data)
    local location = data.guid and C_Item.GetItemLocation(data.guid)
    if location and location:IsEquipmentSlot() then
        return nil
    elseif location and location:IsBagAndSlot() then
        return C_Item.GetItemLink(location)
    end
    -- Set from a link, or a buyback item (whose location is neither): the tooltip's item.
    local _, link = tooltip:GetItem()
    if link and not ns:IsAnySecret(link) then
        return link
    end
end

ns:AddItemTooltipHandler(Upgrades, function(tooltip, data)
    local link = GetLink(tooltip, data)
    local upgrade = link and Upgrades:GetUpgrade(link)
    if upgrade then
        local color = upgrade.level and Upgrades.LATER_COLOR or GREEN_FONT_COLOR
        GameTooltip_AddColoredLine(tooltip, Text(upgrade), color)
    end
end, { part = "tooltip" })
