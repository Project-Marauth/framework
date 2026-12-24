local ADDON = ADDON

ADDON.name = "Water Sources"
ADDON.description = "Invisible hitboxes staff place over sinks and taps in the World Editor. Aiming at one offers a drink of water, and a player carrying an empty bottle or can may fill it instead."
ADDON.author = "riggs9162"

---@class marauth.waterSources
--- Water sources. A source is an invisible, non-solid `marauth_water_source` entity carrying an authored box, placed over whatever prop looks like it gives water. Aiming into the box offers Drink on Use; Reload fills the first empty container in the player's backpack whose item declares `fillsInto`. A source marked clean fills and pours purified water, otherwise dirty.
---@field entities table<Entity, boolean> Every source known to this realm. Invalid entries are pruned while aiming.
marauth.waterSources = marauth.waterSources or {}
marauth.waterSources.entities = marauth.waterSources.entities or {}

--- Seconds a drink takes.
MARAUTH_WATER_DRINK_DURATION = 3

--- Seconds filling a container takes.
MARAUTH_WATER_FILL_DURATION = 3

--- Thirst restored by a drink from a dirty source. Deliberately below any bottled water, so the sink is a stopgap and not a replacement for carrying some.
MARAUTH_WATER_DIRTY_THIRST = 8

--- Thirst restored by a drink from a clean source.
MARAUTH_WATER_CLEAN_THIRST = 20

--- Default hitbox around the origin, in the source's own orientation: a basin-sized box.
MARAUTH_WATER_HITBOX_MINS = Vector(-16, -16, -8)
MARAUTH_WATER_HITBOX_MAXS = Vector(16, 16, 16)

--- Largest distance any hitbox face may sit from the source's origin.
MARAUTH_WATER_HITBOX_LIMIT = 256

--- Furthest a source can be from the player's eyes and still be used.
MARAUTH_WATER_REACH = 96

--- How far in front of a hitbox something may stop the player's aim and still let the source through, so a box sunk into its own basin keeps working while a wall in front of it does not.
MARAUTH_WATER_SIGHT_SLACK = 16

--- Sound of drinking from a tap.
MARAUTH_WATER_SOUND_DRINK = "npc/barnacle/barnacle_gulp1.wav"

--- Sound of a container filling.
MARAUTH_WATER_SOUND_FILL = "ambient/water/water_spray1.wav"
