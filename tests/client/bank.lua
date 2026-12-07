-- The fake client's the bank (C_Bank, the bank frames, the saved bank), mail and trade.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.
--
-- The character bank is two purchased tabs (containers 6 and 7, of
-- world.bagSizes slots) out of world.maxBankTabs, with a bag in tab 2's bank bag
-- slot. Like the client, bank contents only exist while the bank is open.

local world, client = ...
local BAG_SIZE = client.BAG_SIZE
local NoOp = client.NoOp
local ItemID = client.ItemID
local FindFrame = client.FindFrame
local RunMenuGenerator = client.RunMenuGenerator

-- Bank -----------------------------------------------------------------------------------

C_Bank = {
    CanViewBank = function(bankType)
        return world.bankOpen and bankType == Enum.BankType.Character
    end,
    -- Index N is bank tab N; tabs 2 and up are the bank bag slots.
    FetchPurchasedBankTabData = function(bankType)
        assert(bankType == Enum.BankType.Character, "only the character bank is modelled")
        local tabs = {}
        for index, bagID in ipairs(world.bankTabs) do
            tabs[index] = { ID = bagID, bankType = bankType }
        end
        return tabs
    end,
    FetchMaxNumBankTabs = function()
        return world.maxBankTabs
    end,
}

BankFrame = CreateFrame("Frame")
BankFrame.shown = false

-- Shown with the bank, on its first tab: its buttons (world.bankButtons) hold
-- the slots of CharacterBankTab_1.
BankPanel = CreateFrame("Frame")
BankPanel.shown = false
world.bankButtons = {}
for slot = 1, BAG_SIZE do
    local button = CreateFrame("Button", nil, BankPanel)
    function button:GetItemLocation()
        return ItemLocation:CreateFromBagAndSlot(Enum.BagIndex.CharacterBankTab_1, slot)
    end
    world.bankButtons[slot] = button
end
-- Like the button pool it enumerates: the buttons are the keys.
local bankButtonSet = {}
for _, button in ipairs(world.bankButtons) do
    bankButtonSet[button] = true
end
function BankPanel:EnumerateValidItems()
    return pairs(bankButtonSet)
end
BankPanel.GenerateItemSlotsForSelectedTab = NoOp
BankPanel.RefreshAllItemsForSelectedTab = NoOp

-- The Send Mail tab: its To box, and its attachments, world.mailAttachments
-- (item IDs by attachment index, with gaps like the client's).
ATTACHMENTS_MAX_SEND = 12
SendMailNameEditBox = CreateFrame("EditBox")

function HasSendMailItem(index)
    return world.mailAttachments[index] ~= nil
end

-- name, itemID, texture, count, quality: the name is the item ID.
function GetSendMailItem(index)
    local itemID = world.mailAttachments[index]
    if itemID then
        return itemID, itemID, nil, 1, 1
    end
end

-- Like the client: Blizzard's handler shows BankFrame, which opens the bags,
-- before addons see BANKFRAME_OPENED.
function world:OpenBank()
    self.bankOpen = true
    BankFrame:Show()
    BankPanel:Show()
    self:OpenBags()
    self:Fire("BANKFRAME_OPENED")
end

function world:CloseBank()
    self.bankOpen = false
    BankFrame:Hide()
    BankPanel:Hide()
    self:CloseBags()
    self:Fire("BANKFRAME_CLOSED")
end

-- Like the client: Blizzard shows MailFrame (opening the bags) from
-- PLAYER_INTERACTION_MANAGER_FRAME_SHOW, which addons can see after MAIL_SHOW
-- (marks once missed their mailbox glow); closing, likewise after MAIL_CLOSED.
-- The player looks a frame later.
function world:OpenMailbox()
    self:Fire("MAIL_SHOW")
    MailFrame:Show()
    self:OpenBags()
    self:NextFrame()
end

function world:CloseMailbox()
    self:Fire("MAIL_CLOSED")
    MailFrame:Hide()
    self:NextFrame()
end

-- The player attaches the item in bag slot `slot` to the mail (the first free
-- attachment), or removes attachment `index`: either fires MAIL_SEND_INFO_UPDATE.
function world:AttachToMail(slot)
    local index = 1
    while self.mailAttachments[index] do
        index = index + 1
    end
    self.mailAttachments[index] = ItemID(assert(self.bags[0][slot], "an item to attach"))
    self:Fire("MAIL_SEND_INFO_UPDATE")
end

function world:RemoveMailAttachment(index)
    self.mailAttachments[index] = nil
    self:Fire("MAIL_SEND_INFO_UPDATE")
end

-- The player types `text` in the To box.
function world:TypeMailRecipient(text)
    SendMailNameEditBox.text = text
    SendMailNameEditBox:RunScript("OnTextChanged", true)
end

-- The mail goes out: its attachments leave, then Blizzard clears the To box
-- (SendMailFrame_Reset, on MAIL_SEND_SUCCESS).
function world:SendMail()
    self.mailAttachments = {}
    self:Fire("MAIL_SEND_INFO_UPDATE")
    SendMailNameEditBox:SetText("")
    self:Fire("MAIL_SEND_SUCCESS")
end

-- Trading with `name` (of `realm`, nil for the player's): like the mailbox,
-- Blizzard's handler shows TradeFrame before addons see TRADE_SHOW.
function world:OpenTrade(name, realm)
    self.tradePartner = { name = name, realm = realm }
    TradeFrame:Show()
    self:Fire("TRADE_SHOW")
end

function world:CloseTrade()
    self.tradePartner = nil
    TradeFrame:Hide()
    self:Fire("TRADE_CLOSED")
end

-- Saved Bank frames ---------------------------------------------------------------------

function world:SavedBank()
    return ForeverEnhancedSavedBankFrame
end

function world:IsSavedBankShown()
    local frame = self:SavedBank()
    return frame ~= nil and frame:IsShown()
end

-- The side tab on the bags.
function world:BankSideTab()
    return FindFrame(function(frame)
        return frame.template == "LargeSideTabButtonTemplate"
            and frame.parent ~= self:SavedBank()
            and frame.parent ~= _G.ForeverEnhancedEncyclopediaFrame
    end)
end

-- A left click on a side tab (LargeSideTabButtonTemplate): released over it.
function world:ClickSideTab(tab)
    self.hardware = self.hardware + 1
    tab:RunScript("OnMouseUp", "LeftButton", true)
    self.hardware = self.hardware - 1
end

local function FindTexture(owner, atlas)
    for _, texture in ipairs(world.textures) do
        if texture.owner == owner and texture.atlas == atlas then
            return texture
        end
    end
end

-- Shown item buttons of the saved bank: bank slots, or bank bag slots (bag background).
local function SavedBankButtons(isBag)
    local buttons = {}
    for _, frame in ipairs(world.frames) do
        if frame.frameType == "ItemButton" and frame.parent == world:SavedBank() and frame.shown then
            if (FindTexture(frame, "bank-frame-bag-slot-bg") ~= nil) == isBag then
                table.insert(buttons, frame)
            end
        end
    end
    return buttons
end

-- The saved bank's visible item slots: "B1 - B2(20) ~B3", "~" when dimmed by the search.
function world:SavedBankSlots()
    local slots = {}
    for _, button in ipairs(SavedBankButtons(false)) do
        local slot = button.icon and button.icon:gsub("^Interface\\Icons\\", "") or "-"
        if button.count and button.count > 1 then
            slot = slot .. "(" .. button.count .. ")"
        end
        if button.matchesSearch == false then
            slot = "~" .. slot
        end
        table.insert(slots, slot)
    end
    return table.concat(slots, " ")
end

function world:SavedBankButton(index)
    return SavedBankButtons(false)[index]
end

-- The saved bank's bag slots: "GBAG -", "x" for a slot not purchased.
function world:SavedBankBags()
    local slots = {}
    for _, button in ipairs(SavedBankButtons(true)) do
        local slot = button.icon and button.icon:gsub("^Interface\\Icons\\", "") or "-"
        table.insert(slots, FindTexture(button, "bankslot-icon-lock").shown and "x" or slot)
    end
    return table.concat(slots, " ")
end

-- The saved bank's character dropdown menu.
function world:SavedBankMenu()
    local dropdown = FindFrame(function(frame)
        if frame.template ~= "WowStyle1DropdownTemplate" then
            return false
        end
        -- (other windows have such dropdowns too: map.dungeons' floors)
        local parent = frame.parent
        while parent and parent ~= ForeverEnhancedSavedBankFrame do
            parent = parent.parent
        end
        return parent ~= nil
    end)
    return RunMenuGenerator(dropdown, dropdown.menuGenerator)
end

-- Deposit and Withdraw buttons: the Deposit or Withdraw button on the bank frame.
function world:TransferButton(direction)
    return FindFrame(function(frame)
        return frame.template == "UIPanelButtonTemplate" and frame.text == self.L["inventory.transfers." .. direction]
    end)
end

-- Hovers the Deposit or Withdraw button: its tooltip's text and added lines.
-- A disabled button runs OnEnter only with motion scripts while disabled.
function world:TransferTooltip(direction)
    local button = self:TransferButton(direction)
    self.tooltip, self.tooltipLines = nil, {}
    if button:IsEnabled() or button.motionScriptsWhileDisabled then
        button:RunScript("OnEnter")
    end
    return self.tooltip, self.tooltipLines
end

-- Clicks the Deposit or Withdraw button, a frame after the last action like a
-- player: the entries of the menu it opens.
function world:TransferMenu(direction)
    self:NextFrame()
    local button = self:TransferButton(direction)
    assert(button:IsEnabled(), "a disabled button takes no click")
    button.scripts.OnClick(button, "LeftButton")
    return RunMenuGenerator(self.contextMenu.owner, self.contextMenu.generator)
end

-- Whether the saved bank shows this text.
function world:SavedBankShowsText(text)
    for _, fontString in ipairs(self.fontStrings) do
        if fontString.owner == self:SavedBank() and fontString.shown and fontString.text == text then
            return true
        end
    end
    return false
end

function world:SavedBankSearchBox()
    return FindFrame(function(frame)
        return frame.template == "SearchBoxTemplate" and frame.parent ~= MerchantFrame
    end)
end
