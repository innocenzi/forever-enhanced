-- Search in the command palette (part "palette"): text starting with "?"
-- ("?vancleef") lists the encyclopedia's best entries for the rest instead of
-- commands, each named with its kind (a quest of the other faction only:
-- "Horde quest"); Enter opens the window on it. Without
-- it the palette lists commands only, its empty text saying the prefix. The
-- search index starts building once "?" is typed, the palette saying it's
-- loading until it's built.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local PREFIX = "?"
local MAX_ENTRIES = 30

ns:AddCommandProvider(Encyclopedia, {
    id = "entries",
    prefix = PREFIX,
    part = "palette",
    Prepare = function()
        Encyclopedia.Index:Build()
    end,
    Search = function(text)
        if not Encyclopedia.Index:IsReady() then
            return nil
        end
        local found = {}
        local entries = Encyclopedia.Index:Search(text)
        for index = 1, math.min(#entries, MAX_ENTRIES) do
            local entry = entries[index]
            local record = Encyclopedia.Sources:Get(entry.kind, entry.id)
            if record and record.name then
                -- A quest of the other faction only says whose it is.
                local other = Encyclopedia.Describe:GetOtherFaction(record) and record.side
                table.insert(found, {
                    id = entry.kind .. "." .. entry.id,
                    title = record.name,
                    label = other and L["interface.encyclopedia.otherFactionQuest." .. other]
                        or Encyclopedia.Kinds:GetName(entry.kind),
                    run = function()
                        Encyclopedia:Open(entry.kind, entry.id, entry.ids)
                    end,
                })
            end
        end
        return found
    end,
})

Encyclopedia.Index:OnReady(function()
    if Encyclopedia:IsPartActive("palette") then
        ns:RefreshCommandProviders()
    end
end)
