-- The palette's footer: a darker bar under the list. On the right, what the
-- keys do on the pick, each word beside its key in a key cap: what Enter
-- does ("Show in bags [Enter]"), then the palette key's "Actions [Ctrl-K]"
-- (Escape's "Back" while the actions show); on the left, where the pick
-- comes from (its plugin's title). A key cap lights up a moment when the
-- player should press it (a click that can't run what Enter would).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Footer = {}
Palette.Footer = Footer

Footer.HEIGHT = 24
-- From the bar's edges to its texts, and between the texts and caps.
local INSET = 8
local GAP = 5
local GROUP_GAP = 10
local CAP_HEIGHT = 15
local CAP_PADDING = 5
local CAP_COLOR = { 1, 1, 1, 0.12 }
local CAP_FLASH_COLOR = { 1, 0.82, 0, 0.45 }
local FLASH_SECONDS = 0.6

local bar, context, enterLabel, enterCap, separator, moreLabel, moreCap
local flashTimer

local function CreateCap()
    local cap = CreateFrame("Frame", nil, bar)
    cap:SetHeight(CAP_HEIGHT)
    cap.Fill = cap:CreateTexture(nil, "BACKGROUND")
    cap.Fill:SetAllPoints()
    cap.Fill:SetColorTexture(unpack(CAP_COLOR))
    cap.Text = cap:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cap.Text:SetPoint("CENTER", cap, "CENTER", 0, 0)
    return cap
end

local function CreateLabel(font)
    local label = bar:CreateFontString(nil, "ARTWORK", font)
    label:SetWordWrap(false)
    return label
end

-- Builds the bar in `parent` (the palette), its own anchors left to it.
function Footer:Create(parent)
    bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(self.HEIGHT)
    local background = bar:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.3)
    local divider = bar:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.08)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", bar, "TOPLEFT")
    divider:SetPoint("TOPRIGHT", bar, "TOPRIGHT")

    context = CreateLabel("GameFontDisableSmall")
    context:SetJustifyH("LEFT")
    enterLabel = CreateLabel("GameFontHighlightSmall")
    enterCap = CreateCap()
    separator = bar:CreateTexture(nil, "ARTWORK")
    separator:SetColorTexture(1, 1, 1, 0.15)
    separator:SetSize(1, CAP_HEIGHT - 3)
    moreLabel = CreateLabel("GameFontDisableSmall")
    moreCap = CreateCap()
    return bar
end

-- Sets the cap's key; returns its width.
local function SetCap(cap, key)
    cap.Text:SetText(key)
    local width = cap.Text:GetStringWidth() + CAP_PADDING * 2
    cap:SetWidth(width)
    return width
end

-- Lays the shown regions out from the right, each `gap` left of the last.
local function LayOut(regions)
    local x = -INSET
    for _, region in ipairs(regions) do
        local widget, width, gap = region[1], region[2], region[3]
        widget:ClearAllPoints()
        widget:SetPoint("RIGHT", bar, "RIGHT", x, 0)
        widget:Show()
        x = x - width - gap
    end
    context:ClearAllPoints()
    context:SetPoint("LEFT", bar, "LEFT", INSET, 0)
    context:SetPoint("RIGHT", bar, "RIGHT", x, 0)
end

-- What the footer says: `from` (left: where the pick comes from), what Enter
-- does (`enterText`, beside `enterKey`), and the other key's (`moreText`
-- beside `moreKey`). A text left nil hides its part.
function Footer:Set(from, enterText, enterKey, moreText, moreKey)
    for _, widget in ipairs({ enterLabel, enterCap, separator, moreLabel, moreCap }) do
        widget:Hide()
    end
    local regions = {}
    if moreText then
        moreLabel:SetText(moreText)
        table.insert(regions, { moreCap, SetCap(moreCap, moreKey), GAP })
        table.insert(regions, { moreLabel, moreLabel:GetStringWidth(), GROUP_GAP })
    end
    if enterText then
        if moreText then
            table.insert(regions, { separator, 1, GROUP_GAP })
        end
        enterLabel:SetText(enterText)
        table.insert(regions, { enterCap, SetCap(enterCap, enterKey), GAP })
        table.insert(regions, { enterLabel, enterLabel:GetStringWidth(), GROUP_GAP })
    end
    context:SetText(from or "")
    LayOut(regions)
end

-- Lights Enter's key cap up a moment: what the player clicked runs from Enter.
function Footer:FlashEnter()
    enterCap.Fill:SetColorTexture(unpack(CAP_FLASH_COLOR))
    if flashTimer then
        flashTimer:Cancel()
    end
    flashTimer = C_Timer.NewTimer(FLASH_SECONDS, function()
        flashTimer = nil
        enterCap.Fill:SetColorTexture(unpack(CAP_COLOR))
    end)
end

-- What it says (for tests): the left text, Enter's text and key, the other's.
function Footer:GetTexts()
    local function Shown(widget, text)
        return widget:IsShown() and text or nil
    end
    return context:GetText(),
        Shown(enterLabel, enterLabel:GetText()),
        Shown(enterCap, enterCap.Text:GetText()),
        Shown(moreLabel, moreLabel:GetText()),
        Shown(moreCap, moreCap.Text:GetText())
end

-- Whether Enter's key cap is lit (for tests).
function Footer:IsEnterFlashing()
    return flashTimer ~= nil
end
