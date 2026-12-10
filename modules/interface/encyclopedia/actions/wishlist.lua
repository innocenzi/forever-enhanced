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

-- Whoever changed it, the button follows, and the beast's star on its page's portrait and on
-- the rows of the tab shown (the Pets tab's own: pets/tab.lua).
Wishlist:OnChange(function(npcID)
    Window:RefreshActions()
    local shown = Encyclopedia.Details:GetShown()
    if shown and shown.kind == "npc" and shown.id == npcID then
        Encyclopedia.Details:Redraw()
    end
    Window:Redraw("npc", npcID)
end)
