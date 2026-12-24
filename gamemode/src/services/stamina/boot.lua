-- Loads after `character` (tier "high") because whether stamina applies at all is decided by the character's faction, and after `player` and `sync` (tier "highest") because the PLAYER accessors and the replicated state hang off them.
SYSTEM.tier = "low"

---@class marauth.stamina
--- Sprint stamina. Drains only while the player is actually running and recovers after a short rest. The server owns the value: it publishes an anchor (value, time, rate) to the owner whenever the rate changes, and both realms read the current level by extrapolating from that anchor, so the bar moves every frame while the network only carries a handful of messages per sprint.
---@field hud table Client-only animation state for the stamina bar.
marauth.stamina = marauth.stamina or {}
