--- Registers the Bans section with the admin panel. Shared, not client-only: the server gates every `ban.*` net handler on `marauth.admin:CanAccessSection`, and that resolves the section's `privilege` out of this registry - so a client-side-only registration leaves the server with no definition to check against and silently refuses every request.
---
--- The panel class named here is registered later, in `client/vgui/bans/bans.lua`; only its name travels through the registry, so the server never needs the vgui.
---
--- The section lives under `admin/` rather than with the anti-cheat that writes most of its rows, because staff-issued bans are core moderation tooling and should keep working if the anti-cheat is ever removed.
---@realm shared

marauth.admin:RegisterSection("bans", {
    name        = "@admin.shared.section.bans.name",
    description = "@admin.shared.section.bans.description",
    panel       = "marauth.admin.section.bans",
    icon        = MARAUTH_MATERIAL_ICON_BOOT,
    order       = 15,
    privilege   = MARAUTH_PRIV_BAN_VIEW,
})
