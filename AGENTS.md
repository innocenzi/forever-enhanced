# AGENTS.md

Forever Enhanced: a World of Warcraft Forever addon of small, independent quality-of-life modules that keep the default UI recognizable.

This file holds the rules and names the files. A code file's header comment is its reference (an API's fields, a feature's files, client behavior measured in game): read the header of what you use or change before writing code against it.

## Runtime

- Client: WoW Forever, `## Interface: 16001`, Lua 5.1. It loads the retail (mainline) UI, but not every retail API exists: check APIs and frame internals on the `forever` branch of `Gethe/wow-ui-source`.
- The repo is junctioned into the game's `Interface\AddOns\ForeverEnhanced` (the folder name must stay `ForeverEnhanced`); edits are live after `/reload`. Its `encyclopedia/` folder is an addon of its own, junctioned as `Interface\AddOns\ForeverEnhancedEncyclopedia`: the encyclopedia's generated data (`modules/interface/encyclopedia/AGENTS.md`).
- `ForeverEnhanced.toc` defines load order: add every new runtime file there, after its dependencies.
- Every file starts with `local _, ns = ...` (the shared namespace, also `_G.ForeverEnhanced`).
- Secret values: unit health is always secret; in combat so are the player's stats, cooldowns and the target's armor, and unit auras and the combat log can't be read at all. At times, out of combat too: unit GUIDs in instances, group chat messages, world tooltip text, a unit tooltip's unit token. Check `issecretvalue` (`ns:IsAnySecret(...)`) before reading what an event, a tooltip or a unit API gives; a secret string can't index a table. Status bars accept secret values. What is secret, unreadable and readable in combat, measured: `modules/combat/AGENTS.md`, to read before working on anything that runs in combat.
- World map: any code of ours Blizzard's map runs, or value of ours it reads, taints the map, the quest log beside it and, through it, the objective tracker for the session. Our own frames over the map, data providers and post-hooks on its scripts leave it untainted, and so does `C_Map.OpenWorldMap(mapID)` called from our own click or wheel handler, out of combat (in combat the game refuses it). Change Blizzard's map only that way, never with `SetMapID`, its scroll container's methods or fields. A quest pin of ours is our own template, never Blizzard's. Measured: the rest (strata, pin levels, why) is in `modules/map/seamless/feature.lua`'s header, to read before touching the map.
- Blizzard's windows open untainted only from the player's key press or click: a key binding let through or run by an override binding, or a secure button's click or spell (the palette's Enter, `modules/interface/palette/window.lua`), never from our code calling their functions (but Options: `ns.SettingsPanel:Open`). Letting a key through and override bindings are refused in combat.
- Action bars (from Blizzard's code on the `forever` branch, unmeasured): `C_Spell.PickupSpell` then `PlaceAction(slot)` fills a slot from our code, out of combat. Never call `MarkNewActionHighlight` (the game's glow of a new spell on a bar): it taints the action buttons; glow with `ns:CreatePulsingGlow` instead. The bars, their buttons and which slots the player has: `modules/interface/palette/plugins/spells.lua`.
- What a button casts in combat can only change through secure code (restricted snippets, macro-condition state drivers), which can't read auras or spell usability, and a macro stops at its first refused cast (`combat.swaps`, `modules/combat/swaps/feature.lua`).
- Other client behavior, measured in game or read in Blizzard's code, is in the header of the code relying on it. Read it before working there, and keep it there, with how it was learned (measured, unmeasured), when that code changes:
  - Chat filters and the chat's unit menu: `modules/chat/spam/filter.lua`, `menu.lua`.
  - Keyboard input (edit boxes, key propagation, override bindings): `modules/interface/palette/window.lua`.
  - Addon messages (throttle, lockdown in instances): `core/pacing.lua`.
  - Minimap tracking: `modules/professions/tracking/feature.lua`.
  - Layers and group invites: `modules/map/layers/swap.lua`.
  - Unusable equipment in tooltip data, tinting bag icons: `modules/inventory/unusable/usability.lua`, `buttons.lua`.
  - Targeting by name from a macro, and raid marks (`SetRaidTarget` is protected: only a macro's `/tm` marks): `modules/combat/targeting/button.lua`.

## Architecture

- **Module**: the code of related features (`modules/<module>/`), namespacing their saved variables and locale keys, with no toggle or settings page of its own: `ns:RegisterModule(id, { order })` (the order features are enabled in).
- **Page**: a settings subcategory, by what the player is doing (Bags, Bank, Buying and selling, Quests, ...): `ns.PAGES` (`core/pages.lua`), strings `core.pages.<page>`. Each feature names its page, whatever its module: put a feature where a player would look for it. Order pages, features within a page, and settings within a feature from most widely useful to most niche.
- **Feature**: a vertical slice in `modules/<module>/<feature>/`, registered in its `feature.lua` (loaded first) with `ns:RegisterFeature(module, id, { page, order, enabledByDefault, settings })` (`order`: its place on its page, required and unique there) (`enabledByDefault = false` for opt-in features, e.g. ones that speak in chat). Other slice files get it with `ns:GetFeature(module, id)` and attach their component tables to it. Its `feature.lua` header lists the slice's files: keep it current.
- Lifecycle: a feature is active once the player has logged in and while it is enabled. Core calls `OnEnable` / `OnDisable` on every transition and `OnSettingChanged(key, value)` while active. `OnDisable` must fully undo the feature (events, visible UI).
- Parts: related behaviors share one feature, each behind a toggle setting (e.g. `inventory.marks`: junk, auction house, bank and mail marks, item notes). A behavior players would look for under another name gets a feature of its own (Saved bank and Deposit and Withdraw buttons). A part is a table with `Enable` / `Disable`; the feature calls `self:SyncPart(key, part)` for each from `OnEnable`, `OnDisable` and `OnSettingChanged`. The part's hooks and handlers check `feature:IsPartActive(key)` instead of `IsActive()`; a core handler (item buttons, junk, tooltips) belonging to a part declares `part = key` so core calls it only while the part runs.
- Post-hook Blizzard functions only through `ns:HookSecureFunc([tbl,] name, hook)` (`core/addon.lua`): it reports the hook's errors instead of throwing them into the Blizzard code that called the hooked function. Hooks can't be removed: install one once on first enable, and check `feature:IsActive()` (or `IsPartActive`) first thing in the body. Core loops calling several features' handlers (tooltips, item buttons, enabling at login) call each through `securecallfunction`, so one feature's error doesn't stop the others.
- Features never reach into each other; cross-feature calls go through a small public API on the feature object (e.g. `Locking:IsLocked(itemLocation)`). It answers for the feature as it is now, and returns nothing (`false`, `nil`, `0`) while the feature is off. What other code needs whatever the toggles say is a service: a core registry or helper, or an `ns.<Name>` beside its slice (`ns.Dungeons`). The one exception: `Transfers:WithdrawUpTo` (`inventory.transfers`), which works whether or not that feature is on.

### Core services

Handlers are registered at file load; core only calls those of active features (and parts). Each line names a service, its file and its rules; the file's header documents the fields, string keys and edge cases.

- Item tooltips: `ns:AddItemTooltipHandler(feature, function(tooltip, data) end, { price, part, shift })` (`core/tooltips.lua`). `price = true` puts its lines right under the sell price; `shift` says its lines change with Shift.
- Bag and bank item buttons: `ns:AddItemButtonHandler(feature, { ... })` (`core/itembuttons.lua` owns the buttons, the click shield and the Alt Right Click item menu; its header lists the taken `menuOrder` values). Draw marks in `Update`, hide them in `OnDisable`, and call `ns:RefreshItemButtons()` from `OnEnable` / `OnDisable` and whenever what they draw or guard changes other than by a bag change (item data loading, for one): nothing else redraws them. A pulsing glow over a button: `ns:CreatePulsingGlow(button, atlas, levels)` (`core/glow.lua`).
- Quest menus (Right Click on a quest in the log, the tracker, the details window): `ns:AddQuestMenuHandler(feature, { part, menuOrder, AddMenuEntries })` (`core/questmenus.lua`), entries at the menu's top; never `Menu.ModifyMenu` on them yourself.
- Links: `ns:LinkInChat(link)` (`core/chatlinks.lua`) puts a link in chat from our code (a menu entry): at once if the chat box is open, else when the player opens it.
- Junk: `ns:AddJunkHandler(feature, { IsJunk, IsKept })`, `ns:CollectJunk()`, `ns:SellJunk(ns:CollectJunk())`, `ns:IsSoldAsJunk(bagID, slot)` (`core/junk.lua`); call `ns:RefreshJunk()` when what a handler adds or keeps changes.
- Command palette (`interface.palette`): a feature adds commands with `ns:AddCommand(feature, { id, binding | click | spell | run, ... })` (`core/commands.lua`), things to search with `ns:AddPalettePlugin`, and actions on other plugins' results with `ns:AddPaletteAction` (`core/palette.lua`, which documents plugins, results and actions; results are drawn by `ns.EntryRows:Draw`, `core/rows.lua`; the palette's own plugins and their prefixes are in `modules/interface/palette/plugins/`).
  - `run` calls our code, for our own windows only (and Options: `ns.SettingsPanel:Open(pageID)`). A Blizzard window is opened by a `binding`, `click` or `spell`, through the palette's Enter.
  - Never open chat from our code (it taints it), nor use a bag item while `ns:IsItemUseRedirected()`.
  - A binding or spell command's title is written in enUS only (`<module>.<feature>.commands.<id>`, its English name, never shown): the one exception to strings existing in both locales.
  - Call `ns:RefreshPalettePlugins()` when what a plugin finds changes.
- Events: `ns:CreateEventListener({ EVENT = function(listener, ...) end })`, then `:Start()` / `:Stop()` with the feature lifecycle.
- Quest log: `QUEST_LOG_UPDATE` fires on every bit of objective progress: compare `ns:GetQuestLogSignature()` (`core/questlog.lua`), which changes only when a quest enters or leaves the log, to skip work that only depends on which quests it holds.
- World positions: `ns:MapPointToWorld(mapID, x, y)` and `ns:GetPlayerWorldPosition()` (`core/world.lua`): yards on a continent, to measure distances across zones. Nothing compares across continents, and the game gives no position inside an instance.
- Containers: `ns.Containers` (`BAG_IDS`, `ALL_CONTAINER_IDS`, `GetBankContainerIDs()`, `ForEachSlot`, `IsBag`, `GetItemGUID`).
- Search (`core/search.lua`), never a matcher of your own: `ns:MatchesItemSearch(text, name, item)` for search boxes over items the client's own search doesn't filter; `ns:FoldSearchText`, `ns:ScoreSearch` and `ns:ScoreSearchWithAliases` for ranked search over names (the palette, the encyclopedia); `ns:MatchesKeyword` for keywords, what an entry is called besides its name, written by hand.
- Encyclopedia (`interface.encyclopedia`): a feature adds data with `ns:GetFeature("interface", "encyclopedia"):RegisterSource({ ... })` (`modules/interface/encyclopedia/sources.lua`), without touching the window; its kinds, tabs, actions and details pane: `modules/interface/encyclopedia/AGENTS.md`, to read before working there.
- Dungeons: `ns.Dungeons` (`modules/map/dungeons/instances.lua`, its API and files), the dungeons' and raids' data and the map widget, with no toggle (what players call a dungeon: `aliases.lua`, hand-written); the `map.dungeons` feature is only that widget over the world map, inside an instance. The encyclopedia's `dungeon` kind, pages and Dungeons tab are built on it; an instance's `entrances` (QuestieDB's: a zone's map and a place on it) are its record's `spawns`, so its page gets an Entrance section and Show on map like any placed entry. Two things in it are other authors', not ours to relicense:
  - The drawn maps (`media/*.blp`) are Santiago Reyes', used as he allows addons to (`media/CREDITS.txt`): never cropped or retouched, his watermark and his name kept as they are on the pictures.
  - The boss spots on them (`SPOTS` in `tools/dungeons/spots.ts`) are the Forever Dungeon Routes addon's (Checkov23's, GPL-3.0): release them only with its author's agreement.
  - Where the maps and positions come from, and adding a dungeon: the `game-data` skill.
- Equipment a character can't wear for its type (mail on a rogue): `ns.Usability:IsWrongType(itemID)` (`modules/inventory/unusable/usability.lua`), never `C_PlayerInfo.CanUseItem`, which refuses a level not reached alike.
- CVars: only through `ns:CreateCVarOverride(feature)` (`core/cvars.lua`), created at file load: `:Set(name, value)`, and `:Restore()` in `OnDisable`.
- Our own windows that aren't UI panels (editors): `ns:AddMovableWindow(frame)` once built (`core/windows.lua`); `interface.windows` makes them movable while on.
- Quest watches, super tracking, map pins and tracked recipes: change them only inside `ns:ShieldObjectiveTracker(func)` (`core/tracker.lua`): Blizzard's objective tracker handling their events from our code stays tainted for the session. Place the map pin with `ns:PlaceMapPin(mapID, x, y, track)` (`core/tracker.lua`). The tracker's header of a quest (`ns:GetQuestTrackerHeader(questID)`) opens its details untainted when clicked through a secure button of ours.
- Moving items: only through `ns:CreateMover({ Plan, maxMovesPerKey })` (`core/moves.lua`), never ad-hoc pickup sequences. To withdraw exact quantities at the bank, call `Transfers:WithdrawUpTo(totals, onFinished)` (`inventory.transfers`), which works whether or not that feature is on.
- Messages: only for what the player caused (an action, or an automation they turned on, usually behind an `announce` toggle). `ns:Print` (`core/messages.lua`) prints like a game system message (no addon prefix); `ns:Error` shows Blizzard's red error text for a blocked action, `ns:Warning` its yellow notice text. Features never write to chat frames themselves. Hide the game's own errors (`UI_ERROR_MESSAGE`: red text and voice) only through `ns:MuteGameErrors(owner)` / `ns:UnmuteGameErrors(owner)` (or `ns:MuteGameErrorsThisFrame()` for the error of a cast just made), never by unregistering the event on `UIErrorsFrame` yourself.
- Addon messages: but for one the player sends by hand (`map.pin`), send them through `ns:CreateMessagePacer({ HasNext, SendNext })` (`core/pacing.lua`), one per prefix. Check what's received with `ns:IsAnySecret(...)` (`core/addon.lua`) first, chat messages too; `ns:StripChatCodes(text)` gives a chat message as it reads. Tell the player's own messages, which the client gives back, with `ns:IsFromPlayer(sender)`: senders are "First Surname", while `UnitName` gives the surname apart.
- Work over many entries (an index's build, a search) is paced by time, never by a fixed count of steps a frame: `ns:CreateFrameBudget()` (`core/pacing.lua`).
- Saved variables: `feature.db` (account-wide settings, derived from the schema; unknown keys are dropped; moving a feature to another module needs a `MOVED_FEATURES` entry in `core/database.lua`, which moves its stores too; a part that becomes a feature of its own needs a `MovePartToFeature` call in `Migrate`, e.g. `inventory.transfers`), `feature:GetCharacterStore()` (per character) and `feature:GetAccountStore()` (account-wide data one character saves for others to read).

### Settings

`core/settings.lua` builds the Options > AddOns panel from each feature's `settings`; features never call the Settings API (reading a Blizzard setting the way Blizzard's own code does, e.g. `Settings.GetValue("lockActionBars")`, is fine), and the panel is the only place for settings. Its header and its `controls` table document every entry field.

- Entry types: `toggle`, `dropdown`, `slider`, `text`, `multiselect` (a list of related on/off choices instead of a row of toggles) and `binding` (a key of `Bindings.xml`). A new widget type is a new entry in the `controls` table.
- `requires = { otherKey = value }` nests an entry under an earlier one and greys it out unless that setting has that value.
- `needs = "<module>.<feature>"` or `"<module>.<feature>.<key>"`: declare it whenever a setting silently depends on another feature being on (it greys out otherwise, its tooltip saying what it requires); prefer code that works without it (Tracked recipes withdraws with `inventory.transfers` off).
- Also: `action = key` (a button beside a checkbox calling `feature:OnAction(key)`, for options a list of values can't express), `feature:GetStatusText()` (what the feature has to tell about itself now, under its description), `strings` / `optionStrings` (another locale key for an entry's strings), `settings` as a function (a schema built from what other features register).
- Quick setup: the rows on the root settings page setting a few options a new player would decide up front (`ns.QuickSetup.ROWS`, `core/quicksetup.lua`: its header gives the rules, checked at load and by tests).

## Localization

- Every player-facing string exists in `enUS` and `frFR`. Each slice registers its own strings with `ns:RegisterLocale`.
- `ns.L` is filled only at `ADDON_LOADED` (before that every key renders as itself): never read `L` at file load; look strings up when shown or when frames are built.
- Game text (quest objectives, item names) stays in the client's language: parse it by `GetLocale()`.
- Keys: `core.pages.<page>`, `<module>.<feature>.title|description|<key>|<key>.tooltip|<key>.<option>|<key>.<option>.tooltip|<key>.format|<key>.default` (`.format`: a slider's value label, e.g. `"%d yd"`), plus any feature strings under `<module>.<feature>.`.
- Labels truncate past about 30 characters (feature titles without settings included): keep them short, details go in `.tooltip`.
- Write like Blizzard's GlobalStrings and reuse their wording when a game string exists ("Sell All Junk Items", "Clean Up Bags", "Dépôt", "Ranger les sacs"). After adding or changing player-facing strings, review them with the `wording` skill (it fetches the game's own GlobalStrings in both languages).
- One sentence per tooltip when possible. Say what the player gets, never how it works or edge cases they won't notice; don't repeat the label, or what the description already says.
- Never a "·" separator: use parentheses.
- enUS: sentence case everywhere (titles, labels, dropdown options, menu entries); only proper nouns and Blizzard button names keep capitals ("Questie", "Sell All Junk Items"). Tooltips start with a third-person verb ("Shows…"); "When disabled, …" only when not obvious; confirmations "Are you sure you want to…?"; clicks "Alt Left Click", "Right Click"; value lines `Label: %d`.
- frFR: correct accents, sentence case, infinitive labels ("Ouvrir avec les sacs"); tooltips start with a third-person verb ("Affiche…"); "Si cette option est désactivée, …"; confirmations "Voulez-vous vraiment… ?"; clicks "Alt-clic gauche", "clic droit"; typographic apostrophe `’`; a no-break space (U+00A0) before `: ? ! ;` and inside `« »`.
- Plurals: `|4singular:plural;` immediately after the number, with no color code between (`"%d |4item:items;"`). Put every word agreeing with the count inside the token (`"%d |4objet sera conservé:objets seront conservés;"`).

## Lua style

- File-local state. Globals only for: the namespace, saved variables, and names prefixed `ForeverEnhanced` where the game requires one: XML templates (their scripts reach Lua through `ForeverEnhanced`), secure buttons bound to keys by click bindings (`ForeverEnhancedSwapButton<n>`), and windows behaving like Blizzard panels (`RegisterUIPanel`, `UISpecialFrames`; e.g. `ForeverEnhancedSavedBankFrame`). The panel manager does nothing in combat: show or hide such a window directly when `ShowUIPanel` / `HideUIPanel` didn't.
- Key bindings: `Bindings.xml` at the root (the game loads it, the TOC doesn't list it; its comment gives the rules). A binding's body calls a feature method through `ForeverEnhanced`, which does nothing while the feature is off; its name is the global `BINDING_NAME_FOREVERENHANCED_<NAME>`, set by the feature from `L` at `PLAYER_LOGIN` (`modules/map/layers/interface.lua`).
- Dialogs: prefer `StaticPopup_ShowCustomGenericConfirmation` / `StaticPopup_ShowCustomGenericInputBox`; otherwise a `StaticPopupDialogs.FOREVER_ENHANCED_<NAME>` entry (e.g. `inventory/marks/notes.lua`).
- Call functions on the namespace and on feature or component tables with a colon (`ns:Print`, `Locking:IsLocked`), whether or not they use `self`. Dot calls are for plain data records and Blizzard APIs.
- No slash commands. The one exception is TomTom's `/way`, `/wayb`, `/cway` (`modules/map/pin/commands.lua`, which says how they are registered and removed). `/fedebug` belongs to the debug addon, not the addon.
- Never stamp fields onto Blizzard frames: keep per-frame state in a weak-keyed local table.
- Never wrap, replace or replay Blizzard's item-use paths (`ContainerFrameItemButton_*`, their click handlers): it taints item use. Lay our own frames over theirs and undo actions after the fact (e.g. `ClearCursor()`). `C_Container.UseContainerItem` only for an explicit, player-confirmed action with no protected effect (selling at an open merchant: `ns:SellJunk`), never to stand in for a click.
- Don't guard APIs that exist on this client; only nil-check load-on-demand frames (e.g. `AuctionHouseFrame`).

## Tooling

- `bun run format` and `bun run lint` (StyLua): run both before committing. `bun run typecheck`: the TypeScript in `tools/`. `bun run test`: see Tests.
- Debug addon: Forever Enhanced Debug (`debug/`), the maintainer's debugging addon, junctioned into the game as `Interface\AddOns\ForeverEnhancedDebug`, never packaged and always on: it keeps a log of taint, our errors and blocked actions across reloads, which `bun run debug-log` prints. Debug in game, and measure client behavior, with the `debugging` skill. Addon code never references it, except temporary debugging calls that are never committed. When a bug shows Blizzard state tainted by us, add that state to `WATCHES` in `debug/watches.lua`. `tests/run.lua` loads it before the addon, and `tests/debug/debug_test.lua` tests it.
- Generated files are never edited by hand: the Lua files that open with "Generated by" (every `data.lua`, `modules/interface/palette/services.lua`, everything in `encyclopedia/`), the art in `modules/map/seamless/media/` and `modules/map/dungeons/media/*.blp`, `media/icon.tga`, `tools/icon/logo.png`, and Wowhead's data, a committed dataset (`tools/data/wowhead/`, committed with the files regenerated from it). Regenerate them, and measure `modules/combat/dots/measured.lua`, with the `game-data` skill. Read Wowhead's pages only when the user asks: look in the dataset first.
- `bun run release` is the maintainer's: never run it unasked.

## Tests

`bun run test` runs `tests/run.lua` (Lua 5.2+ CLI; addon code stays 5.1). Each test boots a fresh fake client (`tests/wow.lua`, which loads `tests/client/`), loads the addon in TOC order, logs in, and runs once per locale.

- Add tests to the feature's `tests/<module>/<feature>_test.lua`, or `tests/<module>/<feature>/<part>_test.lua` once it has several (core's: `tests/core/<file>_test.lua`; a new file goes in `TEST_FILES` in `run.lua`), with `test(name, function(world) ... end)`, `expect` and `equal`. Test files see the fake client's globals (`C_Container`, `MerchantFrame`, ...).
- Drive and inspect the client through `world` (`world:AltClick(slot)`, `world:Fire(event)`, `world:Elapse(seconds)`, `world:Bag()`, ...). Extend the fake client when a feature uses an API it lacks, in the `tests/client/<area>.lua` of that area: `tests/wow.lua`'s header lists the files and the rules they share helpers by. Each file's header says what it models: chat windows and their filters (`chat.lua`, `world:ReceiveChat`), the clicks and key presses some calls only run from (`input.lua`, `world:PressKey`, `world:ClickMenuEntry`), `Bindings.xml` (`input.lua`), the clock paced work reads (`core.lua`: a test waiting for such work steps frames, `world:NextFrame()`).
- Compare player-facing text through `world.L[...]`, never literal strings.
- The fake client models behaviors measured in game (e.g. a sort lands in one `BAG_UPDATE_DELAYED`, slots unlock before positions update). Keep it faithful, and tell the user what to check in game when a change depends on client behavior.

## Packaging

The BigWigs packager builds the zip from `.pkgmeta`: add new dev-only files or folders to its ignore list (a nested `AGENTS.md` too). CI (`.github/workflows/ci.yml`) runs lint, tests and typecheck, and releases on `v*` tags.

## Commits and docs

- Conventional commits. Types: `feat`, `perf`, `fix`, `refactor`, `chore` only. Scope: the module name, or `core`. The subject describes the behavior change, not the implementation.
- Never edit `README.md` (the maintainer writes it).
- Where notes go: this file is read in full at every task, so it only takes what any task may need, a rule an agent would break without being told or a line naming a service and its file. An API's fields, a feature's design and client behavior measured in game go in the header of the file they are about; what is true of a whole directory, in an `AGENTS.md` there (`modules/combat/AGENTS.md`); a procedure, in a skill (`.claude/skills/`).
