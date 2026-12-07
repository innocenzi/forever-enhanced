-- The entry's links by section (kinds.lua) in the details pane, the
-- sections not drawn in its body: each its title and count over a divider,
-- then a row each. Its rows (CreateLink, their scripts) are also a quest's
-- chain's, and a dungeon's bosses' and loot's.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Details = Encyclopedia.Details
local Layout = Encyclopedia.Layout

local Sections = {}
Encyclopedia.Sections = Sections

local LINK_HEIGHT = 30
local LINK_ICON_SIZE = 24
-- The link's icon, centered on the row's left this far in.
local LINK_ICON_X = 6
-- Links shown per section, the pane scrolling; past it, a line counts the rest.
local MAX_LINKS = 100

local IsLinkFound = Layout.IsLinkFound

local function OnLinkClick(row)
    if row.entry then
        Details:OpenLink(row.entry.kind, row.entry.id)
    end
end

-- Items and spells show their tooltip; NPCs, quests and objects their name
-- and what they are, a quest the player can't take why, in red.
local function OnLinkEnter(row)
    local entry = row.entry
    if not entry or (entry.kind ~= "quest" and Describe:SetEntryTooltip(row, entry.kind, entry.id)) then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local linked = Encyclopedia.Sources:Get(entry.kind, entry.id)
    GameTooltip:SetText(Describe:GetName(linked), Describe:GetColor(linked))
    GameTooltip:AddLine(Encyclopedia.Kinds:GetName(entry.kind), NORMAL_FONT_COLOR:GetRGB())
    local subtitle = linked and Describe:GetSubtitle(linked)
    if subtitle then
        GameTooltip:AddLine(subtitle, HIGHLIGHT_FONT_COLOR:GetRGB())
    end
    local reason = entry.kind == "quest" and linked and Describe:GetQuestReason(linked)
    if reason then
        GameTooltip_AddErrorLine(GameTooltip, reason)
    end
    GameTooltip:Show()
end

local function CreateLink(parent)
    local row = ns.EntryRows:CreateEntryRow(parent, LINK_ICON_SIZE, LINK_ICON_X)
    row:SetScript("OnClick", OnLinkClick)
    row:SetScript("OnEnter", OnLinkEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- The most likely drops first; links without a chance keep their order, after.
local function SortedByChance(list)
    local sorted, positions = {}, {}
    for index, link in ipairs(list) do
        sorted[index] = link
        positions[link] = index
    end
    table.sort(sorted, function(a, b)
        if (a.chance or -1) ~= (b.chance or -1) then
            return (a.chance or -1) > (b.chance or -1)
        end
        return positions[a] < positions[b]
    end)
    return sorted
end

local function DrawLink(entry, section)
    local row = Layout:Row("link", CreateLink, LINK_HEIGHT)
    row.entry = entry
    local linked = Encyclopedia.Sources:Get(entry.kind, entry.id)
    local value, color
    if section.value == "chance" then
        value = Describe:GetChance(entry, linked)
    elseif section.value == "count" then
        value = entry.count and L["interface.encyclopedia.count"]:format(entry.count)
    elseif section.value == "cost" then
        value = Describe:GetMoney(entry.cost)
    elseif linked and entry.kind == "spell" then
        value, color = Describe:GetRequiredLevel(linked)
    elseif linked then
        value, color = Describe:GetLevel(linked)
    end
    -- A dungeon's bosses and quests: where they are goes without saying. A boss
    -- its title (as the game shows it) and its rank; a quest why the player
    -- can't take it, in red.
    local note, subtitle, reason
    if section.kind == "dungeon" then
        if entry.kind == "npc" then
            note = linked and Describe:GetRank(linked)
            subtitle = linked and linked.subName or ""
        elseif entry.kind == "quest" then
            reason = linked and Describe:GetQuestReason(linked)
            subtitle = reason or ""
        end
    end
    Describe:DrawEntryRow(row, entry.kind, linked, value, color, note, subtitle)
    -- (rows are pooled)
    row.Subtitle:SetTextColor((reason and RED_FONT_COLOR or ns.EntryRows.SUBTITLE_COLOR):GetRGB())
    Layout:Record(Describe:GetName(linked))
    Layout:RecordRow("link", row)
end

-- A section of the record's links (`list`: those of them to draw, all by
-- default), when it has any: its title, then a row each.
function Sections:DrawSection(record, section, list)
    list = Layout:Filter(list or record.links[section.id] or {}, IsLinkFound)
    if #list == 0 then
        return
    end
    Layout:Section(Encyclopedia.Kinds:GetSectionTitle(record.kind, section.id), #list)
    list = section.value == "chance" and SortedByChance(list) or list
    for index = 1, math.min(#list, MAX_LINKS) do
        DrawLink(list[index], section)
    end
    if #list > MAX_LINKS then
        Layout:Text(L["interface.encyclopedia.more"]:format(#list - MAX_LINKS), "GameFontDisableSmall")
    end
end

function Sections:Draw(record)
    for _, section in ipairs(Encyclopedia.Kinds:GetSections(record.kind)) do
        if not section.drawnInBody then
            self:DrawSection(record, section)
        end
    end
end

-- The rows of a quest's chain, a dungeon's bosses and loot.
Sections.LINK_HEIGHT = LINK_HEIGHT
Sections.LINK_ICON_X = LINK_ICON_X
Sections.CreateLink = CreateLink
Sections.OnLinkClick = OnLinkClick
Sections.OnLinkEnter = OnLinkEnter
