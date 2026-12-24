--- Server-side networking for the NPC addon. Generic dispatch only: actual per-type behavior lives in each type plugin's `onAction`.

--- Handles a client `RequestAction` call: validates entity + record, then delegates to the type plugin's `onAction(client, entity, record, actionId, ...)`. Fires `CanPlayerInteractNPC(client, entity, record, actionId)` first; return false (and a reason string) to refuse.
---@realm server
---@param client Player The requesting player.
---@param entity Entity The `marauth_npc` entity being acted on.
---@param actionId string The action identifier the type plugin handles.
---@param ... any Extra per-action arguments forwarded to the type plugin.
local function handleAction(client, entity, actionId, ...)
    if ( !IsValid(client) ) then return end

    if ( !IsValid(entity) or entity:GetClass() != "marauth_npc" ) then
        marauth.npc:SendResult(client, false, "@npcs.result.invalid")
        return
    end

    if ( client:GetPos():DistToSqr(entity:GetPos()) > marauth.npc.USE_RANGE_SQR ) then
        marauth.npc:SendResult(client, false, "@npcs.result.far")
        return
    end

    if ( !isstring(actionId) or actionId == "" ) then
        marauth.npc:SendResult(client, false, "@npcs.result.unknown")
        return
    end

    local record = entity:GetRecord()
    if ( !istable(record) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.unregistered")
        return
    end

    if ( marauth.npc:IsLocked(record) ) then
        marauth.npc:SendResult(client, false, marauth.npc:GetLockedReason(record))
        return
    end

    local typeDef = marauth.npc:GetType(record.type)
    if ( !typeDef or !isfunction(typeDef.onAction) ) then
        marauth.npc:SendResult(client, false, "@npcs.result.unhandled")
        return
    end

    local bAllowed, reason = hook.Run("CanPlayerInteractNPC", client, entity, record, actionId)
    if ( bAllowed == false ) then
        marauth.npc:SendResult(client, false, isstring(reason) and reason or "@npcs.result.refused")
        return
    end

    typeDef.onAction(client, entity, record, actionId, ...)
end

net.Receive("marauth.npc.action", function(len, client)
    local entity = net.ReadEntity()
    local actionId = net.ReadString()
    local extra = net.ReadType()

    handleAction(client, entity, actionId, extra)
end)

--- Restores NPC placements only when the builder may modify every affected record.
---@param client Player
local function HandleEditorReload(client)
    if ( !IsValid(client) or !client:HasPrivilege(MARAUTH_PRIV_EDIT_NPCS) ) then return end
    if ( !marauth.builder or !marauth.builder:IsBuilding(client) ) then return end

    for _, collection in ipairs({ "placements", "zones" }) do
        for _, record in pairs(marauth.builder.layout and marauth.builder.layout[collection] or {}) do
            local bAllowed, reason = marauth.builder:CanEditRecord(client, record)

            if ( !bAllowed ) then
                marauth.npc:SendResult(client, false, reason)
                return
            end
        end
    end

    marauth.npc:RespawnAll()
end

net.Receive("marauth.npc.editor.reload", function(len, client)
    HandleEditorReload(client)
end)
