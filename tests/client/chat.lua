-- The fake client's chat: chat windows, filters, bubbles, slash commands.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- Group chat goes to world.sentChat and incoming chat fires its event, shows a
-- chat bubble and runs through the registered chat filters
-- (world:ReceiveChat(event, message, author, info): the message gets the next
-- line ID, and the filters run once per chat window showing it, like the client;
-- ChatFrame1 and ChatFrame3 show what players say. Windows that don't agree on a
-- message are an error. It returns whether the message was hidden). Like the
-- client, bubbles are reused once hidden, and forbidden to addons while
-- world.bubblesForbidden (in dungeons and raids).
--
-- Slash commands are registered like in the client (SlashCmdList, SLASH_<KEY>n)
-- and run from world:Chat, which first imports them into hash_SlashCmdList.

local world, client = ...

-- Chat ----------------------------------------------------------------------------------

LE_PARTY_CATEGORY_HOME = 1
LE_PARTY_CATEGORY_INSTANCE = 2

function IsInGuild()
    return world.inGuild == true
end

-- world.guildMembers: the names of the guild's other members.
world.guildMembers = {}

C_GuildInfo = {
    MemberExistsByName = function(name)
        return world.inGuild == true and tContains(world.guildMembers, name)
    end,
}

function IsInGroup(category)
    if category == LE_PARTY_CATEGORY_HOME then
        return world.party
    elseif category == LE_PARTY_CATEGORY_INSTANCE then
        return world.instanceGroup
    end
    return world.party or world.instanceGroup
end

-- "Name-Realm" -> "Name" for players of the player's realm.
function Ambiguate(fullName, context)
    assert(context == "none", "only the none context is modelled")
    local name, realm = fullName:match("^(.-)%-(.+)$")
    if name and realm == world.player.realm then
        return name
    end
    return fullName
end

C_ChatInfo = {
    SendChatMessage = function(message, chatType)
        assert(#message <= 255, "chat message too long")
        assert(not message:find("|4"), "chat refuses grammar codes")
        table.insert(world.sentChat, { message = message, chatType = chatType })
    end,
}

-- Bubbles shown with the player's chat bubble options.
C_ChatBubbles = {
    GetAllChatBubbles = function(includeForbidden)
        local bubbles = {}
        for _, bubble in ipairs(world.chatBubbles) do
            if includeForbidden or not bubble.forbidden then
                table.insert(bubbles, bubble)
            end
        end
        return bubbles
    end,
}

-- world.chatFilters[event] = { filter, ... }, in registration order, without duplicates.
ChatFrameUtil = {
    AddMessageEventFilter = function(event, filter)
        world.chatFilters[event] = world.chatFilters[event] or {}
        if not tContains(world.chatFilters[event], filter) then
            table.insert(world.chatFilters[event], filter)
        end
    end,
    RemoveMessageEventFilter = function(event, filter)
        local filters = world.chatFilters[event] or {}
        for index = #filters, 1, -1 do
            if filters[index] == filter then
                table.remove(filters, index)
            end
        end
    end,
}

-- A quest's link put in chat by Shift Click, while the chat edit box is open (world.chatBoxOpen).
function ChatFrameUtil.TryInsertQuestLinkForQuestID(questID)
    if IsModifiedClick("CHATLINK") and world.chatBoxOpen then
        table.insert(world.chatLinks, "quest:" .. questID)
        return true
    end
    return false
end

-- Slash commands, as in the client: addons fill SlashCmdList and SLASH_<KEY>n, and
-- every chat line moves them into hash_SlashCmdList (keyed by the uppercase
-- command) and into the proxy table behind SlashCmdList.
SlashCmdList = setmetatable({}, { __index = {} })
hash_SlashCmdList = {}
hash_ChatTypeInfoList = {}

local function ImportSlashCommands()
    local proxy = getmetatable(SlashCmdList).__index
    for key, handler in pairs(SlashCmdList) do
        local i = 1
        local tag = _G["SLASH_" .. key .. i]
        while tag do
            hash_SlashCmdList[tag:upper()] = handler
            hash_ChatTypeInfoList[tag:upper()] = key
            i = i + 1
            tag = _G["SLASH_" .. key .. i]
        end
        proxy[key] = handler
    end
    wipe(SlashCmdList)
end

-- Chat tabs, as the client sets them up: ChatFrame1 (General) shows system
-- messages, ChatFrame2 (Combat Log) doesn't; ChatFrame3 is a tab the player
-- made for conversations, so what players say shows in two windows.
-- world.prints lists ChatFrame1's lines (text only); each frame's `lines`
-- keeps { text, r, g, b, id }.
ChatTypeInfo = { SYSTEM = { r = 1, g = 1, b = 0, id = 1 } }

local ChatFrameMethods = {}

function ChatFrameMethods:AddMessage(text, r, g, b, id)
    table.insert(self.lines, { text = text, r = r, g = g, b = b, id = id })
    if self == DEFAULT_CHAT_FRAME then
        table.insert(world.prints, text)
    end
end

function ChatFrameMethods:ContainsMessageGroup(group)
    return tContains(self.messageTypeList, group)
end

local function CreateChatFrame(name, groups)
    _G[name] = setmetatable({ lines = {}, messageTypeList = groups }, { __index = ChatFrameMethods })
    return _G[name]
end

local CONVERSATION_GROUPS = { "SAY", "YELL", "EMOTE", "PARTY", "RAID", "INSTANCE_CHAT", "WHISPER", "CHANNEL" }

CHAT_FRAMES = { "ChatFrame1", "ChatFrame2", "ChatFrame3" }
DEFAULT_CHAT_FRAME = CreateChatFrame("ChatFrame1", { "GUILD", "SYSTEM", "LOOT", unpack(CONVERSATION_GROUPS) })
CreateChatFrame("ChatFrame2", { "COMBAT_XP_GAIN", "COMBAT_HONOR_GAIN" })
CreateChatFrame("ChatFrame3", CONVERSATION_GROUPS)

-- world.chatLinks: links put in the chat edit box (Shift Click on a link).
function ChatFrameUtil.InsertLink(link)
    table.insert(world.chatLinks, link)
    return true
end

-- The chat edit box: active while world.chatBoxOpen. Like the client
-- (ChatFrameUtil.OpenChat, forever branch), opening it activates it, then the
-- box sets its text in its next OnUpdate, after the frame's timers here:
-- links put in before are gone.
local chatEditBox = CreateFrame("Frame")
chatEditBox:Hide()
chatEditBox:SetScript("OnUpdate", function(self)
    if self.setText == 1 then
        self.setText = 0
        wipe(world.chatLinks)
    end
end)

function ChatFrameUtil.GetActiveWindow()
    return world.chatBoxOpen and chatEditBox or nil
end

function ChatFrameUtil.ActivateChat(editBox)
    world.chatBoxOpen = true
    editBox:Show()
end

-- The player opens the chat box (Enter: the OPENCHAT binding, ChatFrameUtil.OpenChat("")).
function world:OpenChat()
    ChatFrameUtil.ActivateChat(chatEditBox)
    chatEditBox.text = ""
    chatEditBox.setText = 1
end

function ChatFrameUtil.ForEachChatFrame(func)
    for _, frameName in pairs(CHAT_FRAMES) do
        func(_G[frameName])
    end
end

-- The player sends `text` from the chat edit box. Returns false when it names no
-- slash command (the client then prints its help hint).
function world:Chat(text)
    local command, message = text:match("^(/%S+)%s*(.-)$")
    ImportSlashCommands()
    local handler = hash_SlashCmdList[command:upper()]
    if not handler then
        return false
    end
    handler(strtrim(message))
    return true
end

-- The message group of a chat event, as chat windows list them
-- (CHAT_MSG_PARTY_LEADER: "PARTY").
local function ChatGroup(event)
    return (event:gsub("^CHAT_MSG_", ""):gsub("_LEADER$", ""))
end

-- A chat message from `author` ("Name-Realm", or "First Surname"); true when
-- the filters hid it. Either may be secret (world:Secret); the bubble shows
-- the text all the same. `info` gives the event's other arguments: { guid,
-- flags ("GM"), channel (its name), zoneChannelID, channelIndex }; each
-- message gets the next line ID (world.chatLineID).
-- Like the client's chat frames (ChatFrameMixin:MessageEventHandler), every
-- chat window showing the event's group runs the filters, with the same
-- arguments: windows that don't agree on a message are an error here.
function world:ReceiveChat(event, message, author, info)
    info = info or {}
    self.chatLineID = self.chatLineID + 1
    local arguments = {
        message,
        author,
        "",
        info.channel and (info.channelIndex or 1) .. ". " .. info.channel or "",
        "",
        info.flags or "",
        info.zoneChannelID or 0,
        info.channelIndex or 0,
        info.channel or "",
        0,
        self.chatLineID,
        info.guid or "",
    }
    self:Fire(event, unpack(arguments, 1, 12))
    self:ShowChatBubble(self:Reveal(message))
    local group, hidden = ChatGroup(event), nil
    for _, frameName in ipairs(CHAT_FRAMES) do
        local frame = _G[frameName]
        if frame:ContainsMessageGroup(group) then
            local hiddenHere = false
            for _, filter in ipairs(self.chatFilters[event] or {}) do
                if filter(frame, event, unpack(arguments, 1, 12)) then
                    hiddenHere = true
                    break
                end
            end
            assert(hidden == nil or hidden == hiddenHere, "chat windows disagree on a message")
            hidden = hiddenHere
        end
    end
    return hidden == true
end

-- The text a bubble shows for a chat message, as measured: links by their
-- name, without brackets or color, and {rt1} as the star icon.
local function BubbleText(message)
    return (
        message
            :gsub("|c%x%x%x%x%x%x%x%x|H.-|h%[(.-)%]|h|r", "%1")
            :gsub("|H.-|h%[(.-)%]|h", "%1")
            :gsub("{rt1}", "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:0|t")
    )
end

-- Shows `message` in a chat bubble (a ChatBubbleTemplate under the client's
-- frame), reusing a hidden one like the client.
function world:ShowChatBubble(message)
    local bubble
    for _, candidate in ipairs(self.chatBubbles) do
        if not candidate:IsShown() and candidate.forbidden == self.bubblesForbidden then
            bubble = candidate
            break
        end
    end
    if not bubble then
        bubble = CreateFrame("Frame")
        bubble.forbidden = self.bubblesForbidden
        local content = CreateFrame("Frame", nil, bubble)
        content.String = content:CreateFontString()
        function bubble:GetChildren()
            return content
        end
        table.insert(self.chatBubbles, bubble)
    end
    bubble:GetChildren().String:SetText(BubbleText(message))
    bubble:Show()
end

-- Hides every bubble, as when their messages time out.
function world:ExpireChatBubbles()
    for _, bubble in ipairs(self.chatBubbles) do
        bubble:Hide()
    end
end

-- Whether the player sees a bubble for this chat message.
function world:IsChatBubbleVisible(message)
    for _, bubble in ipairs(self.chatBubbles) do
        local content = bubble:GetChildren()
        if bubble:IsShown() and content.String:GetText() == BubbleText(message) and content:GetAlpha() > 0 then
            return true
        end
    end
    return false
end
