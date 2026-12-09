-- The upgrade arrow, on the bags' and bank's item buttons (core/itembuttons.lua)
-- and on other buttons showing an item for this character (the saved bank's,
-- quest rewards: Upgrades:SetArrow). Blizzard's bag buttons have their own
-- (UpgradeIcon: the bags-greenarrow atlas at its size, OVERLAY sublevel 1, at
-- the top left corner), which Forever's code never shows (read on the
-- `forever` branch): ours is a texture of the button drawn like it, never
-- theirs. Like theirs, it lies under the junk coin and the destination marks,
-- drawn in the same corner on a frame above the button. An upgrade for later
-- is the same arrow, greyed then tinted blue.

local _, ns = ...

local Upgrades = ns:GetFeature("inventory", "upgrades")

local Buttons = {}
Upgrades.Buttons = Buttons

local ARROW_ATLAS = "bags-greenarrow"
local LATER_COLOR = Upgrades.LATER_COLOR

-- Per item button: our arrow. Weak keys.
local arrows = setmetatable({}, { __mode = "k" })
-- Per button of another feature's window: the link of the item it shows. Weak keys.
local linked = setmetatable({}, { __mode = "k" })

local function CreateArrow(button)
    local arrow = button:CreateTexture(nil, "OVERLAY", nil, 1)
    arrow:SetAtlas(ARROW_ATLAS, true)
    arrow:SetPoint("TOPLEFT")
    return arrow
end

-- Shows the arrow of `upgrade` (Upgrades:GetUpgrade) on the button, or hides it (nil).
local function Draw(button, upgrade)
    local arrow = arrows[button]
    if upgrade and not arrow then
        arrow = CreateArrow(button)
        arrows[button] = arrow
    end
    if not arrow then
        return
    end
    arrow:SetShown(upgrade ~= nil)
    if upgrade then
        local later = upgrade.level ~= nil
        arrow:SetDesaturated(later)
        if later then
            arrow:SetVertexColor(LATER_COLOR:GetRGB())
        else
            arrow:SetVertexColor(1, 1, 1)
        end
    end
end

-- For another feature's window showing this character's items: the button
-- shows the item of this link (nil: none, or another character's), and gets
-- its arrow, redrawn whenever upgrades change, while this feature is on.
function Upgrades:SetArrow(button, link)
    linked[button] = link
    Draw(button, link and self:GetUpgrade(link))
end

-- Draws the arrows of other features' windows again (none while off).
function Buttons:RedrawLinked()
    for button, link in pairs(linked) do
        Draw(button, Upgrades:GetUpgrade(link))
    end
end

function Buttons:Disable()
    for _, arrow in pairs(arrows) do
        arrow:Hide()
    end
end

ns:AddItemButtonHandler(Upgrades, {
    Update = function(button, itemLocation, guid)
        Draw(button, guid and Upgrades:GetUpgrade(C_Item.GetItemLink(itemLocation)))
    end,
})
