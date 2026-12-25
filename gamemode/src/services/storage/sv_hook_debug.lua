--- Server-side diagnostic concommands for the storage subsystem. Run on the server console (or RCON) to inspect what the binding sweep actually saw.
---@realm server

--- Whether a caller may run the storage diagnostics: the server console always, a player only with the storage admin privilege.
---@realm server
---@param client Player|nil The caller, or an invalid player for the server console.
---@return boolean bAllowed
local function canDebug(client)
    return !IsValid(client) or client:HasPrivilege(MARAUTH_PRIV_STORAGE_ADMIN)
end

-- Reports the entity the calling admin is looking at (or the first player if run from console), plus the nearest registered binding entry within a generous tolerance. Useful when a configured Vec3 isn't producing a stamped entity.
concommand.Add("marauth_storage_debug", function(client)
    if ( !canDebug(client) ) then return end

    local mapName = game.GetMap()
    local bindings = marauth.storage.entityBindings[mapName] or {}

    marauth.util:Print(string.format("[Storage Debug] map=%s entries=%d (binding tolerance=%d)",
        mapName, #bindings, MARAUTH_STORAGE_BINDING_TOLERANCE))

    local stampedCount = 0
    for _ in pairs(marauth.storage.bindings) do stampedCount = stampedCount + 1 end
    marauth.util:Print(string.format("[Storage Debug] stamped bindings=%d", stampedCount))

    for i = 1, #bindings do
        local entry = bindings[i]
        local nearest, dist = marauth.storage:FindNearestEntity(entry.pos, entry.class)
        local entityDesc = "<none>"
        if ( IsValid(nearest) ) then
            entityDesc = string.format("%s @ %s", nearest:GetClass(), tostring(nearest:GetPos()))
        end

        marauth.util:Print(string.format("  [%d] pos=%s nearest=%s dist=%.1f within=%s",
            i, tostring(entry.pos), entityDesc, dist, dist <= MARAUTH_STORAGE_BINDING_TOLERANCE and "YES" or "NO"))
    end

    if ( !IsValid(client) ) then return end

    local trace = util.TraceLine({
        start  = client:EyePos(),
        endpos = client:EyePos() + client:GetAimVector() * 256,
        filter = client,
    })
    local entity = trace.Entity
    if ( !IsValid(entity) ) then
        marauth.util:Print("[Storage Debug] looking at: <nothing>")
        return
    end

    marauth.util:Print(string.format("[Storage Debug] looking at: %s @ %s (entIndex=%d)",
        entity:GetClass(), tostring(entity:GetPos()), entity:EntIndex()))
    local bindingKey = marauth.storage:GetEntityBindingKey(entity)
    marauth.util:Print(string.format("  binding key: %s", bindingKey or "<unbound>"))
    marauth.util:Print(string.format("  storage.type NW2: %s", entity:GetNW2String("marauth.storage.type", "<none>")))
    marauth.util:Print(string.format("  ownership NW2: charID=%d charName='%s'",
        entity:GetNW2Int("marauth.storage.charID", 0),
        entity:GetNW2String("marauth.storage.charName", "")))

    if ( bindingKey ) then
        local attachedID = marauth.storage.bindingRecord[bindingKey]
        local record = attachedID and marauth.storage:GetRecord(attachedID) or nil
        if ( istable(record) ) then
            marauth.util:Print(string.format("  in-memory record: id=%d type=%s charID=%d",
                record:GetID(), record:GetType(), record:GetCharID()))
        else
            marauth.util:Print("  in-memory record: <none attached>")
        end
    end

    for i = 1, #bindings do
        local entry = bindings[i]
        local dist = entity:GetPos():Distance(entry.pos)
        marauth.util:Print(string.format("  → entry %d (%s): %.1f units away",
            i, tostring(entry.pos), dist))
    end
end, nil, "Print storage binding diagnostics for the current map.")

-- Re-runs the per-map binding sweep. Useful after a Lua hot reload (which doesn't re-fire InitPostEntity) or after a console-side schema change.
concommand.Add("marauth_storage_rebind", function(client)
    if ( !canDebug(client) ) then return end

    marauth.storage:BindEntitiesForMap(game.GetMap())
    marauth.util:Print("[Storage Debug] re-ran BindEntitiesForMap")

    if ( IsValid(client) ) then
        client:ChatAddText("@storage.debug.rebound")
    end
end, nil, "Re-run the storage binding sweep for the current map.")

-- Lists every door-class entity in the map plus its position. Handy when you want to copy a Vec3 into the binding list and the door class isn't the one you expected.
concommand.Add("marauth_storage_list_doors", function(client)
    if ( !canDebug(client) ) then return end

    local count = 0
    for i = 1, #MARAUTH_STORAGE_DEFAULT_CLASSES do
        local class = MARAUTH_STORAGE_DEFAULT_CLASSES[i]
        for _, entity in ipairs(ents.FindByClass(class)) do
            if ( !IsValid(entity) ) then continue end

            count = count + 1
            marauth.util:Print(string.format("  %s @ Vector(%.1f, %.1f, %.1f)",
                entity:GetClass(), entity:GetPos().x, entity:GetPos().y, entity:GetPos().z))
        end
    end

    marauth.util:Print(string.format("[Storage Debug] %d door-class entities total", count))
end, nil, "List every prop_door_rotating / func_door / func_door_rotating with its position.")
