-- The Pets tab's filter dropdown, laid out as the Quests tab's (quests/filters.lua:
-- WowStyle1FilterDropdownTemplate, its text the game's "Filter"): a checkbox per filter
-- (state.lua's FILTERS), then a Families submenu, Check All and Uncheck All above a
-- checkbox per pet family, by name. The template's reset button, by the dropdown while
-- anything differs from the defaults, puts them back (the scope stays).

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local PetsTab = Encyclopedia.PetsTab
local State = PetsTab.State
local Catalog = PetsTab.Catalog

local Filters = {}
PetsTab.Filters = Filters

-- The pet families ({ id, name }), by name.
local function Families()
    local families = {}
    for _, familyID in ipairs(Encyclopedia.PetData:GetFamilies()) do
        families[#families + 1] = { id = familyID, name = Catalog:GetFamilyName(familyID) }
    end
    table.sort(families, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)
    return families
end

-- Check All and Uncheck All: the menu stays open, as it does for checkboxes.
local function SetAllFamilies(families, shown, changed)
    local hidden = State:Get().hidden
    for _, family in ipairs(families) do
        hidden[family.id] = not shown or nil
    end
    changed()
    return MenuResponse.Refresh
end

local function Generate(changed, rootDescription)
    for _, key in ipairs(State.FILTERS) do
        rootDescription:CreateCheckbox(L["interface.encyclopedia.petsTab.filters." .. key], function()
            return State:Get().filters[key]
        end, function()
            local filters = State:Get().filters
            filters[key] = not filters[key]
            changed()
        end)
    end
    if not Encyclopedia.PetData:IsAvailable() then
        return
    end
    local families = Families()
    local submenu = rootDescription:CreateButton(L["interface.encyclopedia.petsTab.families"])
    submenu:CreateButton(CHECK_ALL, function()
        return SetAllFamilies(families, true, changed)
    end)
    submenu:CreateButton(UNCHECK_ALL, function()
        return SetAllFamilies(families, false, changed)
    end)
    for _, family in ipairs(families) do
        submenu:CreateCheckbox(family.name, function()
            return not State:Get().hidden[family.id]
        end, function()
            local hidden = State:Get().hidden
            hidden[family.id] = not hidden[family.id] or nil
            changed()
        end)
    end
end

-- Sets up the dropdown (WowStyle1FilterDropdownTemplate): changed() runs as a filter
-- changes, or as they are reset.
function Filters:Setup(dropdown, changed)
    dropdown:SetupMenu(function(_, rootDescription)
        Generate(changed, rootDescription)
    end)
    dropdown:SetDefaultCallback(function()
        State:ResetFilters()
        changed()
    end)
    dropdown:SetIsDefaultCallback(function()
        return State:IsDefault()
    end)
end
