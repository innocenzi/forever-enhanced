-- Our own windows that aren't UI panels (the editors): recorded by any
-- feature once it builds one, whether or not interface.windows is on, which
-- makes them movable like the panels while it is (its tracking.lua).
--
-- ns:AddMovableWindow(frame)     records the window: a named frame (its
--                                position is saved by name), with a title bar
--                                or a strip along its top to drag; once.
-- ns:EnumerateMovableWindows()   the recorded windows, in the order added.
-- ns:OnMovableWindowAdded(callback)
--                                callback(frame) for each window recorded
--                                from then on.

local _, ns = ...

local windows = {}
local recorded = {}
local addedCallbacks = {}

function ns:AddMovableWindow(frame)
    assert(frame:GetName(), "a movable window needs a name")
    if recorded[frame] then
        return
    end
    recorded[frame] = true
    table.insert(windows, frame)
    for _, callback in ipairs(addedCallbacks) do
        securecallfunction(callback, frame)
    end
end

function ns:EnumerateMovableWindows()
    return ipairs(windows)
end

function ns:OnMovableWindowAdded(callback)
    table.insert(addedCallbacks, callback)
end
