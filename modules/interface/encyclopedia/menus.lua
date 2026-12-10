-- "Open in encyclopedia" in the item menu (Alt Right Click on a bag or bank
-- item, part "itemMenu"), in a quest's menu (part "questMenu", first at its
-- top: core/questmenus.lua): Right Click on it in the quest log beside the
-- world map, in Blizzard's objective tracker, or the quest details window's
-- options, and in an NPC's unit menu (part "unitMenu"): Right Click on the
-- target, focus or boss frame, or on the hunter's pet (the beast it was tamed
-- from). The window opens on that item, quest or NPC, in its Encyclopedia tab.
--
-- From Blizzard's code on the `forever` branch, unmeasured: on a creature, the
-- target frame opens MENU_UNIT_TARGET (players, other players' pets and
-- vehicles get other menus), the focus frame MENU_UNIT_FOCUS, a boss frame
-- MENU_UNIT_BOSS; the pet frame, and the target frame on the player's pet,
-- MENU_UNIT_PET (PetFrame.lua, TargetFrame_OpenMenu); all with
-- contextData.unit. Their entries: a title without text (its initializer
-- writes the name), Interact on a gamepad, then Raid Target Icon (always
-- shown), Set Focus... The entry goes right under Raid Target Icon (seen in
-- game on the pet's: then Set Focus, Interact, Rename...). In an instance the
-- unit's GUID is secret and its NPC unknown: no entry there. A pet tamed with
-- Tame Beast has a Pet GUID without its beast's NPC: read from the stable's
-- list (OwnedPets:GetPetNPCID); a Taming Rod's keeps the beast's.

local _, ns = ...

local Encyclopedia = ns:GetFeature("interface", "encyclopedia")

local ItemMenu = {}
Encyclopedia.ItemMenu = ItemMenu

local QuestMenu = {}
Encyclopedia.QuestMenu = QuestMenu

local UnitMenu = {}
Encyclopedia.UnitMenu = UnitMenu

-- Item menu ---------------------------------------------------------------------

-- `guid`: the item the menu was opened on, ignored if it has left `itemLocation` since.
local function OpenItem(itemLocation, guid)
    if ns.Containers:GetItemGUID(itemLocation) ~= guid then
        return
    end
    Encyclopedia:Open("item", C_Item.GetItemID(itemLocation))
end

ns:AddItemButtonHandler(Encyclopedia, {
    part = "itemMenu",
    menuOrder = 30,
    AddMenuEntries = function(rootDescription, itemLocation, guid)
        if guid then
            rootDescription:CreateButton(ns.L["interface.encyclopedia.open"], function()
                OpenItem(itemLocation, guid)
            end)
        end
    end,
})

-- The click shield takes Alt clicks only while some feature adds menu entries.
function ItemMenu:Enable()
    ns:RefreshItemButtons()
end

function ItemMenu:Disable()
    ns:RefreshItemButtons()
end

-- Quest menus ---------------------------------------------------------------------

ns:AddQuestMenuHandler(Encyclopedia, {
    part = "questMenu",
    menuOrder = 10,
    AddMenuEntries = function(menu, questID)
        menu:CreateButton(ns.L["interface.encyclopedia.open"], function()
            Encyclopedia:Open("quest", questID)
        end)
    end,
})

-- Core adds the entry while the part runs.
function QuestMenu:Enable() end

function QuestMenu:Disable() end

-- Unit menus ----------------------------------------------------------------------

local UNIT_MENUS = { "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS", "MENU_UNIT_BOSS", "MENU_UNIT_PET" }

local installed = false

-- Where the entry goes: right under Raid Target Icon, else right under the title.
local function EntryIndex(rootDescription)
    for index, description in rootDescription:EnumerateElementDescriptions() do
        if MenuUtil.GetElementText(description) == RAID_TARGET_ICON then
            return index + 1
        end
    end
    return 2
end

local function AddMenuEntry(_, rootDescription, contextData)
    if not Encyclopedia:IsPartActive("unitMenu") or not contextData or type(contextData.unit) ~= "string" then
        return
    end
    local guid = UnitGUID(contextData.unit)
    local npcID = ns:GetNPCID(guid)
    if not npcID and guid and not ns:IsAnySecret(guid) and guid == UnitGUID("pet") then
        npcID = Encyclopedia.OwnedPets:GetPetNPCID()
    end
    if not npcID then
        return
    end
    local entry = MenuUtil.CreateButton(ns.L["interface.encyclopedia.open"], function()
        Encyclopedia:Open("npc", npcID)
    end)
    rootDescription:Insert(entry, EntryIndex(rootDescription))
end

-- Menu modifiers can't be removed: installed on the first enable, the entry
-- checks the part first, and runs through securecallfunction so its errors
-- stay out of Blizzard's code.
function UnitMenu:Enable()
    if installed then
        return
    end
    installed = true
    for _, tag in ipairs(UNIT_MENUS) do
        Menu.ModifyMenu(tag, function(...)
            securecallfunction(AddMenuEntry, ...)
        end)
    end
end

function UnitMenu:Disable() end
