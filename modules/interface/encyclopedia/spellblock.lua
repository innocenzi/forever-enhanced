-- A spell's own lines, from the client's tooltip data
-- (C_TooltipInfo.GetSpellByID: the game's lines, none of any addon's), laid
-- out in the details pane rather than shown as a tooltip:
--   stats        its cost and range, cast time and cooldown: left and right
--                on one line, in the game's colors, as its tooltip pairs them;
--   description  what it does, in gold, wrapped;
--   then         what else the tooltip says after it, in its colors;
--   facts        the classes learning it, its skill line (and the skill a
--                recipe needs), the level it needs and what trainers ask, in
--                the details pane's grid.
-- Its name and rank are the header's. A spell whose data hasn't loaded says
-- so, and its data is asked for; once it loads (SPELL_DATA_LOAD_RESULT), its
-- record is merged again and drawn again, in the details and the results. A
-- spell whose data fails to load is asked for once: it is drawn without its
-- lines.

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

-- The spell waited for, drawn again once its data loads.
local waiting
-- Spells whose data failed to load: never asked for again.
local failed = {}
local listener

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

-- Sorts the lines into the groups drawn, in order: those before the
-- description, the description, those after it.
local function Group(lines)
    local groups = { stats = {}, description = {}, after = {} }
    for _, line in ipairs(lines) do
        if line.type == LineType.SpellDescription then
            table.insert(groups.description, line)
        elseif #groups.description > 0 then
            table.insert(groups.after, line)
        else
            table.insert(groups.stats, line)
        end
    end
    return groups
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
    if not C_Spell.IsSpellDataCached(record.id) and not failed[record.id] then
        waiting = record.id
        listener:Start()
        C_Spell.RequestLoadSpellData(record.id)
        layout:Text(L["interface.encyclopedia.loading"], "GameFontDisable")
        return
    end
    local groups = Group(Lines(record))
    for _, line in ipairs(groups.stats) do
        layout:Columns(line.leftText, line.rightText, line.leftColor, line.rightColor)
    end
    if #groups.description > 0 then
        layout:Gap(GROUP_GAP)
        for _, line in ipairs(groups.description) do
            layout:Text(line.leftText, "GameFontNormal", Describe:RGB(line.leftColor or NORMAL_FONT_COLOR))
        end
    end
    if #groups.after > 0 then
        layout:Gap(GROUP_GAP)
        for _, line in ipairs(groups.after) do
            layout:Columns(line.leftText, line.rightText, line.leftColor, line.rightColor)
        end
    end
    local level = record.requiredLevel and record.requiredLevel > 1 and tostring(record.requiredLevel) or nil
    layout:Facts({
        { label = L["interface.encyclopedia.facts.class"], value = Describe:GetClasses(record) },
        { label = L["interface.encyclopedia.facts.skillLine"], value = Describe:GetSkillLine(record) },
        { label = L["interface.encyclopedia.facts.requiredLevel"], value = level },
        { label = L["interface.encyclopedia.facts.trainingCost"], value = Describe:GetCost(TrainingCost(record)) },
    })
end

-- The feature went off: no spell waited for.
function SpellBlock:Stop()
    waiting = nil
    wipe(failed)
    listener:Stop()
end

listener = ns:CreateEventListener({
    SPELL_DATA_LOAD_RESULT = function(self, spellID, success)
        if spellID ~= waiting then
            return
        end
        waiting = nil
        self:Stop()
        if not success then
            failed[spellID] = true
        end
        -- Merged again: its rank may come with its data.
        Encyclopedia.Sources:Forget("spell", spellID)
        local shown = Encyclopedia.Details:GetShown()
        if shown and shown.kind == "spell" and shown.id == spellID then
            Encyclopedia.Details:Show(shown.kind, shown.id, shown.ids)
        end
        Encyclopedia.Window:RedrawEntry("spell", spellID)
    end,
})
