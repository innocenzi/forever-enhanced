-- Putting a link in chat from our code (a menu entry's click): ns:LinkInChat(link).
--
-- With the chat box open, the link goes in at once, like Shift Click. Closed,
-- it can't be opened from our code (opened tainted, chat stays tainted for the
-- session: Blizzard's code reading what we wrote there), so the link waits
-- WAIT_SECONDS for the player to open it (Enter, or any way that activates a
-- chat box: ChatFrameUtil.ActivateChat), silently. The latest link replaces
-- one still waiting.
--
-- From Blizzard's code (forever branch, unmeasured): ChatFrameUtil.OpenChat
-- activates the box, then has it set its text ("" for Enter) in its next
-- OnUpdate (its setText field set to 1 until then), which would wipe a link
-- put in before: the link goes in once that's done.

local _, ns = ...

local WAIT_SECONDS = 15
-- Frames to wait for the chat box to set its own text before giving up.
local MAX_FRAMES = 5

-- { link, deadline }, or nil.
local waiting
local hooked = false

local function InsertWhenReady(editBox, link, frames)
    if editBox.setText == 1 and frames < MAX_FRAMES then
        C_Timer.After(0, function()
            InsertWhenReady(editBox, link, frames + 1)
        end)
        return
    end
    ChatFrameUtil.InsertLink(link)
end

local function OnChatActivated(editBox)
    local pending = waiting
    waiting = nil
    if pending and GetTime() <= pending.deadline then
        C_Timer.After(0, function()
            InsertWhenReady(editBox, pending.link, 1)
        end)
    end
end

-- Puts `link` in the chat box: now if it's open, else once the player opens it.
function ns:LinkInChat(link)
    if type(link) ~= "string" or link == "" then
        return
    end
    if ChatFrameUtil.GetActiveWindow() then
        waiting = nil
        ChatFrameUtil.InsertLink(link)
        return
    end
    if not hooked then
        hooked = true
        ns:HookSecureFunc(ChatFrameUtil, "ActivateChat", OnChatActivated)
    end
    waiting = { link = link, deadline = GetTime() + WAIT_SECONDS }
end
