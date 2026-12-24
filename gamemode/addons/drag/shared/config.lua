--- Tunables for dragging restrained people. Plain globals, so a schema can override any of them after the addon loads, the same way it does `MARAUTH_CONFIG_FRISK_*`.
---@realm shared

-- SyncVar on the dragged player naming who holds them.
MARAUTH_DRAG_VAR_DRAGGER = "dragger"

-- SyncVar on the dragging player naming who they hold.
MARAUTH_DRAG_VAR_TARGET = "dragTarget"

-- How far (units) a player's eyes may be from the centre of the person they take hold of.
MARAUTH_CONFIG_DRAG_REACH = 128

-- Gap (units) kept between the two players. Wider than two player hulls, so the dragged player never blocks the one pulling them.
MARAUTH_CONFIG_DRAG_FOLLOW_DISTANCE = 52

-- Distance (units) at which the grip is lost, which is what happens when a door shuts between them or the dragged player snags on a corner.
MARAUTH_CONFIG_DRAG_BREAK_DISTANCE = 220

-- Units per second of pull for each unit past the follow distance.
MARAUTH_CONFIG_DRAG_PULL_RATE = 4

-- Fraction of the slower player's walk speed the dragger moves at. Below 1 so the person they hold can catch up after a corner.
MARAUTH_CONFIG_DRAG_SPEED_FACTOR = 0.8

-- Fastest an unconscious body is pulled, in units per second.
MARAUTH_CONFIG_DRAG_BODY_SPEED = 150

-- Height (units) above the dragger's feet that an unconscious body's chest is held at, so its shoulders lift off the floor.
MARAUTH_CONFIG_DRAG_BODY_LIFT = 32
