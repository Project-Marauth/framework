# Creating Content

These pages are the field reference for everything a schema or addon defines: factions, classes, items, commands, chat classes, options, storage, crafting, progression and more. Each page lists every field the framework reads, with its type, its default and what it does, followed by a minimal example, a full example and the hooks that fire for it.

Read [Creating a Schema](../02-creating-a-schema.md) and [Addons and File Loading](../03-addons-and-file-loading.md) first for where these files live. Come back here when you need to know what a field does or which fields exist.

| Page | What it defines |
| --- | --- |
| [Schema and Addons](01-schema-and-addons.md) | The `SCHEMA` table, what a schema loads on its own, and the `ADDON` table in `boot.lua`. |
| [Factions and Classes](02-factions-and-classes.md) | `FACTION` and `CLASS` files: models, spawns, limits, whitelists, quizzes and issued items. |
| [Items](03-items.md) | `ITEM` files: display, size and stacking, bases, use, actions, equipment, apparel and durability. |
| [Commands and Chat Classes](04-commands-and-chat.md) | `marauth.command:Add` with typed arguments and privileges, and `marauth.chat:Add`. |
| [Options and Config](05-options-and-config.md) | Player options through `marauth.option:Add`, and the `MARAUTH_CONFIG_*` values a schema overrides. |
| [Storage, Lootables and Gathering](06-storage-and-lootables.md) | Storage types and records, lootable types and gathering types. |
| [Crafting](07-crafting.md) | Recipes, workbenches, repair and cooking. |
| [Progression, Needs, Whitelists and Quizzes](08-progression-and-access.md) | Skills, needs, whitelists, blacklists and quiz exams. |
| [NPCs, Entity Menu Actions and Zones](09-npcs-menus-and-zones.md) | NPC types, entity menu actions, zones, zone effects and fall damage regions. |
| [Privileges, Notifications, Logs and Credits](10-staff-and-feedback.md) | Privileges and usergroups, notification types, in-game log types, credits, tutorials and admin sections. |
| [Balance Funnels](11-funnels.md) | Milestones, funnels and the play time report schemas balance by. |

## Conventions on every page

- **File-based definitions** (factions, classes, items) are one file each. The loader creates the global (`FACTION`, `CLASS` or `ITEM`), runs your file, then registers the table. You never call a register function for them.
- **Call-based definitions** (commands, chat classes, options and most registries) are a single call, made from a `shared/` file unless the page says otherwise, so both realms know about them.
- **Defaults** in the tables are what the framework uses when you leave a field out. "Required" means registration fails or the definition does nothing without it.
- **Callbacks** list their arguments in the order the framework passes them.

The generated [API Reference](../../libraries/index.md) and [Hooks](../../hooks/index.md) pages give exact signatures for every function named here.
