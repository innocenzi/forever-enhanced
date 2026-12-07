-- The fake client's model of Blizzard's objective tracker: the quest log beside the map, the quest and recipe trackers.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local NoOp = client.NoOp
local AddonCodeAboveBoundary = client.AddonCodeAboveBoundary

-- The quest log beside the map. DetailsFrame.questMapID: the map of the quest whose
-- details are open (world:OpenQuestDetails); like the client, they close when the map
-- shown becomes another. Like the client's, it handles the quest watch and super
-- tracking events; world.questLogEvents lists what it handled.
QuestMapFrame = CreateFrame("Frame", "QuestMapFrame")
QuestMapFrame.DetailsFrame = {}
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "SUPER_TRACKING_CHANGED", "QUEST_POI_UPDATE" }) do
    QuestMapFrame:RegisterEvent(event)
end
QuestMapFrame:SetScript("OnEvent", function(_, event)
    table.insert(world.questLogEvents, event)
end)

-- Blizzard's objective tracker: its quest module, added to the tracker (its
-- events registered) before any addon loads; world.trackerEvents lists what it handled.
-- MarkDirty (the tracker's and its modules') flags them for the next frame's update.
-- Like Blizzard's (DirtiableMixin), the tracker's MarkDirty schedules its update
-- (dirtyCallback, RunNextFrame) only while dirty is clear, and dirtyCallback clears it
-- once the update returns. world.trackerUpdates counts the updates done. In combat an
-- update run with the taint of a tainted MarkDirty (dirty tainted, world:Taint)
-- throws (in game: the player's secret auras, ShouldShowMawBuffs); the game's error
-- handler gets it (world.trackerErrors), and dirty stays set.
ObjectiveTrackerFrame = CreateFrame("Frame", "ObjectiveTrackerFrame")
function ObjectiveTrackerFrame:Update()
    if world.inCombat and not issecurevariable(self, "dirty") then
        error("GetAuraDataByIndex(): Auras cannot be accessed when secret while tainted by 'ForeverEnhanced'")
    end
    world.trackerUpdates = world.trackerUpdates + 1
end
ObjectiveTrackerFrame.dirtyCallback = function()
    ObjectiveTrackerFrame:Update()
    ObjectiveTrackerFrame.dirty = nil
end
function ObjectiveTrackerFrame:MarkDirty()
    if not self.dirty then
        C_Timer.After(0, function()
            local ok, err = pcall(self.dirtyCallback)
            if not ok then
                table.insert(world.trackerErrors, err)
            end
        end)
    end
    self.dirty = true
end
QuestObjectiveTracker = CreateFrame("Frame", "QuestObjectiveTracker")
function QuestObjectiveTracker:MarkDirty()
    self.isDirty = true
    ObjectiveTrackerFrame:MarkDirty()
end
for _, event in ipairs({ "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "SUPER_TRACKING_CHANGED", "QUEST_POI_UPDATE" }) do
    QuestObjectiveTracker:RegisterEvent(event)
end
QuestObjectiveTracker:SetScript("OnEvent", function(_, event)
    table.insert(world.trackerEvents, event)
end)
ObjectiveTrackerManager = { moduleToContainerMap = { [QuestObjectiveTracker] = ObjectiveTrackerFrame } }

-- Its blocks, keyed by quest ID, each with a header button (where the mouse is
-- when its menu opens).
QuestObjectiveTracker.usedBlocks = {}
function QuestObjectiveTracker:GetExistingBlock(id)
    return self.usedBlocks[id]
end

-- The campaign's quests have a tracker of their own, as the others'.
CampaignQuestObjectiveTracker = CreateFrame("Frame", "CampaignQuestObjectiveTracker")
CampaignQuestObjectiveTracker.usedBlocks = {}
CampaignQuestObjectiveTracker.GetExistingBlock = QuestObjectiveTracker.GetExistingBlock

-- A tracked quest's block, shown in the quests' tracker, its header button
-- opening the quest's details (QuestMapFrame_OpenToQuestDetails, from
-- OnBlockHeaderClick): each opened goes in world.openedQuestDetails, with
-- whether Blizzard's code ran it untainted. A left click with
-- QUESTWATCHTOGGLE (Shift) untracks the quest instead.
world.openedQuestDetails = {}
function world:ShowTrackerBlock(questID)
    local block = CreateFrame("Frame", nil, QuestObjectiveTracker)
    block.id = questID
    block.HeaderButton = CreateFrame("Button", nil, block)
    block.HeaderButton:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" and IsModifiedClick("QUESTWATCHTOGGLE") then
            C_QuestLog.RemoveQuestWatch(questID)
            return
        end
        table.insert(world.openedQuestDetails, { questID = questID, secure = not AddonCodeAboveBoundary() })
    end)
    QuestObjectiveTracker.usedBlocks[questID] = block
    return block
end

-- The quest log's map of each quest (GetQuestUiMapID), 0 when unknown.
world.questUiMapIDs = {}
function GetQuestUiMapID(questID)
    return world.questUiMapIDs[questID] or 0
end

-- Right Click on the header of a tracked quest's block opens Blizzard's menu
-- (OnBlockHeaderClick), with the mouse over that header: its entries. The
-- menu's owner is the tracker, not the block.
function world:OpenQuestTrackerMenu(questID)
    local block = QuestObjectiveTracker.usedBlocks[questID]
    if not block then
        block = CreateFrame("Frame", nil, QuestObjectiveTracker)
        block.id = questID
        block.HeaderText = CreateFrame("Button", nil, block)
        QuestObjectiveTracker.usedBlocks[questID] = block
    end
    self.mouseFoci = { block.HeaderText }
    MenuUtil.CreateContextMenu(ObjectiveTrackerFrame, function(_, rootDescription)
        rootDescription:SetTag("MENU_QUEST_OBJECTIVE_TRACKER")
        rootDescription:CreateTitle(C_QuestLog.GetTitleForQuestID(questID))
        rootDescription:CreateButton("Abandon", NoOp)
    end)
    return self.contextMenu.root.children
end

-- Right Click on a quest's title in the quest log beside the world map
-- (QuestMapLogTitleButton_CreateContextMenu), or the quest details window's
-- options (`popup`): the menu's owner, that title or window, holds the quest
-- in its questID. Its entries.
function world:OpenQuestLogMenu(questID, popup)
    local owner = CreateFrame("Button")
    owner.questID = questID
    MenuUtil.CreateContextMenu(owner, function(_, rootDescription)
        rootDescription:SetTag(popup and "MENU_QUEST_LOG_POPUP_DETAIL_FRAME" or "MENU_QUEST_MAP_LOG_TITLE")
        rootDescription:CreateButton("Abandon", NoOp)
    end)
    return self.contextMenu.root.children
end

PROFESSIONS_TRACKER_REAGENT_FORMAT = "%s %s"
PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT = "%d/%d"
PROFESSIONS_UNTRACK_RECIPE = "Untrack Recipe"
OBJECTIVE_DASH_STYLE_SHOW = 1
OBJECTIVE_DASH_STYLE_HIDE = 2
OBJECTIVE_TRACKER_COLOR = {
    Normal = { r = 0.8, g = 0.8, b = 0.8 },
    NormalHighlight = { r = 1, g = 1, b = 1 },
    Complete = { r = 0.6, g = 0.6, b = 0.6 },
    CompleteHighlight = { r = 1, g = 1, b = 1 },
    Header = { r = 1, g = 0.82, b = 0 },
}
OBJECTIVE_TRACKER_COLOR.Normal.reverse = OBJECTIVE_TRACKER_COLOR.NormalHighlight
OBJECTIVE_TRACKER_COLOR.Complete.reverse = OBJECTIVE_TRACKER_COLOR.CompleteHighlight

-- Blizzard's recipe tracker module (Blizzard_ProfessionsRecipeTracker.lua,
-- Blizzard_ObjectiveTracker loaded at startup): the parts the addon touches.
-- Its events mark it dirty, and the tracker's next update lays it out again:
-- BeginLayout, AddRecipe for each tracked recipe (blocks keyed by recipe ID,
-- lines by reagent slot), then the blocks not added again are freed. Like
-- ObjectiveTrackerBlockMixin, lines come from one pool shared by every module
-- (world.trackerLinePool) and keep the dash and color style last drawn on them
-- (dashStyle, Text.colorStyle): only a different style is drawn again.
-- world.recipeTrackerEvents: the events it handled.
world.trackerLinePool = {}
world.recipeTrackerEvents = {}
ProfessionsRecipeTracker = CreateFrame("Frame", "ProfessionsRecipeTracker")
ProfessionsRecipeTracker.usedBlocks = {}
ObjectiveTrackerManager.moduleToContainerMap[ProfessionsRecipeTracker] = ObjectiveTrackerFrame
world.loadedAddOns.Blizzard_ObjectiveTracker = true
for _, event in ipairs({ "TRACKED_RECIPE_UPDATE", "BAG_UPDATE_DELAYED" }) do
    ProfessionsRecipeTracker:RegisterEvent(event)
end
ProfessionsRecipeTracker:SetScript("OnEvent", function(self, event)
    table.insert(world.recipeTrackerEvents, event)
    self.isDirty = true
    ObjectiveTrackerFrame:MarkDirty()
end)

local updateTracker = ObjectiveTrackerFrame.Update
function ObjectiveTrackerFrame:Update()
    updateTracker(self)
    if ProfessionsRecipeTracker.isDirty then
        ProfessionsRecipeTracker.isDirty = nil
        ProfessionsRecipeTracker:Update()
    end
end

local function SetStringText(fontString, text, colorStyle)
    fontString:SetText(text)
    if fontString.colorStyle ~= colorStyle then
        fontString:SetTextColor(colorStyle.r, colorStyle.g, colorStyle.b)
        fontString.colorStyle = colorStyle
    end
end

local TrackerBlock = {}

function TrackerBlock:GetExistingLine(key)
    return self.usedLines[key]
end

function TrackerBlock:AddObjective(key, text, _, _, dashStyle, colorStyle)
    local line = self.usedLines[key]
    if not line then
        line = table.remove(world.trackerLinePool)
        if not line then
            line = CreateFrame("Frame")
            line.Text = line:CreateFontString()
            line.Dash = line:CreateFontString()
            line.Icon = line:CreateTexture()
        end
        line:SetParent(self)
        line:Show()
        self.usedLines[key] = line
    end
    line.used = true
    if line.dashStyle ~= dashStyle then
        line.Dash:SetShown(dashStyle == OBJECTIVE_DASH_STYLE_SHOW)
        line.dashStyle = dashStyle
    end
    SetStringText(line.Text, text, colorStyle)
    return line
end

function ProfessionsRecipeTracker:GetExistingBlock(id)
    return self.usedBlocks[id]
end

function ProfessionsRecipeTracker:BeginLayout()
    for _, block in pairs(self.usedBlocks) do
        block.used = false
    end
end

function ProfessionsRecipeTracker:AddRecipe(recipeID, isRecraft)
    local schematic = ProfessionsUtil.GetRecipeSchematic(recipeID, isRecraft)
    local block = self.usedBlocks[recipeID]
    if not block then
        block = Mixin(CreateFrame("Frame", nil, self), TrackerBlock)
        block.HeaderText = block:CreateFontString()
        block.usedLines = {}
        block.id = recipeID
        self.usedBlocks[recipeID] = block
    end
    block.used = true
    SetStringText(block.HeaderText, schematic.name, OBJECTIVE_TRACKER_COLOR.Header)
    for slotIndex, slot in ipairs(schematic.reagentSlotSchematics) do
        if ProfessionsUtil.IsReagentSlotBasicRequired(slot) then
            local reagent = slot.reagents[1]
            local needed = slot:GetQuantityRequired(reagent)
            local have = ProfessionsUtil.AccumulateReagentsInPossession(slot.reagents)
            local text = PROFESSIONS_TRACKER_REAGENT_FORMAT:format(
                PROFESSIONS_TRACKER_REAGENT_COUNT_FORMAT:format(have, needed),
                C_Item.GetItemNameByID(reagent.itemID)
            )
            local done = have >= needed
            local line = block:AddObjective(
                slotIndex,
                text,
                nil,
                nil,
                done and OBJECTIVE_DASH_STYLE_HIDE or OBJECTIVE_DASH_STYLE_SHOW,
                OBJECTIVE_TRACKER_COLOR[done and "Complete" or "Normal"]
            )
            line.Icon:SetShown(done)
            if done then
                line.Icon:SetAtlas("ui-questtracker-tracker-check")
            end
        end
    end
    return true
end

-- Frees the blocks not added again, their lines back to the shared pool.
function ProfessionsRecipeTracker:EndLayout()
    for id, block in pairs(self.usedBlocks) do
        if not block.used then
            for _, line in pairs(block.usedLines) do
                line:Hide()
                line:SetParent(nil)
                table.insert(world.trackerLinePool, line)
            end
            block.usedLines = {}
            block.HeaderText:SetText("")
            block:Hide()
            self.usedBlocks[id] = nil
        end
    end
end

function ProfessionsRecipeTracker:Update()
    self:BeginLayout()
    for _, recipeID in ipairs(C_TradeSkillUI.GetRecipesTracked(false)) do
        self:AddRecipe(recipeID, false)
    end
    self:EndLayout()
end

-- Right Click on the header of a tracked recipe's block opens Blizzard's menu
-- (OnBlockHeaderClick), with the mouse over that block: its entries.
function world:OpenRecipeTrackerMenu(recipeID)
    local block = assert(ProfessionsRecipeTracker:GetExistingBlock(recipeID), "no block for " .. recipeID)
    self.mouseFoci = { block }
    MenuUtil.CreateContextMenu(ObjectiveTrackerFrame, function(_, rootDescription)
        rootDescription:SetTag("MENU_PROFESSIONS_RECIPE_TRACKER")
        rootDescription:CreateButton(PROFESSIONS_UNTRACK_RECIPE, function()
            C_TradeSkillUI.SetRecipeTracked(recipeID, false, false)
        end)
    end)
    return self.contextMenu.root.children
end

-- A tracker line as shown: "- " for the dash, " [check]" for the check mark,
-- " [done]" for the done color.
local function DescribeTrackerLine(line)
    local color = line.Text.textColor
    local done = color and color.r == OBJECTIVE_TRACKER_COLOR.Complete.r
    return (line.Dash.shown and "- " or "")
        .. line.Text:GetText()
        .. ((line.Icon.shown and line.Icon:GetAtlas()) and " [check]" or "")
        .. (done and " [done]" or "")
end

-- A tracked recipe in the tracker: its header, and its lines by reagent slot
-- (DescribeTrackerLine); nil when it has no block.
function world:RecipeTrackerBlock(recipeID)
    local block = ProfessionsRecipeTracker:GetExistingBlock(recipeID)
    if not block then
        return nil
    end
    local keys = {}
    for key in pairs(block.usedLines) do
        table.insert(keys, key)
    end
    table.sort(keys)
    local lines = {}
    for _, key in ipairs(keys) do
        table.insert(lines, DescribeTrackerLine(block.usedLines[key]))
    end
    return { header = block.HeaderText:GetText(), lines = lines }
end
