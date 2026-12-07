-- A quest's page in the details pane, under its header: its facts and
-- objectives, its rewards and the spells they teach, then its chain.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Details = Encyclopedia.Details
local Layout = Encyclopedia.Layout
local Sections = Encyclopedia.Sections

local QuestPage = {}
Encyclopedia.QuestPage = QuestPage

-- (layout.lua's, sections.lua's)
local GAP = Layout.GAP
local LINK_HEIGHT, LINK_ICON_X = Sections.LINK_HEIGHT, Sections.LINK_ICON_X
local CreateLink = Sections.CreateLink
local IsEntryFound, IsLinkFound = Layout.IsEntryFound, Layout.IsLinkFound

-- Quests a chain's Continues with lists before its And N more.
local LEADS_TO_SHOWN = 5
-- The chain's And N more, as tall as a spell's rank.
local MORE_HEIGHT = 20
-- A line of reward buttons, as the quest log's: the button a little shorter,
-- its icon, and the frame behind its name.
local REWARD_HEIGHT = 44
local REWARD_MARGIN = 4
local REWARD_ICON_SIZE = 37
local REWARD_ICON_X = 1
local REWARD_NAME_FRAME = "Interface\\QuestFrame\\UI-QuestItemNameFrame"
local REWARD_NAME_FRAME_WIDTH, REWARD_NAME_FRAME_HEIGHT = 128, 64
-- The name frame tucks under the icon and spans the button's width, in three
-- slices: its ends whole (the rounded corners), its middle stretched. Its
-- art ends 11 px before the texture's right edge: there, at the button's.
local REWARD_NAME_FRAME_CAP = 24
local REWARD_NAME_FRAME_MARGIN = 11
local REWARD_NAME_FRAME_X, REWARD_NAME_X = -10, 8
-- The name's room on the right, inside the frame's art.
local REWARD_NAME_RIGHT = 8

-- Whether a quest chain's Continues with lists every quest (its And N more
-- clicked), until another entry is shown.
local leadsExpanded = false

local function CreateReward(parent)
    local button = CreateFrame("Button", nil, parent)
    ns.EntryRows:CreateFramedIcon(button, REWARD_ICON_SIZE, REWARD_ICON_X)
    local cap = REWARD_NAME_FRAME_CAP / REWARD_NAME_FRAME_WIDTH
    local function Slice(left, right)
        local slice = button:CreateTexture(nil, "BACKGROUND")
        slice:SetTexture(REWARD_NAME_FRAME)
        slice:SetTexCoord(left, right, 0, 1)
        slice:SetHeight(REWARD_NAME_FRAME_HEIGHT)
        return slice
    end
    local left = Slice(0, cap)
    left:SetWidth(REWARD_NAME_FRAME_CAP)
    left:SetPoint("LEFT", button.Icon, "RIGHT", REWARD_NAME_FRAME_X, 0)
    local right = Slice(1 - cap, 1)
    right:SetWidth(REWARD_NAME_FRAME_CAP)
    right:SetPoint("RIGHT", button, "RIGHT", REWARD_NAME_FRAME_MARGIN, 0)
    local middle = Slice(cap, 1 - cap)
    middle:SetPoint("LEFT", left, "RIGHT")
    middle:SetPoint("RIGHT", right, "LEFT")
    button.Name = button:CreateFontString(nil, "BORDER", "GameFontHighlight")
    button.Name:SetPoint("LEFT", button.Icon, "RIGHT", REWARD_NAME_X, 0)
    button.Name:SetPoint("RIGHT", -REWARD_NAME_RIGHT, 0)
    button.Name:SetJustifyH("LEFT")
    button:SetScript("OnClick", function(self)
        Details:OpenLink("item", self.itemID)
    end)
    button:SetScript("OnEnter", function(self)
        Describe:SetEntryTooltip(self, "item", self.itemID)
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

-- Item buttons, two a line, as the quest log shows rewards.
local function DrawRewards(title, links)
    links = Layout:Filter(links, IsLinkFound)
    if #links == 0 then
        return
    end
    Layout:Section(title)
    local width = (Layout:Width() - GAP) / 2
    for index, link in ipairs(links) do
        local column = (index - 1) % 2
        local reward =
            Layout:PlaceRow("reward", CreateReward, column * (width + GAP), width, REWARD_HEIGHT - REWARD_MARGIN)
        reward.itemID = link.id
        local item = Encyclopedia.Sources:Get("item", link.id)
        Describe:DrawFramedIcon(reward, "item", item)
        reward.Name:SetText(Describe:GetName(item))
        reward.Name:SetTextColor(Describe:GetColor(item))
        Layout:Record(Describe:GetName(item))
        if column == 1 or index == #links then
            Layout.top = Layout.top + REWARD_HEIGHT
        end
    end
end

-- Drawn by the Chain part, below.
local DrawChain

-- Its facts (where it sits in its chain last) and objectives.
local function DrawQuestFacts(record, chain)
    local status, statusColor = Describe:GetQuestStatus(record)
    local position = chain
        and #chain.steps > 1
        and L["interface.encyclopedia.chainPart"]:format(chain.position, #chain.steps)
    -- Both its levels are facts (its header says none): the one it requires,
    -- red while the player is below it, and the one it's meant for, colored
    -- by difficulty.
    local required = Describe:GetRequiredLevel(record)
    local requiredColor = required and UnitLevel("player") < record.requiredLevel and RED_FONT_COLOR or nil
    local level, levelColor = Describe:GetQuestLevel(record)
    Layout:Facts({
        { label = L["interface.encyclopedia.facts.status"], value = status, color = statusColor },
        { label = L["interface.encyclopedia.facts.zone"], value = Describe:GetPlace(record) },
        { label = L["interface.encyclopedia.facts.requiredLevel"], value = required, color = requiredColor },
        { label = L["interface.encyclopedia.facts.recommendedLevel"], value = level, color = levelColor },
        { label = L["interface.encyclopedia.facts.requires"], value = Describe:GetRequirements(record) },
        { label = L["interface.encyclopedia.facts.side"], value = Describe:GetSide(record) },
        { label = L["interface.encyclopedia.facts.questType"], value = Describe:GetTags(record) },
        { label = L["interface.encyclopedia.facts.chain"], value = position or nil },
    })
    if record.objectives then
        Layout:Section(L["interface.encyclopedia.objectives"])
        Layout:Text(record.objectives, "GameFontHighlight")
    end
end

-- Its facts and objectives (left out of a page searched), its rewards, the
-- spells they teach, then its chain.
function QuestPage:Draw(record)
    local chain = Encyclopedia.Chain:Get(record)
    if not Layout:IsSearching() then
        DrawQuestFacts(record, chain)
    end
    if record.links.rewards then
        DrawRewards(Encyclopedia.Kinds:GetSectionTitle("quest", "rewards"), record.links.rewards)
    end
    for _, section in ipairs(Encyclopedia.Kinds:GetSections("quest")) do
        if section.id == "rewardSpells" then
            Sections:DrawSection(record, section)
        end
    end
    if chain then
        DrawChain(chain)
    end
end

-- Chain --------------------------------------------------------------------------------
-- A quest's chain (chain.lua), around the quest: the quests before it, first
-- to last, then those after it, then what the chain continues with
-- (LEADS_TO_SHOWN of them until And N more is clicked); each a section of
-- rows like the others. Quests of which one is enough say so under their
-- level. The quest's own step's other quests are neither before nor after it:
-- left out.

-- A quest's row, a link like a section's; `choice`: one of several of which
-- one is enough. `part`: "before", "after" or "leadsTo" (for tests).
local function DrawChainQuest(questID, choice, part)
    local row = Layout:Row("link", CreateLink, LINK_HEIGHT)
    row.entry = { kind = "quest", id = questID }
    row.chainPart = part
    local linked = Encyclopedia.Sources:Get("quest", questID)
    local value, color
    if linked then
        value, color = Describe:GetLevel(linked)
    end
    local note = choice and L["interface.encyclopedia.chain.choice"] or nil
    Describe:DrawEntryRow(row, "quest", linked, value, color, note)
    Layout:Record(Describe:GetName(linked))
    Layout:RecordRow("chain", row)
end

local function CreateMoreButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    button.Text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    button.Text:SetPoint("LEFT", LINK_ICON_X, 0)
    button:SetScript("OnClick", function()
        leadsExpanded = true
        Details:Redraw()
    end)
    return button
end

-- A chain's quest ({ id, choice }).
local function IsChainQuestFound(quest)
    return IsEntryFound("quest", quest.id)
end

-- A section of the chain's quests ({ id, choice }), when it has any.
local function DrawChainPart(part, quests)
    quests = Layout:Filter(quests, IsChainQuestFound)
    if #quests == 0 then
        return
    end
    Layout:Section(L["interface.encyclopedia.chain." .. part], #quests)
    local listed = #quests
    if part == "leadsTo" and not leadsExpanded and not Layout:IsSearching() then
        listed = math.min(#quests, LEADS_TO_SHOWN)
    end
    for index = 1, listed do
        DrawChainQuest(quests[index].id, quests[index].choice, part)
    end
    if listed < #quests then
        local more = Layout:Row("chainMore", CreateMoreButton, MORE_HEIGHT)
        local text = L["interface.encyclopedia.more"]:format(#quests - listed)
        more.Text:SetText(text)
        Layout:Record(text)
        Details.ChainMoreButton = more
    end
end

function DrawChain(chain)
    local before, after, leadsTo = {}, {}, {}
    for index, step in ipairs(chain.steps) do
        local list = index < chain.position and before or index > chain.position and after or nil
        for _, questID in ipairs(list and step.quests or {}) do
            table.insert(list, { id = questID, choice = step.group == "any" })
        end
    end
    for _, questID in ipairs(chain.leadsTo or {}) do
        table.insert(leadsTo, { id = questID })
    end
    DrawChainPart("before", before)
    DrawChainPart("after", after)
    DrawChainPart("leadsTo", leadsTo)
end

-- Whether the chain's Continues with lists every quest (Details:GetView).
function QuestPage:GetLeadsExpanded()
    return leadsExpanded
end

function QuestPage:SetLeadsExpanded(expanded)
    leadsExpanded = expanded
end
