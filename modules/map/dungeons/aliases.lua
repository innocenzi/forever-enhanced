-- What players call each dungeon, written by hand: the word of its name they type
-- (in English and in French: both find it in every language, as its English name
-- does) and its usual short forms ("brd", "strat"). A search for one puts the dungeon
-- first (ns:MatchesKeyword: the alias typed whole, or its first letters; apostrophes,
-- hyphens and spaces count for nothing, so "kroldok" and "hache tripes" find theirs).
--
-- Instance map ID -> aliases, lower case, without accents. An alias several dungeons
-- share ("tranchebauge", "blackrock") finds them all. A new dungeon's are added here.

local _, ns = ...

local Dungeons = ns:GetFeature("map", "dungeons")

Dungeons.Aliases = {
    -- Shadowfang Keep
    [33] = { "shadowfang", "sfk", "ombrecroc" },
    -- The Stockade
    [34] = { "stockade", "stocks", "prison" },
    -- The Deadmines
    [36] = { "deadmines", "vc", "mortemines" },
    -- Wailing Caverns
    [43] = { "wailing", "wc", "lamentations" },
    -- Razorfen Kraul
    [47] = { "razorfen", "kraul", "rfk", "tranchebauge", "kraal" },
    -- Blackfathom Deeps
    [48] = { "blackfathom", "bfd", "brassenoire" },
    -- Uldaman
    [70] = { "uldaman", "ulda" },
    -- Gnomeregan
    [90] = { "gnomeregan", "gnomer" },
    -- The Temple of Atal'Hakkar
    [109] = { "sunken", "atalhakkar", "st", "englouti" },
    -- Razorfen Downs
    [129] = { "razorfen", "downs", "rfd", "tranchebauge", "souilles" },
    -- Scarlet Monastery
    [189] = { "scarlet", "monastery", "sm", "monastere", "ecarlate" },
    -- Zul'Farrak
    [209] = { "zulfarrak", "zf" },
    -- Blackrock Spire
    [229] = { "blackrock", "spire", "brs", "lbrs", "ubrs", "rochenoire", "pic" },
    -- Blackrock Depths
    [230] = { "blackrock", "depths", "brd", "rochenoire" },
    -- Onyxia's Lair
    [249] = { "onyxia", "ony" },
    -- Scholomance
    [289] = { "scholomance", "scholo" },
    -- Zul'Gurub
    [309] = { "zulgurub", "zg" },
    -- Stratholme
    [329] = { "stratholme", "strat" },
    -- Maraudon
    [349] = { "maraudon", "mara" },
    -- Ragefire Chasm
    [389] = { "ragefire", "rfc", "ragefeu", "gouffre" },
    -- Molten Core
    [409] = { "molten", "mc", "magma" },
    -- Dire Maul
    [429] = { "diremaul", "dm", "hachetripes" },
    -- Blackwing Lair
    [469] = { "blackwing", "bwl", "ailenoire" },
    -- Ruins of Ahn'Qiraj
    [509] = { "ahnqiraj", "aq", "aq20", "ruines" },
    -- Ahn'Qiraj
    [531] = { "ahnqiraj", "aq", "aq40" },
    -- Naxxramas
    [533] = { "naxxramas", "naxx" },
    -- Demon Fall Canyon
    [2784] = { "demonfall", "dfc", "malechute" },
    -- The Tainted Scar
    [2789] = { "tainted", "scar", "balafre" },
    -- The Crystal Vale
    [2804] = { "crystal", "vale", "cristaux" },
    -- Karazhan Crypts
    [2875] = { "karazhan", "kara", "crypts", "cryptes" },
    -- City of Dalaran
    [2959] = { "dalaran" },
    -- The Drowned City
    [2970] = { "drowned", "submergee" },
    -- Blackmaw Hold
    [2974] = { "blackmaw", "noiregueules" },
    -- Alcaz Prison
    [2994] = { "alcaz" },
    -- Excavation Site: Wetlands
    [2998] = { "excavation", "wetlands", "excavations", "paluns" },
    -- Ruins of Lordaeron
    [2999] = { "lordaeron" },
    -- Excavation Site - Bael Modan (The Shaper's Terrace)
    [3001] = { "excavation", "baelmodan", "shaper", "excavations" },
    -- Krol'dok Stronghold
    [3039] = { "kroldok", "stronghold", "bastion" },
    -- The Hall of Thanes
    [3065] = { "thanes" },
}
