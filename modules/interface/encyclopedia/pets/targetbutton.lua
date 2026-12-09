-- The key targeting the beast of the wishlist seen last (alerts.lua), with the alerts:
-- a secure button (its click binding, Bindings.xml) running a macro on key down, as
-- combat.targeting's (combat/targeting/button.lua, where what follows was measured).
--
-- The macro clears the target, looks for the beast by its whole name (/targetexact,
-- dead ones found too) as the game named it when it was seen, then puts a skull on it
-- when it is a living enemy (/tm [harm,nodead] !8: SetRaidTarget is protected; "!8"
-- leaves a skull it has). Cleared first, so a beast gone leaves no target rather than
-- the skull on another one; a press finding none then says so in red, on the next frame
-- (unmeasured whether the target is set by the time PostClick runs). In a raid, only its
-- leader and assistants can mark: the skull is left out for the others.
--
-- With no beast seen yet, the macro is empty and a press says so in red. Created on the
-- first enable out of combat, never shown; its macro can't change in combat: a beast seen
-- then reaches the key once combat ends.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local PetAlerts = Encyclopedia.PetAlerts

local PetTarget = {}
Encyclopedia.PetTarget = PetTarget

local MARK = "/tm [harm,nodead] !8"

local button

local function CanMark()
    return not IsInRaid() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

local function IsActive()
    return Encyclopedia:IsPartActive("petAlerts")
end

-- The macro's text, "" for no beast seen.
local function MacroText()
    local name = IsActive() and PetAlerts:GetLastSeen()
    if not name then
        return ""
    end
    local lines = { "/cleartarget", "/targetexact " .. name }
    if CanMark() then
        lines[#lines + 1] = MARK
    end
    return table.concat(lines, "\n")
end

local function PostClick()
    if not IsActive() then
        return
    end
    local name = PetAlerts:GetLastSeen()
    if not name then
        ns:Error(L["interface.encyclopedia.petTarget.noneSeen"])
        return
    end
    C_Timer.After(0, function()
        local exists = UnitExists("target")
        if IsActive() and not ns:IsAnySecret(exists) and not exists then
            ns:Error(L["interface.encyclopedia.petTarget.notFound"]:format(name))
        end
    end)
end

local combatListener, groupListener

-- The macro while the alerts are on, nothing otherwise.
local function Sync()
    if InCombatLockdown() then
        combatListener:Start()
        return
    end
    combatListener:Stop()
    if not button then
        if not IsActive() then
            return
        end
        button = CreateFrame("Button", Encyclopedia.PET_TARGET_BUTTON, UIParent, "SecureActionButtonTemplate")
        button:RegisterForClicks("LeftButtonDown")
        button:SetAttribute("useOnKeyDown", true)
        button:SetScript("PostClick", PostClick)
    end
    local text = MacroText()
    button:SetAttribute("macrotext", text ~= "" and text or nil)
    button:SetAttribute("type", text ~= "" and "macro" or nil)
end

combatListener = ns:CreateEventListener({
    PLAYER_REGEN_ENABLED = Sync,
})

-- Who can mark changed: the raid formed or broke up, a leader or an assistant.
groupListener = ns:CreateEventListener({
    GROUP_ROSTER_UPDATE = Sync,
    PARTY_LEADER_CHANGED = Sync,
})

-- With the alerts (alerts.lua).
function PetTarget:Enable()
    groupListener:Start()
    Sync()
end

function PetTarget:Disable()
    groupListener:Stop()
    Sync()
end

PetAlerts:OnSeen(Sync)

-- The key binding's name, in the player's language once it's known.
ns:CreateEventListener({
    PLAYER_LOGIN = function(listener)
        listener:Unregister("PLAYER_LOGIN")
        _G["BINDING_NAME_" .. Encyclopedia.PET_TARGET_BINDING] = L["interface.encyclopedia.petTargetBinding"]
    end,
}):Start()
