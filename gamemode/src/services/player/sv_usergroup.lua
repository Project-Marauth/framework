--- Keeps the persisted `userGroup` column on the players table in step with the live engine usergroup. The column used to be seeded once on first join and never touched again, which made it useless to anything that has to know a player's rank *before* their Player entity exists - the access gate's connect-time admin bypass being the first such consumer - or to offline staff lookups.
---@realm server

marauth.player = marauth.player or {}

--- Writes a player's current usergroup to their persisted row. No-op for bots, and harmless when the row does not exist yet: `GM:PlayerInitialSpawn` inserts it and seeds the column, so an UPDATE arriving earlier simply matches nothing.
---@realm server
---@param client Player The player whose row is refreshed.
---@param userGroup? string Group to persist. Defaults to the client's live group.
function marauth.player:PersistUserGroup(client, userGroup)
    if ( !IsValid(client) or client:IsBot() ) then return end

    userGroup = isstring(userGroup) and userGroup or client:GetUserGroup()
    if ( !isstring(userGroup) or userGroup == "" ) then return end

    local query = marauth.mysql:Update(marauth.database:Table("players"))
    query:Update("userGroup", userGroup)
    query:Where("steamID64", client:SteamID64())
    query:Execute()
end

hook.Add("OnPlayerUsergroupChanged", "marauth.player.usergroup.persist", function(client, current)
    marauth.player:PersistUserGroup(client, current)
end)
