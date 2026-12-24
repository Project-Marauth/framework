-- Loads after `character` (tier "high") because the CHARACTER accessors in `sh_meta.lua` are hung off `marauth.character.meta`, which does not exist until that service has run.
SYSTEM.tier = "low"

---@class marauth.appearance
--- Character appearance beyond the model itself: hair style, beard style, hair colour, eye colour, and the material-proxy colours that tint hair and clothing at runtime. Styles are bodygroup submodel values validated against per-model config tables (`MARAUTH_CONFIG_HAIR_STYLES`, `MARAUTH_CONFIG_BEARD_STYLES`) so the creator UI and the server agree on what is legal; colours live in `character.data` and are published to every client as one resolved proxy map on the player entity. A model with no config entry is simply left alone, which is how models carrying no `hair` / `beard` bodygroup opt out for free.
marauth.appearance = marauth.appearance or {}
