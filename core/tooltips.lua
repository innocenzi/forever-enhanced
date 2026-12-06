-- Lines added to item tooltips, wherever they are shown (bags, links, recipes...).
--
-- Tooltip post-calls can't be removed, so the addon installs them, once, and
-- they call each feature's handler while that feature is active, in
-- registration order. Price handlers run from the sell price line's post-call,
-- so their lines come right under the sell price, before the item's next lines
-- (appearance, ...); for an item without a sell price line, at the end, before
-- the other handlers. A price handler draws its lines like the sell price:
-- GameTooltip_AddHighlightLine with
-- MoneyFormatterUtil.FormatMoney(copper, GameTooltipMoneyFormat).
--
-- Tooltips whose owner rebuilds them (bags, bank, merchant, character slots)
-- follow Shift on their own; the others (chat links, action bar items) don't.
-- A handler whose lines change with Shift says for which items
-- (options.shift), and a shown tooltip of such an item that nothing else
-- rebuilds is rebuilt when Shift changes, out of combat so our rebuild never
-- runs where the tooltip code meets protected frames.

local _, ns = ...

local priceHandlers = {}
local handlers = {}

-- Tooltip data whose price lines were added under its sell price.
local pricesAdded = setmetatable({}, { __mode = "k" })

-- Registered at file load. handler(tooltip, data): data is Blizzard's tooltip
-- data (id = item ID, guid when the item is in a container). options.price:
-- the handler adds price lines, shown right under the sell price, drawn like
-- it (see above). options.part: the toggle key of the part
-- the handler belongs to, which runs it only while that part does.
-- options.shift(data): whether the handler's lines for that item change with
-- Shift.
function ns:AddItemTooltipHandler(feature, handler, options)
    options = options or {}
    local list = options.price and priceHandlers or handlers
    table.insert(list, { feature = feature, handler = handler, part = options.part, shift = options.shift })
end

-- One feature's error is reported without dropping the other features' lines.
local function Run(list, tooltip, data)
    for _, entry in ipairs(list) do
        if entry.feature:IsHandlerActive(entry.part) then
            securecallfunction(entry.handler, tooltip, data)
        end
    end
end

-- Runs after Blizzard's own, which draws the sell price.
TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.SellPrice, function(tooltip)
    local info = tooltip:GetProcessingTooltipInfo()
    local data = info and info.tooltipData
    if data and data.type == Enum.TooltipDataType.Item then
        pricesAdded[data] = true
        Run(priceHandlers, tooltip, data)
    end
end)

TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if not data then
        return
    end
    if pricesAdded[data] then
        pricesAdded[data] = nil -- a rebuild may process the same data again
    else
        Run(priceHandlers, tooltip, data)
    end
    Run(handlers, tooltip, data)
end)

local function ChangesWithShift(list, data)
    for _, entry in ipairs(list) do
        if entry.shift and entry.feature:IsHandlerActive(entry.part) and securecallfunction(entry.shift, data) then
            return true
        end
    end
    return false
end

-- Rebuilds a shown item tooltip nothing else rebuilds.
local function Refresh(tooltip)
    if not tooltip:IsShown() or not tooltip:IsTooltipType(Enum.TooltipDataType.Item) then
        return
    end
    local owner = tooltip:GetOwner()
    if tooltip.UpdateTooltip or (owner and owner.UpdateTooltip) then
        return
    end
    local data = tooltip:GetPrimaryTooltipData()
    if data and data.id and (ChangesWithShift(priceHandlers, data) or ChangesWithShift(handlers, data)) then
        tooltip:RefreshData()
    end
end

ns:CreateEventListener({
    MODIFIER_STATE_CHANGED = function(_, key)
        if (key == "LSHIFT" or key == "RSHIFT") and not InCombatLockdown() then
            Refresh(GameTooltip)
            Refresh(ItemRefTooltip)
        end
    end,
}):Start()
