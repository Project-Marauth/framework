---@class marauth.accountLink
--- Server half of the account link: the remembered answers, the setter a platform bridge calls, and the notice an unlinked player gets once they are in.
---@realm server
---@field confirmed table<string, boolean> SteamID64s the platform has answered for this session. A remembered answer never overrides one of these.
---@field remembered table<string, boolean> The answer stored for each connected account, as last read from or written to the table.
---@field ready table<string, boolean> SteamID64s that have reached `PlayerReady`, so a notice is only sent once it can be seen.
---@field notified table<string, boolean> SteamID64s already shown the notice this session.

local accountLink = marauth.accountLink

-- One row per account the platform has answered for. Registered at addon load, which `GM:Initialize` runs before `marauth.database:Initialize`, so `SetupTables` creates it on the same boot.
marauth.database.tables.account_links = marauth.database.tables.account_links or {
    key = "account_links",
    primaryKey = "steamID64",
    columns = {
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"linked",    "INT NOT NULL DEFAULT 0"},
        {"updatedAt", "INT UNSIGNED"},
    },
}

accountLink.confirmed = accountLink.confirmed or {}
accountLink.remembered = accountLink.remembered or {}
accountLink.ready = accountLink.ready or {}
accountLink.notified = accountLink.notified or {}

--- Records the answer for a connected player and fires `OnAccountLinkChanged(client, bLinked, previous)` when the state moved. A confirmed answer, the one a platform bridge reports, always applies and is remembered for the next join. An unconfirmed one, restored from that memory, only fills in until the platform answers.
---@realm server
---@param client Player The player the answer is about.
---@param bLinked boolean Whether their account has Discord linked.
---@param bConfirmed? boolean True when the answer comes from the platform itself.
function accountLink:SetLinked(client, bLinked, bConfirmed)
    if ( !IsValid(client) or !client:IsPlayer() or client:IsBot() ) then return end
    if ( !isbool(bLinked) ) then return end

    local steamID64 = client:SteamID64()
    if ( !bConfirmed and self.confirmed[steamID64] ) then return end

    if ( bConfirmed ) then
        self.confirmed[steamID64] = true
        self:Remember(steamID64, bLinked)
    end

    local previous = self:GetState(client)
    if ( previous == bLinked ) then return end

    client:SetLocalSyncVar(MARAUTH_ACCOUNT_LINK_VAR, bLinked)

    hook.Run("OnAccountLinkChanged", client, bLinked, previous)
end

--- Stores a confirmed answer, writing only when it differs from what is already stored. Looks the row up first, because a join's restore may still be in flight and the row may exist without this session knowing.
---@realm server
---@param steamID64 string
---@param bLinked boolean
function accountLink:Remember(steamID64, bLinked)
    if ( self.remembered[steamID64] == bLinked ) then return end

    self.remembered[steamID64] = bLinked

    local tableName = marauth.database:Table("account_links")
    local value = bLinked and 1 or 0

    local lookup = marauth.mysql:Select(tableName)
    lookup:Select("steamID64")
    lookup:Where("steamID64", steamID64)

    lookup:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[accountLink] could not look up " .. steamID64 .. ": " .. tostring(result))
            return
        end

        local query

        if ( istable(result) and result[1] != nil ) then
            query = marauth.mysql:Update(tableName)
            query:Update("linked", value)
            query:Update("updatedAt", os.time())
            query:Where("steamID64", steamID64)
        else
            query = marauth.mysql:Insert(tableName)
            query:Insert("steamID64", steamID64)
            query:Insert("linked", value)
            query:Insert("updatedAt", os.time())
        end

        query:Execute()
    end)

    lookup:Execute()
end

--- Applies the stored answer to a joining player, so a linked account keeps its limits lifted while the platform is slow or unreachable. A player with no stored answer stays unanswered, which the limits treat as unlinked.
---@realm server
---@param client Player
function accountLink:Restore(client)
    if ( !IsValid(client) or client:IsBot() ) then return end

    local steamID64 = client:SteamID64()

    local query = marauth.mysql:Select(marauth.database:Table("account_links"))
    query:Select("linked")
    query:Where("steamID64", steamID64)

    query:Callback(function(result, status)
        if ( status == false ) then
            marauth.util:PrintError("[accountLink] could not restore " .. steamID64 .. ": " .. tostring(result))
            return
        end

        local row = istable(result) and result[1] or nil
        if ( !istable(row) or self.confirmed[steamID64] ) then return end
        if ( !IsValid(client) ) then return end

        local bLinked = tonumber(row.linked) == 1
        self.remembered[steamID64] = bLinked

        self:SetLinked(client, bLinked, false)
    end)

    query:Execute()
end

--- Shows the notice about the limits once per session, after the player is in and only when the platform has said their account is unlinked.
---@realm server
---@param client Player
function accountLink:NotifyIfRestricted(client)
    if ( !IsValid(client) ) then return end

    local steamID64 = client:SteamID64()
    if ( !self.ready[steamID64] or self.notified[steamID64] ) then return end
    if ( self:GetState(client) != false or !self:IsRestricted(client) ) then return end

    local message = self:GetNoticeMessage()
    if ( !message ) then return end

    self.notified[steamID64] = true

    client:Notify(message, MARAUTH_TYPE_INFO, tonumber(MARAUTH_CONFIG_UNLINKED_NOTICE_DURATION) or 15)
end

--- Marks a player as in, then shows them the notice if the answer arrived before they did.
---@realm server
---@param client Player
function accountLink:OnPlayerReady(client)
    if ( !IsValid(client) or client:IsBot() ) then return end

    self.ready[client:SteamID64()] = true
    self:NotifyIfRestricted(client)
end

--- Drops everything held for a leaving player. Their stored answer stays in the table for the next join.
---@realm server
---@param client Player
function accountLink:Forget(client)
    if ( !IsValid(client) ) then return end

    local steamID64 = client:SteamID64()
    self.confirmed[steamID64] = nil
    self.remembered[steamID64] = nil
    self.ready[steamID64] = nil
    self.notified[steamID64] = nil
end
