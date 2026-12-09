-- Quest menus: features add entries at the top of a quest's Right Click menu
-- (under its title, above Blizzard's entries) through handlers registered
-- here, like the item menu's (itembuttons.lua):
--   ns:AddQuestMenuHandler(feature, { part, menuOrder, AddMenuEntries(menu, questID) })
--   part            the feature's part (toggle key) the handler belongs to:
--                   it runs only while that part does
--   menuOrder       where its entries go (required, unique): lower first.
--                   Taken: 10 open in encyclopedia, 20 link to chat.
--   AddMenuEntries  adds them with menu:CreateButton(text, callback)
--
-- The menus: Right Click on a quest in the quest log beside the world map, in
-- Blizzard's objective tracker, or the quest details window's options. Their
-- modifiers are installed once, with the first handler (the tracker's addon
-- need not be loaded yet), and do nothing while no handler runs. Blizzard calls
-- them through its callback registry, so they leave its map and quest log
-- untainted. The quest log's menus are opened on a frame holding the quest (its
-- questID; the log's title menu also opens on the map pin, without one), the
-- tracker's isn't: there the quest is the block under the mouse, as for the
-- recipe tracker's (professions.plans), and its menu starts with the quest's
-- title (Blizzard's code on the forever branch).

local _, ns = ...

-- { feature, handler }, by menuOrder.
local handlers = {}
local installed = false

-- A block of the quest tracker, keyed by quest ID (Forever has no campaigns,
-- the campaign tracker's other quest blocks).
local function IsQuestBlock(frame)
    local id = frame.id
    return type(id) == "number" and id > 0 and QuestObjectiveTracker:GetExistingBlock(id) == frame
end

-- The quest of the tracker's block under the mouse, or nil.
local function QuestUnderMouse()
    for _, focus in ipairs(GetMouseFoci()) do
        local frame = focus
        while frame do
            if IsQuestBlock(frame) then
                return frame.id
            end
            frame = frame:GetParent()
        end
    end
end

-- The quest of the frame a quest log menu was opened on: a title of the log,
-- or the quest details window.
local function OwnerQuest(owner)
    local questID = owner and owner.questID
    return type(questID) == "number" and questID > 0 and questID or nil
end

-- Each quest menu's tag: how it tells its quest, and where its entries start
-- (after the title).
local QUEST_MENUS = {
    MENU_QUEST_MAP_LOG_TITLE = { GetQuest = OwnerQuest, top = 1 },
    MENU_QUEST_LOG_POPUP_DETAIL_FRAME = { GetQuest = OwnerQuest, top = 1 },
    MENU_QUEST_OBJECTIVE_TRACKER = { GetQuest = QuestUnderMouse, top = 2 },
}

-- What handlers add entries to: each new entry goes after the last one added.
local Inserter = {}
Inserter.__index = Inserter

function Inserter:CreateButton(text, callback)
    local description = MenuUtil.CreateButton(text, callback)
    self.rootDescription:Insert(description, self.index)
    self.index = self.index + 1
    return description
end

-- Entries go at the top, each handler's after the previous one's.
local function ModifyMenu(menu, owner, rootDescription)
    local questID, inserter
    for _, entry in ipairs(handlers) do
        if entry.feature:IsHandlerActive(entry.handler.part) then
            questID = questID or menu.GetQuest(owner)
            if not questID then
                return
            end
            inserter = inserter or setmetatable({ rootDescription = rootDescription, index = menu.top }, Inserter)
            -- An error is reported, and the other handlers still add theirs.
            securecallfunction(entry.handler.AddMenuEntries, inserter, questID)
        end
    end
end

local function Install()
    installed = true
    for tag, menu in pairs(QUEST_MENUS) do
        Menu.ModifyMenu(tag, function(owner, rootDescription)
            ModifyMenu(menu, owner, rootDescription)
        end)
    end
end

function ns:AddQuestMenuHandler(feature, handler)
    assert(type(handler.menuOrder) == "number", "a quest menu handler needs a menuOrder")
    for _, other in ipairs(handlers) do
        assert(other.handler.menuOrder ~= handler.menuOrder, "menuOrder taken: " .. handler.menuOrder)
    end
    table.insert(handlers, { feature = feature, handler = handler })
    table.sort(handlers, function(a, b)
        return a.handler.menuOrder < b.handler.menuOrder
    end)
    if not installed then
        Install()
    end
end
