-- A spell's own lines, from the client's tooltip data
-- (C_TooltipInfo.GetSpellByID: the game's lines, none of any addon's), laid
-- out in the details pane rather than shown as a tooltip, in its order:
--   stats        its cost and range, cast time and cooldown: left and right
--                on one line, in the game's colors, as its tooltip pairs them;
--   description  what it does, in gold, wrapped;
--   then         what else the tooltip says after it, drawn like its stats;
--   facts        whether the player knows it, the classes learning it, its skill line (and the skill a
--                recipe needs), the level it needs and what trainers ask, in
--                the details pane's grid.
-- Its name and rank are the header's. A spell whose data hasn't loaded waits
-- for it (loader.lua), then is drawn again; one whose data fails to load,
-- without its lines.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local SpellBlock = {}
Encyclopedia.SpellBlock = SpellBlock

local LineType = Enum.TooltipDataLineType
local SKIPPED = {
    [LineType.SpellName] = true,
    [LineType.Blank] = true,
    [LineType.Separator] = true,
}
-- Room above the description, and above what follows it.
local GROUP_GAP = 4

local loader = Encyclopedia.Loader:Create(
    "spell",
    "SPELL_DATA_LOAD_RESULT",
    C_Spell.IsSpellDataCached,
    C_Spell.RequestLoadSpellData
)

-- The lines to lay out: the name's (the first, its rank on its right) left out.
local function Lines(record)
    local data = C_TooltipInfo.GetSpellByID(record.id)
    local lines = {}
    for index, line in ipairs(data and data.lines or {}) do
        local isName = index == 1 and line.leftText == record.name
        if not SKIPPED[line.type] and not isName and line.leftText and line.leftText ~= "" then
            lines[#lines + 1] = line
        end
    end
    return lines
end

-- Lays out the lines in their groups: those before the description, the
-- description, those after it, a gap above each group but the first.
local function DrawLines(layout, record)
    local group = "stats"
    for _, line in ipairs(Lines(record)) do
        local isDescription = line.type == LineType.SpellDescription
        local lineGroup = isDescription and "description" or (group == "stats" and "stats" or "after")
        if lineGroup ~= group then
            layout:Gap(GROUP_GAP)
            group = lineGroup
        end
        if isDescription then
            layout:Text(line.leftText, "GameFontNormal", ns.EntryRows:RGB(line.leftColor or NORMAL_FONT_COLOR))
        else
            layout:Columns(line.leftText, line.rightText, line.leftColor, line.rightColor)
        end
    end
end

-- What its trainers ask: the usual cost, else the cheapest of them.
local function TrainingCost(record)
    if record.cost then
        return record.cost
    end
    local lowest
    for _, link in ipairs(record.links.taughtBy or {}) do
        if link.cost and link.cost > 0 then
            lowest = math.min(lowest or link.cost, link.cost)
        end
    end
    return lowest
end

function SpellBlock:Draw(layout, record)
    if loader:Wait(layout, record.id) then
        return
    end
    DrawLines(layout, record)
    local status, statusColor = Describe:GetSpellStatus(record)
    -- A pet's ability is every family's learning it, not the one skill line it is filed under.
    local families = Describe:GetPetFamilies(record)
    layout:Facts({
        { label = L["interface.encyclopedia.facts.status"], value = status, color = statusColor },
        { label = L["interface.encyclopedia.facts.class"], value = Describe:GetClasses(record) },
        { label = L["interface.encyclopedia.facts.petFamilies"], value = families },
        { label = L["interface.encyclopedia.facts.skillLine"], value = not families and Describe:GetSkillLine(record) },
        { label = L["interface.encyclopedia.facts.requiredLevel"], value = (Describe:GetRequiredLevel(record)) },
        { label = L["interface.encyclopedia.facts.trainingCost"], value = Describe:GetMoney(TrainingCost(record)) },
    })
end
