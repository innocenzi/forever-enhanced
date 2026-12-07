-- Spam filter: hides spam from every chat window, in the chat the player
-- chooses ("chats": say and yell, channels, whispers, emotes). Four kinds, each
-- behind its toggle:
-- "repeats": a message its sender already sent in the last "repeatMinutes".
-- "adverts": sales and services shouted in say and yell (a profession link, or
-- a word such as "WTS", "LFW" or "selling"), and in channels too with
-- "advertChannels" (off by default: Trade is where they belong).
-- "players": every message of the players the player chose, from a name's
-- menu in chat or the list's window.
-- "words": every message holding a word or phrase the player listed.
-- The player's own messages always show, and only the players list hides a
-- friend's, a guildmate's or a group member's. Chat bubbles stay. The feature's
-- tooltip in Options tells how many messages were hidden this session.
--
-- Both lists are saved for the account: spam is the same for every character.
--
-- Files of this slice:
--   feature.lua   registration, schema, the two lists, the count and lifecycle (this file)
--   locales.lua   strings
--   keywords.lua  adverts: the words that make a message one (hand-written)
--   filter.lua    the chat filter: what is spam, and the memory of repeats
--   menu.lua      players: the entry on a name's menu in chat
--   editor.lua    words, players: the windows listing them

local _, ns = ...

local CHAT_OPTIONS = { "say", "channels", "whispers", "emotes" }

local Spam = ns:RegisterFeature("chat", "spam", {
    page = "social",
    order = 1,
    settings = {
        { key = "chats", type = "multiselect", default = { say = true, channels = true }, options = CHAT_OPTIONS },
        { key = "repeats", type = "toggle", default = true },
        {
            key = "repeatMinutes",
            type = "slider",
            default = 5,
            min = 1,
            max = 30,
            step = 1,
            requires = { repeats = true },
        },
        { key = "adverts", type = "toggle", default = true },
        { key = "advertChannels", type = "toggle", default = false, requires = { adverts = true } },
        { key = "players", type = "toggle", default = true, action = "editPlayers" },
        { key = "words", type = "toggle", default = true, action = "editWords" },
    },
})

-- Lists ---------------------------------------------------------------------

-- A list the player edits, saved for the account under `key` as the texts
-- they gave, in the order given. Texts are told apart folded (case, accents).
local List = {}
List.__index = List

-- `clean(text)`: the text as the list keeps it.
local function CreateList(key, max, clean)
    return setmetatable({ key = key, max = max, clean = clean }, List)
end

function List:Clean(text)
    return self.clean(text)
end

function List:Saved()
    local store = Spam:GetAccountStore()
    if type(store[self.key]) ~= "table" then
        store[self.key] = {}
    end
    return store[self.key]
end

-- The list's texts, a copy.
function List:Get()
    local copy = {}
    for index, text in ipairs(self:Saved()) do
        copy[index] = text
    end
    return copy
end

-- The list's texts folded, in order: read on every chat message, so kept
-- until the list changes.
function List:GetFolded()
    if not self.folded then
        self.folded, self.lookup = {}, {}
        for index, text in ipairs(self:Saved()) do
            local folded = ns:FoldSearchText(text)
            self.folded[index] = folded
            self.lookup[folded] = index
        end
    end
    return self.folded
end

function List:Find(text)
    self:GetFolded()
    return self.lookup[ns:FoldSearchText(self:Clean(text))]
end

function List:Has(text)
    return self:Find(text) ~= nil
end

-- Adds `text`; false and why ("blank", "duplicate", "full") when it can't be.
function List:Add(text)
    text = self:Clean(text)
    if text == "" then
        return false, "blank"
    end
    if self:Has(text) then
        return false, "duplicate"
    end
    local saved = self:Saved()
    if #saved >= self.max then
        return false, "full"
    end
    table.insert(saved, text)
    self.folded = nil
    return true
end

function List:Remove(text)
    local index = self:Find(text)
    if index then
        table.remove(self:Saved(), index)
        self.folded = nil
    end
end

local function Trim(text)
    return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

Spam.MAX_LETTERS = 40

-- Words and phrases: any message holding one is hidden.
Spam.Words = CreateList("words", 30, Trim)

-- Players, by the name chat gives them ("First Surname"), without a realm.
Spam.Players = CreateList("players", 50, function(name)
    name = Trim(name)
    return name:match("^([^%-]+)") or name
end)

-- Count -----------------------------------------------------------------------

local hiddenCount = 0

-- A message was hidden (once a message, however many chat windows show it).
function Spam:CountHidden()
    hiddenCount = hiddenCount + 1
end

-- How many messages were hidden this session.
function Spam:GetHiddenCount()
    return hiddenCount
end

-- Ends the feature's tooltip in Options (core/settings.lua).
function Spam:GetStatusText()
    if hiddenCount == 0 then
        return nil
    end
    return ns.L["chat.spam.hidden"]:format(hiddenCount)
end

-- Lifecycle -------------------------------------------------------------------

function Spam:OnAction(key)
    if key == "editWords" then
        self.Editor:Toggle("words")
    elseif key == "editPlayers" then
        self.Editor:Toggle("players")
    end
end

function Spam:OnEnable()
    self.Menu:Install()
    self.Filter:Sync()
end

function Spam:OnDisable()
    self.Filter:Sync()
    self.Editor:Hide("words")
    self.Editor:Hide("players")
end

function Spam:OnSettingChanged(key)
    self.Filter:Sync()
    if (key == "words" or key == "players") and not self.db[key] then
        self.Editor:Hide(key)
    end
end
