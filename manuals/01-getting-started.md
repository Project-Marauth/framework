# Getting Started

Marauth is a roleplay framework for Garry's Mod 13. It is a base gamemode that your game, called a **schema**, derives from. The framework provides characters, inventories, factions, networking, persistence and UI. The schema provides the setting: factions, items, maps and gameplay addons.

## The two-layer model

- **Framework** (`marauth/`): the engine. You rarely edit it unless you are adding a new subsystem.
- **Schema** (`marauth-<name>/`): your game. It calls `DeriveGamemode("marauth")` and ships its own data and addons.

Players run the schema as the active gamemode. The framework only has to sit beside it in `garrysmod/gamemodes/`. It derives from the engine's `base` gamemode, so no other gamemode is needed.

## Install

Run these in `garrysmod/gamemodes/`:

```sh
git clone https://github.com/Project-Marauth/framework.git marauth
git clone https://github.com/Project-Marauth/skeleton.git marauth-skeleton
```

The folder has to be called `marauth`, because the framework loads its own files by that name. If you download a ZIP instead, rename the extracted folder.

Then start the server with the schema as its gamemode:

```text
+gamemode marauth-skeleton +map gm_construct
```

Always start a schema, never `+gamemode marauth`. The framework on its own has no factions, so nobody can create a character.

The skeleton boots with stock Half-Life 2 player models and no extra content, so it is the quickest way to confirm the setup works.

### Content for players

The framework's fonts, icons, sounds and shaders are in `content/`. A server does not send them to players by itself, so point players at the Workshop item from your schema's server code:

```lua
resource.AddWorkshop("3735785184")
```

### Optional modules

The framework needs no binary modules. These add features when they are installed in `garrysmod/lua/bin/`:

| Module | Adds |
| --- | --- |
| [mysqloo](https://github.com/FredyH/MySQLOO) | MySQL instead of SQLite. See [Networking and Persistence](04-networking-and-persistence.md). |
| [reqwest](https://github.com/williamvenner/gmsv_reqwest) | Lua errors posted to a Discord webhook. |
| [Auris](https://github.com/ds-kimi/Auris) | Voice chat turned into text. |

## First boot

1. `gamemode/src/boot/` loads first: file loader, printers, validation and JSON helpers.
2. `gamemode/src/boot.lua` loads the language files, `external/` (vendored libraries) and `ui/`, then the services under `src/services/` in four tiers (`highest`, `high`, `low`, `lowest`), then `hooks/`.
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

Everything hangs off the global `marauth` table, such as `marauth.util`, `marauth.character` and `marauth.database`. The [API Reference](../libraries/index.md) lists the rest.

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
