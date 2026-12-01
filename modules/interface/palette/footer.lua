-- The palette's footer: a darker bar under the list. On the right, what the
-- keys do on the pick, each dim word beside its key in white: what Enter
-- does ("Show in bags Enter"), then the palette key's "Actions Ctrl-K"
-- (Escape's "Back" while the actions show); on the left, where the pick
-- comes from (its plugin's title), or, while nothing is typed, the prefixes
-- of the plugins searched only after theirs, each white before its plugin's
-- dim title ("? Encyclopedia  # Options"). A key turns gold a moment when
-- the player should press it (a click that can't run what Enter would).

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

local Footer = {}
Palette.Footer = Footer

Footer.HEIGHT = 24
-- From the bar's edges to its texts, and between the texts and caps.
local INSET = 8
local GAP = 4
local GROUP_GAP = 10
-- The texts sit this far below the bar's middle: the divider takes its top
-- pixel, and small fonts leave more room above their letters than below.
local TEXT_Y = -1.5
local SEPARATOR_HEIGHT = 12
local FLASH_SECONDS = 0.6

local bar, context, enterLabel, enterKeyText, separator, moreLabel, moreKeyText
local flashTimer
-- The prefixes' texts, reused: { key, label } pairs.
local prefixTexts = {}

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
    enterLabel = CreateLabel("GameFontDisableSmall")
    enterKeyText = CreateLabel("GameFontHighlightSmall")
    separator = bar:CreateTexture(nil, "ARTWORK")
    separator:SetColorTexture(1, 1, 1, 0.15)
    separator:SetSize(1, SEPARATOR_HEIGHT)
    moreLabel = CreateLabel("GameFontDisableSmall")
    moreKeyText = CreateLabel("GameFontHighlightSmall")
    return bar
end

-- Sets a key's name; returns its width.
local function SetKey(key, text)
    key:SetText(text)
    return key:GetStringWidth()
end

-- Lays the shown regions out from the right, each `gap` left of the last.
local function LayOut(regions)
    local x = -INSET
    for _, region in ipairs(regions) do
        local widget, width, gap = region[1], region[2], region[3]
        widget:ClearAllPoints()
        widget:SetPoint("RIGHT", bar, "RIGHT", x, TEXT_Y)
        widget:Show()
        x = x - width - gap
    end
    context:ClearAllPoints()
    context:SetPoint("LEFT", bar, "LEFT", INSET, TEXT_Y)
    context:SetPoint("RIGHT", bar, "RIGHT", x, TEXT_Y)
end

-- The prefixes from the left: each key, then its plugin's title.
local function LayOutPrefixes(prefixes)
    local x = INSET
    for index, prefix in ipairs(prefixes) do
        local texts = prefixTexts[index]
        if not texts then
            texts = { key = CreateLabel("GameFontHighlightSmall"), label = CreateLabel("GameFontDisableSmall") }
            prefixTexts[index] = texts
        end
        texts.key:SetText(prefix.key)
        texts.label:SetText(prefix.text)
        for _, widget in ipairs({ texts.key, texts.label }) do
            widget:ClearAllPoints()
            widget:SetPoint("LEFT", bar, "LEFT", x, TEXT_Y)
            widget:Show()
            x = x + widget:GetStringWidth() + (widget == texts.key and GAP or GROUP_GAP)
        end
    end
    for index = #prefixes + 1, #prefixTexts do
        prefixTexts[index].key:Hide()
        prefixTexts[index].label:Hide()
    end
end

-- What the footer says: `from` (left: where the pick comes from), or
-- `prefixes` instead ({ { key, text } }: a prefix and its plugin's title),
-- what Enter does (`enterText`, beside `enterKey`), and the other key's
-- (`moreText` beside `moreKey`). A text left nil hides its part.
function Footer:Set(from, enterText, enterKey, moreText, moreKey, prefixes)
    for _, widget in ipairs({ enterLabel, enterKeyText, separator, moreLabel, moreKeyText }) do
        widget:Hide()
    end
    local regions = {}
    if moreText then
        moreLabel:SetText(moreText)
        table.insert(regions, { moreKeyText, SetKey(moreKeyText, moreKey), GAP })
        table.insert(regions, { moreLabel, moreLabel:GetStringWidth(), GROUP_GAP })
    end
    if enterText then
        if moreText then
            table.insert(regions, { separator, 1, GROUP_GAP })
        end
        enterLabel:SetText(enterText)
        table.insert(regions, { enterKeyText, SetKey(enterKeyText, enterKey), GAP })
        table.insert(regions, { enterLabel, enterLabel:GetStringWidth(), GROUP_GAP })
    end
    prefixes = prefixes or {}
    context:SetText(#prefixes == 0 and from or "")
    LayOut(regions)
    LayOutPrefixes(prefixes)
end

-- Turns Enter's key gold a moment: what the player clicked runs from Enter.
function Footer:FlashEnter()
    enterKeyText:SetTextColor(NORMAL_FONT_COLOR:GetRGB())
    if flashTimer then
        flashTimer:Cancel()
    end
    flashTimer = C_Timer.NewTimer(FLASH_SECONDS, function()
        flashTimer = nil
        enterKeyText:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB())
    end)
end

-- What it says (for tests): the left text, Enter's text and key, the other's.
function Footer:GetTexts()
    local function Shown(widget, text)
        return widget:IsShown() and text or nil
    end
    return context:GetText(),
        Shown(enterLabel, enterLabel:GetText()),
        Shown(enterKeyText, enterKeyText:GetText()),
        Shown(moreLabel, moreLabel:GetText()),
        Shown(moreKeyText, moreKeyText:GetText())
end

-- Whether the bar shows (for tests).
function Footer:IsShown()
    return bar:IsShown()
end

-- The prefixes shown, "? Encyclopedia, # Options" (for tests).
function Footer:GetPrefixes()
    local shown = {}
    for _, texts in ipairs(prefixTexts) do
        if texts.key:IsShown() then
            table.insert(shown, texts.key:GetText() .. " " .. texts.label:GetText())
        end
    end
    return table.concat(shown, ", ")
end

-- Whether Enter's key is lit (for tests).
function Footer:IsEnterFlashing()
    return flashTimer ~= nil
end
