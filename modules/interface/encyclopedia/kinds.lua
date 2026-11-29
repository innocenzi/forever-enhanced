-- Kinds of entries (item, NPC, quest, object, spell) and the sections of their
-- pages.
--
-- An entry is a kind and an ID. Its record, merged from every source
-- (sources.lua), holds plain fields (name, icon, quality, levels...) and
-- links: record.links[section] = { { kind, id }, ... }, the entries it
-- relates to (a link may carry a drop's chance, a reagent's count, what a
-- trainer asks: see AddSection). The details pane draws the registered
-- sections of the entry's kind, in their order, so a source adds a relation by
-- filling links under a section registered here (Kinds:AddSection).

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Kinds = {}
Encyclopedia.Kinds = Kinds

-- In the type filter's order. code: the kind's number in the search index
-- (from 1 to CODE_SLOTS - 1); grouped: entries sharing a name are one (the
-- same NPC or object placed in many places under several IDs).
local KINDS = {
    { id = "item", code = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark" },
    -- An NPC without a display ID: a neutral icon, not a face mistaken for one NPC's.
    { id = "npc", code = 2, icon = "Interface\\Icons\\INV_Misc_QuestionMark", grouped = true },
    -- A quest: its mark (Describe:SetIcon).
    { id = "quest", code = 3 },
    { id = "object", code = 4, icon = "Interface\\Icons\\INV_Box_01", grouped = true },
    -- A spell's ranks are one entry (grouped by name within a skill line: the
    -- index's group key); its page shows one rank, and its ranks.
    { id = "spell", code = 5, icon = "Interface\\Icons\\INV_Misc_QuestionMark", grouped = true },
}

-- The search index keys an entry by id * CODE_SLOTS + its kind's code (index.lua).
Kinds.CODE_SLOTS = 8

local byID, byCode = {}, {}
for order, kind in ipairs(KINDS) do
    assert(kind.code > 0 and kind.code < Kinds.CODE_SLOTS, "a kind's code must be below CODE_SLOTS")
    kind.order = order
    byID[kind.id] = kind
    byCode[kind.code] = kind
end

-- { id, code, order, icon } of each kind, in order.
function Kinds:List()
    return KINDS
end

function Kinds:Get(id)
    return byID[id]
end

function Kinds:FromCode(code)
    return byCode[code]
end

-- The kind's name ("NPC"), in the player's language.
function Kinds:GetName(id)
    return L["interface.encyclopedia.kinds." .. id]
end

-- Sections -------------------------------------------------------------------

local sections = {}

-- section: { id, kind, order, chances, counts, costs, drawnInBody }: the
-- links record.links[id] of an entry of `kind`, titled
-- <module>.<feature>.sections.<kind>.<id>; chances: its links are drops, each
-- with its chance; counts: a link may have a count (a recipe's reagents, how
-- many it makes), shown on the right; costs: a link may have a cost (what a
-- trainer asks), shown on the right; drawnInBody: the details pane draws them
-- its own way in the entry's body (a quest's rewards, as item buttons), not
-- as rows.
function Kinds:AddSection(section)
    assert(byID[section.kind], "unknown kind " .. tostring(section.kind))
    sections[section.kind] = sections[section.kind] or {}
    table.insert(sections[section.kind], section)
    table.sort(sections[section.kind], function(a, b)
        return a.order < b.order
    end)
end

-- The sections of `kind`'s pages, in order.
function Kinds:GetSections(kind)
    return sections[kind] or {}
end

function Kinds:GetSectionTitle(kind, id)
    return L["interface.encyclopedia.sections." .. kind .. "." .. id]
end

local SECTIONS = {
    item = { "droppedBy", "containedIn", "soldBy", "createdBy", "rewardFrom", "starts", "teaches" },
    npc = { "drops", "sells", "teaches", "starts", "ends" },
    -- rewardSpells first: right under the rewards the body draws.
    quest = { "rewardSpells", "startedBy", "endedBy", "requires", "rewards", "previous", "previousAny", "next" },
    object = { "contains", "starts", "ends" },
    -- taughtBy: trainers (NPCs) and the items teaching it, in one list.
    spell = { "ranks", "creates", "reagents", "taughtBy", "rewardFrom" },
}
-- Sections of drops, their links carrying a chance, shown on the right.
local CHANCES = { droppedBy = true, containedIn = true, drops = true, contains = true }
-- Sections whose links carry a count, or a cost, by kind.
local COUNTS = { spell = { creates = true, reagents = true } }
local COSTS = { spell = { taughtBy = true } }
-- Sections drawn in the entry's body (details.lua).
local IN_BODY = { quest = { rewards = true }, spell = { ranks = true } }

for kind, ids in pairs(SECTIONS) do
    for index, id in ipairs(ids) do
        Kinds:AddSection({
            id = id,
            kind = kind,
            order = index * 10,
            chances = CHANCES[id],
            counts = COUNTS[kind] and COUNTS[kind][id] or nil,
            costs = COSTS[kind] and COSTS[kind][id] or nil,
            drawnInBody = IN_BODY[kind] and IN_BODY[kind][id] or nil,
        })
    end
end
