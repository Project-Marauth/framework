-- Highest tier so the registry exists before anything registers a privilege against it. Within the tier, systems load alphabetically, which puts `usergroup` after `command`, `config`, `database`, `net` and `player` - every dependency it needs at include time.
SYSTEM.tier = "highest"

---@class marauth.usergroup
--- Usergroup and privilege registry: marauth's own admin-mod layer. Groups are stored in SQL, mirrored into RAM on both realms, and resolved through an inheritance chain with allow/deny sets. This is distinct from `marauth.groups`, which is the in-character player-organisation system.
---@field stored table<string, table> Live groups keyed by their unique id, which is also the engine usergroup name.
---@field meta table Shared `USERGROUP` metatable, so resolution runs identically on client and server.
marauth.usergroup = marauth.usergroup or {}
marauth.usergroup.stored = marauth.usergroup.stored or {}
marauth.usergroup.meta = marauth.usergroup.meta or {}
marauth.usergroup.meta.__index = marauth.usergroup.meta

-- The three engine tiers every custom group must ultimately inherit down to, so `CAMI.InheritanceRoot` can always resolve one. Declared in the manifest rather than in `sh_usergroup.lua` because the include sweep runs `sh_privileges.lua` first (files sort alphabetically within a realm) and its catalog names these while registering.
MARAUTH_USERGROUP_ID_USER       = "user"
MARAUTH_USERGROUP_ID_ADMIN      = "admin"
MARAUTH_USERGROUP_ID_SUPERADMIN = "superadmin"

-- Longest a group id or display name may be, matching the `uniqueID` / `name` column widths so a payload can never be silently truncated by the database.
MARAUTH_USERGROUP_ID_MAX   = 32
MARAUTH_USERGROUP_NAME_MAX = 64

-- Accounts per page in the assignment browser. The roster can run to tens of thousands of rows on an old server, so it is never sent whole.
MARAUTH_USERGROUP_PLAYER_PAGE = 40

-- ---------------------------------------------------------------------------
-- Framework privilege ids. Declared in the manifest rather than in sh_privileges.lua because the include sweep runs files alphabetically within a realm, which puts sh_commands.lua ahead of sh_privileges.lua - and those command definitions name these constants in a table literal, i.e. at include time.
-- ---------------------------------------------------------------------------

MARAUTH_PRIV_MANAGE_USERGROUPS = "admin.usergroups.manage"
MARAUTH_PRIV_ASSIGN_USERGROUPS = "admin.usergroups.assign"

-- The umbrella for everything that changes what a character owns, earns or may play: items, weapons, money, points, experience, levels, needs and role access. Each of those privileges names this one as its `parent`, so a group granted Management holds them all, while a verdict on one of them still overrides it for that one.
MARAUTH_PRIV_MANAGEMENT = "general.management"

MARAUTH_PRIV_IGNORE_IMMUNITY = "general.ignoreImmunity"
MARAUTH_PRIV_NOCLIP          = "general.noclip"
MARAUTH_PRIV_OBSERVER        = "general.observer"
MARAUTH_PRIV_ESP             = "general.esp"
MARAUTH_PRIV_ESP_INCOGNITO   = "general.esp.incognito"
MARAUTH_PRIV_RELOAD_LUA      = "general.reloadLua"
MARAUTH_PRIV_CHAT_ADMIN      = "chat.adminChannel"
MARAUTH_PRIV_CHAT_EVENT      = "chat.event"
MARAUTH_PRIV_CHAT_BYPASS_OOC = "chat.bypassCooldown"
MARAUTH_PRIV_CHAT_BYPASS_SPAM = "chat.bypassSpam"
MARAUTH_PRIV_STORAGE_ADMIN   = "storage.admin"
MARAUTH_PRIV_WORKSHOP_EXEMPT = "general.workshopExempt"
MARAUTH_PRIV_SCOREBOARD_CHARACTERS = "general.scoreboardCharacters"

MARAUTH_PRIV_EDIT_ZONES      = "edit.zones"
MARAUTH_PRIV_EDIT_DIRECTOR   = "edit.director"
MARAUTH_PRIV_EDIT_NPCS       = "edit.npcs"
MARAUTH_PRIV_EDIT_SPAWNS     = "edit.spawns"
MARAUTH_PRIV_EDIT_QUIZ       = "edit.quiz"
MARAUTH_PRIV_EDIT_BUILDER    = "edit.builder"
MARAUTH_PRIV_EDIT_PUZZLE     = "edit.puzzle"

MARAUTH_PRIV_SPAWNMENU       = "sandbox.spawnmenu"
MARAUTH_PRIV_CONTEXTMENU     = "sandbox.contextmenu"
MARAUTH_PRIV_TOOLGUN         = "sandbox.toolgun"
MARAUTH_PRIV_PHYSGUN         = "sandbox.physgun"
MARAUTH_PRIV_GRAVGUN         = "sandbox.gravgun"
MARAUTH_PRIV_PROPERTY        = "sandbox.property"
MARAUTH_PRIV_DRIVE           = "sandbox.drive"
MARAUTH_PRIV_EDIT_VARIABLE   = "sandbox.editVariable"
MARAUTH_PRIV_SPAWN_PROP      = "sandbox.spawn.prop"
MARAUTH_PRIV_SPAWN_RAGDOLL   = "sandbox.spawn.ragdoll"
MARAUTH_PRIV_SPAWN_NPC       = "sandbox.spawn.npc"
MARAUTH_PRIV_SPAWN_SENT      = "sandbox.spawn.sent"
MARAUTH_PRIV_SPAWN_SWEP      = "sandbox.spawn.swep"
MARAUTH_PRIV_SPAWN_VEHICLE   = "sandbox.spawn.vehicle"
MARAUTH_PRIV_SPAWN_EFFECT    = "sandbox.spawn.effect"
MARAUTH_PRIV_SPAWN_ITEM      = "sandbox.spawn.item"

-- Prefixes for the privilege families that are generated per registered thing rather than declared by hand.
MARAUTH_PRIV_PREFIX_COMMAND = "command."
MARAUTH_PRIV_PREFIX_SECTION = "admin.section."
MARAUTH_PRIV_PREFIX_FACTION = "role.faction."
MARAUTH_PRIV_PREFIX_CLASS   = "role.class."
