-- "Open in encyclopedia" in the item menu (Alt Right Click on a bag or bank
-- item, part "itemMenu") and in the menu of a quest in Blizzard's objective
-- tracker (Right Click on its title, part "questMenu"): the window opens on
-- that item or quest.
--
-- The quest tracker's menu (Blizzard_ObjectiveTracker, which may load after
-- us) doesn't say which quest it is for: the quest is the block under the
-- mouse, as for the recipe tracker's (professions.plans). The entry goes last,
-- added by a menu modifier installed once, which does nothing while the part
-- is off.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local ItemMenu = {}
Encyclopedia.ItemMenu = ItemMenu

local QuestMenu = {}
Encyclopedia.QuestMenu = QuestMenu

local MENU_ORDER = 30
local TRACKER_ADDON = "Blizzard_ObjectiveTracker"
local QUEST_MENU_TAG = "MENU_QUEST_OBJECTIVE_TRACKER"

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

-- Quest tracker's menu ------------------------------------------------------------

local installed = false

-- A block of the quest tracker, keyed by quest ID (Forever has no campaigns,
-- the campaign tracker's other quest blocks).
local function IsQuestBlock(frame)
    local id = frame.id
    return type(id) == "number" and id > 0 and QuestObjectiveTracker:GetExistingBlock(id) == frame
end

-- The quest of the block under the mouse, or nil.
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

local function AddQuestMenuEntry(_, rootDescription)
    if not Encyclopedia:IsPartActive("questMenu") then
        return
    end
    local questID = QuestUnderMouse()
    if not questID then
        return
    end
    rootDescription:CreateButton(ns.L["interface.encyclopedia.open"], function()
        Encyclopedia:Open("quest", questID)
    end)
end

local function Install()
    installed = true
    Menu.ModifyMenu(QUEST_MENU_TAG, AddQuestMenuEntry)
end

local loadListener = ns:CreateEventListener({
    ADDON_LOADED = function(self, addonName)
        if addonName == TRACKER_ADDON then
            self:Stop()
            Install()
        end
    end,
})

function QuestMenu:Enable()
    if installed then
        return
    end
    if C_AddOns.IsAddOnLoaded(TRACKER_ADDON) then
        Install()
    else
        loadListener:Start()
    end
end

function QuestMenu:Disable()
    loadListener:Stop()
end
