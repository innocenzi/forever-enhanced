-- Wowhead link: "Wowhead link" in the item menu shows the item's Wowhead
-- (Forever) page address, selected, ready to copy: the client can't open web
-- pages or write to the clipboard. The page is in the addon's language.
-- Wowhead:ShowLink does the same for any item, NPC, quest, object or spell,
-- for other features (the encyclopedia), whether or not this one is on.
--
-- Blizzard's GENERIC_INPUT_BOX can't be pre-filled, so we register our own
-- dialog. Its edit box puts the address back if the player types in it.

local _, ns = ...

local Wowhead = ns:GetFeature("inventory", "wowhead")

local Link = {}
Wowhead.Link = Link

local DIALOG = "FOREVER_ENHANCED_WOWHEAD_LINK"
local MENU_ORDER = 30

local function ShowURL(editBox, data)
    editBox:SetText(data.url)
    editBox:HighlightText()
end

-- The text is set when shown: strings are in the player's language only after
-- the addon has loaded.
StaticPopupDialogs[DIALOG] = {
    button1 = CLOSE,
    hasEditBox = 1,
    editBoxWidth = 320,
    OnShow = function(dialog, data)
        ShowURL(dialog:GetEditBox(), data)
    end,
    EditBoxOnTextChanged = function(editBox, data)
        if editBox:GetText() ~= data.url then
            ShowURL(editBox, data)
        end
    end,
    EditBoxOnEnterPressed = function(editBox)
        editBox:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = StaticPopup_StandardEditBoxOnEscapePressed,
    hideOnEscape = 1,
    timeout = 0,
    whileDead = 1,
}

-- The kinds of entries Wowhead has pages for, named as in its addresses.
local PAGES = { item = true, npc = true, quest = true, object = true, spell = true }

-- Shows the address of the Wowhead page of entry `id` of `kind` (item, npc,
-- quest, object or spell), `title` (its name or link) in the prompt. Works
-- whether or not the feature is on.
function Wowhead:ShowLink(kind, id, title)
    assert(PAGES[kind], "no Wowhead page for " .. tostring(kind))
    local url = ns.L["inventory.wowhead.url"]:format(kind, id)
    StaticPopupDialogs[DIALOG].text = ns.L["inventory.wowhead.prompt"]
    StaticPopup_Show(DIALOG, title, nil, { url = url })
end

-- `guid`: the item the menu was opened on, ignored if it has left `itemLocation` since.
local function ShowItemLink(itemLocation, guid)
    if ns.Containers:GetItemGUID(itemLocation) ~= guid then
        return
    end
    Wowhead:ShowLink("item", C_Item.GetItemID(itemLocation), C_Item.GetItemLink(itemLocation))
end

ns:AddItemButtonHandler(Wowhead, {
    menuOrder = MENU_ORDER,
    AddMenuEntries = function(rootDescription, itemLocation, guid)
        if guid then
            rootDescription:CreateButton(ns.L["inventory.wowhead.link"], function()
                ShowItemLink(itemLocation, guid)
            end)
        end
    end,
})

function Link:HideDialog()
    StaticPopup_Hide(DIALOG)
end
