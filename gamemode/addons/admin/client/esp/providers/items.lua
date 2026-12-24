--- Item layer: dropped items, storage containers and lootables. The three things a theft or duping report is usually about.
---
--- All of it reads state the client already has, so nothing here needs new networking: world items carry their class in a syncvar, storage exposes its binding through an NW2 string, and lootables publish their name and lock state the same way.
---@realm client

marauth.admin.esp:RegisterProvider("items", {
    name = "@admin.client.esp.items.name",
    description = "@admin.client.esp.items.description",
    order = 20,
    color = MARAUTH_COLOR_WARNING,
    bLivePositions = true,

    Collect = function(self, out, origin)
        for _, entity in ipairs(ents.FindByClass("marauth_base_item")) do
            if ( !IsValid(entity) ) then continue end

            out[#out + 1] = {
                pos      = entity:WorldSpaceCenter(),
                label    = entity:GetDisplayName(),
                sublabel = entity:GetClass2(),
                entity   = entity,
            }
        end
    end,
})

marauth.admin.esp:RegisterProvider("storage", {
    name = "@admin.client.esp.storage.name",
    description = "@admin.client.esp.storage.description",
    order = 30,
    color = MARAUTH_COLOR_INFO,

    Collect = function(self, out, origin)
        for _, entity in ents.Iterator() do
            if ( !IsValid(entity) ) then continue end

            local key = marauth.storage:GetEntityBindingKey(entity)
            if ( !isstring(key) or key == "" ) then continue end

            local binding = marauth.storage:GetBinding(key)
            local typeDef = istable(binding) and marauth.storage:GetType(binding.type) or nil

            out[#out + 1] = {
                pos      = entity:WorldSpaceCenter(),
                label    = istable(typeDef) and marauth.language:Translate(typeDef.name or binding.type) or marauth.language:Get("admin.client.esp.container"),
                sublabel = entity:GetClass(),
                entity   = entity,
            }
        end
    end,
})

marauth.admin.esp:RegisterProvider("lootables", {
    name = "@admin.client.esp.lootables.name",
    description = "@admin.client.esp.lootables.description",
    order = 40,
    color = MARAUTH_COLOR_SUCCESS,

    Collect = function(self, out, origin)
        for _, entity in ipairs(ents.FindByClass("marauth_base_lootable")) do
            if ( !IsValid(entity) ) then continue end

            local bLocked = entity:GetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false)

            out[#out + 1] = {
                pos      = entity:WorldSpaceCenter(),
                label    = entity:GetNW2String(MARAUTH_LOOTABLE_NW_NAME, marauth.language:Get("admin.client.esp.lootable")),
                sublabel = bLocked and marauth.language:Get("admin.client.esp.lootable.locked") or "",
                color    = bLocked and MARAUTH_COLOR_DOOR_LOCKED or nil,
                entity   = entity,
            }
        end
    end,
})
