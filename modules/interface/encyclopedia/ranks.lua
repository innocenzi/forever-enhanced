-- A spell's ranks in the details pane, a section of its page (a spell's
-- page is one rank's).

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Details = Encyclopedia.Details
local Layout = Encyclopedia.Layout

local Ranks = {}
Encyclopedia.Ranks = Ranks

local RANK_HEIGHT = 20

-- The rank a search result (every rank of a spell, `ids`) opens on: the
-- highest the player's level allows, else the lowest.
function Ranks:PickForPlayer(ids)
    local level = UnitLevel("player")
    local picked, pickedLevel, lowest, lowestLevel
    for _, spellID in ipairs(ids) do
        local rank = Encyclopedia.Sources:Get("spell", spellID)
        local required = rank and rank.requiredLevel or 0
        if required <= level and (not pickedLevel or required >= pickedLevel) then
            picked, pickedLevel = spellID, required
        end
        if not lowestLevel or required < lowestLevel then
            lowest, lowestLevel = spellID, required
        end
    end
    return picked or lowest
end

local function OnRankClick(row)
    local shown = Details:GetShown()
    if shown and row.spellID ~= shown.id then
        Details:OpenLink("spell", row.spellID)
    end
end

local function OnRankEnter(row)
    Describe:SetEntryTooltip(row, "spell", row.spellID)
end

local function CreateRankRow(parent)
    local row = ns.EntryRows:CreateEntryRow(parent)
    ns.EntryRows:AddSelectedTexture(row)
    row:SetScript("OnClick", OnRankClick)
    row:SetScript("OnEnter", OnRankEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- A rank's ({ id, rank, text }), by its text.
local function IsRankFound(entry)
    return Layout:Finds(entry.text)
end

-- A spell's ranks, when it has several: each its rank's text ("Rank 3",
-- "Apprentice"; else its place) and the level it needs, the one shown
-- marked; a click opens another.
function Ranks:Draw(record)
    local ranks = {}
    for index, link in ipairs(record.links.ranks or {}) do
        local rank = Encyclopedia.Sources:Get("spell", link.id)
        local text = rank and rank.spellRank or L["interface.encyclopedia.rankNumber"]:format(index)
        ranks[index] = { id = link.id, rank = rank, text = text }
    end
    ranks = Layout:Filter(ranks, IsRankFound)
    if #ranks == 0 then
        return
    end
    Layout:Section(Encyclopedia.Kinds:GetSectionTitle("spell", "ranks"), #ranks)
    for _, entry in ipairs(ranks) do
        local rank = entry.rank
        local row = Layout:Row("rank", CreateRankRow, RANK_HEIGHT)
        row.spellID = entry.id
        local text = entry.text
        if Encyclopedia.Progress:IsSpellKnown(entry.id) then
            text = text .. " " .. ns.EntryRows.CHECK_TEXT
        end
        row.Name:SetText(text)
        local level, color
        if rank then
            level, color = Describe:GetRequiredLevel(rank)
        end
        row.Value:SetText(level or "")
        row.Value:SetTextColor(ns.EntryRows:RGB(color))
        row.Selected:SetShown(entry.id == record.id)
        ns.EntryRows:LayOutEntryRow(row)
        Layout:Record(text)
        Layout:RecordRow("rank", row)
    end
end
