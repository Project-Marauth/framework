local ADDON = ADDON

--- Loads the layout and retires triggers left by an earlier hot reload.
---@realm server
function ADDON:OnLoaded()
    marauth.util:IncludeDirectory("marauth/gamemode/addons/zones/effects", true)

    for _, entity in ents.Iterator() do
        if ( entity:GetClass() == "marauth_zone_trigger" ) then
            entity:Remove()
        end
    end

    marauth.zone:LoadLayout()

    for _, client in player.Iterator() do
        if ( client:GetCharacter() and client:Alive() ) then
            marauth.zone:RefreshPlayer(client)
        end
    end
end

--- Rehydrates authored records after map startup.
---@realm server
function ADDON:InitPostEntity()
    marauth.zone:LoadLayout()
end

--- Reloads the live layout after cleanup without creating trigger entities.
---@realm server
function ADDON:PostCleanupMap()
    marauth.zone:LoadLayout()

    for _, client in player.Iterator() do
        if ( client:GetCharacter() and client:Alive() ) then
            marauth.zone:RefreshPlayer(client)
        end
    end
end

--- Updates tracked physical memberships, visibility, and hysteresis.
---@realm server
function ADDON:Tick()
    marauth.zone:TickTracking()
end

--- Sends the authoritative registry to a newly ready client.
---@param client Player
function ADDON:PlayerReady(client)
    if ( !IsValid(client) ) then
        return
    end

    marauth.zone:BroadcastRegistry(client)

    if ( client:GetCharacter() and client:Alive() ) then
        marauth.zone:RefreshPlayer(client)
    end
end

--- Starts tracking once a character's spawn position settles.
---@param client Player
function ADDON:OnCharacterSpawn(client)
    marauth.zone:ClearPlayerState(client)

    client:CreateTimer("zones.spawn", 0.25, 1, function(target)
        marauth.zone:RefreshPlayer(target)
    end)
end

--- Immediately reconciles a spawn-picker teleport.
---@param client Player
function ADDON:OnPlayerSpawnSelected(client)
    marauth.zone:RefreshPlayer(client)
end

--- Releases effects on death.
---@param client Player
function ADDON:PlayerDeath(client)
    marauth.zone:ClearPlayerState(client)
end

--- Releases effects on silent death.
---@param client Player
function ADDON:PlayerSilentDeath(client)
    marauth.zone:ClearPlayerState(client)
end

--- Reconciles membership after entering a vehicle.
---@param client Player
function ADDON:PlayerEnteredVehicle(client)
    marauth.zone:RefreshPlayer(client)
end

--- Reconciles membership after leaving a vehicle.
---@param client Player
function ADDON:PlayerLeaveVehicle(client)
    marauth.zone:RefreshPlayer(client)
end

--- Releases tracking and overrides on disconnect.
---@param client Player
function ADDON:PlayerDisconnected(client)
    marauth.zone:ClearPlayerState(client)
    timer.Remove("marauth.zone.override." .. client:SteamID64())
end
