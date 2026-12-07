-- Forever Enhanced Debug: the maintainer's debugging addon, junctioned into the
-- game as Interface\AddOns\ForeverEnhancedDebug and never packaged (.pkgmeta).
-- See "Debug addon" in AGENTS.md.
--
-- It loads first (## OptionalDeps: ForeverEnhancedDebug in the addon's TOC)
-- and is always on: it logs incidents (taint of the Blizzard state in
-- watches.lua's WATCHES, the addon's errors through BugGrabber, anyone's
-- blocked actions and the blocked message's stack) with their stack, context
-- and the events just before, in chat only after /fedebug chat. The log is
-- kept across reloads and sessions (log.lua), and exported as text for
-- `bun run debug-log` (tools/debuglog.ts, which finds the game folder
-- through WOW_FOREVER_DIR in a gitignored .env). When a bug shows Blizzard
-- state tainted by the addon, add that state to WATCHES.
--
-- It only reads Blizzard tables and post-hooks them, never writes them.
-- Unlike the addon, it has a slash command, English-only text, a
-- ForeverEnhancedDebug global and writes to chat. Addon code never
-- references it, except temporary debugging calls (api.lua's) that are never
-- committed. tests/run.lua loads it before the addon, and
-- tests/debug/debug_test.lua tests it.
--
-- Files, in load order:
--   init.lua       the namespace (also _G.ForeverEnhancedDebug), shared helpers
--   serialize.lua  values to text
--   log.lua        the log, kept across reloads and sessions
--   api.lua        Log / Events / Hook / Stack, for temporary debugging calls
--   recorder.lua   the last events, dumped with each incident
--   incidents.lua  what went wrong because of the addon: logged with context
--   watches.lua    taint of the Blizzard state our features touch
--   errors.lua     our errors (through BugGrabber) and blocked actions
--   window.lua     /fedebug
--   probe.lua      temporary probes (debugging skill), empty when committed

local _, ns = ...

_G.ForeverEnhancedDebug = ns

-- The addon under watch: its folder name, which the game names in taint
-- messages and blocked actions.
ns.ADDON = "ForeverEnhanced"

function ns:Print(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Forever Enhanced Debug|r: " .. text)
end
