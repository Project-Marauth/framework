--- Registers the World Builder section with the admin panel. Shared, not client-only: the server gates every `builder.*` net handler on the builder privilege, and the admin registry is where that privilege's definition lives - a client-side-only registration would leave the server with nothing to check against.
---@realm shared

marauth.admin:RegisterSection("builder", {
    name        = "@builder.shared.section.name",
    description = "@builder.shared.section.description",
    panel       = "marauth.builder.section",
    icon        = MARAUTH_MATERIAL_ICON_BOX,
    order       = 40,
    privilege   = MARAUTH_PRIV_EDIT_BUILDER,
})
