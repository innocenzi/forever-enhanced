local _, ns = ...

ns:RegisterLocale("enUS", {
    ["inventory.auction.title"] = "Auction house prices",
    ["inventory.auction.description"] = "Shows in item tooltips the lowest buyout price seen at the auction house.",
    ["inventory.auction.scan"] = "Scan when opened",
    ["inventory.auction.scan.tooltip"] = "Records the price of every auction when you open the auction house.",
    ["inventory.auction.color"] = "Color old prices",
    ["inventory.auction.color.tooltip"] = "Colors a price yellow after a day, orange after three days and red after a week.",
    ["inventory.auction.unit"] = "Unit price",
    ["inventory.auction.unit.tooltip"] = "Shows the price per item of a stack while you hold Shift.",
    ["inventory.auction.ageOnShift"] = "Price age",
    ["inventory.auction.ageOnShift.tooltip"] = "Shows how old the price is while you hold Shift.",
    ["inventory.auction.price"] = "Auction price: %s",
    ["inventory.auction.priceAge"] = "Auction price (%s): %s",
    ["inventory.auction.unitPrice"] = "Auction unit price: %s",
    ["inventory.auction.underAnHourAgo"] = "less than an hour ago",
    ["inventory.auction.hoursAgo"] = "%d |4hour:hours; ago",
    ["inventory.auction.daysAgo"] = "%d |4day:days; ago",
})

ns:RegisterLocale("frFR", {
    ["inventory.auction.title"] = "Prix aux enchères",
    ["inventory.auction.description"] = "Affiche dans l’infobulle des objets le prix d’achat immédiat le plus bas relevé à l’hôtel des ventes.",
    ["inventory.auction.scan"] = "Analyser à l’ouverture",
    ["inventory.auction.scan.tooltip"] = "Enregistre le prix de toutes les enchères quand vous ouvrez l’hôtel des ventes.",
    ["inventory.auction.color"] = "Colorer les prix anciens",
    ["inventory.auction.color.tooltip"] = "Colore un prix en jaune après un jour, en orange après trois jours et en rouge après une semaine.",
    ["inventory.auction.unit"] = "Prix unitaire",
    ["inventory.auction.unit.tooltip"] = "Affiche le prix à l’unité d’une pile quand vous maintenez Maj.",
    ["inventory.auction.ageOnShift"] = "Ancienneté du prix",
    ["inventory.auction.ageOnShift.tooltip"] = "Affiche le temps écoulé depuis le relevé du prix quand vous maintenez Maj.",
    ["inventory.auction.price"] = "Prix aux enchères : %s",
    ["inventory.auction.priceAge"] = "Prix aux enchères (%s) : %s",
    ["inventory.auction.unitPrice"] = "Prix unitaire aux enchères : %s",
    ["inventory.auction.underAnHourAgo"] = "il y a moins d’une heure",
    ["inventory.auction.hoursAgo"] = "il y a %d |4heure:heures;",
    ["inventory.auction.daysAgo"] = "il y a %d |4jour:jours;",
})
