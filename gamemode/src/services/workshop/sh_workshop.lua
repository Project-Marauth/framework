---@class marauth.workshop
--- Shared workshop-collection gate. A schema may require players to have its Steam Workshop content installed; players who do not are kicked and redirected to the collection page. This file resolves the effective settings from the active `SCHEMA`, falling back to the framework config defaults.
marauth.workshop = marauth.workshop or {}

--- Steam community URL template for a published file (workshop item or collection). `%s` is the published file id.
MARAUTH_WORKSHOP_URL = "https://steamcommunity.com/sharedfiles/filedetails/?id=%s"

--- Normalizes a workshop id (number or string) to a trimmed numeric string, or nil when it is not a usable id.
---@realm shared
---@param id any Raw id from schema config.
---@return string? id Normalized id, or nil when invalid.
function marauth.workshop:NormalizeID(id)
    if ( isnumber(id) ) then
        id = string.format("%.0f", id)
    end

    if ( !isstring(id) ) then return nil end

    id = string.Trim(id)
    if ( id == "" or !tonumber(id) ) then return nil end

    return id
end

--- Resolves the effective gate settings, layering the active schema's fields over the framework config defaults.
---@realm shared
---@return table settings Fields: bEnforce, bRequireAll, collection, addons, message, timeout, delay.
function marauth.workshop:GetSettings()
    local schema = SCHEMA or {}

    local collection = self:NormalizeID(schema.workshopCollection)

    local addons = {}
    if ( istable(schema.workshopAddons) ) then
        for _, id in ipairs(schema.workshopAddons) do
            local normalized = self:NormalizeID(id)
            if ( normalized ) then
                addons[#addons + 1] = normalized
            end
        end
    end

    local bEnforce = MARAUTH_CONFIG_WORKSHOP_ENFORCE
    if ( schema.workshopEnforce != nil ) then
        bEnforce = schema.workshopEnforce == true
    end

    local bRequireAll = MARAUTH_CONFIG_WORKSHOP_REQUIRE_ALL
    if ( schema.workshopRequireAll != nil ) then
        bRequireAll = schema.workshopRequireAll == true
    end

    local kickMessage = marauth.language:Translate(schema.workshopKickMessage or MARAUTH_CONFIG_WORKSHOP_KICK_MESSAGE)
    if ( collection ) then
        kickMessage = string.format(kickMessage, "https://steamcommunity.com/sharedfiles/filedetails/?id=" .. collection)
    end

    return {
        bEnforce    = bEnforce,
        bRequireAll = bRequireAll,
        collection  = collection,
        addons      = addons,
        message     = kickMessage,
        timeout     = MARAUTH_CONFIG_WORKSHOP_TIMEOUT,
        delay       = MARAUTH_CONFIG_WORKSHOP_CHECK_DELAY,
    }
end

--- Whether the gate is active: enforcement is enabled and at least a collection or a manual addon list is configured.
---@realm shared
---@return boolean bConfigured
function marauth.workshop:IsConfigured()
    local settings = self:GetSettings()
    if ( !settings.bEnforce ) then return false end
    if ( settings.collection ) then return true end

    return #settings.addons > 0
end
