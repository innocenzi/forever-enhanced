-- The Wowhead link under the details pane (window.lua): the address of the
-- entry's Wowhead (Forever) page, selected, ready to copy: the client can't
-- open web pages or write to the clipboard. The page is in the addon's language.
--
-- Blizzard's GENERIC_INPUT_BOX can't be pre-filled, so we register our own
-- dialog. Its edit box puts the address back if the player types in it.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Wowhead = {}
Encyclopedia.Wowhead = Wowhead

local DIALOG = "FOREVER_ENHANCED_WOWHEAD_LINK"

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

function Wowhead:HasPage(kind)
    return PAGES[kind] == true
end

-- Shows the address of the Wowhead page of entry `id` of `kind` (item, npc,
-- quest, object or spell), `title` (its name or link) in the prompt.
function Wowhead:ShowLink(kind, id, title)
    assert(PAGES[kind], "no Wowhead page for " .. tostring(kind))
    local url = ns.L["interface.encyclopedia.wowhead.url"]:format(kind, id)
    StaticPopupDialogs[DIALOG].text = ns.L["interface.encyclopedia.wowhead.prompt"]
    StaticPopup_Show(DIALOG, title, nil, { url = url })
end

function Wowhead:HideDialog()
    StaticPopup_Hide(DIALOG)
end
