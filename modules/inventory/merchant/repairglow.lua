-- The "repairGlow" part: the merchant's Repair All button glows while an
-- equipped item's durability is at or under the player's threshold.
--
-- The glow is a child of the button, so it hides with it: Blizzard hides the
-- repair buttons at merchants who can't repair and on the buyback tab. It keeps
-- glowing on a disabled button (not enough money): the gear is still damaged.

local _, ns = ...

local Merchant = ns:GetFeature("inventory", "merchant")

local RepairGlow = {}
Merchant.RepairGlow = RepairGlow

local GLOW_ATLAS = "bags-glow-orange"

-- Our glow on MerchantRepairAllButton (ns:CreatePulsingGlow), once first shown.
local glow

local function ShowGlow(shown)
    if shown and not glow then
        glow = ns:CreatePulsingGlow(MerchantRepairAllButton, GLOW_ATLAS)
    end
    if glow then
        glow:SetShown(shown)
    end
end

-- Whether an equipped item's durability is at or under the threshold.
local function IsWorn()
    local threshold = Merchant:GetSetting("repairGlowThreshold") / 100
    for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
        local current, maximum = GetInventoryItemDurability(slot)
        if current and maximum and maximum > 0 and current / maximum <= threshold then
            return true
        end
    end
    return false
end

function RepairGlow:Refresh()
    ShowGlow(Merchant:IsPartActive("repairGlow") and IsWorn())
end

local listener = ns:CreateEventListener({
    MERCHANT_SHOW = function()
        RepairGlow:Refresh()
    end,
    -- Items wear out or get repaired.
    UPDATE_INVENTORY_DURABILITY = function()
        RepairGlow:Refresh()
    end,
    PLAYER_EQUIPMENT_CHANGED = function()
        RepairGlow:Refresh()
    end,
})

function RepairGlow:Enable()
    listener:Start()
    self:Refresh()
end

function RepairGlow:Disable()
    listener:Stop()
    self:Refresh()
end
