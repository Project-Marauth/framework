local ADDON = ADDON
local SOURCES = marauth.waterSources

--- Drinks on Use and fills on Reload while aiming at a source.
---@realm server
---@param client Player
---@param key number
function ADDON:KeyPress(client, key)
    if ( key != IN_USE and key != IN_RELOAD ) then return end

    local source = SOURCES:GetAimedSource(client)
    if ( !source ) then return end

    if ( key == IN_USE ) then
        SOURCES:Drink(client, source)
    elseif ( SOURCES:GetFillTarget(client, source) ) then
        SOURCES:Fill(client, source)
    end
end

--- Gives the editor the authored values its hitbox is drawn from.
---@realm server
---@param record table
---@param projection table
function ADDON:MarauthBuilderProjectRecord(record, projection)
    if ( record.class != "marauth_water_source" ) then return end

    local values = record.dupe and record.dupe.DT or {}
    projection.dupe = {
        DT = {
            HitboxMins = values.HitboxMins,
            HitboxMaxs = values.HitboxMaxs,
            Clean = values.Clean,
        },
    }
end
