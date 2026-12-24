# Schema and Addons

A schema is a gamemode folder that derives from `marauth`. It holds a manifest, `gamemode/init.lua` and `gamemode/cl_init.lua`, a `gamemode/src/` tree of data and config, and optionally a `gamemode/addons/` folder. An addon is one folder under `gamemode/addons/` with a `boot.lua`, or one `.lua` file directly in that folder. The schema is booted by a file-based loader, `marauth.schema:Initialize`, which reads `gamemode/src/` in a fixed order. Addons are loaded by `marauth.addon:Include`, which fills an `ADDON` table for each one. For the walk-through, read [Creating a Schema](../02-creating-a-schema.md) and [Addons and File Loading](../03-addons-and-file-loading.md). This page is the field reference.

## Minimal example

A schema needs a manifest, the two entry points and a `boot.lua`.

```text
mygame/
  mygame.txt
  gamemode/
    init.lua
    cl_init.lua
    src/
      boot.lua
```

`mygame/mygame.txt`:

```text
"mygame"
{
    "base" "marauth"
    "title" "My Game"
    "author" "You"
    "category" "rp"
    "menusystem" "1"
}
```

`mygame/gamemode/init.lua`:

```lua
DeriveGamemode("marauth")

MARAUTH_CONFIG_DATABASE = MARAUTH_CONFIG_DATABASE or {}
MARAUTH_CONFIG_DATABASE.prefix = "marauth_mygame"
```

`mygame/gamemode/cl_init.lua`:

```lua
DeriveGamemode("marauth")
```

`mygame/gamemode/src/boot.lua`:

```lua
SCHEMA.name = "My Game"
SCHEMA.version = "0.1.00"
```

An addon is a folder with a `boot.lua` and whatever realm folders it needs. This one adds a hook on the server that says hello.

`mygame/gamemode/addons/water_tap/boot.lua`:

```lua
local ADDON = ADDON

ADDON.name = "Water Tap"
ADDON.description = "Drinkable taps placed in the world."
ADDON.author = "You"
```

`mygame/gamemode/addons/water_tap/server/hooks.lua`:

```lua
local ADDON = ADDON

function ADDON:PlayerSpawn(client)
    if ( !IsValid(client) ) then return end

    client:Notify("Welcome to the server.", MARAUTH_TYPE_NOTICE)
end
```

## Schema

Read by `src/services/schema/sh_schema.lua`, plus the config and workshop services named below. The schema has no realm folders. Filename prefixes decide the realm of every file in `gamemode/src/`.

### Gamemode manifest

The engine reads these keys from the `.txt` file. The framework does not read them.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `base` | string | none | The gamemode the schema is built on. Set it to `"marauth"`. |
| `title` | string | none | The name the engine shows for the gamemode. |
| `author` | string | none | The author credit for the gamemode. |
| `category` | string | none | The category the gamemode is listed under. The schemas in this repository use `"rp"`. |
| `menusystem` | string | none | The schemas in this repository set `"1"`. The framework's own manifest sets `"0"`. |

### Database prefix

Set in `gamemode/init.lua`. Read by `marauth.database:GetPrefix()` in `src/services/database/sv_database.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `MARAUTH_CONFIG_DATABASE.prefix` | string | `"marauth"` | Prefix for every table the framework uses. A table keyed `characters` becomes `<prefix>_characters`. An empty value falls back to `"marauth"`. Give each schema its own prefix when schemas share a database. |

Set the prefix in `init.lua` so it is in place before the server starts its database. See [marauth.database](../../libraries/marauth/database.md).

### SCHEMA identity fields

Set in `gamemode/src/boot.lua`. That file runs on both realms, so clients read these fields too.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `folder` | string | `engine.ActiveGamemode()` | Set for you before `boot.lua` runs. The schema service uses it to find `gamemode/src/`. Do not change it. |
| `uniqueID` | string | the gamemode folder name | Set for you before `boot.lua` runs. It is the schema's key in `marauth.schema.stored` and the middle part of its hook names. Leave it alone unless you have a reason. |
| `name` | string | none | The schema's name. The game description shows it after `Project: Marauth |`, and the admin log's schema-loaded entry records it. Set it. |
| `version` | string | none | The scoreboard footer joins it into a string with no nil check, and the stage watermark text reads it. Set it. |

The skeleton also sets `SCHEMA.description` and `SCHEMA.author`. The framework does not read either one, so they are not in this table.

### Workshop gate fields

Read by `marauth.workshop:GetSettings`. See [marauth.workshop](../../libraries/marauth/workshop.md).

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `workshopCollection` | string | nil | A numeric Steam Workshop collection ID. Players without its content are kicked, with a link to the collection. The gate does nothing until this or `workshopAddons` is set. |
| `workshopAddons` | table of string | none | Workshop item IDs the gate checks, on their own or alongside the collection. |
| `workshopEnforce` | boolean | `MARAUTH_CONFIG_WORKSHOP_ENFORCE` (`true`) | Turns the gate on or off for this schema. |
| `workshopRequireAll` | boolean | `MARAUTH_CONFIG_WORKSHOP_REQUIRE_ALL` (`false`) | When `false`, a player with any one of the addons is let in. When `true`, a player needs every addon. |
| `workshopKickMessage` | string | `MARAUTH_CONFIG_WORKSHOP_KICK_MESSAGE` | The kick text. When `workshopCollection` is set, `%s` becomes the collection link. |

### Folders under gamemode/src

`marauth.schema:Initialize` loads these in this order. Each row runs after the row above it.

| Step | Folder or file | Loaded by | What loads |
| --- | --- | --- | --- |
| 1 | `boot.lua` | schema service, as shared | Sets the `SCHEMA` fields and your namespace. If the file returns `false`, the schema does not boot. |
| 2 | `libraries/`, `meta/`, `core/`, `hooks/`, `networking/`, `interface/` | `marauth.util:IncludeFrameworkSubdirs` | Each folder in that order, recursively. Missing folders are skipped. |
| 3 | Everything else under `src/` | `marauth.util:IncludeDirectory` sweep | Loose files at the top first, sorted `sh_`, then `cl_`, then `sv_`, then unprefixed. Then subfolders, depth first. |
| 4 | `factions/` | `marauth.faction:Include` | Every `FACTION` file, recursively. See [Factions and Classes](02-factions-and-classes.md). |
| 5 | `classes/` | `marauth.class:Include` | Every `CLASS` file, recursively. |
| 6 | `items/` | `marauth.item:Include` | A `base/` folder first, then the other files and folders. See [Items](03-items.md). |
| 7 | `gamemode/addons/` | `marauth.addon:Include` | Every addon. See the Addon section. |
| 8 | `config/` | `marauth.schema:LoadConfig` | Every file, recursively, except folders named `maps`. Realm comes from the prefix. |
| 9 | `config/maps/<map>.lua` or `config/maps/<map>/` | `marauth.schema:LoadConfig` | Only the active map's file or folder. A single file always runs as shared. A folder follows the prefixes. |
| 10 | `SCHEMA` functions | `marauth.schema:AttachHooks` | Every function on `SCHEMA` becomes a hook. |
| 11 | `OnSchemaLoaded` | `hook.Run` | Fires last. |

These names are skipped by the sweep at any depth below `src/`: `libraries`, `meta`, `core`, `hooks`, `networking`, `interface`, `factions`, `classes`, `ranks`, `items`, `config` and `boot.lua`. Nothing loads a `ranks/` folder, so it does nothing.

Config loads after the addons. See the first entry under Notes for what that means for values you read.

### SCHEMA functions

Every function member of `SCHEMA` becomes a hook listener. Write it as `function SCHEMA:Name(...)` in any file under `src/`. The file decides where it runs. A shared file (no prefix, or `sh_`) runs on both realms, `sv_` runs on the server, and `cl_` runs on the client.

| Rule | Detail |
| --- | --- |
| Listener name | `marauth_schema_hook_<uniqueID>_<Name>`. |
| Arguments | The table comes first, so `self` is `SCHEMA`, then the engine's arguments. |
| Timing | Attached after config and the addons load. `OnSchemaLoaded` fires after that. |
| Non-function fields | Ignored. |
| Helpers | A function on `SCHEMA` is a hook too. Keep helpers on your own namespace, such as `marauth.mygame`. |
| `OnReloaded` | Listens on `PostLuaRefresh` instead. The framework fires that once per reload pass. |

## Addon

Read by `src/services/addon/sh_addon.lua`. The loader runs `boot.lua` as shared, so clients receive that file.

### Folder addon layout

```text
gamemode/addons/<name>/
  boot.lua            name, description, author
  shared/             both realms, loads first
    feature.lua
  server/             server only
    hooks.lua
  client/             sent to clients and run there
    hooks.lua
    vgui/             panels and drawing kits
  entities/
    entities/         SENTs
    weapons/          SWEPs
    tools/            tools
    effects/          effects
  factions/           faction files, same format as the schema's
  classes/            class files
  items/              item files
```

A single-file addon is one `.lua` file directly under `gamemode/addons/`. Use it only for a small feature. See [Single-file addons](#single-file-addons).

### Display fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | none | The display name. The loader uses it in its debug output only. Set it. |
| `description` | string | none | Free text. The framework does not read it. |
| `author` | string | none | Free text. The framework does not read it. |

### Fields the loader fills

Do not set these in `boot.lua`. The loader sets these before the file runs. Setting `uniqueID` in `boot.lua` has no effect except a warning.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `uniqueID` | string | the folder name | The addon's key in `marauth.addon.stored`, the argument to `marauth.addon:Get`, and part of its hook names. If `boot.lua` sets a different value, the loader logs a warning and uses the folder name. For a single-file addon, the file name without its realm prefix. |
| `scope` | string | `"framework"` or `"schema"` | `"framework"` for addons under `marauth/`, `"schema"` for everything else. `marauth.addon:GetByScope` reads it. |
| `folder` | string | the folder name | The folder name. For a single-file addon, the file name without its realm prefix. The framework does not read it. |

### Switches

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `autoload` | boolean | `true` | Only `false` has an effect. It skips the catch-all sweep. Realm folders, factions, classes, items and entities still load. The zones addon sets it to `false` and loads its own `effects/` folder from its `server/` and `client/` hooks. |
| `alwaysReload` | boolean | nil | When `true`, the addon reloads on every reload pass instead of being skipped when nothing changed. No addon in this repository sets it. |

### Methods

| Method | Arguments | Description |
| --- | --- | --- |
| `ADDON:OnLoaded()` | none | Runs after the addon's files and registries load. It runs before the addon's methods attach as hooks and before `OnAddonLoaded` fires. |
| `ADDON:Name(...)` | the engine's arguments, with the table first | Any function member is attached as a hook listener named `marauth_addon_hook_<uniqueID>_<Name>`. Helpers defined this way become hooks too. Keep helpers as `local function` in the file that uses them. |

Return `false` from `boot.lua` to skip the addon. The loader stops there. None of the addon's other files load, and the addon is not stored.

### Realm folders

| Folder | Realm | What happens |
| --- | --- | --- |
| `shared/` | both | Sent to clients and run on both. Loads first. |
| `server/` | server | Run on the server only. Clients skip the folder. |
| `client/` | client | Sent to clients and run there. The server sends the files and does not run them. |
| `vgui/` inside any realm folder | same as the folder | Loads right after that folder's own files, before the other subfolders. Only the `vgui/` directly inside the realm folder gets this priority. |

The prefix on a file inside a realm folder is ignored. The folder decides the realm.

### Load order

| Step | What loads |
| --- | --- |
| 1 | `boot.lua`, as shared. |
| 2 | `shared/`, then `server/`, then `client/`. In each, the folder's own `.lua` files in alphabetical order, then `vgui/`, then the other subfolders alphabetically, depth first. |
| 3 | The catch-all sweep. Every other `.lua` file in the addon folder, unless `autoload` is `false`. Here the filename prefix decides the realm. Files sort `sh_`, then `cl_`, then `sv_`, then unprefixed. |
| 4 | `factions/`, then `classes/`, then `items/`, then `entities/`. |
| 5 | `ADDON:OnLoaded()`. |
| 6 | Hook attachment, then `OnAddonLoaded`. |

Reserved names are skipped by the sweep at any depth: `shared`, `server`, `client`, `factions`, `classes`, `ranks`, `items`, `entities` and `boot.lua`. Only `.lua` files load, so a README or license can sit beside the code.

### Entities

The loader calls `marauth.util:LoadEntities` on `entities/`. It scans four subfolders.

| Path | Realm | Notes |
| --- | --- | --- |
| `entities/entities/<name>/` | server and client | A folder entity. The server runs `init.lua`, or `shared.lua` when there is no `init.lua`, and sends `cl_init.lua`. The client runs `cl_init.lua`, or `shared.lua` when there is no `cl_init.lua`. When the entry file exists, the loader does not run `shared.lua`, so the entry file has to load it. |
| `entities/entities/<name>.lua` | shared | A single-file SENT. Runs on both realms. |
| `entities/weapons/` | same rules as entities | SWEPs, as a folder or a single file. |
| `entities/tools/` | same rules as entities | Tools, registered into `gmod_tool`. |
| `entities/effects/<name>.lua` | client | Effects. The server never runs them. |

The class name for a folder is its name in lowercase, with `sh_`, `sv_` and `cl_` removed. A single file keeps its case and loses only the prefix.

### Factions, classes and items

Put `factions/`, `classes/` and `items/` at the addon root. The loader passes each folder to the same registry the schema uses, after the realm folders and the sweep have run. The id is the file name with `sh_`, `sv_` and `cl_` removed, so `factions/sh_drop_crew.lua` registers as `drop_crew`. The file format is on [Factions and Classes](02-factions-and-classes.md) and [Items](03-items.md).

### Single-file addons

| Topic | Folder addon | Single-file addon |
| --- | --- | --- |
| Location | `gamemode/addons/<name>/boot.lua` | `gamemode/addons/<name>.lua` |
| `uniqueID` | folder name | file name without the extension or realm prefix |
| Realm | the realm folders decide | the filename prefix decides |
| Where `ADDON` fields go | `boot.lua` | the file itself |
| `boot.lua` returns `false` | skips the addon | not applicable |
| Realm folders and catch-all sweep | yes | no |
| `factions/`, `classes/`, `items/`, `entities/` | yes | no |
| `OnLoaded` and hook attachment | yes | yes |
| `marauth.addon:Require` | works | does nothing |

### marauth.addon:Require

Signature: `marauth.addon:Require(name)`, realm shared. It runs a sibling file before its turn in the realm sweep. The name is the path inside the realm folder, without `.lua`, such as `"effects/hook"`. It returns a boolean.

| Case | Result |
| --- | --- |
| Called during the realm sweep, and the file exists in the current realm folder or in `shared/` | Runs that file. The realm folder is checked first. Each file runs once per load. Returns `true`. |
| Name not found in either place | Logs a warning. Returns `false`. |
| Name empty or not a string | Logs a warning. Returns `false`. |
| Called outside a realm folder, such as in the catch-all, a registry, a single-file addon or at runtime | Does nothing. Returns `true`. |

Use it only when a file needs another file to have run at load time, such as a function it calls while it loads.

## Full example

This schema and addon use most of the fields above. Rename the names to fit your own game. The faction file ends with `FACTION_CITIZEN = FACTION.index`, the same convention the skeleton uses, so the config line can name it.

Schema tree:

```text
mygame/
  mygame.txt
  gamemode/
    init.lua
    cl_init.lua
    addons/
      supply_drops/
    src/
      boot.lua
      config/
        sh_general.lua
        sv_general.lua
      factions/
        sh_citizen.lua
      items/
        sh_supply_ration.lua
      hooks/
        sv_hooks.lua
```

`mygame/mygame.txt`:

```text
"mygame"
{
    "base" "marauth"
    "title" "My Game"
    "author" "You"
    "category" "rp"
    "menusystem" "1"
}
```

`mygame/gamemode/init.lua`:

```lua
DeriveGamemode("marauth")

MARAUTH_CONFIG_DATABASE = MARAUTH_CONFIG_DATABASE or {}
MARAUTH_CONFIG_DATABASE.prefix = "marauth_mygame"
```

`mygame/gamemode/src/boot.lua`:

```lua
SCHEMA.name = "My Game"
SCHEMA.description = "A short line about the game."
SCHEMA.author = "You"
SCHEMA.version = "0.1.00"

-- Replace with your own collection ID, or delete these three lines while the schema uses stock content.
SCHEMA.workshopCollection = "1234567890"
SCHEMA.workshopRequireAll = false
SCHEMA.workshopKickMessage = "Subscribe to the content at %s, then reconnect."

marauth.mygame = marauth.mygame or {}
```

`mygame/gamemode/src/config/sh_general.lua`:

```lua
-- Config loads after the addons, so this replaces the default that supply_drops sets.
MARAUTH_CONFIG_SUPPLY_INTERVAL = 600

MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN
```

`mygame/gamemode/src/hooks/sv_hooks.lua`:

```lua
---@realm server
---@param client Player
---@param character table
function SCHEMA:OnCharacterLoadout(client, character)
    if ( !IsValid(client) ) then return end
    if ( client:HasItem("supply_ration") ) then return end

    client:GiveItem("supply_ration")
end
```

Addon tree:

```text
mygame/gamemode/addons/supply_drops/
  boot.lua
  shared/
    supply.lua
  server/
    hooks.lua
  client/
    hooks.lua
    vgui/
      drop_panel.lua
  entities/
    entities/
      marauth_supply_crate.lua
  factions/
    sh_drop_crew.lua
  items/
    sh_drop_beacon.lua
```

`supply_drops/boot.lua`:

```lua
local ADDON = ADDON

ADDON.name = "Supply Drops"
ADDON.description = "Scheduled supply drops that land crates in the world."
ADDON.author = "You"

function ADDON:OnLoaded()
    marauth.util:PrintSuccess("Supply drops are ready.")
end
```

`supply_drops/shared/supply.lua`:

```lua
marauth.supply = marauth.supply or {}

local supply = marauth.supply

MARAUTH_CONFIG_SUPPLY_INTERVAL = 900

--- Returns the seconds between two supply drops.
---@realm shared
---@return number seconds
function supply:GetInterval()
    return MARAUTH_CONFIG_SUPPLY_INTERVAL
end
```

`supply_drops/server/hooks.lua`:

```lua
local ADDON = ADDON

---@realm server
---@param client Player The player who spawned.
function ADDON:PlayerSpawn(client)
    if ( !IsValid(client) ) then return end

    client:Notify("The next supply drop is in " .. marauth.supply:GetInterval() .. " seconds.", MARAUTH_TYPE_NOTICE)
end
```

The panel, the crate entity, the faction and the item follow the rules above. The faction and item files use the formats on [Factions and Classes](02-factions-and-classes.md) and [Items](03-items.md).

## Related hooks

| Hook | Arguments | Fires |
| --- | --- | --- |
| `OnSchemaLoaded` | none | Once the schema has booted. It runs last, after `src/`, the factions, classes, items, addons and config have loaded and the `SCHEMA` functions are attached. |
| `OnAddonLoaded` | `addon` (the `ADDON` table) | After each addon finishes loading, on boot and on reload. |

Every function on `SCHEMA` and `ADDON` is also a hook listener. See the rules in [SCHEMA functions](#schema-functions) and [Methods](#methods).

## Notes

- Config loads after the addons. A `MARAUTH_CONFIG_*` value that an addon reads at file scope, or in `OnLoaded`, still has the framework default. Read it inside a function that runs later, such as a hook. An addon can set its own default at file scope, and the schema's config can then replace it.
- The framework's own addons (`marauth/gamemode/addons/`) load before the schema's `boot.lua` runs.
- The loader does not sort addons. They load in the order the engine lists them. A class that names a faction from another addon gets faction `0` and an error when that addon has not loaded yet. Schema factions always load before addons, so an addon can name them.
- Factions, classes and items always run as shared, whatever their prefix. The prefix only sets the id.
- Realm folders exist only in addons. In a schema's `src/`, a `shared/` folder is an ordinary folder and the filename prefix decides realm.
- Nothing loads a schema's `src/entities/`. The sweep runs those files as shared Lua. Put entities in an addon.
- Folders without a `boot.lua` are not addons, and the loader ignores them without a message. A folder or file whose name starts with `_` is skipped as deprecated.
- Renaming an addon folder changes its `uniqueID`, its hook names and its `marauth.addon:Get` key. Delete an old addon instead of renaming it.
- `boot.lua` runs as shared, so clients receive it. Keep secrets in `server/` files or in `config/sv_*.lua`.
- If a schema's `boot.lua` returns `false`, the schema boot stops after that file and logs an error.
- A listener calls the current function in the table, so editing a function replaces its body without re-attaching it. A listener whose function has been removed unhooks itself the first time it is called.
