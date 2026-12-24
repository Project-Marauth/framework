local ADDON = ADDON

ADDON.name = "Loot Volumes"
ADDON.description = "Invisible loot hitboxes staff place over any cabinet, drawer or shelf in the World Editor. Aiming at one offers Search, and the contents come from a registered loot profile."
ADDON.author = "riggs9162"

---@class marauth.lootVolumes
--- Loot volumes. A volume is an invisible, non-solid `marauth_loot_volume` entity carrying an authored box and the id of a `marauth.lootable` type. Aiming into the box offers Search or Force Open, and pressing Use hands the volume to `marauth.lootable:BeginUse`, so rolling, refills, locks and the storage session are the loot service's as for any model-backed container.
---@field entities table<Entity, boolean> Every volume known to this realm. Invalid entries are pruned while aiming.
marauth.lootVolumes = marauth.lootVolumes or {}
marauth.lootVolumes.entities = marauth.lootVolumes.entities or {}

--- Default hitbox around the origin, in the volume's own orientation: a cabinet-door-sized box.
MARAUTH_LOOT_VOLUME_HITBOX_MINS = Vector(-12, -20, -20)
MARAUTH_LOOT_VOLUME_HITBOX_MAXS = Vector(12, 20, 20)

--- Largest distance any hitbox face may sit from the volume's origin.
MARAUTH_LOOT_VOLUME_HITBOX_LIMIT = 256

--- Furthest a volume can be from the player's eyes and still be used.
MARAUTH_LOOT_VOLUME_REACH = 96

--- How far in front of a hitbox something may stop the player's aim and still let the volume through, so a box sunk into its own cabinet keeps working while a wall in front of it does not.
MARAUTH_LOOT_VOLUME_SIGHT_SLACK = 16
