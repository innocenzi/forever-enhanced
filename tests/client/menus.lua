-- The fake client's menus: descriptions, context menus, dropdowns.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local NoOp = client.NoOp

-- Menu descriptions record their entries: { kind = "radio" | "button" | "checkbox" |
-- "title" | "divider", text, color, isSelected(), select(), callback(), enabled, children,
-- releasedCallbacks }.
local function NewMenuDescription()
    local description = { children = {}, enabled = true, releasedCallbacks = {} }
    function description:CreateRadio(text, isSelected, setSelected)
        local entry = NewMenuDescription()
        entry.kind, entry.text, entry.isSelected, entry.select = "radio", text, isSelected, setSelected
        table.insert(self.children, entry)
        return entry
    end
    function description:CreateButton(text, callback)
        return self:Insert(MenuUtil.CreateButton(text, callback))
    end
    -- Like the client: at `index` among the entries, else last.
    function description:Insert(entry, index)
        table.insert(self.children, index or #self.children + 1, entry)
        return entry
    end
    function description:EnumerateElementDescriptions()
        return ipairs(self.children)
    end
    function description:CreateCheckbox(text, isSelected, setSelected)
        local entry = NewMenuDescription()
        entry.kind, entry.text, entry.isSelected, entry.select = "checkbox", text, isSelected, setSelected
        table.insert(self.children, entry)
        return entry
    end
    function description:CreateTitle(text, color)
        table.insert(self.children, { kind = "title", text = text, color = color })
    end
    function description:CreateDivider()
        table.insert(self.children, { kind = "divider" })
    end
    function description:SetEnabled(enabled)
        self.enabled = enabled
    end
    function description:AddMenuReleasedCallback(callback)
        table.insert(self.releasedCallbacks, callback)
    end
    description.SetScrollMode = NoOp
    function description:SetTag(tag)
        self.tag = tag
    end
    return description
end

-- Context menus, like Blizzard_Menu: opening one closes the last (running its
-- released callbacks), and a menu closes once its owner isn't visible (checked
-- every frame in game, when asked here).
-- world.contextMenu = { owner, generator, root }.
local function CloseContextMenu()
    local menu = world.contextMenu
    world.contextMenu = nil
    if menu then
        for _, callback in ipairs(menu.root.releasedCallbacks) do
            callback()
        end
    end
end

MenuUtil = {
    GetElementText = function(entry)
        return entry.text
    end,
    -- A button entry, in no menu until inserted.
    CreateButton = function(text, callback)
        local entry = NewMenuDescription()
        entry.kind, entry.text, entry.callback = "button", text, callback
        return entry
    end,
    CreateContextMenu = function(owner, generator)
        CloseContextMenu()
        local root = NewMenuDescription()
        generator(owner, root)
        -- Like Menu.PopulateDescription: the tag's modifiers run after the generator.
        for _, callback in ipairs(root.tag and world.menuModifiers[root.tag] or {}) do
            callback(owner, root, {})
        end
        world.contextMenu = { owner = owner, generator = generator, root = root }
    end,
}

function world:CloseContextMenu()
    CloseContextMenu()
end

function world:IsContextMenuOpen()
    if self.contextMenu and not self.contextMenu.owner:IsVisible() then
        CloseContextMenu()
    end
    return self.contextMenu ~= nil
end

world.menuModifiers = {}

-- Blizzard_Menu's menu modifiers: world:OpenUnitMenu(tag, contextData) runs
-- them on a new menu, holding Blizzard's own entries where modelled
-- (UNIT_MENU_ENTRIES), and returns its entries (contextData: what the unit
-- menu knows of who it's about, e.g. { name, chatType } for a name clicked in
-- chat, { unit } for a unit frame's); world:ClickMenuEntry clicks one.
Menu = {
    ModifyMenu = function(tag, callback)
        world.menuModifiers[tag] = world.menuModifiers[tag] or {}
        table.insert(world.menuModifiers[tag], callback)
    end,
}

RAID_TARGET_ICON = "Raid Target Icon"
SET_FOCUS = "Set Focus"

-- Blizzard's own entries of the unit menus modelled (UnitPopupSharedMenus.lua on
-- the forever branch, without a gamepad): a title without text, then theirs.
local UNIT_MENU_ENTRIES = {
    MENU_UNIT_TARGET = { RAID_TARGET_ICON, SET_FOCUS },
    MENU_UNIT_PET = { RAID_TARGET_ICON, SET_FOCUS },
}

function world:OpenUnitMenu(tag, contextData)
    local root = NewMenuDescription()
    if UNIT_MENU_ENTRIES[tag] then
        root:CreateTitle()
        for _, text in ipairs(UNIT_MENU_ENTRIES[tag]) do
            root:CreateButton(text, NoOp)
        end
    end
    for _, callback in ipairs(self.menuModifiers[tag] or {}) do
        callback(nil, root, contextData or {})
    end
    return root.children
end

function world:ClickMenuEntry(entry)
    self.hardware = self.hardware + 1
    entry.callback()
    self.hardware = self.hardware - 1
end

-- The entry of `menu` (a list of entries) with this text.
function world:MenuEntry(menu, text)
    for _, entry in ipairs(menu) do
        if entry.text == text then
            return entry
        end
    end
end

-- Runs a menu generator: the list of its top-level entries.
local function RunMenuGenerator(owner, generator)
    local root = NewMenuDescription()
    generator(owner, root)
    return root.children
end

-- The top-level entries of a dropdown's menu.
function world:DropdownMenu(dropdown)
    return RunMenuGenerator(dropdown, dropdown.menuGenerator)
end

-- Picks an entry of a dropdown's menu (a radio, a checkbox or a button), a
-- click: then, like DropdownButtonMixin's OnMenuResponse, a filter
-- dropdown checks whether its reset button shows.
function world:PickDropdownEntry(dropdown, entry)
    self.hardware = self.hardware + 1
    if entry.kind == "button" then
        entry.callback()
    else
        assert(entry.enabled, "a greyed entry can't be picked")
        entry.select()
    end
    self.hardware = self.hardware - 1
    if dropdown.ValidateResetState then
        dropdown:ValidateResetState()
    end
end

-- The entries of the last context menu opened.
function world:ContextMenu()
    return RunMenuGenerator(self.contextMenu.owner, self.contextMenu.generator)
end

client.RunMenuGenerator = RunMenuGenerator
