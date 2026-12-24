--- Admin-only net handlers exposed to the spawnmenu items tab. Both routes gate on `IsAdmin` and re-validate the requested item registry id against `marauth.item.stored` before mutating the world.
---@realm server

--- Resolves a registered, non-base item by id. Returns nil and logs when the lookup fails so server consoles see attempted abuse.
---@realm server
---@param client Player The requesting admin.
---@param itemClass string Registry id of the item to resolve.
---@return table|nil definition The matched item definition, or nil when invalid/base.
local function resolveSpawnable(client, itemClass)
    if ( !isstring(itemClass) or itemClass == "" ) then return nil end

    local definition = marauth.item.stored[itemClass]
    if ( !istable(definition) ) then
        marauth.util:PrintWarning(string.format(
            "[admin] %s requested unknown item class \"%s\"",
            tostring(client), tostring(itemClass)))
        return nil
    end

    if ( rawget(definition, "isBase") == true ) then
        client:Notify("@spawnmenu.items.base")
        return nil
    end

    return definition
end

--- Admin handler that spawns a world item drop at the requester's crosshair, then fires `OnStaffItemSpawned(client, definition, entity)`.
---@realm server
---@param client Player The requesting admin.
---@param itemClass string Registry id of the item to spawn.
net.Receive("marauth.spawnmenu.spawn.item", function(len, client)
    local itemClass = net.ReadString()
    if ( !marauth.util:IsValidPlayer(client) or !client:HasPrivilege(MARAUTH_PRIV_SPAWN_ITEM) ) then
        marauth.util:PrintWarning(string.format(
            "[admin] %s tried to spawn item without permission",
            tostring(client)))
        return
    end

    local definition = resolveSpawnable(client, itemClass)
    if ( !definition ) then return end

    local trace = client:GetEyeTrace()
    local position = trace.HitPos + trace.HitNormal * 16

    local rowID = marauth.item.row:Insert(definition.id, {}, 0)
    if ( !rowID ) then
        client:Notify("@spawnmenu.items.row_failed")
        return
    end

    local entity = marauth.item.world:Spawn(definition.id, rowID, {}, position, client)
    if ( !IsValid(entity) ) then
        marauth.item.row:Delete(rowID)
        client:Notify("@spawnmenu.items.spawn_failed")
        return
    end

    marauth.util:PrintDebug(string.format(
        "[admin] %s spawned item %s (rowID %d) at %s",
        tostring(client), definition.id, rowID, tostring(position)))

    hook.Run("OnStaffItemSpawned", client, definition, entity)
end)

--- Admin handler that gives one copy of the item to the requester's own inventory, then fires `OnStaffItemGiven(client, client, definition, 1)`.
---@realm server
---@param client Player The requesting admin.
---@param itemClass string Registry id of the item to give.
net.Receive("marauth.spawnmenu.give.item", function(len, client)
    local itemClass = net.ReadString()
    if ( !marauth.util:IsValidPlayer(client) or !client:HasPrivilege(MARAUTH_PRIV_SPAWN_ITEM) ) then
        marauth.util:PrintWarning(string.format(
            "[admin] %s tried to give item without permission",
            tostring(client)))
        return
    end

    local definition = resolveSpawnable(client, itemClass)
    if ( !definition ) then return end

    local ok, rowIDs, code = client:GiveItem(definition.id, 1)
    if ( !ok ) then
        client:Notify(code == "NO_INVENTORY" and "@spawnmenu.items.no_inventory" or "@spawnmenu.items.no_room")
        return
    end

    marauth.util:PrintDebug(string.format(
        "[admin] %s gave themselves %s (rowID %d)",
        tostring(client), definition.id, rowIDs[1]))

    hook.Run("OnStaffItemGiven", client, client, definition, 1)
end)
