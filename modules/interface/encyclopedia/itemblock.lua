-- An item's own lines, from the client's tooltip data
-- (C_TooltipInfo.GetItemByID: the game's lines, none of any addon's), laid
-- out in the details pane rather than shown as a tooltip:
--   stats     its slot and type, damage and speed, armor, stats: left and
--             right on one line, in the game's colors;
--   effects   Use:, Equip:, Chance on hit: in green, wrapped;
--   then      its requirements (red when unmet), its flavor text;
--   facts     a quest item, how it binds, "Unique", its sell price and
--             its source ("World drop", "Fishing"), in the details pane's grid.
-- An item whose data hasn't loaded says so, and its data is asked for; once
-- it loads (ITEM_DATA_LOAD_RESULT), its record is merged again, now with the
-- client's name and quality (client.lua), and drawn again, in the details
-- and the results. An item the server doesn't know is asked for once: it is
-- drawn without its lines.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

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

-- The item waited for, drawn again once its data loads.
local waiting
-- Items whose data failed to load: never asked for again.
local failed = {}
local listener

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

function ItemBlock:Draw(layout, record)
    if not C_Item.IsItemDataCachedByID(record.id) and not failed[record.id] then
        waiting = record.id
        listener:Start()
        C_Item.RequestLoadItemDataByID(record.id)
        layout:Text(L["interface.encyclopedia.loading"], "GameFontDisable")
        return
    end
    local groups = Group(Lines(record.id))
    for _, line in ipairs(groups.stats) do
        layout:Columns(line.leftText, line.rightText, line.leftColor, line.rightColor)
    end
    if #groups.effects > 0 then
        layout:Gap(GROUP_GAP)
        for _, line in ipairs(groups.effects) do
            layout:Text(line.leftText, "GameFontHighlight", Describe:RGB(line.leftColor or GREEN_FONT_COLOR))
        end
    end
    if #groups.requirements > 0 then
        layout:Gap(GROUP_GAP)
        for _, line in ipairs(groups.requirements) do
            layout:Text(line.leftText, "GameFontHighlight", Describe:RGB(line.leftColor))
        end
    end
    for _, line in ipairs(groups.flavor) do
        layout:Gap(GROUP_GAP)
        layout:Text(line.leftText, "GameFontNormal", Describe:RGB(line.leftColor or NORMAL_FONT_COLOR))
    end
    layout:Facts({
        { label = L["interface.encyclopedia.facts.type"], value = groups.questItem },
        { label = L["interface.encyclopedia.facts.binds"], value = groups.binds },
        { label = L["interface.encyclopedia.facts.limit"], value = groups.unique },
        {
            label = L["interface.encyclopedia.facts.sellPrice"],
            value = groups.price and groups.price > 0 and GetMoneyString(groups.price, true) or nil,
        },
        {
            label = L["interface.encyclopedia.facts.source"],
            value = Source(record),
        },
    })
end

-- The feature went off: no item waited for.
function ItemBlock:Stop()
    waiting = nil
    wipe(failed)
    listener:Stop()
end

listener = ns:CreateEventListener({
    ITEM_DATA_LOAD_RESULT = function(self, itemID, success)
        if itemID ~= waiting then
            return
        end
        waiting = nil
        self:Stop()
        if not success then
            failed[itemID] = true
        end
        -- Merged again: the client names it now.
        Encyclopedia.Sources:Forget("item", itemID)
        local shown = Encyclopedia.Details:GetShown()
        if shown and shown.kind == "item" and shown.id == itemID then
            Encyclopedia.Details:Show(shown.kind, shown.id, shown.ids)
        end
        Encyclopedia.Window:RedrawEntry("item", itemID)
    end,
})
