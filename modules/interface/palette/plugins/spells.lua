-- The Spells plugin ("/" by default): the spells the player can cast from the spellbook,
-- found by name and cast from Enter (the palette's secure button, from the
-- key press). The spellbook's shown tabs, the spells of its flyouts the
-- player knows (a mage's teleports and portals), and the professions' spells
-- but those opening a crafting window (Commands has them). Passive spells are
-- left out. Each with its tab's (or flyout's) name and its rank as its grey
-- line, the cooldown left on the right (counting down), and grey while it
-- can't be cast (a portal without its rune). After its prefix alone, every
-- spell, the recently cast first, then in the spellbook's order.
--
-- Add to action bar, among a spell's actions: the spell goes in the first
-- empty slot of Blizzard's action bars that are shown (the main bar, then
-- Action Bars 2 to 8), its button glowing a few seconds; with none (full
-- bars, or another addon's), on the cursor, to drop where the player wants,
-- as from the spellbook.
--
-- Blizzard's action bars (from Blizzard's code on the `forever` branch,
-- unmeasured):
--   * the bars are MainActionBar, MultiBarBottomLeft, MultiBarBottomRight,
--     MultiBarRight, MultiBarLeft and MultiBar5 to MultiBar7 (Action Bar 1 to
--     8 in Options), each with its actionButtons: a button's `bar`, `index`,
--     and `action`, the slot it shows now (the main bar's follows its page
--     and stance);
--   * a bar hides its empty buttons unless something is dragged, so what the
--     player has is told by the bar: shown, and its first numButtonsShowable
--     buttons (Edit Mode's count);
--   * C_Spell.PickupSpell then PlaceAction(slot) fills a slot from our code,
--     out of combat (combat.ranks does too);
--   * never call MarkNewActionHighlight (the game's glow of a new spell on a
--     bar): its table written from our code taints the buttons that clear it
--     (ClearNewActionHighlight reads every mark, from a button's OnEnter and
--     its use). Glow with ns:CreatePulsingGlow instead.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Spells = {}
Palette.Spells = Spells

local PLAYER = Enum.SpellBookSpellBank.Player

-- Blizzard's action bars, in Options' order (Action Bar 1 to 8).
local BARS = {
    "MainActionBar",
    "MultiBarBottomLeft",
    "MultiBarBottomRight",
    "MultiBarRight",
    "MultiBarLeft",
    "MultiBar5",
    "MultiBar6",
    "MultiBar7",
}
-- Blizzard's glow of a new spell on a bar.
local GLOW_ATLAS = "UI-HUD-ActionBar-IconFrame-Mouseover"
local GLOW_SECONDS = 4

-- The action button glowing, until glowTimer ends.
local glowing, glowTimer
-- Per Blizzard action button: our glow (ns:CreatePulsingGlow).
local glows = setmetatable({}, { __mode = "k" })

local function StopGlow()
    if glowTimer then
        glowTimer:Cancel()
    end
    if glowing then
        glows[glowing]:SetShown(false)
    end
    glowing, glowTimer = nil, nil
end

-- The button glows a few seconds.
local function Glow(button)
    StopGlow()
    glows[button] = glows[button] or ns:CreatePulsingGlow(button, GLOW_ATLAS)
    glows[button]:SetShown(true)
    glowing = button
    glowTimer = C_Timer.NewTimer(GLOW_SECONDS, StopGlow)
end

-- The first empty button of the action bars shown, or nil. Blizzard hides
-- its empty buttons, so the bar tells which the player has: shown, and its
-- buttons up to the count Edit Mode gives it (ActionBarMixin:UpdateShownButtons).
local function FindEmptyButton()
    for _, name in ipairs(BARS) do
        local bar = _G[name]
        if bar:IsVisible() then
            for _, button in ipairs(bar.actionButtons) do
                local shown = button.index <= bar.numButtonsShowable and not button:GetAttribute("statehidden")
                if shown and button.action and not GetActionInfo(button.action) then
                    return button
                end
            end
        end
    end
end

-- Puts the spell on an action bar, or on the cursor (see the header). Action
-- slots can't change in combat, which closes the palette.
function Spells:AddToBar(spellID)
    if InCombatLockdown() then
        return
    end
    local button = FindEmptyButton()
    C_Spell.PickupSpell(spellID)
    if button then
        PlaceAction(button.action)
        Glow(button)
    end
end

-- The glow goes with the palette.
function Spells:Disable()
    StopGlow()
end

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

-- When the spell's own cooldown (the global cooldown aside) ends, or nil.
local function GetCooldownEnd(spellID)
    local cooldown = C_Spell.GetSpellCooldown(spellID)
    if not cooldown or not cooldown.isActive or cooldown.isOnGCD then
        return nil
    end
    return cooldown.startTime + cooldown.duration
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
        valueEnds = GetCooldownEnd(spellID),
        valueColor = ns.EntryRows.SUBTITLE_COLOR,
        disabled = not C_Spell.IsSpellUsable(spellID),
        score = score,
        subject = { kind = "spell", id = spellID, link = C_Spell.GetSpellLink(spellID) },
        actions = {
            { id = "cast", title = ns.L["interface.palette.actions.cast"], spell = spellID },
            {
                id = "bar",
                title = ns.L["interface.palette.actions.addToBar"],
                run = function()
                    Spells:AddToBar(spellID)
                end,
            },
        },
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
