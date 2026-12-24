--- Server-side animation lifecycle. Refreshes the per-player active activity table whenever the model or hold type changes, resets the weapon-raised flag on respawn, and clears any active forced sequence on death/disconnect.

local function refresh(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    marauth.animation:RefreshActiveTable(client)
end

local function clearForcedSequence(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local clientTable = client:GetTable()
    if ( clientTable.marauth and clientTable.marauth.forcedSequence ) then
        client:LeaveSequence()
    end
end

local function detectHoldTypeChange(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local clientTable = client:GetTable()
    local previous = clientTable.marauth and clientTable.marauth.holdType
    local current = marauth.animation:GetHoldType(client)
    if ( previous == current ) then return end

    marauth.animation:RefreshActiveTable(client)
end

hook.Add("OnCharacterLoadout", "marauth.animation.OnCharacterLoadout", function(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    client:SetWeaponRaised(false)
    clearForcedSequence(client)
    marauth.animation:RefreshActiveTable(client)
end)

hook.Add("OnCharacterSet", "marauth.animation.OnCharacterSet", function(client)
    refresh(client)
end)

local function refreshFromCharacter(character)
    if ( !character ) then return end

    refresh(character:GetPlayer())
end

hook.Add("OnCharacterFactionChanged", "marauth.animation.OnCharacterFactionChanged", refreshFromCharacter)
hook.Add("OnCharacterClassChanged", "marauth.animation.OnCharacterClassChanged", refreshFromCharacter)

hook.Add("PlayerSwitchWeapon", "marauth.animation.PlayerSwitchWeapon", function(client, _, newWeapon)
    if ( !IsValid(newWeapon) ) then return end

    if ( marauth.util:IsValidPlayer(client) ) then
        client:SetWeaponRaised(client:IsWeaponRaiseForced(newWeapon))
    end

    timer.Simple(0, function()
        refresh(client)
    end)
end)

hook.Add("PlayerNoClip", "marauth.animation.PlayerNoClip", function(client)
    timer.Simple(0, function()
        refresh(client)
    end)
end)

-- Commands between looks at each player's hold type. A weapon switch refreshes straight away through `PlayerSwitchWeapon`; this only catches a weapon that changes its own hold type, and a few commands of lag there cannot be seen.
local HOLD_TYPE_POLL_COMMANDS = 4

-- How many commands each player has run since their hold type was last looked at. Counted per player instead of read off the server tick, because this hook runs once per command and a player's commands do not land on every tick: a rule tied to the tick number could keep skipping one player for as long as their commands arrived on the wrong ticks.
local holdTypePolls = setmetatable({}, { __mode = "k" })

hook.Add("PlayerPostThink", "marauth.animation.PlayerPostThink", function(client)
    local count = ( holdTypePolls[client] or 0 ) + 1

    if ( count < HOLD_TYPE_POLL_COMMANDS ) then
        holdTypePolls[client] = count
        return
    end

    holdTypePolls[client] = 0

    detectHoldTypeChange(client)
end)

hook.Add("PlayerDeath", "marauth.animation.PlayerDeath", function(client)
    clearForcedSequence(client)
end)

hook.Add("PlayerDisconnected", "marauth.animation.PlayerDisconnected", function(client)
    clearForcedSequence(client)
end)
