---@class marauth.admin.teleport
--- Staff teleports: going to a player, bringing one, sending one to another, putting one where you aim, and returning anyone to where they stood before the last staff teleport moved them.
---
--- The commands live in `shared/commands/teleport.lua`; the moving, the clear-spot search and the return positions live in `server/teleport.lua`.
---@realm shared
marauth.admin = marauth.admin or {}
marauth.admin.teleport = marauth.admin.teleport or {}

-- How far from the anchor the clear-spot search starts and how far it may reach, in units.
MARAUTH_TELEPORT_RING_START = 48
MARAUTH_TELEPORT_RING_STEP  = 40
MARAUTH_TELEPORT_RING_COUNT = 4

-- How many directions each ring of the clear-spot search tries.
MARAUTH_TELEPORT_RING_SLOTS = 8

-- How far below a candidate spot the search looks for a floor before it gives the spot up.
MARAUTH_TELEPORT_FLOOR_DEPTH = 256

-- How far a `/tp` aim trace reaches.
MARAUTH_TELEPORT_AIM_RANGE = 32768
