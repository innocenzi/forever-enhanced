-- An item's own lines, from the client's tooltip data
-- (C_TooltipInfo.GetItemByID: the game's lines, none of any addon's), laid
-- out in the details pane rather than shown as a tooltip:
--   stats     its slot and type, damage and speed, armor, stats: left and
--             right on one line, in the game's colors;
--   effects   Use:, Equip:, Chance on hit: in green, wrapped;
--   then      its requirements (red when unmet), its flavor text;
--   facts     how many the player has (bank included), a quest item, how it
--             binds, "Unique", its sell price, its auction price (the lowest
--             seen, while inventory.auction is on) and its source ("World
--             drop", "Fishing"), in the details pane's grid.
-- An item whose data hasn't loaded waits for it (loader.lua), then is drawn
-- again, now with the client's name and quality (client.lua); one the server
-- doesn't know, without its lines. A page listing items asks for theirs the
-- same way (Load).

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Auction = ns:GetFeature("inventory", "auction")

local ItemBlock = {}
Encyclopedia.ItemBlock = ItemBlock

local LineType = Enum.TooltipDataLineType
local SKIPPED = {
    [LineType.ItemName] = true,
    [LineType.Blank] = true,
    [LineType.Separator] = true,
}
-- How it binds, said short under the fact's label ("Binds: When picked up").
local BINDS = {
    [ITEM_BIND_ON_PICKUP] = "pickup",
    [ITEM_BIND_ON_EQUIP] = "equip",
    [ITEM_BIND_ON_USE] = "use",
    [ITEM_BIND_TO_ACCOUNT] = "account",
    [ITEM_BIND_TO_BNETACCOUNT] = "account",
}
local EFFECTS = {
    [LineType.ItemSpellTriggerOnUse] = true,
    [LineType.ItemSpellTriggerOnEquip] = true,
    [LineType.ItemSpellTriggerOnProc] = true,
    [LineType.ItemSpellTriggerLearn] = true,
    [LineType.LearnableSpell] = true,
}
local REQUIREMENTS = {
    [LineType.UsageRequirement] = true,
    [LineType.ErrorLine] = true,
    [LineType.DisabledLine] = true,
}
-- Room above the effects, the requirements and each flavor text.
local GROUP_GAP = 4

local loader = Encyclopedia.Loader:Create(
    "item",
    "ITEM_DATA_LOAD_RESULT",
    C_Item.IsItemDataCachedByID,
    C_Item.RequestLoadItemDataByID
)

local function Lines(itemID)
    local data = C_TooltipInfo.GetItemByID(itemID)
    return data and data.lines or {}
end

local function IsUnique(line)
    local text = line.leftText
    return text == ITEM_UNIQUE or text == ITEM_UNIQUE_EQUIPPABLE or text:find(ITEM_UNIQUE .. " (", 1, true) == 1
end

-- A binding line as a fact: how it binds, or that it is a quest item.
local function AddBinding(groups, text)
    if text == ITEM_BIND_QUEST then
        groups.questItem = text
    else
        local binds = BINDS[text]
        groups.binds = binds and L["interface.encyclopedia.binds." .. binds] or text
    end
end

-- Adds a line with text of its own to its group.
local function AddLine(groups, line)
    local lineType = line.type
    if lineType == LineType.ItemBinding then
        AddBinding(groups, line.leftText)
    elseif IsUnique(line) then
        groups.unique = line.leftText
    elseif EFFECTS[lineType] then
        table.insert(groups.effects, line)
    elseif REQUIREMENTS[lineType] then
        table.insert(groups.requirements, line)
    elseif lineType == LineType.FlavorText then
        table.insert(groups.flavor, line)
    else
        table.insert(groups.stats, line)
    end
end

-- Sorts the lines into the groups drawn, in order.
local function Group(lines)
    local groups = { stats = {}, effects = {}, requirements = {}, flavor = {} }
    for _, line in ipairs(lines) do
        if line.type == LineType.SellPrice then
            groups.price = line.price
        elseif not SKIPPED[line.type] and line.leftText and line.leftText ~= "" then
            AddLine(groups, line)
        end
    end
    return groups
end

-- Where it comes from, when no list says it: a world drop, fishing.
local function Source(record)
    local sources = {}
    if record.worldDrop then
        table.insert(sources, L["interface.encyclopedia.worldDrop"])
    end
    if record.fished then
        table.insert(sources, PROFESSIONS_FISHING)
    end
    return #sources > 0 and table.concat(sources, "\n") or nil
end

-- Asks for the data of those of `itemIDs` the client hasn't, for the page shown,
-- which lists them: drawn again as they load (a dungeon's drops, whose quality
-- only the client may know).
function ItemBlock:Load(itemIDs)
    loader:Load(itemIDs)
end

function ItemBlock:Draw(layout, record)
    if loader:Wait(layout, record.id) then
        return
    end
    local groups = Group(Lines(record.id))
    for _, line in ipairs(groups.stats) do
        layout:Columns(line.leftText, line.rightText, line.leftColor, line.rightColor)
    end
    if #groups.effects > 0 then
        layout:Gap(GROUP_GAP)
        for _, line in ipairs(groups.effects) do
            layout:Text(line.leftText, "GameFontHighlight", ns.EntryRows:RGB(line.leftColor or GREEN_FONT_COLOR))
        end
    end
    if #groups.requirements > 0 then
        layout:Gap(GROUP_GAP)
        for _, line in ipairs(groups.requirements) do
            layout:Text(line.leftText, "GameFontHighlight", ns.EntryRows:RGB(line.leftColor))
        end
    end
    for _, line in ipairs(groups.flavor) do
        layout:Gap(GROUP_GAP)
        layout:Text(line.leftText, "GameFontNormal", ns.EntryRows:RGB(line.leftColor or NORMAL_FONT_COLOR))
    end
    layout:Facts({
        { label = L["interface.encyclopedia.facts.owned"], value = Describe:GetOwned(record) },
        { label = L["interface.encyclopedia.facts.type"], value = groups.questItem },
        { label = L["interface.encyclopedia.facts.binds"], value = groups.binds },
        { label = L["interface.encyclopedia.facts.limit"], value = groups.unique },
        {
            label = L["interface.encyclopedia.facts.sellPrice"],
            value = Describe:GetMoney(groups.price),
        },
        {
            label = L["interface.encyclopedia.facts.auctionPrice"],
            value = Describe:GetMoney(Auction:GetPrice(record.id)),
        },
        {
            label = L["interface.encyclopedia.facts.source"],
            value = Source(record),
        },
    })
end
