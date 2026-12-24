# Getting Started

Marauth is a roleplay framework for Garry's Mod 13. It is a base gamemode that your game, called a **schema**, derives from. The framework provides characters, inventories, factions, networking, persistence and UI. The schema provides the setting: factions, items, maps and gameplay addons.

## The two-layer model

- **Framework** (`marauth/`): the engine. You rarely edit it unless you are adding a new subsystem.
- **Schema** (`marauth-<name>/`): your game. It calls `DeriveGamemode("marauth")` and ships its own data and addons.

Players run the schema as the active gamemode. The framework only has to sit beside it in `garrysmod/gamemodes/`. It derives from the engine's `base` gamemode, so no other gamemode is needed.

## Install

1. Place `marauth/` in `garrysmod/gamemodes/`.
2. Place a schema beside it, such as the blank starter `marauth-skeleton/`, or your own.
3. Start the server with the schema as its gamemode:

```text
+gamemode marauth-skeleton +map gm_construct
```

The skeleton boots with stock Half-Life 2 player models and no extra content, so it is the quickest way to confirm the setup works.

## First boot

1. `gamemode/src/boot/` loads first: file loader, printers, validation and JSON helpers.
2. `gamemode/src/boot.lua` loads `external/` (vendored libraries), then the services under `src/services/` in four tiers (`highest`, `high`, `low`, `lowest`), then `hooks/` and `ui/`.
3. On `GM:Initialize`, the database starts (SQLite by default, no configuration) and the addon loader finds every addon under `gamemode/addons/`.

Problems are logged as orange `[MARAUTH]` warnings and do not halt the server. If something is missing, search the console for `[MARAUTH]`.

## Where things live

```text
gamemode/
  init.lua, cl_init.lua    entrypoints
  src/                     framework engine code (boot, external, services, hooks, ui)
  addons/                  gameplay features, one folder each
content/                   shipped models, materials, sounds
```

Everything hangs off the global `marauth` table, such as `marauth.util`, `marauth.character` and `marauth.net`. The [API Reference](../libraries/index.md) lists the rest.

## Next steps

Read these in order:

1. [Creating a Schema](02-creating-a-schema.md)
2. [Addons and File Loading](03-addons-and-file-loading.md)
3. [Networking and Persistence](04-networking-and-persistence.md)
4. [Players, Characters and Inventories](05-players-characters-and-inventories.md)
5. [UI and HUD](06-ui-and-hud.md)
6. [Code Style and Logging](07-code-style-and-logging.md)
7. [Framework Systems](08-framework-systems.md)
8. [Versioning and Releases](09-versioning-and-releases.md)
