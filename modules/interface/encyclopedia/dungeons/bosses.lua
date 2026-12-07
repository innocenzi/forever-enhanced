-- A dungeon's page in the details pane, under its map (page.lua): its
-- quests, then its bosses with their loot.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Details = Encyclopedia.Details
local Layout = Encyclopedia.Layout
local Sections = Encyclopedia.Sections

local Bosses = {}
Encyclopedia.DungeonBosses = Bosses

-- (layout.lua's, sections.lua's)
local SECTION_GAP, SECTION_TITLE_GAP = Layout.SECTION_GAP, Layout.SECTION_TITLE_GAP
local LINK_ICON_X = Sections.LINK_ICON_X
local OnLinkClick, OnLinkEnter = Sections.OnLinkClick, Sections.OnLinkEnter
local IsLinkFound = Layout.IsLinkFound

-- A dungeon's quests (the other faction's only left out), then its bosses in
-- the order they're met (its sections, drawn here), each a section of its
-- own: its title a button (its portrait, its name in gold, its level after
-- it, its title on the right: a click opens its page) over a section's rule,
-- then its loot (dungeons/source.lua), a row each like a section's links: the
-- item, its slot and what it is under its name, its chance in whole percents
-- (grey when unlikely), every other row tinted. Drops known to be under
-- RARE_BELOW percent are folded behind a line with a plus button, which shows
-- and hides them (until another entry is shown); those of unknown chance
-- (Forever's own dungeons') are listed. The loot several bosses share is a
-- last section.

local BOSS_HEIGHT = 26
local BOSS_ICON_SIZE = 22
local BOSS_TEXT_GAP = 8
local BOSS_LEVEL_GAP = 5
local LOOT_HEIGHT = 32
local LOOT_ICON_SIZE = 26
-- The chances' column.
local LOOT_VALUE_WIDTH = 46
local STRIPE_ALPHA = 0.04
local FOLD_HEIGHT = 22
local FOLD_BUTTON_SIZE = 14
local FOLD_SHOW = "Interface\\Buttons\\UI-PlusButton-Up"
local FOLD_HIDE = "Interface\\Buttons\\UI-MinusButton-Up"
local RARE_BELOW = 1
-- A drop less likely than this has its chance in grey.
local LIKELY_FROM = 20

-- The blocks of a dungeon's loot whose rare drops are listed (their line
-- clicked; again hides them: { [boss's NPC or "shared"] = true }), until
-- another entry is shown.
local lootExpanded = {}

local function CreateBoss(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    ns.EntryRows:CreateFramedIcon(row, BOSS_ICON_SIZE, LINK_ICON_X)
    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", BOSS_TEXT_GAP, 0)
    row.Value = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Value:SetPoint("LEFT", row.Name, "RIGHT", BOSS_LEVEL_GAP, 0)
    row.Subtitle = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Subtitle:SetPoint("RIGHT", -LINK_ICON_X, 0)
    row.Subtitle:SetTextColor(ns.EntryRows.SUBTITLE_COLOR:GetRGB())
    row:SetScript("OnClick", OnLinkClick)
    row:SetScript("OnEnter", OnLinkEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function CreateLoot(parent)
    local row = ns.EntryRows:CreateEntryRow(parent, LOOT_ICON_SIZE, LINK_ICON_X, LOOT_VALUE_WIDTH)
    row.Stripe = row:CreateTexture(nil, "BACKGROUND")
    row.Stripe:SetAllPoints()
    row.Stripe:SetColorTexture(1, 1, 1, STRIPE_ALPHA)
    row:SetScript("OnClick", OnLinkClick)
    row:SetScript("OnEnter", OnLinkEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- The line showing and hiding a block's rare drops: a plus (or minus) button
-- where the rows' icons are, its text where their names are.
local function CreateFold(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    button.Icon = button:CreateTexture(nil, "ARTWORK")
    button.Icon:SetSize(FOLD_BUTTON_SIZE, FOLD_BUTTON_SIZE)
    button.Icon:SetPoint("CENTER", button, "LEFT", LINK_ICON_X + LOOT_ICON_SIZE / 2, 0)
    button.Text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    button.Text:SetPoint("LEFT", LINK_ICON_X + LOOT_ICON_SIZE + BOSS_TEXT_GAP, 0)
    button:SetScript("OnClick", function(self)
        lootExpanded[self.block] = not lootExpanded[self.block] or nil
        Details:Redraw()
    end)
    return button
end

-- A boss's section title: as Layout:Section's, a button.
local function DrawBoss(entry)
    Layout:Gap(SECTION_GAP)
    local row = Layout:Row("boss", CreateBoss, BOSS_HEIGHT)
    row.entry = entry
    local linked = Encyclopedia.Sources:Get("npc", entry.id)
    Describe:DrawFramedIcon(row, "npc", linked)
    row.Name:SetText(Describe:GetName(linked))
    row.Value:SetText(linked and Describe:GetLevel(linked) or "")
    row.Subtitle:SetText(linked and linked.subName or "")
    Layout:Record(Describe:GetName(linked))
    Layout:RecordRow("link", row)
    Layout:Gap(SECTION_TITLE_GAP)
    Layout:Divider()
end

-- A whole percent, "<1" under one.
local function Whole(chance)
    return chance < 1 and "<1" or ("%d"):format(math.floor(chance + 0.5))
end

-- A drop's chance in whole percents ("33 %", "5-20 %" for an item several
-- bosses drop, from the least to the most likely), and its color.
local function LootChance(entry)
    local high = entry.chance
    if not high then
        return L["interface.encyclopedia.chanceUnknown"], GRAY_FONT_COLOR
    elseif high < 1 then
        return L["interface.encyclopedia.chanceBelow"], GRAY_FONT_COLOR
    end
    local text = Whole(high)
    if entry.chanceLow and Whole(entry.chanceLow) ~= text then
        text = Whole(entry.chanceLow) .. "-" .. text
    end
    local color = high >= LIKELY_FROM and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR
    return L["interface.encyclopedia.chance"]:format(text), color
end

-- `striped`: tinted (every other row of a block).
local function DrawLoot(entry, striped)
    local row = Layout:Row("loot", CreateLoot, LOOT_HEIGHT)
    row.entry = entry
    row.Stripe:SetShown(striped)
    local linked = Encyclopedia.Sources:Get("item", entry.id)
    local value, color = LootChance(entry)
    local subtitle = linked and Describe:GetSlotAndType(linked) or ""
    Describe:DrawEntryRow(row, "item", linked, value, color, nil, subtitle)
    Layout:Record(Describe:GetName(linked))
    Layout:RecordRow("link", row)
end

-- A block's loot (the most likely first): the drops worth showing, then the
-- rare ones once their line is clicked. `block`: what the fold is kept
-- under (the boss's NPC, "shared"). `unfolded`: every drop is listed, without
-- that line (those a search found).
local function DrawBlockLoot(block, items, unfolded)
    -- The rare ones last, whatever is unknown before them.
    local rare, drawn = {}, 0
    for _, item in ipairs(items) do
        if not unfolded and item.chance and item.chance < RARE_BELOW then
            table.insert(rare, item)
        else
            drawn = drawn + 1
            DrawLoot(item, drawn % 2 == 0)
        end
    end
    for _, item in ipairs(lootExpanded[block] and rare or {}) do
        drawn = drawn + 1
        DrawLoot(item, drawn % 2 == 0)
    end
    rare = #rare
    if rare > 0 then
        local fold = Layout:Row("lootFold", CreateFold, FOLD_HEIGHT)
        local expanded = lootExpanded[block]
        local text = expanded and L["interface.encyclopedia.dungeonRareLoot.hide"]
            or L["interface.encyclopedia.dungeonRareLoot"]:format(rare)
        fold.block = block
        fold.Icon:SetTexture(expanded and FOLD_HIDE or FOLD_SHOW)
        fold.Text:SetText(text)
        Layout:Record(text)
        Layout:RecordRow("lootMore", fold)
    end
end

-- Whether the page's search finds a drop, by what its row says: its name,
-- its slot and what it is.
local function IsLootFound(entry)
    local item = Encyclopedia.Sources:Get("item", entry.id)
    return item ~= nil and Layout:Finds(item.name, Describe:GetSlotAndType(item))
end

-- The dungeon's quests but the other faction's only, which the player can
-- never take: its record keeps them all, its page leaves those out.
local function GetDungeonQuests(record)
    local quests = {}
    for _, link in ipairs(record.links.quests or {}) do
        if not Describe:GetOtherFaction(Encyclopedia.Sources:Get("quest", link.id)) then
            table.insert(quests, link)
        end
    end
    return quests
end

function Bosses:Draw(record)
    for _, section in ipairs(Encyclopedia.Kinds:GetSections("dungeon")) do
        if section.id == "quests" then
            Sections:DrawSection(record, section, GetDungeonQuests(record))
        end
    end
    local list = record.links.bosses or {}
    if #list == 0 then
        return
    end
    local loot, shared, unknown = Encyclopedia.DungeonSource:GetLoot(record.id)
    -- (drops whose quality only the client knows: listed once it has their data)
    Encyclopedia.ItemBlock:Load(unknown)
    for _, link in ipairs(list) do
        -- A boss the search finds (each, without a search) keeps its loot as
        -- it was; another, the drops found, under its name.
        local drops = loot[link.id] or {}
        local found = Layout:Filter(drops, IsLootFound)
        if #Layout:Filter({ link }, IsLinkFound) > 0 then
            DrawBoss(link)
            DrawBlockLoot(link.id, drops)
        elseif #found > 0 then
            DrawBoss(link)
            DrawBlockLoot(link.id, found, true)
        end
    end
    shared = Layout:Filter(shared, IsLootFound)
    if #shared > 0 then
        Layout:Section(L["interface.encyclopedia.dungeonSharedLoot"], #shared)
        DrawBlockLoot("shared", shared, Layout:IsSearching())
    end
end

-- The blocks whose rare drops are listed (Details:GetView).
function Bosses:GetLootExpanded()
    return lootExpanded
end

function Bosses:SetLootExpanded(expanded)
    lootExpanded = expanded
end
