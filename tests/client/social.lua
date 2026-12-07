-- The fake client's the group, invites, friends, addon messages, who.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The player can be in a party and/or an instance group (world.party,
-- world.instanceGroup).

local world, client = ...
local SERVER_CONFIRM_SECONDS = client.SERVER_CONFIRM_SECONDS

-- The others in the party are world.partyMembers ({ name, surname, guid,
-- leader }); world.groupLeader is "player" when the player leads. Invites the
-- player sends go to world.invites. An invite received (world:ReceiveInvite) is
-- world.pendingInvite until joined or declined; AcceptGroup joins after
-- SERVER_CONFIRM_SECONDS (world.acceptedInvite), DeclineGroup drops it
-- (world.declinedInvite). world.leftGroups counts the groups left;
-- world.lfgListed: listed in the group finder.

world.invites = {}
world.leftGroups = 0
world.lfgListed = false

-- world.inRaid: the party is a raid; world.raidAssistant: the player is one
-- of its assistants (world:SetRaid).
function IsInRaid()
    return world.inRaid == true
end

function UnitIsGroupAssistant(unit)
    return unit == "player" and world.inRaid == true and world.raidAssistant == true
end

-- The player in a raid (or out of it: `inRaid` false), leading or assisting it or not.
function world:SetRaid(inRaid, leader, assistant)
    self.party = inRaid or self.party
    self.inRaid = inRaid
    self.groupLeader = leader and "player" or nil
    self.raidAssistant = assistant
    self:Fire("GROUP_ROSTER_UPDATE")
end

function UnitIsGroupLeader(unit)
    if unit == "player" then
        return world.party and world.groupLeader == "player"
    end
    local index = unit:match("^party(%d)$")
    local member = index and world.partyMembers[tonumber(index)]
    return member ~= nil and member.leader == true
end

-- The party's other members (party1 to partyN).
function GetNumSubgroupMembers()
    return world.party and #world.partyMembers or 0
end

function GetNumGroupMembers()
    return world.party and #world.partyMembers + 1 or 0
end

local function MemberOf(fullName, leader)
    local name, surname = fullName:match("^(%S+) (.+)$")
    return { name = name or fullName, surname = surname, guid = "Player-1-" .. fullName, leader = leader }
end

local joinTimer

function AcceptGroup()
    local inviter = assert(world.pendingInvite, "no invite to accept")
    world.acceptedInvite = inviter
    joinTimer = C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        world:JoinGroup(inviter)
    end)
end

function DeclineGroup()
    world.declinedInvite = world.pendingInvite
    world.pendingInvite = nil
    if joinTimer then
        joinTimer:Cancel()
        joinTimer = nil
    end
end

C_LFGList = {
    HasActiveEntryInfo = function()
        return world.lfgListed
    end,
}

-- Friends and addon messages -------------------------------------------------------------
-- world.friends: character friends { guid, name, className, connected } (name
-- without the realm for the player's realm, like the client; className
-- localized, as LocalizedClassList gives it). world.bnetFriends: Battle.net
-- friends, each a list of game accounts { gameAccountID, playerGuid, isOnline,
-- clientProgram, wowProjectID, characterName, classFilename }.
-- world.players[guid] = { name, realm, class } answers GetPlayerInfoByGUID (the
-- client's cache of players met this session), and world.groupGUIDs[guid] puts
-- one in the group (as being in world.partyMembers does; the player is in theirs).
--
-- Sent addon messages go to world.sentAddon ({ prefix, message, chatType,
-- target } for whispers, { prefix, message, gameAccountID } for Battle.net).
-- The client allows ADDON_MESSAGE_BURST messages per prefix, then one per
-- second, and returns AddonMessageThrottle past that. It refuses secret messages,
-- and all of them (AddOnMessageLockdown) while world.addonLockdown (dungeons,
-- raids).

local ADDON_MESSAGE_BURST = 10

world.friends = {}
world.bnetFriends = {}
world.players = {}
world.groupGUIDs = {}
world.sentAddon = {}
world.addonPrefixes = {}
world.addonAllowance = {}

BNET_CLIENT_WOW = "WoW"
WOW_PROJECT_ID = 16

Enum.SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8, AddOnMessageLockdown = 11 }
Enum.AddOnEnableState = { None = 0, Some = 1, All = 2 }

local function SpendAllowance(prefix)
    local allowance = world.addonAllowance[prefix] or { tokens = ADDON_MESSAGE_BURST, at = world.now }
    allowance.tokens = math.min(ADDON_MESSAGE_BURST, allowance.tokens + (world.now - allowance.at))
    allowance.at = world.now
    world.addonAllowance[prefix] = allowance
    if allowance.tokens < 1 then
        return false
    end
    allowance.tokens = allowance.tokens - 1
    return true
end

local function SendAddon(prefix, record)
    assert(world.addonPrefixes[prefix], "unregistered prefix " .. prefix)
    assert(not issecretvalue(record.message), "secret addon message")
    assert(#record.message <= 255, "addon message too long")
    if world.addonLockdown then
        return Enum.SendAddonMessageResult.AddOnMessageLockdown
    end
    if not SpendAllowance(prefix) then
        return Enum.SendAddonMessageResult.AddonMessageThrottle
    end
    record.prefix = prefix
    table.insert(world.sentAddon, record)
    return Enum.SendAddonMessageResult.Success
end

C_ChatInfo.RegisterAddonMessagePrefix = function(prefix)
    assert(#prefix <= 16, "prefix too long")
    world.addonPrefixes[prefix] = true
    return true
end

-- Whispers, and group messages (PARTY, RAID, INSTANCE_CHAT: no target).
local GROUP_ADDON_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

C_ChatInfo.SendAddonMessage = function(prefix, message, chatType, target)
    assert(chatType == "WHISPER" and target or GROUP_ADDON_CHANNELS[chatType] and not target, "unmodelled chat type")
    return SendAddon(prefix, { message = message, chatType = chatType, target = target })
end

C_FriendList = {
    GetNumFriends = function()
        return #world.friends
    end,
    IsFriend = function(guid)
        for _, friend in ipairs(world.friends) do
            if friend.guid == guid then
                return true
            end
        end
        return false
    end,
    GetFriendInfoByIndex = function(index)
        local friend = world.friends[index]
        if friend then
            return {
                name = friend.name,
                guid = friend.guid,
                className = friend.className,
                connected = friend.connected ~= false,
            }
        end
    end,
}

function BNGetNumFriends()
    local online = 0
    for _, accounts in ipairs(world.bnetFriends) do
        for _, account in ipairs(accounts) do
            if account.isOnline ~= false then
                online = online + 1
                break
            end
        end
    end
    return #world.bnetFriends, online
end

C_BattleNet = {
    GetFriendNumGameAccounts = function(friendIndex)
        return #world.bnetFriends[friendIndex]
    end,
    GetFriendGameAccountInfo = function(friendIndex, accountIndex)
        local account = world.bnetFriends[friendIndex][accountIndex]
        if account then
            return {
                gameAccountID = account.gameAccountID,
                playerGuid = account.playerGuid,
                isOnline = account.isOnline ~= false,
                clientProgram = account.clientProgram or BNET_CLIENT_WOW,
                wowProjectID = account.wowProjectID or WOW_PROJECT_ID,
                characterName = account.characterName,
                classFilename = account.classFilename,
            }
        end
    end,
    SendGameData = function(gameAccountID, prefix, data)
        return SendAddon(prefix, { message = data, gameAccountID = gameAccountID })
    end,
}

C_PartyInfo = {
    IsGUIDInGroup = function(guid)
        for _, member in ipairs(world.party and world.partyMembers or {}) do
            if member.guid == guid then
                return true
            end
        end
        return world.groupGUIDs[guid] == true or (world.party and guid == world.player.guid)
    end,
    InviteUnit = function(name)
        table.insert(world.invites, name)
    end,
    LeaveParty = function()
        world:LeaveGroup()
    end,
}

function LocalizedClassList(isFemale)
    if isFemale then
        return { MAGE = "Magicienne", WARRIOR = "Guerrière" }
    end
    return { MAGE = "Mage", WARRIOR = "Guerrier" }
end

function GetPlayerInfoByGUID(guid)
    local player = world.players[guid]
    if player then
        return player.class:lower(), player.class, "Human", "Human", 2, player.name, player.realm
    end
end

-- The player search: the client runs an addon's search (SendWho) only from a
-- click or a key press (world.hardware). Searches go to world.whoQueries ({
-- text, origin, filters }); world:AnswerWho(rows) fires WHO_LIST_UPDATE with
-- rows { fullName, area, fullGuildName }. world.whoToUi follows SetWhoToUi.

world.whoQueries = {}
world.whoRows = {}
world.whoToUi = false

Enum.SocialWhoOrigin = { Unknown = 0, Social = 1, Chat = 2, Item = 3 }
WHO_TAG_ZONE = "z-"
ERR_CHAT_PLAYER_NOT_FOUND_S = ({
    enUS = "No player named '%s' is currently playing.",
    frFR = "Aucun joueur nommé '%s' n'est connecté.",
})[TEST_LOCALE]

C_FriendList.SendWho = function(text, origin, filters)
    assert(world.hardware > 0, "SendWho only runs from a click or a key press")
    table.insert(world.whoQueries, { text = text, origin = origin, filters = filters })
end
C_FriendList.SetWhoToUi = function(toUi)
    world.whoToUi = toUi == true
end
C_FriendList.GetNumWhoResults = function()
    return #world.whoRows, #world.whoRows
end
C_FriendList.GetWhoInfo = function(index)
    local row = world.whoRows[index]
    if row then
        return { fullName = row.fullName, area = row.area, fullGuildName = row.fullGuildName or "" }
    end
end

function world:AnswerWho(rows)
    self.whoRows = rows
    self:Fire("WHO_LIST_UPDATE")
end

-- Blizzard's who lists open their window on any search's answer: the group
-- finder's (Blizzard_GroupFinder_VanillaStyle, loaded here) and the Friends
-- frame's (while the social UI is off, as here).
for _, name in ipairs({ "FriendsFrame", "LFGWhoListFrame" }) do
    local list = CreateFrame("Frame", name)
    list:Hide()
    list:RegisterEvent("WHO_LIST_UPDATE")
    list:SetScript("OnEvent", function(self)
        self:Show()
    end)
end

-- An invite from `name` ("First Surname" or "Name").
function world:ReceiveInvite(name)
    self.pendingInvite = name
    StaticPopup_Show("PARTY_INVITE", name)
    self:Fire("PARTY_INVITE_REQUEST", name, false, false, false, false, false, nil, false)
end

-- Joins the group `name` leads (the invite of `name` accepted).
function world:JoinGroup(name)
    self.pendingInvite = nil
    joinTimer = nil
    self.party = true
    self.groupLeader = "party1"
    self.partyMembers = { MemberOf(name, true) }
    self:Fire("GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    self:Fire("GROUP_ROSTER_UPDATE")
end

function world:LeaveGroup()
    if not self.party then
        return
    end
    self.party = false
    self.groupLeader = nil
    self.partyMembers = {}
    self.leftGroups = self.leftGroups + 1
    self:Fire("GROUP_LEFT", LE_PARTY_CATEGORY_HOME)
    self:Fire("GROUP_ROSTER_UPDATE")
end

-- `name` accepts the player's invite: the player leads.
function world:GuestJoins(name)
    local forming = not self.party
    self.party = true
    self.groupLeader = "player"
    table.insert(self.partyMembers, MemberOf(name, false))
    if forming then
        self:Fire("GROUP_JOINED", LE_PARTY_CATEGORY_HOME)
    end
    self:Fire("GROUP_ROSTER_UPDATE")
end

function world:GuestLeaves(name)
    for index, member in ipairs(self.partyMembers) do
        if member.guid == "Player-1-" .. name then
            table.remove(self.partyMembers, index)
            break
        end
    end
    if #self.partyMembers == 0 then
        self:LeaveGroup()
    else
        self:Fire("GROUP_ROSTER_UPDATE")
    end
end

-- The friend pins on the map: { guid, x, y }, sorted by GUID.
function world:FriendPins()
    local pins = {}
    for _, pin in ipairs(WorldMapFrame.pins) do
        if pin.template == "ForeverEnhancedFriendPinTemplate" then
            table.insert(pins, { guid = pin.guid, x = pin.position.x, y = pin.position.y, frame = pin })
        end
    end
    table.sort(pins, function(a, b)
        return a.guid < b.guid
    end)
    return pins
end

-- The prefix of the addon's own friends protocol, the default of the two below.
local FRIENDS_PREFIX = "FEFriends"

-- An addon message whispered by `sender` ("Name-Realm"), on the addon's prefix by default.
function world:ReceiveWhisperAddon(message, sender, prefix)
    self:Fire("CHAT_MSG_ADDON", prefix or FRIENDS_PREFIX, message, "WHISPER", sender, "", 0, 0, "", 0)
end

-- An addon message `sender` ("Name-Realm") sent to the group on `chatType`
-- (PARTY, RAID, INSTANCE_CHAT). Any of them may be secret (world:Secret).
function world:ReceiveGroupAddon(prefix, message, chatType, sender)
    self:Fire("CHAT_MSG_ADDON", prefix, message, chatType, sender, "", 0, 0, "", 0)
end

-- Battle.net game data from the friend playing on `gameAccountID`.
function world:ReceiveGameData(message, gameAccountID, prefix)
    self:Fire("BN_CHAT_MSG_ADDON", prefix or FRIENDS_PREFIX, message, "WHISPER", gameAccountID)
end
