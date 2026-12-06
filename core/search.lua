-- Searches over text the client doesn't search itself.
--
-- Item search, for the boxes features add where the client's own search
-- doesn't reach (saved bank items, merchant items): an item matches by its
-- name, item type, subtype or equipment slot.
--
-- Ranked search, for lists searched by name (the command palette, the
-- encyclopedia): text is compared folded (ns:FoldSearchText: lower case,
-- accents dropped, a no-break space a space: "reputation" finds
-- "Réputation"), and a match is, from the best to the worst: the text starts
-- with the typed text; each typed word starts a word of the text, in any
-- order ("map world"); the text holds the typed text; its letters come in
-- order in the text, from the start of one of its words ("chr" finds
-- "Character", "map" doesn't find "compteur d'images par seconde").

local _, ns = ...

-- UTF-8 Latin-1 letters, U+00C0 to U+00FF (0xC3 then 0x80 to 0xBF), folded:
-- the letter at their second byte's offset from 0x80, or LATIN1_SPECIAL's.
local LATIN1 = "aaaaaa?ceeeeiiiidnooooo?ouuuuy??aaaaaa?ceeeeiiiidnooooo?ouuuuy?y"
local LATIN1_SPECIAL = { [6] = "ae", [23] = "x", [30] = "th", [31] = "ss", [38] = "ae", [55] = "/", [62] = "th" }
local FOLDED = {}
for offset = 0, #LATIN1 - 1 do
    FOLDED["\195" .. string.char(0x80 + offset)] = LATIN1_SPECIAL[offset] or LATIN1:sub(offset + 1, offset + 1)
end
FOLDED["\197\146"] = "oe" -- Œ
FOLDED["\197\147"] = "oe" -- œ
local APOSTROPHE = "\226\128\153" -- ’
-- No-break spaces (U+00A0, U+202F), as French text holds: spaces.
local NO_BREAK_SPACES = { "\194\160", "\226\128\175" }

-- How well a text matches, from the best to the worst (ns:ScoreSearch).
-- `other`: a match on something besides the text (an item's type), below all.
-- `keyword`: one of the entry's keywords typed (ns:MatchesKeyword), above all.
ns.SEARCH_MATCH = { keyword = 5, prefix = 4, words = 3, substring = 2, letters = 1, other = 0.25 }
local MATCH = ns.SEARCH_MATCH
-- An alias (an NPC's title, a command's search words) ranks a match just
-- below the same match on the name.
local ALIAS_PENALTY = 0.5

-- Lower case, accents dropped, spaces collapsed.
function ns:FoldSearchText(text)
    text = text:gsub(APOSTROPHE, "'")
    for _, space in ipairs(NO_BREAK_SPACES) do
        text = text:gsub(space, " ")
    end
    text = text:gsub("[\195\197][\128-\191]", FOLDED):lower()
    return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function Words(text)
    local words = {}
    for word in text:gmatch("[^%s%p]+") do
        table.insert(words, word)
    end
    return words
end

-- The bytes ending a word (a space, punctuation), as Words splits text.
local SEPARATORS = {}
for byte = 0, 127 do
    SEPARATORS[byte] = string.char(byte):find("[%s%p]") ~= nil
end

-- How `word` (no space or punctuation in it) is in `text`, from `position`
-- (its first place there) on: the start of the text, of one of its words
-- (after a space or punctuation), or anywhere; one find per place, no copy.
local function PlaceOf(word, text, position)
    if position == 1 then
        return MATCH.prefix
    end
    while position do
        if SEPARATORS[text:byte(position - 1)] then
            return MATCH.words
        end
        position = text:find(word, position + 1, true)
    end
    return MATCH.substring
end

-- Whether each of `queryWords` starts one of `words`, each word used once.
local function WordsMatch(queryWords, words)
    local used = {}
    for _, queryWord in ipairs(queryWords) do
        local found = false
        for index, word in ipairs(words) do
            if not used[index] and word:sub(1, #queryWord) == queryWord then
                used[index] = true
                found = true
                break
            end
        end
        if not found then
            return false
        end
    end
    return true
end

-- Whether the letters of `query` come in order in `text` from `position` on.
local function LettersFrom(query, text, position)
    for char in query:gsub(" ", ""):gmatch(".") do
        position = text:find(char, position, true)
        if not position then
            return false
        end
        position = position + 1
    end
    return true
end

-- Whether the letters of `query` come in order in `text`, from a word's start.
local function LettersMatch(query, text)
    local first = query:gsub(" ", ""):sub(1, 1)
    for start, initial in text:gmatch("()([^%s%p])[^%s%p]*") do
        if initial == first and LettersFrom(query, text, start) then
            return true
        end
    end
    return false
end

-- Folded `query` (not "") prepared for scoring many texts: its words split once.
function ns:PrepareSearch(query)
    local words = Words(query)
    -- One word, the whole query: every match is a place of it (PlaceOf).
    return { text = query, words = words, single = #words == 1 and words[1] == query }
end

-- Whether every word of the query is somewhere in `text`: needed by every
-- match but letters in order, and quick to rule most texts out.
local function HoldsWords(words, text)
    for _, word in ipairs(words) do
        if not text:find(word, 1, true) then
            return false
        end
    end
    return true
end

-- How well `query` (folded, not "", or prepared by ns:PrepareSearch) matches
-- folded `text`: an ns.SEARCH_MATCH value, or 0. `withLetters`: whether
-- letters in order count.
function ns:ScoreSearch(query, text, withLetters)
    if type(query) == "string" then
        query = self:PrepareSearch(query)
    end
    -- Searches run over tens of thousands of texts: one word is found once.
    if query.single then
        local position = text:find(query.text, 1, true)
        if position then
            return PlaceOf(query.text, text, position)
        end
        return withLetters and LettersMatch(query.text, text) and MATCH.letters or 0
    end
    if not withLetters and not HoldsWords(query.words, text) then
        return 0
    end
    if text:sub(1, #query.text) == query.text then
        return MATCH.prefix
    end
    if #query.words > 0 and WordsMatch(query.words, Words(text)) then
        return MATCH.words
    end
    if text:find(query.text, 1, true) then
        return MATCH.substring
    end
    if withLetters and LettersMatch(query.text, text) then
        return MATCH.letters
    end
    return 0
end

-- How well `query` (as ns:ScoreSearch) matches a name (`withLetters` for it)
-- or one of its folded `aliases` (a text, a list or nil), an alias's match
-- ranking just below the same match on the name.
function ns:ScoreSearchWithAliases(query, name, aliases, withLetters)
    if type(query) == "string" then
        query = self:PrepareSearch(query)
    end
    local score = self:ScoreSearch(query, name, withLetters)
    -- No table made for none or one: this runs over tens of thousands of texts.
    if type(aliases) == "string" then
        return math.max(score, self:ScoreSearch(query, aliases, false) - ALIAS_PENALTY)
    elseif aliases then
        for _, alias in ipairs(aliases) do
            score = math.max(score, self:ScoreSearch(query, alias, false) - ALIAS_PENALTY)
        end
    end
    return score
end

-- Keywords: what an entry is called besides its name (a dungeon's short forms,
-- modules/map/dungeons/aliases.lua), written by hand, found before anything
-- else: ns:MatchesKeyword(ns:SqueezeSearchText(foldedQuery), keywords), a
-- match scoring ns.SEARCH_MATCH.keyword. A source gives the encyclopedia's
-- index an entry's keywords as its ForEachName's sixth value (sources.lua).

-- A folded text without what players leave out or type differently: apostrophes,
-- hyphens, spaces ("krol'dok" and "kroldok", "hache-tripes" and "hache tripes").
function ns:SqueezeSearchText(folded)
    return (folded:gsub("[%s%p]", ""))
end

-- A keyword's first letters match from this many on: fewer letters start too
-- many words (two letters only find the keyword they spell: "zf").
ns.KEYWORD_PREFIX = 4

-- Whether `query` (squeezed) is one of `keywords` (squeezed), or its first
-- letters, `minPrefix` of them at least (ns.KEYWORD_PREFIX by default).
function ns:MatchesKeyword(query, keywords, minPrefix)
    local length = #query
    local prefixed = length >= (minPrefix or self.KEYWORD_PREFIX)
    for _, keyword in ipairs(keywords) do
        if keyword == query or (prefixed and keyword:sub(1, length) == query) then
            return true
        end
    end
    return false
end

local function Contains(haystack, text)
    return haystack ~= nil and haystack ~= "" and haystack:lower():find(text, 1, true) ~= nil
end

-- Whether the item matches `text` (lowercased; "" matches everything). `name`
-- may be nil while the item's data loads; `item` is an item ID or link, or nil.
function ns:MatchesItemSearch(text, name, item)
    if text == "" or Contains(name, text) then
        return true
    end
    if not item then
        return false
    end
    local _, itemType, itemSubType, equipLoc = C_Item.GetItemInfoInstant(item)
    return Contains(itemType, text) or Contains(itemSubType, text) or Contains(_G[equipLoc or ""], text)
end
