-- The Bags plugin: the items in the player's bags, one result per item (its
-- stacks counted together), found by name, item type, subtype or equipment
-- slot (ns:MatchesItemSearch), the name's matches first; each with its icon
-- in its quality's border, its name in its quality's color, its type as its
-- grey line and how many the bags hold on the right. After its prefix alone,
-- every item in the bags' order; in every search, those matching.
--
-- Enter does what the player chose (a setting of the plugin): show it in the
-- bags (the default: the game's Open All Bags passed Enter, unless a bag is
-- open already, then the item's slot glowing a few seconds), use it (the
-- palette's secure button, like a /use macro, from the key press), or link
-- it in chat. The two others are among its actions, with what other features
-- add to items (Open in encyclopedia).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Bags = {}
Palette.Bags = Bags

local GLOW_ATLAS = "bags-glow-white"
local GLOW_SECONDS = 4
local PULSE_SECONDS = 0.5
local PULSE_LOW_ALPHA = 0.2
-- Link in chat, which the palette adds to anything with a link (actions.lua).
local LINK_ACTION = "interface.palette.actions.link"

-- The slot shown in the bags, glowing: { bagID, slot }, until glowTimer ends.
local glowing, glowTimer
-- Per Blizzard item button: { frame, pulse }.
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

local function CreateGlow(button)
    local frame = CreateFrame("Frame", nil, button)
    frame:SetAllPoints()
    frame:SetFrameLevel(button:GetFrameLevel() + 2)
    local glow = frame:CreateTexture(nil, "OVERLAY", nil, 3)
    glow:SetAtlas(GLOW_ATLAS, TextureKitConstants.UseAtlasSize)
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    local pulse = frame:CreateAnimationGroup()
    pulse:SetLooping("REPEAT")
    for order, alphas in ipairs({ { 1, PULSE_LOW_ALPHA }, { PULSE_LOW_ALPHA, 1 } }) do
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetTarget(glow)
        fade:SetFromAlpha(alphas[1])
        fade:SetToAlpha(alphas[2])
        fade:SetDuration(PULSE_SECONDS)
        fade:SetOrder(order)
    end
    return { frame = frame, pulse = pulse }
end

ns:AddItemButtonHandler(Palette, {
    Update = function(button, itemLocation)
        local bagID, slot = itemLocation:GetBagAndSlot()
        local shown = glowing ~= nil and glowing.bagID == bagID and glowing.slot == slot
        local glow = glows[button]
        if shown then
            glow = glow or CreateGlow(button)
            glows[button] = glow
            glow.frame:Show()
            glow.pulse:Play()
        elseif glow then
            glow.pulse:Stop()
            glow.frame:Hide()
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
        glow.pulse:Stop()
        glow.frame:Hide()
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

local function UseAction(bagID, slot)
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

local function Result(item, name, score)
    local info = item.info
    local _, itemType, itemSubType = C_Item.GetItemInfoInstant(item.itemID)
    local r, g, b = C_Item.GetItemQualityColor(info.quality or 1)
    local color = r and { r = r, g = g, b = b }
    local subtitle = itemType
    if itemSubType and itemSubType ~= "" and itemSubType ~= itemType then
        subtitle = itemType and itemType .. " " .. PARENS_TEMPLATE:format(itemSubType) or itemSubType
    end
    local enter = Palette.BagsPlugin:GetSetting("enter")
    return {
        id = item.itemID,
        title = name,
        titleColor = color,
        subtitle = subtitle,
        icon = info.iconFileID,
        borderColor = color,
        value = item.count > 1 and tostring(item.count) or nil,
        score = score,
        subject = { kind = "item", id = item.itemID, link = info.hyperlink },
        primary = enter == "link" and LINK_ACTION or nil,
        GetActions = function()
            local show, use = ShowAction(item.bagID, item.slot), UseAction(item.bagID, item.slot)
            if enter == "use" then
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

-- The bag items matching folded `query` (every one for ""), the name's
-- matches first, then the bags' order.
function Bags:Search(query)
    local found, scores, order = {}, {}, {}
    local prepared = query ~= "" and ns:PrepareSearch(query)
    for index, item in ipairs(GatherItems()) do
        local name = C_Item.GetItemNameByID(item.itemID) or item.info.itemName
        local score = 0
        if prepared and name then
            score = ns:ScoreSearch(prepared, ns:FoldSearchText(name), true)
        end
        -- Its type, subtype or slot: below any match of a name.
        if prepared and score == 0 and ns:MatchesItemSearch(query, name, item.itemID) then
            score = 0.5
        end
        if name and (not prepared or score > 0) then
            local result = Result(item, name, score)
            scores[result], order[result] = score, index
            table.insert(found, result)
        end
    end
    table.sort(found, function(a, b)
        if scores[a] ~= scores[b] then
            return scores[a] > scores[b]
        end
        return order[a] < order[b]
    end)
    return found
end

Palette.BagsPlugin = ns:AddPalettePlugin(Palette, {
    id = "bags",
    order = 50,
    prefix = "@",
    settings = {
        { key = "enter", type = "dropdown", default = "show", options = { "show", "use", "link" } },
    },
    Search = function(query, context)
        if query == "" and context.root then
            return {}
        end
        return Bags:Search(query)
    end,
})
