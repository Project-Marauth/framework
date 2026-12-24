-- Loads in tier "low" so `marauth.option`, same tier, earlier alphabetically, has registered before `cl_pac.lua` declares its client preferences. Nothing here reads the item registry at include time: parts declared by items are harvested on `OnSchemaLoaded`, once every schema and addon item tree has been mounted.
SYSTEM.tier = "low"

---@class marauth.pac
--- Cosmetic part attachment, rendered through PAC3 when it is installed. A part is a registered attachment identified by a short string id, a model on a bone, with an offset, and a player wears a set of them. What replicates is the id set and nothing else: every client already holds the same registry, so the wire carries `{ "cigarette.lit" }` rather than geometry, which is what keeps a part swap down to one small message and gives late joiners everyone's parts for free off the existing `entity.sync_all` push. Items opt in declaratively with `ITEM.pacPart` or an inline `ITEM.pacData` and are attached and detached by the equip / wear hooks; addons that need a part driven by something other than a slot call `:Attach` / `:Detach` directly and are not disturbed by the inventory recompute. With PAC3 absent the framework draws the same declaration itself with a bone-following clientside model, so a schema feature built on this does not disappear on a server that never mounted the addon.
---@field stored table Registered parts keyed by id.
---@field order table Part ids in registration order.
marauth.pac = marauth.pac or {}
marauth.pac.stored = marauth.pac.stored or {}
marauth.pac.order = marauth.pac.order or {}
