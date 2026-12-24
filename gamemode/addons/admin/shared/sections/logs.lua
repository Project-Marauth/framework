--- Registers the Logs section with the admin panel. Shared, not client-only: the server gates every `logs.*` net handler on `marauth.admin:CanAccessSection`, and that resolves the section's privilege out of this registry.
---
--- The panel class named here is registered later, in `client/vgui/logs/logs.lua`; only its name travels through the registry, so the server never needs the vgui. The privilege is the section default, `admin.section.logs`, which `shared/logs/logs.lua` names as `MARAUTH_PRIV_LOGS_VIEW`.
---@realm shared

marauth.admin:RegisterSection("logs", {
    name        = "@admin.shared.section.logs.name",
    description = "@admin.shared.section.logs.description",
    panel       = "marauth.admin.section.logs",
    icon        = MARAUTH_MATERIAL_ICON_BAR_CHART,
    order       = 8,
})
