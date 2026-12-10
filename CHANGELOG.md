# Changelog

## 2.4.0 - 2026-12-10


### Features
- **combat:** shorten the target by name actions' labels
- **interface:** fill the encyclopedia from what the Forever server says
- **map:** place more dungeon bosses on their floor
- **combat:** list nearby NPCs first when targeting by name
- **interface:** show what a tameable beast teaches and what its family learns in the encyclopedia
- **interface:** add a hunter pets tab to the encyclopedia
- **interface:** sort the Pets tab's beasts by level, name or their pet's attack speed
- **combat:** turn the target's nameplate border red while out of auto attack range
- **inventory:** mark equipment upgrades in the bags and bank
- **combat:** show a faction icon on the nameplates of players of the other faction
- **chat:** hide tip requests and guild recruitment ads as spam
- **core:** group the settings pages' plain on/off features under a General header
- **inventory:** mark equipment upgrades among quest rewards
- **inventory:** show the upgrade tooltip line only while Shift is held
- **chat:** add Link to chat to the item, quest and recipe menus
- **combat:** look for the current target from the targeting key and the palette
- **interface:** keep a wishlist of beasts to tame in the encyclopedia
- **interface:** alert when a beast on the wishlist is near
- **interface:** add a key to target the wished beast last seen
- **interface:** find wishlist beasts seen with the Target by name key instead of a key of their own
- **interface:** open an NPC in the encyclopedia from its target frame menu
- **interface:** list wishlist beasts on top of the Pets tab, sort it by proximity, and star them on their page
- **interface:** check the beasts the hunter has a pet of in the Pets tab
- **interface:** show the pet's experience on a bar under the pet frame's mana bar
- **interface:** list the hunter's pets in their own section, follow the active pets, and star wishlist beasts in the corner
- **interface:** open the beast a pet was tamed from in the encyclopedia from the pet's menu


### Fixes
- **interface:** list every rank of a pet ability on its encyclopedia page
- **interface:** word the hunter pets tab and pages as the game words taming
- **combat:** draw the out of range highlight under the target's name
- **interface:** word the wishlist and its alerts as players read them
- **inventory:** measure an upgrade's gain against everything worn
- **interface:** take a beast off the wishlist once it is tamed
- **interface:** alert once for a pack of a wishlist beast, again only after five minutes without one
- **interface:** play the wishlist alert's sound only for rare beasts, and wait two minutes before alerting again
- **interface:** draw the wishlist star at the pet journal's own size, where the check goes
- **interface:** hang the pet experience bar under the pet frame's border, and move the pet's buffs below it
- **interface:** keep the pet's experience in the pet frame's tooltip as it refreshes
- **interface:** draw the pet experience bar like Forever's experience bar, with its frame
- **interface:** fill the pet experience bar again


### Performance
- **core:** place map points on the world without asking the game each time

## 2.3.0 - 2026-12-08


### Features
- **professions:** turn tracking back on after death
- **interface:** show how many of each item a quest needs in the encyclopedia
- **chat:** hide repeated messages, ads and chosen players and words in chat
- **inventory:** color old auction prices and show their age while Shift is held
- **inventory:** tint the equipment of a type the character can't use red in bags and bank
- **interface:** open a spell in the encyclopedia from its palette actions
- **interface:** find the nearest trainer, flight master or city service from the command palette
- **chat:** hide ads in channels too with a spam filter option
- **map:** run mountains and coasts on between Azshara, Durotar and Mount Hyjal on the seamless map
- **interface:** add a spell to the action bars from its palette actions
- **interface:** keep the command palette's search when it's opened again within a few seconds
- **interface:** draw the encyclopedia's quest markers on the map like the game's own
- **interface:** find the nearest weapon master for a weapon skill from the command palette
- **interface:** leave world event, reputation and special quests out of the Quests tab by default
- **map:** leave the artist's credit on drawn dungeon maps to the pictures themselves
- **interface:** leave the other faction's quests out of dungeon pages
- **map:** show a dungeon's entrance on its map and on its encyclopedia page
- **interface:** place a tracked map pin on an encyclopedia marker with Ctrl Click
- **interface:** search an encyclopedia entry's page for the rows naming what is typed
- **interface:** list what an item's recipe needs on its encyclopedia page, when one recipe makes it
- **interface:** hide results from the command palette, and show them again from Options
- **core:** group settings into Around you, Action bars and Social pages
- **combat:** add a key targeting what you look for by name


### Fixes
- **interface:** list a dungeon's loot the first time its page opens in the encyclopedia
- **inventory:** keep auction prices per realm now that the client no longer names realms
- **inventory:** list alts of the same realm together again in the saved bank
- **interface:** leave deprecated, test and placeholder items out of the encyclopedia
- **map:** pin the dungeon bosses standing where floors overlap, and show old Scholomance's map


### Performance
- run the test suite in a quarter of the time

## 2.2.1 - 2026-12-04


### Fixes
- **map:** show the bosses' faces on the dungeon map over the world map
- **interface:** show the rewards quests give on Forever in the encyclopedia
- **interface:** leave quests the game retired out of the encyclopedia

## 2.2.0 - 2026-12-04


### Features
- **map:** add dungeon maps, and a Dungeons tab in the encyclopedia with bosses, loot and completed dungeons
- **interface:** open a zone's, a city's or a continent's map from the command palette, by its name in the game's language or in English
- **map:** add maps of Forever's own dungeons, drawn by Santiago Reyes with their bosses pinned, and of Season of Discovery's


### Fixes
- **interface:** show an NPC's whole model in the encyclopedia, whatever its size
- **interface:** keep the command palette's first result selected when results arrive late
- **interface:** leave test realm items with nothing to show out of the encyclopedia

## 2.1.0 - 2026-12-02


### Features
- **interface:** show the faces of Forever's own NPCs in the encyclopedia
- **interface:** find and cast the player's spells from the command palette
- **interface:** show the cooldown left on bag items in the command palette
- **interface:** count cooldowns down live in the command palette


### Fixes
- **interface:** draw a quest giver object's map marker without the portrait ring
- **map:** count Zul'Gurub among Stranglethorn Vale's explored areas

## 2.0.0 - 2026-12-01


### Features
- **interface:** show the player's quests, learned spells and items owned in the encyclopedia
- **interface:** list the other faction's quests after the player's, naming their faction
- **interface:** mark the other faction's quests with its crest instead of its name
- **interface:** show the other faction's crest in place of its quests' level
- **interface:** show the recipes and quests needing an item on its encyclopedia page
- **map:** show overlapping quests on the seamless map as one marker, opening their zone on click
- **interface:** show the quests before and after a quest in the encyclopedia
- **interface:** add a Quests tab to the encyclopedia, listing each zone's quests
- **interface:** search the command palette through plugins, each on or off, in every search or after its prefix
- **interface:** list a palette result's actions with the palette key, Link in chat among them
- **interface:** find the quest log's quests in the command palette, shown in the log or tracked from there
- **interface:** change the addon's options from the command palette
- **interface:** find bag items in the command palette, shown in the bags, used or linked from Enter
- **interface:** give the command palette an options page of its own, one dropdown per plugin
- **interface:** show the command palette's keys in a footer, the plugin searched, where the list is scrolled, and a page at a time
- **interface:** run palette results with a click, always list actions with the palette key, and redraw the footer as key caps
- **interface:** find the quest log's quests by their text, and show the palette's keys plainly in its footer
- **interface:** list the palette's prefixes in its footer while nothing is typed, the search box saying just Search
- **interface:** list every option and the entries viewed lately after their prefix alone, and drop the palette's empty footer
- **interface:** find the game's own options in the command palette, opening Options on them


### Fixes
- **interface:** show what a recipe makes as its icon in the encyclopedia
- **interface:** word the command palette's actions and options like the game
- **interface:** keep the command palette's rows, picks and actions consistent, and never use a bag item a window would take
- **interface:** word the command palette's options page and search hint plainly
- **interface:** lower the palette footer's text one more pixel
- **interface:** center the palette footer's text between its two tries
- **interface:** keep the palette's pick on the keyboard when the mouse rests over its rows


### Performance
- **interface:** search the encyclopedia and build its index without freezing frames
- **interface:** load the encyclopedia's Quests tab in a third of a second instead of several

## 1.11.1 - 2026-11-29


### Features
- **interface:** show items' auction prices in the encyclopedia


### Fixes
- **inventory:** name the auction house mark like the auction prices in French
- **core:** name the auction house, add-ons, action bars and Key Bindings the same way across French text

## 1.11.0 - 2026-11-29


### Features
- **interface:** add an encyclopedia of items, NPCs, quests and objects
- **interface:** show where items are fished on Forever, from Wowhead's counts
- **interface:** add spells to the encyclopedia
- **interface:** show a spell's ranks as one entry, listed on its page
- **interface:** open items and tracked quests in the encyclopedia from their menus
- **interface:** open quests in the encyclopedia from the quest log's menus


### Fixes
- **interface:** turn the encyclopedia's data back on when it was turned off


### Performance
- **interface:** load the encyclopedia's data only once it's used

## 1.10.0 - 2026-11-28


### Features
- **map:** show zone level ranges on the world map
- **professions:** fish with a single key that equips your pole and reels in
- **interface:** open windows and toggles from a command palette
- **core:** group settings pages by player activity
- **inventory:** split the bank into Saved bank and Bank transfers
- **inventory:** show the Alt Left Click choice beside the marks it picks from
- **inventory:** move the Wowhead link out of Item marks into its own checkbox
- **map:** set the Swap layer key from the Layer swap settings
- **core:** grey out settings that need another feature, saying which
- **interface:** open Options, the addon list and each addon's settings from the palette
- **core:** replace presets with plain Quick setup questions


### Fixes
- **inventory:** name the transfer feature after its Deposit and Withdraw buttons

## 1.9.2 - 2026-11-26


### Features
- **combat:** mark where Death Mark will leave the health, flashing just before it hits
- **inventory:** fill in the mail recipient when attaching items marked for mail
- **map:** share the map pin with the group by Alt Clicking it


### Fixes
- **combat:** show a swap's replacement only when its key would cast it
- **core:** stop offering your own shared map pins and hiding your own quest announcements

## 1.9.1 - 2026-11-25


### Features
- **combat:** animate the health damage over time will take, and darken what Death Mark will deal

## 1.9.0 - 2026-11-24


### Features
- **combat:** add up the damage over time of group members who use the addon

## 1.8.0 - 2026-11-24


### Features
- **professions:** ask for a number of crafts when tracking a recipe
- **map:** offer map pins linked in group chat to group members who use the addon


### Fixes
- **inventory:** put reserved items back in their slot after a cleanup that moves locked items

## 1.7.0 - 2026-11-23


### Features
- **professions:** plan recipes to take their reagents from the bank at the next visit
- **map:** drag a map at Blizzard's widest view into the seamless view
- **inventory:** keep the best food and drink you carry on the action bar slots holding them
- **inventory:** never mark food, quest items, tools, reagents and other kept items as lowest value
- **map:** show on the world map how much of the map in view is explored


### Fixes
- **map:** name group members by their full name on the seamless view

## 1.6.0 - 2026-11-22


### Features
- **combat:** show on health bars what Death Mark will deal from the bleeds it stores
- **combat:** add the strikes and white swings Death Mark stores, through the target's armor, shown apart from the bleeds
- **combat:** show what Death Mark will deal from the health's end, the bleeds from the bar's left end
- **map:** zoom out past Blizzard's world map into a seamless view of the whole world


### Fixes
- **inventory:** close the gaps locked items leave when bags or bank are sorted

## 1.5.1 - 2026-11-20


### Features
- **combat:** hide the game's red error messages, for every spell or only chosen ones


### Fixes
- **map:** hide Swap layer from the player frame's menu while in a group
- **map:** merge Desolace's and Feralas' mountains on the seamless map
- **inventory:** put locked items back after a sort in two rounds at most
- **map:** make the Shimmering Flats' cliffs the seam between Thousand Needles and Tanaris on the seamless map
- **map:** update Blizzard's objective tracker again after combat once the seamless map's taint stopped it


### Performance
- **core:** send the item mover's swaps a few per frame

## 1.5.0 - 2026-11-19


### Features
- **inventory:** dim the rest of the bags and bank while Shift is held over an item, leaving its stacks lit
- **inventory:** make the merchant's Repair All Items button glow when equipped items fall under a durability threshold
- **map:** swap layers through LayerSwap's players from the player frame's menu


### Fixes
- **map:** merge the seamless map's west Kalimdor seams at their mountains and coasts
- **core:** show bag marks for a window opened after its event, like the mailbox's glow
- **map:** show the open sea north of Stormwind on the seamless map

## 1.4.0 - 2026-11-18


### Features
- **inventory:** mark items for mail to a character
- **core:** indent nested settings one step per level
- **inventory:** highlight items marked for mail while trading with their recipient
- **professions:** list poisons and gathering crafts in reagent tooltips
- **professions:** show more reagent recipes when the tooltip has room
- **interface:** grey out Save in the macro window when there's nothing to save
- **map:** show zoomed-in maps whole and blank land as plain paper
- **inventory:** reserve a bag or bank slot for an item
- **inventory:** mark the Waylaid Crate components the bags or bank hold enough of
- **inventory:** clean up the bank after deposits and withdrawals


### Fixes
- reword settings text to be clearer and closer to the game's own
- **map:** draw whole the zone the seamless map is on, well zoomed in
- **map:** draw the seamless map's border landmarks whole

## 1.3.0 - 2026-11-17


### Features
- **inventory:** add a search box to merchants
- **inventory:** let items be marked for both the auction house and the bank
- **interface:** add a search box to the macro icon picker
- **interface:** add a Duplicate button to the macro window
- **interface:** gather macro window options and group its buttons
- **interface:** hide macro names on action bars


### Fixes
- **professions:** stop the skinning chance from erroring on corpses whose unit is secret
- **combat:** spell action bars "barres d’actions" like the game in French


### Performance
- **quests:** stop rescanning bags for leftover quest items on quest progress
- **quests:** announce objectives from the quests that progressed
- **interface:** skip object glow refreshes on quest log updates without an object
- **quests:** leave the objective tracker alone when tracked quests are unchanged
- **core:** redraw bag and bank item marks only when they can change
- **combat:** stop rebuilding the action button list on every power tick

## 1.2.0 - 2026-11-15


### Features
- **inventory:** show the auction price right under the sell price and hide its age by default
- **professions:** show the chance of gaining skill in herb and ore node tooltips
- **inventory:** mark the lowest value items in the bags, optionally only when they are full
- **inventory:** leave the reagent bag out of the lowest value items by default
- **professions:** show the skill-up chance after the tooltip line instead of on its own line
- **core:** reorganize the settings into fewer, simpler options
- **combat:** show the replacement's cooldown on swapped buttons and refuse spells off the global cooldown
- **combat:** warn about spells off the global cooldown in swaps instead of refusing them
- **professions:** show the chance of gaining skill on skinnable corpses


### Fixes
- **quests:** leave group chat the client keeps secret instead of erroring on it
- **map:** open the world map in combat without a blocked action from friends' pins
- show the glow's glints and put CVars back after a reload
- **professions:** stop node tooltips from erroring when the game hides the node's name
- **core:** keep addon errors from breaking Blizzard's UI and other features
- **inventory:** stop the auction price tooltip from erroring on buyback items
- **inventory:** stop the auction price tooltip from erroring on buyback items again
- **core:** keep the quest log from rebuilding during our quest tracking changes
- **combat:** show the original's own cooldown over a replacement only when it has one
- **core:** make /fedebug clear work in the debugging addon
- **inventory:** show the auction price of the whole stack, like the sell price
- **inventory:** describe what bank, lowest value and merchant options do for the player
- **quests:** describe what leftover quest items shows for the player

## 1.1.0 - 2026-11-14


### Features
- **professions:** show the chance of gaining skill in a recipe's skill-up arrow tooltip
- **combat:** show on health bars the damage your damage over time effects will still deal
- **quests:** hide other players' Polestar announcements along with Questie's
- **inventory:** refill bag stacks and deposit marked items when opening the bank
- **inventory:** show the lowest auction house price in item tooltips


### Fixes
- **map:** share the map pin with Shift Click without a blocked action on the seamless map
- **quests:** hide the chat bubbles of other players' quest addon announcements
- **core:** keep the objective tracker from erroring on auras in combat after quest tracking or map pin changes

## 1.0.2 - 2026-11-12


### Features
- **inventory:** make items marked for bank glow while the bank is open
- **inventory:** disable bank transfers with nothing to move and list all matching items first on Deposit
- **quests:** show which quest items you no longer need
- **inventory:** move item notes to item marks and add a Wowhead link
- **interface:** move the world map by its title bar while it isn't maximized

## 1.0.1 - 2026-11-12


### Features
- **map:** show every quest on continents in the seamless world map


### Fixes
- **quests:** track dungeon quests on entering their dungeon


### Performance
- **map:** follow the seamless world map's view sooner after zooming or dragging

## 1.0.0 - 2026-11-12


### Features
- **core:** show chat messages like the game's system messages, without the addon prefix
- **inventory:** keep the item menu open after releasing Alt, and mark junk from Merchant
- **map:** show the world map as one seamless map, zoomed and panned across zones
- **map:** group TomTom commands and clearing the pin on arrival under Map pin
- **inventory:** mark items as junk, for the auction house or for the bank, and choose what Alt Left Click does
- **core:** order settings by interest, make presets consistent and hide Questie announcements on their own
- **inventory:** make items marked for the auction house glow while it is open
- **inventory:** stop announcing item locks in chat
- **quests:** stop showing objective announcements in chat when solo
- **combat:** let the spell swaps editor move like other windows


### Fixes
- **interface:** shorten the French object glow title to fit the settings list

## 0.4.0 - 2026-11-12


### Features
- **professions:** mark the recipes in reagent tooltips the bags hold the reagents for
- **inventory:** open an item menu on Alt Right Click, and mark items as junk

## 0.3.0 - 2026-11-11


### Features
- **quests:** optionally track dungeon quests only inside their dungeon
- **interface:** optionally cast a spell from the button of the spell it replaces while it can be cast
- **interface:** replace spells on action bars with their new rank when learned
- **quests:** optionally sort tracked quests by distance
- **core:** reorganize the options into clearer pages
- **combat:** let players choose their own ability swaps
- **professions:** list the recipes that use a reagent while Shift is held


### Fixes
- **map:** name and color friends on the map who were never met nearby
- **core:** keep the settings search from blocking the push-to-talk keybinding
- **interface:** stop action buttons staying pressed after Ambush breaks Stealth
- **combat:** hide the errors of ability swaps' failed casts and let their spells be dragged

## 0.2.0 - 2026-11-10


### Features
- **core:** let players choose the addon's language
- merge related settings into bank and quest helpers features
- **map:** set the map pin with TomTom's /way commands
- **core:** add minimal and enhanced setting presets
- **map:** show friends who use the addon on the world map
- **map:** optionally show friends who use OpenMap on the world map


### Fixes
- **quests:** keep nearby tracking from erroring while the zone has no quest data
- **map:** pin /way coordinates on the zone from starting areas, caves and buildings
- **core:** keep the settings panel from blocking Blizzard's audio options
- **quests:** hide the chat bubbles of other players' Questie announcements
- **quests:** show quest objectives in item tooltips on non-English clients
- **map:** tell players that friends on the map and the Enhanced preset share their position

## 0.1.0 - 2026-11-10


### Features
- **core:** add module and feature framework with a generated settings panel
- **inventory:** lock items to protect them from being sold, moved or deleted
- **core:** show the addon icon in the AddOns list
- **inventory:** keep locked items in place when sorting
- **inventory:** sell unlocked junk when some junk is locked
- **quests:** track the quests nearest to you
- **inventory:** browse your saved bank and your alts' banks anywhere
- **inventory:** deposit and withdraw items between bags and bank
- **inventory:** show how many of an item your saved bank holds in its tooltip
- **inventory:** mark recipe reagents your saved bank can supply
- **interface:** move windows and bags by their title bar
- **interface:** remove the map pin when arriving near it
- **quests:** announce completed quest objectives to the group
- **inventory:** sell junk and repair automatically at merchants
- **interface:** show combo points on enemy nameplates
- **inventory:** write notes on locked items, shown in their tooltip
- **quests:** keep the sparkle on lootable quest items after picking a graphics preset
- **interface:** make the nearest herb, ore vein or quest object glow
- **quests:** show in item tooltips the quests that need the item
- **quests:** turn nearby quests off by default


### Fixes
- **inventory:** keep the deposit and withdraw buttons clear of the bank's money frame
- **inventory:** fill locked stacks when transferring items
- **core:** word every setting and message like the game's own text
- **interface:** put windows back at once on Shift Right Click
- **core:** wait for the end of combat before moving items
- **interface:** keep combo points under the cast bar in combat without errors

