-- The quest log button, under a quest's page in every tab (an entry action,
-- window.lua): shown while the quest is in the player's quest log, it opens
-- Blizzard's quest log on that quest (the objective tracker's Open Quest
-- Details, its tooltip), then closes the encyclopedia so the quest log is in
-- front. In combat, the game's error, the window left open.
--
-- Blizzard's map and quest log are tainted by any code of ours they run
-- (AGENTS.md, World map), so the button never calls them itself. A quest the
-- objective tracker shows has a header button opening its details
-- (QuestObjectiveTrackerMixin:OnBlockHeaderClick): a secure button laid over
-- ours (SecureActionButtonTemplate, type "click") clicks it from the
-- player's click, Blizzard's code running untainted, as a click on the
-- tracker. A quest the tracker doesn't show (not tracked, the tracker
-- collapsed) opens the map of its zone instead (C_Map.OpenWorldMap from our
-- click), the quest log beside it as the player left it.
--
-- The secure button is UIParent's (a protected child would make our window
-- protected), laid over ours out of combat only: hidden and unanchored as
-- combat starts (anchored to ours, it would make ours and the frames ours is
-- anchored to protected, the bar's layout refused), when ours says the
-- game's error. It is placed when ours shows or the mouse enters it (the
-- tracker builds its blocks after the events saying so). A mouse click on a
-- secure button acts on its release (SecureActionButton_OnClick), and it is
-- registered for that release only, so its PostClick, after Blizzard's code
-- ran, closes the encyclopedia once, then hides the secure button (as ours
-- hiding would). A modified click would link the quest in chat or untrack it
-- (OnBlockHeaderClick): it opens the map instead, as ours.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Window = Encyclopedia.Window

local QuestLog = { id = "questLog", order = 1 }
Encyclopedia.QuestLog = QuestLog

local button, overlay
-- The secure button's click opens something (PreClick), for its PostClick.
local opening = false

-- The quest of `record` (the page shown, by default), while it is in the
-- player's quest log (any of a grouped name's quests).
local function LoggedQuestID(record)
    record = record or Encyclopedia.Details:GetShown()
    if not record or record.kind ~= "quest" then
        return nil
    end
    for _, id in ipairs(record.ids or { record.id }) do
        if C_QuestLog.GetLogIndexForQuestID(id) then
            return id
        end
    end
    return nil
end

-- The tracker's header of the quest, while it shows it.
local function TrackerHeader(questID)
    for _, tracker in ipairs({ QuestObjectiveTracker, CampaignQuestObjectiveTracker }) do
        local block = tracker:GetExistingBlock(questID)
        local header = block and block.HeaderButton
        if header and header:IsVisible() then
            return header
        end
    end
    return nil
end

-- The secure button's click: the tracker's header, or none.
local function SetClickButton(header)
    overlay:SetAttribute("type", header and "click" or nil)
    overlay:SetAttribute("clickbutton", header)
end

local function HideOverlay()
    overlay:Hide()
    overlay:ClearAllPoints()
    button:UnlockHighlight()
end

-- The secure button over ours while the tracker shows the quest, out of
-- combat; hidden otherwise.
local function PlaceOverlay()
    if not overlay or InCombatLockdown() then
        return
    end
    local questID = button:IsVisible() and LoggedQuestID()
    local header = questID and TrackerHeader(questID)
    SetClickButton(header)
    if header then
        overlay:ClearAllPoints()
        overlay:SetAllPoints(button)
        overlay:SetFrameStrata(button:GetFrameStrata())
        overlay:SetFrameLevel(button:GetFrameLevel() + 5)
        overlay:Show()
    else
        HideOverlay()
    end
end

-- Without the tracker's header: the quest's zone on the map. Returns whether
-- it opened.
local function OpenMap()
    local questID = LoggedQuestID()
    if not questID then
        return false
    elseif InCombatLockdown() then
        ns:Error(ERR_NOT_IN_COMBAT)
        return false
    end
    local mapID = GetQuestUiMapID(questID)
    C_Map.OpenWorldMap(mapID and mapID > 0 and mapID or nil)
    return true
end

-- Its header gone since it was placed, or a modified click: the map, the
-- secure click dropped (PlaceOverlay puts it back).
local function OnOverlayPreClick()
    local questID = LoggedQuestID()
    local header = questID and not IsModifierKeyDown() and TrackerHeader(questID) or nil
    if header ~= overlay:GetAttribute("clickbutton") then
        SetClickButton(header)
    end
    if header then
        opening = true
    else
        opening = OpenMap()
    end
end

-- The quest log (or the map) opened: the encyclopedia closes, so it is in
-- front, the secure button hidden with ours.
local function OnOverlayPostClick()
    if opening and not InCombatLockdown() then
        Window:Close()
        PlaceOverlay()
    end
    opening = false
end

-- What it does, in the tracker's own words.
local function ShowTooltip()
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip_SetTitle(GameTooltip, OBJECTIVES_VIEW_IN_QUESTLOG)
    GameTooltip:Show()
end

local function CreateOverlay()
    overlay = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    overlay:RegisterForClicks("LeftButtonUp")
    overlay:Hide()
    overlay:SetScript("PreClick", OnOverlayPreClick)
    overlay:SetScript("PostClick", OnOverlayPostClick)
    -- Ours looks hovered and pressed under it.
    overlay:SetScript("OnEnter", function()
        button:LockHighlight()
        ShowTooltip()
    end)
    overlay:SetScript("OnLeave", function()
        button:UnlockHighlight()
        GameTooltip_Hide()
    end)
    overlay:SetScript("OnMouseDown", function()
        button:SetButtonState("PUSHED")
    end)
    overlay:SetScript("OnMouseUp", function()
        button:SetButtonState("NORMAL")
    end)
end

-- Its quest taken, abandoned, turned in; tracked or not.
local function Refresh()
    if Window:IsShown() then
        Window:RefreshActions()
    end
    PlaceOverlay()
end

local listener = ns:CreateEventListener({
    QUEST_LOG_UPDATE = Refresh,
    QUEST_WATCH_LIST_CHANGED = Refresh,
    -- The last moment it can be hidden and unanchored.
    PLAYER_REGEN_DISABLED = function()
        if overlay then
            HideOverlay()
        end
    end,
    PLAYER_REGEN_ENABLED = PlaceOverlay,
})

-- Short, as the quest log's own buttons; what it does in its tooltip.
function QuestLog:text()
    return QUEST_LOG
end

function QuestLog:IsShown(record)
    return LoggedQuestID(record) ~= nil
end

-- Its own click, without the secure button over it: the quest's map.
function QuestLog:OnClick()
    if OpenMap() then
        Window:Close()
    end
end

function QuestLog:Create(created)
    button = created
    button:SetScript("OnShow", PlaceOverlay)
    button:SetScript("OnHide", PlaceOverlay)
    button:SetScript("OnEnter", function()
        ShowTooltip()
        PlaceOverlay()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    CreateOverlay()
    self.Overlay = overlay
end

-- With the feature: following the quest log.
function QuestLog:Enable()
    listener:Start()
    Refresh()
end

function QuestLog:Disable()
    listener:Stop()
    PlaceOverlay()
end

Window:RegisterAction(QuestLog)
