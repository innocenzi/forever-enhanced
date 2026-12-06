-- The chat filter: hides what the feature's settings call spam.
--
-- Chat filters (from Blizzard's code on the `forever` branch, unmeasured; ours
-- are this one, quests.helpers' announcements.lua and map.layers' swap.lua):
-- ChatFrameUtil.AddMessageEventFilter(event, filter) and
-- RemoveMessageEventFilter keep filters in secure arrays, so they can be
-- removed and don't taint chat. Blizzard's chat frames run a message's
-- filters once per chat window showing it
-- (ChatFrameMixin:MessageEventHandler), with the event's arguments (11: the
-- line ID, which tells a message apart; 12: the sender's GUID; 6: "GM" for a
-- game master), and skip ours when the client keeps the message secret.
-- Filters don't reach chat bubbles.
--
-- So a filter that counts or remembers messages judges each line once: the
-- verdict on a message is worked out at the first window, and given again to
-- the others. A second look would count it twice, and take it for a repeat
-- of itself.
--
-- In order, a message is:
--   shown   when it's the player's own, or a game master's;
--   hidden  when its sender is on the players list;
--   shown   when its sender is a friend, a guildmate or in the group;
--   hidden  when it holds a listed word, is an advert (in say and yell, and in
--           channels with "advertChannels"), or repeats what its sender sent
--           within the last minutes.

local _, ns = ...

local Spam = ns:GetFeature("chat", "spam")

local Filter = {}
Spam.Filter = Filter

-- The chat events of each option of the "chats" setting.
local EVENTS = {
    say = { "CHAT_MSG_SAY", "CHAT_MSG_YELL" },
    channels = { "CHAT_MSG_CHANNEL" },
    whispers = { "CHAT_MSG_WHISPER" },
    emotes = { "CHAT_MSG_EMOTE" },
}

-- Where players around hear sales and services. Channels have one for trade:
-- adverts stay there unless the player asks ("advertChannels").
local ADVERT_EVENTS = { CHAT_MSG_SAY = true, CHAT_MSG_YELL = true }
local CHANNEL_EVENT = "CHAT_MSG_CHANNEL"

-- A profession's link ("[Tailoring]"): nobody links theirs but to offer it.
local PROFESSION_LINK = "|Htrade:"

-- Shorter messages (letters and digits) are never repeats: people do say "ok"
-- or "merci" twice.
local MIN_REPEAT_LETTERS = 12
-- How often the memory of repeats drops what is too old to matter.
local SWEEP_SECONDS = 60

-- Each advert word as a pattern matching it as whole words.
local advertPatterns = {}
for index, word in ipairs(Spam.ADVERT_WORDS) do
    advertPatterns[index] = "%f[%w]" .. word .. "%f[%W]"
end

-- Repeats -------------------------------------------------------------------

-- When each sender last sent each text: { [sender .. "\n" .. text] = GetTime() }.
local lastSent = {}
local nextSweep = 0

local function Sweep(now, window)
    for key, sent in pairs(lastSent) do
        if now - sent >= window then
            lastSent[key] = nil
        end
    end
    nextSweep = now + SWEEP_SECONDS
end

-- Whether `sender` already sent this text within the setting's minutes. Every
-- time they send it counts: repeated without a pause, it never shows again.
local function IsRepeat(sender, plain)
    local text = ns:SqueezeSearchText(plain)
    if #text < MIN_REPEAT_LETTERS then
        return false
    end
    local now, window = GetTime(), Spam.db.repeatMinutes * 60
    if now >= nextSweep then
        Sweep(now, window)
    end
    local key = sender .. "\n" .. text
    local sent = lastSent[key]
    lastSent[key] = now
    return sent ~= nil and now - sent < window
end

-- Verdict -------------------------------------------------------------------

local function HasWord(plain)
    for _, word in ipairs(Spam.Words:GetFolded()) do
        if plain:find(word, 1, true) then
            return true
        end
    end
    return false
end

-- Whether adverts are hidden in the chat of `event`.
local function HidesAdvertsIn(event)
    if not Spam.db.adverts then
        return false
    end
    return ADVERT_EVENTS[event] == true or (event == CHANNEL_EVENT and Spam.db.advertChannels)
end

local function IsAdvert(message, plain)
    if message:find(PROFESSION_LINK, 1, true) then
        return true
    end
    for _, pattern in ipairs(advertPatterns) do
        if plain:find(pattern) then
            return true
        end
    end
    return false
end

-- Whether the sender is someone the player knows: only the players list hides them.
local function IsKnown(sender, guid)
    if type(guid) == "string" and guid ~= "" then
        if C_FriendList.IsFriend(guid) or C_PartyInfo.IsGUIDInGroup(guid) then
            return true
        end
    end
    return IsInGuild() and C_GuildInfo.MemberExistsByName(sender)
end

local function IsSpam(event, message, author, flags, guid)
    if flags == "GM" or flags == "DEV" or ns:IsFromPlayer(author) then
        return false
    end
    local db = Spam.db
    local sender = Spam.Players:Clean(author)
    if db.players and Spam.Players:Has(sender) then
        return true
    end
    if IsKnown(sender, guid) then
        return false
    end
    -- As the player reads it, folded: links by their name, no colors.
    local plain = ns:FoldSearchText(ns:StripChatCodes(message))
    if db.words and HasWord(plain) then
        return true
    end
    if HidesAdvertsIn(event) and IsAdvert(message, plain) then
        return true
    end
    return db.repeats and IsRepeat(sender, plain)
end

-- The last message judged, and whether it was hidden.
local lastLineID, lastMessage, lastAuthor, lastHidden

-- Chat filter: returning true hides the message. The client may keep a
-- message secret from addons (group chat, seen in game): such messages can't
-- be read, so they stay.
local function HideSpam(_, event, message, author, _, _, _, flags, _, _, _, _, lineID, guid)
    if
        ns:IsAnySecret(message, author, flags, lineID, guid)
        or type(message) ~= "string"
        or type(author) ~= "string"
    then
        return false
    end
    if lineID ~= lastLineID or message ~= lastMessage or author ~= lastAuthor then
        lastLineID, lastMessage, lastAuthor = lineID, message, author
        lastHidden = IsSpam(event, message, author, flags, guid) == true
        if lastHidden then
            Spam:CountHidden()
        end
    end
    return lastHidden
end

-- Lifecycle -----------------------------------------------------------------

-- The events filtered now: { [event] = true }.
local filtered = {}

-- Filters the chat the settings name, while the feature is on.
function Filter:Sync()
    local active = Spam:IsActive()
    for option, events in pairs(EVENTS) do
        local wanted = active and Spam.db.chats[option] == true
        for _, event in ipairs(events) do
            if wanted and not filtered[event] then
                filtered[event] = true
                ChatFrameUtil.AddMessageEventFilter(event, HideSpam)
            elseif not wanted and filtered[event] then
                filtered[event] = nil
                ChatFrameUtil.RemoveMessageEventFilter(event, HideSpam)
            end
        end
    end
    if not active then
        wipe(lastSent)
        lastLineID, lastMessage, lastAuthor, lastHidden = nil, nil, nil, nil
    end
end
