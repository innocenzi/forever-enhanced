-- A dungeon's page, above its quests and its bosses with their loot (details.lua): its
-- map, map.dungeons' widget
-- (its floors' dropdown, its bosses as pins, each drawn as the boss's own icon), as wide
-- as the pane. A pin's click follows the link to the boss. Nothing for a dungeon
-- without a map.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local Page = {}
Encyclopedia.DungeonPage = Page

-- (map.dungeons loads after this file: asked for when used)
local function Dungeons()
    return ns:GetFeature("map", "dungeons")
end

-- The row's view (a row is pooled: one view each), and the link opener of the draw.
local views = setmetatable({}, { __mode = "k" })
local open
-- The floor last looked at of each dungeon, for the session.
local floors = {}

local function CreateRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    local view = Dungeons():CreateView(row, {
        OnFloorChanged = function(instanceID, floor)
            floors[instanceID] = floor
        end,
        OnBossClick = function(boss)
            open("npc", boss.npcs[1])
        end,
        DrawPin = function(pin, boss)
            local record = Encyclopedia.Sources:Get("npc", boss.npcs[1])
            Encyclopedia.Describe:DrawFramedIcon(pin, "npc", record, true)
        end,
    })
    view.frame:SetAllPoints()
    local background = row:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.35)
    views[row] = view
    return row
end

-- Draws the map of the dungeon `record` at the layout's current line. `openLink(kind,
-- id)`: the details pane's, following a link.
function Page:Draw(layout, record, openLink)
    local dungeons = Dungeons()
    Page.View = nil
    if not dungeons:HasMap(record.id) then
        return
    end
    open = openLink
    local floor = dungeons:GetInstance(record.id).floors[1]
    -- (as tall as its first floor at the pane's width, a tall one, cut out of the
    -- minimap, no taller than it is wide)
    local height = math.floor(layout:Width() * math.min(1, floor.height / floor.width))
    local row = layout:Row("dungeonMap", CreateRow, height)
    views[row]:SetInstance(record.id, floors[record.id])
    layout:Gap(8)
    -- (for tests)
    Page.View = views[row]
end
