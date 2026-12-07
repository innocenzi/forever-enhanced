-- The Bags plugin ("%" by default): the items in the player's bags, one
-- result per item (its stacks counted together), found by name, item type,
-- subtype or equipment slot (ns:MatchesItemSearch), the name's matches
-- first; each with its icon in its quality's border, its name in its
-- quality's color, its type as its grey line, how many the bags hold on the
-- right, and the time left on its cooldown in grey (under the count, else in
-- its place). After its prefix alone, every item in the bags' order; in
-- every search, those matching.
--
-- Enter does what the player chose (a setting of the plugin): show it in the
-- bags (the default: the game's Open All Bags passed Enter, unless a bag is
-- open already, then the item's slot glowing a few seconds), use it (the
-- palette's secure button, like a /use macro, from the key press), or link
-- it to chat. The two others are among its actions, with what other
-- features add to items (Open in encyclopedia). Using it is left out while
-- a window would take the item instead (a merchant buying it, the bank).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Bags = {}
Palette.Bags = Bags

local GLOW_ATLAS = "bags-glow-white"
local GLOW_SECONDS = 4
-- Above other features' glows on the same button.
local GLOW_LEVELS = 2
-- A cooldown this short is the global cooldown an item's use started: not shown.
local GLOBAL_COOLDOWN = 1.5

-- The slot shown in the bags, glowing: { bagID, slot }, until glowTimer ends.
local glowing, glowTimer
-- Per Blizzard item button: our glow (ns:CreatePulsingGlow).
local glows = setmetatable({}, { __mode = "k" })

local function AreBagsOpen()
    if ContainerFrameCombinedBags:IsShown() then
        return true
    end
    for _, frame in ipairs(ContainerFrameContainer.ContainerFrames) do
        if frame:IsShown() then
            return true
        end
    end
    return false
end

-- The slot glows a few seconds, the item buttons drawn again.
local function Glow(bagID, slot)
    if glowTimer then
        glowTimer:Cancel()
    end
    glowing = { bagID = bagID, slot = slot }
    ns:RefreshItemButtons()
    glowTimer = C_Timer.NewTimer(GLOW_SECONDS, function()
        glowing, glowTimer = nil, nil
        ns:RefreshItemButtons()
    end)
end

ns:AddItemButtonHandler(Palette, {
    Update = function(button, itemLocation)
        local bagID, slot = itemLocation:GetBagAndSlot()
        local shown = glowing ~= nil and glowing.bagID == bagID and glowing.slot == slot
        if shown and not glows[button] then
            glows[button] = ns:CreatePulsingGlow(button, GLOW_ATLAS, GLOW_LEVELS)
        end
        if glows[button] then
            glows[button]:SetShown(shown)
        end
    end,
})

-- The glow goes with the palette (which draws the item buttons again).
function Bags:Disable()
    if glowTimer then
        glowTimer:Cancel()
    end
    glowing, glowTimer = nil, nil
    for _, glow in pairs(glows) do
        glow:SetShown(false)
    end
end

local function ShowAction(bagID, slot)
    local action = { id = "show", title = ns.L["interface.palette.actions.showInBags"] }
    if AreBagsOpen() then
        action.run = function()
            Glow(bagID, slot)
        end
    else
        action.binding = "OPENALLBAGS"
        action.after = function()
            Glow(bagID, slot)
        end
    end
    return action
end

-- Nil while using it would hand it over or move it (ns:IsItemUseRedirected).
local function UseAction(bagID, slot)
    if ns:IsItemUseRedirected() then
        return nil
    end
    return { id = "use", title = ns.L["interface.palette.actions.use"], item = bagID .. " " .. slot }
end

-- One result per item: { itemID, bagID, slot (its first stack), count, info }.
local function GatherItems()
    local items, byID = {}, {}
    ns.Containers:ForEachSlot(ns.Containers.BAG_IDS, function(bagID, slot)
        local info = C_Container.GetContainerItemInfo(bagID, slot)
        if info and info.itemID then
            local item = byID[info.itemID]
            if item then
                item.count = item.count + (info.stackCount or 1)
            else
                item = { itemID = info.itemID, bagID = bagID, slot = slot, count = info.stackCount or 1, info = info }
                byID[info.itemID] = item
                table.insert(items, item)
            end
        end
    end)
    return items
end

-- When the item's cooldown ends, or nil.
local function GetCooldownEnd(item)
    local startTime, duration, enable = C_Container.GetContainerItemCooldown(item.bagID, item.slot)
    if enable == 0 or duration <= GLOBAL_COOLDOWN then
        return nil
    end
    return startTime + duration
end

local function Result(item, name, score, enter)
    local info = item.info
    local _, itemType, itemSubType = C_Item.GetItemInfoInstant(item.itemID)
    local r, g, b = C_Item.GetItemQualityColor(info.quality or 1)
    local color = r and { r = r, g = g, b = b }
    local subtitle = itemType
    if itemSubType and itemSubType ~= "" and itemSubType ~= itemType then
        subtitle = itemType and itemType .. " " .. PARENS_TEMPLATE:format(itemSubType) or itemSubType
    end
    local count = item.count > 1 and tostring(item.count) or nil
    local cooldownEnds = GetCooldownEnd(item)
    return {
        id = item.itemID,
        title = name,
        titleColor = color,
        subtitle = subtitle,
        icon = info.iconFileID,
        borderColor = color,
        value = count,
        valueEnds = not count and cooldownEnds or nil,
        valueColor = not count and ns.EntryRows.SUBTITLE_COLOR or nil,
        noteEnds = count and cooldownEnds or nil,
        noteColor = ns.EntryRows.SUBTITLE_COLOR,
        score = score,
        subject = { kind = "item", id = item.itemID, link = info.hyperlink },
        primary = enter == "link" and Palette.Actions.LINK or nil,
        GetActions = function()
            local show, use = ShowAction(item.bagID, item.slot), UseAction(item.bagID, item.slot)
            if enter == "use" and use then
                return { use, show }
            end
            return { show, use }
        end,
        OnEnter = function(row)
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:SetBagItem(item.bagID, item.slot)
            GameTooltip:Show()
        end,
    }
end

-- The item's name: the client's, once loaded, else its link's.
local function GetName(item)
    local link = item.info.hyperlink
    return C_Item.GetItemNameByID(item.itemID) or item.info.itemName or (link and link:match("%[(.-)%]"))
end

-- The bag items matching folded `query` (every one for ""), in the bags'
-- order: by name, else by type, subtype or slot (a lesser match).
function Bags:Search(query, enter)
    local found = {}
    local prepared = query ~= "" and ns:PrepareSearch(query)
    for _, item in ipairs(GatherItems()) do
        local name = GetName(item)
        local score = 0
        if prepared and name then
            score = ns:ScoreSearch(prepared, ns:FoldSearchText(name), true)
            if score == 0 and ns:MatchesItemSearch(query, name, item.itemID) then
                score = ns.SEARCH_MATCH.other
            end
        end
        if name and (not prepared or score > 0) then
            table.insert(found, Result(item, name, score, enter))
        end
    end
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "bags",
    order = 50,
    prefix = "%",
    settings = {
        { key = "enter", type = "dropdown", default = "show", options = { "show", "use", "link" } },
    },
    Search = function(query, context)
        return Bags:Search(query, context.settings.enter)
    end,
})
