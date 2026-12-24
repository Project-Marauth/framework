--- Registers the Support section with the admin panel. Shared, not client-only: the server gates every staff-side `tickets.*` net handler on `marauth.admin:CanAccessSection`, and that resolves the section's privilege out of this registry.
---
--- The panel class named here is registered later, in `client/vgui/tickets/tickets.lua`; only its name travels through the registry, so the server never needs the vgui. The privilege is the section default, `admin.section.tickets`, which `shared/tickets.lua` names as `MARAUTH_PRIV_TICKETS_DESK`.
---@realm shared

marauth.admin:RegisterSection("tickets", {
    name        = "@admin.shared.section.tickets.name",
    description = "@admin.shared.section.tickets.description",
    panel       = "marauth.admin.section.tickets",
    icon        = MARAUTH_MATERIAL_ICON_WALKIE_TALKIE,
    order       = 5,
})
