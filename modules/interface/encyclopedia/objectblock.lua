-- An object's own lines in the details pane: its facts (what it is, the
-- professions it serves, the skill it needs) in the pane's grid.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local ObjectBlock = {}
Encyclopedia.ObjectBlock = ObjectBlock

function ObjectBlock:Draw(layout, record)
    local professions = {}
    for _, profession in ipairs(Describe:GetFocusProfessions(record)) do
        local icon = profession.icon and ("|T%s:14:14:0:0|t "):format(profession.icon) or ""
        professions[#professions + 1] = icon .. profession.name
    end
    layout:Facts({
        { label = L["interface.encyclopedia.facts.object"], value = Describe:GetServiceName(record) },
        { label = L["interface.encyclopedia.facts.professions"], value = table.concat(professions, "\n") },
        { label = L["interface.encyclopedia.facts.skill"], value = Describe:GetSkill(record) },
    })
end
