-- Namespace, module/feature registry and feature lifecycle.
--
-- A module groups the code of related features (modules/<module>/) and
-- namespaces their saved variables and locale keys; its order is the order
-- their features are enabled in. Each feature names the settings page it shows
-- on (core/pages.lua), whatever its module.
-- A feature is a self-contained vertical slice. It is active only when the
-- addon is ready and the feature is enabled.
-- Core calls feature:OnEnable() / feature:OnDisable() on every transition.

local addonName, ns = ...

_G.ForeverEnhanced = ns

ns.title = C_AddOns.GetAddOnMetadata(addonName, "Title")

-- The header of the addon's key bindings (Bindings.xml), a global the game reads.
_G.BINDING_HEADER_FOREVERENHANCED = ns.title

local modules = {}
local sortedModules = {}

-- Settings pages, in ns.PAGES order: { id, sortedFeatures }.
local sortedPages = {}
local pagesById = {}
for _, id in ipairs(ns.PAGES) do
    local page = { id = id, sortedFeatures = {} }
    pagesById[id] = page
    table.insert(sortedPages, page)
end

local function ByOrder(a, b)
    if a.order ~= b.order then
        return a.order < b.order
    end
    return a.id < b.id
end

local function NoOp() end

local FeatureMixin = {
    OnEnable = NoOp,
    OnDisable = NoOp,
    OnSettingChanged = NoOp,
    -- OnAction(key): the button of the feature's `action` (or of a toggle setting's) was
    -- clicked in the settings panel.
    OnAction = NoOp,
    -- GetStatusText() (optional, unset here): a line ending the tooltip of the
    -- feature's checkbox in the settings panel while it is active, or nil.
}

function FeatureMixin:IsActive()
    return self.active
end

function FeatureMixin:GetSetting(key)
    return self.db[key]
end

-- A part of the feature behind one of its toggle settings: `part:Enable()`
-- runs once the feature is active with toggle `key` on, `part:Disable()` once
-- either goes off. Call it for each part from OnEnable, OnDisable and
-- OnSettingChanged.
function FeatureMixin:SyncPart(key, part)
    local active = self.active and self.db[key] == true
    if active == self:IsPartActive(key) then
        return
    end
    self.activeParts[key] = active
    if active then
        part:Enable()
    else
        part:Disable()
    end
end

-- Whether the part behind toggle `key` runs: hooks and handlers of a part
-- check this instead of IsActive().
function FeatureMixin:IsPartActive(key)
    return self.activeParts[key] == true
end

-- Whether a handler registered in core runs: the feature is active, or for the
-- handler of a part (its `part` field, the part's toggle key), the part is.
function FeatureMixin:IsHandlerActive(part)
    if part then
        return self:IsPartActive(part)
    end
    return self.active == true
end

-- "<module>.<feature>", or "<module>.<feature>.<suffix>": the locale keys of
-- the feature and of its settings.
function FeatureMixin:GetLocaleKey(suffix)
    local key = self.module.id .. "." .. self.id
    return suffix and key .. "." .. suffix or key
end

-- Per-character saved table owned by this feature.
function FeatureMixin:GetCharacterStore()
    return ns.Database:GetCharacterStore(self)
end

-- Account-wide saved table owned by this feature, readable from every character.
function FeatureMixin:GetAccountStore()
    return ns.Database:GetAccountStore(self)
end

function ns:RegisterModule(id, definition)
    assert(not modules[id], "module already registered: " .. id)

    local module = {
        id = id,
        order = definition and definition.order or math.huge,
        features = {},
        sortedFeatures = {},
    }
    modules[id] = module
    table.insert(sortedModules, module)
    table.sort(sortedModules, ByOrder)
    return module
end

-- `definition` becomes the feature object:
-- { page (an id of ns.PAGES), order (its place on that page, unique there),
--   enabledByDefault (true when omitted), settings = { schema entries },
--   action = key (a button beside the feature's checkbox, see OnAction) }.
-- `settings` may be a function returning the entries instead, called once
-- every file has loaded (ns:ResolveSettings), for a schema made from what
-- other features register (the palette's plugins).
-- A feature may define feature:GetStatusText(): what it has to tell about
-- itself now, a line or nil, read each time its checkbox's tooltip shows in
-- the settings panel and added under its description while it is on
-- (chat.spam: "Messages hidden this session: 12").
function ns:RegisterFeature(moduleId, id, definition)
    local module = assert(modules[moduleId], "unknown module: " .. moduleId)
    local name = moduleId .. "." .. id
    assert(not module.features[id], "feature already registered: " .. name)
    local page = assert(pagesById[definition.page], "unknown page for " .. name .. ": " .. tostring(definition.page))
    assert(definition.order, "no order for " .. name)
    for _, other in ipairs(page.sortedFeatures) do
        assert(other.order ~= definition.order, "order already taken on page " .. page.id .. ": " .. name)
    end

    local feature = Mixin(definition, FeatureMixin)
    feature.id = id
    feature.module = module
    feature.page = page
    feature.enabledByDefault = feature.enabledByDefault ~= false
    if type(feature.settings) == "function" then
        feature.BuildSettings = feature.settings
        feature.settings = {}
    end
    feature.settings = feature.settings or {}
    feature.active = false
    feature.activeParts = {}

    module.features[id] = feature
    table.insert(module.sortedFeatures, feature)
    table.sort(module.sortedFeatures, ByOrder)
    table.insert(page.sortedFeatures, feature)
    table.sort(page.sortedFeatures, ByOrder)
    return feature
end

-- The feature `<moduleId>.<id>`; errors when it isn't registered yet, so a
-- file looking up a feature that loads after it fails at load, naming it.
function ns:GetFeature(moduleId, id)
    local module = modules[moduleId]
    local feature = module and module.features[id]
    if not feature then
        local message = "unknown feature: %s.%s (not registered yet: check the TOC order)"
        error(message:format(tostring(moduleId), tostring(id)), 2)
    end
    return feature
end

function ns:EnumerateModules()
    return ipairs(sortedModules)
end

function ns:EnumeratePages()
    return ipairs(sortedPages)
end

-- Builds the schemas given as functions, before the saved variables apply.
function ns:ResolveSettings()
    for _, module in ipairs(sortedModules) do
        for _, feature in ipairs(module.sortedFeatures) do
            if feature.BuildSettings then
                feature.settings = feature:BuildSettings()
            end
        end
    end
end

local function ShouldBeActive(feature)
    return ns.ready and feature.db.enabled
end

function ns:RefreshFeature(feature)
    local active = ShouldBeActive(feature) == true
    if active == feature.active then
        return
    end

    feature.active = active
    if active then
        feature:OnEnable()
    else
        feature:OnDisable()
    end
end

-- A feature failing to enable reports its error without keeping the next ones off.
function ns:RefreshAll()
    for _, module in ipairs(sortedModules) do
        for _, feature in ipairs(module.sortedFeatures) do
            securecallfunction(self.RefreshFeature, self, feature)
        end
    end
end

-- hooksecurefunc([tbl,] name, hook), with the hook's errors reported instead
-- of thrown: thrown from a post-hook, they would abort the Blizzard code that
-- called the hooked function (a bag update, ShowUIPanel...). Every hook on a
-- Blizzard function goes through here.
function ns:HookSecureFunc(tbl, name, hook)
    if type(tbl) == "string" then
        local globalName, globalHook = tbl, name
        hooksecurefunc(globalName, function(...)
            securecallfunction(globalHook, ...)
        end)
        return
    end
    hooksecurefunc(tbl, name, function(...)
        securecallfunction(hook, ...)
    end)
end

-- Whether any of the values is secret: check what events carry (chat and addon
-- messages) before comparing or parsing it.
function ns:IsAnySecret(...)
    for index = 1, select("#", ...) do
        if issecretvalue((select(index, ...))) then
            return true
        end
    end
    return false
end

-- The NPC ID in a creature's GUID (Creature-0-<server>-<map>-<zoneUID>-<npc>-<spawn>,
-- Vehicle- the same), nil for any other GUID, nil, or a secret one (unit GUIDs
-- in instances).
function ns:GetNPCID(guid)
    if guid == nil or issecretvalue(guid) then
        return nil
    end
    local kind, _, _, _, _, npcID = strsplit("-", guid)
    return (kind == "Creature" or kind == "Vehicle") and tonumber(npcID) or nil
end

-- Whether a chat or addon message's sender ("First Surname", with "-Realm" for
-- addon messages) is the player: the client gives the player's own group
-- messages back too. UnitName gives the surname apart.
function ns:IsFromPlayer(sender)
    local name, surname = UnitName("player")
    if self:IsAnySecret(sender, name, surname) then
        return false
    end
    if surname and surname ~= "" then
        name = name .. " " .. surname
    end
    return (sender:match("^([^%-]+)") or sender) == name
end

-- A chat message's text without color, link and texture codes: a link is left
-- as its bare name, without its brackets, as chat bubbles show it.
function ns:StripChatCodes(text)
    return (
        text:gsub("|H.-|h%[(.-)%]|h", "%1")
            :gsub("|H.-|h", "")
            :gsub("|h", "")
            :gsub("|c%x%x%x%x%x%x%x%x", "")
            :gsub("|r", "")
            :gsub("|T.-|t", "")
    )
end

local bootListener = ns:CreateEventListener({
    ADDON_LOADED = function(listener, loadedName)
        if loadedName ~= addonName then
            return
        end
        listener:Unregister("ADDON_LOADED")
        ns:ResolveSettings()
        ns.Database:Initialize()
        ns.SettingsPanel:Build()
    end,
    PLAYER_LOGIN = function(listener)
        listener:Unregister("PLAYER_LOGIN")
        ns.ready = true
        ns:RefreshAll()
        ns:RestoreLeftoverCVars()
    end,
})
bootListener:Start()
