-- Builds the Options > AddOns panel from the registered pages and features:
-- the only place for settings. Features never call the Settings API
-- themselves (reading a Blizzard setting the way Blizzard's own code does,
-- Settings.GetValue("lockActionBars"), is fine).
--
-- Root page: language, then the Quick setup rows (core/quicksetup.lua).
-- One subcategory per page of ns.PAGES (core/pages.lua), holding the features
-- that name it, in their order: first the features without settings, under a
-- General header, each a single checkbox named after the feature; then per
-- feature with settings, a
-- section header, an "Enable" checkbox, and the feature's schema entries as
-- its children (the `controls` table below documents each entry type; a
-- feature's `settings` may be a function: ns:RegisterFeature, core/addon.lua).
-- A feature's action (`action = key`) is a button beside its checkbox, usable
-- while checked, that calls feature:OnAction(key); a toggle entry's action is
-- one beside the entry's checkbox. It is for options a list of values can't
-- express (the swaps editor, combat/swaps/editor.lua; combat.errors' Choose
-- spells, on its toggle).
-- Every row, headers included, is one of our own templates (settings.xml),
-- never one of Blizzard's builders', whose rows would leave Blizzard's own
-- pages tainted: see TEMPLATES and SetParent below.
--
-- Labels come from locale keys by convention:
--   core.pages.<page>
--   <module>.<feature>.title, <module>.<feature>.description
--   <module>.<feature>.<key>, <module>.<feature>.<key>.tooltip (optional)
--   <module>.<feature>.<key>.<option> for each dropdown or multiselect option
--   <module>.<feature>.<key>.<option>.tooltip for a multiselect option (optional)
--   <module>.<feature>.<key>.format for a slider's value label (optional)
--   <module>.<feature>.<key>.default for an entry without a `default` (a
--     text in the player's language)
--   <module>.<feature>.<key> is also an action's button text
-- An entry's `strings = "<locale key>"` replaces <module>.<feature>.<key> for
-- its label, tooltip, options, format and default (its path stays the same),
-- and `optionStrings` for its options alone (options several entries share:
-- the palette's plugin modes).
--
-- An entry with `requires = { key = value }` (a single setting) sits under
-- that earlier entry, indented one step further, and is greyed out unless it
-- has that value (or one of them, for a list of values: `{ key = { a, b } }`,
-- a dropdown's) and that entry is editable, up the chain.
--
-- An entry with `needs = "<module>.<feature>"` or `"<module>.<feature>.<key>"`
-- only works while that other feature is on (and that toggle of it checked,
-- and editable): it's greyed out otherwise, wherever that feature's page is,
-- and its tooltip ends with what it needs (core.needs, core.needsSetting:
-- "Requires <setting> in <feature>."), e.g. Deposit marked items, of
-- inventory.transfers, needs inventory.marks.bank. Declare it whenever a
-- setting silently depends on another feature; prefer code that works
-- without it (Tracked recipes withdraws with inventory.transfers off).

local _, ns = ...

local L = ns.L

local SettingsPanel = {}
ns.SettingsPanel = SettingsPanel

local VARIABLE_PREFIX = "ForeverEnhanced."
-- Our rows, defined in settings.xml: Blizzard's own under our names, so their
-- pages never reuse (and run tainted in) frames our rows used. The list pools
-- row frames by template, and a Blizzard row reusing one of ours gets its
-- protected calls blocked (e.g. the Discord voice option on the Audio page).
-- So every row, headers included, uses one of these, never Blizzard's builders
-- (Settings.CreateCheckbox, ...). Rows are added with
-- Settings.RegisterInitializer, never layout:AddInitializer, and nested with
-- SetParent below, never SetParentInitializer, which taints the settings search.
local TEMPLATES = {
    header = "ForeverEnhancedSettingsSectionHeaderTemplate",
    checkbox = "ForeverEnhancedSettingsCheckboxControlTemplate",
    dropdown = "ForeverEnhancedSettingsDropdownControlTemplate",
    slider = "ForeverEnhancedSettingsSliderControlTemplate",
    text = "ForeverEnhancedSettingsTextControlTemplate",
    checkboxWithButton = "ForeverEnhancedSettingsCheckboxWithButtonControlTemplate",
    binding = "ForeverEnhancedSettingsBindingControlTemplate",
}
local TEXT_MAX_LETTERS = 200

local function OptionalText(key)
    return rawget(L, key)
end

-- Adds a control row for `setting` with our template of that kind. `options`:
-- a function returning a dropdown's options, or a slider's options.
local function AddControl(category, kind, setting, options, tooltip)
    local initializer = Settings.CreateControlInitializer(TEMPLATES[kind], setting, options, tooltip)
    Settings.RegisterInitializer(category, initializer)
    return initializer
end

local function AddCheckbox(category, setting, tooltip)
    return AddControl(category, "checkbox", setting, nil, tooltip)
end

-- A checkbox for `setting` with the button of the feature's action `action`
-- beside it, usable while checked (and while the row is editable).
local function AddCheckboxWithButton(category, setting, tooltip, feature, action)
    local data = Settings.CreateSettingInitializerData(setting, nil, tooltip)
    data.buttonText = L[feature:GetLocaleKey(action)]
    data.OnButtonClick = function()
        feature:OnAction(action)
    end
    data.clickRequiresSet = true
    local initializer = Settings.CreateSettingInitializer(TEMPLATES.checkboxWithButton, data)
    Settings.RegisterInitializer(category, initializer)
    return initializer
end

local function AddSectionHeader(category, name, tooltip)
    local initializer = Settings.CreateElementInitializer(TEMPLATES.header, { name = name, tooltip = tooltip })
    Settings.RegisterInitializer(category, initializer)
end

-- Text row: Blizzard's settings have no edit box control, so settings.xml
-- defines a row built like theirs (SettingsControlMixin) with this mixin on top.
local TextControlMixin = {}
SettingsPanel.TextControlMixin = TextControlMixin

function TextControlMixin:OnLoad()
    SettingsControlMixin.OnLoad(self)

    local editBox = CreateFrame("EditBox", nil, self, "InputBoxTemplate")
    editBox:SetHeight(22)
    editBox:SetPoint("LEFT", self, "CENTER", -75, 0)
    editBox:SetPoint("RIGHT", self, "RIGHT", -20, 0)
    editBox:SetAutoFocus(false)
    editBox:SetMaxLetters(TEXT_MAX_LETTERS)
    editBox:SetScript("OnEnterPressed", function(box)
        box:ClearFocus()
    end)
    editBox:SetScript("OnEscapePressed", function(box)
        box:SetText(self:GetSetting():GetValue())
        box:ClearFocus()
    end)
    editBox:SetScript("OnEditFocusLost", function(box)
        box:HighlightText(0, 0)
        self:Commit()
    end)
    editBox:SetScript("OnEnter", function()
        self.Tooltip:OnEnter()
    end)
    editBox:SetScript("OnLeave", function()
        self.Tooltip:OnLeave()
    end)
    self.EditBox = editBox
end

function TextControlMixin:Init(initializer)
    SettingsControlMixin.Init(self, initializer)
    self:ShowValue(self:GetSetting():GetValue())
    self:EvaluateState()
end

function TextControlMixin:Release()
    -- Commits a pending edit while the row still knows its setting.
    self.EditBox:ClearFocus()
    SettingsControlMixin.Release(self)
end

function TextControlMixin:ShowValue(value)
    self.EditBox:SetText(value)
    self.EditBox:SetCursorPosition(0)
end

-- A blank text restores the default.
function TextControlMixin:Commit()
    if not self.data then
        return
    end
    local setting = self:GetSetting()
    local text = self.EditBox:GetText()
    if not text:find("%S") then
        text = setting:GetDefaultValue()
    end
    if text ~= setting:GetValue() then
        setting:SetValue(text)
    end
    self:ShowValue(setting:GetValue())
end

-- The setting changed elsewhere (e.g. the Defaults button).
function TextControlMixin:SetValue(value)
    if not self.EditBox:HasFocus() then
        self:ShowValue(value)
    end
end

function TextControlMixin:EvaluateState()
    SettingsListElementMixin.EvaluateState(self)
    local enabled = self:IsEnabled()
    self.EditBox:SetEnabled(enabled)
    self:DisplayEnabled(enabled)
end

-- Key binding row: our own button, built like the Keybindings page's (whose
-- rows and listener are Blizzard's: driving them from here would taint them).
-- Left Click, then a key (with its modifiers) or a mouse button other than
-- the left and right ones binds it; Escape, Left or Right Click cancels.
-- Right Click clears the key. The setting's value is the key ("" for none).
local BindingControlMixin = {}
SettingsPanel.BindingControlMixin = BindingControlMixin

function BindingControlMixin:OnLoad()
    SettingsControlMixin.OnLoad(self)

    local button = CreateFrame("Button", nil, self, "UIMenuButtonStretchTemplate")
    button:SetSize(200, 22)
    button:SetPoint("LEFT", self, "CENTER", -80, 0)
    button:SetNormalFontObject(GameFontHighlightSmall)
    button:SetHighlightFontObject(GameFontHighlightSmall)
    button:SetDisabledFontObject(GameFontDisableSmall)
    local selected = button:CreateTexture(nil, "OVERLAY")
    selected:SetTexture("Interface\\Buttons\\UI-Silver-Button-Select")
    selected:SetBlendMode("ADD")
    selected:SetSize(200, 20)
    selected:SetPoint("CENTER", 0, -3)
    selected:Hide()
    self.Selected = selected
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:EnableKeyboard(false)
    button:SetScript("OnClick", function(_, mouseButton)
        self:OnButtonClick(mouseButton)
    end)
    button:SetScript("OnKeyDown", function(_, key)
        self:OnKeyDown(key)
    end)
    button:SetScript("OnHide", function()
        self:StopListening()
    end)
    button:SetScript("OnEnter", function()
        self.Tooltip:OnEnter()
    end)
    button:SetScript("OnLeave", function()
        self.Tooltip:OnLeave()
    end)
    self.Button = button
end

function BindingControlMixin:Init(initializer)
    SettingsControlMixin.Init(self, initializer)
    self:StopListening()
    self:EvaluateState()
end

function BindingControlMixin:Release()
    self:StopListening()
    SettingsControlMixin.Release(self)
end

function BindingControlMixin:ShowValue()
    local text
    if self.listening then
        text = L["core.binding.listening"]
    else
        local key = self.data and self:GetSetting():GetValue() or ""
        text = key ~= "" and GetBindingText(key) or GRAY_FONT_COLOR:WrapTextInColorCode(NOT_BOUND)
    end
    self.Button:SetText(text)
end

-- The setting changed elsewhere (e.g. the Defaults button).
function BindingControlMixin:SetValue()
    self:ShowValue()
end

function BindingControlMixin:StartListening()
    self.listening = true
    self.Button:EnableKeyboard(true)
    self.Button:RegisterForClicks("AnyUp")
    self.Selected:Show()
    self:ShowValue()
end

function BindingControlMixin:StopListening()
    self.listening = false
    self.Button:EnableKeyboard(false)
    self.Button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    self.Selected:Hide()
    self:ShowValue()
end

-- Bindings can't change in combat.
function BindingControlMixin:Bind(key)
    self:StopListening()
    if not InCombatLockdown() then
        self:GetSetting():SetValue(CreateKeyChordStringUsingMetaKeyState(key))
    end
end

function BindingControlMixin:OnButtonClick(mouseButton)
    if self.listening then
        if mouseButton == "LeftButton" or mouseButton == "RightButton" then
            self:StopListening()
        else
            self:Bind(GetConvertedKeyOrButton(mouseButton))
        end
    elseif not InCombatLockdown() then
        if mouseButton == "RightButton" then
            self:GetSetting():SetValue("")
        else
            self:StartListening()
        end
    end
end

function BindingControlMixin:OnKeyDown(key)
    if not self.listening then
        return
    end
    if key == "ESCAPE" then
        self:StopListening()
    elseif not IsKeyPressIgnoredForBinding(key) then
        self:Bind(key)
    end
end

function BindingControlMixin:EvaluateState()
    SettingsListElementMixin.EvaluateState(self)
    local enabled = self:IsEnabled()
    if not enabled then
        self:StopListening()
    end
    self.Button:SetEnabled(enabled)
    self:DisplayEnabled(enabled)
end

-- A binding's setting: a proxy over the game's key bindings, the value being
-- the binding's first key ("" for none). Setting a key replaces that first
-- key (any other stays), takes the key from the action it was bound to (the
-- game's warning says which), and saves the bindings like the Keybindings
-- page. Nothing changes in combat, when the game refuses it.
local function RegisterBindingSetting(category, path, entry, label)
    local function GetKey()
        return GetBindingKey(entry.binding) or ""
    end
    local function SetKey(key)
        local old = GetBindingKey(entry.binding)
        if InCombatLockdown() or (old or "") == key then
            return
        end
        local replaced = key ~= "" and GetBindingAction(key) or ""
        if old then
            SetBinding(old)
        end
        if key ~= "" then
            SetBinding(key, entry.binding)
        end
        SaveBindings(GetCurrentBindingSet())
        if replaced ~= "" and replaced ~= entry.binding then
            ns:Warning(KEY_UNBOUND_ERROR:format(GetBindingName(replaced)))
        end
    end
    return Settings.RegisterProxySetting(
        category,
        VARIABLE_PREFIX .. path,
        Settings.VarType.String,
        label,
        "",
        GetKey,
        SetKey
    )
end

-- A multiselect's selection ({ [option] = boolean }) as the bit mask Blizzard's
-- checkbox dropdowns read and write: option n is bit n - 1.
local function SelectionToMask(entry, selection)
    local mask, flag = 0, 1
    for _, option in ipairs(entry.options) do
        if selection[option] then
            mask = mask + flag
        end
        flag = flag * 2
    end
    return mask
end

local function MaskToSelection(entry, mask)
    local selection, flag = {}, 1
    for _, option in ipairs(entry.options) do
        selection[option] = bit.band(mask, flag) ~= 0
        flag = flag * 2
    end
    return selection
end

-- Schema entry type -> setting type and control factory. A new widget type is
-- a new entry here.
-- create(category, setting, tooltip, entry, labelKey, feature) returns the initializer.
-- A type with `mask = true` is saved as a selection table but shown as a number:
-- its setting is a proxy converting between the two.
-- A type with `register` makes its own setting (a binding's: not saved by us).
local controls = {
    -- { key, type = "toggle", default = boolean, action = key (optional) }
    -- With an action, a button beside the checkbox, usable while checked, calls
    -- feature:OnAction(key).
    toggle = {
        varType = Settings.VarType.Boolean,
        create = function(category, setting, tooltip, entry, _, feature)
            if entry.action then
                return AddCheckboxWithButton(category, setting, tooltip, feature, entry.action)
            end
            return AddCheckbox(category, setting, tooltip)
        end,
    },
    -- { key, type = "dropdown", default = option, options = { option, ... } }
    dropdown = {
        varType = Settings.VarType.String,
        create = function(category, setting, tooltip, entry, _, feature)
            local function GetOptions()
                local container = Settings.CreateControlTextContainer()
                for _, option in ipairs(entry.options) do
                    container:Add(option, L[SettingsPanel:GetOptionKey(feature, entry, option)])
                end
                return container:GetData()
            end
            return AddControl(category, "dropdown", setting, GetOptions, tooltip)
        end,
    },
    -- { key, type = "slider", default = number, min, max, step } (whole numbers)
    -- The value label uses the optional <labelKey>.format string (e.g. "%d yd"),
    -- or the plain number. A saved value out of range resets to the default
    -- (core/database.lua).
    slider = {
        varType = Settings.VarType.Number,
        create = function(category, setting, tooltip, entry, _, feature)
            local options = Settings.CreateSliderOptions(entry.min, entry.max, entry.step)
            options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
                return SettingsPanel:FormatValue(feature, entry, value)
            end)
            return AddControl(category, "slider", setting, options, tooltip)
        end,
    },
    -- { key, type = "multiselect", default = { [option] = true, ... }, options = { option, ... } }
    -- Blizzard's dropdown of checkboxes, for a list of related on/off choices
    -- instead of a row of toggles; options left out of the default start
    -- unchecked. The setting's value is the selection's mask; the selection is
    -- saved, and read by the feature, as { [option] = boolean } (GetSetting,
    -- OnSettingChanged). Option strings: <labelKey>.<option> and
    -- <labelKey>.<option>.tooltip.
    multiselect = {
        varType = Settings.VarType.Number,
        mask = true,
        create = function(category, setting, tooltip, entry, _, feature)
            local function GetOptions()
                local container = Settings.CreateControlTextContainer()
                for index, option in ipairs(entry.options) do
                    local optionKey = SettingsPanel:GetOptionKey(feature, entry, option)
                    local data = container:AddCheckbox(index, L[optionKey], OptionalText(optionKey .. ".tooltip"))
                    data.displayCheckboxTooltip = true
                end
                return container:GetData()
            end
            local initializer = AddControl(category, "dropdown", setting, GetOptions, tooltip)
            -- Blizzard's text joins the checked options' labels; none checked reads "None".
            initializer.getSelectionTextFunc = function(selections)
                if selections and #selections == 0 then
                    return NONE
                end
            end
            return initializer
        end,
    },
    -- { key, type = "text", default = string }: an edit box (a blank text resets
    -- to the default). Without `default`, it comes from the locale (see the
    -- header).
    text = {
        varType = Settings.VarType.String,
        create = function(category, setting, tooltip)
            return AddControl(category, "text", setting, nil, tooltip)
        end,
    },
    -- { key, type = "binding", binding = command } (a binding of Bindings.xml,
    -- e.g. "CLICK <button>:LeftButton"): the key bound to it, in a row built
    -- like the Keybindings page's from our own frames (BindingControlMixin),
    -- saved by the game, not in the feature's settings (see
    -- RegisterBindingSetting): Quick setup can't set it, and it can't change
    -- in combat.
    binding = {
        register = function(category, path, entry, label)
            return RegisterBindingSetting(category, path, entry, label)
        end,
        create = function(category, setting, tooltip)
            return AddControl(category, "binding", setting, nil, tooltip)
        end,
    },
}

local rootCategory
-- Each page's category, by page id.
local categoriesByPage = {}
-- Registered settings by path ("<module>.<feature>.<key>"): Quick setup
-- changes values through them, so controls and callbacks follow.
local settingsByPath = {}
-- Paths of multiselect settings -> their schema entry, to convert selections.
local masksByPath = {}

local function RegisterSetting(category, path, key, tbl, varType, label, default)
    local setting = Settings.RegisterAddOnSetting(category, VARIABLE_PREFIX .. path, key, tbl, varType, label, default)
    settingsByPath[path] = setting
    return setting
end

function SettingsPanel:GetSetting(path)
    return assert(settingsByPath[path], "unknown setting: " .. path)
end

-- Sets the setting at `path` to `value` (for a multiselect, a selection whose
-- missing options are unchecked), like the player would, if it differs.
function SettingsPanel:SetValue(path, value)
    local setting = self:GetSetting(path)
    local entry = masksByPath[path]
    if entry then
        value = SelectionToMask(entry, value)
    end
    if setting:GetValue() ~= value then
        setting:SetValue(value)
    end
end

-- A multiselect's setting: a proxy over the saved selection, as its mask.
local function RegisterMaskSetting(category, path, entry, featureDb, label)
    local setting = Settings.RegisterProxySetting(
        category,
        VARIABLE_PREFIX .. path,
        Settings.VarType.Number,
        label,
        SelectionToMask(entry, entry.default),
        function()
            return SelectionToMask(entry, featureDb[entry.key])
        end,
        function(mask)
            featureDb[entry.key] = MaskToSelection(entry, mask)
        end
    )
    settingsByPath[path] = setting
    masksByPath[path] = entry
    return setting
end

-- The `requires = { key = value }` pair of an entry (value: one value or a
-- list of them), or nil.
local function GetRequirement(entry)
    if not entry.requires then
        return nil
    end
    local key, value = next(entry.requires)
    assert(next(entry.requires, key) == nil, "requires takes a single setting: " .. entry.key)
    return key, value
end

local function FindEntry(feature, key)
    for _, entry in ipairs(feature.settings) do
        if entry.key == key then
            return entry
        end
    end
end

-- The feature, and the toggle entry if any, an entry's `needs` names; nil without.
local function GetNeed(entry)
    if not entry.needs then
        return nil
    end
    local moduleId, featureId, key = entry.needs:match("^([^.]+)%.([^.]+)%.?([^.]*)$")
    local other
    for _, module in ns:EnumerateModules() do
        if module.id == moduleId then
            other = module.features[featureId]
        end
    end
    assert(other, "unknown feature needed: " .. entry.needs)
    if key == "" then
        return other
    end
    local needed = FindEntry(other, key)
    assert(needed and needed.type == "toggle", "needs names a toggle: " .. entry.needs)
    return other, needed
end

local RequirementMet

-- Whether what the entry needs is on: the other feature, and its toggle if named.
local function NeedMet(entry)
    local other, needed = GetNeed(entry)
    if not other then
        return true
    end
    return other.db.enabled == true and (not needed or (other.db[needed.key] == true and RequirementMet(other, needed)))
end

-- Whether the entry's requirement holds, its required entry's up the chain, and
-- what each of them needs.
function RequirementMet(feature, entry)
    if not NeedMet(entry) then
        return false
    end
    local key, value = GetRequirement(entry)
    return key == nil
        or (SettingsPanel:IsRequiredValue(value, feature.db[key]) and RequirementMet(feature, FindEntry(feature, key)))
end

-- Whether `current` is what a `requires` asks for: `value`, or one of a list.
function SettingsPanel:IsRequiredValue(value, current)
    if type(value) == "table" then
        return tContains(value, current)
    end
    return current == value
end

-- The locale key of the entry's strings (label, .tooltip, .<option>,
-- .format): its `strings`, else <module>.<feature>.<key> (its path, which
-- `needs` and Quick setup name it by either way). `optionStrings` replaces it
-- for the options alone (<optionStrings>.<option>, .tooltip), for options
-- several entries share.
function SettingsPanel:GetLabelKey(feature, entry)
    return entry.strings or feature:GetLocaleKey(entry.key)
end

-- The locale key of an option of a dropdown or a multiselect.
function SettingsPanel:GetOptionKey(feature, entry, option)
    return (entry.optionStrings or self:GetLabelKey(feature, entry)) .. "." .. option
end

-- A slider's value as its label shows it: <label key>.format, else the number.
function SettingsPanel:FormatValue(feature, entry, value)
    local format = OptionalText(self:GetLabelKey(feature, entry) .. ".format") or "%d"
    return format:format(value)
end

-- Whether the entry's value is in effect: its feature on, its requirement met.
function SettingsPanel:IsSettingInEffect(feature, entry)
    return feature.db.enabled == true and RequirementMet(feature, entry)
end

-- The entry's tooltip, ending with what it needs: "Requires Bank in Item marks and notes."
local function GetTooltip(entry, tooltip)
    local other, needed = GetNeed(entry)
    if not other then
        return tooltip
    end
    local title = L[other:GetLocaleKey("title")]
    local text = needed and L["core.needsSetting"]:format(L[SettingsPanel:GetLabelKey(other, needed)], title)
        or L["core.needs"]:format(title)
    return tooltip and tooltip .. "\n\n" .. text or text
end

-- Re-evaluates the row whenever a setting of another feature that it, or an
-- entry up its chain, needs changes: Blizzard only follows the parent's.
local function FollowNeeds(initializer, feature, entry)
    local other, needed = GetNeed(entry)
    if other then
        initializer:AddEvaluateStateCVar(VARIABLE_PREFIX .. other:GetLocaleKey("enabled"))
        if needed then
            initializer:AddEvaluateStateCVar(VARIABLE_PREFIX .. other:GetLocaleKey(needed.key))
            FollowNeeds(initializer, other, needed)
        end
    end
    local key = GetRequirement(entry)
    if key then
        FollowNeeds(initializer, feature, FindEntry(feature, key))
    end
end

-- The initializer the entry hangs under: the feature toggle, or the entry it
-- requires (which must come earlier in the schema).
local function GetParentInitializer(entry, featureInitializer, entryInitializers)
    local requiredKey = GetRequirement(entry)
    if not requiredKey then
        return featureInitializer
    end
    return assert(entryInitializers[requiredKey], "required setting must come first: " .. requiredKey)
end

-- Nests `initializer` under `parent` (indented, re-evaluated when the parent's
-- setting changes) without SetParentInitializer: the settings search reads its
-- `parentInitializer` field outside the rows' secure calls, so one written by
-- us taints the search and every frame it builds, e.g. the push-to-talk button
-- on the Keybindings page, which Blizzard keeps for the session (its Discord
-- check is then blocked). Rows read the parent through this getter.
local function SetParent(initializer, parent)
    initializer.GetParentInitializer = function()
        return parent
    end
end

-- How many entries up the entry's requires chain goes (0: under the feature toggle).
local function GetDepth(feature, entry)
    local key = GetRequirement(entry)
    return key and 1 + GetDepth(feature, FindEntry(feature, key)) or 0
end

-- Blizzard's indent step (indentSize in Blizzard_SettingControls.lua).
local INDENT = 15

-- Blizzard indents a row's label one step when its parent is on the page,
-- however deep it sits: rows nested under an entry go one step further per
-- level. In search results, where Blizzard draws them flat, they stay flat.
local function SetDepth(initializer, depth)
    if depth == 0 then
        return
    end
    local GetIndent = initializer.GetIndent
    initializer.GetIndent = function(self)
        local indent = GetIndent(self)
        return indent > 0 and indent + depth * INDENT or indent
    end
end

local function AddSchemaEntry(category, feature, entry, parentInitializer)
    local control = assert(controls[entry.type], "unknown setting type: " .. tostring(entry.type))
    local path = feature:GetLocaleKey(entry.key)
    local labelKey = SettingsPanel:GetLabelKey(feature, entry)
    local setting
    if control.register then
        setting = control.register(category, path, entry, L[labelKey])
        settingsByPath[path] = setting
    elseif control.mask then
        setting = RegisterMaskSetting(category, path, entry, feature.db, L[labelKey])
    else
        setting = RegisterSetting(category, path, entry.key, feature.db, control.varType, L[labelKey], entry.default)
    end

    local tooltip = GetTooltip(entry, OptionalText(labelKey .. ".tooltip"))
    local initializer = control.create(category, setting, tooltip, entry, labelKey, feature)
    SetParent(initializer, parentInitializer)
    SetDepth(initializer, GetDepth(feature, entry))
    FollowNeeds(initializer, feature, entry)
    -- Predicates aren't inherited from grandparents: check the whole chain here.
    initializer:AddModifyPredicate(function()
        return feature.db.enabled and RequirementMet(feature, entry)
    end)

    setting:SetValueChangedCallback(function()
        if feature:IsActive() then
            feature:OnSettingChanged(entry.key, feature.db[entry.key])
        end
    end)
    return initializer
end

-- The feature's on/off checkbox, labeled `label`, with its description as
-- tooltip, and the button of its action beside it if it has one (usable
-- while checked).
local function AddFeatureToggle(category, feature, label)
    local setting = RegisterSetting(
        category,
        feature:GetLocaleKey("enabled"),
        "enabled",
        feature.db,
        Settings.VarType.Boolean,
        label,
        feature.enabledByDefault
    )
    setting:SetValueChangedCallback(function()
        ns:RefreshFeature(feature)
    end)

    local tooltip = L[feature:GetLocaleKey("description")]
    local initializer
    if not feature.action then
        initializer = AddCheckbox(category, setting, tooltip)
    else
        initializer = AddCheckboxWithButton(category, setting, tooltip, feature, feature.action)
    end
    -- What the feature has to tell about itself now (feature:GetStatusText(),
    -- text or nil) ends the tooltip, read each time it shows. The row's own
    -- getter, not a function as tooltip: narration reads the tooltip as text.
    if feature.GetStatusText then
        initializer.GetTooltip = function()
            local status = feature:IsActive() and feature:GetStatusText()
            return status and tooltip .. "\n\n" .. status or tooltip
        end
    end
    return initializer
end

local function AddFeature(category, feature)
    local key = feature:GetLocaleKey()
    AddSectionHeader(category, L[key .. ".title"], L[key .. ".description"])
    local enabledInitializer = AddFeatureToggle(category, feature, L["core.enable"])

    local entryInitializers = {}
    for _, entry in ipairs(feature.settings) do
        local parent = GetParentInitializer(entry, enabledInitializer, entryInitializers)
        entryInitializers[entry.key] = AddSchemaEntry(category, feature, entry, parent)
    end
end

-- Features without settings come first, under a General header of their own:
-- under a feature's header they would read as that feature's settings.
local function AddPage(page)
    local category = Settings.RegisterVerticalLayoutSubcategory(rootCategory, L["core.pages." .. page.id])
    categoriesByPage[page.id] = category
    local hasGeneral = false
    for _, feature in ipairs(page.sortedFeatures) do
        if #feature.settings == 0 then
            if not hasGeneral then
                AddSectionHeader(category, L["core.general"])
                hasGeneral = true
            end
            AddFeatureToggle(category, feature, L[feature:GetLocaleKey("title")])
        end
    end
    for _, feature in ipairs(page.sortedFeatures) do
        if #feature.settings > 0 then
            AddFeature(category, feature)
        end
    end
end

-- The addon's language: the client's ("auto") or one of ns.LANGUAGES, named in
-- their own language. Strings are taken when frames are built, so it applies
-- after a reload, which the player is offered right away.
local function AddLanguage()
    local setting = RegisterSetting(
        rootCategory,
        "language",
        "language",
        ForeverEnhancedDB,
        Settings.VarType.String,
        L["core.language"],
        ns.Database.LANGUAGE_DEFAULT
    )
    local function GetOptions()
        local container = Settings.CreateControlTextContainer()
        container:Add(ns.Database.LANGUAGE_DEFAULT, L["core.language.auto"])
        for _, locale in ipairs(ns.LANGUAGES) do
            container:Add(locale, ns:GetLanguageName(locale))
        end
        return container:GetData()
    end
    AddControl(rootCategory, "dropdown", setting, GetOptions, L["core.language.tooltip"])
    setting:SetValueChangedCallback(function()
        StaticPopup_ShowCustomGenericConfirmation({
            text = L["core.language.reloadConfirm"],
            callback = ReloadUI,
        })
    end)
end

-- An answer's tooltip: what it does, then the options it turns on, in green.
local function GetAnswerTooltip(row, answerId)
    local lines = { L["core.quickSetup." .. row.id .. "." .. answerId .. ".tooltip"] }
    local names = ns.QuickSetup:GetTurnedOn(row, answerId)
    if #names > 0 then
        table.insert(lines, "")
        for _, name in ipairs(names) do
            table.insert(lines, GREEN_FONT_COLOR:WrapTextInColorCode(name))
        end
    end
    return table.concat(lines, "\n")
end

-- The Custom option's tooltip: where the row's options are, and which are on.
local function GetCustomTooltip(row)
    local page = ns.QuickSetup:GetPage(row)
    local lines = { L["core.quickSetup.custom.tooltip"]:format(L["core.pages." .. page.id]), "" }
    for _, state in ipairs(ns.QuickSetup:GetOptionStates(row)) do
        local color = state.on and GREEN_FONT_COLOR or GRAY_FONT_COLOR
        table.insert(lines, color:WrapTextInColorCode(state.name))
    end
    return table.concat(lines, "\n")
end

-- A Quick setup row: a dropdown whose value is the answer in effect, read from
-- the options it owns (Custom when none matches: listed then, and only then,
-- picking it does nothing). Picking an answer sets its options. The root page
-- never shows those options, and its rows read their value again when shown.
local function AddQuickSetupRow(row)
    local QuickSetup = ns.QuickSetup
    local setting = Settings.RegisterProxySetting(
        rootCategory,
        VARIABLE_PREFIX .. "quickSetup." .. row.id,
        Settings.VarType.String,
        L["core.quickSetup." .. row.id],
        QuickSetup:GetDefaultAnswer(row),
        function()
            return QuickSetup:GetCurrentAnswer(row)
        end,
        function(answerId)
            if answerId ~= QuickSetup.CUSTOM then
                QuickSetup:Apply(row, answerId)
            end
        end
    )
    local function GetOptions()
        local container = Settings.CreateControlTextContainer()
        for _, answer in ipairs(row.answers) do
            local labelKey = "core.quickSetup." .. row.id .. "." .. answer.id
            container:Add(answer.id, L[labelKey], GetAnswerTooltip(row, answer.id))
        end
        if QuickSetup:GetCurrentAnswer(row) == QuickSetup.CUSTOM then
            container:Add(QuickSetup.CUSTOM, L["core.quickSetup.custom"], GetCustomTooltip(row))
        end
        return container:GetData()
    end
    AddControl(rootCategory, "dropdown", setting, GetOptions)
end

local function AddQuickSetup()
    AddSectionHeader(rootCategory, L["core.quickSetup"], L["core.quickSetup.tooltip"])
    for _, row in ipairs(ns.QuickSetup.ROWS) do
        AddQuickSetupRow(row)
    end
end

-- The pages of Options' AddOns tab, every addon's (ours too), in its order:
-- { name, id } (name: as the addon wrote it, color codes included; id: for
-- Open, this session only). Read from Blizzard's list (its SettingsPanel,
-- which our local of that name hides), which reading leaves untainted.
function SettingsPanel:GetAddOnPages()
    local pages = {}
    for _, category in ipairs(_G.SettingsPanel:GetAllCategories()) do
        if category:GetCategorySet() == Settings.CategorySet.AddOns then
            table.insert(pages, { name = category:GetName(), id = category:GetID() })
        end
    end
    return pages
end

-- Calls callback(category, label) for each option of Options' Game tab,
-- in its order, subcategories after their category: `category` the game's
-- (its GetID for Open, GetQualifiedName "Advanced (Combat)"), `label` the
-- option's row as it shows it. Only Blizzard's tables are read (as
-- GetAddOnPages does), never its code run: an option's value isn't, its
-- getter being the game's code. Rows without a setting (headers) and
-- layouts that aren't lists (the key bindings') are left out.
function SettingsPanel:ForEachGameSetting(callback)
    local function Visit(category)
        local layout = _G.SettingsPanel:GetLayout(category)
        if layout and layout:GetLayoutType() == SettingsLayoutMixin.LayoutType.Vertical then
            for _, initializer in ipairs(layout:GetInitializers()) do
                local data = rawget(initializer, "data")
                local label = type(data) == "table" and rawget(data, "name")
                if type(label) == "string" and label ~= "" and rawget(data, "setting") then
                    callback(category, label)
                end
            end
        end
        for _, subcategory in ipairs(category:GetSubcategories()) do
            Visit(subcategory)
        end
    end
    for _, category in ipairs(_G.SettingsPanel:GetAllCategories()) do
        if category:GetCategorySet() == Settings.CategorySet.Game then
            Visit(category)
        end
    end
end

-- Our page `pageID` (an id of ns.PAGES) of Options.
function SettingsPanel:OpenPage(pageID)
    self:Open(categoriesByPage[pageID]:GetID())
end

-- Every setting of the pages, in their order: { feature, entry, path, page }
-- (entry nil for a feature's own checkbox, path "<module>.<feature>.enabled";
-- page: its id). Key bindings aside: the game saves them.
function SettingsPanel:GetAllSettings()
    local all = {}
    for _, page in ns:EnumeratePages() do
        for _, feature in ipairs(page.sortedFeatures) do
            table.insert(all, { feature = feature, path = feature:GetLocaleKey("enabled"), page = page.id })
            for _, entry in ipairs(feature.settings) do
                if entry.type ~= "binding" then
                    table.insert(
                        all,
                        { feature = feature, entry = entry, path = feature:GetLocaleKey(entry.key), page = page.id }
                    )
                end
            end
        end
    end
    return all
end

-- Blizzard's Options, on the page `id` (GetAddOnPages, ForEachGameSetting),
-- scrolled to the row labeled `scrollTo` if given, else where the player
-- left them. Settings.OpenToCategory goes through the game's
-- SETTINGS_PANEL_OPEN, which Blizzard's panel handles itself: it opens untainted.
function SettingsPanel:Open(id, scrollTo)
    Settings.OpenToCategory(id, scrollTo)
end

function SettingsPanel:Build()
    rootCategory = Settings.RegisterVerticalLayoutCategory(ns.title)

    AddSectionHeader(rootCategory, L["core.general"])
    AddLanguage()
    AddQuickSetup()

    for _, page in ns:EnumeratePages() do
        AddPage(page)
    end

    Settings.RegisterAddOnCategory(rootCategory)
end
