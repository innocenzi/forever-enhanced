-- Test runner: `bun run test` (or `lua tests/run.lua` from the repo root).
-- Needs a Lua 5.2+ CLI for per-test environments; the addon code itself stays Lua 5.1.
--
-- Every test runs on a fresh fake client (tests/wow.lua, loading tests/client/) with the addon loaded
-- in TOC order and the player logged in, once per supported locale.

-- The game's table.insert refuses a nil value where this Lua accepts it.
local insert = table.insert
function table.insert(list, ...)
    if select("#", ...) == 1 and (...) == nil then
        error("wrong number of arguments to 'insert'", 2)
    end
    return insert(list, ...)
end

local LOCALES = { "enUS", "frFR" }
-- Core's, then each module's in the TOC's order (tests/<module>/<feature>_test.lua,
-- or tests/<module>/<feature>/<part>_test.lua), then the debug addon's.
local TEST_FILES = {
    "tests/core/addon_test.lua",
    "tests/core/settings_test.lua",
    "tests/core/itembuttons_test.lua",

    "tests/inventory/locking/locking_test.lua",
    "tests/inventory/locking/sorting_test.lua",
    "tests/inventory/stacks_test.lua",
    "tests/inventory/unusable_test.lua",
    "tests/inventory/upgrades_test.lua",
    "tests/inventory/slots_test.lua",
    "tests/inventory/bank_test.lua",
    "tests/inventory/transfers_test.lua",
    "tests/inventory/merchant/merchant_test.lua",
    "tests/inventory/merchant/search_test.lua",
    "tests/inventory/marks/marks_test.lua",
    "tests/inventory/marks/junk_test.lua",
    "tests/inventory/marks/notes_test.lua",
    "tests/inventory/auction_test.lua",
    "tests/inventory/cheapest_test.lua",
    "tests/inventory/crates_test.lua",
    "tests/inventory/food_test.lua",

    "tests/quests/helpers/sparkles_test.lua",
    "tests/quests/helpers/objectives_test.lua",
    "tests/quests/helpers/leftovers_test.lua",
    "tests/quests/helpers/announcements_test.lua",
    "tests/quests/tracking_test.lua",
    "tests/quests/announce_test.lua",

    "tests/professions/reagents_test.lua",
    "tests/professions/skillups_test.lua",
    "tests/professions/plans_test.lua",
    "tests/professions/fishing_test.lua",
    "tests/professions/tracking_test.lua",

    "tests/combat/ranks_test.lua",
    "tests/combat/range_test.lua",
    "tests/combat/players_test.lua",
    "tests/combat/combopoints_test.lua",
    "tests/combat/dots_test.lua",
    "tests/combat/swaps_test.lua",
    "tests/combat/errors_test.lua",
    "tests/combat/targeting_test.lua",

    "tests/chat/spam_test.lua",
    "tests/chat/links_test.lua",

    "tests/interface/windows_test.lua",
    "tests/interface/glow_test.lua",
    "tests/interface/macros/buttons_test.lua",
    "tests/interface/macros/search_test.lua",
    "tests/interface/macros/labels_test.lua",
    "tests/interface/palette_test.lua",
    "tests/interface/encyclopedia/encyclopedia_test.lua",
    "tests/interface/encyclopedia/quests_test.lua",
    "tests/interface/encyclopedia/dungeons_test.lua",
    "tests/interface/encyclopedia/pets_test.lua",
    "tests/interface/petexp_test.lua",

    "tests/map/levels_test.lua",
    "tests/map/seamless_test.lua",
    "tests/map/pin/arrival_test.lua",
    "tests/map/pin/commands_test.lua",
    "tests/map/exploration_test.lua",
    "tests/map/dungeons_test.lua",
    "tests/map/friends_test.lua",
    "tests/map/layers_test.lua",

    "tests/debug/debug_test.lua",
}

local function ReadAddonFiles(toc, folder)
    local files = {}
    for line in io.lines(toc) do
        local path = line:match("^%s*([^#].-%.lua)%s*$")
        if path then
            table.insert(files, folder .. (path:gsub("\\", "/")))
        end
    end
    return files
end

local ADDON_FILES = ReadAddonFiles("ForeverEnhanced.toc", "")
-- The key bindings the game loads from the addon's root (not listed in the TOC).
local BINDINGS = assert(io.open("Bindings.xml")):read("a")
-- The debug addon (debug/), loaded first like in the maintainer's game (OptionalDeps).
local DEBUG_FILES = ReadAddonFiles("debug/ForeverEnhancedDebug.toc", "debug/")
-- The encyclopedia's data (encyclopedia/), loaded on demand (C_AddOns.LoadAddOn).
local ENCYCLOPEDIA_FILES = ReadAddonFiles("encyclopedia/ForeverEnhancedEncyclopedia.toc", "encyclopedia/")

-- Each file is compiled once, and its chunk loaded again into every test's
-- environment: parsing the addon for each test was most of a run. The chunk
-- keeps its debug information, so errors name the file and line as before.
local compiled = {}

local function Run(path, env, ...)
    local chunk = compiled[path]
    if not chunk then
        chunk = string.dump(assert(loadfile(path)))
        compiled[path] = chunk
    end
    return assert(load(chunk, "@" .. path, "b", env))(...)
end

-- A fresh fake client with the addon loaded and the player logged in.
-- `options.savedVariables(locale)` and `options.characterSavedVariables(locale)`
-- return the account and character saved tables the client loads before ADDON_LOADED;
-- `options.before(world)` sets the client up before the addon loads (a player
-- logging in as a ghost).
local function Boot(locale, options)
    local env = setmetatable({ TEST_LOCALE = locale }, { __index = _G })
    env._G = env

    -- tests/wow.lua loads the fake client's files (tests/client/) through this.
    local world = Run("tests/wow.lua", env, function(path, ...)
        return Run(path, env, ...)
    end)
    local debugNs = {}
    for _, path in ipairs(DEBUG_FILES) do
        Run(path, env, "ForeverEnhancedDebug", debugNs)
    end
    if options and options.debugSavedVariables then
        env.ForeverEnhancedDebugDB = options.debugSavedVariables(locale)
    end
    world:Fire("ADDON_LOADED", "ForeverEnhancedDebug")

    local ns = {}
    for _, path in ipairs(ADDON_FILES) do
        Run(path, env, "ForeverEnhanced", ns)
    end
    world.addOnLoaders.ForeverEnhancedEncyclopedia = function()
        for _, path in ipairs(ENCYCLOPEDIA_FILES) do
            Run(path, env, "ForeverEnhancedEncyclopedia", {})
        end
    end
    for name, body in BINDINGS:gmatch('<Binding name="([%w_]+)"[^>]*>(.-)</Binding>') do
        world.bindingCommands[name] = assert(load(body, "Bindings.xml:" .. name, "t", env))
    end
    if options and options.savedVariables then
        env.ForeverEnhancedDB = options.savedVariables(locale)
    end
    if options and options.characterSavedVariables then
        env.ForeverEnhancedCharacterDB = options.characterSavedVariables(locale)
    end
    if options and options.before then
        options.before(world)
    end
    world:Fire("ADDON_LOADED", "ForeverEnhanced")
    world:Fire("PLAYER_LOGIN")

    world.ns = ns
    world.debug = debugNs
    world.L = ns.L
    world.env = env
    return world
end

-- Assertions available to test files.
local assertions = {}

function assertions.expect(condition, message)
    if not condition then
        error(message, 2)
    end
end

function assertions.equal(actual, expected, message)
    if actual ~= expected then
        error(("%s: expected %s, got %s"):format(message, tostring(expected), tostring(actual)), 2)
    end
end

local tests = {}

-- Test files see the globals of the client the current test runs on
-- (C_Container, MerchantFrame, ...), so they read like addon code.
local currentClientEnv

local function LoadTests(path)
    local env = setmetatable({}, {
        __index = function(_, key)
            return (currentClientEnv or _G)[key]
        end,
    })
    for name, func in pairs(assertions) do
        env[name] = func
    end
    -- options: { savedVariables = function(locale) return ForeverEnhancedDB end,
    --            characterSavedVariables = function(locale) return ForeverEnhancedCharacterDB end,
    --            debugSavedVariables = function(locale) return ForeverEnhancedDebugDB end,
    --            before = function(world) end }
    function env.test(name, func, options)
        table.insert(tests, { file = path, name = name, func = func, options = options })
    end
    Run(path, env)
end

for _, path in ipairs(TEST_FILES) do
    LoadTests(path)
end

-- TEST_FILTER (environment): only the tests whose file or name holds it.
local filter = os.getenv("TEST_FILTER")
if filter and filter ~= "" then
    local kept = {}
    for _, case in ipairs(tests) do
        if case.file:find(filter, 1, true) or case.name:find(filter, 1, true) then
            table.insert(kept, case)
        end
    end
    tests = kept
end

local passed, failed = 0, 0
for _, locale in ipairs(LOCALES) do
    for _, case in ipairs(tests) do
        local ok, err = pcall(function()
            local world = Boot(locale, case.options)
            currentClientEnv = world.env
            case.func(world)
        end)
        currentClientEnv = nil
        if ok then
            passed = passed + 1
        else
            failed = failed + 1
            print(("FAIL [%s] %s > %s\n     %s"):format(locale, case.file, case.name, tostring(err)))
        end
    end
end

print(("%d passed, %d failed (%d tests x %d locales)"):format(passed, failed, #tests, #LOCALES))
os.exit(failed == 0 and 0 or 1)
