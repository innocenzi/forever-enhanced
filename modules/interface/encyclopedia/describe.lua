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

local EntryRows = ns.EntryRows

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
local OTHER_OBJECT_ICON = "Interface\\Icons\\INV_Misc_Gear_01"
-- The player's progress (available.lua, progress.lua), drawn as the game
-- does: a quest in the log is the gossip window's question mark, grey while
-- not yet complete (gold once it is), a completed quest a check mark, as
-- tall as the quest's mark; a known spell has a check in its icon's corner.
local QUEST_IN_LOG_MARK = "Interface\\GossipFrame\\ActiveQuestIcon"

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

-- Draws the entry's icon on `texture`: an NPC's round portrait (from its
-- display ID, as the client renders a face), an object's by what it is, an
-- item's own, else its kind's.
-- Returns true, the texture left empty, for a quest's mark (DrawFramedIcon
-- draws it).
function Describe:SetIcon(texture, kind, record)
    local portrait = record and record.displayID
    EntryRows:SetRound(texture, portrait ~= nil)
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

-- Framed icons (EntryRows:CreateFramedIcon) -----------------------------------------

-- A quest's mark by the player's progress: "!" to pick it up, at the atlas's
-- own proportions (as the game draws it beside a quest's name), grey while
-- it can't be taken, not yet or never (available.lua); a "?" while in the
-- quest log, grey until its objectives are complete (gold then, as the
-- gossip window marks a quest to turn in), a check once completed.
-- `status`: the quest's (Available's), when the caller already knows it
-- (a list's pass), else read now.
local function DrawQuestMark(frame, record, status)
    status = status or record and Encyclopedia.Available:GetQuestStatus(record)
    if status == "inLog" then
        EntryRows:SetMark(frame, nil, QUEST_IN_LOG_MARK, not C_QuestLog.IsComplete(record.id))
    elseif status == "completed" then
        EntryRows:SetMark(frame, nil, EntryRows.CHECK_MARK, false)
    else
        EntryRows:SetMark(frame, QUEST_MARK, nil, status == "notYet" or status == "never")
    end
end

-- Draws the entry's icon on a frame of EntryRows:CreateFramedIcon, framed.
-- `round`: every icon in the ring (map pins, as the game's own), but a
-- quest's mark, which stands alone (an object giving quests). `status`: a
-- quest's (Available's), when already known, else read for its mark.
function Describe:DrawFramedIcon(frame, kind, record, round, status)
    local mark = self:SetIcon(frame.Icon, kind, record)
    if mark then
        local quest = kind == "quest" and record or nil
        DrawQuestMark(frame, quest, quest and status)
        round = false
    else
        EntryRows:SetMark(frame, nil, nil)
    end
    -- A check in its corner: a spell known, a dungeon completed, a beast the hunter has a
    -- pet of (pets/owned.lua), wherever it is drawn.
    local known = false
    if kind == "spell" and record then
        known = Encyclopedia.Progress:IsSpellKnown(record.id)
    elseif kind == "dungeon" and record then
        known = Encyclopedia.DungeonCompletion:IsCompleted(record.id)
    elseif kind == "npc" and record then
        known = Encyclopedia.OwnedPets:IsOwned(record.id)
    end
    EntryRows:ShowKnown(frame, known)
    -- Else a star there: a beast on the hunter's wishlist (pets/wishlist.lua).
    local wished = kind == "npc" and record ~= nil and Encyclopedia.Wishlist:IsWished(record.id)
    EntryRows:ShowFavorite(frame, wished and not known)
    local portrait = round or (record and record.displayID ~= nil)
    if round then
        EntryRows:SetRound(frame.Icon, true)
    end
    if record and record.quality then
        EntryRows:SetIconFrame(frame, portrait, mark, self:GetColor(record))
    else
        EntryRows:SetIconFrame(frame, portrait, mark)
    end
end

-- Rows (EntryRows:CreateEntryRow) ---------------------------------------------------

-- A faction's crest, as Forever's unit frames draw a player's: a quest of the
-- other faction only bears it in place of its value (its level), centered on
-- the row.
local FACTION_CRESTS = {
    A = "UI-HUD-UnitFrame-SmallCircle-Alliance",
    H = "UI-HUD-UnitFrame-SmallCircle-Horde",
}
local CREST_SIZE = 22

-- Draws an entry on a row of EntryRows:CreateEntryRow with an icon: its
-- framed icon, its name in its color, its grey line (`subtitle`, else
-- GetSubtitle's), and on the right `value` (in `valueColor`, see
-- EntryRows:RGB) with `note` under it; a quest of the other faction only,
-- its crest instead (its level matters little to a player who can't take
-- it). `status`: a quest's, when already known (DrawFramedIcon).
function Describe:DrawEntryRow(row, kind, record, value, valueColor, note, subtitle, status)
    self:DrawFramedIcon(row, kind, record, nil, status)
    row.Name:SetText(self:GetName(record))
    row.Name:SetTextColor(self:GetColor(record))
    row.Subtitle:SetText(subtitle or (record and self:GetSubtitle(record)) or "")
    local other = self:GetOtherFaction(record)
    if other then
        value, note = nil, nil
    end
    EntryRows:SetCrest(row, other and FACTION_CRESTS[other], CREST_SIZE)
    row.Value:SetText(value or "")
    row.Value:SetTextColor(EntryRows:RGB(valueColor))
    row.Note:SetText(note or "")
    EntryRows:LayOutEntryRow(row)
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

-- The level our data gives an NPC the game shows a skull for (a raid boss): "??".
Describe.SKULL_LEVEL = 9999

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
    -- A skull's level, as the game writes it.
    local function Text(level)
        return level >= Describe.SKULL_LEVEL and "??" or tostring(level)
    end
    local text = maxLevel > minLevel and ("%s-%s"):format(Text(minLevel), Text(maxLevel)) or Text(minLevel)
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
    elseif kind == "dungeon" then
        -- (its icon doesn't tell a raid from a dungeon)
        return Encyclopedia.Kinds:GetName(record.raid and "raid" or "dungeon")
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

-- What a tameable beast eats once a pet, its family's diet ("Meat, Fish"); nil for
-- another NPC, or a beast of a family unknown.
function Describe:GetDiet(record)
    local family = record.tameable and Encyclopedia.PetData:GetFamily(record.petFamily or record.family)
    local foods = {}
    for index, food in ipairs(family and family.foods or {}) do
        foods[index] = L["interface.encyclopedia.pets.food." .. food]
    end
    return #foods > 0 and table.concat(foods, ", ") or nil
end

-- A pet's seconds between attacks ("1.50"), nil when unknown.
function Describe:FormatPetSpeed(speed)
    return speed and ("%.2f"):format(speed) or nil
end

-- How fast a tameable beast attacks once a pet, with the passive giving it that speed
-- ("1.50 (Faster Attack III)"); nil for another NPC, or a beast whose speed is unknown.
function Describe:GetPetSpeed(record)
    local speed = record.tameable and self:FormatPetSpeed(record.petSpeed)
    local passive = speed and record.petSpeedPassive and C_Spell.GetSpellName(record.petSpeedPassive)
    return passive and speed .. " " .. PARENS_TEMPLATE:format(passive) or speed or nil
end

-- The pet families learning a pet's ability, by name ("Bear, Cat, Raptor"); nil for
-- another spell.
function Describe:GetPetFamilies(record)
    local names = {}
    for _, familyID in ipairs(record.petFamilies or {}) do
        local family = C_CreatureInfo.GetCreatureFamilyInfo(familyID)
        if family and family.name then
            names[#names + 1] = family.name
        end
    end
    table.sort(names)
    return #names > 0 and table.concat(names, ", ") or nil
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

-- An item's slot and what it is ("Feet, Cloth"; "Finger" for armor of no
-- kind; "Book" for what isn't worn); nil when unknown.
function Describe:GetSlotAndType(item)
    local slot, subType = item.itemSlot, item.itemSubType
    if slot and slot ~= "" and subType and subType ~= "" and not item.plainArmor then
        return L["interface.encyclopedia.slotAndType"]:format(slot, subType)
    end
    return slot and slot ~= "" and slot or subType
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
