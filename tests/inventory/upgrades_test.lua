-- Equipment upgrades: the weapons and armor of the bags and bank that beat
-- what the character wears, by its class's and talents' stat weights, get
-- Blizzard's green upgrade arrow, blue for those above its level. The fake
-- bag starts as: G1 G2 - GJUNK, the first bank tab as: B1 - B2 -; the
-- character is a level 12 mage.

-- Makes `item` a piece of equipment of this equip location and stats (keyed
-- like C_Item.GetItemStats: agi = ITEM_MOD_AGILITY_SHORT, ...).
local STATS = {
    str = "ITEM_MOD_STRENGTH_SHORT",
    agi = "ITEM_MOD_AGILITY_SHORT",
    sta = "ITEM_MOD_STAMINA_SHORT",
    int = "ITEM_MOD_INTELLECT_SHORT",
    spi = "ITEM_MOD_SPIRIT_SHORT",
    armor = "RESISTANCE0_NAME",
    dps = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
    sp = "ITEM_MOD_SPELL_POWER_SHORT",
}

local function Gear(world, item, equipLoc, stats)
    local weapon = equipLoc:find("WEAPON") or equipLoc:find("RANGED")
    world.itemClasses[item] = weapon and Enum.ItemClass.Weapon or Enum.ItemClass.Armor
    world.itemTypes[item] = { weapon and "Weapon" or "Armor", "", equipLoc }
    local itemStats = {}
    for name, value in pairs(stats) do
        itemStats[STATS[name]] = value
    end
    world.itemStats[item] = itemStats
end

-- Puts a piece of equipment on in `slot`, with no event (before the bags draw).
local function Wear(world, slot, item, equipLoc, stats)
    Gear(world, item, equipLoc, stats)
    world.equipped[slot] = item
end

-- The arrow on the button: "green", "blue" or nil.
local function Arrow(world, button)
    for _, texture in ipairs(world.textures) do
        if texture.owner == button and texture.shown and texture.atlas == "bags-greenarrow" then
            return texture.desaturated and "blue" or "green"
        end
    end
    return nil
end

-- The slots of `buttons` showing an arrow: "1 2" (blue ones as "2b").
local function Arrows(world, buttons)
    local slots = {}
    for slot, button in ipairs(buttons or world.buttons) do
        local arrow = Arrow(world, button)
        if arrow then
            table.insert(slots, slot .. (arrow == "blue" and "b" or ""))
        end
    end
    return table.concat(slots, " ")
end

local function Rogue(world)
    world.player.class = "ROGUE"
    world.player.level = 40
end

test("on by default: marks what beats the worn item of its slot, by the class's stats", function(world)
    Rogue(world)
    Wear(world, INVSLOT_FEET, "WORN", "INVTYPE_FEET", { agi = 10 })
    Gear(world, "G1", "INVTYPE_FEET", { agi = 11 })
    Gear(world, "G2", "INVTYPE_FEET", { agi = 8, str = 3 })
    world:BagsChanged(0)
    equal(Arrows(world), "1", "one more agility is better; 2 agility for 3 strength isn't, for a rogue")
end)

test("an empty slot takes any item with stats", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_HEAD", { armor = 20 })
    Gear(world, "G2", "INVTYPE_HEAD", {})
    world:BagsChanged(0)
    equal(Arrows(world), "1", "armor alone counts, nothing doesn't")
end)

test("leaves alone what isn't equipment, and what can't be worn", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 5 })
    world.unusableItems.G1 = true
    world.itemStats.G2 = { ITEM_MOD_AGILITY_SHORT = 5 }
    world.itemTypes.G2 = { "Armor", "", "INVTYPE_TABARD" }
    world.itemClasses.G2 = Enum.ItemClass.Armor
    world:BagsChanged(0)
    equal(Arrows(world), "", "the wrong type, a tabard")
end)

test("the tree with the most points decides what is worth most", function(world)
    world.player.class = "DRUID"
    world.player.level = 40
    Wear(world, INVSLOT_CHEST, "WORN", "INVTYPE_CHEST", { int = 10 })
    Gear(world, "G1", "INVTYPE_CHEST", { agi = 6, str = 6 })
    world:BagsChanged(0)
    equal(Arrows(world), "1", "no points: Feral, the druid's usual tree")

    world:SpendTreePoints({ 0, 0, 20 })
    world:NextFrame()
    equal(Arrows(world), "", "Restoration")

    world:SwitchSpec({ 0, 25, 3 })
    world:NextFrame()
    equal(Arrows(world), "1", "the other spec, Feral")
end)

test("rings and trinkets compare with the weaker worn", function(world)
    Rogue(world)
    Wear(world, INVSLOT_FINGER1, "STRONG", "INVTYPE_FINGER", { agi = 10 })
    Wear(world, INVSLOT_FINGER2, "WEAK", "INVTYPE_FINGER", { agi = 4 })
    Gear(world, "G1", "INVTYPE_FINGER", { agi = 6 })
    Gear(world, "G2", "INVTYPE_FINGER", { agi = 3 })
    world:BagsChanged(0)
    equal(Arrows(world), "1", "beats the weaker ring alone")
end)

test("a two-hander compares with both hands, a one-hander with the hand it replaces", function(world)
    world.player.class = "WARRIOR"
    world.player.level = 40
    Wear(world, INVSLOT_MAINHAND, "MAIN", "INVTYPE_WEAPON", { dps = 10 })
    Wear(world, INVSLOT_OFFHAND, "SHIELD", "INVTYPE_SHIELD", { sta = 20, armor = 500 })
    Gear(world, "G1", "INVTYPE_2HWEAPON", { dps = 11 })
    Gear(world, "G2", "INVTYPE_2HWEAPON", { dps = 20 })
    Gear(world, "GJUNK", "INVTYPE_WEAPON", { dps = 11 })
    world:BagsChanged(0)
    equal(Arrows(world), "2 4", "the two-hander beating sword and shield, the better sword")

    world:Equip(INVSLOT_MAINHAND, "G2")
    world:Equip(INVSLOT_OFFHAND, nil)
    world.bags[0][2] = nil
    world:NextFrame()
    world:BagsChanged(0)
    equal(Arrows(world), "", "the sword is no match for the two-hander worn")
end)

test("a character who can dual wield compares a one-hander with the weaker hand", function(world)
    Rogue(world)
    world.canDualWield = true
    Wear(world, INVSLOT_MAINHAND, "MAIN", "INVTYPE_WEAPON", { dps = 30 })
    Wear(world, INVSLOT_OFFHAND, "OFF", "INVTYPE_WEAPON", { dps = 20 })
    Gear(world, "G1", "INVTYPE_WEAPON", { dps = 25 })
    Gear(world, "G2", "INVTYPE_WEAPONOFFHAND", { dps = 22 })
    world:BagsChanged(0)
    equal(Arrows(world), "1 2", "better than the off hand")

    world.canDualWield = false
    world:Fire("SPELLS_CHANGED")
    world:NextFrame()
    equal(Arrows(world), "", "without dual wield")
end)

test("an upgrade above the character's level is blue, and can be left out", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 20 })
    world.itemMinLevels.G1 = 45
    world:BagsChanged(0)
    equal(Arrows(world), "1b", "for level 45")

    world:LevelUp(45)
    world:NextFrame()
    equal(Arrows(world), "1", "level reached")

    world:LevelUp(46)
    world.itemMinLevels.G1 = 50
    world:NextFrame()
    world:Setting("inventory.upgrades.later"):SetValue(false)
    equal(Arrows(world), "", "left out")
end)

test("an item of the wrong type is no upgrade for later", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 20 })
    world.itemMinLevels.G1 = 45
    world.itemTooltipLines.G1 = {
        {
            type = Enum.TooltipDataLineType.EquipSlot,
            leftText = "Feet",
            rightText = "Plate",
            leftColor = CreateColor(1, 1, 1),
            rightColor = CreateColor(1, 0.125, 0.125),
        },
    }
    world:BagsChanged(0)
    equal(Arrows(world), "", "plate on a rogue")
end)

test("putting on an item redraws the arrows", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 5 })
    world:BagsChanged(0)
    equal(Arrows(world), "1", "over nothing")

    Gear(world, "WORN", "INVTYPE_FEET", { agi = 6 })
    world:Equip(INVSLOT_FEET, "WORN")
    equal(Arrows(world), "1", "redrawn next frame")
    world:NextFrame()
    equal(Arrows(world), "", "worse than the boots now worn")
end)

test("marks the bank's items", function(world)
    Rogue(world)
    Gear(world, "B2", "INVTYPE_FEET", { agi = 5 })
    world:OpenBank()
    equal(Arrows(world, world.bankButtons), "3", "bank")
end)

test("an item whose data hasn't loaded is marked once it has", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 5 })
    world.unloadedItems.G1 = true
    world:BagsChanged(0)
    equal(Arrows(world), "", "not loaded")

    world:LoadItem("G1")
    world:NextFrame()
    equal(Arrows(world), "1", "loaded")
end)

-- The tooltip's upgrade line (the one starting with "Upgrade"), or nil.
local function UpgradeLine(world, lines)
    local word = world.L["inventory.upgrades.line"]
    for _, line in ipairs(lines) do
        if line:sub(1, #word) == word then
            return line
        end
    end
    return nil
end

test("while Shift is held, the tooltip says an item is an upgrade and how much it adds to what is worn", function(world)
    local L = world.L
    Rogue(world)
    Wear(world, INVSLOT_FEET, "BOOTS", "INVTYPE_FEET", { agi = 10 })
    Wear(world, INVSLOT_FINGER1, "RING", "INVTYPE_FINGER", { agi = 10 })
    Gear(world, "G1", "INVTYPE_FEET", { agi = 12 })
    Gear(world, "G2", "INVTYPE_HEAD", { agi = 12 })
    Gear(world, "GJUNK", "INVTYPE_FEET", { agi = 12 })
    world.itemMinLevels.G2 = 45
    world.itemMinLevels.GJUNK = 45
    local function Line(guid)
        return UpgradeLine(world, world:ItemTooltip({ guid = guid, id = guid }))
    end
    equal(Line("G1"), nil, "nothing without Shift, the arrow says it")

    world.shift = true
    equal(Line("G1"), L["inventory.upgrades.line.gain"]:format(10), "2 agility over the 20 worn")
    equal(Line("GJUNK"), L["inventory.upgrades.line.later.gain"]:format(45, 10), "boots for later")
    equal(Line("G2"), L["inventory.upgrades.line.later.gain"]:format(45, 60), "on an empty slot, all 12")

    world:Setting("inventory.upgrades.tooltip"):SetValue(false)
    equal(Line("G1"), nil, "off")
end)

test("the gain is measured against everything worn, never one weak item", function(world)
    local L = world.L
    world.player.class = "HUNTER"
    Wear(world, INVSLOT_CHEST, "TUNIC", "INVTYPE_CHEST", { armor = 33 })
    Gear(world, "G1", "INVTYPE_ROBE", { armor = 19, sta = 1 })
    world.shift = true
    local function Line()
        return UpgradeLine(world, world:ItemTooltip({ guid = "G1", id = "G1" }))
    end
    equal(Line(), L["inventory.upgrades.line.gain"]:format(64), "the tunic alone worn")

    Gear(world, "BOW", "INVTYPE_RANGED", { dps = 3.5 })
    world:Equip(INVSLOT_RANGED, "BOW")
    equal(Line(), L["inventory.upgrades.line.gain"]:format(1), "next to a bow")

    world:Equip(INVSLOT_CHEST, nil)
    world:Equip(INVSLOT_RANGED, nil)
    equal(Line(), L["inventory.upgrades.line"], "nothing worn to measure against")
end)

test("rebuilds an equipment tooltip nothing else rebuilds when Shift changes", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 5 })
    world:ShowItemOn(ItemRefTooltip, { id = "G1" }, nil)
    world:SetShift(true)
    equal(ItemRefTooltip.refreshes, 1, "equipment")

    world:ShowItemOn(ItemRefTooltip, { id = "B2" }, nil)
    world:SetShift(false)
    equal(ItemRefTooltip.refreshes, 1, "not equipment")
end)

test("names the tree the stats are weighed for", function(world)
    world.player.class = "DRUID"
    world:SpendTreePoints({ 11, 0, 0 })
    local Upgrades = ForeverEnhanced:GetFeature("inventory", "upgrades")
    equal(Upgrades:GetStatusText(), world.L["inventory.upgrades.weighedFor"]:format("Tree 1"), "Balance")
end)

test("turning it off removes the arrows", function(world)
    Rogue(world)
    Gear(world, "G1", "INVTYPE_FEET", { agi = 5 })
    world:BagsChanged(0)
    world:Setting("inventory.upgrades.enabled"):SetValue(false)
    equal(Arrows(world), "", "off")

    world:Setting("inventory.upgrades.enabled"):SetValue(true)
    equal(Arrows(world), "1", "on again")
end)

local function Link(item)
    return "|cffffffff|Hitem:" .. item .. "|h[" .. item .. "]|h|r"
end

test("tooltips set from a link get the line too, never a worn item's", function(world)
    Rogue(world)
    Wear(world, INVSLOT_FINGER1, "RING1", "INVTYPE_FINGER", { agi = 10 })
    Wear(world, INVSLOT_FINGER2, "RING2", "INVTYPE_FINGER", { agi = 4 })
    Gear(world, "REWARD", "INVTYPE_FINGER", { agi = 6 })
    local function Line(item)
        return UpgradeLine(world, world:ItemTooltip({ id = item, link = Link(item) }))
    end
    equal(Line("REWARD"), nil, "without Shift")
    world.shift = true
    equal(Line("REWARD"), world.L["inventory.upgrades.line.gain"]:format(14), "over the weaker ring, of 14")
    equal(Line("RING1"), nil, "the better ring worn")
end)

-- Saves the bank (the fake one holds B1 - B2 - in its first tab), then opens the saved bank.
local function OpenSavedBank(world)
    world:OpenBank()
    world:NextFrame()
    world:CloseBank()
    world:OpenBags()
    world:ClickSideTab(world:BankSideTab())
end

-- The saved bank's slots showing an arrow: "3".
local function SavedArrows(world)
    local slots = {}
    for index = 1, 8 do
        local button = world:SavedBankButton(index)
        if button and Arrow(world, button) then
            table.insert(slots, index)
        end
    end
    return table.concat(slots, " ")
end

test("marks this character's saved bank, not an alt's", function(world)
    Rogue(world)
    Gear(world, "B2", "INVTYPE_FEET", { agi = 5 })
    OpenSavedBank(world)
    equal(SavedArrows(world), "3", "saved boots")

    Gear(world, "WORN", "INVTYPE_FEET", { agi = 6 })
    world:Equip(INVSLOT_FEET, "WORN")
    world:NextFrame()
    equal(SavedArrows(world), "", "better boots worn")

    world:Equip(INVSLOT_FEET, nil)
    world:NextFrame()
    equal(SavedArrows(world), "3", "taken off")

    world:Setting("inventory.upgrades.enabled"):SetValue(false)
    equal(SavedArrows(world), "", "off")
    world:Setting("inventory.upgrades.enabled"):SetValue(true)
    equal(SavedArrows(world), "3", "on again")

    local store = world.ns:GetFeature("inventory", "bank"):GetAccountStore()
    store.characters["Player-1-00000002"] = {
        name = "Alt",
        class = "WARRIOR",
        tabs = { { size = 4, items = { nil, nil, { link = Link("B2"), icon = "B2", count = 1, name = "B2" } } } },
        bags = {},
    }
    world.ns:GetFeature("inventory", "bank").View:Select("Player-1-00000002")
    equal(SavedArrows(world), "", "an alt's boots")
end)

-- The quest window's reward buttons showing an arrow: "1 3".
local function RewardArrows(world)
    return Arrows(world, QuestInfoRewardsFrame.RewardButtons)
end

test("marks the quest rewards that are upgrades, to turn in and before accepting", function(world)
    Rogue(world)
    Wear(world, INVSLOT_FEET, "WORN", "INVTYPE_FEET", { agi = 10 })
    Gear(world, "BETTER", "INVTYPE_FEET", { agi = 11 })
    Gear(world, "WORSE", "INVTYPE_FEET", { agi = 5 })
    Gear(world, "RING", "INVTYPE_FINGER", { agi = 3 })
    world:ShowQuestReward({ questID = 1, title = "Boots", choice = { "BETTER", "WORSE" }, reward = { "RING" } })
    equal(RewardArrows(world), "1 3", "the better boots to choose, a ring for an empty finger")
    world:CloseQuestFrame()

    world:ShowQuestDetail({ questID = 2, title = "More boots", choice = { { currency = 1 }, "WORSE", "BETTER" } })
    equal(RewardArrows(world), "3", "the buttons laid out again, a currency among them")
end)

test("marks the rewards of a quest in the log's details window", function(world)
    Rogue(world)
    Gear(world, "BOOTS", "INVTYPE_FEET", { agi = 5 })
    world:AcceptQuest({ questID = 1, title = "Boots", objectives = {}, choice = { "BOOTS" } })
    world:ShowQuestLogDetails(1)
    equal(RewardArrows(world), "1", "boots for bare feet")
end)

test("a quest reward is marked once its data has loaded, and not while off", function(world)
    Rogue(world)
    Gear(world, "BOOTS", "INVTYPE_FEET", { agi = 5 })
    world.unloadedItems.BOOTS = true
    world:ShowQuestReward({ questID = 1, title = "Boots", choice = { "BOOTS" } })
    equal(RewardArrows(world), "", "not loaded")

    world:LoadItem("BOOTS")
    world:NextFrame()
    equal(RewardArrows(world), "1", "loaded")

    world:Setting("inventory.upgrades.enabled"):SetValue(false)
    equal(RewardArrows(world), "", "off")
    world:Setting("inventory.upgrades.enabled"):SetValue(true)
    equal(RewardArrows(world), "1", "on again")
end)
