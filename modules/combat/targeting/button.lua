-- The secure button the targeting key clicks (its click binding is in
-- Bindings.xml), running a macro on key down: a line per mob, /targetexact
-- for a whole name, /target for part of one.
--
-- Two shapes. By default, the lines go last mob first (the last line finding
-- a mob wins: feature.lua), and the target is left as it is when none is
-- found. With "skipDead" (/target finds dead mobs too, measured), the target
-- is cleared first, then each mob is looked for only while there's no target
-- yet, its line followed by a /cleartarget [dead]: the first living mob of
-- the list wins, and a press finding none ends with no target. A macro can't
-- ask for the next living one: a dead mob found is only let go.
--
-- With "mark", a last line puts a skull on the target: SetRaidTarget is
-- protected (measured: ADDON_ACTION_FORBIDDEN from our code, out of combat
-- too), so only the macro's /tm can. "[harm,nodead]": only on a living enemy;
-- "!8" leaves the skull on a unit that has it (/tm 8 again would take it
-- off: Blizzard's SlashCommands.lua, forever branch). A macro can't tell
-- which unit a line found: by default, when no mob is found, a living enemy
-- already targeted gets the skull (not with "skipDead", which clears it
-- first). In a raid, only its leader and assistants can mark: the line is
-- left out for the others (the game's refusal, unmeasured, isn't shown on
-- every press), and follows the group as it changes.
--
-- With "announce", each press then says what it found at the top of the
-- screen, as the game's notices: the target it left, by name, read on the
-- next frame (unmeasured whether the target is set by the time PostClick runs).
--
-- With no mob chosen, the macro is empty and a press, out of combat, makes
-- what's targeted the mob looked for (Targeting:LookForTarget: the next
-- press finds it again). Otherwise it says why in red error text (PostClick):
-- combat (the macro couldn't follow before combat ends), or nothing the key
-- can look for targeted.
-- Created on the first enable out of combat, never shown: a click binding
-- needs no visible button. Its macro can't change in combat: it follows once
-- combat ends.

local _, ns = ...

local Targeting = ns:GetFeature("combat", "targeting")

local Button = {}
Targeting.Button = Button

local MARK = "/tm [harm,nodead] !8"

local button

-- Whether the player can mark: anyone alone or in a party, only the leader
-- and assistants in a raid.
local function CanMark()
    return not IsInRaid() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

local function TargetLine(mob, condition)
    return (mob.exact and "/targetexact " or "/target ") .. (condition or "") .. mob.name
end

-- The macro's text, "" for no mob.
local function MacroText()
    local mobs = Targeting:GetMobs()
    local lines = {}
    if #mobs > 0 and Targeting.db.skipDead then
        table.insert(lines, "/cleartarget")
        for index, mob in ipairs(mobs) do
            table.insert(lines, TargetLine(mob, index > 1 and "[noexists] " or nil))
            table.insert(lines, "/cleartarget [dead]")
        end
    else
        for index = #mobs, 1, -1 do
            table.insert(lines, TargetLine(mobs[index]))
        end
    end
    if #lines > 0 and Targeting.db.mark and CanMark() then
        table.insert(lines, MARK)
    end
    return table.concat(lines, "\n")
end

-- "announce": what the press found, from the target the macro left: its
-- name, and whether it's dead, in yellow; else that none was found, in red.
-- Nothing while the target's name is secret.
-- `before`: the target's GUID before the press (nil: none, or secret).
local function Announce(before)
    local exists, name, dead, guid = UnitExists("target"), UnitName("target"), UnitIsDead("target"), UnitGUID("target")
    if ns:IsAnySecret(exists, name, dead) then
        return
    end
    -- With "skipDead" the macro cleared the target first: any target is what
    -- it found. Otherwise a target it didn't change counts only as one of
    -- the mobs looked for.
    local changed = not ns:IsAnySecret(guid) and guid ~= before
    local found = exists and (Targeting.db.skipDead or changed or Targeting:IsLookedFor(name))
    if found then
        local shown = dead and ("%s (%s)"):format(name, DEAD) or name
        ns:Warning(ns.L["combat.targeting.found"]:format(shown))
    else
        ns:Error(ns.L["combat.targeting.notFound"])
    end
end

local function TargetGUID()
    local guid = UnitGUID("target")
    if ns:IsAnySecret(guid) then
        return nil
    end
    return guid
end

-- The target before the press, for Announce.
local targetBefore

local function PreClick()
    targetBefore = TargetGUID()
end

-- After the macro ran: what it found, read on the next frame (the target may
-- be set after the click: unmeasured), or with no mob chosen, what's targeted
-- looked for, else why not.
local function PostClick()
    if not Targeting:IsActive() then
        return
    end
    if #Targeting:GetMobs() == 0 then
        if not Targeting:GetTargetName() then
            ns:Error(ns.L["combat.targeting.noTarget"])
        elseif InCombatLockdown() then
            ns:Error(ERR_NOT_IN_COMBAT)
        else
            Targeting:LookForTarget()
        end
    elseif Targeting.db.announce then
        local before = targetBefore
        C_Timer.After(0, function()
            if Targeting:IsActive() then
                Announce(before)
            end
        end)
    end
end

local combatListener, groupListener

-- The macro while the feature is active, nothing otherwise.
local function Sync()
    if InCombatLockdown() then
        combatListener:Start()
        return
    end
    combatListener:Stop()
    if not button then
        if not Targeting:IsActive() then
            return
        end
        button = CreateFrame("Button", Targeting.BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
        button:RegisterForClicks("LeftButtonDown")
        button:SetAttribute("useOnKeyDown", true)
        button:SetScript("PreClick", PreClick)
        button:SetScript("PostClick", PostClick)
    end
    local text = Targeting:IsActive() and MacroText() or ""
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

function Button:Enable()
    groupListener:Start()
    Sync()
end

function Button:Disable()
    groupListener:Stop()
    Sync()
end

-- The mobs, "skipDead" or "mark" changed.
function Button:Refresh()
    Sync()
end

-- The key binding's name, in the player's language once it's known.
ns:CreateEventListener({
    PLAYER_LOGIN = function(listener)
        listener:Unregister("PLAYER_LOGIN")
        _G["BINDING_NAME_" .. Targeting.BINDING] = ns.L["combat.targeting.binding"]
    end,
}):Start()
