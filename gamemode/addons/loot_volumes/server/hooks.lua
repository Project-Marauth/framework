local ADDON = ADDON
local VOLUMES = marauth.lootVolumes

--- Searches the volume under the crosshair on Use. The loot service owns everything from here: gating, the dial, rolling and the storage session.
---@realm server
---@param client Player
---@param key number
function ADDON:KeyPress(client, key)
    if ( key != IN_USE ) then return end

    local volume = VOLUMES:GetAimedVolume(client)
    if ( !volume ) then return end

    volume:ApplyLootType()
    marauth.lootable:BeginUse(client, volume)
end

--- Gives the editor the authored values its hitbox and profile are drawn from.
---@realm server
---@param record table
---@param projection table
function ADDON:MarauthBuilderProjectRecord(record, projection)
    if ( record.class != "marauth_loot_volume" ) then return end

    local values = record.dupe and record.dupe.DT or {}
    projection.dupe = {
        DT = {
            HitboxMins = values.HitboxMins,
            HitboxMaxs = values.HitboxMaxs,
            LootType = values.LootType,
        },
    }
end
