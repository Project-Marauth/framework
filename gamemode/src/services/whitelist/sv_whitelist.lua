--- Whitelist mutators. A grant is a rare, deliberate act rather than a tick, so unlike progression these write through `CHARACTER:SetStoredSyncVar` and pay for the character sync: the alternative is a bespoke net path for something that happens a handful of times a day.
---@realm server

--- Grants a whitelist to a character. Refuses ids no registered role declares, so a typo in a command is reported rather than stored forever against nothing.
---@realm server
---@param character CHARACTER
---@param whitelistID string
---@param granter? Player Staff member or superior responsible, for the log line.
---@return boolean success
---@return string|nil reason A `MARAUTH_WHITELIST_FAIL_*` code when refused.
function marauth.whitelist:Grant(character, whitelistID, granter)
    if ( !istable(character) ) then return false, MARAUTH_WHITELIST_FAIL_NO_CHARACTER end
    if ( !self:IsValidID(whitelistID) ) then return false, MARAUTH_WHITELIST_FAIL_UNKNOWN_ID end

    local key = MARAUTH_DATA_WHITELIST_PREFIX .. whitelistID
    if ( character:GetStoredSyncVar(key, false) == true ) then return false, MARAUTH_WHITELIST_FAIL_ALREADY end

    character:SetStoredSyncVar(key, true, marauth.sync.enums.TYPE.RECIPIENTS, character:GetPlayer())
    marauth.character:Save(character)

    marauth.util:Print("[whitelist] granted \"" .. whitelistID .. "\" to character " .. tostring(character:GetID()) .. " (" .. character:GetName() .. ")" .. ( IsValid(granter) and " by " .. granter:SteamID64() or "" ))
    hook.Run("OnCharacterWhitelistGranted", character, whitelistID, granter)

    return true
end

--- Revokes a whitelist from a character. A privilege-backed grant is untouched: that lives on the usergroup, and taking it away is a usergroup edit rather than a per-character one.
---@realm server
---@param character CHARACTER
---@param whitelistID string
---@param granter? Player
---@return boolean success
---@return string|nil reason
function marauth.whitelist:Revoke(character, whitelistID, granter)
    if ( !istable(character) ) then return false, MARAUTH_WHITELIST_FAIL_NO_CHARACTER end
    if ( !isstring(whitelistID) or whitelistID == "" ) then return false, MARAUTH_WHITELIST_FAIL_UNKNOWN_ID end

    local key = MARAUTH_DATA_WHITELIST_PREFIX .. whitelistID
    if ( character:GetStoredSyncVar(key, false) != true ) then return false, MARAUTH_WHITELIST_FAIL_NOT_HELD end

    character:SetStoredSyncVar(key, false, marauth.sync.enums.TYPE.RECIPIENTS, character:GetPlayer())
    marauth.character:Save(character)

    marauth.util:Print("[whitelist] revoked \"" .. whitelistID .. "\" from character " .. tostring(character:GetID()) .. " (" .. character:GetName() .. ")" .. ( IsValid(granter) and " by " .. granter:SteamID64() or "" ))
    hook.Run("OnCharacterWhitelistRevoked", character, whitelistID, granter)

    return true
end

--- Removes a character from a role they can no longer hold after a revoke. The join paths gate on the whitelist, but nothing re-checks a role the character is already in, so without this a revoked unit keeps the faction and class (and the spawn zone that goes with it) until they change role by hand.
---@realm server
---@param character CHARACTER
---@param whitelistID string The id that was just revoked.
hook.Add("OnCharacterWhitelistRevoked", "marauth.whitelist.evict", function(character, whitelistID)
    if ( !istable(character) or !marauth.whitelist:IsEnabled() ) then return end

    local faction = marauth.faction:GetByIndex(character:GetFaction())
    local class = marauth.class:GetByIndex(character:GetClass())

    local bFactionBarred = istable(faction) and select(2, marauth.whitelist:CanUseRole(character, "faction", faction)) == whitelistID
    local bClassBarred = istable(class) and select(2, marauth.whitelist:CanUseRole(character, "class", class)) == whitelistID
    if ( !bFactionBarred and !bClassBarred ) then return end

    character:JoinFactionAndClass(tonumber(MARAUTH_CONFIG_DEFAULT_FACTION) or 0, tonumber(MARAUTH_CONFIG_DEFAULT_CLASS) or 0)
    marauth.character:Save(character)

    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    client:Notify("@whitelist.revoked", MARAUTH_TYPE_NOTICE)

    if ( client:Alive() ) then
        client:Spawn()
    end
end)

--- Grants a whitelist to a character of a player who is not connected, by restoring their characters from the database and writing to the one named. This is the cost of per-character grants: an offline grant has to say which character it means, so the caller supplies a character id.
---@realm server
---@param steamID64 string Target account.
---@param characterID number Character to grant to.
---@param whitelistID string
---@param granter? Player
---@param callback? fun(bSuccess: boolean, reason: string|nil)
function marauth.whitelist:GrantOffline(steamID64, characterID, whitelistID, granter, callback)
    callback = isfunction(callback) and callback or function() end

    if ( !isstring(steamID64) or steamID64 == "" ) then return callback(false, MARAUTH_WHITELIST_FAIL_NO_CHARACTER) end
    if ( !self:IsValidID(whitelistID) ) then return callback(false, MARAUTH_WHITELIST_FAIL_UNKNOWN_ID) end

    characterID = tonumber(characterID)
    if ( !characterID ) then return callback(false, MARAUTH_WHITELIST_FAIL_NO_CHARACTER) end

    local target = player.GetBySteamID64(steamID64)
    if ( IsValid(target) ) then
        local character = target:GetCharacter()
        if ( istable(character) and character:GetID() == characterID ) then
            local bSuccess, reason = self:Grant(character, whitelistID, granter)
            return callback(bSuccess, reason)
        end
    end

    marauth.character:Restore(steamID64, function(characters)
        if ( !istable(characters) ) then return callback(false, MARAUTH_WHITELIST_FAIL_NO_CHARACTER) end

        for _, character in pairs(characters) do
            if ( !istable(character) or character:GetID() != characterID ) then continue end

            local bSuccess, reason = marauth.whitelist:Grant(character, whitelistID, granter)
            return callback(bSuccess, reason)
        end

        callback(false, MARAUTH_WHITELIST_FAIL_NO_CHARACTER)
    end)
end
