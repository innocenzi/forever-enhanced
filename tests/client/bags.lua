-- The fake client's bags, the cursor and C_Container, Blizzard's bag frames.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The world has one bag (ID 0) of BAG_SIZE slots holding item GUID strings
-- (bags 1 to 5, 5 being the reagent bag, have no slots until a test gives them
-- a world.bags entry and a world.bagSizes size), a cursor, and a server that
-- applies sorts on demand and confirms item swaps after SERVER_CONFIRM_SECONDS.

local world, client = ...
local BAG_SIZE = client.BAG_SIZE
local SERVER_CONFIRM_SECONDS = client.SERVER_CONFIRM_SECONDS
local NoOp = client.NoOp
local ItemLink = client.ItemLink
local ItemIcon = client.ItemIcon
local ItemQuality = client.ItemQuality
local ItemID = client.ItemID
local StackCount = client.StackCount
local MaxStack = client.MaxStack
local SellItem = client.SellItem

C_Cursor = {
    GetCursorItem = function()
        return world.cursor
    end,
}

function CursorHasItem()
    return world.cursor ~= nil
end

function ClearCursor()
    world.cursor = nil
    world.cursorSplit = nil
    world.cursorAction = nil
    world.cursorActionItem = nil
    world:Fire("CURSOR_CHANGED")
end

local function IsBankTab(bagID)
    return bagID >= Enum.BagIndex.CharacterBankTab_1 and bagID <= Enum.BagIndex.CharacterBankTab_3
end

-- A drop the server confirms: the bag update follows SERVER_CONFIRM_SECONDS
-- later. The slots show the move at once, or with world.lateMoves only with
-- that update (measured: slots unlock before positions update, so a bag update
-- coming in between, e.g. the bank's own on opening, shows the old positions).
local function DeliverMove(apply)
    if not world.lateMoves then
        apply()
    end
    C_Timer.NewTimer(SERVER_CONFIRM_SECONDS, function()
        if world.lateMoves then
            apply()
        end
        world:Fire("BAG_UPDATE_DELAYED")
    end)
end

C_Container = {
    GetContainerNumSlots = function(bagID)
        if not world.bags[bagID] or (IsBankTab(bagID) and not world.bankOpen) then
            return 0
        end
        return world.bagSizes[bagID] or BAG_SIZE
    end,
    GetContainerItemInfo = function(bagID, slot)
        if IsBankTab(bagID) and not world.bankOpen then
            return nil
        end
        local guid = world.bags[bagID][slot]
        return guid
            and {
                quality = ItemQuality(guid),
                hasNoValue = world.noValue[guid] == true,
                isLocked = false,
                isBound = world.bound[guid] == true,
                hyperlink = ItemLink(guid),
                itemName = guid,
                itemID = ItemID(guid),
                iconFileID = ItemIcon(guid),
                stackCount = StackCount(guid),
            }
    end,
    -- The item's cooldown (world.itemCooldowns: item ID -> when it ends) from
    -- now, else 0, 0, as the client gives it (enable a number).
    GetContainerItemCooldown = function(bagID, slot)
        local guid = world.bags[bagID][slot]
        local ends = guid and world.itemCooldowns[ItemID(guid)]
        if ends and world.now < ends then
            return world.now, ends - world.now, 1
        end
        return 0, 0, 1
    end,
    -- Items in world.startsQuest start that quest; active while it is in the log.
    GetContainerItemQuestInfo = function(bagID, slot)
        local guid = world.bags[bagID][slot]
        local itemID = guid and ItemID(guid)
        local questID = itemID and world.startsQuest[itemID]
        return {
            isQuestItem = itemID ~= nil and world.questItems[itemID] == true,
            questID = questID,
            isActive = questID ~= nil and C_QuestLog.GetLogIndexForQuestID(questID) ~= nil,
        }
    end,
    -- Free slots and the bag type flags of the bag (world.bagFamilies), 0 for a normal bag.
    GetContainerNumFreeSlots = function(bagID)
        local free = 0
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            if not world.bags[bagID][slot] then
                free = free + 1
            end
        end
        return free, world.bagFamilies[bagID] or 0
    end,
    -- Blizzard's bag search box calls this on every change.
    SetItemSearch = function(text)
        world.itemSearch = text
        world:Fire("INVENTORY_SEARCH_UPDATE")
    end,
    -- Empty cursor: pick up. Holding an item, onto its own slot: put it back.
    -- Onto the same item with room: merge up to the max stack, the rest stays in
    -- the source slot. Otherwise swap. Moves are confirmed by the server later.
    PickupContainerItem = function(bagID, slot)
        world.pickups = world.pickups + 1
        local from = world.cursor
        if not from then
            world.cursor = ItemLocation:CreateFromBagAndSlot(bagID, slot)
            world:Fire("CURSOR_CHANGED")
            return
        end
        -- A drop the client blocks (ADDON_ACTION_BLOCKED): the item stays on the cursor.
        if world.blockDrops then
            return
        end

        local split = world.cursorSplit
        if split then
            -- Onto an empty slot, or a stack of the same item with room for
            -- all of it; anything else is refused and keeps it on the cursor.
            local bags = world.bags
            local moving, target = bags[from.bagID][from.slot], bags[bagID][slot]
            if target then
                if ItemID(target) ~= ItemID(moving) or MaxStack(target) - StackCount(target) < split then
                    return
                end
            end
            world.cursor, world.cursorSplit = nil, nil
            DeliverMove(function()
                if target then
                    world.counts[target] = StackCount(target) + split
                else
                    local guid = moving
                    repeat
                        guid = guid .. "'"
                    until not world.itemIDs[guid]
                    world.itemIDs[guid] = ItemID(moving)
                    world.counts[guid] = split
                    bags[bagID][slot] = guid
                end
                world.counts[moving] = StackCount(moving) - split
            end)
            world:Fire("CURSOR_CHANGED")
            return
        end

        world.cursor = nil
        if from.bagID ~= bagID or from.slot ~= slot then
            local bags = world.bags
            local moving, target = bags[from.bagID][from.slot], bags[bagID][slot]
            DeliverMove(function()
                local room = target and ItemID(target) == ItemID(moving) and MaxStack(target) - StackCount(target) or 0
                if room > 0 then
                    local moved = math.min(room, StackCount(moving))
                    world.counts[target] = StackCount(target) + moved
                    if moved == StackCount(moving) then
                        bags[from.bagID][from.slot] = nil
                        world.counts[moving] = nil
                    else
                        world.counts[moving] = StackCount(moving) - moved
                    end
                else
                    bags[from.bagID][from.slot], bags[bagID][slot] = target, moving
                    table.insert(world.swapTimes, world.now)
                end
            end)
        end
        world:Fire("CURSOR_CHANGED")
    end,
    -- Picks up `count` of the stack (fewer than it holds): the next
    -- PickupContainerItem drops them (world.splits counts the splits).
    SplitContainerItem = function(bagID, slot, count)
        local guid = world.bags[bagID][slot]
        assert(not world.cursor and guid and count < StackCount(guid), "split of a stack with more than " .. count)
        world.splits = world.splits + 1
        world.cursor = ItemLocation:CreateFromBagAndSlot(bagID, slot)
        world.cursorSplit = count
        world:Fire("CURSOR_CHANGED")
    end,
    -- Only selling (merchant open) is modelled: the item leaves the bag.
    UseContainerItem = function(bagID, slot)
        assert(MerchantFrame.shown, "UseContainerItem outside a merchant")
        SellItem(bagID, slot)
    end,
    -- The bag menu's "exclude from Sell All Junk" option.
    GetBackpackSellJunkDisabled = function()
        return world.excludedFromJunkSell[0] == true
    end,
    GetBagSlotFlag = function(bagID, flag)
        if flag == Enum.BagSlotFlags.ExcludeJunkSell then
            return world.excludedFromJunkSell[bagID] == true
        end
        return world.bagFlags[bagID] ~= nil and world.bagFlags[bagID][flag] == true
    end,
    -- The backpack menu's "Ignore this bag" (cleanups).
    GetBackpackAutosortDisabled = function()
        return world.bagFlags[0] ~= nil and world.bagFlags[0][Enum.BagSlotFlags.DisableAutoSort] == true
    end,
    SortBags = function()
        world.sortRequested = true
    end,
    SortBank = function(bankType)
        table.insert(world.bankSorts, bankType)
    end,
    SortBankBags = NoOp,
    SortAccountBankBags = NoOp,
}

-- Blizzard's bag frames -----------------------------------------------------------------

ContainerFrameCombinedBags = CreateFrame("Frame", "ContainerFrameCombinedBags")
ContainerFrameCombinedBags:SetSize(400, 300)

world.buttons = {}
for slot = 1, BAG_SIZE do
    local button = CreateFrame("Button", nil, ContainerFrameCombinedBags)
    button.id = slot
    function button:GetBagID()
        return 0
    end
    world.buttons[slot] = button
end

function ContainerFrameCombinedBags:EnumerateValidItems()
    return ipairs(world.buttons)
end
ContainerFrameCombinedBags.UpdateItems = NoOp

-- Separate bag frames, used when bags aren't combined: the backpack (its own
-- buttons, world.backpackButtons), then a bag (no slots).
world.backpackButtons = {}
for index = 1, 2 do
    local frame = CreateFrame("Frame", "ContainerFrame" .. index)
    frame.shown = false
    frame:SetSize(200, 150)
    local buttons = index == 1 and world.backpackButtons or {}
    if index == 1 then
        for slot = 1, BAG_SIZE do
            local button = CreateFrame("Button", nil, frame)
            button.id = slot
            function button:GetBagID()
                return 0
            end
            buttons[slot] = button
        end
    end
    function frame:EnumerateValidItems()
        return ipairs(buttons)
    end
    function frame:MatchesBagID(bagID)
        return bagID == index - 1
    end
    frame.UpdateItems = NoOp
end

function ContainerFrameCombinedBags:MatchesBagID(bagID)
    return bagID >= Enum.BagIndex.Backpack and bagID <= NUM_TOTAL_EQUIPPED_BAG_SLOTS
end

ContainerFrameContainer = { ContainerFrames = { ContainerFrame1, ContainerFrame2 } }

-- Blizzard's own bag redraws (ContainerFrame.lua): BAG_UPDATE marks the shown
-- frames holding the bag dirty, and an OnUpdate cleans them (Update, then
-- UpdateItems once their items have loaded: here at once). BAG_NEW_ITEMS_UPDATED
-- updates a shown frame at once, QUEST_ACCEPTED and UNIT_QUEST_LOG_CHANGED
-- ("player") too (UpdateIfShown).
do
    local bagFrames = { ContainerFrameCombinedBags, ContainerFrame1, ContainerFrame2 }
    local dirty = {}
    local updater = CreateFrame("Frame")
    for _, event in ipairs({ "BAG_UPDATE", "BAG_NEW_ITEMS_UPDATED", "QUEST_ACCEPTED", "UNIT_QUEST_LOG_CHANGED" }) do
        updater:RegisterEvent(event)
    end
    updater:SetScript("OnEvent", function(_, event, arg)
        for _, frame in ipairs(bagFrames) do
            if frame:IsShown() then
                if event == "BAG_UPDATE" then
                    if frame:MatchesBagID(arg) and not tContains(dirty, frame) then
                        table.insert(dirty, frame)
                    end
                elseif event ~= "UNIT_QUEST_LOG_CHANGED" or arg == "player" then
                    frame:UpdateItems()
                end
            end
        end
    end)
    updater:SetScript("OnUpdate", function()
        local frames = dirty
        dirty = {}
        for _, frame in ipairs(frames) do
            frame:UpdateItems()
        end
    end)
end

-- Re-anchors every open bag frame, wherever the player put it: the first one to
-- the screen at BAG_ANCHOR, each other one on top of the one before it.
world.BAG_ANCHOR = { "BOTTOMRIGHT", "BOTTOMRIGHT", -4, 100 }
world.BAG_SPACING = 5
function UpdateContainerFrameAnchors()
    local point, relativePoint, x, y = unpack(world.BAG_ANCHOR)
    local previousBag
    for _, frame in ipairs({ ContainerFrameCombinedBags, unpack(ContainerFrameContainer.ContainerFrames) }) do
        if frame:IsShown() then
            frame:ClearAllPoints()
            if previousBag then
                frame:SetPoint("BOTTOMRIGHT", previousBag, "TOPRIGHT", 0, world.BAG_SPACING)
            else
                frame:SetPoint(point, UIParent, relativePoint, x, y)
            end
            previousBag = frame
        end
    end
end

-- BagSearch_OnTextChanged
BagItemSearchBox = CreateFrame("EditBox")
BagItemSearchBox:SetScript("OnTextChanged", function(box)
    C_Container.SetItemSearch(box:GetText())
end)

-- Our click shield over a bag button, if one was ever created.
function world:Shield(slot)
    for _, frame in ipairs(self.frames) do
        if frame.parent == self.buttons[slot] and frame.itemButton then
            return frame
        end
    end
end

function world:IsShielded(slot)
    local shield = self:Shield(slot)
    return shield ~= nil and shield.shown
end

function world:ClickShield(slot, mouseButton)
    local shield = assert(self:Shield(slot), "no shield on slot " .. slot)
    shield.scripts.OnClick(shield, mouseButton)
end

function world:AltClick(slot)
    self:SetAlt(true)
    self:ClickShield(slot, "LeftButton")
    self:SetAlt(false)
end

-- Returns the entries of the item menu it opened, or nil.
function world:AltRightClick(slot)
    self.contextMenu = nil
    self:SetAlt(true)
    self:ClickShield(slot, "RightButton")
    self:SetAlt(false)
    return self.contextMenu and self:ContextMenu()
end

-- Our frame laid over a bag button holding a texture with one of `atlases`, if any.
local function OverlayWith(slot, atlases)
    for _, texture in ipairs(world.textures) do
        local owner = texture.owner
        if atlases[texture.atlas] and owner.parent == world.buttons[slot] then
            return owner
        end
    end
end

local LOCK_ATLASES = { ["QuestSharing-Padlock"] = true, ["bankslot-icon-lock"] = true }

-- Whether a bag button shows our junk coin.
function world:JunkCoin(slot)
    local holder = OverlayWith(slot, { ["bags-junkcoin"] = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows our auction house mark.
function world:AuctionMark(slot)
    local holder = OverlayWith(slot, { auctioneer = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows one of our mark glows (auction house, bank, mail), pulsing.
function world:Glow(slot)
    for _, texture in ipairs(self.textures) do
        local owner = texture.owner
        if
            texture.atlas == "bags-glow-orange"
            and owner.parent == self.buttons[slot]
            and owner.shown
            and owner.animationGroups[1].playing
        then
            return true
        end
    end
    return false
end

-- Whether a bag button shows our leftover quest item mark.
function world:LeftoverMark(slot)
    local holder = OverlayWith(slot, { ["UI-LFG-ReadyMark"] = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows our bank mark.
function world:BankMark(slot)
    local holder = OverlayWith(slot, { banker = true })
    return holder ~= nil and holder.shown
end

-- Whether a bag button shows our mail mark.
function world:MailMark(slot)
    local holder = OverlayWith(slot, { mailbox = true })
    return holder ~= nil and holder.shown
end

-- Describes the lock indicator on a bag button: "" (never drawn), "hidden",
-- or "<atlas> <width>x<height> <anchor>[+shadow]".
function world:Indicator(slot)
    local holder = OverlayWith(slot, LOCK_ATLASES)
    if not holder then
        return ""
    end
    if not holder.shown then
        return "hidden"
    end

    local glyph, shadow
    for _, texture in ipairs(self.textures) do
        if texture.owner == holder and texture.atlas then
            if texture.desaturated then
                shadow = texture.shown and texture or nil
            else
                glyph = texture
            end
        end
    end
    return ("%s %dx%d %s%s"):format(
        glyph.atlas,
        math.floor(glyph.width),
        math.floor(glyph.height),
        glyph.point,
        shadow and "+shadow" or ""
    )
end

-- Applies a requested sort: new slot i receives the item of old slot permutation[i].
function world:ApplySort(permutation)
    assert(self.sortRequested, "no sort was requested")
    self.sortRequested = false
    local old = self.bags[0]
    local sorted = {}
    for slot = 1, BAG_SIZE do
        sorted[slot] = old[permutation[slot]]
    end
    self.bags[0] = sorted
end

function world:Bag()
    local bag = self.bags[0]
    local slots = {}
    for slot = 1, BAG_SIZE do
        slots[slot] = bag[slot] or "-"
    end
    return table.concat(slots, " ")
end

-- A container's slots with stack counts, open or not: "L1(15) - L3".
function world:Slots(bagID)
    local bag = self.bags[bagID]
    local slots = {}
    for slot = 1, self.bagSizes[bagID] or BAG_SIZE do
        local guid = bag[slot]
        local count = guid and StackCount(guid) or 1
        slots[slot] = guid and (count > 1 and ("%s(%d)"):format(guid, count) or guid) or "-"
    end
    return table.concat(slots, " ")
end

-- Bags: the combined bags frame fires Blizzard's OpenBag / CloseBag callbacks.
-- Like the client: ContainerFrame_GenerateFrame shows the frame, then updates its items.
function world:OpenBags()
    if not ContainerFrameCombinedBags:IsShown() then
        ContainerFrameCombinedBags:Show()
        UpdateContainerFrameAnchors()
        ContainerFrameCombinedBags:UpdateItems()
        EventRegistry:TriggerEvent("ContainerFrame.OpenBag", ContainerFrameCombinedBags)
    end
end

function world:CloseBags()
    if ContainerFrameCombinedBags:IsShown() then
        ContainerFrameCombinedBags:Hide()
        EventRegistry:TriggerEvent("ContainerFrame.CloseBag", ContainerFrameCombinedBags)
    end
end

-- The player types in the bags' search box.
function world:SearchBags(text)
    BagItemSearchBox.text = text
    BagItemSearchBox:RunScript("OnTextChanged", true)
end

-- The bags' contents changed (edit world.bags first): BAG_UPDATE for each bag,
-- then BAG_UPDATE_DELAYED. Blizzard redraws the open bags on the next frame.
function world:BagsChanged(...)
    for _, bagID in ipairs({ ... }) do
        self:Fire("BAG_UPDATE", bagID)
    end
    self:Fire("BAG_UPDATE_DELAYED")
end

-- The bag menu's "exclude from Sell All Junk" option.
function world:ExcludeFromJunkSell(bagID, excluded)
    self.excludedFromJunkSell[bagID] = excluded
    self:Fire("BAG_SLOT_FLAGS_UPDATED", bagID)
end

-- Opens the separate bags (bags not combined), the way the client lays them out.
function world:OpenSeparateBags()
    ContainerFrameCombinedBags:Hide()
    ContainerFrame1:Show()
    ContainerFrame2:Show()
    UpdateContainerFrameAnchors()
end
