-- Search in the command palette (part "palette"): text starting with "?"
-- ("?vancleef") lists the encyclopedia's best entries for the rest instead of
-- commands, each named with its kind (a quest of the other faction only
-- after its crest); Enter opens the window on it. Without
-- it the palette lists commands only, its empty text saying the prefix. The
-- search index starts building once "?" is typed, the palette saying it's
-- loading until it's built.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local PREFIX = "?"
local MAX_ENTRIES = 30
-- A faction's crest before a quest's kind, in pixels.
local CREST_SIZE = 14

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
                local label = Encyclopedia.Kinds:GetName(entry.kind)
                -- A quest of the other faction only bears its crest.
                local other = Encyclopedia.Describe:GetOtherFaction(record)
                if other then
                    label = Encyclopedia.Describe:GetFactionMarkup(other, CREST_SIZE) .. " " .. label
                end
                table.insert(found, {
                    id = entry.kind .. "." .. entry.id,
                    title = record.name,
                    label = label,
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
