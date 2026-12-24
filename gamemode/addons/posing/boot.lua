local ADDON = ADDON

ADDON.name = "Posing"
ADDON.description = "Place a translucent ghost of your character against the world, rotate it, then sit, kneel or lie exactly where it stood."
ADDON.author = "riggs9162"

---@class marauth.posing
--- Precision pose placement. A command opens a local placement preview of the player's own model in the chosen pose; confirming sends the contact point and yaw to the server, which validates range, sight, support and clearance before moving the player onto the spot and holding the pose through the animation service's `GetPlayerPose` seam.
---@field categories table<string, table> Registered pose categories keyed by id, each holding its ordered `variants`.
---@field active table<Player, boolean> Server: players currently holding a pose.
---@field preview table|nil Client: the running placement session, or nil.
marauth.posing = marauth.posing or {}
marauth.posing.categories = marauth.posing.categories or {}
marauth.posing.active = marauth.posing.active or {}

--- Furthest a confirmed contact point may be from the player's eyes.
MARAUTH_POSING_MAX_DISTANCE = 128

--- Length of the client's placement trace from the camera.
MARAUTH_POSING_TRACE_LENGTH = 512

--- Lowest surface normal Z that still counts as something to sit or lie on.
MARAUTH_POSING_MIN_SUPPORT_NORMAL = 0.7

--- Height above the contact point that clearance probes are cast from.
MARAUTH_POSING_CORE_HEIGHT = 8

--- Half the width of the hull swept from the player's body to a pose and to the spot they stand up on. Gaps narrower than twice this, such as cell bars, grates and window slits, block the pose even when the player can see through them.
MARAUTH_POSING_PASSAGE_HALF_WIDTH = 12

--- How far short of its end the passage sweep may stop against a nearby wall or floor and still finish with the core-sized hull. Kept below the half width plus the core hull's half width, so the finish can never thread a gap the wide hull refused.
MARAUTH_POSING_PASSAGE_SLACK = 14

--- How far above a seat the body may pass before lowering onto it, so armrests do not block an armchair.
MARAUTH_POSING_SEAT_LIFT = 12

--- Fraction of each probe's reach that must be clear, so limbs may rest against geometry without the pose reading as blocked.
MARAUTH_POSING_PROBE_REACH = 0.85

--- Degrees one wheel notch turns the preview.
MARAUTH_POSING_ROTATE_STEP = 15

--- Degrees a posing player can turn their head to either side of where the pose faces, in first person.
MARAUTH_POSING_LOOK_SIDE = 80

--- Degrees a posing player can look up in first person.
MARAUTH_POSING_LOOK_UP = 60

--- Degrees a posing player can look down in first person when facing straight ahead.
MARAUTH_POSING_LOOK_DOWN = 45

--- Degrees a posing player can look down with the head turned all the way to one side, where the shoulder stops the chin.
MARAUTH_POSING_LOOK_DOWN_SIDE = 20

--- Seconds a support entity is checked for removal or movement while a pose is held.
MARAUTH_POSING_SUPPORT_INTERVAL = 0.25

--- Distance a support entity may drift before the pose lets go.
MARAUTH_POSING_SUPPORT_TOLERANCE = 4
