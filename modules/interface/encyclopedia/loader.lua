-- Client data that loads on demand, for the details pane's blocks: an item's
-- (itemblock.lua), a spell's (spellblock.lua). A block drawing an entry whose
-- data hasn't loaded says so, and its data is asked for; once it loads (its
-- *_DATA_LOAD_RESULT), the entry's record is merged again (the client names
-- an item then) and drawn again, in the details and the results. An entry
-- whose data fails to load is asked for once: it is drawn without it.
--
-- A page listing entries of which our database lacks what the client knows (a
-- dungeon's drops, their quality) asks for them all (Load), nothing said
-- meanwhile: each one's record is merged again as it loads, and the page drawn
-- again, once a frame, while it is still the one shown.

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

-- Asks for the data of those of `ids` that haven't loaded, for the page the
-- details show: drawn again as they load.
function LoaderMixin:Load(ids)
    local shown = Encyclopedia.Details:GetShown()
    self.page = shown and { kind = shown.kind, id = shown.id } or nil
    for _, id in ipairs(ids) do
        if not self.IsCached(id) and not self.failed[id] and not self.listed[id] then
            self.listed[id] = true
            self.Request(id)
        end
    end
    if next(self.listed) then
        self.listener:Start()
    end
end

-- The page that listed entries now loaded is drawn again, if still shown: once
-- a frame, as a list's entries load one after the other.
function LoaderMixin:QueueRedraw()
    if self.queued then
        return
    end
    self.queued = true
    C_Timer.After(0, function()
        self.queued = false
        local page, shown = self.page, Encyclopedia.Details:GetShown()
        if page and shown and shown.kind == page.kind and shown.id == page.id then
            Encyclopedia.Details:Redraw()
        end
    end)
end

function LoaderMixin:OnLoaded(id, success)
    local waited, listed = id == self.waiting, self.listed[id]
    if not waited and not listed then
        return
    end
    self.listed[id] = nil
    if waited then
        self.waiting = nil
    end
    if not self.waiting and not next(self.listed) then
        self.listener:Stop()
    end
    if not success then
        self.failed[id] = true
    end
    local kind = self.kind
    Encyclopedia.Sources:Forget(kind, id)
    if waited then
        local shown = Encyclopedia.Details:GetShown()
        if shown and shown.kind == kind and shown.id == id then
            Encyclopedia.Details:Show(shown.kind, shown.id, shown.ids)
        end
        Encyclopedia.Window:Redraw(kind, id)
    end
    if listed then
        self:QueueRedraw()
    end
end

-- A loader of the data of entries of `kind`: IsCached(id), Request(id), and
-- `event`, the answer to Request (id, success).
function Loader:Create(kind, event, IsCached, Request)
    local loader = Mixin({ kind = kind, IsCached = IsCached, Request = Request, failed = {}, listed = {} }, LoaderMixin)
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
        loader.page = nil
        wipe(loader.listed)
        wipe(loader.failed)
        loader.listener:Stop()
    end
end
