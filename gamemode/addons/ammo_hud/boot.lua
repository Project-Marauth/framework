local ADDON = ADDON

ADDON.name = "Ammo HUD"
ADDON.description = "3D2D ammo counter anchored to the view model muzzle attachment, facing the viewer's eye."
ADDON.author = "riggs9162"

---@class marauth.ammohud
--- View model ammo counter: renders clip and reserve ammo in 3D2D at the active weapon's muzzle attachment, oriented to face the local player's eye.
marauth.ammohud = marauth.ammohud or {}

marauth.option:Add("ammohud.enabled", "boolean", true, { networked = false, category = "@ammohud.category.interface", name = "@ammohud.option.enabled" })
marauth.option:Add("ammohud.scale", "number", 1, { networked = false, min = 0, max = 3, step = 0.1, category = "@ammohud.category.interface", name = "@ammohud.option.scale" })
