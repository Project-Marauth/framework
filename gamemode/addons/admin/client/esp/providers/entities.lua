--- Entity layer: framework NPCs, doors and vehicles.
---
--- NPCs come from the shared registry, which the client already holds. Doors and vehicles have no registry at all, so they are found by class - the only two layers here that read the raw entity list rather than a marauth service.
---@realm client

-- Door classes worth surfacing. Kept in step with the storage service's default binding classes, since a bound "locker" is very often one of these.
local DOOR_CLASSES = {
    ["prop_door_rotating"] = true,
    ["func_door"]          = true,
    ["func_door_rotating"] = true,
}

marauth.admin.esp:RegisterProvider("npcs", {
    name = "@admin.client.esp.npcs.name",
    description = "@admin.client.esp.npcs.description",
    order = 50,
    color = MARAUTH_COLOR_INFO,
    bLivePositions = true,

    Collect = function(self, out, origin)
        for _, entity in ipairs(ents.FindByClass("marauth_npc")) do
            if ( !IsValid(entity) ) then continue end

            local record = isfunction(entity.GetRecord) and entity:GetRecord() or nil
            if ( !istable(record) ) then continue end

            out[#out + 1] = {
                pos      = entity:WorldSpaceCenter(),
                label    = marauth.npc:GetDisplayName(record),
                sublabel = tostring(record.type or ""),
                color    = marauth.npc:GetDisplayColor(record),
                entity   = entity,
            }
        end
    end,
})

marauth.admin.esp:RegisterProvider("doors", {
    name = "@admin.client.esp.doors.name",
    description = "@admin.client.esp.doors.description",
    order = 60,
    color = MARAUTH_COLOR_WHITE_60,
    bDefaultOff = true,

    Collect = function(self, out, origin)
        for _, entity in ents.Iterator() do
            if ( !IsValid(entity) or !DOOR_CLASSES[entity:GetClass()] ) then continue end

            local bLocked = entity:GetInternalVariable("m_bLocked") == true

            out[#out + 1] = {
                pos      = entity:WorldSpaceCenter(),
                label    = bLocked and marauth.language:Get("admin.client.esp.door.locked") or marauth.language:Get("admin.client.esp.door"),
                sublabel = entity:GetClass(),
                color    = bLocked and MARAUTH_COLOR_DOOR_LOCKED or MARAUTH_COLOR_WHITE_60,
                entity   = entity,
            }
        end
    end,
})

marauth.admin.esp:RegisterProvider("vehicles", {
    name = "@admin.client.esp.vehicles.name",
    description = "@admin.client.esp.vehicles.description",
    order = 70,
    color = MARAUTH_COLOR_WARNING,
    bDefaultOff = true,
    bLivePositions = true,

    Collect = function(self, out, origin)
        for _, entity in ipairs(ents.FindByClass("prop_vehicle_*")) do
            if ( !IsValid(entity) ) then continue end

            local driver = isfunction(entity.GetDriver) and entity:GetDriver() or nil

            out[#out + 1] = {
                pos      = entity:WorldSpaceCenter(),
                label    = entity:GetClass(),
                sublabel = IsValid(driver) and marauth.language:Get("admin.client.esp.vehicle.driven", driver:GetName()) or marauth.language:Get("admin.client.esp.vehicle.empty"),
                entity   = entity,
            }
        end
    end,
})
