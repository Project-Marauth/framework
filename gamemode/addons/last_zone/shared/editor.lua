--- Build Mode side of last zone: the zone setting that decides whether a character who leaves inside the zone is offered it again on their next load.
---@realm shared
if ( !marauth.builder or !isfunction(marauth.builder.RegisterZoneField) ) then return end

marauth.builder:RegisterZoneField({
    id = "lastZoneReturn",
    label = "@lastzone.field.return",
    type = "boolean",
    path = "data.lastZone.bReturn",
    default = true,
    category = "@lastzone.category.spawning",
})
