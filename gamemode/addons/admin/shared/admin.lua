---@class marauth.admin
--- Admin addon namespace and the section registry behind the F1 Admin tab. The tab is a host, not a screen: each subsystem under `addons/admin/` registers one section and owns the panel inside it, so the tab grows (logs, usergroup management, player activity) without any one file becoming the admin panel.
---@field sections table<string, table> Registered sections keyed by id.
marauth.admin = marauth.admin or {}
marauth.admin.sections = marauth.admin.sections or {}

--- Registers a section in the admin panel. Registering the same id twice replaces the previous definition, so a hot reload re-registers cleanly rather than stacking duplicates.
---@realm shared
---@param id string Unique section id, e.g. `"access"`.
---@param def table Definition. Fields: `name` (header text), `description`, `panel` (vgui class hosted in the content area), `icon` (material path or IMaterial), `order` (sort weight, default 100), `privilege` (defaults to `admin.section.<id>`), `bSuperAdminOnly` (sets that privilege's default tier).
---@return boolean bSuccess
function marauth.admin:RegisterSection(id, def)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("marauth.admin:RegisterSection - section id must be a non-empty string")
        return false
    end

    if ( !istable(def) ) then
        marauth.util:PrintError("marauth.admin:RegisterSection - definition for \"" .. id .. "\" must be a table")
        return false
    end

    if ( !isstring(def.panel) or def.panel == "" ) then
        marauth.util:PrintError("marauth.admin:RegisterSection - section \"" .. id .. "\" declares no panel class")
        return false
    end

    def.id = id
    def.name = isstring(def.name) and def.name or id
    def.description = isstring(def.description) and def.description or ""
    def.order = tonumber(def.order) or 100
    def.bSuperAdminOnly = def.bSuperAdminOnly == true

    def.privilege = isstring(def.privilege) and def.privilege or ( MARAUTH_PRIV_PREFIX_SECTION .. id )

    if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
        marauth.usergroup:RegisterPrivilege(def.privilege, {
            name        = marauth.language:Pack("admin.shared.section.privilege.name", def.name),
            description = def.description != "" and def.description or marauth.language:Pack("admin.shared.section.privilege.description", def.name),
            category    = MARAUTH_PRIV_CATEGORY_PANEL,
            minAccess   = def.bSuperAdminOnly and MARAUTH_USERGROUP_ID_SUPERADMIN or MARAUTH_USERGROUP_ID_ADMIN,
        })
    end

    self.sections[id] = def

    return true
end

--- Looks up a registered section.
---@realm shared
---@param id string
---@return table|nil section
function marauth.admin:GetSection(id)
    if ( !isstring(id) ) then return nil end

    return self.sections[id]
end

--- Returns every registered section as an array sorted by `order`, then name. Ties break on name so the rail order stays stable between sessions regardless of addon load order.
---@realm shared
---@return table sections
function marauth.admin:GetSections()
    local sections = {}

    for _, def in pairs(self.sections) do
        sections[#sections + 1] = def
    end

    table.sort(sections, function(a, b)
        if ( a.order != b.order ) then return a.order < b.order end

        return marauth.language:Translate(a.name) < marauth.language:Translate(b.name)
    end)

    return sections
end

--- Whether a player may open a section. Shared and deliberately the single authority: the client tab uses it to decide what to draw, and every server-side handler behind a section re-runs it before acting, so a modified client cannot reach a section it was never shown.
---@realm shared
---@param client Player
---@param id string Section id, or a section definition table.
---@return boolean bAllowed
function marauth.admin:CanAccessSection(client, id)
    if ( !IsValid(client) or !client:IsPlayer() ) then return false end

    local def = istable(id) and id or self:GetSection(id)
    if ( !istable(def) ) then return false end

    if ( isstring(def.privilege) and isfunction(client.HasPrivilege) ) then
        return client:HasPrivilege(def.privilege)
    end

    if ( def.bSuperAdminOnly ) then
        return client:IsSuperAdmin()
    end

    return client:IsAdmin()
end
