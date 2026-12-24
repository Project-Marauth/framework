--- Schema definitions for the core framework tables. Pure data: no functions, no hooks, no side effects beyond populating `marauth.database.tables`. Splitting these out from `sv_database.lua` lets schemas (e.g. `marauth-hl2rp`) extend or override individual tables without diff-rebasing through migration code.
---
--- Each definition stores a short `key` (e.g. `"characters"`) instead of a hardcoded table name. The live SQL name is resolved at runtime through `marauth.database:Table(key)` using the configured prefix (default `"marauth"` → `marauth_characters`; an HL2RP schema setting `MARAUTH_CONFIG_DATABASE.prefix = "marauth_hl2rp"` resolves to `marauth_hl2rp_characters`). Use the same helper anywhere you need the table name in a query.
---@realm server
marauth.database = marauth.database or {}
marauth.database.tables = marauth.database.tables or {}

marauth.database.tables.players = marauth.database.tables.players or {
    key = "players",
    primaryKey = "steamID64",
    columns = {
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"steamID", "VARCHAR(20)"},
        {"name", "VARCHAR(64)"},
        {"userGroup", "VARCHAR(32)"},
        {"firstJoin", "INT UNSIGNED"},
        {"lastJoin", "INT UNSIGNED"},
        {"totalPlaytime", "INT UNSIGNED"},
        {"data", "TEXT"},
    },
}

marauth.database.tables.characters = marauth.database.tables.characters or {
    key = "characters",
    primaryKey = "id",
    columns = {
        {"id", "INT NOT NULL AUTO_INCREMENT"},
        {"steamID64", "VARCHAR(20) NOT NULL"},
        {"name", "VARCHAR(64)"},
        {"model", "VARCHAR(128)"},
        {"skin", "INT"},
        {"createTime", "INT UNSIGNED"},
        {"lastUse", "INT UNSIGNED"},

        -- Whole seconds the character has been played, banked on every save and every few minutes while embodied.
        {"playTime", "INT UNSIGNED NOT NULL DEFAULT 0"},

        -- FK into the inventories table. Replaces the legacy `invID` column (which stays in DBs migrated up from the old schema: nothing reads it; new code only consults `inventory`).
        {"inventory", "INT UNSIGNED"},

        -- Equipment / apparel slots live with the character now, not with the inventory. Both are JSON: equipment maps slot key → items.id (with `misc` carrying an array), apparel maps slot key → items.id. Empty defaults so a fresh character doesn't immediately fail to deserialise.
        {"equipment", "TEXT NOT NULL DEFAULT '{}'"},
        {"apparel",   "TEXT NOT NULL DEFAULT '{}'"},

        {"data", "TEXT"},
    },
}

marauth.database.tables.inventories = marauth.database.tables.inventories or {
    key = "inventories",
    primaryKey = "id",
    columns = {
        {"id", "INT NOT NULL AUTO_INCREMENT"},

        -- Sole content column: JSON map of items.id → {x, y}. Width / height / extras live elsewhere: the inventory only owns placement data. Legacy columns from the old schema (backpack, equipment, apparel, grid, nextInstanceID, sign) remain in already-created tables but are never read; first save overwrites `items` with the new shape.
        {"items", "TEXT NOT NULL DEFAULT '{}'"},

        {"width",  "INT NOT NULL DEFAULT 5"},
        {"height", "INT NOT NULL DEFAULT 4"},
        {"data",   "TEXT"},
    },
}

-- Master items table: every item instance in the world (in inventories, equipped, worn, dropped on the floor) has exactly one row here. The numeric id is the canonical identifier; the inventory's items map and the character's equipment/apparel JSON both reference rows by id.
--
-- `invID` is a back-link to the inventories table: the inventory this row currently belongs to (or 0 when it's loose: equipped, worn, or sitting in a world-drop entity). Used by the orphan-recovery path in `marauth.inventory:Restore` so an empty items JSON can fall back to "find every row WHERE invID = ?" rather than losing data.
marauth.database.tables.items = marauth.database.tables.items or {
    key = "items",
    primaryKey = "id",
    columns = {
        {"id",    "INT NOT NULL AUTO_INCREMENT"},
        {"class", "VARCHAR(64) NOT NULL"},
        {"invID", "INT NOT NULL DEFAULT 0"},
        {"data",  "TEXT"},
    },
}

-- Storage record registry: one row per persistent container instance.
--
-- `type` is the registered storage-type id (see `marauth.storage:RegisterType`) and dictates grid size, title, access policy, etc.
-- `charID` is the owning character (0 when the record is unowned / shared globally).
-- `invID` references the inventories table: the actual container contents. Multiple storage rows MAY carry the same `invID` to model ender-chest pairing (`marauth.storage:LinkRecords`).
-- `data` is a JSON blob with type-specific extras (label override, accessList, groupKey, ...).
marauth.database.tables.storage = marauth.database.tables.storage or {
    key = "storage",
    primaryKey = "id",
    columns = {
        {"id",     "INT NOT NULL AUTO_INCREMENT"},
        {"type",   "VARCHAR(64) NOT NULL DEFAULT ''"},
        {"charID", "INT NOT NULL DEFAULT 0"},
        {"invID",  "INT NOT NULL DEFAULT 0"},
        {"data",   "TEXT"},
    },
}
