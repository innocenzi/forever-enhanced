-- Kinds of entries (item, NPC, quest, object, spell, dungeon) and the sections of their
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
    -- A dungeon or a raid (dungeons/source.lua): its ID is its instance map's.
    { id = "dungeon", code = 6, icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" },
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

-- section: { id, kind, order, value, drawnInBody }: the links
-- record.links[id] of an entry of `kind`, titled
-- <module>.<feature>.sections.<kind>.<id>; value: what a link carries, shown
-- on the right instead of the linked entry's level: "chance" (its links are
-- drops, the most likely first), "count" (a recipe's reagents, how many it
-- makes, how many of an item a quest needs) or "cost" (what a trainer asks);
-- drawnInBody: the details pane draws them in the entry's body (a quest's
-- rewards, as item buttons, and the spells they teach; a spell's ranks; a
-- dungeon's quests and bosses), not with the other sections.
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
    -- How to get it, then what it is for: the quests needing it first, a
    -- trade good's recipes being many. reagents: what its recipe needs, for
    -- an item made by one recipe only.
    item = {
        "droppedBy",
        "containedIn",
        "soldBy",
        "createdBy",
        "reagents",
        "rewardFrom",
        "requiredFor",
        "reagentFor",
        "starts",
        "teaches",
    },
    -- A tameable beast first what a hunter looks it up for (pets/source.lua): the pet
    -- abilities it teaches once tamed, then those its family learns.
    npc = { "tamedAbilities", "familyAbilities", "drops", "sells", "teaches", "starts", "ends" },
    -- The body draws its rewards, the spells they teach, then its chain
    -- (chain.lua, from its previous, previousAny, next and unlocks links).
    quest = { "rewardSpells", "startedBy", "endedBy", "requires", "rewards" },
    object = { "contains", "starts", "ends" },
    -- taughtBy: trainers (NPCs) and the items teaching it, in one list. tamedFrom: the
    -- beasts a hunter tames to learn a pet's ability (pets/source.lua).
    spell = { "ranks", "creates", "reagents", "taughtBy", "tamedFrom", "rewardFrom" },
    -- Its bosses in the order they're met, then its quests by level.
    dungeon = { "bosses", "quests" },
}
-- What the links of a section carry (a section's value).
local VALUES = {
    droppedBy = "chance",
    containedIn = "chance",
    drops = "chance",
    contains = "chance",
    creates = "count",
    reagents = "count",
    reagentFor = "count",
    requires = "count",
    taughtBy = "cost",
}
-- Sections drawn in the entry's body (details.lua).
local IN_BODY = {
    quest = { rewards = true, rewardSpells = true },
    spell = { ranks = true },
    -- (its quests, then its bosses each with its loot)
    dungeon = { bosses = true, quests = true },
}

for kind, ids in pairs(SECTIONS) do
    for index, id in ipairs(ids) do
        Kinds:AddSection({
            id = id,
            kind = kind,
            order = index * 10,
            value = VALUES[id],
            drawnInBody = IN_BODY[kind] and IN_BODY[kind][id] or nil,
        })
    end
end
