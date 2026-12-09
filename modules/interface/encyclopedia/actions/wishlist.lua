-- Add to wishlist, or Remove from wishlist, under a tameable beast's page in every tab (an
-- entry action, window.lua), on hunters only: the beast added to the hunter's wishlist
-- (pets/wishlist.lua) or removed from it, its rows starred or not.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Window = Encyclopedia.Window
local Wishlist = Encyclopedia.Wishlist

local WishlistAction = { id = "wishlist", order = 3 }

function WishlistAction:text(record)
    if record and Wishlist:IsWished(record.id) then
        return L["interface.encyclopedia.wishlist.remove"]
    end
    return L["interface.encyclopedia.wishlist.add"]
end

function WishlistAction:IsShown(record)
    return Wishlist:CanWish(record)
end

function WishlistAction:OnClick(record)
    Wishlist:Toggle(record)
end

Window:RegisterAction(WishlistAction)

-- Whoever changed it, the button follows (the Pets tab's rows: pets/tab.lua).
Wishlist:OnChange(function()
    Window:RefreshActions()
end)
