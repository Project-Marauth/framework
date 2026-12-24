--- Tunables for death drops. Plain globals, so a schema can override any of them after the addon loads, the same way it does `MARAUTH_CONFIG_RAGDOLL_*`.
---@realm shared

-- Storage type backing a body's belongings. Persisted in `marauth_storage.type`, so it must never be renamed.
MARAUTH_DEATHDROPS_STORAGE_TYPE = "body"

-- Body states reported by `marauth.deathDrops:GetBodyState`.
MARAUTH_DEATHDROPS_STATE_DOWNED = "downed"
MARAUTH_DEATHDROPS_STATE_CORPSE = "corpse"

-- Seconds a search of a dead body takes.
MARAUTH_CONFIG_DEATHDROPS_SEARCH_CORPSE = 4

-- Seconds a search of a downed, still living body takes. Longer than a corpse, since they are robbing somebody who can see it happen.
MARAUTH_CONFIG_DEATHDROPS_SEARCH_DOWNED = 6

-- Seconds a corpse stays in the world once it carries belongings, replacing `MARAUTH_CONFIG_RAGDOLL_LIFETIME` for that body. Whatever is still on it when it goes is gone with it.
MARAUTH_CONFIG_DEATHDROPS_CORPSE_LIFETIME = 300

-- How far (units) a searcher's eyes may be from the body during the search and while its belongings are open. Kept under `MARAUTH_LOOTABLE_ACCESS_DISTANCE`, which is how far the inventory tab keeps the view open on its side.
MARAUTH_CONFIG_DEATHDROPS_DISTANCE = 128

-- Whether a corpse carries the `ITEM.brokenVariant` of each issued item its owner held, in place of the issued row the death strip deletes.
MARAUTH_CONFIG_DEATHDROPS_ISSUED_BROKEN_VARIANTS = true

-- Most rows a body's belongings grid grows to when the items it is carrying do not fit the owner's backpack size.
MARAUTH_CONFIG_DEATHDROPS_MAX_ROWS = 16

-- Seconds cutting a corpse's gear free takes, where the schema says a body needs it before it can be searched.
MARAUTH_CONFIG_DEATHDROPS_HARVEST_TIME = 5

-- Seconds butchering a corpse takes.
MARAUTH_CONFIG_DEATHDROPS_MUTILATE_TIME = 8
