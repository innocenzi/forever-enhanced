-- Entry rows: how lists of things look across the addon (the encyclopedia's
-- lists and details, the command palette's results): a framed icon, a name
-- with a grey line under it, and on the right a value with a note under it.
--
-- Framed icons are drawn as the game draws them: a portrait in the
-- Adventure Guide's gold ring (its map pins' 36 px portrait in a 50 px ring),
-- an item in its quality's border, any other icon in a grey border; a mark
-- (a quest's) unframed in the icon's middle, at its own proportions; a check
-- in the icon's corner (a spell known).
--
-- Rows are lit like the friends list's rows under the mouse. Two lines sit
-- close together, centered on the row; a line alone, centered. Both sides of
-- a line are anchored by the same edge, else they pull it apart.

local _, ns = ...

local EntryRows = {}
ns.EntryRows = EntryRows

local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local RING = "Interface\\EncounterJournal\\UI-EncounterJournalTextures"
local RING_COORDS = { 0.84960938, 0.97070313, 0.42871094, 0.48828125 }
local RING_SCALE = 50 / 36
local BORDER = "Interface\\Common\\WhiteIconFrame"
local BORDER_GREY = 0.45
-- A mark's height, as a share of the icon's.
local MARK_SCALE = 0.62
-- The corner check, as a share of the icon's size, and how far past its
-- corner it sits.
local KNOWN_SCALE, KNOWN_OVERHANG = 0.5, 3

-- What lights a row (or a button like one) under the mouse.
EntryRows.HIGHLIGHT_TEXTURE = "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar"
-- The row picked, lit like the friends list's: blue, light enough to read
-- the grey line through.
local SELECTED_TEXTURE = "Interface\\FriendsFrame\\UI-FriendsFrame-HighlightBar-Blue"
-- The grey line under a name, readable on a highlighted row too.
EntryRows.SUBTITLE_COLOR = CreateColor(0.72, 0.72, 0.72)
-- The ready check's check: a completed quest, a spell known.
EntryRows.CHECK_MARK = "Interface\\RaidFrame\\ReadyCheck-Ready"
-- A check after a text (a spell's rank known), as tall as the text.
EntryRows.CHECK_TEXT = ("|T%s:0|t"):format(EntryRows.CHECK_MARK)

-- From the icon to the texts, and from the texts to the value.
local ROW_GAP = 8
-- From the row's edge to its texts: on the left without an icon, on the right.
local ROW_LEFT_INSET, ROW_RIGHT_INSET = 6, 4
-- Two lines sit this far above and below the row's middle.
local LINE_OFFSET = 1

-- r, g, b of a color: a ColorMixin, or a plain { r, g, b } (the quest
-- difficulty colors, the tooltip data's); white for none.
function EntryRows:RGB(color)
    if not color then
        return 1, 1, 1
    elseif color.GetRGB then
        return color:GetRGB()
    end
    return color.r or 1, color.g or 1, color.b or 1
end

-- Icons -------------------------------------------------------------------------

-- Round (a portrait, as Blizzard draws faces) or square. The texture keeps
-- its round mask (created on first use) and whether it is applied, in a
-- weak-keyed table.
local masks = setmetatable({}, { __mode = "k" })
local rounded = setmetatable({}, { __mode = "k" })

function EntryRows:SetRound(texture, round)
    local mask = masks[texture]
    if round and not mask then
        mask = texture:GetParent():CreateMaskTexture()
        mask:SetTexture(PORTRAIT_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(texture)
        masks[texture] = mask
    end
    if mask and round ~= (rounded[texture] == true) then
        if round then
            texture:AddMaskTexture(mask)
        else
            texture:RemoveMaskTexture(mask)
        end
        rounded[texture] = round
    end
end

-- Adds an icon of `size` to `frame`, centered on its LEFT at `x` (or on its
-- CENTER when x is nil): frame.Icon, frame.Ring, frame.Border, frame.Mark
-- (in the icon's middle), frame.Known (a check, in its corner).
function EntryRows:CreateFramedIcon(frame, size, x)
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    if x then
        icon:SetPoint("LEFT", x, 0)
    else
        icon:SetPoint("CENTER")
    end
    local ring = frame:CreateTexture(nil, "OVERLAY")
    ring:SetTexture(RING)
    ring:SetTexCoord(unpack(RING_COORDS))
    ring:SetSize(size * RING_SCALE, size * RING_SCALE)
    ring:SetPoint("CENTER", icon)
    local border = frame:CreateTexture(nil, "OVERLAY")
    border:SetTexture(BORDER)
    border:SetAllPoints(icon)
    local mark = frame:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("CENTER", icon)
    mark:Hide()
    frame.markSize = size * MARK_SCALE
    local known = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    known:SetTexture(self.CHECK_MARK)
    known:SetSize(size * KNOWN_SCALE, size * KNOWN_SCALE)
    known:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", KNOWN_OVERHANG, -KNOWN_OVERHANG)
    known:Hide()
    frame.Icon, frame.Ring, frame.Border, frame.Mark, frame.Known = icon, ring, border, mark, known
end

-- Shows or hides the check in the corner of a frame of CreateFramedIcon.
function EntryRows:ShowKnown(frame, known)
    frame.Known:SetShown(known)
end

-- Draws a mark on a frame of CreateFramedIcon (the icon left empty): an
-- atlas at its own proportions, as tall as a mark is, or a texture as a
-- square; grey when `desaturated`. Nil hides it.
function EntryRows:SetMark(frame, atlas, texture, desaturated)
    local mark, size = frame.Mark, frame.markSize
    mark:SetShown(atlas ~= nil or texture ~= nil)
    if texture then
        mark:SetTexture(texture)
        mark:SetSize(size, size)
    elseif atlas then
        mark:SetAtlas(atlas)
        local info = C_Texture.GetAtlasInfo(atlas)
        local scale = info and size / math.max(info.width, info.height, 1)
        if scale then
            mark:SetSize(info.width * scale, info.height * scale)
        else
            mark:SetSize(size, size)
        end
    end
    mark:SetDesaturated(desaturated == true)
end

-- The icon's frame: the gold ring around a portrait, else a border (none
-- around a mark), colored (r, g, b: an item's quality) or grey.
function EntryRows:SetIconFrame(frame, portrait, marked, r, g, b)
    frame.Ring:SetShown(portrait)
    frame.Border:SetShown(not portrait and not marked)
    if r then
        frame.Border:SetVertexColor(r, g, b)
    else
        frame.Border:SetVertexColor(BORDER_GREY, BORDER_GREY, BORDER_GREY)
    end
end

-- Rows ----------------------------------------------------------------------------

local function RowText(row, font, justify)
    local text = row:CreateFontString(nil, "ARTWORK", font)
    text:SetJustifyH(justify)
    text:SetWordWrap(false)
    return text
end

-- A row in `parent`: row.Name, row.Subtitle, row.Value and row.Note,
-- row.Crest (hidden: a texture in place of the value, e.g. a faction's), and
-- with an `iconSize`, a framed icon centered on its left at `iconX`.
-- `valueWidth`: the least width of the value's column, for names to end in
-- line in a list whose values vary (levels).
function EntryRows:CreateEntryRow(parent, iconSize, iconX, valueWidth)
    local row = CreateFrame("Button", nil, parent)
    row:SetHighlightTexture(self.HIGHLIGHT_TEXTURE, "ADD")
    if iconSize then
        self:CreateFramedIcon(row, iconSize, iconX)
    end
    row.Name = RowText(row, "GameFontHighlight", "LEFT")
    row.Subtitle = RowText(row, "GameFontHighlightSmall", "LEFT")
    row.Subtitle:SetTextColor(self.SUBTITLE_COLOR:GetRGB())
    row.Value = RowText(row, "GameFontHighlight", "RIGHT")
    row.Note = RowText(row, "GameFontNormalSmall", "RIGHT")
    row.Crest = row:CreateTexture(nil, "ARTWORK")
    row.Crest:Hide()
    row.valueWidth = valueWidth or 0
    return row
end

-- Shows `atlas` (nil hides it) in place of the row's value, `size` px square.
function EntryRows:SetCrest(row, atlas, size)
    if atlas then
        row.Crest:SetAtlas(atlas)
        row.Crest:SetSize(size, size)
        row.crestWidth = size
    end
    row.Crest:SetShown(atlas ~= nil)
end

-- Adds row.Selected to a row of CreateEntryRow: the mark of the row picked,
-- shown by its list.
function EntryRows:AddSelectedTexture(row)
    row.Selected = row:CreateTexture(nil, "BACKGROUND")
    row.Selected:SetAllPoints()
    row.Selected:SetTexture(SELECTED_TEXTURE)
    row.Selected:SetBlendMode("ADD")
    row.Selected:Hide()
end

-- `upper` and `lower` from `leftTo`'s `leftPoint` (at leftX) to the row's
-- RIGHT (at rightX): two lines, or `upper` alone when `lower` is empty.
local function AnchorLines(row, upper, lower, leftTo, leftPoint, leftX, rightX)
    upper:ClearAllPoints()
    lower:ClearAllPoints()
    if (lower:GetText() or "") ~= "" then
        upper:SetPoint("BOTTOMLEFT", leftTo, leftPoint, leftX, LINE_OFFSET)
        upper:SetPoint("BOTTOMRIGHT", row, "RIGHT", rightX, LINE_OFFSET)
        lower:SetPoint("TOPLEFT", leftTo, leftPoint, leftX, -LINE_OFFSET)
        lower:SetPoint("TOPRIGHT", row, "RIGHT", rightX, -LINE_OFFSET)
    else
        upper:SetPoint("LEFT", leftTo, leftPoint, leftX, 0)
        upper:SetPoint("RIGHT", row, "RIGHT", rightX, 0)
    end
end

-- Lays out the texts of a row of CreateEntryRow, once they are set: the
-- value's column as wide as its widest text (or the crest, when shown).
function EntryRows:LayOutEntryRow(row)
    local crestWidth = row.Crest:IsShown() and row.crestWidth or 0
    local valueWidth = math.max(row.valueWidth, crestWidth, row.Value:GetStringWidth(), row.Note:GetStringWidth())
    local valueLeft = -(ROW_RIGHT_INSET + valueWidth)
    AnchorLines(row, row.Value, row.Note, row, "RIGHT", valueLeft, -ROW_RIGHT_INSET)
    if crestWidth > 0 then
        -- Its right edge where the values' is.
        row.Crest:ClearAllPoints()
        row.Crest:SetPoint("RIGHT", row, "RIGHT", -ROW_RIGHT_INSET, 0)
    end
    local nameRight = valueWidth > 0 and valueLeft - ROW_GAP or -ROW_RIGHT_INSET
    if row.Icon then
        AnchorLines(row, row.Name, row.Subtitle, row.Icon, "RIGHT", ROW_GAP, nameRight)
    else
        AnchorLines(row, row.Name, row.Subtitle, row, "LEFT", ROW_LEFT_INSET, nameRight)
    end
end
