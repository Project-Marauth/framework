local PLAYER = marauth.player.meta

--- Resolves a numeric movement setting from the class, faction, or framework default.
---@param class table|nil
---@param faction table|nil
---@param key string
---@param fallback number
---@return number
local function ResolveMovementValue(class, faction, key, fallback)
    if ( istable(class) and isnumber(class[key]) ) then return class[key] end
    if ( istable(faction) and isnumber(faction[key]) ) then return faction[key] end

    return fallback
end

--- Applies walkSpeed, runSpeed, slowWalkSpeed, crouchedWalkSpeed (a fraction), ladderClimbSpeed, and jumpPower from the active class, falling back per field to its faction and then framework defaults.
---@realm server
function PLAYER:ApplyMovementSpeeds()
    local character = self:GetCharacter()
    local class, faction

    if ( character ) then
        local factionIndex = character:GetFaction()
        faction = marauth.faction:GetByIndex(factionIndex)
        class = marauth.class:GetByIndex(character:GetClass())
        if ( istable(class) and class.faction != factionIndex ) then
            class = nil
        end
    end

    self:SetWalkSpeed(ResolveMovementValue(class, faction, "walkSpeed", MARAUTH_CONFIG_SPEED_WALK))
    self:SetRunSpeed(ResolveMovementValue(class, faction, "runSpeed", MARAUTH_CONFIG_SPEED_RUN))
    self:SetSlowWalkSpeed(ResolveMovementValue(class, faction, "slowWalkSpeed", MARAUTH_CONFIG_SPEED_SLOW_WALK))
    self:SetCrouchedWalkSpeed(ResolveMovementValue(class, faction, "crouchedWalkSpeed", MARAUTH_CONFIG_SPEED_CROUCH_FRACTION))
    self:SetLadderClimbSpeed(ResolveMovementValue(class, faction, "ladderClimbSpeed", MARAUTH_CONFIG_SPEED_LADDER))
    self:SetJumpPower(ResolveMovementValue(class, faction, "jumpPower", MARAUTH_CONFIG_JUMP_POWER))
end

--- Narrows the hull to `MARAUTH_PLAYER_HULL_WIDTH` and broadcasts the width through `MARAUTH_PLAYER_HULL_SYNCVAR`, since the engine does not network `SetHull`.
---@realm server
function PLAYER:ApplyHull()
    self:SetHullWidth(MARAUTH_PLAYER_HULL_WIDTH)

    if ( self:GetSyncVar(MARAUTH_PLAYER_HULL_SYNCVAR) == MARAUTH_PLAYER_HULL_WIDTH ) then return end

    self:SetSyncVar(MARAUTH_PLAYER_HULL_SYNCVAR, MARAUTH_PLAYER_HULL_WIDTH)
end

for _, client in player.Iterator() do
    client:ApplyHull()
end

--- Refreshes existing first-person hands after a model or role change; spawning creates the entity through SetupHands.
---@realm server
function PLAYER:RefreshHands()
    local hands = self:GetHands()
    if ( !IsValid(hands) ) then return end

    hook.Run("PlayerSetHandsModel", self, hands)
end

--- Sets the player's active character, applies its model, skin, and movement settings, networks it to all clients, and fires `OnCharacterSet`.
---@realm server
---@param character table The character table to activate.
function PLAYER:SetCharacter(character)
    local clientTable = self:GetTable()
    clientTable.marauth = clientTable.marauth or {}
    clientTable.marauth.character = setmetatable(character, {__index = marauth.character.meta})

    self:SetModel(character.model or "models/player/kleiner.mdl")
    self:SetSkin(character.skin or 0)
    self:ApplyMovementSpeeds()

    marauth.character:BroadcastNetworked(self, character)

    hook.Run("OnCharacterSet", self, character)
    self:RefreshHands()

    marauth.util:PrintDebug(self:SteamName() .. " has set their character to " .. character.name)
end

--- Re-broadcasts the player's active character to all clients. No-op when no character is loaded.
---@realm server
function PLAYER:SyncCharacter()
    local clientTable = self:GetTable()
    if ( !clientTable.marauth or !clientTable.marauth.character ) then return end

    marauth.character:BroadcastNetworked(self, clientTable.marauth.character)
end

-- ---------------------------------------------------------------------------
-- Inventory shortcuts (server mutations)
-- ---------------------------------------------------------------------------
-- One-call wrappers over the INVENTORY meta. They resolve the character and inventory, then forward to the underlying mutator. All return the underlying `(bSuccess, value, code)` shape so callers can branch on the failure code if they care, or just check `bSuccess`.

--- Gives the player's active character `count` items of `class`, placing them at the first available position(s) in the backpack. Pass-through to `INVENTORY:AddItem`.
---@realm server
---@param class string Item registry id.
---@param count number Defaults to 1.
---@param data? table Per-instance extras shared by every row.
---@return boolean bSuccess
---@return table rowIDs Array of allocated row ids.
---@return string|nil code Failure code: `NO_INVENTORY`, `UNKNOWN_CLASS`, or `NO_SPACE`.
function PLAYER:GiveItem(class, count, data)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, {}, "NO_INVENTORY" end

    return inventory:AddItem(class, count, data)
end

--- Removes up to `count` items of `class` from the player's backpack. Pass-through to `INVENTORY:RemoveItem`.
---@realm server
---@param class string Item registry id.
---@param count number Defaults to 1.
---@return boolean bSuccess
---@return table rowIDs Array of removed row ids.
---@return string|nil code Failure code: `NO_INVENTORY`, `UNKNOWN_CLASS`, or `NOT_ENOUGH`.
function PLAYER:TakeItem(class, count)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, {}, "NO_INVENTORY" end

    return inventory:RemoveItem(class, count)
end

--- Grants and equips an item in one call. Useful for NPCs and admin tools that hand out gear directly into an equipment slot, bypassing the backpack. Pass-through to `INVENTORY:GrantEquipped`.
---@realm server
---@param class string Item registry id.
---@param slotKey string
---@param miscIndex? number Required when slotKey == MARAUTH_EQUIPMENT_MISC.
---@param data? table
---@return boolean bSuccess
---@return number|nil rowID
---@return string|nil code
function PLAYER:GiveItemEquipped(class, slotKey, miscIndex, data)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, nil, "NO_INVENTORY" end

    return inventory:GrantEquipped(self:GetCharacter(), class, slotKey, miscIndex, data)
end

--- Grants and wears an item in one call. Mirror of `GiveItemEquipped` for the apparel system.
---@realm server
---@param class string Item registry id.
---@param slotKey string
---@param data? table
---@return boolean bSuccess
---@return number|nil rowID
---@return string|nil code
function PLAYER:GiveItemWorn(class, slotKey, data)
    local inventory = self:GetInventory()
    if ( !istable(inventory) ) then return false, nil, "NO_INVENTORY" end

    return inventory:GrantWorn(self:GetCharacter(), class, slotKey, data)
end

-- ---------------------------------------------------------------------------
-- Usergroup change observer
-- ---------------------------------------------------------------------------
-- marauth leans on stock GMod usergroups and never emitted a change event, so integrations had to poll for them. Wrapping the engine `SetUserGroup` lets role mirrors (Discord sync, audit logs) react the moment a group changes, regardless of which admin mod made the call. The original is stashed once so repeated file reloads never double-wrap it.

PLAYER.SetUserGroupInternal = PLAYER.SetUserGroupInternal or PLAYER.SetUserGroup

--- Sets the player's usergroup, then fires `OnPlayerUsergroupChanged(client, newGroup, oldGroup)` when the effective group actually changed. Drop-in replacement for the engine method - call it exactly like the stock `SetUserGroup`.
---@realm server
---@param name string The usergroup id to assign.
function PLAYER:SetUserGroup(name)
    local previous = self:GetUserGroup()
    self:SetUserGroupInternal(name)

    local current = self:GetUserGroup()
    if ( previous != current ) then
        hook.Run("OnPlayerUsergroupChanged", self, current, previous)
    end
end

-- ---------------------------------------------------------------------------
-- Kick observer
-- ---------------------------------------------------------------------------
-- A kick has several sources and no engine event that says which one it was, so the engine method is wrapped the same way `SetUserGroup` is above. The original is stashed once so repeated file reloads never double-wrap it.

PLAYER.KickInternal = PLAYER.KickInternal or PLAYER.Kick

--- Fires `OnPlayerKicked(client, reason, source)`, then removes the player. Drop-in replacement for the engine method; a listener that fails cannot stop the kick, and the hook runs first because the player stops being usable the moment the engine drops them.
---@realm server
---@param reason? string Disconnect message.
---@param source? string What removed them, such as `"ban"`, `"access"`, `"anticheat"` or `"workshop"`.
function PLAYER:Kick(reason, source)
    ProtectedCall(hook.Run, "OnPlayerKicked", self, reason, source)
    self:KickInternal(reason)
end

-- ---------------------------------------------------------------------------
-- Draw state mirror
-- ---------------------------------------------------------------------------
-- `SetNoDraw` is inherited from the Entity meta table, so the Entity method is the one kept and called; the Player override shadows it for every `client:SetNoDraw` call, framework and third party alike.

local SetEntityNoDraw = FindMetaTable("Entity").SetNoDraw

--- Sets `EF_NODRAW` and mirrors it into `MARAUTH_PLAYER_NODRAW_SYNCVAR`, which clients use to repair a flag the entity snapshot left stale. Drop-in replacement for the engine method; the SyncVar is only sent when the value changes, so callers that reapply the flag on a timer cost nothing.
---@realm server
---@param bNoDraw boolean True to stop drawing the player.
function PLAYER:SetNoDraw(bNoDraw)
    bNoDraw = tobool(bNoDraw)

    SetEntityNoDraw(self, bNoDraw)

    if ( self:GetSyncVar(MARAUTH_PLAYER_NODRAW_SYNCVAR, false) == bNoDraw ) then return end

    self:SetSyncVar(MARAUTH_PLAYER_NODRAW_SYNCVAR, bNoDraw)
end

for _, client in player.Iterator() do
    if ( client:GetNoDraw() ) then client:SetNoDraw(true) end
end

--- The corpse this player left behind on their last death, while it is still in the world.
---@realm server
---@return Entity|nil corpse The player's ragdoll, or nil when they have none.
function PLAYER:GetCorpse()
    return marauth.ragdoll:Get(self)
end

--- Removes this player's corpse, if one is still in the world.
---@realm server
function PLAYER:RemoveCorpse()
    marauth.ragdoll:Remove(self)
end

--- Changes living ragdoll state through the framework service.
---@realm server
---@param bState boolean Whether to ragdoll or recover.
---@param options? marauth.ragdoll.Options
---@return Entity|boolean|nil
function PLAYER:SetRagdolled(bState, options)
    if ( bState ) then return marauth.ragdoll:Ragdoll(self, options) end

    return marauth.ragdoll:Restore(self)
end
