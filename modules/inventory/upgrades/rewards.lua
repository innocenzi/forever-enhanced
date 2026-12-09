-- The upgrade arrow on quest rewards: the quest window's, when the NPC offers
-- a quest or the player turns it in, and the quest log's details window
-- (QuestLogPopupDetailFrame). Read in Blizzard's QuestInfo.lua (mainline, on
-- the `forever` branch; seen working in game at a turn-in): QuestInfo_Display lays a template's
-- elements out, its rewards on QuestInfoFrame.rewardsFrame.RewardButtons, each
-- with its `type` ("choice" or "reward"), `objectType` ("item", "currency",
-- ...) and its index among the quest's items of that type as its ID, unused
-- buttons hidden; QuestInfoFrame.questLog says whether they are the quest
-- log's (GetQuestLogItemLink) or the NPC's (GetQuestItemLink). The templates
-- hold QuestInfo_ShowRewards itself, so a hook on it would never run: ours is
-- on QuestInfo_Display. The world map's quest details have rewards of their own
-- (MapQuestInfoRewardsFrame), left alone: see AGENTS.md on the map.

local _, ns = ...

local Upgrades = ns:GetFeature("inventory", "upgrades")

local Rewards = {}
Upgrades.Rewards = Rewards

local hooked = false

-- The link of the item a reward button shows, nil for anything else.
local function GetLink(button)
    if not button:IsShown() or button.objectType ~= "item" then
        return nil
    end
    if QuestInfoFrame.questLog then
        return GetQuestLogItemLink(button.type, button:GetID())
    end
    return GetQuestItemLink(button.type, button:GetID())
end

local function Update()
    if not Upgrades:IsActive() or QuestInfoFrame.rewardsFrame ~= QuestInfoRewardsFrame then
        return
    end
    for _, button in ipairs(QuestInfoRewardsFrame.RewardButtons) do
        Upgrades:SetArrow(button, GetLink(button))
    end
end

function Rewards:Enable()
    if not hooked then
        hooked = true
        ns:HookSecureFunc("QuestInfo_Display", Update)
    end
    if QuestInfoRewardsFrame:IsVisible() then
        Update()
    end
end
