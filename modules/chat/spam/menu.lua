-- The players part's entry on the menu of a name clicked in chat: Hide this
-- player's messages, or Stop hiding them for a player already on the list.
-- Not on the player's own name. Menu modifiers can't be removed: installed on
-- the first enable, it checks the feature first, and runs through
-- securecallfunction so its errors stay out of Blizzard's code.
--
-- From Blizzard's code on the `forever` branch, unmeasured: a name clicked in
-- chat opens the unit menu MENU_UNIT_FRIEND (the friends list's too, then
-- with contextData.friendsList), with contextData.name, chatType and lineID.

local _, ns = ...

local Spam = ns:GetFeature("chat", "spam")

local MenuEntry = {}
Spam.Menu = MenuEntry

local installed = false

-- Puts the player on the list, or takes them off it, and says so.
function MenuEntry:Toggle(name)
    local players = Spam.Players
    name = players:Clean(name)
    if players:Has(name) then
        players:Remove(name)
        ns:Print(ns.L["chat.spam.players.shown"]:format(name))
    else
        local added, why = players:Add(name)
        if not added then
            if why == "full" then
                ns:Error(ns.L["chat.spam.editor.full"])
            end
            return
        end
        ns:Print(ns.L["chat.spam.players.hidden"]:format(name))
    end
    Spam.Editor:Refresh("players")
end

local function AddMenuEntry(_, rootDescription, contextData)
    if not Spam:IsActive() or not Spam.db.players or not contextData then
        return
    end
    local name = contextData.name
    -- A name clicked in chat carries the chat it was said in.
    if not contextData.chatType or contextData.friendsList or issecretvalue(name) or type(name) ~= "string" then
        return
    end
    if name == "" or ns:IsFromPlayer(name) then
        return
    end
    local key = Spam.Players:Has(name) and "chat.spam.players.show" or "chat.spam.players.hide"
    rootDescription:CreateDivider()
    rootDescription:CreateButton(ns.L[key], function()
        MenuEntry:Toggle(name)
    end)
end

function MenuEntry:Install()
    if installed then
        return
    end
    installed = true
    Menu.ModifyMenu("MENU_UNIT_FRIEND", function(...)
        securecallfunction(AddMenuEntry, ...)
    end)
end
