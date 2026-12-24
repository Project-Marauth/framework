--- Registers the Records section with the admin panel. Shared, not client-only: the server gates every `records.*` and `moderation.*` net handler on `marauth.admin:CanAccessSection`, and that resolves the section's privilege out of this registry.
---
--- The panel class named here is registered later, in `client/vgui/moderation/records.lua`; only its name travels through the registry, so the server never needs the vgui.
---@realm shared

marauth.admin:RegisterSection("records", {
    name        = "@admin.shared.section.records.name",
    description = "@admin.shared.section.records.description",
    panel       = "marauth.admin.section.records",
    icon        = MARAUTH_MATERIAL_ICON_BRIEFCASE,
    order       = 12,
    privilege   = MARAUTH_PRIV_RECORDS_VIEW,
})
