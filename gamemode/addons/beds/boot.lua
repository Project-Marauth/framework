local ADDON = ADDON

ADDON.name = "Beds"
ADDON.description = "Invisible rest spots staff place over any prop in the World Editor. Aiming at one offers Rest, which lays the player down to recover a little health and sleep."
ADDON.author = "riggs9162"

---@class marauth.beds
--- Rest spots. A bed is an invisible, non-solid `marauth_bed` entity carrying an authored box; aiming into the box offers the Rest prompt, and pressing Use holds the player in a lying pose at the entity's origin through `marauth.posing`. Being non-solid is the point: bullets, tools and body placement reach the prop underneath, and anything lying on the bed stays usable.
---@field entities table<Entity, boolean> Every bed known to this realm. Invalid entries are pruned while aiming.
---@field resting table<Player, Entity> Server: players lying down, and the bed each one is on.
---@field ghosts table<string, Entity> Client: the reusable preview body for each entry in `bodies`.
marauth.beds = marauth.beds or {}
marauth.beds.entities = marauth.beds.entities or {}
marauth.beds.resting = marauth.beds.resting or {}
marauth.beds.ghosts = marauth.beds.ghosts or {}

--- Posing category holding the lying animations. Hidden, so it has no command or action wheel slice.
MARAUTH_BED_POSE_CATEGORY = "rest"

--- Seconds between the small recoveries a resting player receives.
MARAUTH_BED_TICK_INTERVAL = 10

--- Ticks between each point of health, so health keeps its slow pace while rest comes back quickly.
MARAUTH_BED_HEALTH_EVERY_TICKS = 3

--- Health restored on each health tick. One point every 30 seconds keeps a bed far behind any medical item.
MARAUTH_BED_HEALTH_PER_TICK = 1

--- Rest meter points restored each tick. Four every 10 seconds fills an empty meter in a little over four minutes, so a nap is a short break rather than an AFK session.
MARAUTH_BED_REST_PER_TICK = 4

--- Sound of settling onto a bed.
MARAUTH_BED_SOUND_ENTER = "marauth/beds/bed_enter.ogg"

--- Sounds of getting up off one.
MARAUTH_BED_SOUNDS_EXIT = {
    "marauth/beds/bed_exit_01.ogg",
    "marauth/beds/bed_exit_02.ogg",
}

--- Default hitbox around the origin, in the bed's own orientation. It covers a body lying with its head toward -X, as every rest animation does, with a little room below the mattress.
MARAUTH_BED_HITBOX_MINS = Vector(-38, -20, -8)
MARAUTH_BED_HITBOX_MAXS = Vector(44, 20, 24)

--- Largest distance any hitbox face may sit from the bed's origin.
MARAUTH_BED_HITBOX_LIMIT = 256

--- Furthest a bed can be from the player's eyes and still be used.
MARAUTH_BED_REACH = 96

--- How far in front of a hitbox something may stop the player's aim and still let the bed through, so a box sunk into its own mattress keeps working while a wall in front of it does not.
MARAUTH_BED_SIGHT_SLACK = 16
