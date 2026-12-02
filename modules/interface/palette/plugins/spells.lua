-- The Spells plugin: the spells the player can cast from the spellbook,
-- found by name and cast from Enter (the palette's secure button, from the
-- key press). The spellbook's shown tabs, the spells of its flyouts the
-- player knows (a mage's teleports and portals), and the professions' spells
-- but those opening a crafting window (Commands has them). Passive spells are
-- left out. Each with its tab's (or flyout's) name and its rank as its grey
-- line, the cooldown left on the right, and grey while it can't be cast (a
-- portal without its rune). After its prefix alone, every spell, the
-- recently cast first, then in the spellbook's order.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Spells = {}
Palette.Spells = Spells

local PLAYER = Enum.SpellBookSpellBank.Player

-- Adds the spell to `spells` once: { spellID, name, icon, group, rank }.
local function Add(spells, seen, spellID, name, icon, group, rank)
    if not spellID or not name or seen[spellID] then
        return
    end
    seen[spellID] = true
    table.insert(spells, { spellID = spellID, name = name, icon = icon, group = group, rank = rank })
end

-- The flyout's spells the player knows, under its name.
local function AddFlyout(spells, seen, flyoutID)
    local name, _, numSlots, known = GetFlyoutInfo(flyoutID)
    if not known then
        return
    end
    for slot = 1, numSlots do
        local spellID, _, slotKnown, spellName = GetFlyoutSlotInfo(flyoutID, slot)
        if slotKnown then
            Add(spells, seen, spellID, spellName, C_Spell.GetSpellTexture(spellID), name)
        end
    end
end

-- The spellbook item's castable spells, under `group` (its tab's name).
local function AddItem(spells, seen, slot, group, skipCrafting)
    local item = C_SpellBook.GetSpellBookItemInfo(slot, PLAYER)
    if not item then
        return
    end
    if item.itemType == Enum.SpellBookItemType.Flyout then
        AddFlyout(spells, seen, item.actionID)
    elseif item.itemType == Enum.SpellBookItemType.Spell and not item.isPassive then
        if skipCrafting and C_TradeSkillUI.CanTradeSkillShowCraftingUI(item.spellID) then
            return
        end
        local rank = item.subName ~= "" and item.subName or nil
        Add(spells, seen, item.spellID, item.name, item.iconID, group, rank)
    end
end

-- The spells the player can cast from the spellbook, in its order.
local function GatherSpells()
    local spells, seen = {}, {}
    for index = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local line = C_SpellBook.GetSpellBookSkillLineInfo(index)
        if line and not line.shouldHide and not line.offSpecID then
            for slot = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
                AddItem(spells, seen, slot, line.name)
            end
        end
    end
    -- One index per profession slot, nil for an empty one.
    local professions = { GetProfessions() }
    for position = 1, select("#", GetProfessions()) do
        local index = professions[position]
        if index then
            local name, _, _, _, numSpells, spellOffset = GetProfessionInfo(index)
            for slot = spellOffset + 1, spellOffset + numSpells do
                AddItem(spells, seen, slot, name, true)
            end
        end
    end
    return spells
end

-- The time left on the spell's own cooldown (the global cooldown aside), as
-- buffs show theirs ("5 m"), or nil.
local function GetCooldownText(spellID)
    local cooldown = C_Spell.GetSpellCooldown(spellID)
    if not cooldown or not cooldown.isActive or cooldown.isOnGCD then
        return nil
    end
    local left = cooldown.startTime + cooldown.duration - GetTime()
    if left <= 0 then
        return nil
    end
    return string.format(SecondsToTimeAbbrev(math.ceil(left)))
end

local function Result(spell, score)
    local spellID = spell.spellID
    local subtitle = spell.group
    if spell.rank then
        subtitle = subtitle and subtitle .. " " .. PARENS_TEMPLATE:format(spell.rank) or spell.rank
    end
    return {
        id = spellID,
        title = spell.name,
        subtitle = subtitle,
        icon = spell.icon,
        value = GetCooldownText(spellID),
        valueColor = ns.EntryRows.SUBTITLE_COLOR,
        disabled = not C_Spell.IsSpellUsable(spellID),
        score = score,
        subject = { kind = "spell", id = spellID, link = C_Spell.GetSpellLink(spellID) },
        actions = { { id = "cast", title = ns.L["interface.palette.actions.cast"], spell = spellID } },
        OnEnter = function(row)
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(spellID)
            GameTooltip:Show()
        end,
    }
end

-- The spells matching folded `query` (every one for ""), the recently cast
-- first (lastRun: how recently each was, by spell ID as a string), then in
-- the spellbook's order; the palette ranks them by score.
function Spells:Search(query, lastRun)
    local found, order = {}, {}
    local prepared = query ~= "" and ns:PrepareSearch(query)
    for index, spell in ipairs(GatherSpells()) do
        local score = prepared and ns:ScoreSearch(prepared, ns:FoldSearchText(spell.name), true) or 0
        if not prepared or score > 0 then
            local result = Result(spell, score)
            order[result] = index
            table.insert(found, result)
        end
    end
    table.sort(found, function(a, b)
        local aRun, bRun = lastRun[tostring(a.id)] or 0, lastRun[tostring(b.id)] or 0
        if aRun ~= bRun then
            return aRun > bRun
        end
        return order[a] < order[b]
    end)
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "spells",
    order = 15,
    -- As in /cast.
    prefix = "/",
    remember = true,
    Search = function(query, context)
        return Spells:Search(query, context.lastRun)
    end,
})
