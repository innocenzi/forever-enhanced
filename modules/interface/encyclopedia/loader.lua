-- Client data that loads on demand, for the details pane's blocks: an item's
-- (itemblock.lua), a spell's (spellblock.lua). A block drawing an entry whose
-- data hasn't loaded says so, and its data is asked for; once it loads (its
-- *_DATA_LOAD_RESULT), the entry's record is merged again (the client names
-- an item then) and drawn again, in the details and the results. An entry
-- whose data fails to load is asked for once: it is drawn without it.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Loader = {}
Encyclopedia.Loader = Loader

local loaders = {}

local LoaderMixin = {}

-- Whether the block waits for `id`'s data: then the loading text is drawn
-- and the data asked for. False once it is cached, or failed to load.
function LoaderMixin:Wait(layout, id)
    if self.IsCached(id) or self.failed[id] then
        return false
    end
    self.waiting = id
    self.listener:Start()
    self.Request(id)
    layout:Text(L["interface.encyclopedia.loading"], "GameFontDisable")
    return true
end

function LoaderMixin:OnLoaded(id, success)
    if id ~= self.waiting then
        return
    end
    self.waiting = nil
    self.listener:Stop()
    if not success then
        self.failed[id] = true
    end
    local kind = self.kind
    Encyclopedia.Sources:Forget(kind, id)
    local shown = Encyclopedia.Details:GetShown()
    if shown and shown.kind == kind and shown.id == id then
        Encyclopedia.Details:Show(shown.kind, shown.id, shown.ids)
    end
    Encyclopedia.Window:RedrawEntry(kind, id)
end

-- A loader of the data of entries of `kind`: IsCached(id), Request(id), and
-- `event`, the answer to Request (id, success).
function Loader:Create(kind, event, IsCached, Request)
    local loader = Mixin({ kind = kind, IsCached = IsCached, Request = Request, failed = {} }, LoaderMixin)
    loader.listener = ns:CreateEventListener({
        [event] = function(_, id, success)
            loader:OnLoaded(id, success)
        end,
    })
    table.insert(loaders, loader)
    return loader
end

-- The feature went off: nothing waited for, failures forgotten.
function Loader:Stop()
    for _, loader in ipairs(loaders) do
        loader.waiting = nil
        wipe(loader.failed)
        loader.listener:Stop()
    end
end
