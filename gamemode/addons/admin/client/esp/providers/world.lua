--- World layer: zone bounds and faction spawn points.
---
--- Both are authored data rather than entities, so neither can be found by looking at the world - which is exactly why they are worth drawing. Spawn points in particular have no visualisation anywhere in the framework today, so this is the only way to see where a faction actually comes in.
---@realm client

marauth.admin.esp:RegisterProvider("zones", {
    name = "@admin.client.esp.zones.name",
    description = "@admin.client.esp.zones.description",
    order = 80,
    color = MARAUTH_COLOR_INFO,
    bDefaultOff = true,

    Collect = function(self, out, origin)
        local zones = marauth.zone:GetAll()
        if ( !istable(zones) ) then return end

        for i = 1, #zones do
            local zone = zones[i]
            if ( !istable(zone) or !istable(zone.volumes) ) then continue end

            for j = 1, #zone.volumes do
                local volume = zone.volumes[j]
                if ( !isvector(volume.mins) or !isvector(volume.maxs) ) then continue end

                out[#out + 1] = {
                    pos      = ( volume.mins + volume.maxs ) / 2,
                    label    = marauth.language:Translate(zone.name or zone.id),
                    sublabel = isstring(zone.altName) and marauth.language:Translate(zone.altName) or zone.id,
                    color    = IsColor(zone.color) and zone.color or nil,
                }
            end
        end
    end,
})

marauth.admin.esp:RegisterProvider("spawns", {
    name = "@admin.client.esp.spawns.name",
    description = "@admin.client.esp.spawns.description",
    order = 90,
    color = MARAUTH_COLOR_SUCCESS,
    bDefaultOff = true,

    Collect = function(self, out, origin)
        local map = game.GetMap()

        local registries = { marauth.faction, marauth.class }

        for i = 1, #registries do
            local registry = registries[i]
            if ( !istable(registry) or !isfunction(registry.GetAll) ) then continue end

            for _, definition in ipairs(registry:GetAll()) do
                local zones = marauth.spawn:GetDefinitionZones(definition, map)
                if ( !istable(zones) ) then continue end

                for label, points in pairs(zones) do
                    if ( !istable(points) ) then continue end

                    for k = 1, #points do
                        out[#out + 1] = {
                            pos      = points[k],
                            label    = marauth.language:Translate(definition.name or definition.id),
                            sublabel = tostring(label),
                            color    = IsColor(definition.color) and definition.color or nil,
                        }
                    end
                end
            end
        end
    end,
})
