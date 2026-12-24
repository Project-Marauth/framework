-- Loads after `character` (tier "high") because the CHARACTER accessors in `sh_meta.lua` are hung off `marauth.character.meta`, which does not exist until that service has run.
SYSTEM.tier = "low"

---@class marauth.needs
--- Character needs: registered meters that drain in real time and are topped back up by items. Levels run 0 (depleted) to the need's `max` and persist in `character.data` under the `MARAUTH_DATA_NEED_PREFIX` key prefix. The registry is open, so a schema can add needs of its own without touching the framework.
---@field stored table Map of `id -> need definition`.
---@field sorted table Array of need definitions in display order, rebuilt on every registration.
marauth.needs = marauth.needs or {}
marauth.needs.stored = marauth.needs.stored or {}
marauth.needs.sorted = marauth.needs.sorted or {}
