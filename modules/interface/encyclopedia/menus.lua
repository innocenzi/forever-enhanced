-- "Open in encyclopedia" in the item menu (Alt Right Click on a bag or bank
-- item, part "itemMenu") and in a quest's menu (part "questMenu"): Right Click
-- on it in the quest log beside the world map, in Blizzard's objective tracker,
-- or the quest details window's options. The window opens on that item or quest,
-- in its Encyclopedia tab.
--
-- The quest menus get the entry last, from menu modifiers installed once (the
-- tracker's addon need not be loaded yet), which do nothing while the part is
-- off. Blizzard calls them through its callback registry, so they leave its
-- map and quest log untainted. The quest log's menus are opened on a frame
-- holding the quest (its questID), the tracker's isn't: there the quest is the
-- block under the mouse, as for the recipe tracker's (professions.plans).

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local ItemMenu = {}
Encyclopedia.ItemMenu = ItemMenu

local QuestMenu = {}
Encyclopedia.QuestMenu = QuestMenu

local MENU_ORDER = 30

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
    menuOrder = MENU_ORDER,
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

-- Each quest menu's tag, and how it tells its quest.
local QUEST_MENUS = {
    MENU_QUEST_MAP_LOG_TITLE = OwnerQuest,
    MENU_QUEST_LOG_POPUP_DETAIL_FRAME = OwnerQuest,
    MENU_QUEST_OBJECTIVE_TRACKER = QuestUnderMouse,
}

local function Install()
    installed = true
    for tag, GetQuest in pairs(QUEST_MENUS) do
        Menu.ModifyMenu(tag, function(owner, rootDescription)
            if not Encyclopedia:IsPartActive("questMenu") then
                return
            end
            local questID = GetQuest(owner)
            if questID then
                rootDescription:CreateButton(ns.L["interface.encyclopedia.open"], function()
                    Encyclopedia:Open("quest", questID)
                end)
            end
        end)
    end
end

function QuestMenu:Enable()
    if not installed then
        Install()
    end
end

function QuestMenu:Disable() end
