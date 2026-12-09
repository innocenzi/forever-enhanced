-- Item buttons (core/itembuttons.lua): the red tint of the equipment the
-- character can't equip, the merchant's (MerchantFrame_UpdateMerchantInfo
-- colors the icon of an unusable item 0.9, 0, 0).
--
-- Blizzard's bags set the icon's own color at every redraw (UpdateCooldown:
-- white, or grey on cooldown), so the tint is a texture of ours multiplying
-- what is under it (never the icon's vertex color). It is a texture of the
-- button itself, right above its icon (BORDER, as the icon, sublevel 1), not
-- a frame laid over the button: that would redden the quality border, the
-- junk coin and every mark too. Where this comes from: usability.lua.

local _, ns = ...

local Unusable = ns:GetFeature("inventory", "unusable")
local Usability = ns.Usability

local Buttons = {}
Unusable.Buttons = Buttons

local TINT = CreateColor(0.9, 0, 0)
local TINT_LAYER, TINT_SUBLEVEL = "BORDER", 1

-- Per Blizzard item button: our tint. Weak keys.
local tints = setmetatable({}, { __mode = "k" })

local function CreateTint(button)
    local tint = button:CreateTexture(nil, TINT_LAYER, nil, TINT_SUBLEVEL)
    tint:SetAllPoints()
    tint:SetColorTexture(TINT:GetRGB())
    tint:SetBlendMode("MOD")
    return tint
end

function Buttons:Disable()
    for _, tint in pairs(tints) do
        tint:Hide()
    end
end

ns:AddItemButtonHandler(Unusable, {
    Update = function(button, itemLocation, guid)
        local shown = guid ~= nil and Usability:IsWrongType(C_Item.GetItemID(itemLocation))
        local tint = tints[button]
        if shown and not tint then
            tint = CreateTint(button)
            tints[button] = tint
        end
        if tint then
            tint:SetShown(shown)
        end
    end,
})

ns.Usability:AddListener(Unusable, function()
    ns:RefreshItemButtons()
end)
