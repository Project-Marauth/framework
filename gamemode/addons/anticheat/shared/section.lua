--- Registers the Anti-Cheat section with the admin panel, when there is one to register with.
---
--- Shared, not client-only: the server gates every `anticheat.*` net handler on `marauth.admin:CanAccessSection`, and that resolves the section's `privilege` out of this registry - so a client-side-only registration leaves the server with no definition to check against and silently refuses every request.
---
--- Guarded rather than assumed, because this addon does not belong to `admin` and should not stop working without it. Addons load alphabetically so `admin` is in fact loaded first whenever it is installed at all, but on a server that does not run it, detection and enforcement carry on exactly as before and only the panel goes missing. The server-side handlers fall back to the privilege directly in that case.
---@realm shared

if ( !istable(marauth.admin) or !isfunction(marauth.admin.RegisterSection) ) then return end

marauth.admin:RegisterSection("anticheat", {
    name        = "@anticheat.section.name",
    description = "@anticheat.section.description",
    panel       = "marauth.admin.section.anticheat",
    icon        = MARAUTH_MATERIAL_ICON_MICROSCOPE,
    order       = 30,
    privilege   = MARAUTH_PRIV_ANTICHEAT_VIEW,
})
