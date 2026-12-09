-- Link to chat (chat.links): the entry in the menus of items, quests and
-- recipes, and the link waiting for the chat box when it's closed
-- (core/chatlinks.lua).

local QUEST_ID = 1
local QUEST_TITLE = "Wanted: Hogger"
local RECIPE = { recipeID = 2329, learned = true }

local function Title(world)
    return world.L["chat.links.link"]
end

-- The texts of a menu's entries, in order.
local function Texts(menu)
    local texts = {}
    for _, entry in ipairs(menu) do
        table.insert(texts, entry.text or entry.kind)
    end
    return table.concat(texts, " / ")
end

local function UseQuest(world)
    world.questLog = { { questID = QUEST_ID, title = QUEST_TITLE } }
end

test("the item menu links the item under Open in encyclopedia", function(world)
    local menu = assert(world:AltRightClick(1), "item menu opened")
    local open = world.L["interface.encyclopedia.open"]
    local index
    for i, entry in ipairs(menu) do
        if entry.text == open then
            index = i
        end
    end
    expect(index, "Open in encyclopedia listed")
    equal(menu[index + 1].text, Title(world), "right under it")

    world.chatBoxOpen = true
    world:ClickMenuEntry(menu[index + 1])
    equal(world.chatLinks[1], C_Item.GetItemLink(ItemLocation:CreateFromBagAndSlot(0, 1)), "linked at once")
end)

test("with the chat box closed, the link waits for it to open", function(world)
    world:ClickMenuEntry(world:MenuEntry(world:AltRightClick(1), Title(world)))
    local link = C_Item.GetItemLink(ItemLocation:CreateFromBagAndSlot(0, 1))
    equal(#world.chatLinks, 0, "nothing linked yet")
    equal(#world.warnings, 0, "no notice")

    world:OpenChat()
    world:NextFrame()
    world:NextFrame()
    equal(world.chatLinks[1], link, "linked once the box set its text")
    equal(#world.chatLinks, 1, "once")

    world.chatBoxOpen = false
    world:OpenChat()
    world:NextFrame()
    world:NextFrame()
    equal(#world.chatLinks, 0, "not again the next time chat opens")
end)

test("a link waiting too long is dropped", function(world)
    world:ClickMenuEntry(world:MenuEntry(world:AltRightClick(1), Title(world)))
    world:Elapse(20)
    world:OpenChat()
    world:NextFrame()
    world:NextFrame()
    equal(#world.chatLinks, 0, "not linked")
end)

test("a quest's menus get Open in encyclopedia, then Link to chat, at the top", function(world)
    UseQuest(world)
    local open, link = world.L["interface.encyclopedia.open"], Title(world)
    equal(
        Texts(world:OpenQuestTrackerMenu(QUEST_ID)),
        QUEST_TITLE .. " / " .. open .. " / " .. link .. " / Abandon",
        "the tracker's, under its title"
    )
    equal(Texts(world:OpenQuestLogMenu(QUEST_ID)), open .. " / " .. link .. " / Abandon", "the log's")
    equal(Texts(world:OpenQuestLogMenu(QUEST_ID, true)), open .. " / " .. link .. " / Abandon", "the details window's")

    world:Setting("interface.encyclopedia.questMenu"):SetValue(false)
    equal(
        Texts(world:OpenQuestTrackerMenu(QUEST_ID)),
        QUEST_TITLE .. " / " .. link .. " / Abandon",
        "first without the encyclopedia's"
    )

    world.chatBoxOpen = true
    world:ClickMenuEntry(world:MenuEntry(world:OpenQuestLogMenu(QUEST_ID), link))
    equal(world.chatLinks[1], GetQuestLink(QUEST_ID), "the quest linked")
end)

test("the recipe list's menu links the recipe first", function(world)
    world.recipeNames[RECIPE.recipeID] = "Elixir of Agility"
    local menu = world:OpenRecipeListMenu(RECIPE)
    equal(Texts(menu), Title(world) .. " / " .. BATTLE_PET_FAVORITE, "first, above Favorite")

    world.chatBoxOpen = true
    world:ClickMenuEntry(menu[1])
    equal(world.chatLinks[1], C_TradeSkillUI.GetRecipeLink(RECIPE.recipeID), "the recipe linked")
end)

test("no entry while the feature is off", function(world)
    UseQuest(world)
    world:Setting("chat.links.enabled"):SetValue(false)
    expect(not world:MenuEntry(world:AltRightClick(1) or {}, Title(world)), "none in the item menu")
    expect(not world:MenuEntry(world:OpenQuestTrackerMenu(QUEST_ID), Title(world)), "none in the tracker's")
    expect(not world:MenuEntry(world:OpenQuestLogMenu(QUEST_ID), Title(world)), "none in the log's")
    equal(Texts(world:OpenRecipeListMenu(RECIPE)), BATTLE_PET_FAVORITE, "none in the recipe's")
end)
