-- Loads after `character` (tier "high") because whether fall damage applies is decided partly by the character's faction and class.
SYSTEM.tier = "low"

---@class marauth.falldamage
--- Fall damage owned by the framework instead of the engine. The engine's own fall damage is switched off in `GM:GetFallDamage`; every landing is judged here instead, so a schema decides when a fall hurts (factions, classes, cushions, protection windows, hooks) and where it does (map regions and zones that scale it, switch it off, or switch it on where it is off server-wide).
---@field regions table Map of `id -> region` declared with `RegisterRegion`.
marauth.falldamage = marauth.falldamage or {}
marauth.falldamage.regions = marauth.falldamage.regions or {}
