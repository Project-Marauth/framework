--- Registers the Access section with the admin panel. Shared, not client-only: the server gates every `access.*` net handler on `marauth.admin:CanAccessSection`, and that resolves the section's `privilege` out of this registry - so a client-side-only registration leaves the server with no definition to check against and silently refuses every request.
---
--- The panel class named here is registered later, in `client/vgui/access/access.lua`; only its name travels through the registry, so the server never needs the vgui.
---@realm shared

marauth.admin:RegisterSection("access", {
    name        = "@admin.shared.section.access.name",
    description = "@admin.shared.section.access.description",
    panel       = "marauth.admin.section.access",
    icon        = MARAUTH_MATERIAL_ICON_KEY,
    order       = 10,
})
