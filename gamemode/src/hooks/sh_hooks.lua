--- Returns the description of the game.
---@realm shared
function GM:GetGameDescription()
    local schema = SCHEMA and SCHEMA.name or nil
    return "Project: Marauth" .. (self and schema and " | " .. schema or "")
end

--- Boots the gamemode: loads addon addons, initializes the schema, and connects the database on the server.
---@realm shared
function GM:Initialize()
    marauth.util:MarkPhase("initialize")
    marauth.util:BeginListingCache()

    marauth.addon:Include("marauth/gamemode/addons")
    marauth.util:MarkPhase("framework.addons")

    marauth.schema:Initialize()

    marauth.util:EndListingCache()
    marauth.util:EndBootPrecache()

    if ( CLIENT ) then
        marauth.util:BeginJoinTiming()
    end

    if ( SERVER ) then
        marauth.database:Initialize()
        marauth.util:MarkPhase("database")
    end
end

--- Hands the refresh to `marauth.reload`, which debounces it and re-walks the addon and schema trees once per save.
---@realm shared
function GM:OnReloaded()
    marauth.reload:Schedule()
end

-- Strips the HL2 suit zoom out of every command. Shared on purpose: `StartCommand` runs on the client as the command is generated and on the server as it is received, so removing the key on both sides means the client predicts no zoom (no darkened-screen flicker) and a client that sends `+zoom` by hand is still refused. Weapon scopes are unaffected - they run on their own input, not `IN_ZOOM`.
hook.Add("StartCommand", "marauth.blockSuitZoom", function(client, userCmd)
    userCmd:RemoveKey(IN_ZOOM)
end)
