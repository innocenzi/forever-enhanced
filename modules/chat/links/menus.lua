-- The Link to chat entries: in the item menu (core/itembuttons.lua), the
-- quest menus (core/questmenus.lua) and the profession window's recipe menu.
--
-- The recipe menu (Blizzard's code on the forever branch, unmeasured): Right
-- Click on a learned recipe of the profession window's list, crafting for
-- oneself, opens a menu tagged MENU_PROFESSIONS_RECIPE_LIST_FAVORITE on the
-- recipe's button, holding only (Un)Favorite. The button belongs to a tree
-- list: its GetElementData() is a node whose GetData() gives { recipeInfo }.
-- Blizzard links a recipe with C_TradeSkillUI.GetRecipeLink, as on Shift Click.

local _, ns = ...

local Links = ns:GetFeature("chat", "links")

local RECIPE_MENU = "MENU_PROFESSIONS_RECIPE_LIST_FAVORITE"

local function Title()
    return ns.L["chat.links.link"]
end

-- Items: under Open in encyclopedia. `guid`: the item the menu was opened on,
-- not linked if it has left `itemLocation` since.
ns:AddItemButtonHandler(Links, {
    menuOrder = 31,
    AddMenuEntries = function(rootDescription, itemLocation, guid)
        if guid then
            rootDescription:CreateButton(Title(), function()
                if ns.Containers:GetItemGUID(itemLocation) == guid then
                    ns:LinkInChat(C_Item.GetItemLink(itemLocation))
                end
            end)
        end
    end,
})

-- Quests: under Open in encyclopedia.
ns:AddQuestMenuHandler(Links, {
    menuOrder = 20,
    AddMenuEntries = function(menu, questID)
        menu:CreateButton(Title(), function()
            ns:LinkInChat(GetQuestLink(questID))
        end)
    end,
})

-- Recipes: first. Installed at file load, doing nothing while the feature is off.
Menu.ModifyMenu(RECIPE_MENU, function(owner, rootDescription)
    if not Links:IsActive() then
        return
    end
    local recipeID = owner:GetElementData():GetData().recipeInfo.recipeID
    local entry = MenuUtil.CreateButton(Title(), function()
        ns:LinkInChat(C_TradeSkillUI.GetRecipeLink(recipeID))
    end)
    rootDescription:Insert(entry, 1)
end)
