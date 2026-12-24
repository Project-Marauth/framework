--- Server half of observer mode: the snapshot/suppress/restore cycle and the transmit rules that keep an observer off ordinary clients entirely.
---
--- The shape is lifted from the player ragdoll service, which solves the same problem (take a player out of the world without removing them) and already learned the traps.
---@realm server

local observer = marauth.admin.observer

-- Restore snapshots, keyed by SteamID64. Server-only on purpose: this is the only record of what a player looked like before they vanished, and replicating it would hand every client the exact state needed to reconstruct a hidden admin.
observer.stored = observer.stored or {}

--- Captures everything concealment is about to overwrite. `SetNoTarget` has no getter, so the flag it sets is read back instead - the same trick `near_death` uses.
---@realm server
---@param client Player
---@return table snapshot
local function snapshot(client)
    local moveType = client:GetMoveType()
    if ( moveType == MOVETYPE_NOCLIP ) then
        moveType = MOVETYPE_WALK
    end

    return {
        position       = client:GetPos(),
        angles         = client:EyeAngles(),
        moveType       = moveType,
        collisionGroup = client:GetCollisionGroup(),
        solid          = client:GetSolid(),
        bNoTarget      = client:IsFlagSet(FL_NOTARGET),
        bGod           = client:HasGodMode(),
        renderMode     = client:GetRenderMode(),
        color          = client:GetColor(),
    }
end

--- Every connected player who must not see observers.
---@realm server
---@return table recipients
function observer:GetHiddenRecipients()
    local recipients = {}

    for _, target in player.Iterator() do
        if ( self:CanSeeObservers(target) ) then continue end

        recipients[#recipients + 1] = target
    end

    return recipients
end

--- Sets one transmit block on a player body, its children and its weapons. The wiki is explicit that `SetPreventTransmit` has to be applied to an entity's children as well, and a player's weapons are children - miss them and a hidden admin leaves a rifle hanging in the air.
---@realm server
---@param client Player The body to block or unblock.
---@param recipients table Players the block applies to.
---@param bHide boolean True to stop networking the body to them, false to resume.
local function setTransmit(client, recipients, bHide)
    if ( #recipients == 0 ) then return end

    client:SetPreventTransmit(recipients, bHide)

    for _, child in ipairs(client:GetChildren()) do
        if ( !IsValid(child) ) then continue end

        child:SetPreventTransmit(recipients, bHide)
    end

    for _, weapon in ipairs(client:GetWeapons()) do
        if ( !IsValid(weapon) ) then continue end

        weapon:SetPreventTransmit(recipients, bHide)
    end
end

--- Applies or lifts the transmit block for one observer, setting it for every connected player rather than only the current hidden set. A block stays on a viewer until it is lifted for that viewer by name, so a viewer who was hidden from when the block went on and may see observers by the time it comes off (a joiner whose usergroup loaded late, a staff member back on duty) has to be unblocked explicitly. Otherwise they stop receiving the observer's body for the rest of their session, which showed as players standing invisible next to them until a rejoin.
---@realm server
---@param client Player The observer.
---@param bHide boolean True to hide them from everyone who may not see observers, false to show them to everyone.
function observer:ApplyTransmit(client, bHide)
    if ( !IsValid(client) ) then return end

    local hidden, shown = {}, {}

    for _, target in player.Iterator() do
        if ( target == client ) then continue end

        if ( bHide and !self:CanSeeObservers(target) ) then
            hidden[#hidden + 1] = target
        else
            shown[#shown + 1] = target
        end
    end

    setTransmit(client, shown, false)
    setTransmit(client, hidden, true)
end

--- Recomputes the transmit block for every player. Called when the set of people who may see observers changes: someone connects, someone is promoted or demoted, someone goes on or off duty, someone disconnects. Players who are not observing are unblocked for everyone, which also clears a block a previous version of this file left behind.
---@realm server
function observer:RefreshTransmit()
    for _, client in player.Iterator() do
        self:ApplyTransmit(client, self:IsObserving(client))
    end
end

observer:RefreshTransmit()

--- Hides the body. Everything here is reversed by `Reveal`, in the same order, so the pair can be read side by side.
---@realm server
---@param client Player
function observer:Conceal(client)
    client:SetNoDraw(true)
    client:DrawShadow(false)
    client:SetNotSolid(true)
    client:SetCollisionGroup(COLLISION_GROUP_WORLD)
    client:SetNoTarget(true)
    client:GodEnable()

    client:DrawWorldModel(false)

    self:ApplyTransmit(client, true)
end

--- Puts the body back exactly as it was found.
---@realm server
---@param client Player
---@param restore table The snapshot taken on entry.
function observer:Reveal(client, restore)
    self:ApplyTransmit(client, false)

    client:SetNoDraw(false)
    client:DrawShadow(true)
    client:SetNotSolid(false)
    client:SetCollisionGroup(restore.collisionGroup or COLLISION_GROUP_PLAYER)
    client:SetNoTarget(restore.bNoTarget == true)
    client:DrawWorldModel(true)

    if ( restore.solid != nil ) then
        client:SetSolid(restore.solid)
    end

    if ( !restore.bGod ) then
        client:GodDisable()
    end
end

--- Puts a player into observer mode. Safe to call twice; the second call is a no-op rather than a snapshot of the already-concealed state, which would make the restore permanent.
---
--- Fires `CanPlayerEnterObserver(client)` before concealing anything; return false (and a reason, shown to the player) to refuse. A refused player keeps whatever noclip they already have, unconcealed.
---@realm server
---@param client Player
---@return boolean bEntered
function observer:Enter(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return false end
    if ( marauth.ragdoll:IsRagdolled(client) ) then return false end
    if ( self:IsObserving(client) ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_OBSERVER) ) then return false end

    local bPermitted, permitReason = hook.Run("CanPlayerEnterObserver", client)
    if ( bPermitted == false ) then
        client:Notify(isstring(permitReason) and permitReason or "@admin.server.observer.refused", MARAUTH_TYPE_ERROR)
        return false
    end

    self.stored[client:SteamID64()] = snapshot(client)

    client:SetSyncVar(MARAUTH_OBSERVER_VAR_ACTIVE, true)
    client:SetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, "")

    self:Conceal(client)

    marauth.util:Print("[OBSERVER] " .. client:Nick() .. " entered observer mode.")
    hook.Run("OnObserverEntered", client)

    return true
end

--- Takes a player out of observer mode and restores the snapshot.
---@realm server
---@param client Player
---@param bTeleportBack? boolean Return them to where they entered. Defaults to their own `observer.teleportBack` option.
---@return boolean bExited
function observer:Exit(client, bTeleportBack)
    if ( !IsValid(client) ) then return false end

    local steamID64 = client:SteamID64()
    local restore = self.stored[steamID64]
    if ( !istable(restore) and !self:IsFlagged(client) ) then return false end

    self.stored[steamID64] = nil

    client:SetSyncVar(MARAUTH_OBSERVER_VAR_ACTIVE, false)
    client:SetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, "")

    self:StopSpectating(client)
    self:Reveal(client, istable(restore) and restore or {})

    if ( !istable(restore) ) then return true end

    if ( bTeleportBack == nil ) then
        bTeleportBack = marauth.option:Get(client, "observer.teleportBack", false) == true
    end

    timer.Simple(0, function()
        if ( !IsValid(client) ) then return end
        if ( marauth.ragdoll:IsRagdolled(client) or self:IsFlagged(client) ) then return end

        client:SetMoveType(restore.moveType or MOVETYPE_WALK)

        if ( !bTeleportBack or !isvector(restore.position) ) then return end

        client:SetPos(restore.position)

        if ( isangle(restore.angles) ) then
            client:SetEyeAngles(restore.angles)
        end
    end)

    marauth.util:Print("[OBSERVER] " .. client:Nick() .. " left observer mode.")
    hook.Run("OnObserverExited", client)

    return true
end

--- Drops a player out of observer mode without restoring anything, for the paths where the body is about to be rebuilt anyway (death, disconnect, map change). Clearing the transmit block still matters: a stale block outlives the player slot and would hide whoever reuses it.
---@realm server
---@param client Player
---@param bLeaving? boolean Set on the disconnect path, where writing syncvars is worse than useless.
function observer:Abandon(client, bLeaving)
    if ( !IsValid(client) ) then return end

    self.stored[client:SteamID64()] = nil

    self:StopSpectating(client)
    self:ApplyTransmit(client, false)

    if ( bLeaving ) then return end

    client:SetSyncVar(MARAUTH_OBSERVER_VAR_ACTIVE, false)
    client:SetSyncVar(MARAUTH_OBSERVER_VAR_TARGET, "")
end
