--- Player layer: who is where, who they are, and how they are doing.
---
--- Faction is resolved directly rather than through `GetEntityNameplate`, because that hook deliberately suppresses the local player, the dead, and anything with `SetNoDraw` - which is to say, exactly the players staff most need to see, including other observers.
---@realm client

marauth.admin.esp:RegisterProvider("players", {
    name = "@admin.client.esp.players.name",
    description = "@admin.client.esp.players.description",
    order = 10,
    color = MARAUTH_COLOR_WHITE,
    bLivePositions = true,

    GetPosition = function(self, entry, entity)
        local position = entity:EyePos()
        position.z = position.z + 8

        return position
    end,

    Collect = function(self, out, origin)
        for _, target in player.Iterator() do
            if ( target == marauth.client ) then continue end

            if ( target:HasPrivilege(MARAUTH_PRIV_ESP_INCOGNITO) and target:GetSyncVar("esp.incognito", nil) == true ) then
                continue
            end

            local character = target:GetCharacter()

            local name = target:GetName()
            local steamName = target:SteamName()
            local color = MARAUTH_COLOR_WHITE

            if ( name != steamName ) then
                name = name .. " (" .. steamName .. ")"
            end

            if ( istable(character) ) then
                local faction = marauth.faction:GetByIndex(character:GetFaction())
                if ( istable(faction) ) then
                    color = faction.color or color
                end
            end

            local parts = {}
            parts[#parts + 1] = target:Alive() and marauth.language:Get("admin.client.esp.player.health", math.floor(target:Health())) or marauth.language:Get("admin.client.esp.player.dead")

            if ( target:Armor() > 0 ) then
                parts[#parts + 1] = marauth.language:Get("admin.client.esp.player.armor", math.floor(target:Armor()))
            end

            local group = target:GetUsergroupData()
            if ( istable(group) and group.uniqueID != MARAUTH_USERGROUP_ID_USER ) then
                parts[#parts + 1] = marauth.language:Translate(group.name)
            end

            local weapon = target:GetActiveWeapon()
            if ( IsValid(weapon) ) then
                parts[#parts + 1] = weapon:GetClass()
            end

            if ( marauth.admin.observer:IsObserving(target) ) then
                parts[#parts + 1] = marauth.language:Get("admin.client.esp.player.observing")
            end

            out[#out + 1] = {
                label    = name,
                sublabel = table.concat(parts, "  ·  "),
                color    = color,
                entity   = target,
            }
        end
    end,
})
