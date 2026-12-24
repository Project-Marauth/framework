--- Tunables for searching restrained people. Plain globals, so a schema can override any of them after the addon loads, the same way it does `MARAUTH_CONFIG_DEATHDROPS_*`.
---@realm shared

-- Storage type behind a search. Its records are transient and never saved, but the id is what the storage pipeline and its hooks see.
MARAUTH_FRISK_STORAGE_TYPE = "frisk"

-- Seconds a search takes.
MARAUTH_CONFIG_FRISK_DURATION = 5

-- How far (units) a searcher's eyes may be from the centre of the person they search, during the search and while their belongings are open. Kept under `MARAUTH_LOOTABLE_ACCESS_DISTANCE`, which is how far the inventory tab keeps the view open on its side.
MARAUTH_CONFIG_FRISK_DISTANCE = 128
