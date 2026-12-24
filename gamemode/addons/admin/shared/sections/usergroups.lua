--- Registers the Usergroups section with the admin panel. Shared for the same reason as the Access section: registering only on the client leaves the server without the definition, and therefore without the `admin.section.usergroups` privilege, which would then be stripped out of any allow/deny set an admin tried to save.
---
--- The panel class named here is registered later, in `client/vgui/usergroups/usergroups.lua`.
---@realm shared

marauth.admin:RegisterSection("usergroups", {
    name        = "@admin.shared.section.usergroups.name",
    description = "@admin.shared.section.usergroups.description",
    panel       = "marauth.admin.section.usergroups",
    icon        = MARAUTH_MATERIAL_ICON_SHIELD,
    order       = 20,
})
