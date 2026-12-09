-- "Open in encyclopedia" in the item menu (Alt Right Click on a bag or bank
-- item, part "itemMenu") and in a quest's menu (part "questMenu", first at its
-- top: core/questmenus.lua): Right Click on it in the quest log beside the
-- world map, in Blizzard's objective tracker, or the quest details window's
-- options. The window opens on that item or quest, in its Encyclopedia tab.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local ItemMenu = {}
Encyclopedia.ItemMenu = ItemMenu

local QuestMenu = {}
Encyclopedia.QuestMenu = QuestMenu

-- Item menu ---------------------------------------------------------------------

-- `guid`: the item the menu was opened on, ignored if it has left `itemLocation` since.
local function OpenItem(itemLocation, guid)
    if ns.Containers:GetItemGUID(itemLocation) ~= guid then
        return
    end
    Encyclopedia:Open("item", C_Item.GetItemID(itemLocation))
end

ns:AddItemButtonHandler(Encyclopedia, {
    part = "itemMenu",
    menuOrder = 30,
    AddMenuEntries = function(rootDescription, itemLocation, guid)
        if guid then
            rootDescription:CreateButton(ns.L["interface.encyclopedia.open"], function()
                OpenItem(itemLocation, guid)
            end)
        end
    end,
})

-- The click shield takes Alt clicks only while some feature adds menu entries.
function ItemMenu:Enable()
    ns:RefreshItemButtons()
end

function ItemMenu:Disable()
    ns:RefreshItemButtons()
end

-- Quest menus ---------------------------------------------------------------------

ns:AddQuestMenuHandler(Encyclopedia, {
    part = "questMenu",
    menuOrder = 10,
    AddMenuEntries = function(menu, questID)
        menu:CreateButton(ns.L["interface.encyclopedia.open"], function()
            Encyclopedia:Open("quest", questID)
        end)
    end,
})

-- Core adds the entry while the part runs.
function QuestMenu:Enable() end

function QuestMenu:Disable() end
