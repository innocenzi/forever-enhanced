-- The Options plugin ("#" by default, after its prefix only unless the
-- player puts it in every search): every option of the addon (each feature's
-- checkbox and its settings, as the Options pages list them), found by its
-- label, its feature's title or its English label, each with its feature and
-- page as its grey line (and the setting it sits under, for a label several
-- share: the palette's "Prefix") and its value on the right: a checkbox for
-- a toggle, the option chosen, the slider's value, the text. One that can't
-- be changed now (its feature off, the setting it needs unchecked) is grey,
-- as in Options.
--
-- Enter flips a toggle, the palette left open; on a dropdown, a list of
-- choices or a slider, it lists them among its actions (a check mark on
-- those chosen; a slider's value changed with Left and Right); on a text or
-- one greyed out, it opens Options on its page. Its other actions: Open in
-- Options, Reset to default.
--
-- Every change goes through the panel's own settings (ns.SettingsPanel), so
-- Options, the features and Quick setup follow.
--
-- The game's own options (Options' Game tab) come after ours, found by their
-- label and their category, which is their grey line ("Advanced (Combat)").
-- They're only read (ns.SettingsPanel:ForEachGameSetting), never changed
-- from here, and their values aren't shown: Enter opens Options on one,
-- scrolled to it, where the player changes it in the game's own panel.

local _, ns = ...
local L = ns.L

local Palette = ns:GetFeature("interface", "palette")

local Options = {}
Palette.Options = Options

local ICON = "Interface\\Icons\\Trade_Engineering"
-- The game's options: its own gear.
local GAME_ICON = "Interface\\Icons\\INV_Misc_Gear_01"

local function Panel()
    return ns.SettingsPanel
end

local function GetLabelKey(setting)
    if not setting.entry then
        return setting.feature:GetLocaleKey("title")
    end
    return Panel():GetLabelKey(setting.feature, setting.entry)
end

local function GetValue(setting)
    return setting.feature.db[setting.entry and setting.entry.key or "enabled"]
end

local function GetDefault(setting)
    if setting.entry then
        return setting.entry.default
    end
    return setting.feature.enabledByDefault
end

local function SetValue(setting, value)
    Panel():SetValue(setting.path, value)
end

-- Whether the player can change it now (Options greys it out otherwise).
local function IsEditable(setting)
    return not setting.entry or Panel():IsSettingInEffect(setting.feature, setting.entry)
end

local function OptionText(setting, option)
    return L[Panel():GetOptionKey(setting.feature, setting.entry, option)]
end

-- The value shown on the right, for what isn't a toggle.
local function ValueText(setting)
    local entry, value = setting.entry, GetValue(setting)
    if entry.type == "dropdown" then
        return OptionText(setting, value)
    elseif entry.type == "slider" then
        return Panel():FormatValue(setting.feature, entry, value)
    elseif entry.type == "multiselect" then
        local count = 0
        for _, option in ipairs(entry.options) do
            count = count + (value[option] and 1 or 0)
        end
        return L["interface.palette.options.chosen"]:format(count, #entry.options)
    elseif entry.type == "text" then
        return value
    end
end

-- Its grey line: its feature, its page if named otherwise, and for a label
-- several settings share (`strings`), the setting it sits under.
local function GetSubtitle(setting)
    local feature, entry = setting.feature, setting.entry
    local page = L["core.pages." .. setting.page]
    if not entry then
        return page
    end
    local featureTitle = L[feature:GetLocaleKey("title")]
    local where = featureTitle == page and page or featureTitle .. " " .. PARENS_TEMPLATE:format(page)
    local parentKey = entry.strings and entry.requires and next(entry.requires)
    if parentKey then
        for _, parent in ipairs(feature.settings) do
            if parent.key == parentKey then
                return L[Panel():GetLabelKey(feature, parent)] .. " " .. PARENS_TEMPLATE:format(where)
            end
        end
    end
    return where
end

local function OpenAction(setting)
    return {
        id = "options",
        title = L["interface.palette.actions.options"],
        run = function()
            Panel():OpenPage(setting.page)
        end,
    }
end

-- Reset to default, while it can be changed and isn't at its default.
local function ResetAction(setting)
    local entry, default = setting.entry, GetDefault(setting)
    if (entry and entry.type == "multiselect") or GetValue(setting) == default or not IsEditable(setting) then
        return nil
    end
    return {
        id = "reset",
        title = L["interface.palette.actions.reset"],
        keepOpen = true,
        run = function()
            SetValue(setting, default)
        end,
    }
end

-- The choices of a dropdown or a list of choices, checked when chosen.
local function ChoiceActions(setting)
    local entry, actions = setting.entry, {}
    for _, option in ipairs(entry.options) do
        local action = { id = "option." .. option, title = OptionText(setting, option), keepOpen = true }
        if entry.type == "dropdown" then
            action.checked = GetValue(setting) == option
            action.run = function()
                SetValue(setting, option)
            end
        else
            action.checked = GetValue(setting)[option] == true
            action.run = function()
                local selection = CopyTable(GetValue(setting))
                selection[option] = not selection[option]
                SetValue(setting, selection)
            end
        end
        table.insert(actions, action)
    end
    return actions
end

-- A slider's value, changed with Left and Right (Enter leaves it).
local function StepAction(setting)
    local entry = setting.entry
    return {
        id = "value",
        title = L["interface.palette.options.step"]:format(ValueText(setting)),
        OnStep = function(delta)
            local value = math.max(entry.min, math.min(entry.max, GetValue(setting) + delta * entry.step))
            SetValue(setting, value)
        end,
    }
end

local function GetActions(setting)
    local actions = {}
    local entry = setting.entry
    if not IsEditable(setting) then
        table.insert(actions, OpenAction(setting))
    elseif not entry or entry.type == "toggle" then
        table.insert(actions, {
            id = "toggle",
            title = L[GetValue(setting) and "interface.palette.actions.uncheck" or "interface.palette.actions.check"],
            keepOpen = true,
            run = function()
                SetValue(setting, not GetValue(setting))
            end,
        })
        table.insert(actions, OpenAction(setting))
    elseif entry.type == "dropdown" or entry.type == "multiselect" then
        for _, action in ipairs(ChoiceActions(setting)) do
            table.insert(actions, action)
        end
        table.insert(actions, OpenAction(setting))
    elseif entry.type == "slider" then
        table.insert(actions, StepAction(setting))
        table.insert(actions, OpenAction(setting))
    else
        table.insert(actions, OpenAction(setting))
    end
    local reset = ResetAction(setting)
    if reset then
        table.insert(actions, reset)
    end
    return actions
end

local function Result(setting, title, score)
    local entry = setting.entry
    local editable = IsEditable(setting)
    local toggle = not entry or entry.type == "toggle"
    local listed = entry and (entry.type == "dropdown" or entry.type == "multiselect" or entry.type == "slider")
    return {
        id = setting.path,
        title = title,
        subtitle = GetSubtitle(setting),
        icon = ICON,
        disabled = not editable,
        checked = toggle and GetValue(setting) == true or nil,
        value = not toggle and ValueText(setting) or nil,
        valueColor = ns.EntryRows.SUBTITLE_COLOR,
        score = score,
        -- Enter lists a dropdown's choices (or a slider's value) instead.
        listsActions = editable and listed or nil,
        GetActions = function()
            return GetActions(setting)
        end,
    }
end

-- One of the game's options: Options opened on it.
local function GameResult(category, label, score)
    local categoryID = category:GetID()
    return {
        id = "game:" .. tostring(categoryID) .. ":" .. label,
        title = label,
        subtitle = category:GetQualifiedName(),
        icon = GAME_ICON,
        score = score,
        actions = {
            {
                id = "options",
                title = L["interface.palette.actions.options"],
                run = function()
                    Panel():Open(categoryID, label)
                end,
            },
        },
    }
end

-- The game's options matching `prepared` (every one for nil), added to `found`.
local function AddGameOptions(found, prepared)
    Panel():ForEachGameSetting(function(category, label)
        local score = 0
        if prepared then
            score = ns:ScoreSearchWithAliases(
                prepared,
                ns:FoldSearchText(label),
                ns:FoldSearchText(category:GetQualifiedName()),
                true
            )
        end
        if not prepared or score > 0 then
            table.insert(found, GameResult(category, label, score))
        end
    end)
end

-- Every option matching folded `query` (every one for ""), in the pages'
-- order, the game's after ours.
function Options:Search(query)
    local prepared = query ~= "" and ns:PrepareSearch(query)
    local found = {}
    for _, setting in ipairs(Panel():GetAllSettings()) do
        local labelKey = GetLabelKey(setting)
        local title = L[labelKey]
        local score = 0
        if prepared then
            local aliases = { ns:FoldSearchText(L[setting.feature:GetLocaleKey("title")]) }
            local english = ns:GetLocaleString("enUS", labelKey)
            if english then
                table.insert(aliases, ns:FoldSearchText(english))
            end
            score = ns:ScoreSearchWithAliases(prepared, ns:FoldSearchText(title), aliases, true)
        end
        if not prepared or score > 0 then
            table.insert(found, Result(setting, title, score))
        end
    end
    AddGameOptions(found, prepared)
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "options",
    order = 40,
    prefix = "#",
    -- Every feature's own checkbox is named like the feature: in every
    -- search, it would come before the feature's commands.
    root = false,
    -- A setting's actions are its values: Hide has no place among them.
    hideable = false,
    Search = function(query)
        return Options:Search(query)
    end,
})
