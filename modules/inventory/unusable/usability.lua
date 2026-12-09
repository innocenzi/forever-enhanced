-- Which weapons and armor the character can't equip because of their type: a
-- service (ns.Usability), whatever the toggles say, used by this slice's tint
-- and by inventory.upgrades (which tells an item too high in level from one of
-- the wrong type with it).
--
-- No API says it for a bag item (a merchant's and a quest reward's come with
-- an isUsable flag; C_PlayerInfo.CanUseItem refuses the wrong type and a level
-- not reached alike, measured): the game says it in the item's tooltip, whose
-- line naming the slot and the type ("Feet", "Mail") is red on the side that is
-- wrong, and stays white for a level not reached (measured, build 71346: mail
-- and plate on a hunter, cloth of level 50 on a level 8 one). That line of the
-- item's tooltip data (its EquipSlot line: leftColor, rightColor) is read once
-- per item ID, and again when the character's skills or spells change (a
-- weapon skill, mail, dual wield).
--
-- What buttons.lua says of Blizzard's bags is from Blizzard's code on the
-- `forever` branch.

local _, ns = ...

local Usability = {}
ns.Usability = Usability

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
-- or spells changed), tell the features (an item's data loaded).
local recheckQueued, changeQueued = false, false
-- Whether that update is on its way.
local updateQueued = false
-- Features told when an answer changed or an item's data loaded, while they
-- are active: { [feature] = func }.
local listeners = {}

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
-- False while its data hasn't loaded: the listeners are told when it has.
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

-- Registered at file load: func() runs, while the feature is active, the
-- frame after some answers changed (to redraw what shows them).
function Usability:AddListener(feature, func)
    listeners[feature] = func
end

-- Item buttons draw an unchanged item again only when told to: when an item
-- read again changed sides, or one's data loaded.
local function Update()
    updateQueued = false
    local changed = changeQueued
    if recheckQueued then
        for itemID, was in pairs(wrongType) do
            local now = ReadWrongType(itemID)
            if now ~= was then
                wrongType[itemID] = now
                changed = true
            end
        end
    end
    recheckQueued, changeQueued = false, false
    if changed then
        for feature, func in pairs(listeners) do
            if feature:IsActive() then
                securecallfunction(func)
            end
        end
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

ns:CreateEventListener({
    SKILL_LINES_CHANGED = QueueRecheck,
    SPELLS_CHANGED = QueueRecheck,
    GET_ITEM_INFO_RECEIVED = function(_, itemID)
        if unloaded[itemID] then
            unloaded[itemID] = nil
            changeQueued = true
            QueueUpdate()
        end
    end,
}):Start()
