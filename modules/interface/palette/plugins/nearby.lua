-- The Nearby plugin (Trainers and services in Options, "&" by default): the
-- nearest NPC of each kind players look for (a class's trainer, a
-- profession's, a weapon skill's weapon master, a flight master, an
-- innkeeper, a banker, an auctioneer, a stable master) and the nearest
-- mailbox, each with who and where it is as its grey line ("Jorik Kerridan
-- (Elwynn Forest)") and how far on the right. After its prefix alone: the
-- player's class trainer, their professions' trainers, the services, the
-- weapon masters, then the other professions and classes; in every search,
-- those matching.
--
-- A weapon master is listed once per weapon skill it teaches ("Weapon master
-- (Daggers)", the skill named by the client: its spell's name), for the
-- skills the player's class can learn and the player hasn't (IsPlayerSpell
-- of the skill's spell, unmeasured): the nearest one may not teach the one
-- wanted.
--
-- Where they are comes from services.lua (generated: the encyclopedia's data
-- loads on demand and weighs megabytes), kept to those friendly to the
-- player's faction. Distances are measured on the world (core/world.lua), so
-- across zones, but only on the player's continent and outside instances,
-- where the game gives no position: a kind with none in reach isn't listed.
-- For a profession the player has, a trainer who can't raise their skill cap
-- is passed over (its rank, the highest skill it teaches up to, isn't above
-- the cap), unless none can or its rank is unknown (Forever's own trainers).
--
-- A kind is found by its title, in the player's language or in English, and
-- by its keywords ("fp", "ah": <its key>.keywords, in both languages too).
--
-- Enter places the map pin on it and tracks it (map.pin's Pin:Place: the
-- game's arrow leads there); Show Map does too, then opens the world map on
-- its zone (C_Map.OpenWorldMap from the key press, AGENTS.md's World map).
-- Other features add what they do with an NPC or an object (Open in
-- encyclopedia).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Nearby = {}
Palette.Nearby = Nearby

local STRINGS = "interface.palette.nearby."
local ICONS = "Interface\\Icons\\"

-- The services, in the order listed, and their icons.
local SERVICES = {
    { id = "flightMaster", icon = "Ability_Mount_Gryphon_01", hordeIcon = "Ability_Mount_Wyvern_01" },
    { id = "innkeeper", icon = "INV_Misc_Rune_01" },
    { id = "banker", icon = "INV_Misc_Bag_10" },
    { id = "auctioneer", icon = "INV_Misc_Coin_02" },
    { id = "mailbox", icon = "INV_Letter_15", kind = "object" },
    { id = "stableMaster", icon = "Ability_Hunter_BeastCall" },
}
-- The professions' icons, by skill line.
local PROFESSION_ICONS = {
    [129] = "Spell_Holy_SealOfSacrifice",
    [164] = "Trade_BlackSmithing",
    [165] = "Trade_LeatherWorking",
    [171] = "Trade_Alchemy",
    [182] = "Trade_Herbalism",
    [185] = "INV_Misc_Food_15",
    [186] = "Trade_Mining",
    [197] = "Trade_Tailoring",
    [202] = "Trade_Engineering",
    [333] = "Trade_Engraving",
    [356] = "Trade_Fishing",
    [393] = "INV_Misc_Pelt_Wolf_01",
}
local DEFAULT_ICON = "INV_Misc_QuestionMark"
-- A weapon skill's, when the client has none for its spell.
local WEAPON_ICON = "INV_Sword_04"

-- Where a kind is listed without text: the player's own first.
local OWN_CLASS, OWN_PROFESSION, SERVICE, WEAPON, PROFESSION, CLASS = 1, 2, 3, 4, 5, 6

-- The kinds, built once: { id, title, folded, aliases (its English title,
-- folded, when it isn't the title), keywords (squeezed), icon, kind (its
-- entries': "npc" or "object"), group, order (within its group), class |
-- skillLine | spell and classes (a weapon skill's: the spell teaching it, and
-- the classes that can learn it, a mask), entries (services.lua's) }.
local categories
-- Each kind's entries the player can use, on the world, read once: { best
-- (the highest rank known among them), n entries of { entry, continentID, x,
-- y (the world's), mapID, mapX, mapY (the map's, 0 to 100) } }.
local places = {}

local function AddKeywords(keywords, text)
    for word in (text or ""):gmatch("%S+") do
        table.insert(keywords, ns:SqueezeSearchText(ns:FoldSearchText(word)))
    end
end

-- `key`: its strings (STRINGS and its id by default), formatted with `name`
-- when given, and with `englishName` in English (a weapon skill's names).
local function Category(id, entries, icon, group, order, key, name, englishName)
    key = key or STRINGS .. id
    local title = ns.L[key]
    local english = ns:GetLocaleString("enUS", key)
    if name then
        title = title:format(name)
        english = english and english:format(englishName)
    end
    local folded = ns:FoldSearchText(title)
    local foldedEnglish = english and ns:FoldSearchText(english)
    local keywords = {}
    AddKeywords(keywords, ns:GetLocaleString("enUS", key .. ".keywords"))
    AddKeywords(keywords, rawget(ns.L, key .. ".keywords"))
    return {
        id = id,
        title = title,
        folded = folded,
        aliases = foldedEnglish ~= folded and foldedEnglish or nil,
        keywords = keywords,
        icon = icon or ICONS .. DEFAULT_ICON,
        kind = "npc",
        group = group,
        order = order,
        entries = entries,
    }
end

local function GetCategories()
    if categories then
        return categories
    end
    categories = {}
    local data = Palette.Services
    local horde = UnitFactionGroup("player") == "Horde"
    for index, service in ipairs(SERVICES) do
        if data.service[service.id] then
            local icon = ICONS .. (horde and service.hordeIcon or service.icon)
            local category = Category(service.id, data.service[service.id], icon, SERVICE, index)
            category.kind = service.kind or "npc"
            table.insert(categories, category)
        end
    end
    for skillLine, entries in pairs(data.profession) do
        local icon = PROFESSION_ICONS[skillLine] and ICONS .. PROFESSION_ICONS[skillLine]
        local category = Category("profession." .. skillLine, entries, icon, PROFESSION)
        category.skillLine = skillLine
        table.insert(categories, category)
    end
    for class, entries in pairs(data.class) do
        local category = Category("class." .. class, entries, ICONS .. "ClassIcon_" .. class, CLASS)
        category.class = class
        table.insert(categories, category)
    end
    for spellID, entries in pairs(data.weapon) do
        local englishName, classes = unpack(data.weaponSkills[spellID])
        local name = C_Spell.GetSpellName(spellID) or englishName
        local icon = C_Spell.GetSpellTexture(spellID) or ICONS .. WEAPON_ICON
        local key = STRINGS .. "weapon"
        local category = Category("weapon." .. spellID, entries, icon, WEAPON, nil, key, name, englishName)
        category.spell, category.classes = spellID, classes
        table.insert(categories, category)
    end
    return categories
end

-- { [skillLine] = the skill cap } of the player's professions, and their
-- place among them.
local function ReadProfessions()
    local caps, slots = {}, {}
    for slot, index in pairs({ GetProfessions() }) do
        local _, _, _, cap, _, _, skillLine = GetProfessionInfo(index)
        if skillLine then
            caps[skillLine] = cap or 0
            slots[skillLine] = slot
        end
    end
    return caps, slots
end

-- Whether the player could learn a weapon skill from its weapon masters:
-- their class can, and they haven't yet.
local function CanLearn(category, classID)
    local learnable = math.floor(category.classes / 2 ^ (classID - 1)) % 2 == 1
    return learnable and not IsPlayerSpell(category.spell)
end

-- The kinds as listed without text: the player's class, their professions,
-- the services, the weapon skills they could learn, the other professions,
-- the other classes, each by name.
local function Listed(slots)
    local _, playerClass, classID = UnitClass("player")
    local listed = {}
    for _, category in ipairs(GetCategories()) do
        local group, order = category.group, category.order
        if category.class == playerClass then
            group = OWN_CLASS
        elseif slots[category.skillLine] then
            group, order = OWN_PROFESSION, slots[category.skillLine]
        end
        if not category.spell or CanLearn(category, classID) then
            table.insert(listed, { category = category, group = group, order = order })
        end
    end
    table.sort(listed, function(a, b)
        if a.group ~= b.group then
            return a.group < b.group
        end
        if a.order ~= b.order then
            return (a.order or 0) < (b.order or 0)
        end
        if a.category.folded ~= b.category.folded then
            return a.category.folded < b.category.folded
        end
        return a.category.id < b.category.id
    end)
    return listed
end

-- The kind's entries friendly to the player's faction, on the world.
local function GetPlaces(category)
    local found = places[category]
    if found then
        return found
    end
    found = {}
    places[category] = found
    local faction = UnitFactionGroup("player")
    local letter = faction == "Alliance" and "A" or faction == "Horde" and "H" or nil
    for _, entry in ipairs(category.entries) do
        local friendly = entry[2] == "AH" or (letter ~= nil and entry[2] == letter)
        if friendly then
            local rank = entry[5]
            if rank and (not found.best or rank > found.best) then
                found.best = rank
            end
            for mapID, points in entry[3]:gmatch("(%d+)@([^/]+)") do
                mapID = tonumber(mapID)
                for x, y in points:gmatch("([%d.]+),([%d.]+)") do
                    x, y = tonumber(x), tonumber(y)
                    local continentID, worldX, worldY = ns:MapPointToWorld(mapID, x, y)
                    if continentID then
                        table.insert(found, {
                            entry = entry,
                            continentID = continentID,
                            x = worldX,
                            y = worldY,
                            mapID = mapID,
                            mapX = x,
                            mapY = y,
                        })
                    end
                end
            end
        end
    end
    return found
end

-- The kind's place nearest `position` on its continent, and how far in
-- yards; nil for none. `cap`: the player's skill cap in its profession, if
-- they have it.
local function FindNearest(category, position, cap)
    local found = GetPlaces(category)
    local nearest, nearestDistance
    for _, place in ipairs(found) do
        local rank = place.entry[5]
        local teaches = not cap or not rank or rank > cap or rank == found.best
        if teaches and place.continentID == position.continentID then
            local dx, dy = place.x - position.x, place.y - position.y
            local distance = dx * dx + dy * dy
            if not nearestDistance or distance < nearestDistance then
                nearest, nearestDistance = place, distance
            end
        end
    end
    if nearest then
        return nearest, math.sqrt(nearestDistance)
    end
end

local function PlacePin(place)
    ns:GetFeature("map", "pin"):Place(place.mapID, place.mapX / 100, place.mapY / 100, true)
end

-- An NPC's name in the client's language (ours, in English or French); nil
-- for a mailbox.
local function NameOf(entry)
    local french = GetLocale() == "frFR" and Palette.Services.frFR[entry[1]]
    return french or entry[4]
end

local function Result(category, place, distance, score)
    local info = C_Map.GetMapInfo(place.mapID)
    local zone = info and info.name or ""
    local name = NameOf(place.entry)
    return {
        id = category.id,
        title = category.title,
        subtitle = name and ("%s (%s)"):format(name, zone) or zone,
        icon = category.icon,
        value = ns.L[STRINGS .. "yards"]:format(BreakUpLargeNumbers(math.floor(distance + 0.5))),
        valueColor = ns.EntryRows.SUBTITLE_COLOR,
        score = score,
        subject = { kind = category.kind, id = place.entry[1] },
        actions = {
            {
                id = "pin",
                title = ns.L["interface.palette.actions.pin"],
                run = function()
                    PlacePin(place)
                end,
            },
            {
                id = "map",
                title = ns.L["interface.palette.actions.map"],
                run = function()
                    PlacePin(place)
                    C_Map.OpenWorldMap(place.mapID)
                end,
            },
        },
    }
end

-- The nearest of each kind matching folded `query` (every kind for ""), in
-- the order listed without text.
function Nearby:Search(query)
    local found = {}
    local position = ns:GetPlayerWorldPosition()
    if not position then
        return found
    end
    local prepared = query ~= "" and ns:PrepareSearch(query)
    local squeezed = prepared and ns:SqueezeSearchText(query)
    local caps, slots = ReadProfessions()
    for _, listed in ipairs(Listed(slots)) do
        local category = listed.category
        local score = 0
        if prepared then
            score = ns:ScoreSearchWithAliases(prepared, category.folded, category.aliases, true)
            if squeezed ~= "" and ns:MatchesKeyword(squeezed, category.keywords) then
                score = ns.SEARCH_MATCH.keyword
            end
        end
        if not prepared or score > 0 then
            local place, distance = FindNearest(category, position, caps[category.skillLine])
            if place then
                table.insert(found, Result(category, place, distance, score))
            end
        end
    end
    return found
end

ns:AddPalettePlugin(Palette, {
    id = "nearby",
    order = 37,
    prefix = "&",
    Search = function(query)
        return Nearby:Search(query)
    end,
})
