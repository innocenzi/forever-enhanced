-- The fake client's taint: secure hooks, issecurevariable, secure boundaries (whose code is running).
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...

-- hooksecurefunc([tbl,] name, hook): a global function when no table is given.
-- secureHookOriginals[wrapper]: the function a secure hook wrapped (fake only: for
-- world:BlizzardMapWrites to tell a post-hook from a replacement).
local secureHookOriginals = setmetatable({}, { __mode = "k" })

function hooksecurefunc(tbl, name, hook)
    if type(tbl) == "string" then
        tbl, name, hook = _G, tbl, name
    end
    local original = tbl[name]
    local function wrapper(...)
        local result = original(...)
        hook(...)
        return result
    end
    secureHookOriginals[wrapper] = original
    tbl[name] = wrapper
end

-- What the debug addon (debug/) reads: taint, stacks, build, zone, dates.
-- world:Taint(tbl, key, addon) marks a field as written by an addon's (tainted)
-- code, as issecurevariable then reports it. Nothing taints by itself.
world.taint = setmetatable({}, { __mode = "k" })

function issecurevariable(tbl, key)
    if type(tbl) == "string" then
        tbl, key = _G, tbl
    end
    local addon = world.taint[tbl] and world.taint[tbl][key]
    if addon then
        return false, addon
    end
    return true, nil
end

function world:Taint(tbl, key, addon)
    self.taint[tbl] = self.taint[tbl] or {}
    self.taint[tbl][key] = addon or "ForeverEnhanced"
end

function debugstack()
    return "[fake stack]\n"
end

local secureBoundaries = {}

-- The caller's depth from the stack's bottom (1).
local function StackDepth()
    local levels = 1
    while debug.getinfo(levels + 1, "") do
        levels = levels + 1
    end
    return levels - 1
end

local function IsAddonSource(source)
    return source:sub(1, 6) == "@core/" or source:sub(1, 9) == "@modules/"
end

local function AddonCodeAboveBoundary()
    local boundary = secureBoundaries[#secureBoundaries] or 0
    -- (this function sits at `depth` from the stack's bottom, the one at level L at
    -- depth - L + 1)
    local depth = StackDepth()
    local level = 2
    while depth - level + 1 > boundary do
        local info = debug.getinfo(level, "S")
        if not info then
            return false
        end
        if IsAddonSource(info.source) then
            return true
        end
        level = level + 1
    end
    return false
end

-- Runs func(...) as Blizzard's secure code: addon code below doesn't own its writes.
local function RunSecurely(func, ...)
    table.insert(secureBoundaries, StackDepth())
    local ok, err = xpcall(func, debug.traceback, ...)
    table.remove(secureBoundaries)
    if not ok then
        error(err, 0)
    end
end

client.secureHookOriginals = secureHookOriginals
client.AddonCodeAboveBoundary = AddonCodeAboveBoundary
client.RunSecurely = RunSecurely
