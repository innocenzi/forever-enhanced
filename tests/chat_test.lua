-- Spam filter (chat.spam): repeated messages, adverts in say and yell (and in
-- channels when asked), the words and the players the player chose, in the chat they chose, and the
-- count of what was hidden.

local SPAMMER = "Insignia Cp"
local SPAMMER_GUID = "Player-1-00000A01"

local PROFESSION = "|cffffd000|Htrade:Player-1-00000A01:3908:197|h[Tailoring]|h|r"
local RECIPE = "|cffffd000|Henchant:22866|h[Tailoring: Belt of the Archmage]|h|r"
-- The yell the feature was written for.
local ADVERT = "LFW "
    .. PROFESSION
    .. "! Selling "
    .. RECIPE
    .. "! cheaper than ah! Portals and Water! Jack of all trades!"
local CHATTER = "Does anyone know where the flight master is around here?"

local function Set(world, key, value)
    world:Setting("chat.spam." .. key):SetValue(value)
end

local function Spam(world)
    return world.ns:GetFeature("chat", "spam")
end

-- Whether the message, from the spammer unless `author` is given, is hidden.
local function Hidden(world, event, message, author, info)
    info = info or {}
    info.guid = info.guid or SPAMMER_GUID
    return world:ReceiveChat("CHAT_MSG_" .. event, message, author or SPAMMER, info)
end

local function Watch(world, option, watched)
    world:CheckSettingOption("chat.spam.chats", world.L["chat.spam.chats." .. option], watched)
end

local function Filters(world, event)
    return #(world.chatFilters["CHAT_MSG_" .. event] or {})
end

-- Opens a list's window with the button beside its checkbox.
local function OpenEditor(world, id)
    world:SettingsButton(world.L["chat.spam." .. id]).data.OnButtonClick()
    return id == "words" and ForeverEnhancedSpamWordsEditor or ForeverEnhancedSpamPlayersEditor
end

-- Types `text` in the window's edit box and presses Enter.
local function Add(editor, text)
    editor.Input:SetText(text)
    editor.Input:RunScript("OnEnterPressed")
end

-- The window's rows shown, "b, a".
local function Rows(editor)
    local shown = {}
    for _, row in ipairs(editor.Rows) do
        if row:IsShown() then
            table.insert(shown, row.text)
        end
    end
    return table.concat(shown, ", ")
end

local function Saved(world, key)
    local store = world.env.ForeverEnhancedDB.stores.chat
    return table.concat(store and store.spam and store.spam[key] or {}, ", ")
end

-- The menu of a name clicked in chat.
local function NameMenu(world, name, context)
    context = context or {}
    context.name = name
    context.chatType = context.chatType or "YELL"
    return world:OpenUnitMenu("MENU_UNIT_FRIEND", context)
end

-- Adverts -----------------------------------------------------------------------

test("hides adverts in say and yell", function(world)
    expect(Hidden(world, "YELL", ADVERT), "the profession advert, yelled")
    expect(Hidden(world, "SAY", "WTS [Linen Cloth] 2s each"), "a sale, said")
    expect(Hidden(world, "YELL", "Enchanter here, " .. PROFESSION), "a linked profession alone")
    expect(Hidden(world, "YELL", "Je VENDS du tissu, pas cher !"), "in French")
    expect(Hidden(world, "SAY", "Tissu à vendre"), "accents folded")
end)

test("keeps what isn't an advert", function(world)
    expect(not Hidden(world, "YELL", CHATTER), "a question")
    expect(not Hidden(world, "SAY", "Raid vendredi soir, qui vient ?"), "a word holding an advert word")
    expect(not Hidden(world, "SAY", "Look at this: " .. RECIPE), "a linked recipe")
end)

test("keeps adverts in channels, and everywhere with the option off", function(world)
    expect(not Hidden(world, "CHANNEL", ADVERT, nil, { channel = "Trade", zoneChannelID = 2 }), "in Trade")
    Set(world, "adverts", false)
    expect(not Hidden(world, "YELL", "WTS [Linen Cloth] 2s each"), "yelled, option off")
end)

test("hides adverts in channels too when asked", function(world)
    local trade = { channel = "Trade", zoneChannelID = 2 }
    Set(world, "advertChannels", true)
    expect(Hidden(world, "CHANNEL", ADVERT, nil, trade), "the profession advert, in Trade")
    expect(Hidden(world, "CHANNEL", "LFW [Dawn Armor] can craft for u!", nil, trade), "a craft offered")
    expect(Hidden(world, "CHANNEL", "Enchanting, your mats & tips /w", nil, trade), "a service")
    expect(not Hidden(world, "CHANNEL", CHATTER, nil, trade), "a question")
    expect(not Hidden(world, "WHISPER", "WTS [Linen Cloth] 2s each"), "whispers left alone")

    Set(world, "adverts", false)
    expect(not Hidden(world, "CHANNEL", "WTS [Linen Cloth] 2s each", nil, trade), "adverts off")
end)

-- Repeats -----------------------------------------------------------------------

test("hides a message its sender repeats", function(world)
    expect(not Hidden(world, "SAY", CHATTER), "the first time")
    expect(Hidden(world, "SAY", CHATTER), "said again")
    expect(Hidden(world, "YELL", CHATTER:upper() .. "!!!"), "yelled, louder")
    expect(Hidden(world, "CHANNEL", CHATTER, nil, { channel = "General", zoneChannelID = 1 }), "in a channel")
    expect(not Hidden(world, "SAY", CHATTER, "Jaina Portvaillant", { guid = "Player-1-00000A02" }), "by another")
    expect(not Hidden(world, "SAY", "Thanks, found the flight master!"), "another message")
end)

test("shows a repeated message again after the chosen minutes", function(world)
    expect(not Hidden(world, "SAY", CHATTER), "the first time")
    world:Elapse(4 * 60)
    expect(Hidden(world, "SAY", CHATTER), "four minutes later")
    world:Elapse(4 * 60)
    expect(Hidden(world, "SAY", CHATTER), "each repeat counts")
    world:Elapse(5 * 60)
    expect(not Hidden(world, "SAY", CHATTER), "five minutes of silence")

    Set(world, "repeatMinutes", 1)
    world:Elapse(61)
    expect(not Hidden(world, "SAY", CHATTER), "a minute is enough now")
    expect(Hidden(world, "SAY", CHATTER), "right after")
end)

test("never takes short messages for repeats", function(world)
    for _ = 1, 3 do
        expect(not Hidden(world, "SAY", "ok"), "ok")
        expect(not Hidden(world, "SAY", "Merci !"), "merci")
    end
end)

test("keeps repeated messages with the option off", function(world)
    Set(world, "repeats", false)
    expect(not Hidden(world, "SAY", CHATTER), "the first time")
    expect(not Hidden(world, "SAY", CHATTER), "said again")
end)

-- Who is never hidden ---------------------------------------------------------

test("keeps the player's own messages and those of people they know", function(world)
    expect(not Hidden(world, "YELL", ADVERT, "Hylmew Fortbras"), "the player's own")

    world.friends = { { guid = "Player-1-00000B01", name = "Thrall" } }
    expect(not Hidden(world, "YELL", ADVERT, "Thrall Doomhammer", { guid = "Player-1-00000B01" }), "a friend's")

    world.groupGUIDs["Player-1-00000B02"] = true
    expect(not Hidden(world, "YELL", ADVERT, "Jaina Portvaillant", { guid = "Player-1-00000B02" }), "the group's")

    world.inGuild = true
    world.guildMembers = { "Anduin Wrynn" }
    expect(not Hidden(world, "YELL", ADVERT, "Anduin Wrynn", { guid = "Player-1-00000B03" }), "a guildmate's")

    expect(not Hidden(world, "YELL", ADVERT, nil, { flags = "GM" }), "a game master's")
end)

test("leaves chat the client keeps secret", function(world)
    expect(not Hidden(world, "YELL", world:Secret(ADVERT), world:Secret(SPAMMER)), "shown")
    equal(Spam(world):GetHiddenCount(), 0, "nothing hidden")
end)

-- Words ---------------------------------------------------------------------------

test("hides messages holding a chosen word", function(world)
    local editor = OpenEditor(world, "words")
    expect(editor:IsShown(), "window open")
    expect(editor.Empty:IsShown(), "empty list")
    Add(editor, "  Cheap Gold ")
    Add(editor, "épée")
    equal(Rows(editor), "épée, Cheap Gold", "the last added first")
    equal(editor.Input:GetText(), "", "edit box emptied")
    equal(Saved(world, "words"), "Cheap Gold, épée", "saved for the account")

    expect(Hidden(world, "CHANNEL", "Visit us for CHEAP GOLD today"), "whatever the case")
    expect(Hidden(world, "SAY", "Qui veut mon EPEE ?"), "whatever the accents")
    expect(not Hidden(world, "SAY", "Gold is cheap these days"), "the phrase, not its words")

    editor.Rows[2].Remove:Click()
    equal(Rows(editor), "épée", "removed")
    expect(not Hidden(world, "CHANNEL", "More cheap gold for everyone"), "shown again")

    Set(world, "words", false)
    expect(not editor:IsShown(), "window closed with the option")
    expect(not Hidden(world, "SAY", "Une épée à deux mains"), "shown with the option off")
end)

test("refuses a word already listed, and one too many", function(world)
    local editor = OpenEditor(world, "words")
    Add(editor, "gold")
    Add(editor, "GOLD")
    equal(world.errors[#world.errors], world.L["chat.spam.editor.words.duplicate"], "duplicate")
    Add(editor, "   ")
    equal(Rows(editor), "gold", "blank ignored")

    for index = 2, Spam(world).Words.max do
        Add(editor, "word " .. index)
    end
    local errors = #world.errors
    Add(editor, "one too many")
    equal(world.errors[errors + 1], world.L["chat.spam.editor.full"], "full")
    equal(#Spam(world).Words:Get(), Spam(world).Words.max, "not added")
end)

test("scrolls a long list with the mouse wheel", function(world)
    local editor = OpenEditor(world, "words")
    for index = 1, 15 do
        Add(editor, "word " .. index)
    end
    equal(editor.Rows[1].text, "word 15", "the last added on top")
    equal(editor.Rows[12].text, "word 4", "twelve rows")
    expect(editor.Thumb:IsShown(), "scroll thumb")

    for _ = 1, 5 do
        editor.List:RunScript("OnMouseWheel", -1)
    end
    equal(editor.Rows[12].text, "word 1", "scrolled to the end, no further")
    editor.List:RunScript("OnMouseWheel", 1)
    equal(editor.Rows[1].text, "word 13", "and back")
end)

-- Players -----------------------------------------------------------------------

test("hides a player from their name's menu in chat", function(world)
    local entry = world:MenuEntry(NameMenu(world, SPAMMER), world.L["chat.spam.players.hide"])
    expect(entry, "entry")
    world:ClickMenuEntry(entry)
    equal(world.prints[#world.prints], world.L["chat.spam.players.hidden"]:format(SPAMMER), "said so")
    equal(Saved(world, "players"), SPAMMER, "saved for the account")

    expect(Hidden(world, "SAY", "ok"), "anything they say")
    expect(Hidden(world, "CHANNEL", CHATTER), "in channels too")
    expect(not Hidden(world, "SAY", "ok", "Jaina Portvaillant", { guid = "Player-1-00000A02" }), "not the others")

    expect(not world:MenuEntry(NameMenu(world, SPAMMER), world.L["chat.spam.players.hide"]), "no longer offered")
    world:ClickMenuEntry(world:MenuEntry(NameMenu(world, SPAMMER), world.L["chat.spam.players.show"]))
    equal(world.prints[#world.prints], world.L["chat.spam.players.shown"]:format(SPAMMER), "said so")
    expect(not Hidden(world, "SAY", "ok"), "shown again")
end)

test("hides a chosen player even when the player knows them", function(world)
    world.friends = { { guid = SPAMMER_GUID, name = "Insignia" } }
    expect(not Hidden(world, "YELL", ADVERT), "a friend's advert")
    world:ClickMenuEntry(world:MenuEntry(NameMenu(world, SPAMMER), world.L["chat.spam.players.hide"]))
    expect(Hidden(world, "YELL", ADVERT), "once chosen")
end)

test("offers the menu entry only for others' names in chat, while the option is on", function(world)
    local hide = world.L["chat.spam.players.hide"]
    expect(not world:MenuEntry(NameMenu(world, "Hylmew Fortbras"), hide), "the player's own name")
    expect(not world:MenuEntry(NameMenu(world, SPAMMER, { friendsList = true }), hide), "the friends list")
    expect(not world:MenuEntry(world:OpenUnitMenu("MENU_UNIT_FRIEND", { name = SPAMMER }), hide), "not from chat")
    expect(not world:MenuEntry(NameMenu(world, world:Secret(SPAMMER)), hide), "a secret name")

    Set(world, "players", false)
    expect(not world:MenuEntry(NameMenu(world, SPAMMER), hide), "option off")
    Set(world, "players", true)
    Set(world, "enabled", false)
    expect(not world:MenuEntry(NameMenu(world, SPAMMER), hide), "feature off")
end)

test("lists the chosen players in their window", function(world)
    local editor = OpenEditor(world, "players")
    Add(editor, "Insignia Cp-Forever")
    equal(Rows(editor), SPAMMER, "without the realm")
    expect(Hidden(world, "SAY", "ok"), "hidden")

    Add(editor, "insignia cp")
    equal(world.errors[#world.errors], world.L["chat.spam.editor.players.duplicate"], "duplicate")

    world:ClickMenuEntry(world:MenuEntry(NameMenu(world, "Jaina Portvaillant"), world.L["chat.spam.players.hide"]))
    equal(Rows(editor), "Jaina Portvaillant, " .. SPAMMER, "the open window follows the menu")

    editor.Rows[2].Remove:Click()
    expect(not Hidden(world, "SAY", "ok"), "shown again")
    Set(world, "players", false)
    expect(not editor:IsShown(), "window closed with the option")
end)

-- Chat watched ------------------------------------------------------------------

test("filters say, yell and channels by default, and the chat the player checks", function(world)
    equal(Filters(world, "SAY"), 1, "say")
    equal(Filters(world, "YELL"), 1, "yell")
    equal(Filters(world, "CHANNEL"), 1, "channels")
    equal(Filters(world, "WHISPER"), 0, "not whispers")
    equal(Filters(world, "EMOTE"), 0, "not emotes")

    expect(not Hidden(world, "WHISPER", CHATTER), "a whisper")
    expect(not Hidden(world, "WHISPER", CHATTER), "repeated")
    Watch(world, "whispers", true)
    equal(Filters(world, "WHISPER"), 1, "whispers watched")
    expect(not Hidden(world, "WHISPER", CHATTER), "a whisper")
    expect(Hidden(world, "WHISPER", CHATTER), "repeated")

    Watch(world, "emotes", true)
    equal(Filters(world, "EMOTE"), 1, "emotes watched")
    Watch(world, "say", false)
    equal(Filters(world, "SAY"), 0, "say left alone")
    equal(Filters(world, "YELL"), 0, "yell left alone")
    expect(not Hidden(world, "YELL", ADVERT), "adverts shown")
end)

test("shows everything again with the feature off", function(world)
    world:ClickMenuEntry(world:MenuEntry(NameMenu(world, SPAMMER), world.L["chat.spam.players.hide"]))
    local editor = OpenEditor(world, "players")
    expect(Hidden(world, "SAY", "ok"), "hidden")

    Set(world, "enabled", false)
    expect(not editor:IsShown(), "window closed")
    for _, event in ipairs({ "SAY", "YELL", "CHANNEL", "WHISPER", "EMOTE" }) do
        equal(Filters(world, event), 0, event)
    end
    expect(not Hidden(world, "SAY", "ok"), "shown")
    expect(not Hidden(world, "YELL", ADVERT), "adverts shown")

    Set(world, "enabled", true)
    equal(Filters(world, "YELL"), 1, "one filter")
    expect(Hidden(world, "SAY", "ok"), "the list is kept")
end)

-- Count ---------------------------------------------------------------------------

test("tells how many messages it hid in its tooltip in Options", function(world)
    local row = world:SettingRow("chat.spam.enabled")
    local description = world.L["chat.spam.description"]
    equal(row:GetTooltip(), description, "nothing hidden yet")

    Hidden(world, "YELL", ADVERT)
    Hidden(world, "SAY", CHATTER)
    Hidden(world, "SAY", CHATTER)
    equal(Spam(world):GetHiddenCount(), 2, "once a message, however many windows show it")
    equal(row:GetTooltip(), description .. "\n\n" .. world.L["chat.spam.hidden"]:format(2), "counted")

    Set(world, "enabled", false)
    equal(row:GetTooltip(), description, "not while off")
end)

-- Command palette -----------------------------------------------------------------

test("opens the lists from the command palette, with Options", function(world)
    world:Bind("CTRL-K", "FOREVERENHANCED_PALETTE")
    world:PressKey("CTRL-K")
    world:Type(world.L["chat.spam.commands.words"])
    world:PressKey("ENTER")
    world:NextFrame()
    expect(SettingsPanel:IsShown(), "Options open")
    expect(ForeverEnhancedSpamWordsEditor:IsShown(), "window open")
end)
