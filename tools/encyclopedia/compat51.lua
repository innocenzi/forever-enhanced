-- Runs a Lua 5.1 script (QuestieDB's offline export) on Lua 5.2+: the Lua 5.1 globals
-- it uses, and the version it checks for. On Lua 5.1 or LuaJIT it only runs the script.
--   lua compat51.lua <script> [args...]

local script = assert(arg[1], "usage: lua compat51.lua <script> [args...]")

if _VERSION ~= "Lua 5.1" then
    _VERSION = "Lua 5.1"
    loadstring = loadstring or load
    unpack = unpack or table.unpack
    table.getn = table.getn or function(t)
        return #t
    end
    math.mod = math.mod or math.fmod

    -- A function's environment is its _ENV upvalue (absent when it reads no global).
    local function envIndex(fn)
        local i = 1
        while true do
            local name = debug.getupvalue(fn, i)
            if name == "_ENV" then
                return i
            elseif not name then
                return nil
            end
            i = i + 1
        end
    end

    function setfenv(fn, env)
        local i = envIndex(fn)
        if i then
            debug.upvaluejoin(fn, i, function()
                return env
            end, 1)
        end
        return fn
    end

    function getfenv(fn)
        local i = type(fn) == "function" and envIndex(fn)
        if i then
            local _, env = debug.getupvalue(fn, i)
            return env
        end
        return _G
    end
end

local rest = { [0] = script }
for i = 2, #arg do
    rest[#rest + 1] = arg[i]
end
arg = rest
dofile(script)
