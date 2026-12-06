-- The details pane: the entry shown, top to bottom.
--   Back      the name of the entry opened before, while there is one, after
--             an arrow; a click returns to it.
--   Header    its icon (an item's framed in its quality color, an NPC's
--             round portrait, a quest's mark by the player's progress, a
--             known spell's check), name, an NPC's title or a
--             spell's rank or else the kind, and an NPC's level on the
--             right, colored by difficulty, its rank (Elite) under it.
--   Body      by kind: an item's own lines (itemblock.lua, from the client's
--             tooltip data, laid out here instead of a tooltip), a spell's
--             (spellblock.lua, the same way) and its ranks; an NPC's
--             model, then its facts (type, reaction, health, roles); an
--             object's (what it is, the professions it serves, the skill it
--             needs); a quest's facts (completed, in the quest log, or why it
--             can't be taken, now or ever, first, in red; where it sits in
--             its chain last), objectives, rewards (item buttons, as the
--             quest log's) and the spells they teach (the sections drawn in
--             the body, Kinds), then its chain (chain.lua): the quests
--             before it, after it, and what the chain continues with.
--   Places    every map it is on, or an item's Fished in (places.lua).
--             A dungeon's: its map (dungeons/page.lua), its quests, then its
--             bosses with their loot (see Dungeon).
--   Sections  its links by section (kinds.lua): each linked entry a row
--             (ns.EntryRows:CreateEntryRow) with its icon, name, a grey line,
--             and on the right a drop's chance, a reagent's count, what a
--             trainer asks, or a level (a spell's: the level it needs; a
--             quest of the other faction only, its crest); a click opens it.
-- Everything is laid out top to bottom by Layout, from pooled widgets
-- (Blizzard's pools), and the pane scrolls with the mouse wheel.
--
-- Search. A page listing SEARCH_FROM rows or more has a search box over it
-- (SearchBoxTemplate, as the tabs' own over their list), which stays as the
-- page scrolls. What is typed keeps the rows saying it (Layout:Filter: a
-- row's name, its grey line, an NPC's title; ns:ScoreSearch, letters in
-- order aside), under their sections, counted anew; the entry's own lines
-- and facts, and the sections left without a row, go, as do the folds (a
-- chain's And N more, a boss's rare drops: every row found is listed), a boss
-- found by its name keeping its loot as it was. The page is searched on the
-- frame after the last keystroke, from its top, once every linked entry is
-- read (their names: over frames for a chest's hundreds of items,
-- ns:CreateFrameBudget), and until another entry is shown; a tab left keeps
-- it (GetView). The box's keys are the tabs' boxes' (Window:HookSearchBox).
--
-- The item's icon takes modified clicks (link, dressing room) as items do in
-- the saved bank: Blizzard's code then opens the dressing room, not ours.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe

local Details = {}
Encyclopedia.Details = Details

-- From the content's edges to what it shows.
local PADDING = 12
-- The scroll frame's inset in the pane, on each side.
local SCROLL_INSET = 4
local ICON_SIZE = 44
-- From the header's icon to its texts.
local HEADER_TEXT_GAP = 14
-- Under the header.
local HEADER_MARGIN = 8
local LEVEL_WIDTH = 56
-- Between facts side by side, and reward buttons.
local GAP = 10
-- Between two lines of text.
local LINE_GAP = 2
-- Room above the facts, setting them apart from what comes before; under each row of them.
local FACTS_MARGIN = 10
local FACT_ROW_GAP = 8
local FACT_COLUMNS = 3
-- Room above each section, so sections read apart; under its title; under its divider.
local SECTION_GAP = 12
local SECTION_TITLE_GAP = 3
local DIVIDER_GAP = 5
local LINK_HEIGHT = 30
local RANK_HEIGHT = 20
-- Quests a chain's Continues with lists before its And N more.
local LEADS_TO_SHOWN = 5
local LINK_ICON_SIZE = 24
-- The link's icon, centered on the row's left this far in.
local LINK_ICON_X = 6
local MODEL_HEIGHT = 200
-- How fast dragging turns the model: radians a pixel.
local MODEL_TURN_RATE = 0.02
-- A line of reward buttons, as the quest log's: the button a little shorter,
-- its icon, and the frame behind its name.
local REWARD_HEIGHT = 44
local REWARD_MARGIN = 4
local REWARD_ICON_SIZE = 37
local REWARD_ICON_X = 1
local REWARD_NAME_FRAME = "Interface\\QuestFrame\\UI-QuestItemNameFrame"
local REWARD_NAME_FRAME_WIDTH, REWARD_NAME_FRAME_HEIGHT = 128, 64
-- The name frame tucks under the icon and spans the button's width, in three
-- slices: its ends whole (the rounded corners), its middle stretched. Its
-- art ends 11 px before the texture's right edge: there, at the button's.
local REWARD_NAME_FRAME_CAP = 24
local REWARD_NAME_FRAME_MARGIN = 11
local REWARD_NAME_FRAME_X, REWARD_NAME_X = -10, 8
-- The name's room on the right, inside the frame's art.
local REWARD_NAME_RIGHT = 8
local WHEEL_STEP = 40
-- Links shown per section, the pane scrolling; past it, a line counts the rest.
local MAX_LINKS = 100
-- Back: its arrow (a square, as tall as the button), the text after it, the
-- room the line takes above the header.
local BACK_ARROW = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"
local BACK_HEIGHT = 18
local BACK_ARROW_X = -4
local BACK_TEXT_GAP = 3
-- The button's width past its text's: the arrow and a margin.
local BACK_EXTRA_WIDTH = 25
local BACK_LINE_HEIGHT = 28
-- The search box, from the pane's top left and right, as the tabs' own over
-- their list (search.lua); the room it takes over the page.
local SEARCH_X, SEARCH_Y, SEARCH_RIGHT = 13, -8, -9
local SEARCH_HEIGHT = 20
local SEARCH_ROOM = 31
-- A page listing fewer rows is read at a glance: no search box.
local SEARCH_FROM = 10

local pane, scroll, content, emptyText, searchBox
local header = {}
-- The entry shown: its record, or nil.
local shown
-- The page's search: what is typed, folded ("": nothing), and the search the
-- page is drawn with (ns:PrepareSearch's; nil: none), which follows it on the
-- next frame, or once the linked entries are read.
local typed = ""
local applied
local searchQueued = false
-- The texts searched, folded, until another entry is shown.
local folded = {}
-- The linked entries a search reads first: { record, links, position (the
-- next to read) }, of the entry shown last searched.
local reading
local budget = ns:CreateFrameBudget()
-- { open(kind, id), back(), backName() }: the window's.
local callbacks
-- Text of every line shown, in order (for tests).
local shownText = {}
-- The rows of the links shown, in order (for tests).
local linkRows = {}
-- The rows of a quest's chain shown, in order (for tests).
local chainRows = {}
-- Whether a quest chain's Continues with lists every quest (its And N more
-- clicked), until another entry is shown.
local leadsExpanded = false
-- The blocks of a dungeon's loot whose rare drops are listed (their line
-- clicked; again hides them: { [boss's NPC or "shared"] = true }), until
-- another entry is shown.
local lootExpanded = {}
-- Those lines shown, in order (for tests).
local lootMoreButtons = {}

-- Pools ----------------------------------------------------------------------------
-- Widgets of a kind, reused from one entry to the next: Blizzard's pools,
-- whose ReleaseAll hides them all and clears their anchors.

local pools = {}

local function Acquire(pool)
    local object = pool:Acquire()
    object:Show()
    return object
end

-- A frame of the pool `name`, created by `create(content)` when none is free.
local function AcquireRow(name, create)
    local pool = pools[name]
    if not pool then
        pool = CreateObjectPool(function()
            return create(content)
        end, Pool_HideAndClearAnchors)
        pools[name] = pool
    end
    return Acquire(pool)
end

local function ReleaseAll()
    for _, pool in pairs(pools) do
        pool:ReleaseAll()
    end
end

-- Layout ----------------------------------------------------------------------------
-- Places lines one under the other from the top of the pane's content.

local Layout = {}

function Layout:Width()
    return math.max(1, pane:GetWidth() - SCROLL_INSET * 2 - PADDING * 2)
end

-- Notes a text shown (for tests).
function Layout:Record(text)
    table.insert(shownText, text)
end

-- A text at `x` (from the left margin), `width` wide (the rest of the line by
-- default), wrapped; returns it. Doesn't move down: see Text.
function Layout:Place(text, font, x, top, width, r, g, b)
    local line = Acquire(pools.text)
    line:SetFontObject(font or "GameFontHighlight")
    -- Reused lines keep what they were given before: a right column's alignment.
    line:SetJustifyH("LEFT")
    line:SetWidth(width or (self:Width() - (x or 0)))
    line:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING + (x or 0), -top)
    line:SetText(text)
    line:SetTextColor(r or 1, g or 1, b or 1)
    self:Record(text)
    return line
end

local function Height(line)
    return math.max(line:GetStringHeight(), 1)
end

-- A line of text, then down.
function Layout:Text(text, font, r, g, b)
    local line = self:Place(text, font, 0, self.top, nil, r, g, b)
    self.top = self.top + Height(line) + LINE_GAP
    return line
end

-- Facts ({ label, value, color }) in a grid, FACT_COLUMNS a row, centered:
-- each its label small and gold, its value under it, a row of fewer facts
-- sharing the width between them. Facts without a value are left out.
function Layout:Facts(facts)
    local listed = {}
    for _, fact in ipairs(facts) do
        if fact.value and fact.value ~= "" then
            listed[#listed + 1] = fact
        end
    end
    if #listed == 0 then
        return
    end
    self:Gap(FACTS_MARGIN)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    for first = 1, #listed, FACT_COLUMNS do
        local columns = math.min(FACT_COLUMNS, #listed - first + 1)
        local width = (self:Width() - GAP * (columns - 1)) / columns
        local rowHeight = 0
        for column = 0, columns - 1 do
            local fact = listed[first + column]
            local x = column * (width + GAP)
            local label = self:Place(fact.label, "GameFontNormalSmall", x, self.top, width, r, g, b)
            label:SetJustifyH("CENTER")
            local valueTop = self.top + Height(label) + LINE_GAP
            local value = self:Place(fact.value, "GameFontHighlight", x, valueTop, width, ns.EntryRows:RGB(fact.color))
            value:SetJustifyH("CENTER")
            rowHeight = math.max(rowHeight, Height(label) + LINE_GAP + Height(value))
        end
        self.top = self.top + rowHeight + FACT_ROW_GAP
    end
end

-- Left and right texts on one line (a stat and its value, damage and speed).
function Layout:Columns(left, right, leftColor, rightColor)
    local width = self:Width()
    local r, g, b = ns.EntryRows:RGB(leftColor)
    local line = self:Place(left or "", "GameFontHighlight", 0, self.top, width, r, g, b)
    if right and right ~= "" then
        r, g, b = ns.EntryRows:RGB(rightColor)
        local rightLine = self:Place(right, "GameFontHighlight", 0, self.top, width, r, g, b)
        rightLine:SetJustifyH("RIGHT")
    end
    self.top = self.top + Height(line) + LINE_GAP
end

function Layout:Gap(height)
    self.top = self.top + (height or GAP)
end

function Layout:Divider()
    local divider = Acquire(pools.divider)
    divider:SetHeight(1)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    divider:SetColorTexture(r, g, b, 0.25)
    divider:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -self.top)
    divider:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PADDING, -self.top)
    self.top = self.top + DIVIDER_GAP
end

-- A section's title ("Dropped by (12)"), over a divider.
function Layout:Section(title, count)
    self:Gap(SECTION_GAP)
    local text = count and L["interface.encyclopedia.sectionCount"]:format(title, count) or title
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()
    local line = self:Place(text, "GameFontNormal", 0, self.top, nil, r, g, b)
    self.top = self.top + Height(line) + SECTION_TITLE_GAP
    self:Divider()
end

-- A pooled frame of `name` (created by `create(content)`), placed at the
-- current line, `height` tall, full width; then down.
function Layout:Row(name, create, height)
    local row = AcquireRow(name, create)
    row:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -self.top)
    row:SetSize(self:Width(), height)
    self.top = self.top + height
    return row
end

-- Whether the page is drawn searched: its rows only, those found.
function Layout:IsSearching()
    return applied ~= nil
end

-- Whether the page's search finds one of the texts (nil or empty: skipped);
-- any, without a search.
function Layout:Finds(...)
    if not applied then
        return true
    end
    for index = 1, select("#", ...) do
        local text = select(index, ...)
        if text and text ~= "" then
            local fold = folded[text]
            if not fold then
                fold = ns:FoldSearchText(text)
                folded[text] = fold
            end
            if ns:ScoreSearch(applied, fold, false) > 0 then
                return true
            end
        end
    end
    return false
end

-- Of the rows a section is about to list, those the page's search keeps
-- (IsFound(entry), from Layout:Finds), in their order; all of them without a
-- search. Every list of rows goes through it: the page counts what it lists
-- (the search box shows from SEARCH_FROM) and what a search found.
function Layout:Filter(list, IsFound)
    self.listed = self.listed + #list
    if not applied then
        return list
    end
    local found = {}
    for _, entry in ipairs(list) do
        if IsFound(entry) then
            found[#found + 1] = entry
        end
    end
    self.found = self.found + #found
    return found
end

-- Whether the page's search finds the entry `id` of `kind`, by what its row
-- says: its name, its grey line, an NPC's title.
local function IsEntryFound(kind, id)
    local linked = Encyclopedia.Sources:Get(kind, id)
    return linked ~= nil and Layout:Finds(linked.name, linked.subName, Describe:GetSubtitle(linked))
end

-- A link's ({ kind, id }).
local function IsLinkFound(link)
    return IsEntryFound(link.kind, link.id)
end

-- Header ----------------------------------------------------------------------------

local function OnIconEnter(button)
    if shown then
        Describe:SetEntryTooltip(button, shown.kind, shown.id)
    end
end

local function OnIconClick()
    if shown and shown.kind == "item" then
        local _, link = C_Item.GetItemInfo(shown.id)
        if link then
            HandleModifiedItemClick(link)
        end
    end
end

local function CreateHeader()
    local back = CreateFrame("Button", nil, content)
    back:SetHeight(BACK_HEIGHT)
    back.Arrow = back:CreateTexture(nil, "ARTWORK")
    back.Arrow:SetTexture(BACK_ARROW)
    back.Arrow:SetSize(BACK_HEIGHT, BACK_HEIGHT)
    back.Arrow:SetPoint("LEFT", BACK_ARROW_X, 0)
    back.Text = back:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    back.Text:SetPoint("LEFT", back.Arrow, "RIGHT", BACK_TEXT_GAP, 0)
    back:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    back:SetScript("OnClick", function()
        callbacks.back()
    end)
    header.Back = back
    Details.BackButton = back

    local iconButton = CreateFrame("Button", nil, content)
    iconButton:SetSize(ICON_SIZE, ICON_SIZE)
    iconButton:SetScript("OnEnter", OnIconEnter)
    iconButton:SetScript("OnLeave", GameTooltip_Hide)
    iconButton:SetScript("OnClick", OnIconClick)
    ns.EntryRows:CreateFramedIcon(iconButton, ICON_SIZE)
    header.IconButton = iconButton
    Details.IconButton = iconButton
end

-- Stacks the lines at `x`, the stack centered on the header's icon (whose
-- top is `top`) when shorter than it; returns the stack's bottom.
local function CenterOnIcon(lines, x, top)
    local height = -LINE_GAP
    for _, line in ipairs(lines) do
        height = height + Height(line) + LINE_GAP
    end
    local lineTop = top + math.max(0, (ICON_SIZE - height) / 2)
    for _, line in ipairs(lines) do
        line:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING + x, -lineTop)
        lineTop = lineTop + Height(line) + LINE_GAP
    end
    return lineTop
end

local function DrawHeader(record)
    local top = PADDING
    local back = callbacks.backName()
    header.Back:SetShown(back ~= nil)
    if back then
        header.Back:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -top + LINE_GAP)
        header.Back.Text:SetText(back)
        header.Back:SetWidth(header.Back.Text:GetStringWidth() + BACK_EXTRA_WIDTH)
        top = top + BACK_LINE_HEIGHT
    end

    -- A record no source names (Details:Show's stand-in for an entry none
    -- knows) is drawn as an unknown entry of its kind: its kind's icon.
    local named = record.name and record

    header.IconButton:ClearAllPoints()
    header.IconButton:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING, -top)
    Describe:DrawFramedIcon(header.IconButton, record.kind, named)

    local x = ICON_SIZE + HEADER_TEXT_GAP
    -- An NPC's level on the right; a quest's two are among its facts.
    local levelText, levelColor
    if record.kind ~= "quest" then
        levelText, levelColor = Describe:GetLevel(record)
    end
    local textWidth = Layout:Width() - x - (levelText and LEVEL_WIDTH or 0)
    local r, g, b = NORMAL_FONT_COLOR:GetRGB()

    -- The name and one line under it: an NPC's title (as the game shows it),
    -- a spell's rank, else the kind. Where it is goes in its Places section
    -- (or a quest's facts), what it is in its facts.
    local lines = {}
    local name = Layout:Place(Describe:GetName(named), "GameFontNormalLarge", x, top, textWidth)
    name:SetTextColor(Describe:GetColor(record))
    table.insert(lines, name)
    if record.subName then
        table.insert(lines, Layout:Place(("<%s>"):format(record.subName), "GameFontHighlightSmall", x, top, textWidth))
    else
        -- (a raid says so: the kind's own name is a dungeon's)
        local kind = record.spellRank
            or record.kind == "dungeon" and Describe:GetSubtitle(record)
            or Encyclopedia.Kinds:GetName(record.kind)
        table.insert(lines, Layout:Place(kind, "GameFontNormalSmall", x, top, textWidth, r, g, b))
    end
    local textBottom = CenterOnIcon(lines, x, top)

    if levelText then
        local width = Layout:Width() - LEVEL_WIDTH
        local level = Layout:Place(levelText, "GameFontNormalLarge", width, top, LEVEL_WIDTH)
        level:SetJustifyH("RIGHT")
        level:SetTextColor(ns.EntryRows:RGB(levelColor))
        local levelLines = { level }
        local rank = Describe:GetRank(record)
        if rank then
            local rankLine = Layout:Place(rank, "GameFontNormalSmall", width, top, LEVEL_WIDTH, r, g, b)
            rankLine:SetJustifyH("RIGHT")
            table.insert(levelLines, rankLine)
        end
        CenterOnIcon(levelLines, width, top)
    end

    Layout.top = math.max(top + ICON_SIZE, textBottom) + HEADER_MARGIN
end

-- Bodies ----------------------------------------------------------------------------

-- The camera's distance from the model, as a scale of the distance that just
-- fits all of it: the whole creature by default, the wheel zooming in and out.
local MODEL_DISTANCE, MODEL_MIN_DISTANCE, MODEL_MAX_DISTANCE, MODEL_ZOOM_STEP = 1.1, 0.3, 3, 0.1
-- Creatures span a gnome to a dragon: the camera sees this far.
local MODEL_FAR_CLIP = 2000

-- Fits the camera to the model's bounding box once it's loaded (models load
-- asynchronously) and whenever the frame is resized. Creatures differ in size
-- by orders of magnitude, so a fixed distance can't frame them all. The camera
-- looks down -x at the actor's front, which turns about its center: the box's
-- footprint diagonal is the most it reaches sideways, however it's turned.
local function Frame(model)
    local actor = model.actor
    local width, height = model:GetSize()
    if not actor:IsLoaded() or width <= 0 or height <= 0 then
        return
    end
    -- Six numbers, not the two vectors the API docs say (measured in game).
    local minX, minY, minZ, maxX, maxY, maxZ = actor:GetActiveBoundingBox()
    if not maxZ then
        return
    end
    local halfDepth, halfWidth = (maxX - minX) / 2, (maxY - minY) / 2
    local halfHeight = (maxZ - minZ) / 2
    local reach = math.sqrt(halfDepth * halfDepth + halfWidth * halfWidth)
    -- The field of view is the frame's diagonal: the vertical one narrows as the
    -- frame widens (as Blizzard's ModelSceneMixin computes it).
    local aspect = width / height
    local tanVertical = math.tan(model:GetCameraFieldOfView() / 2 / math.sqrt(aspect * aspect + 1))
    local tanHorizontal = tanVertical * aspect
    -- The distance to the box's center that fits it whole, its near side included.
    local fit = reach + math.max(halfHeight / tanVertical, reach / tanHorizontal)
    model:SetCameraPosition(fit * model.distance, 0, (maxZ + minZ) / 2)
    model:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
end

-- Runs only while there's work: a model loading (framed once it has, as a bare
-- actor takes no OnModelLoaded script) or a drag turning it with the cursor.
local function UpdateModel(model)
    if model.dragX then
        local x = GetCursorPosition()
        model.actor:SetYaw(model.actor:GetYaw() + (x - model.dragX) * MODEL_TURN_RATE)
        model.dragX = x
    end
    if model.loading and model.actor:IsLoaded() then
        model.loading = nil
        Frame(model)
    end
    if not model.dragX and not model.loading then
        model:SetScript("OnUpdate", nil)
    end
end

local function StopTurning(model)
    model.dragX = nil
end

local function CreateModel(parent)
    local model = CreateFrame("ModelScene", nil, parent)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model:SetCameraFarClip(MODEL_FAR_CLIP)
    -- Lit from over the camera's shoulder.
    model:SetLightVisible(true)
    model:SetLightType(Enum.ModelLightType.Directional)
    model:SetLightDirection(-0.7, 0.4, -0.6)
    model:SetLightAmbientColor(0.7, 0.7, 0.7)
    model:SetLightDiffuseColor(0.8, 0.8, 0.8)
    model.actor = model:CreateActor()
    -- Turns about its center, not its feet's origin.
    model.actor:SetUseCenterForOrigin(true, true, false)
    -- Dragging turns it, as Blizzard's model frames do.
    model:SetScript("OnMouseDown", function(self)
        self.dragX = GetCursorPosition()
        self:SetScript("OnUpdate", UpdateModel)
    end)
    model:SetScript("OnMouseUp", StopTurning)
    model:SetScript("OnHide", StopTurning)
    model:SetScript("OnSizeChanged", Frame)
    model:SetScript("OnMouseWheel", function(self, delta)
        self.distance =
            math.max(MODEL_MIN_DISTANCE, math.min(MODEL_MAX_DISTANCE, self.distance - delta * MODEL_ZOOM_STEP))
        Frame(self)
    end)
    local background = model:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.35)
    return model
end

local function DrawNPC(record)
    if record.displayID then
        local model = Layout:Row("model", CreateModel, MODEL_HEIGHT)
        model.distance = MODEL_DISTANCE
        model.actor:SetYaw(0)
        -- Cleared first, so the last NPC's model doesn't pass for this one's loaded.
        model.actor:ClearModel()
        model.actor:SetModelByCreatureDisplayID(record.displayID)
        model.loading = true
        model:SetScript("OnUpdate", UpdateModel)
        Details.Model = model
    end
    local reaction, color = Describe:GetReaction(record)
    Layout:Facts({
        { label = L["interface.encyclopedia.facts.type"], value = Describe:GetCreatureType(record) },
        { label = L["interface.encyclopedia.facts.reaction"], value = reaction, color = color },
        { label = L["interface.encyclopedia.facts.health"], value = Describe:GetHealth(record) },
        { label = L["interface.encyclopedia.facts.roles"], value = Describe:GetRoles(record) },
    })
end

local function DrawObject(record)
    local professions = {}
    for _, profession in ipairs(Describe:GetFocusProfessions(record)) do
        local icon = profession.icon and ("|T%s:14:14:0:0|t "):format(profession.icon) or ""
        professions[#professions + 1] = icon .. profession.name
    end
    Layout:Facts({
        { label = L["interface.encyclopedia.facts.object"], value = Describe:GetServiceName(record) },
        { label = L["interface.encyclopedia.facts.professions"], value = table.concat(professions, "\n") },
        { label = L["interface.encyclopedia.facts.skill"], value = Describe:GetSkill(record) },
    })
end

local function CreateReward(parent)
    local button = CreateFrame("Button", nil, parent)
    ns.EntryRows:CreateFramedIcon(button, REWARD_ICON_SIZE, REWARD_ICON_X)
    local cap = REWARD_NAME_FRAME_CAP / REWARD_NAME_FRAME_WIDTH
    local function Slice(left, right)
        local slice = button:CreateTexture(nil, "BACKGROUND")
        slice:SetTexture(REWARD_NAME_FRAME)
        slice:SetTexCoord(left, right, 0, 1)
        slice:SetHeight(REWARD_NAME_FRAME_HEIGHT)
        return slice
    end
    local left = Slice(0, cap)
    left:SetWidth(REWARD_NAME_FRAME_CAP)
    left:SetPoint("LEFT", button.Icon, "RIGHT", REWARD_NAME_FRAME_X, 0)
    local right = Slice(1 - cap, 1)
    right:SetWidth(REWARD_NAME_FRAME_CAP)
    right:SetPoint("RIGHT", button, "RIGHT", REWARD_NAME_FRAME_MARGIN, 0)
    local middle = Slice(cap, 1 - cap)
    middle:SetPoint("LEFT", left, "RIGHT")
    middle:SetPoint("RIGHT", right, "LEFT")
    button.Name = button:CreateFontString(nil, "BORDER", "GameFontHighlight")
    button.Name:SetPoint("LEFT", button.Icon, "RIGHT", REWARD_NAME_X, 0)
    button.Name:SetPoint("RIGHT", -REWARD_NAME_RIGHT, 0)
    button.Name:SetJustifyH("LEFT")
    button:SetScript("OnClick", function(self)
        callbacks.open("item", self.itemID)
    end)
    button:SetScript("OnEnter", function(self)
        Describe:SetEntryTooltip(self, "item", self.itemID)
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

-- Item buttons, two a line, as the quest log shows rewards.
local function DrawRewards(title, links)
    links = Layout:Filter(links, IsLinkFound)
    if #links == 0 then
        return
    end
    Layout:Section(title)
    local width = (Layout:Width() - GAP) / 2
    for index, link in ipairs(links) do
        local column = (index - 1) % 2
        local reward = AcquireRow("reward", CreateReward)
        reward:SetSize(width, REWARD_HEIGHT - REWARD_MARGIN)
        reward:SetPoint("TOPLEFT", content, "TOPLEFT", PADDING + column * (width + GAP), -Layout.top)
        reward.itemID = link.id
        local item = Encyclopedia.Sources:Get("item", link.id)
        Describe:DrawFramedIcon(reward, "item", item)
        reward.Name:SetText(Describe:GetName(item))
        reward.Name:SetTextColor(Describe:GetColor(item))
        Layout:Record(Describe:GetName(item))
        if column == 1 or index == #links then
            Layout.top = Layout.top + REWARD_HEIGHT
        end
    end
end

-- Drawn by the Sections and Chain parts, below.
local DrawLinkSection, DrawChain

-- Its facts (where it sits in its chain last) and objectives.
local function DrawQuestFacts(record, chain)
    local status, statusColor = Describe:GetQuestStatus(record)
    local position = chain
        and #chain.steps > 1
        and L["interface.encyclopedia.chainPart"]:format(chain.position, #chain.steps)
    -- Both its levels are facts (its header says none): the one it requires,
    -- red while the player is below it, and the one it's meant for, colored
    -- by difficulty.
    local required = Describe:GetRequiredLevel(record)
    local requiredColor = required and UnitLevel("player") < record.requiredLevel and RED_FONT_COLOR or nil
    local level, levelColor = Describe:GetQuestLevel(record)
    Layout:Facts({
        { label = L["interface.encyclopedia.facts.status"], value = status, color = statusColor },
        { label = L["interface.encyclopedia.facts.zone"], value = Describe:GetPlace(record) },
        { label = L["interface.encyclopedia.facts.requiredLevel"], value = required, color = requiredColor },
        { label = L["interface.encyclopedia.facts.recommendedLevel"], value = level, color = levelColor },
        { label = L["interface.encyclopedia.facts.requires"], value = Describe:GetRequirements(record) },
        { label = L["interface.encyclopedia.facts.side"], value = Describe:GetSide(record) },
        { label = L["interface.encyclopedia.facts.questType"], value = Describe:GetTags(record) },
        { label = L["interface.encyclopedia.facts.chain"], value = position or nil },
    })
    if record.objectives then
        Layout:Section(L["interface.encyclopedia.objectives"])
        Layout:Text(record.objectives, "GameFontHighlight")
    end
end

-- Its facts and objectives (left out of a page searched), its rewards, the
-- spells they teach, then its chain.
local function DrawQuest(record)
    local chain = Encyclopedia.Chain:Get(record)
    if not Layout:IsSearching() then
        DrawQuestFacts(record, chain)
    end
    if record.links.rewards then
        DrawRewards(Encyclopedia.Kinds:GetSectionTitle("quest", "rewards"), record.links.rewards)
    end
    for _, section in ipairs(Encyclopedia.Kinds:GetSections("quest")) do
        if section.id == "rewardSpells" then
            DrawLinkSection(record, section)
        end
    end
    if chain then
        DrawChain(chain)
    end
end

-- Sections --------------------------------------------------------------------------

local function OnLinkClick(row)
    if row.entry then
        callbacks.open(row.entry.kind, row.entry.id)
    end
end

-- Items and spells show their tooltip; NPCs, quests and objects their name
-- and what they are, a quest the player can't take why, in red.
local function OnLinkEnter(row)
    local entry = row.entry
    if not entry or (entry.kind ~= "quest" and Describe:SetEntryTooltip(row, entry.kind, entry.id)) then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    local linked = Encyclopedia.Sources:Get(entry.kind, entry.id)
    GameTooltip:SetText(Describe:GetName(linked), Describe:GetColor(linked))
    GameTooltip:AddLine(Encyclopedia.Kinds:GetName(entry.kind), NORMAL_FONT_COLOR:GetRGB())
    local subtitle = linked and Describe:GetSubtitle(linked)
    if subtitle then
        GameTooltip:AddLine(subtitle, HIGHLIGHT_FONT_COLOR:GetRGB())
    end
    local reason = entry.kind == "quest" and linked and Describe:GetQuestReason(linked)
    if reason then
        GameTooltip_AddErrorLine(GameTooltip, reason)
    end
    GameTooltip:Show()
end

local function CreateLink(parent)
    local row = ns.EntryRows:CreateEntryRow(parent, LINK_ICON_SIZE, LINK_ICON_X)
    row:SetScript("OnClick", OnLinkClick)
    row:SetScript("OnEnter", OnLinkEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- The most likely drops first; links without a chance keep their order, after.
local function SortedByChance(list)
    local sorted, positions = {}, {}
    for index, link in ipairs(list) do
        sorted[index] = link
        positions[link] = index
    end
    table.sort(sorted, function(a, b)
        if (a.chance or -1) ~= (b.chance or -1) then
            return (a.chance or -1) > (b.chance or -1)
        end
        return positions[a] < positions[b]
    end)
    return sorted
end

local function DrawLink(entry, section)
    local row = Layout:Row("link", CreateLink, LINK_HEIGHT)
    row.entry = entry
    local linked = Encyclopedia.Sources:Get(entry.kind, entry.id)
    local value, color
    if section.value == "chance" then
        value = Describe:GetChance(entry, linked)
    elseif section.value == "count" then
        value = entry.count and L["interface.encyclopedia.count"]:format(entry.count)
    elseif section.value == "cost" then
        value = Describe:GetMoney(entry.cost)
    elseif linked and entry.kind == "spell" then
        value, color = Describe:GetRequiredLevel(linked)
    elseif linked then
        value, color = Describe:GetLevel(linked)
    end
    -- A dungeon's bosses and quests: where they are goes without saying. A boss
    -- its title (as the game shows it) and its rank; a quest why the player
    -- can't take it, in red.
    local note, subtitle, reason
    if section.kind == "dungeon" then
        if entry.kind == "npc" then
            note = linked and Describe:GetRank(linked)
            subtitle = linked and linked.subName or ""
        elseif entry.kind == "quest" then
            reason = linked and Describe:GetQuestReason(linked)
            subtitle = reason or ""
        end
    end
    Describe:DrawEntryRow(row, entry.kind, linked, value, color, note, subtitle)
    -- (rows are pooled)
    row.Subtitle:SetTextColor((reason and RED_FONT_COLOR or ns.EntryRows.SUBTITLE_COLOR):GetRGB())
    Layout:Record(Describe:GetName(linked))
    table.insert(linkRows, row)
end

-- Ranks ------------------------------------------------------------------------------

-- The rank a search result (every rank of a spell, `ids`) opens on: the
-- highest the player's level allows, else the lowest.
local function RankForPlayer(ids)
    local level = UnitLevel("player")
    local picked, pickedLevel, lowest, lowestLevel
    for _, spellID in ipairs(ids) do
        local rank = Encyclopedia.Sources:Get("spell", spellID)
        local required = rank and rank.requiredLevel or 0
        if required <= level and (not pickedLevel or required >= pickedLevel) then
            picked, pickedLevel = spellID, required
        end
        if not lowestLevel or required < lowestLevel then
            lowest, lowestLevel = spellID, required
        end
    end
    return picked or lowest
end

local function OnRankClick(row)
    if shown and row.spellID ~= shown.id then
        callbacks.open("spell", row.spellID)
    end
end

local function OnRankEnter(row)
    Describe:SetEntryTooltip(row, "spell", row.spellID)
end

local function CreateRankRow(parent)
    local row = ns.EntryRows:CreateEntryRow(parent)
    ns.EntryRows:AddSelectedTexture(row)
    row:SetScript("OnClick", OnRankClick)
    row:SetScript("OnEnter", OnRankEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- The rows of the ranks shown, in order (for tests).
local rankRows = {}

-- A rank's ({ id, rank, text }), by its text.
local function IsRankFound(entry)
    return Layout:Finds(entry.text)
end

-- A spell's ranks, when it has several: each its rank's text ("Rank 3",
-- "Apprentice"; else its place) and the level it needs, the one shown
-- marked; a click opens another.
local function DrawRanks(record)
    local ranks = {}
    for index, link in ipairs(record.links.ranks or {}) do
        local rank = Encyclopedia.Sources:Get("spell", link.id)
        local text = rank and rank.spellRank or L["interface.encyclopedia.rankNumber"]:format(index)
        ranks[index] = { id = link.id, rank = rank, text = text }
    end
    ranks = Layout:Filter(ranks, IsRankFound)
    if #ranks == 0 then
        return
    end
    Layout:Section(Encyclopedia.Kinds:GetSectionTitle("spell", "ranks"), #ranks)
    for _, entry in ipairs(ranks) do
        local rank = entry.rank
        local row = Layout:Row("rank", CreateRankRow, RANK_HEIGHT)
        row.spellID = entry.id
        local text = entry.text
        if Encyclopedia.Progress:IsSpellKnown(entry.id) then
            text = text .. " " .. ns.EntryRows.CHECK_TEXT
        end
        row.Name:SetText(text)
        local level, color
        if rank then
            level, color = Describe:GetRequiredLevel(rank)
        end
        row.Value:SetText(level or "")
        row.Value:SetTextColor(ns.EntryRows:RGB(color))
        row.Selected:SetShown(entry.id == record.id)
        ns.EntryRows:LayOutEntryRow(row)
        Layout:Record(text)
        table.insert(rankRows, row)
    end
end

-- A section of the record's links (`list`: those of them to draw, all by
-- default), when it has any: its title, then a row each.
function DrawLinkSection(record, section, list)
    list = Layout:Filter(list or record.links[section.id] or {}, IsLinkFound)
    if #list == 0 then
        return
    end
    Layout:Section(Encyclopedia.Kinds:GetSectionTitle(record.kind, section.id), #list)
    list = section.value == "chance" and SortedByChance(list) or list
    for index = 1, math.min(#list, MAX_LINKS) do
        DrawLink(list[index], section)
    end
    if #list > MAX_LINKS then
        Layout:Text(L["interface.encyclopedia.more"]:format(#list - MAX_LINKS), "GameFontDisableSmall")
    end
end

local function DrawSections(record)
    for _, section in ipairs(Encyclopedia.Kinds:GetSections(record.kind)) do
        if not section.drawnInBody then
            DrawLinkSection(record, section)
        end
    end
end

-- Dungeon ---------------------------------------------------------------------------
-- A dungeon's quests (the other faction's only left out), then its bosses in
-- the order they're met (its sections, drawn here), each a section of its
-- own: its title a button (its portrait, its name in gold, its level after
-- it, its title on the right: a click opens its page) over a section's rule,
-- then its loot (dungeons/source.lua), a row each like a section's links: the
-- item, its slot and what it is under its name, its chance in whole percents
-- (grey when unlikely), every other row tinted. Drops known to be under
-- RARE_BELOW percent are folded behind a line with a plus button, which shows
-- and hides them (until another entry is shown); those of unknown chance
-- (Forever's own dungeons') are listed. The loot several bosses share is a
-- last section.

local BOSS_HEIGHT = 26
local BOSS_ICON_SIZE = 22
local BOSS_TEXT_GAP = 8
local BOSS_LEVEL_GAP = 5
local LOOT_HEIGHT = 32
local LOOT_ICON_SIZE = 26
-- The chances' column.
local LOOT_VALUE_WIDTH = 46
local STRIPE_ALPHA = 0.04
local FOLD_HEIGHT = 22
local FOLD_BUTTON_SIZE = 14
local FOLD_SHOW = "Interface\\Buttons\\UI-PlusButton-Up"
local FOLD_HIDE = "Interface\\Buttons\\UI-MinusButton-Up"
local RARE_BELOW = 1
-- A drop less likely than this has its chance in grey.
local LIKELY_FROM = 20

local function CreateBoss(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    ns.EntryRows:CreateFramedIcon(row, BOSS_ICON_SIZE, LINK_ICON_X)
    row.Name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    row.Name:SetPoint("LEFT", row.Icon, "RIGHT", BOSS_TEXT_GAP, 0)
    row.Value = row:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    row.Value:SetPoint("LEFT", row.Name, "RIGHT", BOSS_LEVEL_GAP, 0)
    row.Subtitle = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.Subtitle:SetPoint("RIGHT", -LINK_ICON_X, 0)
    row.Subtitle:SetTextColor(ns.EntryRows.SUBTITLE_COLOR:GetRGB())
    row:SetScript("OnClick", OnLinkClick)
    row:SetScript("OnEnter", OnLinkEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function CreateLoot(parent)
    local row = ns.EntryRows:CreateEntryRow(parent, LOOT_ICON_SIZE, LINK_ICON_X, LOOT_VALUE_WIDTH)
    row.Stripe = row:CreateTexture(nil, "BACKGROUND")
    row.Stripe:SetAllPoints()
    row.Stripe:SetColorTexture(1, 1, 1, STRIPE_ALPHA)
    row:SetScript("OnClick", OnLinkClick)
    row:SetScript("OnEnter", OnLinkEnter)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

-- The line showing and hiding a block's rare drops: a plus (or minus) button
-- where the rows' icons are, its text where their names are.
local function CreateFold(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    button.Icon = button:CreateTexture(nil, "ARTWORK")
    button.Icon:SetSize(FOLD_BUTTON_SIZE, FOLD_BUTTON_SIZE)
    button.Icon:SetPoint("CENTER", button, "LEFT", LINK_ICON_X + LOOT_ICON_SIZE / 2, 0)
    button.Text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    button.Text:SetPoint("LEFT", LINK_ICON_X + LOOT_ICON_SIZE + BOSS_TEXT_GAP, 0)
    button:SetScript("OnClick", function(self)
        lootExpanded[self.block] = not lootExpanded[self.block] or nil
        Details:Redraw()
    end)
    return button
end

-- A boss's section title: as Layout:Section's, a button.
local function DrawBoss(entry)
    Layout:Gap(SECTION_GAP)
    local row = Layout:Row("boss", CreateBoss, BOSS_HEIGHT)
    row.entry = entry
    local linked = Encyclopedia.Sources:Get("npc", entry.id)
    Describe:DrawFramedIcon(row, "npc", linked)
    row.Name:SetText(Describe:GetName(linked))
    row.Value:SetText(linked and Describe:GetLevel(linked) or "")
    row.Subtitle:SetText(linked and linked.subName or "")
    Layout:Record(Describe:GetName(linked))
    table.insert(linkRows, row)
    Layout:Gap(SECTION_TITLE_GAP)
    Layout:Divider()
end

-- A whole percent, "<1" under one.
local function Whole(chance)
    return chance < 1 and "<1" or ("%d"):format(math.floor(chance + 0.5))
end

-- A drop's chance in whole percents ("33 %", "5-20 %" for an item several
-- bosses drop, from the least to the most likely), and its color.
local function LootChance(entry)
    local high = entry.chance
    if not high then
        return L["interface.encyclopedia.chanceUnknown"], GRAY_FONT_COLOR
    elseif high < 1 then
        return L["interface.encyclopedia.chanceBelow"], GRAY_FONT_COLOR
    end
    local text = Whole(high)
    if entry.chanceLow and Whole(entry.chanceLow) ~= text then
        text = Whole(entry.chanceLow) .. "-" .. text
    end
    local color = high >= LIKELY_FROM and HIGHLIGHT_FONT_COLOR or GRAY_FONT_COLOR
    return L["interface.encyclopedia.chance"]:format(text), color
end

-- `striped`: tinted (every other row of a block).
local function DrawLoot(entry, striped)
    local row = Layout:Row("loot", CreateLoot, LOOT_HEIGHT)
    row.entry = entry
    row.Stripe:SetShown(striped)
    local linked = Encyclopedia.Sources:Get("item", entry.id)
    local value, color = LootChance(entry)
    local subtitle = linked and Describe:GetSlotAndType(linked) or ""
    Describe:DrawEntryRow(row, "item", linked, value, color, nil, subtitle)
    Layout:Record(Describe:GetName(linked))
    table.insert(linkRows, row)
end

-- A block's loot (the most likely first): the drops worth showing, then the
-- rare ones once their line is clicked. `block`: what the fold is kept
-- under (the boss's NPC, "shared"). `unfolded`: every drop is listed, without
-- that line (those a search found).
local function DrawBlockLoot(block, items, unfolded)
    -- The rare ones last, whatever is unknown before them.
    local rare, drawn = {}, 0
    for _, item in ipairs(items) do
        if not unfolded and item.chance and item.chance < RARE_BELOW then
            table.insert(rare, item)
        else
            drawn = drawn + 1
            DrawLoot(item, drawn % 2 == 0)
        end
    end
    for _, item in ipairs(lootExpanded[block] and rare or {}) do
        drawn = drawn + 1
        DrawLoot(item, drawn % 2 == 0)
    end
    rare = #rare
    if rare > 0 then
        local fold = Layout:Row("lootFold", CreateFold, FOLD_HEIGHT)
        local expanded = lootExpanded[block]
        local text = expanded and L["interface.encyclopedia.dungeonRareLoot.hide"]
            or L["interface.encyclopedia.dungeonRareLoot"]:format(rare)
        fold.block = block
        fold.Icon:SetTexture(expanded and FOLD_HIDE or FOLD_SHOW)
        fold.Text:SetText(text)
        Layout:Record(text)
        table.insert(lootMoreButtons, fold)
    end
end

-- Whether the page's search finds a drop, by what its row says: its name,
-- its slot and what it is.
local function IsLootFound(entry)
    local item = Encyclopedia.Sources:Get("item", entry.id)
    return item ~= nil and Layout:Finds(item.name, Describe:GetSlotAndType(item))
end

-- The dungeon's quests but the other faction's only, which the player can
-- never take: its record keeps them all, its page leaves those out.
local function GetDungeonQuests(record)
    local quests = {}
    for _, link in ipairs(record.links.quests or {}) do
        if not Describe:GetOtherFaction(Encyclopedia.Sources:Get("quest", link.id)) then
            table.insert(quests, link)
        end
    end
    return quests
end

local function DrawDungeon(record)
    for _, section in ipairs(Encyclopedia.Kinds:GetSections("dungeon")) do
        if section.id == "quests" then
            DrawLinkSection(record, section, GetDungeonQuests(record))
        end
    end
    local list = record.links.bosses or {}
    if #list == 0 then
        return
    end
    local loot, shared, unknown = Encyclopedia.DungeonSource:GetLoot(record.id)
    -- (drops whose quality only the client knows: listed once it has their data)
    Encyclopedia.ItemBlock:Load(unknown)
    for _, link in ipairs(list) do
        -- A boss the search finds (each, without a search) keeps its loot as
        -- it was; another, the drops found, under its name.
        local drops = loot[link.id] or {}
        local found = Layout:Filter(drops, IsLootFound)
        if #Layout:Filter({ link }, IsLinkFound) > 0 then
            DrawBoss(link)
            DrawBlockLoot(link.id, drops)
        elseif #found > 0 then
            DrawBoss(link)
            DrawBlockLoot(link.id, found, true)
        end
    end
    shared = Layout:Filter(shared, IsLootFound)
    if #shared > 0 then
        Layout:Section(L["interface.encyclopedia.dungeonSharedLoot"], #shared)
        DrawBlockLoot("shared", shared, Layout:IsSearching())
    end
end

-- Chain --------------------------------------------------------------------------------
-- A quest's chain (chain.lua), around the quest: the quests before it, first
-- to last, then those after it, then what the chain continues with
-- (LEADS_TO_SHOWN of them until And N more is clicked); each a section of
-- rows like the others. Quests of which one is enough say so under their
-- level. The quest's own step's other quests are neither before nor after it:
-- left out.

-- A quest's row, a link like a section's; `choice`: one of several of which
-- one is enough. `part`: "before", "after" or "leadsTo" (for tests).
local function DrawChainQuest(questID, choice, part)
    local row = Layout:Row("link", CreateLink, LINK_HEIGHT)
    row.entry = { kind = "quest", id = questID }
    row.chainPart = part
    local linked = Encyclopedia.Sources:Get("quest", questID)
    local value, color
    if linked then
        value, color = Describe:GetLevel(linked)
    end
    local note = choice and L["interface.encyclopedia.chain.choice"] or nil
    Describe:DrawEntryRow(row, "quest", linked, value, color, note)
    Layout:Record(Describe:GetName(linked))
    table.insert(chainRows, row)
end

local function CreateMoreButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetHighlightTexture(ns.EntryRows.HIGHLIGHT_TEXTURE, "ADD")
    button.Text = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    button.Text:SetPoint("LEFT", LINK_ICON_X, 0)
    button:SetScript("OnClick", function()
        leadsExpanded = true
        Details:Redraw()
    end)
    return button
end

-- A chain's quest ({ id, choice }).
local function IsChainQuestFound(quest)
    return IsEntryFound("quest", quest.id)
end

-- A section of the chain's quests ({ id, choice }), when it has any.
local function DrawChainPart(part, quests)
    quests = Layout:Filter(quests, IsChainQuestFound)
    if #quests == 0 then
        return
    end
    Layout:Section(L["interface.encyclopedia.chain." .. part], #quests)
    local listed = #quests
    if part == "leadsTo" and not leadsExpanded and not Layout:IsSearching() then
        listed = math.min(#quests, LEADS_TO_SHOWN)
    end
    for index = 1, listed do
        DrawChainQuest(quests[index].id, quests[index].choice, part)
    end
    if listed < #quests then
        local more = Layout:Row("chainMore", CreateMoreButton, RANK_HEIGHT)
        local text = L["interface.encyclopedia.more"]:format(#quests - listed)
        more.Text:SetText(text)
        Layout:Record(text)
        Details.ChainMoreButton = more
    end
end

function DrawChain(chain)
    local before, after, leadsTo = {}, {}, {}
    for index, step in ipairs(chain.steps) do
        local list = index < chain.position and before or index > chain.position and after or nil
        for _, questID in ipairs(list and step.quests or {}) do
            table.insert(list, { id = questID, choice = step.group == "any" })
        end
    end
    for _, questID in ipairs(chain.leadsTo or {}) do
        table.insert(leadsTo, { id = questID })
    end
    DrawChainPart("before", before)
    DrawChainPart("after", after)
    DrawChainPart("leadsTo", leadsTo)
end

-- Pane ------------------------------------------------------------------------------

-- The search box's, below (Search).
local OnSearchTextChanged

-- The search box shown or not, the page under it or filling the pane.
local function LayOutSearch(isShown)
    searchBox:SetShown(isShown)
    scroll:SetPoint("TOPLEFT", SCROLL_INSET, isShown and -SEARCH_ROOM or -SCROLL_INSET)
end

-- The page's search is `text` (as typed), drawn with at the next Refresh:
-- nothing queued.
local function SetSearch(text)
    typed = ns:FoldSearchText(text)
    applied = typed ~= "" and ns:PrepareSearch(typed) or nil
    if searchBox:GetText() ~= text then
        -- (its OnTextChanged finds nothing changed)
        searchBox:SetText(text)
    end
end

-- Creates the pane in `parent`. callbacks: { open(kind, id): a link was
-- clicked; back(): Back was; backName(): the name of the entry Back returns
-- to, nil for none }.
function Details:Create(parent, paneCallbacks)
    callbacks = paneCallbacks
    pane = parent

    -- Over the page, shown once it lists enough (LayOutSearch).
    searchBox = CreateFrame("EditBox", nil, pane, "SearchBoxTemplate")
    searchBox:SetHeight(SEARCH_HEIGHT)
    searchBox:SetPoint("TOPLEFT", pane, "TOPLEFT", SEARCH_X, SEARCH_Y)
    searchBox:SetPoint("RIGHT", pane, "RIGHT", SEARCH_RIGHT, 0)
    searchBox:SetAutoFocus(false)
    searchBox.Instructions:SetText(L["interface.encyclopedia.searchPage"])
    searchBox:HookScript("OnTextChanged", OnSearchTextChanged)
    searchBox:Hide()
    Details.SearchBox = searchBox

    scroll = CreateFrame("ScrollFrame", nil, pane)
    scroll:SetPoint("TOPLEFT", SCROLL_INSET, -SCROLL_INSET)
    scroll:SetPoint("BOTTOMRIGHT", -SCROLL_INSET, SCROLL_INSET)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        local offset = math.max(0, math.min(range, self:GetVerticalScroll() - delta * WHEEL_STEP))
        self:SetVerticalScroll(offset)
    end)

    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    Details.ScrollFrame = scroll
    pools.text = CreateFontStringPool(content, "ARTWORK", 0, "GameFontHighlight")
    pools.divider = CreateTexturePool(content, "ARTWORK", 0)

    emptyText = pane:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    emptyText:SetPoint("CENTER")
    emptyText:SetText(L["interface.encyclopedia.nothingShown"])

    CreateHeader()
end

-- The text the pane says while it shows no entry (a tab's own hint), nil
-- for the default one.
function Details:SetEmptyText(text)
    if emptyText then
        emptyText:SetText(text or L["interface.encyclopedia.nothingShown"])
    end
end

-- The text said while no entry is shown, nil while one is (for tests).
function Details:GetEmptyText()
    return emptyText and emptyText:IsShown() and emptyText:GetText() or nil
end

-- Shows the entry `id` of `kind` (nil: none). `ids`: every ID of a grouped
-- name, shown as one entry (Sources:GetGroup), or nil.
function Details:Show(kind, id, ids)
    -- A spell's page is one rank's: its ranks are a section of it.
    if kind == "spell" and ids and #ids > 1 then
        id, ids = RankForPlayer(ids), nil
    end
    -- The same entry shown again (its data loaded) keeps its search.
    local same = shown ~= nil and shown.kind == kind and shown.id == id
    shown = kind and (Encyclopedia.Sources:GetGroup(kind, ids or { id }) or { kind = kind, id = id, links = {} }) or nil
    leadsExpanded = false
    lootExpanded = {}
    if searchBox and not same then
        SetSearch("")
        wipe(folded)
        -- The keyboard back to the game: a link followed, not a search going on.
        searchBox:ClearFocus()
    end
    self:Refresh()
end

-- The entry's own lines and facts, by kind.
local function DrawBody(record)
    if record.kind == "item" then
        Encyclopedia.ItemBlock:Draw(Layout, record)
    elseif record.kind == "spell" then
        Encyclopedia.SpellBlock:Draw(Layout, record)
    elseif record.kind == "npc" then
        DrawNPC(record)
    elseif record.kind == "object" then
        DrawObject(record)
    elseif record.kind == "dungeon" then
        Encyclopedia.DungeonPage:Draw(Layout, record, callbacks.open)
    end
end

function Details:Refresh()
    if not pane then
        return
    end
    ReleaseAll()
    wipe(shownText)
    wipe(linkRows)
    wipe(rankRows)
    wipe(chainRows)
    wipe(lootMoreButtons)
    Details.ChainMoreButton = nil
    emptyText:SetShown(shown == nil)
    content:SetShown(shown ~= nil)
    if not shown then
        LayOutSearch(false)
        return
    end
    local record = shown
    content:SetWidth(pane:GetWidth() - SCROLL_INSET * 2)
    Layout.top = 0
    -- The rows the page lists, and those of them its search found (Layout:Filter).
    Layout.listed, Layout.found = 0, 0
    DrawHeader(record)
    -- Searched, the page is its rows: those found, under their sections.
    local searching = Layout:IsSearching()
    if not searching then
        DrawBody(record)
    end
    if record.kind == "spell" then
        DrawRanks(record)
    elseif record.kind == "quest" then
        DrawQuest(record)
    end
    Encyclopedia.Places:Draw(Layout, record)
    Encyclopedia.Places:DrawFishing(Layout, record)
    DrawSections(record)
    if record.kind == "dungeon" then
        DrawDungeon(record)
    end
    if searching and Layout.found == 0 then
        Layout:Gap(FACTS_MARGIN)
        Layout:Text(L["interface.encyclopedia.noResults"], "GameFontDisable")
    end
    content:SetHeight(Layout.top + PADDING)
    LayOutSearch(searching or Layout.listed >= SEARCH_FROM)
    scroll:SetVerticalScroll(0)
end

-- Draws the entry shown again, scrolled to `offset` (clamped to its height).
local function RefreshAt(offset)
    Details:Refresh()
    scroll:SetVerticalScroll(math.min(offset, math.max(0, content:GetHeight() - scroll:GetHeight())))
end

-- Search ----------------------------------------------------------------------------

-- Reads the linked entries of the entry shown (the search reads their names),
-- a frame's share of them: one read finds a line in megabytes of text, and a
-- chest holds hundreds. Returns whether all are read (their records are kept:
-- at once from then on).
local function ReadLinked()
    if not reading or reading.record ~= shown then
        local links = {}
        for _, list in pairs(shown.links) do
            for _, link in ipairs(list) do
                links[#links + 1] = link
            end
        end
        reading = { record = shown, links = links, position = 1 }
    end
    budget:Start()
    while reading.position <= #reading.links do
        local link = reading.links[reading.position]
        reading.position = reading.position + 1
        Encyclopedia.Sources:Get(link.kind, link.id)
        if budget:Spent() then
            return false
        end
    end
    return true
end

-- The page drawn with what is typed, from its top, once its linked entries
-- are read: over the next frames until then.
local function Search()
    searchQueued = false
    if not shown or typed == (applied and applied.text or "") then
        return
    end
    if typed ~= "" and not ReadLinked() then
        searchQueued = true
        C_Timer.After(0, Search)
        return
    end
    applied = typed ~= "" and ns:PrepareSearch(typed) or nil
    RefreshAt(0)
end

-- On the frame after the last keystroke.
function OnSearchTextChanged(box)
    local text = ns:FoldSearchText(box:GetText())
    if text == typed then
        return
    end
    typed = text
    if not searchQueued then
        searchQueued = true
        C_Timer.After(0, Search)
    end
end

-- Draws the entry shown again where it was scrolled to: the player's progress
-- changed (progress.lua), or a chain's And N more was clicked.
function Details:Redraw()
    if not pane or not shown then
        return
    end
    RefreshAt(scroll:GetVerticalScroll())
end

-- How the entry shown is seen: where it is scrolled to, whether the quests
-- it leads to, or a dungeon's rare drops, are listed (their line clicked),
-- and what its page is searched for. Kept by a tab left, put back as it shows
-- again (Restore).
function Details:GetView()
    return {
        scroll = scroll and scroll:GetVerticalScroll() or 0,
        leadsExpanded = leadsExpanded,
        lootExpanded = lootExpanded,
        search = searchBox and searchBox:GetText() or "",
    }
end

-- The entry shown (just shown again) seen as `view` (GetView's) left it;
-- without one (a tab's first page), as any entry first is: the search of
-- another tab showing the same entry isn't this one's.
function Details:Restore(view)
    if not pane or not shown then
        return
    end
    if not view then
        if typed ~= "" then
            SetSearch("")
            self:Refresh()
        end
        return
    end
    leadsExpanded = view.leadsExpanded
    lootExpanded = view.lootExpanded or {}
    -- (its linked entries were read when it was searched: nothing to wait for)
    SetSearch(view.search or "")
    RefreshAt(view.scroll)
end

-- The entry shown: its record, or nil.
function Details:GetShown()
    return shown
end

-- Every text shown, one per line (for tests).
function Details:GetText()
    return table.concat(shownText, "\n")
end

-- The rows of the links shown, in order (for tests).
function Details:GetLinkRows()
    return { unpack(linkRows) }
end

-- The lines showing and hiding a dungeon's rare drops, in order (for tests).
function Details:GetLootMoreButtons()
    return { unpack(lootMoreButtons) }
end

-- The rows of a spell's ranks shown, in order (for tests).
function Details:GetRankRows()
    return { unpack(rankRows) }
end

-- The rows of a quest's chain shown, in order (for tests).
function Details:GetChainRows()
    return { unpack(chainRows) }
end
