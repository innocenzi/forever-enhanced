-- The Dungeons tab (part "dungeons"): every dungeon and raid, the one picked shown on
-- the right.
--
-- Its pane, top to bottom, laid out as the Encyclopedia tab's (search.lua): a search
-- box (SearchBoxTemplate) across it; then its list (list.lua): two collapsible labels,
-- Dungeons and Raids (the game's words), each its instances by the level of their
-- bosses, that level on the right, and under it how many of its wings the character
-- completed (completion.lua; all of them: its icon checked).
--
-- A dungeon's page (the "dungeon" kind's: dungeons/source.lua, dungeons/page.lua) is
-- the only place its map, its quests and its bosses with their loot are listed: a
-- quest, a boss or an item clicked there is a link followed, Back returning to the
-- dungeon. A boss's page is the NPC's own.
--
-- The dungeon shown is the one the player is in as the tab shows, else the last
-- picked (saved per character). The search box narrows the list to the dungeons whose
-- name holds the text typed, in the client's language or in English, or that players
-- call so (map.dungeons' aliases; a folded section is searched too); Up, Down and
-- Enter work from it (Window:HookSearchBox).
--
-- The dungeons are map.dungeons' data (its public API, whether or not that feature is
-- on); names, levels and pages are the encyclopedia's.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Window = Encyclopedia.Window

-- After the Quests tab, its icon a boss's head.
local DungeonsTab = { id = "dungeons", order = 3, icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01" }
Encyclopedia.DungeonsTab = DungeonsTab

-- (map.dungeons loads after this file: asked for when used)
local function Dungeons()
    return ns:GetFeature("map", "dungeons")
end

-- The Encyclopedia tab's layout (search.lua): the search box across the pane's top,
-- the list under it.
local SEARCH_X, SEARCH_RIGHT, SEARCH_Y = 13, -8, -8
local SEARCH_HEIGHT = 20
local LIST_TOP = 31

-- Dungeons, then raids.
local SECTIONS = { "dungeon", "raid" }

local list, searchBox
local searchQueued = false

local function IsShown()
    return Window:IsTabShown(DungeonsTab.id)
end

-- State ---------------------------------------------------------------------------------

-- Saved per character: { id (the dungeon picked last), folded = { [section] = true } }.
local function State()
    local store = Encyclopedia:GetCharacterStore()
    if type(store.dungeons) ~= "table" then
        store.dungeons = {}
    end
    local state = store.dungeons
    if type(state.folded) ~= "table" then
        state.folded = {}
    end
    return state
end

-- List ----------------------------------------------------------------------------------

-- Every dungeon ({ id, name, section, search, low, high }), by the level of its bosses
-- (those without one last), then by name. `search`: its names, folded.
local function Listed()
    local dungeons = Dungeons()
    local listed = {}
    for _, instanceID in ipairs(dungeons:GetInstances()) do
        local instance = dungeons:GetInstance(instanceID)
        local record = Encyclopedia.Sources:Get("dungeon", instanceID)
        local name = dungeons:GetName(instanceID) or ""
        table.insert(listed, {
            id = instanceID,
            name = name,
            section = instance.raid and "raid" or "dungeon",
            search = ns:FoldSearchText(name .. " " .. (instance.english or "")),
            -- (what players call it: map.dungeons' aliases)
            aliases = dungeons:GetAliases(instanceID),
            low = record and record.minLevel or math.huge,
            high = record and record.maxLevel or math.huge,
        })
    end
    table.sort(listed, function(a, b)
        if a.low ~= b.low then
            return a.low < b.low
        elseif a.high ~= b.high then
            return a.high < b.high
        elseif a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)
    return listed
end

-- A dungeon's row: its name, the level of its bosses (its label says what it is);
-- how many of its wings the character completed under its level (completion.lua),
-- until all are (then its icon is checked, as everywhere: Describe).
local function DrawRow(row, entry)
    local record = Encyclopedia.Sources:Get(entry.kind, entry.id)
    local level, color
    if record then
        level, color = Describe:GetLevel(record)
    end
    local completion = Encyclopedia.DungeonCompletion
    Describe:DrawEntryRow(row, entry.kind, record, level, color, completion:GetPartial(entry.id), "")
end

local function SearchText()
    return searchBox and ns:FoldSearchText(strtrim(searchBox:GetText())) or ""
end

-- Each section's label and its dungeons (those the search finds; a section without
-- any is left out), and how many dungeons that is.
local function Items()
    local text = SearchText()
    local squeezed = ns:SqueezeSearchText(text)
    local folded = State().folded
    local bySection = {}
    for _, dungeon in ipairs(Listed()) do
        if text == "" or dungeon.search:find(text, 1, true) or ns:MatchesKeyword(squeezed, dungeon.aliases, 1) then
            bySection[dungeon.section] = bySection[dungeon.section] or {}
            table.insert(bySection[dungeon.section], { kind = "dungeon", id = dungeon.id })
        end
    end
    local items, found = {}, 0
    for _, section in ipairs(SECTIONS) do
        local entries = bySection[section]
        if entries then
            found = found + #entries
            -- (a search looks into a folded section)
            local isFolded = text == "" and folded[section] == true
            table.insert(items, {
                label = true,
                text = section == "raid" and RAIDS or DUNGEONS,
                count = #entries,
                collapsed = isFolded,
                section = section,
            })
            for _, entry in ipairs(isFolded and {} or entries) do
                table.insert(items, entry)
            end
        end
    end
    return items, found
end

-- Lists the dungeons again. `fromTop`: another search.
local function Refresh(fromTop)
    if not IsShown() then
        return
    end
    if not Encyclopedia.Database:IsAvailable() then
        list:SetItems({}, true)
        list:SetStatus(L["interface.encyclopedia.noData"])
        return
    end
    local items, found = Items()
    list:SetItems(items, fromTop)
    list:SetStatus(found == 0 and L["interface.encyclopedia.dungeonsTab.noMatch"] or nil)
end

local function QueueSearch()
    if searchQueued then
        return
    end
    searchQueued = true
    C_Timer.After(0, function()
        searchQueued = false
        Refresh(true)
    end)
end

-- The tab -------------------------------------------------------------------------------

function DungeonsTab:title()
    return DUNGEONS
end

function DungeonsTab:IsAvailable()
    return Encyclopedia:IsPartActive("dungeons")
end

function DungeonsTab:emptyText()
    return L["interface.encyclopedia.dungeonsTab.pick"]
end

function DungeonsTab:Create(pane)
    searchBox = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
    searchBox:SetHeight(SEARCH_HEIGHT)
    searchBox:SetPoint("TOPLEFT", pane, "TOPLEFT", SEARCH_X, SEARCH_Y)
    searchBox:SetPoint("RIGHT", pane, "RIGHT", SEARCH_RIGHT, 0)
    searchBox:SetAutoFocus(false)
    searchBox:HookScript("OnTextChanged", QueueSearch)
    Window:HookSearchBox(self, searchBox)
    self.SearchBox = searchBox

    local listFrame = CreateFrame("Frame", nil, pane)
    listFrame:SetPoint("TOPLEFT", pane, "TOPLEFT", 0, -LIST_TOP)
    listFrame:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT")
    list = Encyclopedia.List:Create(listFrame, {
        DrawRow = DrawRow,
        OnPick = function(entry)
            Window:Pick(entry)
        end,
        OnLabelClick = function(item)
            local folded = State().folded
            folded[item.section] = not folded[item.section] or nil
            Refresh(false)
        end,
    })
    self.List = list
end

function DungeonsTab:OnShow()
    Refresh(false)
    -- Inside a dungeon, it's the one shown; else the last one picked, the first time.
    local dungeons = Dungeons()
    local current = dungeons:GetCurrent()
    local picked = Window:GetPicked()
    if current and dungeons:GetInstance(current) then
        if not (picked and picked.kind == "dungeon" and picked.id == current) then
            Window:Pick({ kind = "dungeon", id = current })
        end
    elseif not picked and dungeons:GetInstance(State().id) then
        Window:Pick({ kind = "dungeon", id = State().id })
    end
end

function DungeonsTab:SetPicked(entry)
    if entry and entry.kind == "dungeon" then
        State().id = entry.id
    end
    list:SetPicked(entry)
end

function DungeonsTab:MovePick(step)
    list:MovePick(step)
end

function DungeonsTab:PickCurrent()
    list:PickCurrent()
end

function DungeonsTab:Redraw(kind, id)
    list:Redraw(kind, id)
end

-- The part: the tab shown among the window's.
function DungeonsTab:Enable()
    Encyclopedia.DungeonCompletion:Enable()
    Window:RefreshTabs()
end

function DungeonsTab:Disable()
    Encyclopedia.DungeonCompletion:Disable()
    Window:RefreshTabs()
    if list then
        list:SetItems({}, true)
    end
    if searchBox then
        searchBox:SetText("")
        searchBox:ClearFocus()
    end
end

-- For tests: the list's items, its rows shown, its status text.
function DungeonsTab:GetItems()
    return list:GetItems()
end

function DungeonsTab:GetRows()
    return list:GetRows()
end

function DungeonsTab:GetListStatus()
    return list:GetStatus()
end

-- Its own key: from a tab's search box, it shows the tab or closes the window.
DungeonsTab.binding = Encyclopedia.DUNGEONS_BINDING
Window:RegisterTab(DungeonsTab)

-- The palette, like the tab's key.
ns:AddCommand(Encyclopedia, {
    id = "dungeons",
    part = "dungeons",
    run = function()
        Window:Toggle(false, DungeonsTab.id)
    end,
})

-- The player's level changed: the dungeons' levels colored again.
Encyclopedia.Progress:OnChange(function(changed)
    if IsShown() and changed.level then
        list:Redraw()
    end
end)
