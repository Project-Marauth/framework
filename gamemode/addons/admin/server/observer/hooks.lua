--- Engine glue for observer mode: the noclip trigger and the cleanup paths. Observers are not gated out of voice or chat; the `hook.Remove` calls at the bottom only drop the old gates from a server that hot-reloads this file.
---
--- Every hook here is a plain `hook.Add` rather than a `ADDON:` member on purpose - the admin addon already defines `ADDON:PlayerNoClip` in `shared/hooks.lua`, and a second function member of the same name on the same ADDON table would silently replace the first, taking the noclip privilege check with it.
---@realm server

local observer = marauth.admin.observer

--- Decides whether a noclip toggle should also flip observer mode, and does it. Deferred a tick because `PlayerNoClip` runs *before* the movetype is applied, so reading `GetMoveType` inside the hook reports the state the player is leaving; the animation service works around the same thing the same way.
---
--- `PlayerNoClip` announces an *intent*, not an outcome - any other handler, or the gamemode itself, may still veto it, and this hook has no say in and no visibility of that verdict. Concealment therefore waits for the deferred tick and asks the movetype whether the noclip actually happened, because entering on the intent alone leaves a vetoed player invisible, non-solid and godmoded while still walking around. Only the entry side is checked: an exit must run whatever the movetype ended up as, or a stale veto would strand someone concealed.
---@realm server
---@param client Player
---@param bEntering boolean Whether the player is turning noclip on.
local function handleNoClip(client, bEntering)
    if ( !client:HasPrivilege(MARAUTH_PRIV_OBSERVER) ) then return end

    if ( marauth.option:Get(client, "observer.enabled", true) == false ) then return end

    timer.Simple(0, function()
        if ( !IsValid(client) ) then return end
        if ( marauth.ragdoll:IsRagdolled(client) ) then return end

        if ( bEntering ) then
            if ( client:GetMoveType() != MOVETYPE_NOCLIP ) then return end

            observer:Enter(client)
            return
        end

        observer:Exit(client)
    end)
end

hook.Add("PlayerNoClip", "marauth.admin.observer.toggle", function(client, bEntering)
    handleNoClip(client, bEntering == true)
end)

-- An observer's body is godmoded, so this is the unusual path - a forced kill, a map script, `kill` in console. The body is about to be rebuilt and `GM:PlayerSpawn` strips and re-gives weapons, so restoring a snapshot taken before all that would fight it. Abandon instead, and let them re-enter noclip if they still want to.
hook.Add("PlayerDeath", "marauth.admin.observer.death", function(client)
    if ( !observer:IsFlagged(client) ) then return end

    observer:Abandon(client)
end)

hook.Add("PlayerDisconnected", "marauth.admin.observer.cleanup", function(client)
    observer:Abandon(client, true)

    for _, other in player.Iterator() do
        if ( observer:GetTarget(other) != client ) then continue end

        observer:StopSpectating(other)
    end

    timer.Simple(0, function()
        observer:RefreshTransmit()
    end)
end)

-- A joiner has never been told to hide anything, and a promotion or demotion changes who is allowed to see whom.
hook.Add("PlayerInitialSpawn", "marauth.admin.observer.transmit", function()
    timer.Simple(0, function()
        observer:RefreshTransmit()
    end)
end)

hook.Add("OnPlayerUsergroupChanged", "marauth.admin.observer.transmit", function(client)
    if ( !IsValid(client) ) then return end

    if ( observer:IsFlagged(client) and !client:HasPrivilege(MARAUTH_PRIV_OBSERVER) ) then
        observer:Exit(client)
    end

    observer:RefreshTransmit()
end)

hook.Remove("GetPlayerVoiceRange", "marauth.admin.observer.voice")
hook.Remove("CanPlayerTransmitVoice", "marauth.admin.observer.hear")
hook.Remove("CanPlayerSendMessage", "marauth.admin.observer.chat")
