-- Loaded after the `highest` tier, which is what puts `ban` behind `database`, `usergroup`, `player` and `command` - every dependency it names at include time. Alphabetical order alone would have run it before `database` and `marauth.database.tables.bans` would have indexed a nil.
SYSTEM.tier = "high"

-- ---------------------------------------------------------------------------
-- Ban kinds. Declared in the manifest rather than in `sh_ban.lua` because every service manifest runs before any service file, so a command definition naming one of these in a table literal - i.e. at include time - is guaranteed to see a value.
-- ---------------------------------------------------------------------------

-- What a ban row is keyed on. `steamid` is the account, `device` the signed machine cookie the anticheat mints, `ip` a literal address or a CIDR range.
MARAUTH_BAN_KIND_STEAMID = "steamid"
MARAUTH_BAN_KIND_DEVICE  = "device"
MARAUTH_BAN_KIND_IP      = "ip"

-- Where a ban came from. Free-form by design so a detector can stamp its own id, but these are the ones the framework itself writes and the ones `unbanbysource` is expected to be handed.
MARAUTH_BAN_SOURCE_STAFF = "staff"

-- Rejection codes. Coded rather than free text so the wording lives in `MARAUTH_CONFIG_BAN_MESSAGES` and the gate never invents a message of its own, mirroring `MARAUTH_ACCESS_REASON_*`.
MARAUTH_BAN_REASON_BANNED    = "banned"
MARAUTH_BAN_REASON_DEVICE    = "device"
MARAUTH_BAN_REASON_IP        = "ip"

-- Column widths, mirrored here so a payload is refused with a count rather than silently truncated by the database.
MARAUTH_BAN_REASON_MAX   = 255
MARAUTH_BAN_NAME_MAX     = 64
MARAUTH_BAN_TARGET_MAX   = 64
MARAUTH_BAN_SOURCE_MAX   = 32
MARAUTH_BAN_INCIDENT_MAX = 32

-- ---------------------------------------------------------------------------
-- Privilege ids. The `RegisterPrivilege` calls themselves live in `sh_ban.lua`, not here: manifests run before the `highest` tier, so `marauth.usergroup` does not exist yet at this point in the boot.
-- ---------------------------------------------------------------------------

-- Reading the ban list. Separate from acting on it so a moderator can be shown who is banned and why without being handed the ability to change it, and because this is the privilege the live list is broadcast against - a holder of any of the three below who could not see the list would open an empty panel.
MARAUTH_PRIV_BAN_VIEW = "admin.ban.view"

-- Issuing a ban and lifting one are separated because reversing another staff member's decision is a different question from making your own.
MARAUTH_PRIV_BAN_ADD    = "admin.ban.add"
MARAUTH_PRIV_BAN_REMOVE = "admin.ban.remove"

-- Lifting a whole detection batch at once. Held above `remove` because it is the recovery hatch for a heuristic that went wrong, and it can undo hundreds of rows in one call.
MARAUTH_PRIV_BAN_BULK = "admin.ban.bulk"

-- Being unbannable. Distinct from the root list, which is a static config recovery hatch: this is grantable to a group and can be taken away again.
MARAUTH_PRIV_BAN_IMMUNE = "admin.ban.immune"
