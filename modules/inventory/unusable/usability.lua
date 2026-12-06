-- Which weapons and armor the character can't equip because of their type.
-- No API says it for a bag item (a merchant's and a quest reward's come with
-- an isUsable flag): the game says it in the item's tooltip, whose line naming
-- the slot and the type ("Feet", "Mail") is red on the side that is wrong. That
-- line of the item's tooltip data (its EquipSlot line: leftColor, rightColor)
-- is read once per item ID, and again when the character's skills or spells
-- change (a weapon skill, mail, dual wield).
--
-- All of it, and what buttons.lua says of Blizzard's bags, is from Blizzard's
-- code on the `forever` branch and a tooltip seen in game, the line's type
-- unmeasured.

local _, ns = ...

local Unusable = ns:GetFeature("inventory", "unusable")

local Usability = {}
Unusable.Usability = Usability

local EQUIP_SLOT_LINE = Enum.TooltipDataLineType.EquipSlot
local EQUIPMENT = {
    [Enum.ItemClass.Weapon] = true,
    [Enum.ItemClass.Armor] = true,
}
-- The game's red for what a character can't use is (1, 0.125, 0.125).
local RED_MIN, OTHERS_MAX = 0.9, 0.3

-- Weapons and armor read so far: { [itemID] = whether its type is wrong }.
local wrongType = {}
-- Those met before their data loaded: { [itemID] = true }.
local unloaded = {}
-- What the next frame's update has to do: read the known items again (skills
-- or spells changed), redraw the buttons (an item's data loaded).
local recheckQueued, refreshQueued = false, false
-- Whether that update is on its way.
local updateQueued = false

local function IsRed(color)
    if not color then
        return false
    end
    local r, g, b = color:GetRGB()
    return r >= RED_MIN and g <= OTHERS_MAX and b <= OTHERS_MAX
end

local function ReadWrongType(itemID)
    local data = C_TooltipInfo.GetItemByID(itemID)
    for _, line in ipairs(data and data.lines or {}) do
        if line.type == EQUIP_SLOT_LINE then
            return IsRed(line.leftColor) or IsRed(line.rightColor)
        end
    end
    return false
end

-- Whether the item is a weapon or armor of a type the character can't equip.
-- False while its data hasn't loaded: the buttons are redrawn when it has.
function Usability:IsWrongType(itemID)
    local known = wrongType[itemID]
    if known ~= nil then
        return known
    end
    if not EQUIPMENT[select(6, C_Item.GetItemInfoInstant(itemID))] then
        return false
    end
    if not C_Item.IsItemDataCachedByID(itemID) then
        unloaded[itemID] = true
        return false
    end
    known = ReadWrongType(itemID)
    wrongType[itemID] = known
    return known
end

-- Item buttons draw an unchanged item again only when told to: when an item
-- read again changed sides, or one's data loaded.
local function Update()
    updateQueued = false
    local refresh = refreshQueued
    if recheckQueued then
        for itemID, was in pairs(wrongType) do
            local now = ReadWrongType(itemID)
            if now ~= was then
                wrongType[itemID] = now
                refresh = true
            end
        end
    end
    recheckQueued, refreshQueued = false, false
    if refresh and Unusable:IsActive() then
        ns:RefreshItemButtons()
    end
end

-- Next frame, once for all that changed in this one.
local function QueueUpdate()
    if not updateQueued then
        updateQueued = true
        C_Timer.After(0, Update)
    end
end

local function QueueRecheck()
    if next(wrongType) ~= nil then
        recheckQueued = true
        QueueUpdate()
    end
end

local listener = ns:CreateEventListener({
    SKILL_LINES_CHANGED = QueueRecheck,
    SPELLS_CHANGED = QueueRecheck,
    GET_ITEM_INFO_RECEIVED = function(_, itemID)
        if unloaded[itemID] then
            unloaded[itemID] = nil
            refreshQueued = true
            QueueUpdate()
        end
    end,
})

function Usability:Enable()
    listener:Start()
end

function Usability:Disable()
    listener:Stop()
    wrongType, unloaded = {}, {}
    recheckQueued, refreshQueued = false, false
end
