-- The Quests tab's filter dropdown, as Blizzard's collection journals lay
-- theirs out (WowStyle1FilterDropdownTemplate, its text the game's
-- "Filter"): the statuses listed at the top, checkboxes; under a divider,
-- a checkbox listing every step of quest chains (query.lua); a Quest types
-- submenu, Check All and Uncheck All above a checkbox per kind; a Sort By
-- submenu, a radio per order (the game's Status and Level). The template's
-- reset button, by the dropdown while anything differs from the defaults,
-- puts them back (the scope stays).

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local QuestsTab = Encyclopedia.QuestsTab
local State = QuestsTab.State

local Filters = {}
QuestsTab.Filters = Filters

-- Check All and Uncheck All: the menu stays open, as it does for checkboxes
-- (Blizzard_Menu's own response for them).
local function SetAllKinds(checked, changed)
    local kinds = State:Get().kinds
    for _, kind in ipairs(State.KINDS) do
        kinds[kind] = checked
    end
    changed()
    return MenuResponse.Refresh
end

local function Generate(changed, rootDescription)
    for _, status in ipairs(State.STATUSES) do
        rootDescription:CreateCheckbox(L["interface.encyclopedia.questsTab.status." .. status], function()
            return State:Get().show[status]
        end, function()
            local show = State:Get().show
            show[status] = not show[status]
            changed()
        end)
    end

    rootDescription:CreateDivider()
    rootDescription:CreateCheckbox(L["interface.encyclopedia.questsTab.everyStep"], function()
        return State:Get().everyStep
    end, function()
        local state = State:Get()
        state.everyStep = not state.everyStep
        changed()
    end)

    local types = rootDescription:CreateButton(L["interface.encyclopedia.questsTab.questTypes"])
    types:CreateButton(CHECK_ALL, function()
        return SetAllKinds(true, changed)
    end)
    types:CreateButton(UNCHECK_ALL, function()
        return SetAllKinds(false, changed)
    end)
    for _, kind in ipairs(State.KINDS) do
        types:CreateCheckbox(L["interface.encyclopedia.questsTab.kinds." .. kind], function()
            return State:Get().kinds[kind]
        end, function()
            local kinds = State:Get().kinds
            kinds[kind] = not kinds[kind]
            changed()
        end)
    end

    -- Named as the pet journal's Sort By submenu names its orders.
    local labels = { status = STATUS, level = LEVEL }
    local sort = rootDescription:CreateButton(RAID_FRAME_SORT_LABEL)
    for _, order in ipairs(State.SORTS) do
        sort:CreateRadio(labels[order], function()
            return State:Get().sort == order
        end, function()
            State:Get().sort = order
            changed()
        end)
    end
end

-- Sets up the dropdown (WowStyle1FilterDropdownTemplate): changed() runs as
-- a filter changes, or as they are reset.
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
