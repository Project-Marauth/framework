# Creating a Schema

A schema is your game: a gamemode that derives from `marauth` and ships its own data (factions, classes, items and config) plus gameplay addons. The quickest start is to copy `marauth-skeleton`, which boots as it is, and rename it.

## Minimal anatomy

```text
marauth-myschema/
  marauth-myschema.txt        gamemode manifest
  gamemode/
    init.lua, cl_init.lua     DeriveGamemode("marauth")
    src/
      boot.lua                SCHEMA metadata and your namespace
      config/                 sh_general.lua, maps/<mapname>.lua
      factions/               one FACTION per file
      classes/                one CLASS per file
      items/                  one ITEM per file
      hooks/                  SCHEMA:Event methods
    addons/                   your gameplay addons
  content/materials/marauth-myschema/
```

`gamemode/init.lua` sets the database prefix on the server:

```lua
DeriveGamemode("marauth")

if ( SERVER ) then
    MARAUTH_CONFIG_DATABASE = MARAUTH_CONFIG_DATABASE or {}
    MARAUTH_CONFIG_DATABASE.prefix = "marauth_myschema"
end
```

The prefix isolates your data. It is added to every framework table name, so characters live in `marauth_myschema_characters`. Set it before anything touches the database, or your data shares tables with every other schema on the server.

## SCHEMA metadata

`gamemode/src/boot.lua`:

```lua
SCHEMA.name = "My Schema"
SCHEMA.description = "What this game is."
SCHEMA.author = "You"
SCHEMA.version = "0.1.00"

marauth.myschema = marauth.myschema or {}
```

Put everything your schema exposes on its own subtable, `marauth.myschema`. Never change framework tables such as `marauth.util` from schema code. Any function you define on `SCHEMA` becomes a hook, so `function SCHEMA:PlayerSpawn(client)` runs on spawn. The [Hooks](../hooks/index.md) reference lists when each one fires.

## Factions

One file per faction under `factions/`:

```lua
FACTION.name = "Citizen"
FACTION.description = "The default faction."
FACTION.color = Color(120, 180, 120)
FACTION.abbreviation = "CIT"

FACTION.models = {
    male = { Model("models/player/group01/male_01.mdl") },
    female = { Model("models/player/group01/female_01.mdl") },
}
```

Three optional flags trim the character creator for a faction:

| Flag | Effect |
| --- | --- |
| `FACTION.bGenderless = true` | Hides the gender choice. Only applies to a flat `models` list. |
| `FACTION.bNoGrooming = true` | Skips the Hair step. The character gets the first hair and beard style the model offers. It only hides the step: the server still accepts any style that is legal for the model. |
| `FACTION.bNoOutfit = true` | Skips the Clothing step. The character starts with no garments, and the server refuses any sent. |

Set the faction new characters start in with `MARAUTH_CONFIG_DEFAULT_FACTION`, in `config/sh_general.lua`. Spawn zones (`FACTION.spawns`), respawn and last-zone options are covered in [Framework Systems](08-framework-systems.md). First-person hands come from `player_manager` by default, and `FACTION.hands` or `CLASS.hands` override them. Call `client:RefreshHands()` after changing a model, skin or bodygroup by hand.

## Classes and items

Classes are sub-roles within a faction, one file per class under `classes/`.

An item's class comes from its filename, with any `sh_`, `sv_` or `cl_` prefix dropped. `sh_example_water.lua` registers `example_water`:

```lua
ITEM.name        = "Bottle of Water"
ITEM.description = "A plain bottle of water."
ITEM.category    = MARAUTH_ITEM_PROVISION
ITEM.model       = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.stackable   = true
```

Give it out with `client:GiveItem("example_water")`. The rest of the player API is in [Players, Characters and Inventories](05-players-characters-and-inventories.md).

## Per-map data

Anything map-specific belongs in `config/maps/<mapname>.lua`, which only loads on that map. Register it through framework APIs such as `marauth.introText:AddMapIntro(map, title, subtitle)`. Do not scatter `game.GetMap()` checks across addons.

## Rules of the road

- New gameplay goes in `gamemode/addons/<name>/`, not `gamemode/src/`. See [Addons and File Loading](03-addons-and-file-loading.md).
- Register data through framework APIs. Do not reach into `marauth.*` internals.
- Network with `net` on registered `marauth.*` strings, and persist only through `marauth.database` or `marauth.util:WriteJSON`. See [Networking and Persistence](04-networking-and-persistence.md).
- Ship content in your own folder, never in the framework's content tree.
