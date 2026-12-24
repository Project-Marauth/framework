--- Fall damage effect: zones declaring `falldamage = { scale = number }` decide how much a landing inside them hurts. A scale of 0 makes the zone safe, 1 applies normal damage even where fall damage is off server-wide, and the zone's priority settles overlaps with other zones and with `marauth.falldamage` regions.
marauth.zone.effects:Register("falldamage", {})

--- Appends a `marauth.falldamage` rule for every active zone at `position` that declares the `falldamage` effect.
---@realm server
---@param position Vector Where the player landed.
---@param rules table Rule list being collected by `marauth.falldamage:GetRule`.
function marauth.zone:CollectFallDamageRules(position, rules)
    local zones = self:GetAllAtPosition(position)

    for i = 1, #zones do
        local zone = zones[i]
        local effects = zone.effects or {}

        for j = 1, #effects do
            local effect = effects[j]
            if ( effect.id != "falldamage" ) then continue end

            rules[#rules + 1] = {
                scale = math.max(0, tonumber(effect.scale) or 1),
                priority = tonumber(zone.priority) or 0,
                zone = zone,
            }
        end
    end
end

if ( SERVER ) then
    hook.Add("CollectFallDamageRules", "marauth.zone.falldamage", function(client, position, rules)
        marauth.zone:CollectFallDamageRules(position, rules)
    end)
end
