-- Equipment upgrades: the weapons and armor of the bags and bank (the saved
-- bank's too, through Upgrades:SetArrow) and the quest rewards that beat what
-- the character wears get Blizzard's own upgrade arrow (the green one of its
-- bag buttons), blue for those the character will equip once it reaches their
-- level. An item's worth is its stats weighed by what the character's class
-- values in the talent tree it follows, so a trade the class loses on (2
-- agility for 3 strength on a rogue) is no upgrade.
--
-- Files of this slice:
--   feature.lua  registration and lifecycle (this file)
--   locales.lua  strings
--   weights.lua  what each stat is worth, per class and talent tree
--   talents.lua  the talent tree the character follows
--   scoring.lua  which items are upgrades, over which worn item (Upgrades:GetUpgrade)
--   buttons.lua  the arrow drawn on item buttons
--   rewards.lua  the arrow on quest rewards
--   tooltip.lua  the tooltip line (part "tooltip")

local _, ns = ...

local Upgrades = ns:RegisterFeature("inventory", "upgrades", {
    page = "bags",
    order = 6,
    settings = {
        { key = "later", type = "toggle", default = true },
        { key = "tooltip", type = "toggle", default = true },
    },
})

-- An upgrade for later: its arrow and tooltip line.
Upgrades.LATER_COLOR = CreateColor(0.3, 0.65, 1)

-- The tooltip line's handler runs while this part does.
local tooltipPart = {
    Enable = function() end,
    Disable = function() end,
}

function Upgrades:OnEnable()
    self.Scoring:Enable()
    self:SyncPart("tooltip", tooltipPart)
    self.Rewards:Enable()
    ns:RefreshItemButtons()
    self.Buttons:RedrawLinked()
end

function Upgrades:OnDisable()
    self.Scoring:Disable()
    self.Buttons:Disable()
    self:SyncPart("tooltip", tooltipPart)
    ns:RefreshItemButtons()
end

function Upgrades:OnSettingChanged(key)
    self:SyncPart("tooltip", tooltipPart)
    if key == "later" then
        ns:RefreshItemButtons()
        self.Buttons:RedrawLinked()
    end
end

function Upgrades:GetStatusText()
    return ns.L["inventory.upgrades.weighedFor"]:format(self.Talents:GetName())
end
