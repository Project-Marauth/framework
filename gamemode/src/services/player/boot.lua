SYSTEM.tier = "highest"

---@class marauth.player
--- Player service: namespace and cached Player meta table for player-related framework accessors.
---@field meta table The cached `Player` meta table from `FindMetaTable("Player")`.
marauth.player = marauth.player or {}
marauth.player.meta = marauth.player.meta or FindMetaTable("Player")
