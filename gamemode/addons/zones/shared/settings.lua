marauth.addon:Require("zone")

marauth.zone.settings = marauth.zone.settings or {
    server_interval = 0.05,
    client_interval = 0.10,
    hysteresis_time = 0.50,
    hysteresis_margin = 5,
    use_last_dominant = true,
    default_priority = 0,
    default_box_extent = 64,
    default_radius = 128,
    max_radius = 32768,
}

--- Returns a server-authored tracking default, optionally overridden by the live layout.
---@param key string
---@return any
function marauth.zone:GetTrackingSetting(key)
    local settings = marauth.builder and marauth.builder.layout and marauth.builder.layout.zoneSettings or self.layoutSettings or {}
    settings = settings.tracking or settings
    local value = settings[key]
    if ( value == nil ) then
        value = self.settings[key]
    end

    if ( key == "use_last_dominant" ) then
        return value == true
    end

    if ( !isnumber(value) or value != value or math.abs(value) == math.huge ) then
        value = self.settings[key]
    end

    return key == "default_priority" and tonumber(value) or math.max(tonumber(value) or 0, 0)
end

--- Validates a live setting using the original Parallax editor and tracking bounds.
---@param key string
---@param value any
---@return boolean
---@return string|nil
function marauth.zone:ValidateSetting(key, value)
    if ( !isstring(key) or self.settings[key] == nil ) then
        return false, "@zones.error.setting.unknown"
    end

    if ( key == "use_last_dominant" ) then
        return isbool(value), "@zones.error.setting.bool"
    end

    if ( !isnumber(value) or value != value or math.abs(value) == math.huge ) then
        return false, "@zones.error.setting.number"
    end

    local bounds = {
        server_interval = { 0, 1 },
        client_interval = { 0, 1 },
        hysteresis_time = { 0, 5 },
        hysteresis_margin = { 0, 100 },
        default_priority = { -999999, 999999 },
        default_box_extent = { 1, 4096 },
        default_radius = { 1, 32768 },
        max_radius = { 1, 131072 },
    }

    local bound = bounds[key]
    if ( value < bound[1] or value > bound[2] ) then
        return false, marauth.language:Pack("zones.error.setting.range", bound[1], bound[2])
    end

    return true
end
