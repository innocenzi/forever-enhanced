-- The fake client's console variables and the settings panel (Options).
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- Console variables live in world.cvars.

local world, client = ...

-- Console variables ------------------------------------------------------------
-- world.cvars holds string values by lower-case name: like the client, names
-- are case-insensitive, and only known CVars can be set. Setting one fires
-- CVAR_UPDATE at once (the client's handlers run synchronously), with the name
-- as given. world.combatCVarWrites lists the names set during combat.

world.cvars = {
    outlinemodeshowlooteffectwhendisabled = "0",
    graphicsquality = "5",
    softtargetinteract = "1",
    softtargetinteractrange = "10",
    softtargetinteractarc = "0",
    softtargetinteractonlyinrange = "1",
    softtargeticongameobject = "0",
    softtargeticoninteract = "1",
    softtargetnameplateinteract = "0",
    nameplateshowall = "0",
    nameplateshowenemies = "1",
    nameplateshowfriendlynpcs = "0",
    -- Secure action buttons act on a key press (SecureActionButtonOnClick).
    actionbuttonusekeydown = "1",
}
world.combatCVarWrites = {}

C_CVar = {
    GetCVar = function(name)
        return world.cvars[name:lower()]
    end,
    SetCVar = function(name, value)
        local key = name:lower()
        assert(world.cvars[key], "unknown cvar " .. name)
        value = tostring(value)
        world.cvars[key] = value
        if world.inCombat then
            table.insert(world.combatCVarWrites, name)
        end
        world:Fire("CVAR_UPDATE", name, value)
        if key:find("^softtarget") then
            world:QueueSoftInteractRefresh()
        end
    end,
}

-- Settings panel -----------------------------------------------------------------

local Setting = {}
Setting.__index = Setting

function Setting:SetValueChangedCallback(callback)
    self.callback = callback
end

function Setting:GetValue()
    if self.getValue then
        return self.getValue()
    end
    return self.tbl[self.key]
end

function Setting:SetValue(value)
    if self.setValue then
        -- Like Blizzard's, a proxy is only written when the value differs.
        if self.getValue() ~= value then
            self.setValue(value)
        end
    else
        self.tbl[self.key] = value
    end
    if self.callback then
        self.callback(self, value)
    end
end

function Setting:GetDefaultValue()
    return self.default
end

local Initializer = {}
Initializer.__index = Initializer

-- Like Blizzard's, the parent is kept in `parentInitializer`, which the settings
-- search reads outside the rows' secure calls (a value an addon wrote there
-- taints it); rows read it through GetParentInitializer.
function Initializer:SetParentInitializer(parent, predicate)
    self.parentInitializer = parent
    if predicate then
        self:AddModifyPredicate(predicate)
    end
end

function Initializer:GetParentInitializer()
    return self.parentInitializer
end

-- Like Blizzard's: one 15 px step when the parent is on the page, at any depth
-- (rows are always shown on their own page here).
function Initializer:GetIndent()
    return self:GetParentInitializer() and 15 or 0
end

function Initializer:AddModifyPredicate(predicate)
    self.predicate = predicate
end

-- Like Blizzard's: the row re-evaluates its state when one of these settings
-- (by variable, CVar or not) changes.
function Initializer:AddEvaluateStateCVar(variable)
    self.evaluateStateCVars = self.evaluateStateCVars or {}
    table.insert(self.evaluateStateCVars, variable)
end

local function NewCategory(name)
    local category = {
        name = name,
        items = {},
        GetID = function()
            return name
        end,
        GetName = function()
            return name
        end,
        GetCategorySet = function(self)
            return self.registered and Settings.CategorySet.AddOns or Settings.CategorySet.Game
        end,
    }
    table.insert(world.categories, category)
    local layout = {
        AddInitializer = function(_, initializer)
            table.insert(category.items, initializer)
        end,
    }
    return category, layout
end

local function AddInitializer(category, initializer)
    setmetatable(initializer, Initializer)
    table.insert(category.items, initializer)
    return initializer
end

local function NewSetting(variable, varType, fields)
    assert(not world.settings[variable], "duplicate setting variable " .. variable)
    assert(type(fields.name) == "string" and type(fields.default) == varType, "malformed setting " .. variable)
    local setting = setmetatable(fields, Setting)
    world.settings[variable] = setting
    return setting
end

MinimalSliderWithSteppersMixin = { Label = { Right = 3 } }

Settings = {
    VarType = { Boolean = "boolean", String = "string", Number = "number" },
    RegisterVerticalLayoutCategory = NewCategory,
    RegisterVerticalLayoutSubcategory = function(_, name)
        return NewCategory(name)
    end,
    CategorySet = { Game = 1, AddOns = 2 },
    -- Options' AddOns tab, after its Game tab (SettingsPanel:GetAllCategories).
    RegisterAddOnCategory = function(category)
        category.registered = true
        table.insert(world.settingsPages, category)
    end,
    RegisterAddOnSetting = function(_, variable, key, tbl, varType, name, default)
        if tbl[key] == nil then
            tbl[key] = default
        end
        return NewSetting(variable, varType, { key = key, tbl = tbl, name = name, default = default })
    end,
    -- A setting over get/set functions instead of a saved table (e.g. a Quick setup row).
    RegisterProxySetting = function(_, variable, varType, name, default, getValue, setValue)
        return NewSetting(
            variable,
            varType,
            { name = name, default = default, getValue = getValue, setValue = setValue }
        )
    end,
    -- Blizzard's builders: rows with Blizzard's templates, whose frames its own pages reuse.
    CreateCheckbox = function(category, setting, tooltip)
        return AddInitializer(
            category,
            { template = "SettingsCheckboxControlTemplate", setting = setting, tooltip = tooltip }
        )
    end,
    CreateDropdown = function(category, setting, getOptions, tooltip)
        return AddInitializer(category, {
            template = "SettingsDropdownControlTemplate",
            setting = setting,
            tooltip = tooltip,
            options = getOptions(),
        })
    end,
    CreateSliderOptions = function(minValue, maxValue, step)
        return {
            minValue = minValue,
            maxValue = maxValue,
            step = step,
            SetLabelFormatter = function(self, _, formatter)
                self.formatter = formatter
            end,
        }
    end,
    CreateSlider = function(category, setting, sliderOptions, tooltip)
        return AddInitializer(category, {
            template = "SettingsSliderControlTemplate",
            setting = setting,
            tooltip = tooltip,
            slider = sliderOptions,
        })
    end,
    -- A row with any template: created, then registered to the category. `options`
    -- is what the template's control reads: a function returning a dropdown's
    -- options (kept here as the options it returns at build time, and as
    -- `getOptions`, which the dropdown calls again each time it opens), or a
    -- slider's options.
    CreateControlInitializer = function(template, setting, options, tooltip)
        assert(template, "missing template")
        local initializer = { template = template, setting = setting, tooltip = tooltip }
        if type(options) == "function" then
            initializer.options = options()
            initializer.getOptions = options
        elseif options then
            initializer.slider = options
        end
        return setmetatable(initializer, Initializer)
    end,
    CreateSettingInitializerData = function(setting, options, tooltip)
        return { setting = setting, name = setting.name, options = options or {}, tooltip = tooltip }
    end,
    CreateSettingInitializer = function(template, data)
        assert(template, "missing template")
        return setmetatable(
            { template = template, setting = data.setting, tooltip = data.tooltip, data = data },
            Initializer
        )
    end,
    -- A row without a setting (headers, buttons): `data` is what its template reads.
    CreateElementInitializer = function(template, data)
        assert(template, "missing template")
        return setmetatable(
            { template = template, header = data.name, tooltip = data.tooltip, data = data },
            Initializer
        )
    end,
    RegisterInitializer = function(category, initializer)
        table.insert(category.items, initializer)
    end,
    -- Through C_SettingsUtil.OpenSettingsPanel, whose SETTINGS_PANEL_OPEN
    -- Blizzard's panel handles (Blizzard_SettingsPanel.lua): on that category,
    -- or where the player left it (world.openedSettings is then false).
    OpenToCategory = function(categoryID, scrollToElementName)
        world.openedSettings = categoryID or false
        world.openedSettingsRow = scrollToElementName
        SettingsPanel:Show()
    end,
    -- Options of a dropdown: radio buttons (Add), or checkboxes over a bit mask
    -- (AddCheckbox: value n is bit n - 1, see world:CheckSettingOption).
    CreateControlTextContainer = function()
        local data = {}
        return {
            Add = function(_, value, label, tooltip)
                local option = { value = value, label = label, tooltip = tooltip }
                table.insert(data, option)
                return option
            end,
            AddCheckbox = function(_, value, label, tooltip)
                local option = { value = value, label = label, tooltip = tooltip, checkbox = true }
                table.insert(data, option)
                return option
            end,
            GetData = function()
                return data
            end,
        }
    end,
}

function CreateSettingsListSectionHeaderInitializer(name, tooltip)
    return { template = "SettingsListSectionHeaderTemplate", header = name, tooltip = tooltip }
end

function world:Setting(path)
    return assert(self.settings["ForeverEnhanced." .. path], "no setting " .. path)
end

-- The settings row of `setting`: its initializer.
local function SettingRow(setting)
    for _, category in ipairs(world.categories) do
        for _, item in ipairs(category.items) do
            if item.setting == setting then
                return item
            end
        end
    end
    error("no row for setting " .. setting.name)
end

-- The settings row of the setting at `path`: its initializer.
function world:SettingRow(path)
    return SettingRow(self:Setting(path))
end

-- Checks (or unchecks) the option labeled `label` in the checkbox dropdown of
-- the setting at `path`, like a click in its menu (Blizzard's
-- Settings.CreateDropdownOptionInserter: the option's bit flips in the mask).
function world:CheckSettingOption(path, label, checked)
    local setting = self:Setting(path)
    for _, option in ipairs(SettingRow(setting).options) do
        if option.checkbox and option.label == label then
            local flag = math.floor(2 ^ (option.value - 1))
            local mask = setting:GetValue()
            if (bit.band(mask, flag) ~= 0) ~= checked then
                setting:SetValue(checked and mask + flag or mask - flag)
            end
            return
        end
    end
    error("no option " .. label .. " in " .. path)
end

-- The settings panel's button row labeled `label`: its initializer (`data.buttonClick`,
-- `predicate`) and the category it's on.
-- The checkbox labeled `label` that has a button beside it.
function world:SettingsButton(label)
    for _, category in ipairs(self.categories) do
        for _, item in ipairs(category.items) do
            if item.data and item.data.OnButtonClick and item.data.name == label then
                return item, category
            end
        end
    end
    error("no settings button " .. tostring(label))
end

Settings.GetValue = function(name)
    assert(name == "lockActionBars", "unmodelled setting " .. name)
    return world.lockActionBars
end

SettingsPanel = CreateFrame("Frame", "SettingsPanel")

-- Options' pages, top-level ones only: the Game tab's, then the AddOns tab's
-- (Settings.RegisterAddOnCategory, world:InstallAddOnPage).
world.settingsPages = {
    {
        GetID = function()
            return 1
        end,
        GetName = function()
            return "Controls"
        end,
        GetCategorySet = function()
            return Settings.CategorySet.Game
        end,
        GetSubcategories = function()
            return {}
        end,
        GetQualifiedName = function()
            return "Controls"
        end,
    },
}

function SettingsPanel:GetAllCategories()
    return world.settingsPages
end

-- Blizzard_SettingsLayouts.lua's layout types.
SettingsLayoutMixin = { LayoutType = { Vertical = 1, Canvas = 2 } }

-- The Game tab's lists of rows, by category (world:AddGameOption).
world.gameLayouts = {}
function SettingsPanel:GetLayout(category)
    return world.gameLayouts[category]
end

-- The Game tab's categories, by name.
local gameCategories = {}

-- Like Blizzard's SettingsCategoryMixin, for the Game tab's categories.
local function GameCategory(name, parent)
    local category = {
        subcategories = {},
        GetID = function()
            return name
        end,
        GetName = function()
            return name
        end,
        GetCategorySet = function()
            return Settings.CategorySet.Game
        end,
        GetSubcategories = function(self)
            return self.subcategories
        end,
        GetQualifiedName = function()
            return parent and ("%s (%s)"):format(name, parent:GetName()) or name
        end,
    }
    world.gameLayouts[category] = {
        initializers = {},
        GetLayoutType = function()
            return SettingsLayoutMixin.LayoutType.Vertical
        end,
        GetInitializers = function(self)
            return self.initializers
        end,
    }
    if parent then
        table.insert(parent.subcategories, category)
    else
        table.insert(world.settingsPages, #world.settingsPages, category)
    end
    gameCategories[name] = category
    return category
end

-- One of the game's options, labeled `label`, on the Game tab's page
-- `categoryName` (created, under `parentName` if given): a row as Blizzard's
-- layouts hold it ({ data = { name, setting } }).
function world:AddGameOption(categoryName, label, parentName)
    local parent = parentName and (gameCategories[parentName] or GameCategory(parentName))
    local category = gameCategories[categoryName] or GameCategory(categoryName, parent)
    table.insert(world.gameLayouts[category].initializers, { data = { name = label, setting = {} } })
end

-- Another addon's page of Options, named `name` (color codes and all).
function world:InstallAddOnPage(name)
    Settings.RegisterAddOnCategory(Settings.RegisterVerticalLayoutCategory(name))
end
