-- Which weapons and armor are upgrades: an item's score is the sum of its stats
-- times their worth (weights.lua, for the tree talents.lua says), compared with
-- the score of what it would replace:
--   rings, trinkets         the weaker of the two worn (an empty slot first)
--   a one-hand weapon       the main hand; for a character who can dual wield
--                           and holds no shield or off-hand item, the weaker hand
--   a main-hand weapon      the main hand
--   a two-handed weapon     the main and off hands together
--   one-hand or main-hand weapons while a two-hander is worn: the two-hander
--   off-hand items          the off hand, none while a two-hander is worn
--   anything else           its one slot
-- An item scoring higher is an upgrade, any item scoring above nothing over an
-- empty slot. Its gain is the score it adds, as a share of everything worn
-- rather than of the item it replaces: early pieces score next to nothing (a
-- hunter's 33 armor tunic 0.33, a 19 armor robe with 1 stamina 0.54), and over
-- the item alone 1 stamina would be a 64% upgrade.
--
-- C_PlayerInfo.CanUseItem refuses an item of the wrong type and one above the
-- character's level alike (measured, build 71346); ns.Usability tells them
-- apart: one only above the character's level is an upgrade for later (the
-- feature's `later` setting). Item stats stay readable in combat (measured).
-- CanDualWield exists (measured: true on a rogue).

local _, ns = ...

local Upgrades = ns:GetFeature("inventory", "upgrades")
local Weights = Upgrades.Weights
local Talents = Upgrades.Talents

local Scoring = {}
Upgrades.Scoring = Scoring

local EQUIPMENT = {
    [Enum.ItemClass.Weapon] = true,
    [Enum.ItemClass.Armor] = true,
}

-- What an item of each equip location is compared with: a list of slots (the
-- weaker one), or how a hand item compares (see Compare).
local COMPARED = {
    INVTYPE_HEAD = { INVSLOT_HEAD },
    INVTYPE_NECK = { INVSLOT_NECK },
    INVTYPE_SHOULDER = { INVSLOT_SHOULDER },
    INVTYPE_CHEST = { INVSLOT_CHEST },
    INVTYPE_ROBE = { INVSLOT_CHEST },
    INVTYPE_WAIST = { INVSLOT_WAIST },
    INVTYPE_LEGS = { INVSLOT_LEGS },
    INVTYPE_FEET = { INVSLOT_FEET },
    INVTYPE_WRIST = { INVSLOT_WRIST },
    INVTYPE_HAND = { INVSLOT_HAND },
    INVTYPE_FINGER = { INVSLOT_FINGER1, INVSLOT_FINGER2 },
    INVTYPE_TRINKET = { INVSLOT_TRINKET1, INVSLOT_TRINKET2 },
    INVTYPE_CLOAK = { INVSLOT_BACK },
    INVTYPE_RANGED = { INVSLOT_RANGED },
    INVTYPE_RANGEDRIGHT = { INVSLOT_RANGED },
    INVTYPE_THROWN = { INVSLOT_RANGED },
    INVTYPE_RELIC = { INVSLOT_RANGED },
    INVTYPE_WEAPON = "oneHand",
    INVTYPE_WEAPONMAINHAND = "mainHand",
    INVTYPE_2HWEAPON = "twoHand",
    INVTYPE_WEAPONOFFHAND = "offHand",
    INVTYPE_SHIELD = "offHand",
    INVTYPE_HOLDABLE = "offHand",
}

-- Weapons whose damage per second counts as a ranged weapon's.
local RANGED = {
    INVTYPE_RANGED = true,
    INVTYPE_RANGEDRIGHT = true,
    INVTYPE_THROWN = true,
}

-- Off-hand items that aren't weapons.
local HELD = {
    INVTYPE_SHIELD = true,
    INVTYPE_HOLDABLE = true,
}

-- Item link -> score, for the current weights.
local scores = {}
-- Worn items, until the equipment changes: { [slot] = { link, equipLoc, score } },
-- and the sum of their scores.
local worn
local wornScore = 0
-- Items met before their data loaded: { [itemID] = true }.
local unloaded = {}
local refreshQueued = false

local function GetWeights()
    local _, classFile = UnitClass("player")
    return Weights:Get(classFile, Talents:GetTree())
end

-- The item's score, nil when its stats can't be read yet or the class is unknown.
local function Score(link, equipLoc)
    local score = scores[link]
    if score then
        return score
    end
    local weights = GetWeights()
    local stats = weights and C_Item.GetItemStats(link)
    if not stats then
        return nil
    end
    score = 0
    for key, value in pairs(stats) do
        local name = Weights.STATS[key]
        if name == "dps" and RANGED[equipLoc] then
            name = "rangedDps"
        end
        score = score + (name and weights[name] or 0) * value
    end
    scores[link] = score
    return score
end

local function GetWorn()
    if worn then
        return worn
    end
    worn, wornScore = {}, 0
    for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
        local link = GetInventoryItemLink("player", slot)
        if link then
            local equipLoc = select(4, C_Item.GetItemInfoInstant(link))
            local score = Score(link, equipLoc) or 0
            worn[slot] = { link = link, equipLoc = equipLoc, score = score }
            wornScore = wornScore + score
        end
    end
    return worn
end

-- The worn item of the slot as { link, score }, an empty slot as { score = 0 }.
local function Slot(slot)
    return GetWorn()[slot] or { score = 0 }
end

local function Weaker(a, b)
    return b.score < a.score and b or a
end

-- What an item of this equip location would replace: { link (nil for an empty
-- slot), score }, nil when it can't be worn as things are.
local function Compare(equipLoc)
    local compared = COMPARED[equipLoc]
    if type(compared) == "table" then
        local weakest = Slot(compared[1])
        for index = 2, #compared do
            weakest = Weaker(weakest, Slot(compared[index]))
        end
        return weakest
    end
    local mainHand, offHand = Slot(INVSLOT_MAINHAND), Slot(INVSLOT_OFFHAND)
    local twoHanded = mainHand.equipLoc == "INVTYPE_2HWEAPON"
    if compared == "twoHand" then
        return { link = mainHand.link or offHand.link, score = mainHand.score + offHand.score }
    elseif compared == "offHand" then
        if twoHanded or (equipLoc == "INVTYPE_WEAPONOFFHAND" and not CanDualWield()) then
            return nil
        end
        return offHand
    elseif twoHanded or compared == "mainHand" then
        return mainHand
    end
    -- A one-hand weapon.
    if CanDualWield() and not HELD[offHand.equipLoc] then
        return Weaker(mainHand, offHand)
    end
    return mainHand
end

-- Whether the item is one the character can't wear now but will at a higher
-- level: its level, else nil.
local function GetLaterLevel(itemID)
    local minLevel = select(5, C_Item.GetItemInfo(itemID))
    if minLevel and minLevel > UnitLevel("player") and not ns.Usability:IsWrongType(itemID) then
        return minLevel
    end
end

-- Whether the item (its ID or link) is a weapon or armor GetUpgrade weighs,
-- one worn in a slot it compares.
function Scoring:IsComparable(item)
    local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(item)
    return EQUIPMENT[classID] == true and COMPARED[equipLoc] ~= nil
end

-- Whether the item (its link) beats what the character wears (an item worn
-- never does): nil, or { gain = the score gained over what it would replace,
-- as a fraction of everything worn (nil while that scores nothing), level =
-- the level needed (an upgrade for later; nil when it can be worn now) }.
-- Nothing while the feature is off.
function Upgrades:GetUpgrade(link)
    if not self:IsActive() or not Scoring:IsComparable(link) then
        return nil
    end
    local itemID, _, _, equipLoc = C_Item.GetItemInfoInstant(link)
    if not C_Item.IsItemDataCachedByID(itemID) then
        unloaded[itemID] = true
        return nil
    end
    for _, item in pairs(GetWorn()) do
        if item.link == link then
            return nil
        end
    end
    local level
    if not C_PlayerInfo.CanUseItem(itemID) then
        level = self.db.later and GetLaterLevel(itemID)
        if not level then
            return nil
        end
    end
    local replaced = Compare(equipLoc)
    local score = replaced and Score(link, equipLoc)
    if not score or score <= replaced.score then
        return nil
    end
    return {
        gain = wornScore > 0 and (score - replaced.score) / wornScore or nil,
        level = level,
    }
end

-- Redraws the buttons next frame, once for all that changed in this one.
local function QueueRefresh()
    if not refreshQueued then
        refreshQueued = true
        C_Timer.After(0, function()
            refreshQueued = false
            if Upgrades:IsActive() then
                ns:RefreshItemButtons()
                Upgrades.Buttons:RedrawLinked()
            end
        end)
    end
end

local function OnTalentsChanged()
    Talents:Forget()
    scores, worn = {}, nil
    QueueRefresh()
end

local listener = ns:CreateEventListener({
    PLAYER_EQUIPMENT_CHANGED = function()
        worn = nil
        QueueRefresh()
    end,
    -- What the character can wear (by level, skills or dual wield).
    PLAYER_LEVEL_UP = QueueRefresh,
    PLAYER_LEVEL_CHANGED = QueueRefresh,
    SKILL_LINES_CHANGED = QueueRefresh,
    SPELLS_CHANGED = QueueRefresh,
    TRAIT_CONFIG_UPDATED = OnTalentsChanged,
    TRAIT_CONFIG_LIST_UPDATED = OnTalentsChanged,
    ACTIVE_TALENT_GROUP_CHANGED = OnTalentsChanged,
    GET_ITEM_INFO_RECEIVED = function(_, itemID)
        if unloaded[itemID] then
            unloaded[itemID] = nil
            QueueRefresh()
        end
    end,
})

-- What ns.Usability answers changed: an upgrade for later may not be one.
ns.Usability:AddListener(Upgrades, QueueRefresh)

function Scoring:Enable()
    listener:Start()
end

function Scoring:Disable()
    listener:Stop()
    Talents:Forget()
    scores, worn, unloaded = {}, nil, {}
end
