-- Loads after `character` (tier "high"): grants are stored on a character, and the gate reads one.
SYSTEM.tier = "low"

---@class marauth.whitelist
--- Role whitelists: the gate on restricted factions and classes. A whitelist is a plain string id a role declares (`CLASS.whitelistId` / `FACTION.whitelistId`) and a set of those strings held per character. Unlike anything in `marauth.progression` a whitelist cannot be earned by playing: it is granted by passing an exam, by staff, or by holding the matching usergroup privilege.
---@field known table Map of `whitelistID -> { id, kind, roleID, name }`, rebuilt from the faction and class registries on schema load.
marauth.whitelist = marauth.whitelist or {}
marauth.whitelist.known = marauth.whitelist.known or {}

---@class marauth.blacklist
--- The inverse of a whitelist, and deliberately shaped differently: a blacklist is held against a SteamID64 rather than a character, because a sanction that a player can shed by rerolling is not a sanction. One entry bars one faction, one class, or one registered feature.
---@field features table Map of `featureID -> { id, name }` for the feature scope.
---@field entries table Server-side cache of `steamID64 -> array of entries`.
---@field own table Client-side cache of the local player's own entries.
marauth.blacklist = marauth.blacklist or {}
marauth.blacklist.features = marauth.blacklist.features or {}
marauth.blacklist.entries = marauth.blacklist.entries or {}
marauth.blacklist.own = marauth.blacklist.own or {}
