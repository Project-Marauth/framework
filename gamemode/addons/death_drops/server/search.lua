---@class marauth.deathDrops
--- Searching bodies: the gate, the timed search, and the access grant that lets a finished search open the body's belongings through `marauth.storage`. Mirrors the lootable service: the record has no entity binding, so the only way in is the grant a completed search creates, re-checked on every storage message.
---@realm server
---@field grants table SteamID64 -> { recordID, body } take-phase grants, consumed by the body storage type's `CanAccess`.

marauth.deathDrops.grants = marauth.deathDrops.grants or {}

--- Runs every gate for searching a body: a conscious searcher with a character, a body that is a corpse or a downed casualty, eyes within `MARAUTH_CONFIG_DEATHDROPS_DISTANCE`, and the schema's say through `CanPlayerSearchBody(client, body, owner)`. Checked before the search, again when it finishes, and on every message while the belongings are open.
---@realm server
---@param client Player Searching player.
---@param body Entity Body being searched.
---@return boolean bAllowed
---@return string|nil reason Refusal for the player when bAllowed is false.
function marauth.deathDrops:CanSearch(client, body)
    if ( !marauth.util:IsValidPlayer(client) or !marauth.inventory:CanInteract(client) ) then return false, "@deathdrops.reason.busy" end
    if ( !istable(client:GetCharacter()) ) then return false end
    if ( !self:GetBodyState(body) ) then return false, "@deathdrops.reason.nothingsearch" end

    if ( client:EyePos():DistToSqr(body:GetPos()) > MARAUTH_CONFIG_DEATHDROPS_DISTANCE * MARAUTH_CONFIG_DEATHDROPS_DISTANCE ) then
        return false, "@deathdrops.reason.far"
    end

    if ( self:RequiresHarvest(body) and !self:IsHarvested(body) ) then
        return false, "@deathdrops.reason.strapped"
    end

    local bAllowed, reason = hook.Run("CanPlayerSearchBody", client, body, marauth.ragdoll:GetOwner(body))
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or "@deathdrops.reason.nosearch"
    end

    return true
end

--- Starts the timed search of a body. A downed owner is told somebody is going through their belongings, since they are lying right there.
---@realm server
---@param client Player Searching player.
---@param body Entity Body to search.
function marauth.deathDrops:BeginSearch(client, body)
    local bAllowed, reason = self:CanSearch(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    local bDowned = self:GetBodyState(body) == MARAUTH_DEATHDROPS_STATE_DOWNED

    marauth.interaction:Begin(client, {
        duration = bDowned and MARAUTH_CONFIG_DEATHDROPS_SEARCH_DOWNED or MARAUTH_CONFIG_DEATHDROPS_SEARCH_CORPSE,
        label = "@deathdrops.action.searching",
        color = MARAUTH_COLOR_GRAY,
        cancelOnMovement = true,
        ctx = { body = body },
        onCheck = function(searcher, ctx)
            return IsValid(ctx.body) and marauth.deathDrops:CanSearch(searcher, ctx.body) == true
        end,
        onComplete = function(searcher, ctx)
            marauth.deathDrops:CompleteSearch(searcher, ctx.body)
        end,
    })

    local owner = bDowned and marauth.ragdoll:GetOwner(body) or nil
    if ( IsValid(owner) ) then
        owner:Notify("@deathdrops.notify.searched", MARAUTH_TYPE_ALERT)
    end
end

--- Finishes a search: a downed owner's death drops move onto their body now if they have not already, then the searcher is granted the body's belongings and the inventory tab opens on them, with the person on the ground on the character side.
---@realm server
---@param client Player Searching player.
---@param body Entity Body searched.
function marauth.deathDrops:CompleteSearch(client, body)
    local bAllowed, reason = self:CanSearch(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    local owner = marauth.ragdoll:GetOwner(body)
    self:Track(body, owner)

    if ( self:GetBodyState(body) == MARAUTH_DEATHDROPS_STATE_DOWNED and IsValid(owner) ) then
        self:DropToBody(owner, body)
    end

    self:EnsureContainer(body, function(record)
        if ( !IsValid(client) ) then return end

        if ( !istable(record) ) then
            client:Notify("@deathdrops.reason.failed", MARAUTH_TYPE_ALERT)
            return
        end

        if ( !IsValid(body) or !self:CanSearch(client, body) ) then return end

        self:GrantAccess(client, record, body)

        if ( !marauth.storage:Open(client, record) ) then
            self:RevokeAccess(client)
            return
        end

        local identity = self:DescribeBody(body, client)

        net.Start("marauth.deathDrops.open")
            net.WriteUInt(record:GetID(), 32)
            net.WriteUInt(body:EntIndex(), 32)
            net.WriteTable(identity)
        net.Send(client)

        hook.Run("OnPlayerSearchedBody", client, body, record)
    end)
end

--- Grants a searcher access to a body's belongings until their storage session closes.
---@realm server
---@param client Player Searcher.
---@param record table Body record.
---@param body Entity Body the grant is anchored to.
function marauth.deathDrops:GrantAccess(client, record, body)
    self.grants[client:SteamID64()] = {
        recordID = record:GetID(),
        body = body,
    }
end

--- Revokes a searcher's grant. Accepts a Player or a SteamID64 (disconnect cleanup).
---@realm server
---@param client Player|string Player or SteamID64.
function marauth.deathDrops:RevokeAccess(client)
    local key = isstring(client) and client or ( IsValid(client) and client:SteamID64() or nil )
    if ( !key ) then return end

    self.grants[key] = nil
end

--- Storage `CanAccess` for body records: a live grant for this record, a body that still owns it and is still searchable, and a searcher still within reach. Failing any of these closes the session on its next message.
---@realm server
---@param client Player Player using the session.
---@param record table Body record.
---@return boolean bAllowed
function marauth.deathDrops:CanAccessRecord(client, record)
    if ( !marauth.util:IsValidPlayer(client) or !istable(record) ) then return false end

    local grant = self.grants[client:SteamID64()]
    if ( !istable(grant) or grant.recordID != record:GetID() or !IsValid(grant.body) ) then return false end

    local data = self.bodies[grant.body]
    if ( !istable(data) or data.recordID != record:GetID() ) then return false end

    if ( !self:CanSearch(client, grant.body) ) then
        self:RevokeAccess(client)
        return false
    end

    return true
end
