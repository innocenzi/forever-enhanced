-- How entries read and look, shared by the tabs' lists and the details
-- pane: names and their colors, icons (an NPC's round portrait, an object
-- drawn by what it is), the rows that list entries, levels colored by
-- difficulty, places, and the facts of each kind. Everything in the player's
-- language, game names in the client's.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Describe = {}
Encyclopedia.Describe = Describe

local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

-- Names and colors ---------------------------------------------------------------

function Describe:GetName(record)
    return record and record.name or L["interface.encyclopedia.unknown"]
end

-- An item's quality color, a quest's gold (as in the quest log), white otherwise.
function Describe:GetColor(record)
    if record and record.quality then
        local r, g, b = C_Item.GetItemQualityColor(record.quality)
        if r then
            return r, g, b
        end
    elseif record and record.kind == "quest" then
        return NORMAL_FONT_COLOR:GetRGB()
    end
    return HIGHLIGHT_FONT_COLOR:GetRGB()
end

-- r, g, b of a color: a ColorMixin, or a plain { r, g, b } (the quest
-- difficulty colors, the tooltip data's); white for none.
function Describe:RGB(color)
    if not color then
        return 1, 1, 1
    elseif color.GetRGB then
        return color:GetRGB()
    end
    return color.r or 1, color.g or 1, color.b or 1
end

-- Icons ------------------------------------------------------------------------------

-- What an object is, drawn: a gathering node's profession, a crafting spot's,
-- a service, a quest object; a chest for one holding loot.
local SKILL_ICONS = {
    herbalism = "Interface\\Icons\\Trade_Herbalism",
    mining = "Interface\\Icons\\Trade_Mining",
    lockpicking = "Interface\\Icons\\INV_Misc_Key_03",
    fishing = "Interface\\Icons\\Trade_Fishing",
}
-- The game object types (an object's `objectType`) that are a service.
local OBJECT_TYPE_MAILBOX = 19
local OBJECT_TYPE_MEETING_STONE = 23
-- Each service's name (interface.encyclopedia.services.<key>) and icon.
local SERVICES = {
    [OBJECT_TYPE_MAILBOX] = { key = "mailbox", icon = "Interface\\Icons\\INV_Letter_15" },
    [OBJECT_TYPE_MEETING_STONE] = { key = "meetingStone", icon = "Interface\\Icons\\INV_Misc_Rune_01" },
}
-- A quest's mark, as the map shows quests to pick up: drawn at its own
-- proportions, unframed, never stretched to a square.
local QUEST_MARK = "QuestNormal"
-- Its height, as a share of the icon's.
local MARK_SCALE = 0.62
local OTHER_OBJECT_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
-- The player's progress (available.lua, progress.lua), drawn as the game
-- does: a quest in the log is the gossip window's question mark, grey while
-- not yet complete (gold once it is), a completed quest a check mark, as
-- tall as the quest's mark; a known spell has a check in its icon's corner.
local QUEST_IN_LOG_MARK = "Interface\\GossipFrame\\ActiveQuestIcon"
local CHECK_MARK = "Interface\\RaidFrame\\ReadyCheck-Ready"
-- The known spell's check, as a share of the icon's size, and how far past
-- its corner it sits.
local KNOWN_SCALE, KNOWN_OVERHANG = 0.5, 3
-- A check after a text (a spell's rank known), as tall as the text.
Describe.CHECK_TEXT = ("|T%s:0|t"):format(CHECK_MARK)

local function ObjectIcon(record)
    if record.skill and SKILL_ICONS[record.skill.skill] then
        return SKILL_ICONS[record.skill.skill]
    end
    local profession = record.focusProfessions and record.focusProfessions[1]
    local professionIcon = profession and C_Spell.GetSpellTexture(profession)
    if professionIcon then
        return professionIcon
    end
    local service = record.objectType and SERVICES[record.objectType]
    if service then
        return service.icon
    end
    if record.links.contains then
        return Encyclopedia.Kinds:Get("object").icon
    end
    if record.links.starts or record.links.ends then
        return QUEST_MARK
    end
    return OTHER_OBJECT_ICON
end

-- Round (an NPC's portrait, as Blizzard draws faces) or square. The texture
-- keeps its round mask (RoundMask, created on first use) and whether it is
-- applied (isRound).
local function SetRound(texture, round)
    local mask = texture.RoundMask
    if round and not mask then
        mask = texture:GetParent():CreateMaskTexture()
        mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(texture)
        texture.RoundMask = mask
    end
    if mask and round ~= (texture.isRound == true) then
        if round then
            texture:AddMaskTexture(mask)
        else
            texture:RemoveMaskTexture(mask)
        end
        texture.isRound = round
    end
end

-- Draws the entry's icon on `texture`: an NPC's round portrait (from its
-- display ID, as the client renders a face), an object's by what it is, an
-- item's own, else its kind's.
-- Returns true, the texture left empty, for a quest's mark (DrawFramedIcon
-- draws it).
function Describe:SetIcon(texture, kind, record)
    local portrait = record and record.displayID
    SetRound(texture, portrait ~= nil)
    local icon
    if kind == "quest" then
        icon = QUEST_MARK
    elseif record and kind == "object" then
        icon = ObjectIcon(record)
    elseif not portrait then
        icon = record and record.icon or Encyclopedia.Kinds:Get(kind).icon
    end
    if icon == QUEST_MARK then
        texture:SetTexture(nil)
        return true
    end
    if portrait and not icon then
        SetPortraitTextureFromCreatureDisplayID(texture, record.displayID)
    else
        texture:SetTexture(icon)
    end
    return false
end

-- Framed icons -------------------------------------------------------------------------
-- An icon with its frame, as the game draws them: a portrait in the
-- Adventure Guide's gold ring (its map pins' 36 px portrait in a 50 px ring),
-- an item in its quality's border, any other icon in a grey border.

local RING = "Interface\\EncounterJournal\\UI-EncounterJournalTextures"
local RING_COORDS = { 0.84960938, 0.97070313, 0.42871094, 0.48828125 }
local RING_SCALE = 50 / 36
local BORDER = "Interface\\Common\\WhiteIconFrame"
local BORDER_GREY = 0.45

-- Adds an icon of `size` to `frame`, centered on its LEFT at `x` (or on its
-- CENTER when x is nil): frame.Icon, frame.Ring, frame.Border, frame.Mark
-- (a quest's mark, in the icon's middle), frame.Known (a known spell's
-- check, in its corner).
function Describe:CreateFramedIcon(frame, size, x)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    if x then
        icon:SetPoint("LEFT", x, 0)
    else
        icon:SetPoint("CENTER")
    end
    local ring = frame:CreateTexture(nil, "OVERLAY")
    ring:SetTexture(RING)
    ring:SetTexCoord(unpack(RING_COORDS))
    ring:SetSize(size * RING_SCALE, size * RING_SCALE)
    ring:SetPoint("CENTER", icon)
    local border = frame:CreateTexture(nil, "OVERLAY")
    border:SetTexture(BORDER)
    border:SetAllPoints(icon)
    local mark = frame:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("CENTER", icon)
    frame.markSize = size * MARK_SCALE
    local known = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    known:SetTexture(CHECK_MARK)
    known:SetSize(size * KNOWN_SCALE, size * KNOWN_SCALE)
    known:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", KNOWN_OVERHANG, -KNOWN_OVERHANG)
    known:Hide()
    frame.Icon, frame.Ring, frame.Border, frame.Mark, frame.Known = icon, ring, border, mark, known
end

-- A quest's mark by the player's progress: "!" to pick it up, at the atlas's
-- own proportions (as the game draws it beside a quest's name), grey while
-- it can't be taken, not yet or never (available.lua); a "?" while in the
-- quest log, grey until its objectives are complete (gold then, as the
-- gossip window marks a quest to turn in), a check once completed.
-- `status`: the quest's (Available's), when the caller already knows it
-- (a list's pass), else read now.
local function DrawQuestMark(frame, record, status)
    local mark, size = frame.Mark, frame.markSize
    status = status or record and Encyclopedia.Available:GetQuestStatus(record)
    if status == "inLog" or status == "completed" then
        mark:SetTexture(status == "inLog" and QUEST_IN_LOG_MARK or CHECK_MARK)
        mark:SetDesaturated(status == "inLog" and not C_QuestLog.IsComplete(record.id))
        mark:SetSize(size, size)
        return
    end
    mark:SetAtlas(QUEST_MARK)
    mark:SetDesaturated(status == "notYet" or status == "never")
    local info = C_Texture.GetAtlasInfo(QUEST_MARK)
    local scale = info and size / math.max(info.width, info.height, 1)
    if scale then
        mark:SetSize(info.width * scale, info.height * scale)
    else
        mark:SetSize(size, size)
    end
end

-- Shows or hides the known spell's check on a frame of CreateFramedIcon.
function Describe:ShowKnown(frame, known)
    frame.Known:SetShown(known)
end

-- Draws the entry's icon on a frame of CreateFramedIcon, framed. `round`:
-- every icon in the ring (map pins, as the game's own). `status`: a quest's
-- (Available's), when already known, else read for its mark.
function Describe:DrawFramedIcon(frame, kind, record, round, status)
    local mark = self:SetIcon(frame.Icon, kind, record)
    frame.Mark:SetShown(mark)
    if mark then
        local quest = kind == "quest" and record or nil
        DrawQuestMark(frame, quest, quest and status)
    end
    self:ShowKnown(frame, kind == "spell" and record ~= nil and Encyclopedia.Progress:IsSpellKnown(record.id))
    local portrait = round or (record and record.displayID ~= nil)
    if round then
        SetRound(frame.Icon, true)
    end
    frame.Ring:SetShown(portrait)
    frame.Border:SetShown(not portrait and not mark)
    if record and record.quality then
        frame.Border:SetVertexColor(self:GetColor(record))
    else
        frame.Border:SetVertexColor(BORDER_GREY, BORDER_GREY, BORDER_GREY)
    end
end

-- Rows ----------------------------------------------------------------------------------
-- A row of a list (the results, a section's links, the places): a framed
-- icon (or none), the name and a grey line under it, and on the right a value
-- with a note under it (an NPC's level, his rank). Lit like the friends list's
-- rows under the mouse. Two lines sit close together, centered on the row; a
-- line alone, centered. Both sides of a line are anchored by the same edge,
-- else they pull it apart.

-- What lights a row (or a button like one, Back) under the mouse.
Describe.HIGHLIGHT_TEXTURE = "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar"
-- The row picked (the results' entry shown, a spell's rank shown), lit like
-- the friends list's: blue, light enough to read the grey line through.
local SELECTED_TEXTURE = "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar-Blue"
-- The grey line under a name, readable on a highlighted row too.
Describe.SUBTITLE_COLOR = CreateColor(0.72, 0.72, 0.72)
-- From the icon to the texts, and from the texts to the value.
local ROW_GAP = 8
-- From the row's edge to its texts: on the left without an icon, on the right.
local ROW_LEFT_INSET, ROW_RIGHT_INSET = 6, 4
-- A faction's crest, as Forever's unit frames draw a player's: a quest of the
-- other faction only bears it in place of its value (its level), centered on
-- the row.
local FACTION_CRESTS = {
    A = "UI-HUD-UnitFrame-SmallCircle-Alliance",
    H = "UI-HUD-UnitFrame-SmallCircle-Horde",
}
local CREST_SIZE = 22
-- Two lines sit this far above and below the row's middle.
local LINE_OFFSET = 1

local function RowText(row, font, justify)
    local text = row:CreateFontString(nil, "ARTWORK", font)
    text:SetJustifyH(justify)
    text:SetWordWrap(false)
    return text
end

-- A row in `parent`: row.Name, row.Subtitle, row.Value and row.Note,
-- row.Crest (a faction's, hidden), and with an `iconSize`, a framed icon
-- centered on its left at `iconX`.
-- `valueWidth`: the least width of the value's column, for names to end in
-- line in a list whose values vary (levels).
function Describe:CreateEntryRow(parent, iconSize, iconX, valueWidth)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture(self.HIGHLIGHT_TEXTURE, "ADD")
    if iconSize then
        self:CreateFramedIcon(row, iconSize, iconX)
    end
    row.Name = RowText(row, "GameFontHighlight", "LEFT")
    row.Subtitle = RowText(row, "GameFontHighlightSmall", "LEFT")
    row.Subtitle:SetTextColor(self.SUBTITLE_COLOR:GetRGB())
    row.Value = RowText(row, "GameFontHighlight", "RIGHT")
    row.Note = RowText(row, "GameFontNormalSmall", "RIGHT")
    row.Crest = row:CreateTexture(nil, "ARTWORK")
    row.Crest:SetSize(CREST_SIZE, CREST_SIZE)
    row.Crest:Hide()
    row.valueWidth = valueWidth or 0
    return row
end

-- Adds row.Selected to a row of CreateEntryRow: the mark of the row picked,
-- shown by its list.
function Describe:AddSelectedTexture(row)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetTexture(SELECTED_TEXTURE)
    row.Selected:SetBlendMode("ADD")
end

-- `upper` and `lower` from `leftTo`'s `leftPoint` (at leftX) to the row's
-- RIGHT (at rightX): two lines, or `upper` alone when `lower` is empty.
local function AnchorLines(row, upper, lower, leftTo, leftPoint, leftX, rightX)
    upper:ClearAllPoints()
    lower:ClearAllPoints()
    if (lower:GetText() or "") ~= "" then
        upper:SetPoint("BOTTOMLEFT", leftTo, leftPoint, leftX, LINE_OFFSET)
        upper:SetPoint("BOTTOMRIGHT", row, "RIGHT", rightX, LINE_OFFSET)
        lower:SetPoint("TOPLEFT", leftTo, leftPoint, leftX, -LINE_OFFSET)
        lower:SetPoint("TOPRIGHT", row, "RIGHT", rightX, -LINE_OFFSET)
    else
        upper:SetPoint("LEFT", leftTo, leftPoint, leftX, 0)
        upper:SetPoint("RIGHT", row, "RIGHT", rightX, 0)
    end
end

-- Lays out the texts of a row of CreateEntryRow, once they are set.
function Describe:LayOutEntryRow(row)
    local crestWidth = row.Crest:IsShown() and CREST_SIZE or 0
    local valueWidth = math.max(row.valueWidth, crestWidth, row.Value:GetStringWidth(), row.Note:GetStringWidth())
    local valueLeft = -(ROW_RIGHT_INSET + valueWidth)
    AnchorLines(row, row.Value, row.Note, row, "RIGHT", valueLeft, -ROW_RIGHT_INSET)
    if crestWidth > 0 then
        -- Its right edge where the levels' is.
        row.Crest:ClearAllPoints()
        row.Crest:SetPoint("RIGHT", row, "RIGHT", -ROW_RIGHT_INSET, 0)
    end
    local nameRight = valueWidth > 0 and valueLeft - ROW_GAP or -ROW_RIGHT_INSET
    if row.Icon then
        AnchorLines(row, row.Name, row.Subtitle, row.Icon, "RIGHT", ROW_GAP, nameRight)
    else
        AnchorLines(row, row.Name, row.Subtitle, row, "LEFT", ROW_LEFT_INSET, nameRight)
    end
end

-- Draws an entry on a row of CreateEntryRow with an icon: its framed icon,
-- its name in its color, its grey line (`subtitle`, else GetSubtitle's), and
-- on the right `value` (in `valueColor`, see RGB) with `note` under it; a
-- quest of the other faction only, its crest instead (its level matters
-- little to a player who can't take it). `status`: a quest's, when already
-- known (DrawFramedIcon).
function Describe:DrawEntryRow(row, kind, record, value, valueColor, note, subtitle, status)
    self:DrawFramedIcon(row, kind, record, nil, status)
    row.Name:SetText(self:GetName(record))
    row.Name:SetTextColor(self:GetColor(record))
    row.Subtitle:SetText(subtitle or (record and self:GetSubtitle(record)) or "")
    local other = self:GetOtherFaction(record)
    if other then
        row.Crest:SetAtlas(FACTION_CRESTS[other])
        value, note = nil, nil
    end
    row.Crest:SetShown(other ~= nil)
    row.Value:SetText(value or "")
    row.Value:SetTextColor(self:RGB(valueColor))
    row.Note:SetText(note or "")
    self:LayOutEntryRow(row)
end

-- Why the player can't take the quest (its record), in their language: not
-- yet, or never (available.lua); nil when they can, have or did.
function Describe:GetQuestReason(record)
    local _, reason = Encyclopedia.Available:GetQuestStatus(record)
    return reason
end

-- Shows the game's tooltip of an item or a spell by `owner`, or a quest's
-- name and why the player can't take it, in red (as the game's tooltips
-- say what an item requires; `reason`: when already known, else read);
-- returns whether it did (other kinds, and quests the player can take, have
-- none).
function Describe:SetEntryTooltip(owner, kind, id, reason)
    if kind == "quest" then
        local record = Encyclopedia.Sources:Get("quest", id)
        reason = reason or record and self:GetQuestReason(record)
        if not reason then
            return false
        end
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetText(self:GetName(record), self:GetColor(record))
        GameTooltip_AddErrorLine(GameTooltip, reason)
        GameTooltip:Show()
        return true
    elseif kind ~= "item" and kind ~= "spell" then
        return false
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if kind == "item" then
        GameTooltip:SetItemByID(id)
    else
        GameTooltip:SetSpellByID(id)
    end
    GameTooltip:Show()
    return true
end

-- Levels ------------------------------------------------------------------------------

-- "21" or "14-15", and its color by difficulty for the player. A range is an
-- NPC's (minLevel, maxLevel). A quest's is the level it requires (1 when it
-- needs none), colored by its own (how hard it is): its recommended level is
-- one of its facts (GetQuestLevel); its maxLevel is the highest level that
-- can take it, not part of its level.
function Describe:GetLevel(record)
    -- Only quests have a level of their own, NPCs a range.
    if record.level and not record.minLevel then
        local level = record.level > 0 and record.level or nil
        local required = record.requiredLevel
        if not required or required < 1 then
            required = level and 1
        end
        if not required then
            return nil
        end
        return tostring(required), GetQuestDifficultyColor(level or required)
    end
    local minLevel = record.minLevel
    if not minLevel or minLevel <= 0 then
        return nil
    end
    local maxLevel = record.maxLevel or minLevel
    local text = maxLevel > minLevel and ("%d-%d"):format(minLevel, maxLevel) or tostring(minLevel)
    return text, GetQuestDifficultyColor(maxLevel)
end

-- The level a quest is meant for ("21"), and its color by difficulty for the
-- player; nil when it has none.
function Describe:GetQuestLevel(record)
    local level = record.level
    if not level or level <= 0 then
        return nil
    end
    return tostring(level), GetQuestDifficultyColor(level)
end

-- The level a quest or a spell needs ("14"), and its color by difficulty for
-- the player; nil at level 1, which needs none.
function Describe:GetRequiredLevel(record)
    local level = record.requiredLevel
    if not level or level <= 1 then
        return nil
    end
    return tostring(level), GetQuestDifficultyColor(level)
end

-- "Elite", "Rare Elite", "Boss", "Rare", or nil.
function Describe:GetRank(record)
    local rank = record.rank
    return rank and rank > 0 and rawget(L, "interface.encyclopedia.rank." .. rank) or nil
end

-- Places ------------------------------------------------------------------------------

-- Where a place ({ zone, dungeon }, or a record) is: its dungeon's name
-- inside one, else its zone's, in the client's language.
function Describe:GetPlaceName(place)
    local dungeon = place.dungeon and C_Map.GetAreaInfo(place.dungeon)
    if dungeon and dungeon ~= "" then
        return dungeon
    end
    local info = place.zone and C_Map.GetMapInfo(place.zone)
    return info and info.name
end

-- Every place the entry (or a group sharing its name) is found, each once.
function Describe:GetPlaceNames(record)
    local names, seen = {}, {}
    for _, place in ipairs(record.places or { record }) do
        local name = self:GetPlaceName(place)
        if name and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end
    return names
end

-- The place, or "3 places".
function Describe:GetPlace(record)
    local names = self:GetPlaceNames(record)
    if #names > 1 then
        return L["interface.encyclopedia.places"]:format(#names)
    end
    return names[1]
end

-- Lines ------------------------------------------------------------------------------

-- The grey line under an entry's name in lists: what it is, or where. Never
-- the kind, which its icon says.
function Describe:GetSubtitle(record)
    local kind = record.kind
    if kind == "item" then
        return record.itemSubType
    elseif kind == "spell" then
        -- Its rank tells a spell's ranks apart (a trainer's list); a recipe
        -- says its profession. A search result, every rank in one, is given
        -- its skill line instead (search.lua).
        return record.spellRank or record.skillName
    elseif kind == "object" then
        return self:GetServiceName(record) or self:GetPlace(record)
    end
    return self:GetPlace(record)
end

-- Crafting spots, mailboxes, meeting stones: what the object is ("Anvil", the game's name).
function Describe:GetServiceName(record)
    if record.focusName then
        return record.focusName
    end
    local service = record.objectType and SERVICES[record.objectType]
    return service and L["interface.encyclopedia.services." .. service.key]
end

-- The professions whose recipes need a crafting spot: { { name, icon } }.
function Describe:GetFocusProfessions(record)
    local professions = {}
    for _, spellID in ipairs(record.focusProfessions or {}) do
        local name = C_Spell.GetSpellName(spellID)
        if name then
            professions[#professions + 1] = { name = name, icon = C_Spell.GetSpellTexture(spellID) }
        end
    end
    return professions
end

-- What an NPC does, by its NPC flags (Classic's bits), in this order.
local ROLES = {
    { flag = 4, key = "vendor" },
    { flag = 16384, key = "repair" },
    { flag = 16, key = "trainer" },
    { flag = 8, key = "flightMaster" },
    { flag = 128, key = "innkeeper" },
    { flag = 256, key = "banker" },
    { flag = 4096, key = "auctioneer" },
    { flag = 8192, key = "stableMaster" },
}

function Describe:GetRoles(record)
    local roles = {}
    for _, role in ipairs(record.npcFlags and ROLES or {}) do
        if bit.band(record.npcFlags, role.flag) ~= 0 then
            roles[#roles + 1] = L["interface.encyclopedia.roles." .. role.key]
        end
    end
    return #roles > 0 and table.concat(roles, ", ") or nil
end

-- "Humanoid", "Beast (Wolf)".
function Describe:GetCreatureType(record)
    local typeName = record.creatureType and rawget(L, "interface.encyclopedia.creatureType." .. record.creatureType)
    local family = record.family and record.family > 0 and C_CreatureInfo.GetCreatureFamilyInfo(record.family)
    if typeName and family and family.name then
        return L["interface.encyclopedia.creatureFamily"]:format(typeName, family.name)
    end
    return typeName or (family and family.name)
end

-- Friendly or hostile to the player's faction, and its color.
function Describe:GetReaction(record)
    local faction = UnitFactionGroup("player")
    local friendlyTo = record.friendlyTo
    local friendly = friendlyTo ~= nil and faction ~= nil and friendlyTo:find(faction:sub(1, 1), 1, true) ~= nil
    if friendly then
        return L["interface.encyclopedia.reaction.friendly"], GREEN_FONT_COLOR
    end
    return L["interface.encyclopedia.reaction.hostile"], RED_FONT_COLOR
end

-- "1,200 - 1,300", with the client's thousands separator.
function Describe:GetHealth(record)
    local minHealth, maxHealth = record.minHealth, record.maxHealth
    if not minHealth or minHealth <= 0 then
        return nil
    end
    if maxHealth and maxHealth > minHealth then
        return ("%s - %s"):format(BreakUpLargeNumbers(minHealth), BreakUpLargeNumbers(maxHealth))
    end
    return BreakUpLargeNumbers(minHealth)
end

-- "Herbalism (70)".
function Describe:GetSkill(record)
    local skill = record.skill
    if not skill then
        return nil
    end
    local name = L["interface.encyclopedia.skills." .. skill.skill]
    if skill.rank and skill.rank > 0 then
        return L["interface.encyclopedia.skillRank"]:format(name, skill.rank)
    end
    return name
end

-- The classes learning a spell ("Mage", "Warrior, Paladin"), in the client's
-- language; nil for every class.
function Describe:GetClasses(record)
    local mask = record.classMask
    if not mask or mask == 0 then
        return nil
    end
    local classes = {}
    -- Bit classID - 1, up to Druid's (11).
    for classID = 1, 11 do
        local info = bit.band(mask, 2 ^ (classID - 1)) ~= 0 and C_CreatureInfo.GetClassInfo(classID)
        if info then
            classes[#classes + 1] = info.className
        end
    end
    return #classes > 0 and table.concat(classes, ", ") or nil
end

-- A spell's skill line ("Frost", "Swords"), and for a recipe the skill it
-- needs: "Alchemy (125)".
function Describe:GetSkillLine(record)
    local name = record.skillName
    if name and record.skillRank and record.skillRank > 0 then
        return L["interface.encyclopedia.skillRank"]:format(name, record.skillRank)
    end
    return name
end

-- Money as the game writes it ("1g 20s"); nil for none.
function Describe:GetMoney(copper)
    return copper and copper > 0 and GetMoneyString(copper, true) or nil
end

function Describe:GetSide(record)
    if record.side == "A" or record.side == "H" then
        return L["interface.encyclopedia.side." .. record.side]
    end
end

-- What kind of quest: the category it is filed under ("Priest"), then
-- dungeon, raid, PvP, elite or repeatable.
function Describe:GetTags(record)
    local tags = { record.category }
    for _, tag in ipairs({ "dungeon", "raid", "pvp", "elite", "repeatable" }) do
        if record.tags and record.tags[tag] then
            tags[#tags + 1] = L["interface.encyclopedia.tags." .. tag]
        end
    end
    return #tags > 0 and table.concat(tags, ", ") or nil
end

-- The least reputation points of each standing (QuestieDB's points, the
-- game's raw standing), Hated (FACTION_STANDING_LABEL1) to Exalted (8).
local STANDING_POINTS = { -42000, -6000, -3000, 0, 3000, 9000, 21000, 42000 }

-- The game's name of the standing `points` of reputation reach ("Friendly").
function Describe:GetStanding(points)
    local standing = 1
    for index, least in ipairs(STANDING_POINTS) do
        if points >= least then
            standing = index
        end
    end
    return _G["FACTION_STANDING_LABEL" .. standing]
end

-- A profession's name ("Blacksmithing"), in the client's language.
function Describe:GetProfessionName(skillLine)
    return Encyclopedia.Database:GetSkillName(skillLine)
end

-- What a quest asks of the character beyond its level: the profession skill
-- ("Blacksmithing (225)") and the reputation, at least ("Darnassus -
-- Friendly", as items say it) or at most; a line each, nil for none.
function Describe:GetRequirements(record)
    local lines = {}
    local skill = record.skill
    local profession = skill and self:GetProfessionName(skill.line)
    if profession then
        lines[#lines + 1] = skill.rank > 1 and L["interface.encyclopedia.skillRank"]:format(profession, skill.rank)
            or profession
    end
    local function AddReputation(requirement, key, offset)
        local faction = requirement and C_Reputation.GetFactionDataByID(requirement.faction)
        if faction and faction.name then
            lines[#lines + 1] = L[key]:format(faction.name, self:GetStanding(requirement.points + offset))
        end
    end
    AddReputation(record.minRep, "interface.encyclopedia.requirement.reputation", 0)
    -- Less than the maximum: the standing just under it.
    AddReputation(record.maxRep, "interface.encyclopedia.requirement.maxReputation", -1)
    return #lines > 0 and table.concat(lines, "\n") or nil
end

-- A percent with at most one decimal: "12", "0.5".
local function Percent(chance)
    return (("%.1f"):format(chance):gsub("%.?0+$", ""))
end

-- Drop chances: "20 %", "<1 %", "—" when unknown; a quest item's "Quest".
function Describe:GetChance(link, item)
    if item and item.questItem then
        return L["interface.encyclopedia.chanceQuest"]
    end
    local chance = link.chance
    if not chance then
        return L["interface.encyclopedia.chanceUnknown"]
    elseif chance < 1 then
        return L["interface.encyclopedia.chanceBelow"]
    end
    return L["interface.encyclopedia.chance"]:format(Percent(chance))
end

-- "12%", or "7-18%" from `low` to `high` (percents).
function Describe:GetChanceRange(low, high)
    if high < 1 then
        return L["interface.encyclopedia.chanceBelow"]
    elseif Percent(low) == Percent(high) then
        return self:GetChance({ chance = high })
    end
    local lowText = low < 1 and "<1" or Percent(low)
    return L["interface.encyclopedia.chance"]:format(lowText .. "-" .. Percent(high))
end

-- Factions -------------------------------------------------------------------------

-- The side ("A", "H") of the other faction than the player's; nil for neither.
function Describe:GetOtherSide()
    local faction = UnitFactionGroup("player")
    if faction == "Alliance" then
        return "H"
    elseif faction == "Horde" then
        return "A"
    end
end

-- A quest of the other faction only: its side ("A", "H"), its crest drawn in
-- place of its level in lists; nil for one the player can take.
function Describe:GetOtherFaction(record)
    local other = self:GetOtherSide()
    if other and record and record.kind == "quest" and record.side == other then
        return other
    end
end

-- The crest of a side ("A", "H") as text markup, `size` pixels.
function Describe:GetFactionMarkup(side, size)
    return ("|A:%s:%d:%d|a"):format(FACTION_CRESTS[side], size, size)
end

-- The player's progress ---------------------------------------------------------------

-- A quest's state for the player, and its color: "Completed" (green), "In
-- quest log", or why it can't be taken (red: "Requires level 14", "Horde
-- only", available.lua); nil when it can be.
function Describe:GetQuestStatus(record)
    local status, reason = Encyclopedia.Available:GetQuestStatus(record)
    if status == "completed" then
        return L["interface.encyclopedia.status.completed"], GREEN_FONT_COLOR
    elseif status == "inLog" then
        return L["interface.encyclopedia.status.inLog"]
    end
    return reason, reason and RED_FONT_COLOR or nil
end

-- "Learned" (green) for a spell the player knows, else nil.
function Describe:GetSpellStatus(record)
    if Encyclopedia.Progress:IsSpellKnown(record.id) then
        return L["interface.encyclopedia.status.known"], GREEN_FONT_COLOR
    end
end

-- How many of an item the player has: "12", "12 (3 in bank)"; nil for none.
function Describe:GetOwned(record)
    local total, inBank = Encyclopedia.Progress:GetItemCount(record.id)
    if total <= 0 then
        return nil
    elseif inBank > 0 then
        return L["interface.encyclopedia.ownedInBank"]:format(total, inBank)
    end
    return tostring(total)
end
