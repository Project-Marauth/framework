# Addons and File Loading

Gameplay lives in **addons**, not in the framework's `src/` tree. An addon is a folder under `gamemode/addons/` that `marauth.addon` finds and loads. Intros, notifications and custom mechanics all go here.

## Two layouts

A **folder addon** is the normal case. It is a directory with a `boot.lua` and realm folders:

```text
addons/zones/
  boot.lua          name, description, author
  shared/           both realms, loads first
    zone.lua
  server/           server only
    hooks.lua
  client/           sent to clients and run there
    hooks.lua
    vgui/           panels and drawing kits
  entities/
    entities/       SENTs
    weapons/        SWEPs
    tools/          tools
    effects/        effects
```

A **single-file addon** is one `.lua` file directly under `addons/`. It fills the `ADDON` table and registers itself. Use it only for tiny features.

The addon's folder name becomes its unique id, so name it well. A folder or file starting with `_` is skipped as deprecated. Prefer deleting old addons over renaming them.

## Realm comes from the folder

Inside an addon, the `shared/`, `server/` and `client/` folders decide the realm of everything beneath them. Files there carry no prefix. A client never runs `server/` files.

Outside an addon (the framework's `src/`, a schema's `src/`, loose files), the filename prefix decides:

| Prefix | Realm |
| --- | --- |
| `sh_` or no prefix | shared, runs on both realms |
| `cl_` | client, sent to clients and run there |
| `sv_` | server only |

## Load order

For each addon, the loader runs:

1. `boot.lua`, as shared. Returning `false` here skips the whole addon.
2. `shared/`, then `server/`, then `client/`. Inside each, the folder's own files run alphabetically, then `vgui/`, then the other subfolders.
3. Anything else beside the realm folders, unless `ADDON.autoload = false`.
4. Factions, classes, items and entities, then `ADDON:OnLoaded()` and hook attachment.

Alphabetical order is arbitrary on purpose. A file that needs a sibling to run first says so on its first line:

```lua
marauth.addon:Require("zone")
```

`Require` runs that file now if it has not run yet. Use it only for load-time needs, such as calling a function while the file runs.

## boot.lua

```lua
ADDON.name = "Zones"
ADDON.description = "What it does."
ADDON.author = "You"
```

The loader fills in `ADDON.uniqueID`, `ADDON.scope` (`"framework"` or `"schema"`) and `ADDON.folder`. For a missing DLL or companion addon, return `false` from `boot.lua` rather than guarding every file.

## Hooks for free

Any function member of `ADDON` becomes a hook listener:

```lua
function ADDON:PlayerSpawn(client)
    self:GiveStarterKit(client)
end
```

This registers `marauth_addon_hook_<uniqueID>_PlayerSpawn`. Keep real logic in named methods. Helpers must not live on `ADDON`, or they are registered as hooks too.

## Entities and files

The loader registers every class in `entities/` for you. A class is either one file or a folder with `init.lua`, `cl_init.lua` and `shared.lua`.

Outside the addon loader, load files through `marauth.util:Include(path, realm)`, never through `include` or `AddCSLuaFile`:

```lua
marauth.util:Include("marauth-myschema/gamemode/src/core/sh_colors.lua")
```

`marauth.util:IncludeDirectory(directory, fromLua, toSkip)` walks a folder depth first, with `toSkip` keyed by exact name. Each include is wrapped in `pcall`, so one broken file logs a warning and the boot carries on. See [marauth.util](../libraries/marauth/util.md) for signatures.

## Querying addons

`marauth.addon:Get(name)` returns one addon table (or nil and an error log), `:GetAll()` returns every addon keyed by unique id, `:GetByScope(scope)` filters by scope, and `:IsLoaded(name)` returns a boolean.

## Checklist

1. Create `gamemode/addons/<name>/boot.lua` with `ADDON.name`, `.description` and `.author`. Return `false` if a dependency is missing.
2. Shared code goes in `shared/`, server code in `server/`, client code in `client/` (panels in `client/vgui/`). Handlers are `ADDON:EventName` methods, usually in a `hooks.lua` per realm.
3. Register items, factions, classes and entities through their folders, and data through framework APIs. Do not write into `marauth.*` tables from addon code.
4. Register network strings in `server/network_strings.lua` ([Networking and Persistence](04-networking-and-persistence.md)) and log through `marauth.util:Print*` ([Code Style and Logging](07-code-style-and-logging.md)).
5. Never put gameplay in the framework's `src/` tree. For a schema's own setup, see [Creating a Schema](02-creating-a-schema.md).
