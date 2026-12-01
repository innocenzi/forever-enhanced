-- Blizzard's commands: the key bindings of Forever's Bindings_Camelot.xml (and
-- the group finder's, Blizzard_GroupFinder_VanillaStyle) that open a window
-- or toggle part of the interface, the player's professions, each opening its
-- crafting window, and the game menu's windows without a binding, most useful
-- first. Titles are the game's (bindings' names in the Key Bindings,
-- professions' names on the profession window's tabs), else in locales.lua,
-- with the English names and keywords.

local _, ns = ...

local Palette = ns:GetFeature("interface", "palette")

-- Rogues' Poisons, which GetProfessions() leaves out: its spell opens its window.
local POISONS_SPELL = 2842

local function HasPet()
    return C_SpellBook.HasPetSpells() ~= nil
end

-- The spell opening the window of the player's profession of `skillLine`,
-- and the profession's name, like the profession window's tabs
-- (ProfessionsMixin:RefreshRightTab): its first spellbook item (in Forever, a
-- camp spell named otherwise, cast by ID: Fishing's isn't the cast that
-- fishes). Nothing when not learned, or without a window.
local function ProfessionSpell(skillLine)
    return function()
        for _, index in pairs({ GetProfessions() }) do
            local name, _, _, _, _, spellOffset, line = GetProfessionInfo(index)
            if line == skillLine then
                local item = C_SpellBook.GetSpellBookItemInfo(spellOffset + 1, Enum.SpellBookSpellBank.Player)
                local spellID = item and item.spellID
                if spellID and C_TradeSkillUI.CanTradeSkillShowCraftingUI(spellID) then
                    return spellID, name
                end
            end
        end
    end
end

local function PoisonsSpell()
    return IsPlayerSpell(POISONS_SPELL) and POISONS_SPELL or nil
end

-- The game menu's Options and AddOns, which have no binding, and each addon's
-- page of Options. Options open untainted (core/settings.lua); the addon
-- list, no protected window, opens from our code as the game menu's button
-- would.
local function OpenSettings(page)
    ns.SettingsPanel:Open(page and page.pageID)
end

-- A page's name as shown, without the color codes and icons addons put in it.
local function PlainText(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn.-:", ""):gsub("|r", "")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return strtrim(text)
end

-- One per addon page, keyed by its name: its ID changes between sessions.
local function AddonPages()
    local pages = {}
    for _, page in ipairs(ns.SettingsPanel:GetAddOnPages()) do
        local name = PlainText(page.name)
        if name ~= "" then
            table.insert(pages, {
                id = name,
                title = ns.L["interface.palette.commands.addonSettings.format"]:format(name),
                pageID = page.id,
            })
        end
    end
    return pages
end

local function OpenAddons()
    ShowUIPanel(AddonList)
end

-- Each command's grey line, by group (interface.palette.groups.<group>).
local WINDOW, PROFESSION, OPTIONS, INTERFACE = "window", "profession", "options", "interface"

-- Icons: Interface\Icons\<name>. A profession's is its spell's.
local COMMANDS = {
    -- Windows.
    { id = "character", binding = "TOGGLECHARACTER0", group = WINDOW, icon = "INV_Shirt_White_01" },
    { id = "spellbook", binding = "TOGGLESPELLBOOK", group = WINDOW, icon = "INV_Misc_Book_09" },
    { id = "talents", binding = "TOGGLETALENTS", group = WINDOW, icon = "Ability_Marksmanship" },
    { id = "quests", binding = "TOGGLEQUESTLOG", group = WINDOW, icon = "INV_Misc_Note_01" },
    { id = "map", binding = "TOGGLEWORLDMAP", group = WINDOW, icon = "INV_Misc_Map_01" },
    { id = "bags", binding = "OPENALLBAGS", group = WINDOW, icon = "INV_Misc_Bag_08" },
    { id = "professions", binding = "TOGGLEPROFESSIONBOOK", group = WINDOW, icon = "INV_Misc_Book_11" },
    -- The player's professions, by skill line.
    { id = "cooking", spell = ProfessionSpell(185), group = PROFESSION },
    { id = "firstAid", spell = ProfessionSpell(129), group = PROFESSION },
    { id = "alchemy", spell = ProfessionSpell(171), group = PROFESSION },
    { id = "blacksmithing", spell = ProfessionSpell(164), group = PROFESSION },
    { id = "enchanting", spell = ProfessionSpell(333), group = PROFESSION },
    { id = "engineering", spell = ProfessionSpell(202), group = PROFESSION },
    { id = "leatherworking", spell = ProfessionSpell(165), group = PROFESSION },
    { id = "tailoring", spell = ProfessionSpell(197), group = PROFESSION },
    { id = "mining", spell = ProfessionSpell(186), group = PROFESSION },
    { id = "herbalism", spell = ProfessionSpell(182), group = PROFESSION },
    { id = "skinning", spell = ProfessionSpell(393), group = PROFESSION },
    { id = "fishing", spell = ProfessionSpell(356), group = PROFESSION },
    { id = "poisons", spell = PoisonsSpell, group = PROFESSION },
    { id = "reputation", binding = "TOGGLECHARACTER2", group = WINDOW, icon = "INV_Scroll_03" },
    { id = "currency", binding = "TOGGLECURRENCY", group = WINDOW, icon = "INV_Misc_Coin_01" },
    { id = "social", binding = "TOGGLESOCIAL", group = WINDOW, icon = "INV_Letter_01" },
    { id = "friends", binding = "TOGGLEFRIENDSTAB", group = WINDOW, icon = "INV_Letter_01" },
    { id = "who", binding = "TOGGLEWHOTAB", group = WINDOW, icon = "INV_Misc_Spyglass_02" },
    {
        id = "guild",
        binding = "TOGGLEGUILDTAB",
        IsAvailable = IsInGuild,
        group = WINDOW,
        icon = "INV_Shirt_GuildTabard_01",
    },
    { id = "raid", binding = "TOGGLERAIDTAB", group = WINDOW, icon = "INV_Helmet_06" },
    { id = "groupfinder", binding = "TOGGLEGROUPFINDER", group = WINDOW, icon = "INV_Misc_Spyglass_03" },
    { id = "collections", binding = "TOGGLECOLLECTIONS", group = WINDOW, icon = "INV_Box_01" },
    { id = "mounts", binding = "TOGGLECOLLECTIONSMOUNTJOURNAL", group = WINDOW, icon = "Ability_Mount_RidingHorse" },
    { id = "pets", binding = "TOGGLECOLLECTIONSPETJOURNAL", group = WINDOW, icon = "INV_Box_PetCarrier_01" },
    { id = "toys", binding = "TOGGLECOLLECTIONSTOYBOX", group = WINDOW, icon = "INV_Misc_Toy_10" },
    { id = "appearances", binding = "TOGGLECOLLECTIONSWARDROBE", group = WINDOW, icon = "INV_Chest_Cloth_17" },
    {
        id = "petbook",
        binding = "TOGGLEPETBOOK",
        IsAvailable = HasPet,
        group = WINDOW,
        icon = "Ability_Hunter_BeastTraining",
    },
    { id = "pvp", binding = "TOGGLECHARACTER4", group = WINDOW, icon = "INV_BannerPVP_01" },
    { id = "legacy", binding = "TOGGLELEGACYSYSTEM", group = WINDOW, icon = "INV_Misc_Book_07" },
    { id = "cooldowns", binding = "TOGGLECOOLDOWNVIEWERSETTINGS", group = OPTIONS, icon = "Spell_Nature_TimeStop" },
    { id = "menu", binding = "TOGGLEGAMEMENU", group = WINDOW, icon = "INV_Misc_Gear_01" },
    { id = "settings", run = OpenSettings, group = OPTIONS, icon = "Trade_Engineering" },
    { id = "addons", run = OpenAddons, group = OPTIONS, icon = "INV_Misc_Gear_02" },
    { id = "addonSettings", each = AddonPages, run = OpenSettings, group = OPTIONS, icon = "INV_Misc_Gear_02" },
    -- The interface.
    { id = "ui", binding = "TOGGLEUI", group = INTERFACE, icon = "INV_Misc_Eye_01" },
    { id = "minimap", binding = "TOGGLEMINIMAP", group = INTERFACE, icon = "INV_Misc_Map_01" },
    { id = "zonemap", binding = "TOGGLEBATTLEFIELDMINIMAP", group = INTERFACE, icon = "INV_Misc_Map_01" },
    { id = "scores", binding = "TOGGLEWORLDSTATESCORES", group = INTERFACE, icon = "INV_Misc_Note_02" },
    { id = "actionbars", binding = "TOGGLEACTIONBARLOCK", group = INTERFACE, icon = "INV_Misc_Key_03" },
    { id = "highlight", binding = "TOGGLESELFHIGHLIGHT", group = INTERFACE, icon = "Spell_Holy_HolyBolt" },
    { id = "fps", binding = "TOGGLEFPS", group = INTERFACE, icon = "Spell_Nature_TimeStop" },
    { id = "sound", binding = "TOGGLESOUND", group = INTERFACE, icon = "INV_Misc_Drum_01" },
    { id = "music", binding = "TOGGLEMUSIC", group = INTERFACE, icon = "INV_Misc_Drum_01" },
    { id = "graphics", binding = "TOGGLEGRAPHICSSETTINGS", group = OPTIONS, icon = "INV_Misc_Spyglass_02" },
    { id = "windowed", binding = "TOGGLEWINDOWED", group = INTERFACE, icon = "INV_Misc_Spyglass_01" },
    { id = "screenshot", binding = "SCREENSHOT", group = INTERFACE, icon = "INV_Misc_Spyglass_03" },
}

for index, command in ipairs(COMMANDS) do
    command.order = index * 10
    command.subtitle = "interface.palette.groups." .. command.group
    command.group = nil
    if command.icon then
        command.icon = "Interface\\Icons\\" .. command.icon
    end
    ns:AddCommand(Palette, command)
end
