local ADDON = ADDON

--- Applies the schema's choice: registers the framework's funnels and the admin section when funnels are on, and takes the section away when they are off. Runs once the schema has loaded, since that is when its configuration is in, and again on a refresh of this addon. On the server it also opens the tables.
---@realm shared
function marauth.funnels:Setup()
    local bEnabled = self:IsEnabled()

    self:RegisterDefaults()

    if ( istable(marauth.admin) and isfunction(marauth.admin.RegisterSection) ) then
        if ( bEnabled ) then
            marauth.admin:RegisterSection("funnels", {
                name        = "@funnels.section.name",
                description = "@funnels.section.description",
                panel       = "marauth.funnels.section",
                icon        = MARAUTH_MATERIAL_ICON_COMPASS,
                order       = 9,
            })
        elseif ( istable(marauth.admin.sections) ) then
            marauth.admin.sections.funnels = nil
        end
    end

    if ( SERVER and bEnabled ) then
        self:OpenStorage()
    end
end

--- Sets funnels up once the schema, and with it the schema's configuration, has loaded.
---@realm shared
function ADDON:OnSchemaLoaded()
    marauth.funnels:Setup()
end

--- Sets funnels up again when this addon is refreshed on a running server, where the schema has long since loaded.
---@realm shared
function ADDON:OnLoaded()
    if ( istable(SCHEMA) and SCHEMA.name ) then
        marauth.funnels:Setup()
    end
end
