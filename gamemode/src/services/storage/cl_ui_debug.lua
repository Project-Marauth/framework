--- Debug overlay sections for the storage subsystem. Reuses `marauth.debug:RegisterSection` so the per-section ConVar toggle (`marauth_option_debug_storage_*`) and developer-mode gate behave identically to the built-in player/character panels.
---@realm client

if ( !marauth.debug or !isfunction(marauth.debug.RegisterSection) ) then return end

marauth.debug:RegisterSection("storage.looked_at", {
    title  = "Storage (look)",
    order  = 30,
    anchor = "top",
    rows   = function()
        local client = marauth.client or marauth.client
        if ( !IsValid(client) ) then return {} end

        local trace = util.TraceLine({
            start  = client:EyePos(),
            endpos = client:EyePos() + client:GetAimVector() * MARAUTH_STORAGE_TRACE_DISTANCE,
            filter = client,
        })

        local entity = trace.Entity
        if ( !IsValid(entity) ) then return { { "looking at", "<none>" } } end

        local bindingKey = marauth.storage:GetEntityBindingKey(entity)
        if ( !bindingKey ) then
            return {
                { "looking at", tostring(entity) },
                { "binding",    "<not a storage>" },
            }
        end

        local typeID = entity:GetNW2String("marauth.storage.type", "")
        local typeDef = marauth.storage:GetType(typeID)

        return {
            { "looking at",  tostring(entity) },
            { "binding key", bindingKey },
            { "type",        typeID },
            { "title",       typeDef and typeDef.title or "<unknown>" },
            { "grid",        typeDef and (typeDef.width .. "x" .. typeDef.height) or "?" },
            { "access",      typeDef and tostring(typeDef.access) or "?" },
            { "distance",    string.format("%.0f units", client:EyePos():Distance(entity:GetPos())) },
        }
    end,
})

marauth.debug:RegisterSection("storage.open", {
    title  = "Storage (open)",
    order  = 32,
    anchor = "top",
    rows   = function()
        local session = marauth.storage:GetActiveSession()
        if ( !istable(session) ) then return { { "open", "<none>" } } end

        local inventory = session.inventory
        local itemCount = 0
        if ( istable(inventory) and istable(inventory.items) ) then
            for _ in pairs(inventory.items) do itemCount = itemCount + 1 end
        end

        return {
            { "record id", tostring(session.id) },
            { "type",      session.type },
            { "title",     session.title },
            { "owner cid", tostring(session.charID) },
            { "inv id",    tostring(session.invID) },
            { "items",     tostring(itemCount) },
            { "admin",     session.admin and "true" or "false" },
        }
    end,
})

marauth.debug:RegisterSection("storage.bindings", {
    title  = "Storage (bindings)",
    order  = 100,
    anchor = "bottom",
    rows   = function()
        local count = 0
        for _ in pairs(marauth.storage.bindings or {}) do count = count + 1 end

        local typeCount = 0
        for _ in pairs(marauth.storage.types or {}) do typeCount = typeCount + 1 end

        return {
            { "bindings", tostring(count) .. " (client-side)" },
            { "types",    tostring(typeCount) },
            { "session",  marauth.storage.activeRecordID and ("record " .. marauth.storage.activeRecordID) or "none" },
        }
    end,
})
