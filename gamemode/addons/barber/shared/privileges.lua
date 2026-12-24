--- Registers the barber's staff privilege into the usergroup layer.
---@realm shared

marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_BARBER_ADMIN, {
    name = "@barber.privilege.name",
    category = MARAUTH_PRIV_CATEGORY_COMMAND,
    description = "@barber.privilege.description",
})
