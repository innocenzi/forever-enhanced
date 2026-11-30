local _, ns = ...

ns:RegisterLocale("enUS", {
    ["map.seamless.title"] = "Seamless world map",
    ["map.seamless.description"] = "Shows the world map as one map: zoom out of a zone into its neighbors, its continent and the world, and pan anywhere.",
    ["map.seamless.unexplored"] = "Show unexplored areas",
    ["map.seamless.unexplored.tooltip"] = "Shows every zone whole once you zoom out of a zone, not only the parts you've explored.",
    ["map.seamless.quests"] = "Show quests everywhere",
    ["map.seamless.quests.tooltip"] = "Shows every quest of your log on continents and the whole world too, not only the one you're following.",
    ["map.seamless.cluster"] = "%d |4quest:quests;",
})

ns:RegisterLocale("frFR", {
    ["map.seamless.title"] = "Carte du monde continue",
    ["map.seamless.description"] = "Affiche le monde comme une seule grande carte : dézoomez d’une zone vers ses voisines, son continent, puis le monde, et faites-la défiler partout.",
    ["map.seamless.unexplored"] = "Afficher les zones inexplorées",
    ["map.seamless.unexplored.tooltip"] = "Affiche chaque zone en entier dès que vous dézoomez, pas seulement les parties que vous avez explorées.",
    ["map.seamless.quests"] = "Afficher les quêtes partout",
    ["map.seamless.quests.tooltip"] = "Affiche aussi toutes les quêtes de votre journal sur les continents et le monde entier, pas seulement celle que vous suivez.",
    ["map.seamless.cluster"] = "%d |4quête:quêtes;",
})
