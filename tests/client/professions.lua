-- The fake client's professions: skills, recipes, the profession window, reagents.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...
local StripColors = client.StripColors

-- Professions the player has learned, by GetProfessions slot (1-2 primary, then
-- First Aid, Fishing, Cooking...): { skillLine, rank, maxRank (its skill cap:
-- 300 by default), modifier, spell, crafting, spellName }. Empty slots are nil. spell: its first spellbook
-- item's spell, named spellName (in Forever, often a camp spell: Fishing's
-- is « Appât appâteur »), else like the profession; crafting: that spell opens
-- a crafting window, which casting it opens: world.openedProfession, its
-- skill line.
world.professions = {}
-- Spells the player knows (IsPlayerSpell), as a set: Poisons (2842) for one.
world.playerSpells = {}
-- The open profession window: the recipe IDs its list shows, and which of
-- every recipe the player has learned.
world.tradeSkillList = {}
world.learnedRecipes = {}
-- Names of profession recipe spells (game text, the same in every locale here).
world.recipeNames = {}

local PROFESSION_SLOTS = 7
local PROFESSION_NAMES = {
    enUS = {
        [40] = "Poisons",
        [129] = "First Aid",
        [164] = "Blacksmithing",
        [165] = "Leatherworking",
        [171] = "Alchemy",
        [182] = "Herbalism",
        [185] = "Cooking",
        [186] = "Mining",
        [197] = "Tailoring",
        [202] = "Engineering",
        [333] = "Enchanting",
        [356] = "Fishing",
        [393] = "Skinning",
    },
    frFR = {
        [40] = "Poisons",
        [129] = "Secourisme",
        [164] = "Forge",
        [165] = "Travail du cuir",
        [171] = "Alchimie",
        [182] = "Herboristerie",
        [185] = "Cuisine",
        [186] = "Minage",
        [197] = "Couture",
        [202] = "Ingénierie",
        [333] = "Enchantement",
        [356] = "Pêche",
        [393] = "Dépeçage",
    },
}

function IsPlayerSpell(spellID)
    return world.playerSpells[spellID] == true
end

-- One index per slot, nil for empty ones, like the client.
function GetProfessions()
    local indices = {}
    for slot = 1, PROFESSION_SLOTS do
        indices[slot] = world.professions[slot] and slot or nil
    end
    return unpack(indices, 1, PROFESSION_SLOTS)
end

-- The professions' spellbook items come after the tabs' (C_SpellBook): those
-- of the profession of slot n from PROFESSION_SPELL_OFFSET +
-- (n - 1) * PROFESSION_SPELL_STRIDE + 1 on.
local PROFESSION_SPELL_OFFSET = 1000
local PROFESSION_SPELL_STRIDE = 10

-- name, texture, rank, maxRank, numSpells, spellOffset, skillLine, rankModifier, ...
-- (profession.modifier: skill bonuses, racial ones; profession.spells: its
-- spells after its own, profession.spell).
function GetProfessionInfo(index)
    local profession = assert(world.professions[index], "no profession at " .. tostring(index))
    local name = PROFESSION_NAMES[TEST_LOCALE][profession.skillLine]
    local spellOffset = PROFESSION_SPELL_OFFSET + (index - 1) * PROFESSION_SPELL_STRIDE
    local numSpells = 1 + #(profession.spells or {})
    return name,
        136240,
        profession.rank or 1,
        profession.maxRank or 300,
        numSpells,
        spellOffset,
        profession.skillLine,
        profession.modifier or 0
end

-- The profession whose spell is `spellID`, or nil.
local function ProfessionOfSpell(spellID)
    for _, profession in pairs(world.professions) do
        if profession.spell == spellID then
            return profession
        end
    end
end

C_TradeSkillUI = {
    CanTradeSkillShowCraftingUI = function(spellID)
        local profession = ProfessionOfSpell(spellID)
        return profession ~= nil and profession.crafting == true
    end,
    GetTradeSkillDisplayName = function(skillLineID)
        return (assert(PROFESSION_NAMES[TEST_LOCALE][skillLineID], "no profession " .. tostring(skillLineID)))
    end,
    GetFilteredRecipeIDs = function()
        return world.tradeSkillList
    end,
    GetRecipeInfo = function(recipeID)
        return { recipeID = recipeID, learned = world.learnedRecipes[recipeID] == true }
    end,
    -- The profession of every recipe: world.professionSkill.
    GetProfessionInfoByRecipeID = function()
        return {
            skillLevel = world.professionSkill.level,
            skillModifier = world.professionSkill.modifier,
            maxSkillLevel = 300,
        }
    end,
    -- The reagent slots of a recipe: world.recipeSchematics[recipeID] ({ world:Reagent(...), ... }),
    -- its name world.recipeNames[recipeID].
    GetRecipeSchematic = function(recipeID)
        return {
            recipeID = recipeID,
            name = world.recipeNames[recipeID],
            reagentSlotSchematics = world.recipeSchematics[recipeID] or {},
        }
    end,
    -- Tracking, per character: world.trackedRecipes[isRecraft][recipeID]. A change
    -- fires TRACKED_RECIPE_UPDATE at once (recipeID, tracked), even when nothing changed.
    IsRecipeTracked = function(recipeID, isRecraft)
        return world.trackedRecipes[isRecraft == true][recipeID] == true
    end,
    SetRecipeTracked = function(recipeID, tracked, isRecraft)
        world.trackedRecipes[isRecraft == true][recipeID] = tracked and true or nil
        world:Fire("TRACKED_RECIPE_UPDATE", recipeID, tracked)
    end,
    -- A recipe's chat link, named world.recipeNames[recipeID].
    GetRecipeLink = function(recipeID)
        return ("|cffffd000|Henchant:%d|h[%s]|h|r"):format(recipeID, world.recipeNames[recipeID] or "")
    end,
    GetRecipesTracked = function(isRecraft)
        local recipeIDs = {}
        for recipeID in pairs(world.trackedRecipes[isRecraft == true]) do
            table.insert(recipeIDs, recipeID)
        end
        table.sort(recipeIDs)
        return recipeIDs
    end,
}

world.trackedRecipes = { [false] = {}, [true] = {} }

-- Blizzard_FrameXMLUtil's ProfessionsUtil: the parts the recipe tracker uses.
-- Variable quantities aren't modelled.
ProfessionsUtil = {
    GetRecipeSchematic = function(recipeID, isRecraft)
        local schematic = C_TradeSkillUI.GetRecipeSchematic(recipeID, isRecraft)
        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            function slot:GetQuantityRequired()
                return self.quantityRequired
            end
            function slot:IsVariableQuantityReagent()
                return false
            end
        end
        return schematic
    end,
    IsReagentSlotRequired = function(slot)
        return slot.required
    end,
    IsReagentSlotBasicRequired = function(slot)
        return slot.reagentType == Enum.CraftingReagentType.Basic and slot.required
    end,
    -- The bags' count (ItemUtil.GetCraftingReagentCount).
    AccumulateReagentsInPossession = function(reagents)
        local count = 0
        for _, reagent in ipairs(reagents) do
            count = count + C_Item.GetItemCount(reagent.itemID)
        end
        return count
    end,
}

world.recipeSchematics = {}

-- The skill of the profession window's profession, and its bonuses (racial).
world.professionSkill = { level = 1, modifier = 0 }

-- The profession window lists `recipeIDs` (learned per world.learnedRecipes).
function world:ShowTradeSkillList(recipeIDs)
    self.tradeSkillList = recipeIDs
    self:Fire("TRADE_SKILL_LIST_UPDATE")
end

-- Professions: the player opens the professions window for the first time,
-- which loads Blizzard_ProfessionsTemplates and its reagent slot mixin.
function world:LoadProfessions()
    ProfessionsReagentSlotMixin = {
        -- The real Update fills the slot unless items are loading: the name
        -- ("0/1 Linen") is rewritten every time.
        Update = function(slot)
            if not slot.loading then
                local schematic = slot.reagentSlotSchematic
                slot.Name:SetText(("0/%d %s"):format(schematic.quantityRequired, schematic.reagents[1].itemID))
            end
        end,
        IsLoading = function(slot)
            return slot.loading == true
        end,
        GetReagentSlotSchematic = function(slot)
            return slot.reagentSlotSchematic
        end,
    }
    -- Recipe ranks aren't modelled: a recipe is its only rank.
    Professions = {
        GetHighestLearnedRecipe = function(recipeInfo)
            return recipeInfo.learned and recipeInfo or nil
        end,
    }
    self.loadedAddOns.Blizzard_ProfessionsTemplates = true
    self:Fire("ADDON_LOADED", "Blizzard_ProfessionsTemplates")
end

-- The profession window (Blizzard_Professions, load-on-demand, after the
-- templates): its crafting page's schematic form, showing the recipe icon,
-- name (OutputText) and favorite star, and its craft count box, which shows
-- world.craftCount (0, disabled, while the bags lack reagents).
world.craftCount = 0
function world:LoadProfessionsWindow()
    if not Professions then
        self:LoadProfessions()
    end
    ProfessionsFrame = CreateFrame("Frame")
    local page = CreateFrame("Frame", nil, ProfessionsFrame)
    local form = CreateFrame("Frame", nil, page)
    form.OutputIcon = CreateFrame("Button", nil, form)
    form.OutputText = form:CreateFontString()
    form.FavoriteButton = CreateFrame("CheckButton", nil, form)
    form.FavoriteButton:Hide()
    form.TrackRecipeCheckbox = CreateFrame("CheckButton", nil, form)
    page.RecipeList = CreateFrame("Frame", nil, page)
    function form:GetRecipeInfo()
        return self.currentRecipeInfo
    end
    page.SchematicForm = form
    page.CreateMultipleInputBox = {
        GetValue = function()
            return world.craftCount
        end,
    }
    ProfessionsFrame.CraftingPage = page
    self.loadedAddOns.Blizzard_Professions = true
    self:Fire("ADDON_LOADED", "Blizzard_Professions")
end

-- The player selects a recipe ({ recipeID, name, learned }) in the profession
-- window, opening it first. Like the form's Init, the star shows for learned
-- recipes, beside the name, or in the form's corner when `minimized`; then the
-- list's selection event fires, and a frame passes.
function world:SelectRecipe(recipeInfo, minimized)
    if not ProfessionsFrame then
        self:LoadProfessionsWindow()
    end
    local form = ProfessionsFrame.CraftingPage.SchematicForm
    form.currentRecipeInfo = recipeInfo
    local favorite = form.FavoriteButton
    favorite:SetShown(recipeInfo.learned == true)
    favorite:ClearAllPoints()
    if minimized then
        favorite:SetPoint("TOPRIGHT", -10, -10)
    else
        favorite:SetPoint("LEFT", form.OutputText, "RIGHT", 4, 1)
    end
    EventRegistry:TriggerEvent("ProfessionsRecipeListMixin.Event.OnRecipeSelected", recipeInfo)
    self:NextFrame()
end

-- A recipe's row in the shown profession window's list (opening it first):
-- like the client's tree list, its GetElementData() is a node whose GetData()
-- holds the recipe.
local function RecipeRow(recipeInfo)
    if not ProfessionsFrame then
        world:LoadProfessionsWindow()
    end
    ProfessionsFrame:Show()
    local row = CreateFrame("Button", nil, ProfessionsFrame.CraftingPage.RecipeList)
    local node = {
        GetData = function()
            return { recipeInfo = recipeInfo }
        end,
    }
    row.GetElementData = function()
        return node
    end
    return row
end

-- Shift Left Click on a recipe's row in the profession window's list (opening
-- it first), like ProfessionsRecipeListMixin's: toggles the recipe's tracking,
-- with the mouse over the row. Returns the row.
function world:ShiftClickRecipe(recipeInfo)
    local row = RecipeRow(recipeInfo)
    self.mouseFoci = { row }
    self.hardware = self.hardware + 1
    local tracked = C_TradeSkillUI.IsRecipeTracked(recipeInfo.recipeID, false)
    C_TradeSkillUI.SetRecipeTracked(recipeInfo.recipeID, not tracked, false)
    self.hardware = self.hardware - 1
    return row
end

-- Right Click on a learned recipe's row in the profession window's list
-- (opening it first), like ProfessionsRecipeListMixin's: a menu on the row
-- holding only (Un)Favorite (world.favoriteRecipes). Its entries.
world.favoriteRecipes = {}
BATTLE_PET_FAVORITE = "Set Favorite"
BATTLE_PET_UNFAVORITE = "Remove Favorite"
function world:OpenRecipeListMenu(recipeInfo)
    local recipeID = recipeInfo.recipeID
    MenuUtil.CreateContextMenu(RecipeRow(recipeInfo), function(_, rootDescription)
        rootDescription:SetTag("MENU_PROFESSIONS_RECIPE_LIST_FAVORITE")
        local favorite = world.favoriteRecipes[recipeID] == true
        rootDescription:CreateButton(favorite and BATTLE_PET_UNFAVORITE or BATTLE_PET_FAVORITE, function()
            world.favoriteRecipes[recipeID] = not favorite or nil
        end)
    end)
    return self.contextMenu.root.children
end

-- Clicks the form's "Track recipe" checkbox for the selected recipe (select
-- one first), like its OnClick.
function world:ClickTrackCheckbox()
    local form = ProfessionsFrame.CraftingPage.SchematicForm
    local checkbox = form.TrackRecipeCheckbox
    self.mouseFoci = { checkbox }
    self.hardware = self.hardware + 1
    checkbox:SetChecked(not checkbox:GetChecked())
    C_TradeSkillUI.SetRecipeTracked(form:GetRecipeInfo().recipeID, checkbox:GetChecked(), false)
    self.hardware = self.hardware - 1
end

-- The number of crafts picker, if shown.
function world:CountPicker()
    local picker = _G.ForeverEnhancedCraftCountPicker
    return picker and picker:IsVisible() and picker or nil
end

-- Types `text` over the picker's count, focused (what the edit box would show).
function world:TypeInCountPicker(text)
    local picker = assert(self:CountPicker(), "picker shown")
    assert(self.focus == picker.Count, "count focused")
    picker.Count:SetText(text)
    picker.Count:RunScript("OnTextChanged", true)
end

-- Clicks one of the picker's buttons: "OkayButton", "CancelButton", "LeftButton", "RightButton".
function world:ClickCountPicker(key)
    local picker = assert(self:CountPicker(), "picker shown")
    local button = picker[key]
    assert(button:IsEnabled(), key .. " enabled")
    self.hardware = self.hardware + 1
    button:RunScript("OnClick", "LeftButton")
    self.hardware = self.hardware - 1
end

-- The player crafts recipeID once: the cast succeeds (a recipe's ID is its
-- spell's), then the bags change.
function world:Craft(recipeID)
    self:Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. recipeID, recipeID)
    self:Fire("BAG_UPDATE_DELAYED")
    self:NextFrame()
end

-- The player points at the skill-up arrow of a recipe in the profession
-- window's list (recipeInfo: { recipeID, relativeDifficulty }): the lines of
-- GameTooltip. Like ProfessionsRecipeListRecipeMixin, the arrow (row.SkillUps)
-- owns the tooltip, which gets Blizzard's line through GameTooltip_AddNormalLine.
function world:HoverSkillUpArrow(recipeInfo)
    if not Professions then
        self:LoadProfessions()
    end
    local row = CreateFrame("Button")
    row.SkillUps = CreateFrame("Button", nil, row)
    local node = {
        GetData = function()
            return { recipeInfo = recipeInfo }
        end,
    }
    row.GetElementData = function()
        return node
    end
    GameTooltip.owner = row.SkillUps
    self.tooltipLines = {}
    GameTooltip_AddNormalLine(GameTooltip, "High chance of gaining skill")
    GameTooltip.owner = nil
    return self.tooltipLines
end

-- A basic reagent: { reagents = { { itemID } }, quantityRequired, reagentType }.
function world:Reagent(itemID, quantityRequired)
    return {
        reagents = { { itemID = itemID } },
        quantityRequired = quantityRequired,
        reagentType = Enum.CraftingReagentType.Basic,
        required = true,
    }
end

-- A recipe shows a reagent slot: a pooled slot (reused when given), filled the
-- client's way. The mixin is copied into the slot when it is created.
function world:ShowReagentSlot(schematic, slot, loading)
    if not slot then
        slot = Mixin(CreateFrame("Frame"), ProfessionsReagentSlotMixin)
        slot.Name = slot:CreateFontString()
        slot.Button = CreateFrame("ItemButton", nil, slot)
    end
    slot.reagentSlotSchematic = schematic
    slot.loading = loading
    slot:Update()
    return slot
end

-- The bank mark a reagent slot shows: "none", "icon", "count <n>" or
-- "line <text>" (the line under the name, without its color codes).
function world:ReagentMark(slot)
    local name = slot.Name:GetText()
    local line = name:match("\n(.*)$")
    if line then
        return "line " .. StripColors(line)
    end
    for _, frame in ipairs(self.frames) do
        if frame.parent == slot.Button and frame.shown then
            for _, texture in ipairs(self.textures) do
                if texture.owner == frame and texture.shown then
                    return "icon"
                end
            end
            for _, fontString in ipairs(self.fontStrings) do
                if fontString.owner == frame and fontString.shown then
                    return "count " .. fontString.text
                end
            end
        end
    end
    return "none"
end

client.PROFESSION_NAMES = PROFESSION_NAMES
client.PROFESSION_SPELL_OFFSET = PROFESSION_SPELL_OFFSET
client.PROFESSION_SPELL_STRIDE = PROFESSION_SPELL_STRIDE
client.ProfessionOfSpell = ProfessionOfSpell
