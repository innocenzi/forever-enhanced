// Where the bosses are on the drawn maps (drawn.ts): the dungeons CMaNGOS has no spawns
// of, Forever's own.
//
// These spots are not ours. They are the boss stops of the Forever Dungeon Routes addon's
// default routes, by Checkov23 (https://github.com/Checkov23/ForeverDungeonRoutes, GPL-3.0;
// Data/DefaultRoutes.lua at commit b490f75), which draws its routes on the same pictures of
// Santiago Reyes: a stop's place there is a place on our level. Its author placed them by
// eye from video runs and guides, and says so: they are approximate, and none was checked
// in game.
//
// Ask its author before releasing them. Without their agreement, empty SPOTS: nothing else
// holds them, and the bosses stay listed, without a pin.

/** How the generated file's header names them. */
export const SPOTS_SOURCE = "the Forever Dungeon Routes addon's boss stops (Checkov23, GPL-3.0, b490f75)";

/**
 * DungeonEncounter ID -> its boss's place: [level (from 1, DRAWN's order), x, y], x and y
 * from 0 to 1 across the picture, from its top left.
 */
export const SPOTS: Record<number, [level: number, x: number, y: number]> = {
    // Dalaran
    3298: [1, 0.5322, 0.8375], // Arcane Anomaly
    3299: [1, 0.5186, 0.5534], // Fel Ancient
    3300: [1, 0.4141, 0.7262], // Mana Devourer
    3301: [1, 0.6738, 0.5051], // Mana Elemental
    3302: [1, 0.6152, 0.4187], // Unstable Sentinel
    3303: [1, 0.5127, 0.2196], // Shade of the Archmage
    3310: [2, 0.6855, 0.1757], // Lyn the Ignored
    3311: [2, 0.5371, 0.5124], // Atrexis the Grave Knight
    // The Drowned City
    3474: [1, 0.7178, 0.5622], // Zul'Alai
    3475: [1, 0.5146, 0.7057], // Var'Taka
    3476: [1, 0.5449, 0.3602], // Captain Dreadrise
    3478: [1, 0.3467, 0.5168], // Deathless Guardians
    3479: [1, 0.2002, 0.5051], // Min'loth the Serpent
    3511: [2, 0.6719, 0.5578], // Primeval Elemental
    // Blackmaw Hold
    3315: [2, 0.2344, 0.4773], // Withermaw
    3316: [1, 0.4307, 0.7116], // Impaan the Imprisoner
    3322: [1, 0.6387, 0.5769], // Bonesnout the Unbroken
    3323: [5, 0.5645, 0.3514], // Blackmaw Behemoth
    3327: [4, 0.4307, 0.3529], // Elder Shaman Bloodmane
    3334: [6, 0.582, 0.5681], // Varrox Bleakhoof
    3336: [3, 0.5547, 0.3031], // Unbound Spirit
    // Alcaz Prison
    3403: [1, 0.6504, 0.3367], // Overseer Wrex
    3409: [2, 0.6582, 0.7086], // Blazeroar
    3410: [1, 0.3389, 0.6881], // Tidemistress Ca'zass
    3415: [1, 0.2461, 0.1449], // The Questioner
    3418: [2, 0.3809, 0.5344], // Katerina the Cleaner
    // Excavation Site: Wetlands
    3480: [1, 0.5469, 0.3953], // Saltspine
    3481: [1, 0.3174, 0.4714], // Shadetooth
    3482: [1, 0.3369, 0.6589], // Relic Guardian
    3644: [1, 0.0811, 0.3734], // Highland Horror
    // Ruins of Lordaeron
    3353: [1, 0.7012, 0.3953], // Witherfang
    3354: [1, 0.4639, 0.6223], // Rath'mael
    3355: [1, 0.5889, 0.7013], // The Butcher
    3357: [1, 0.4082, 0.5198], // The Abandoned
    3408: [1, 0.3418, 0.3777], // Lordaeron Captain
    3411: [1, 0.376, 0.6442], // Viktor the Vile
    3412: [1, 0.4023, 0.3514], // Bjork
    // The Shaper's Terrace
    3498: [1, 0.1836, 0.4422], // Titanosaur
    3499: [1, 0.6396, 0.3807], // Ravasaur Hunters
    3500: [1, 0.6338, 0.7174], // Thunderhoof
    3501: [1, 0.4219, 0.6691], // Venomridge
    3502: [1, 0.7334, 0.5695], // Nanaya
    3503: [1, 0.1582, 0.675], // Cinder
    3504: [1, 0.9326, 0.8785], // King Op
    3505: [1, 0.4414, 0.6471], // Bolt
    3507: [1, 0.8369, 0.5886], // Direhorn Matriarch
    3597: [1, 0.1328, 0.1977], // Snowtalon
    3600: [1, 0.5283, 0.3119], // Vitrix
    // Krol'dok Stronghold
    3449: [1, 0.374, 0.5725], // Nar'gurk
    3450: [1, 0.2939, 0.7365], // Slavecrusher Grox
    3451: [1, 0.6797, 0.1523], // Overseer Mugg
    3452: [1, 0.415, 0.716], // Twilight Commander Zarmok
    3453: [1, 0.6299, 0.5534], // Handler Ashka
    // The Hall of Thanes
    3493: [1, 0.5029, 0.6662], // Faldrim Anvilmar
    3494: [1, 0.5088, 0.5183], // Plunder
    3495: [1, 0.7207, 0.4729], // Infurnus
    3496: [1, 0.5078, 0.164], // Durgen Dirgehammer
};
