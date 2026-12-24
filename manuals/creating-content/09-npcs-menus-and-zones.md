# NPCs, Entity Menu Actions and Zones

This page covers four registries. NPC templates and records live in `marauth.npc` (the `npcs` addon). Entity menu actions live in `marauth.entityMenu` (the `entity_menu` addon). Zones and their effect handlers live in `marauth.zone` and `marauth.zone.effects` (the `zones` addon). Fall damage regions live in `marauth.falldamage` (framework service, see [falldamage.md](../../libraries/marauth/falldamage.md)).

Templates are declared with `marauth.npc:Define` from a schema's `config/` folder. Type plugins and entity actions are registered with function calls from an addon's `shared/` folder. Regions are registered with `marauth.falldamage:RegisterRegion` from a shared file. Zones are not written in code. Staff place them in Build Mode and the builder saves them. Put every registration in a shared file (`shared/` in an addon, or an `sh_` file in a schema), because the client needs the same definitions to draw menus, nameplates and the right UI.

For addon structure, see [03-addons-and-file-loading.md](../03-addons-and-file-loading.md). For the schema layout, see [02-creating-a-schema.md](../02-creating-a-schema.md).

## Minimal example

```lua
-- gamemode/src/config/sh_npc_definitions.lua
marauth.npc:Define("name_changer", {
    type = "custom",
    name = "Civic Populace",
    description = "City Console",
    model = "models/props_combine/breenconsole.mdl",
    data = {
        onUse = function(client, entity, record)
            client:Notify("The name changer is not open yet.")
        end,
    },
})
```

Once this file loads, the template appears in the spawnmenu under **Marauth NPCs**. Spawnmenu entries are admin only. Spawning one places a record at your crosshair.

## marauth.npc:Define(defKey, definition)

`Define` stores a reusable template under `defKey` and registers a spawnmenu entry for it. A template holds every field that stays the same across spawns. It does not hold `pos` or `ang`. Calling `Define` again with the same key replaces the template in place.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `type` | string | required | Type plugin id: `class_picker`, `dialogue`, `vendor`, `dispenser` or `custom`. Checked when a record is registered, not when the template is defined. |
| `name` | string | type `getDisplayName`, then the `defKey` | Name on the nameplate and in the spawnmenu. |
| `description` | string | type `getDisplayDescription`, then `""` | Nameplate subtitle. An empty string overrides the type fallback. |
| `color` | Color | type `getDisplayColor`, then type `defaultColor`, then `MARAUTH_COLOR_WHITE` | Accent color on the nameplate. |
| `model` | string | type `getDisplayModel`, then type `defaultModel`, then `models/humans/group01/male_07.mdl` | World model. |
| `icon` | string or IMaterial | type `icon`, then `marauth/icons/businessman.png` | Nameplate icon. Legacy PNG names resolve through `marauth.npc:GetIconPath`. |
| `spawnIcon` | string or IMaterial | falls back to `icon` | Spawnmenu icon only. Checked before `icon`. |
| `phrase` | string or function | type `buildPhrase`, then `"Talk to <name>"` | The +use prompt. A function receives `(record, entity)`. Extra return values go to `string.format`. |
| `skin` | number | none | Skin, applied when the entity spawns. |
| `bodygroups` | table | none | Bodygroup values keyed by index, applied when the entity spawns. |
| `submaterials` | table | none | Submaterial paths keyed by index, applied when the entity spawns. |
| `material` | string | none | Material override, applied when the entity spawns. |
| `scale` | number | none | Model scale, applied when the entity spawns. |
| `bLocked` | boolean | `false` | A locked NPC stays in the world and refuses every use and action. |
| `lockedReason` | string | `"<name> is offline."` | Sentence shown when someone uses a locked NPC. |
| `data` | table | `{}` | Options for the type plugin. Read on both realms from the shared file. Functions in `data` do not replicate, so the client uses its own copy. |

Appearance fields are applied by `marauth.builder:ApplyAppearance` when the entity is bound to its record.

## marauth.npc:Register(id, data)

`Register` stores a world record. It takes every `Define` field, plus the fields below. It returns the record, or `nil` when the id is empty, `data` is not a table, `type` is missing or unknown, or the type's `validate` returns `false`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | required (argument) | Unique record id, such as `cp.enlistment.north`. Registering the same id again replaces the record in place. |
| `pos` | Vector | none | Required to spawn. A record without a position stays registered but does not spawn. |
| `ang` | Angle | `angle_zero` | Facing. |
| `defKey` | string | none | Template this record came from. `Spawn` sets it. |

Placing and reading records:

| Call | Realm | Description |
| --- | --- | --- |
| `marauth.npc:Spawn(id, defKey, pos, ang, overrides)` | shared | Copies a template into a record at `pos` and returns the record. `overrides` replace fields, and `data` merges into the template's `data`. This stores the record only. |
| `marauth.npc:SpawnRecord(record)` | server | Creates the `marauth_npc` entity for one record, then runs the type's `onSpawn`. Returns the entity or `nil`. |
| `marauth.npc:Get(id)`, `marauth.npc:GetAll()` | shared | One record, or every record in registration order. |
| `marauth.npc:GetDefinition(defKey)` | shared | One template. |
| `marauth.npc:FindEntity(id)` | shared | The live `marauth_npc` entity bound to a record id, or `nil`. |
| `marauth.npc:Remove(id)` | shared | Forgets a record and fires `OnNpcRemoved`. It does not despawn the entity. |
| `marauth.npc:Undefine(defKey)` | shared | Removes a template and its spawnmenu entry. Records already spawned from it are untouched. |
| `marauth.npc:RespawnAll()` | server | Restores the World Editor placements through `marauth.builder:Restore`. |

Example of a placement with overrides. The coordinates are placeholders.

```lua
marauth.npc:Spawn("cp.enlistment.north", "cp_enlistment", Vector(-512, 96, 0), Angle(0, 90, 0), {
    bLocked = true,
    lockedReason = "The enlistment console is offline until the next intake.",
})
```

## marauth.npc:RegisterType(id, definition)

A type plugin decides what a record does. The `npcs` addon registers five types. `RegisterType` with an existing id replaces that type and keeps its order. Register types from a shared file, because the client runs the open and display callbacks.

| Field | Realm | Description |
| --- | --- | --- |
| `label` | shared | Debug label. Also the nameplate subtitle when a record has no description. Defaults to the id. |
| `validate(record)` | shared | Return `false, reason` to refuse a record. Called by `Register` and when the World Editor places one. |
| `buildPhrase(record, entity)` | shared | Returns the +use prompt when the record has no `phrase`. |
| `getDisplayName(record)` | shared | Name fallback when the record has no `name`. Errors are caught. |
| `getDisplayDescription(record)` | shared | Description fallback. |
| `getDisplayColor(record)` | shared | Color fallback. Returns a Color. |
| `getDisplayModel(record)` | shared | Model fallback. Returns a path. |
| `defaultModel` | shared | Model used after `getDisplayModel`. |
| `defaultColor` | shared | Color used after `getDisplayColor`. |
| `icon` | shared | Icon used after the record and template icons. |
| `onSpawn(entity, record)` | server | Runs after the entity spawns and its record is bound. Use it to restore state. |
| `onUse(client, entity, record)` | server | Runs on +use after the range check (160 units) and the lock check. Without it, the server calls `marauth.npc:OpenClient`, which runs the type's `onOpen`. |
| `onOpen(entity, record, payload)` | client | Builds the UI. `payload` is the third argument of `marauth.npc:OpenClient`. |
| `onAction(client, entity, record, actionId, ...)` | server | Handles `marauth.npc:RequestAction(entity, actionId, ...)`. Runs after the range check, the lock check and `CanPlayerInteractNPC`. |

Use-range and action flow, from `npcs/server/npc.lua` and `npcs/shared/npc.lua`:

1. +use reaches `HandleUse`. The player must be within 160 units.
2. A locked record refuses the use and sends `lockedReason`.
3. The type's `onUse` runs, or `OpenClient` opens the UI.
4. Client actions reach `handleAction`. It checks the entity, range, action id, lock and then `CanPlayerInteractNPC`, and only then calls `onAction`.

### Class picker (class_picker)

The original faction NPC. Players pick a class and the server checks the change before it commits. Source: `npcs/shared/npc_class_picker.lua`.

| `data` field | Type | Required | Description |
| --- | --- | --- | --- |
| `faction` | string | yes | Faction id whose classes this NPC lists. Empty or missing values fail validation. |

Requirements are rows the menu draws and the server enforces. Register them with `marauth.npc.classPicker:RegisterRequirement(id, definition)`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `label` | string | the id | Row label. |
| `icon` | IMaterial | none | Optional 16 by 16 icon. |
| `factions` | string, number or table | every faction | Limits the row to these faction ids or indexes. |
| `classes` | string, number or table | every class | Limits the row to these class ids or indexes. |
| `evaluate(client, character, class)` | function | required | Returns `current, max, bPassed`. A `nil` current hides the row for that class. `bPassed == false` denies the change. Runs in the menu and again on JOIN. |
| `grant(client, character, class, granter)` | function | none | Server. Meets the row outright for `/passclassrequirements`. |
| `bAdvisory` | boolean | `false` | Shown to the player but never denies a change. |

Actions are buttons at the foot of the picker. Register them with `marauth.npc.classPicker:RegisterAction(id, definition)`. The JOIN button is always present.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `label` | string | the id | Button caption. |
| `shouldShow(client, character, class)` | function | always shown | Returns `true` to show the button. |
| `doClick(npc, class)` | function | required | Client click handler. Send the work with `marauth.npc:RequestAction`. |

Classes opt into the quiz requirement by setting `CLASS.quizID`. Requirements and whitelists are covered in [08-progression-and-access.md](08-progression-and-access.md).

Example from hl2rp, `marauth-hl2rp/gamemode/src/config/sh_general.lua`, trimmed:

```lua
marauth.npc.classPicker:RegisterRequirement("factionLevel", {
    label = "Faction Level",
    evaluate = function(client, character, class)
        if ( class.factionLevel == nil ) then return end

        local required = math.max(0, tonumber(class.factionLevel) or 0)
        if ( !istable(character) ) then return 0, required, false end

        local current = character:GetFactionLevel(class.faction)

        return current, required, current >= required
    end,
})
```

### Dialogue (dialogue)

A flat list of buttons. Picking one runs that choice's `onPick` on the server. There is no branching. Branch by sending your own net message from `onPick`. Source: `npcs/shared/npc_dialogue.lua`. No hl2rp NPC uses this type yet.

| `data` field | Type | Required | Description |
| --- | --- | --- | --- |
| `choices` | list of tables | yes, non-empty | One button per entry. |
| `choices[i].text` | string | yes | Button caption. |
| `choices[i].canDo(client, entity)` | function | no | Hides the button when it returns `false`, and makes the server refuse the pick. |
| `choices[i].onPick(client, entity)` | function | yes | Server. Runs after `canDo` passes. Errors are caught and reported to the player. |

Example:

```lua
marauth.npc:Define("archive_clerk", {
    type = "dialogue",
    name = "Records Clerk",
    description = "Archive Terminal",
    data = {
        choices = {
            {
                text = "Request my file",
                canDo = function(client, entity)
                    return client:IsCivilian()
                end,
                onPick = function(client, entity)
                    client:Notify("Your file is being retrieved.")
                end,
            },
        },
    },
})
```

The client calls `canDo(client)` with only the local player. The server calls `canDo(client, entity)`. Write `canDo` so it works when `entity` is missing.

### Vendor (vendor)

A stub. The panel lists the NPC's items. Every purchase is refused with "The vendor isn't open for business yet." Source: `npcs/shared/npc_vendor.lua`.

| `data` field | Type | Required | Description |
| --- | --- | --- | --- |
| `items` | list of item ids | no | Item ids the panel lists. If set, it must be a table. |

### Dispenser (dispenser)

A single-charge locker. +use hands out one equipment item from the NPC, or takes it back when the same item is already worn. The item never enters the backpack. Source: `npcs/shared/npc_dispenser.lua`.

| `data` field | Type | Default | Description |
| --- | --- | --- | --- |
| `item` | string | required | Item class id, given with `GiveItemEquipped`. |
| `slot` | string | required | Equipment slot key: `primary`, `secondary`, `tertiary`, `armor` or `misc`. hl2rp uses `MARAUTH_EQUIPMENT_ARMOR`, which is `"armor"`. |
| `factions` | list | required, non-empty | Faction ids or indexes allowed to take the item. Both forms match. |
| `lockedMaterial` | string | `"models/wireframe"` | Material shown while the locker is empty. |

How the locker behaves:

- The row given out carries `data.sourceNpc`, so the server knows which locker to refill.
- The locker locks when it hands out an item. A player can return the suit at any dispenser with the same item and slot. The locker that issued the suit unlocks, even when the return happens elsewhere. The suit also comes off when the player dies, disconnects, or has their inventory wiped.
- On spawn, the locker locks if any online player still wears a suit stamped with its id. This survives `RespawnAll`.
- Wrong faction, an empty locker, or a player out of range gets a message and no change.

### Custom (custom)

An escape hatch. The record's own `data` callbacks drive behavior. Source: `npcs/shared/npc_custom.lua`. hl2rp uses it for stubs such as `citizen_name_changer` in `marauth-hl2rp/gamemode/src/config/sh_npc_definitions.lua`.

| `data` field | Realm | Description |
| --- | --- | --- |
| `onUse(client, entity, record)` | server | Runs on +use. When `onOpen` is also set, the menu opens afterward. |
| `onOpen(entity, record)` | client | Runs when the menu opens. Without `onUse`, +use opens it straight away. |
| `onAction(client, entity, record, actionId, ...)` | server | Handles `RequestAction`. Without it, every action is refused. |

Errors in these callbacks are caught and printed as warnings.

## marauth.entityMenu:RegisterAction(id, definition)

An entity action adds a row to the Use menu. Registering one from a shared file makes the framework offer it on every entity that passes its checks. The id is a string of 1 to 64 characters. `Supports`, `CanRun` and `OnRun` are required. `modifier`, when set, must be a number. Violations fail with `assert`. Source: `entity_menu/shared/entity_menu.lua` and `entity_menu/shared/actions.lua`.

| Field | Realm | Type | Default | Description |
| --- | --- | --- | --- | --- |
| `Label` | server | string or function `(client, target)` | the id | Row caption. A function runs on the server when the menu opens. |
| `description` | server, sent | string | none | Hover text. Sent to the client. |
| `order` | server | number | `50` | Sort order, ascending. Ties sort by id. |
| `Supports(client, target)` | server | boolean | required | Entity-level opt in. A `true` reserves plain Use on the target (`PlayerUse` returns `false`) and makes the target a menu target. |
| `CanRun(client, target, input)` | server | boolean | required | Per-action permission. Called with `input` as `nil` when the menu opens, and again with the submitted value on execute. |
| `OnRun(client, target, input, context)` | server | none | required | Does the work. Runs under `pcall`. An error shows "Action failed" to the player. |
| `GetData(client, target)` | server, sent | any | none | Choices sent to the client as `choice.data`. Runs only after `CanRun` passes. |
| `BuildInput(panel, choice)` | client | function | none | Replaces the direct submit with a panel. Call `panel:ShowChoices(choice, body)` or `panel:ShowAmount(choice, options)`. |
| `modifier` | server | `IN_*` number | none | Offers the action only while that key is held as Use is pressed. The target's plain Use is left alone otherwise. |

`context` passed to `OnRun` holds `token`, `target`, `character`, `targetCharacter`, `expires`, `allowed` and `bEntityMenu`. Use `marauth.entityMenu:Result(client, title, text, context.token)` to show a result. Use `marauth.entityMenu:Capture(client, target)` and `marauth.entityMenu:IsCurrent(client, captured)` when `OnRun` starts asynchronous work.

### How the menu decides what to show

1. A Use press starts a hold on the entity under the crosshair, or the one the aim passes (`marauth.util:GetAimedEntity`). The target must be within 128 units (`MARAUTH_ENTITY_MENU_REACH`) with a clear line of sight.
2. The server asks each action's `Supports`, skipping actions whose `modifier` is not held. Any `true` makes the target a menu target. The `holdTime` option (0 to 1 second) can delay opening.
3. The server calls `CanPlayerOpenEntityMenu(client, target)`. A `false` keeps the menu shut. Then it calls `CanRun(client, target)` for every supported action and sends only the rows that pass.
4. A row click sends the session token, the action id and an optional input. The server consumes the session, checks reach and both character identities, calls `Supports` and `CanRun(client, target, input)`, then `OnRun`. A session lasts 60 seconds.

### Client and server split

| Callback or field | Runs on | Notes |
| --- | --- | --- |
| `Supports`, `CanRun`, `OnRun`, `GetData`, function `Label` | server | Treat `input` as hostile. Validate type and range in `CanRun`. |
| `BuildInput` | client | Receives the panel and the choice that the server sent. |
| `description`, `order`, string `Label` | server, sent to client | Only the projected choice reaches the client. |

### Amount and choice input

`BuildInput` is client code. It opens a panel and submits a value. The server never trusts that value.

`panel:ShowAmount(choice, options)` shows a numeric entry. The client accepts only whole numbers from `minimum` to `maximum`, then asks for confirmation and submits `choice.id` with the number.

| `options` field | Default | Description |
| --- | --- | --- |
| `body` | `"Transfer credits to <title>"` | Heading above the entry. |
| `placeholder` | `"Amount"` | Placeholder text while the entry is empty. |
| `default` | none | Pre-filled value. |
| `minimum` | `1` | Smallest whole amount Continue accepts. |
| `maximum` | `2147483647` | Largest amount Continue accepts. |
| `confirm(amount)` | `"Send <amount> to <title>?"` | Returns the confirmation question. |
| `confirmLabel` | "Confirm transfer" | Caption of the submit button. |

`panel:ShowChoices(choice, body)` lists the entries in `choice.data`, each a table with `id` and `label`, and submits the picked `id`.

The framework's **Transfer credits** action passes the amount to `marauth.currency:Transfer`, which refuses anything that is not a whole number from 1 to 2147483647. Your `CanRun` must do the same check before `OnRun` runs.

## Zones

### marauth.zone:Register (do not use)

`marauth.zone:Register(id, source)` does not place a zone. It keeps a copy in `marauth.zone.legacy`, and nothing reads that table. Do not call it from a schema.

### Authoring zones

Staff with the zone editing privilege place zones in Build Mode. The builder saves each zone to the layout, and the zones addon rebuilds its caches when the layout changes.

Code can also create, change and delete zones, but only for a player in Build Mode who has the zone editing privilege. The server refuses other callers.

| Call | Realm | Description |
| --- | --- | --- |
| `marauth.zone:Add(client, spec)` | server | Validates `spec`, runs `CanPlayerCreateZone`, commits it, then runs `OnZoneCreated`. Returns the new id or `nil` and a reason. |
| `marauth.zone:Update(client, identifier, spec)` | server | Replaces a zone. It keeps the id, owner, group and `enabled` flag. `layer` comes from `spec` when set. Runs `CanPlayerUpdateZone` and `OnZoneUpdated`. |
| `marauth.zone:Remove(client, identifier)` | server | Deletes a zone. Runs `CanPlayerDeleteZone` and `OnZoneDeleted`. |

Bundled defaults come from `gamemode/build_seeds/<map>.json`. Older `zones.v1` files and the seed's `legacyZones` table go through `marauth.zone:ImportLegacy`. That function turns each old `volumes` entry into a box record. It copies `altName`, `description`, `category`, `threat`, `color`, `faction`, `parent`, `effects` and `phoneSignal` into `data`.

### Zone record fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | assigned | Record id, `zone.<n>` when created. Layout records are keyed by it. |
| `name` | string | required | 1 to 96 characters. The display name, used when there is no `altName`. |
| `type` | string | required | `box`, `sphere`, `pvs` or `trace`, or a type added with `RegisterType` that also appears in `marauth.zone.editor.types`. |
| `priority` | number | `0` in Build Mode | From -999999 to 999999. The higher value wins when zones overlap. |
| `enabled` | boolean | `true` | `false` removes the zone from every check. |
| `layer` | string | `"base"` | Event layer. A zone on a disabled layer is inactive. |
| `flags` | table | `{}` | Booleans and values for gameplay checks. `flags.safezone = true` adds the `safezone` effect. |
| `data` | table | `{}` | Authored data. See the next table. |
| `mins`, `maxs` | Vector | required for `box` | Two corners. The editor normalizes them so `mins` is the lower corner. |
| `center`, `radius` | Vector, number | required for `sphere` | Center, and a radius above 0. |
| `origin`, `radius` | Vector, number | `origin` required for `pvs` and `trace` | Origin. `radius` is optional. Without it, a visibility zone has no distance cutoff. |
| `owner` | string | `"shared"` on load | SteamID64 of the author. |

### data keys

Every key in `data` is copied onto the logical zone with the same name. The framework then sets `name`, `type`, `priority`, `flags`, `data`, `effects`, `threat`, `color` and `category` itself. A `data.name` therefore has no effect.

| Key | Type | Read by | Description |
| --- | --- | --- | --- |
| `altName` | string | hl2rp HUD, waypoints, surveillance, reclamation | Designation shown instead of `name`. hl2rp seeds use this for sector names such as "Condemned Zone 1". |
| `description` | string | nothing in the framework | Copied to the logical zone. |
| `category` | list of strings | `marauth.zone:GetByCategory` | Groups zones for lookups. |
| `threat` | string | nothing in the framework | `safe`, `neutral`, `hostile` or `restricted`. Defaults to `neutral` on the logical zone. |
| `color` | Color | zone title label | Title color. Defaults to `MARAUTH_COLOR_WHITE`. |
| `faction` | string | nothing in the framework | Copied to the logical zone. |
| `parent` | string | `marauth.zone:PlayerInZone` | Logical id of a parent zone. A player inside a child counts as inside the parent. |
| `phoneSignal` | number | `marauth-bmrp` phone addon | Signal strength on this zone, clamped to the phone's signal range. |
| `effects` | list of tables | effect runner | Entries of the form `{ id = "name", ... }`. An entry with an unregistered id does nothing. |
| `restricted`, `radiation`, `ambience`, `screen`, `hook`, `falldamage` | table | the matching effect | Shorthand for an effect. Each table becomes an effect entry with the same id. See the next table. |

### Effect parameters

These effects are built into the zones addon. A zone turns on an effect by writing its parameter table into `data`, or by listing it in `data.effects`.

| Effect | Declared as | Parameters | Behavior |
| --- | --- | --- | --- |
| `restricted` | `data.restricted = { factions = { ... } }` | `factions`: list of faction ids | On enter, sets `zone.restricted` when the player's faction is not in the list. On exit, clears it. Fires `OnZoneRestrictedEntry`. Entries may be faction ids (what Build Mode stores) or faction indices. |
| `radiation` | `data.radiation = { damage = n }` | `damage`: number, default `1` | Server. Every 1.0 second inside, deals `damage` and fires `OnZoneRadiationTick`. |
| `ambience` | `data.ambience = { style = "...", stage = "..." }` | `style`: string, required. `stage`: optional string | On enter, calls `SetAmbienceOverride(style, stage)`. On exit, calls `ClearAmbienceOverride`. The hl2rp ambience addon defines both methods. |
| `screen` | `data.screen = { tint = Color }` | `tint`: Color or `{ r, g, b, a }` | Stores the tint on enter and draws a full screen wash. Alpha defaults to `80`. Cleared on exit. |
| `hook` | `data.hook = { enter = "Name", exit = "Name" }` | hook names as strings | Server. Runs `hook.Run(enter, client, zone)` on enter and `hook.Run(exit, client, zone)` on exit. |
| `falldamage` | `data.falldamage = { scale = n }` | `scale`: number from 0, default `1` | Fall damage scale for landings inside. See the fall damage section. |
| `safezone` | `flags.safezone = true` | none | Occupants take no damage except from themselves. They cannot switch to or pick up a weapon outside a short whitelist. |

Example zone data. `altName` and `threat` follow the hl2rp seed `rp_city24_v4_resilience.json`. The rest is illustrative:

```lua
data = {
    altName = "Condemned Zone 1",
    threat = "hostile",
    category = { "condemned" },
    falldamage = { scale = 0 },
}
```

### marauth.zone:RegisterType(typeName, implementation)

A geometry type decides where a zone is. The zones addon registers `box`, `sphere`, `pvs` and `trace`. hl2rp registers none of its own. The implementation fields are:

| Field | Type | Description |
| --- | --- | --- |
| `Validate(spec)` | function, returns `bool, reason` | Required. Runs on every save and load of a zone of this type. |
| `shape` | string | Optional. `"box"` or `"sphere"` lets the lookup test the stored numbers directly. Other types use `Contains`. |
| `Contains(spec, pos)` | function, returns boolean | Physical membership. Needed for any type that should count a point as inside. |
| `Weight(spec, pos, entity)` | function, returns 0 to 1 | Visibility weight. A type with `Weight` is also a visible zone, and fires `OnZoneSeen`. A weight of 0 means not seen. |

Build Mode only places types listed in `marauth.zone.editor.types`, each with a `label`, `summary` and `radius` flag. Code can still create a zone of an unlisted type through `marauth.zone:Add`, but Build Mode refuses to edit it.

### marauth.zone.effects:Register(id, handler)

An effect handler runs when a zone with a matching effect entry changes state for a player. The handler table can have these keys. The effect runner passes the effect entry as `params`.

| Key | Arguments | Description |
| --- | --- | --- |
| `OnEnter` | `(client, zone, params)` | Player becomes dominant in the zone. |
| `OnExit` | `(client, zone, params)` | Player leaves the dominant zone. |
| `OnStay` | `(client, zone, params, dt)` | Each tick while inside. `dt` is the seconds since entering. |
| `interval` | number | Seconds between `OnStay` calls for each player. Set on the handler, not on the entry. |

Effects run on the server only. Handlers that need client state, such as the screen tint, set a sync var and read it on the client. A `pvs` or `trace` zone can become dominant too, when no physical zone covers the player, so its effects run the same way.

Example, in the style of the framework's `effects/sh_hook.lua` and `effects/sh_radiation.lua`:

```lua
marauth.zone.effects:Register("alarm_pulse", {
    interval = 2,
    OnEnter = function(client, zone, params)
        if ( !SERVER ) then return end

        client:SetSyncVar("zone.alarm", true)
    end,
    OnStay = function(client, zone, params, dt)
        if ( !SERVER ) then return end

        hook.Run("OnZoneAlarmPulse", client, zone, params)
    end,
    OnExit = function(client, zone, params)
        if ( !SERVER ) then return end

        client:SetSyncVar("zone.alarm", false)
    end,
})
```

Declare it on a zone with `data.effects = { { id = "alarm_pulse" } }`.

### Reading zones

| Call | Realm | Description |
| --- | --- | --- |
| `marauth.zone:GetAtPosition(pos)` | shared | Highest priority logical zone at a point, or `nil`. |
| `marauth.zone:GetAllAtPosition(pos)` | shared | Every logical zone containing the point. Linked boxes count once. |
| `marauth.zone:GetPlayerZone(client)` | shared | The player's dominant zone. The client knows only the local player. |
| `marauth.zone:GetPlayerZoneID(client)` | shared | The same zone's id, or `""`. |
| `marauth.zone:PlayerInZone(client, id)` | shared | Membership by id, following `parent` chains. |
| `marauth.zone:Get(identifier)` | shared | A record by record id, logical id or unique name. |
| `marauth.zone:GetAll()`, `marauth.zone:GetByCategory(category)` | shared | Logical zones. |

## marauth.falldamage:RegisterRegion(id, data)

A region scales fall damage inside a box. It is a shared function call, so register it from a shared file. Regions are not saved. Register them from config on every boot. Source: `src/services/falldamage/sh_falldamage.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | required (argument) | Unique region id. Registering the same id again replaces the region. |
| `mins`, `maxs` | Vector | required | Opposite corners. Ordered automatically. |
| `scale` | number, 0 or more | `1` | Multiplier for landings inside. `0` is safe, `1` is normal even when fall damage is off server-wide, and above `1` hurts more. A negative value is refused. |
| `priority` | number | `0` | The highest priority rule wins outright. |
| `map` | string or list of strings | every map | Map names, matched case-insensitively against `game.GetMap()`. |

Rules are sorted by priority. On a tie, a region beats a zone rule, and an earlier rule beats a later one. A landing with no matching rule scales by `1` when `MARAUTH_CONFIG_FALLDAMAGE_ENABLED` is on, and by `0` when it is off.

Other calls: `marauth.falldamage:RemoveRegion(id)`, `marauth.falldamage:GetRegion(id)` and `marauth.falldamage:GetRegionsAt(pos)`.

Zones can do the same job without code. Set `data.falldamage = { scale = n }` on a zone in Build Mode. The zones addon feeds that into the same rule list, using the zone's priority.

No schema registers a region yet, so this example is illustrative. The coordinates are placeholders.

```lua
-- gamemode/src/config/sh_fall_regions.lua
marauth.falldamage:RegisterRegion("industrial.canal_padding", {
    mins = Vector(-1024, 512, -128),
    maxs = Vector(-256, 1024, 384),
    scale = 0.5,
    priority = 10,
    map = { "rp_city24_v4_resilience", "rp_city24_v3" },
})
```

## Full example

### NPC template and placement

Adapted from the hl2rp `cp_enlistment` template in `marauth-hl2rp/gamemode/src/config/sh_npc_definitions.lua`, with the remaining fields filled in.

```lua
-- gamemode/src/config/sh_npc_definitions.lua
marauth.npc:Define("cp_enlistment", {
    type = "class_picker",
    name = "Civil Protection",
    description = "Enlistment Console",
    color = MARAUTH_COLOR_FACTION_CP,
    model = "models/props_combine/breenconsole.mdl",
    icon = "marauth-hl2rp/icons/128/cp.png",
    spawnIcon = "marauth-hl2rp/icons/128/cp.png",
    phrase = "Enlist with Civil Protection",
    skin = 0,
    scale = 1,
    data = { faction = "cp" },
})
```

`Spawn` stores a record and nothing more. The entity appears only when the builder spawns a World Editor placement, or when server code calls `marauth.npc:SpawnRecord`. The line below registers a record with an override. Place the console in the World Editor to get its entity.

```lua
-- gamemode/src/config/maps/rp_city24_v4_resilience.lua
marauth.npc:Spawn("cp.enlistment.north", "cp_enlistment", Vector(-512, 96, 0), Angle(0, 90, 0), {
    bLocked = true,
    lockedReason = "The enlistment console is offline until the next intake.",
})
```

### Entity menu action

Adapted from the hl2rp `combine.reward` action in `marauth-hl2rp/gamemode/addons/combine/shared/reward.lua`. The choices come from `GetData`, the server checks the picked id in `CanRun`, and the client builds the choice panel with `BuildInput`.

```lua
-- gamemode/addons/civic_reward/shared/reward.lua
local REWARD_CHOICES = {
    { id = "points", label = "Civic points" },
    { id = "credits", label = "Credits" },
}

marauth.entityMenu:RegisterAction("civic.reward", {
    Label = "Reward citizen",
    description = "Commend a citizen with points or credits",
    order = 30,
    Supports = function(client, target)
        return target:IsPlayer() and target:IsCivilian()
    end,
    CanRun = function(client, target, input)
        if ( !client:IsCP() or !target:IsCivilian() or !istable(target:GetCharacter()) ) then return false end
        if ( input == nil ) then return true end

        for i = 1, #REWARD_CHOICES do
            if ( REWARD_CHOICES[i].id == input ) then return true end
        end

        return false
    end,
    GetData = function(client)
        return REWARD_CHOICES
    end,
    OnRun = function(client, target, input, session)
        local character = target:GetCharacter()

        if ( input == "points" ) then
            character:GivePoints("loyalty", 5)
        elseif ( input == "credits" ) then
            character:GiveCurrency(25, "default", "civic reward")
        end

        marauth.entityMenu:Result(client, "Reward issued", target:GetDisplayName(client) .. " was commended.", session.token)
    end,
    BuildInput = function(panel, choice)
        panel:ShowChoices(choice, "Reward " .. panel.title)
    end,
})
```

A modifier key action, trimmed from hl2rp `breach.kick` in `marauth-hl2rp/gamemode/addons/breach/shared/breach.lua`. It is offered only while the walk key is held:

```lua
marauth.entityMenu:RegisterAction("breach.kick", {
    Label = "Kick the door in",
    description = "Force the door open with a kick.",
    order = 20,
    modifier = IN_WALK,
    Supports = function(client, target)
        return SERVER and marauth.breach:IsKickableClass(marauth.breach:ResolveDoor(target))
    end,
    CanRun = function(client, target)
        return SERVER and marauth.breach:CanOffer(client, marauth.breach:ResolveDoor(target))
    end,
    OnRun = function(client, target)
        marauth.breach:Begin(client, marauth.breach:ResolveDoor(target))
    end,
})
```

### Fall damage region

Registered from the config example in the fall damage section above. No hl2rp region exists yet.

## Related hooks

NPC hooks:

| Hook | Arguments | Realm | Fires when |
| --- | --- | --- | --- |
| `OnNpcRegistered` | `(record)` | shared | A record is registered. |
| `OnNpcRemoved` | `(id)` | shared | A record is removed. |
| `CanPlayerInteractNPC` | `(client, entity, record, actionId)` | server | Before a type's `onAction`. Return `false, reason` to refuse. |
| `GetClassPlayerCount` | `(classIndex)` | shared | The class picker counts players in a class. Return a number to override. |
| `CanPlayerBecomeClass` | `(client, character, faction, class, npc, record)` | server | A class change is about to commit. Return `false, reason` to refuse. |
| `OnNpcInteractionSuccess` | none | client | The server confirmed an NPC action. |
| `OnNpcInteractionFailure` | `(reason)` | client | The server refused an NPC action. |

Entity menu hooks:

| Hook | Arguments | Realm | Fires when |
| --- | --- | --- | --- |
| `CanPlayerOpenEntityMenu` | `(client, target)` | server | Before a hold starts and before a session opens. Return `false` to keep the menu shut. |
| `GetEntityMenuTarget` | `(target)` | shared | An aimed entity is resolved. Return another entity to use its menu. |

Zone hooks:

| Hook | Arguments | Realm | Fires when |
| --- | --- | --- | --- |
| `OnZoneEntered` | `(entity, zone)` | server, client | An entity enters a logical zone physically. Fires for each logical zone, once per linked set. |
| `OnZoneExited` | `(entity, zone)` | server, client | An entity leaves a logical zone physically. |
| `OnZoneSeen` | `(entity, zone)` | server, client | A visibility zone (`pvs` or `trace`) starts to see the entity. |
| `OnZoneUnseen` | `(entity, zone)` | server, client | A visibility zone stops seeing the entity. |
| `OnZoneEnter` | `(client, zone)` | server | A player's dominant zone is entered, after priority and hysteresis. |
| `OnZoneExit` | `(client, zone)` | server | A player's dominant zone is left. |
| `OnZoneChanged` | `(client, oldZone, newZone)` | server | The dominant zone changes. |
| `OnZoneChangedClient` | `(zone, oldID)` | client | The local player's dominant zone changes. |
| `OnZoneLayoutLoaded` | none | server, client | The zone layout loads or syncs. |
| `CanPlayerCreateZone` | `(client, spec)` | server | Before a zone is created. Return `false, reason` to refuse. |
| `OnZoneCreated` | `(client, record)` | server | After a zone is created. |
| `CanPlayerUpdateZone` | `(client, current, spec)` | server | Before a zone is updated. Return `false, reason` to refuse. |
| `OnZoneUpdated` | `(client, record, previous)` | server | After a zone is updated. `previous` is the record before the change. |
| `CanPlayerDeleteZone` | `(client, current)` | server | Before a zone is deleted. Return `false, reason` to refuse. |
| `OnZoneDeleted` | `(client, current)` | server | After a zone is deleted. |
| `OnZoneRestrictedEntry` | `(client, zone)` | server | A player enters a restricted zone outside its faction list. |
| `OnZoneRadiationTick` | `(client, zone, damage)` | server | A radiation tick deals damage. |
| `GetZoneTitle` | `(panel, zone)` | client | The zone title label is built. Return a string to override the title. |

Fall damage hooks:

| Hook | Arguments | Realm | Fires when |
| --- | --- | --- | --- |
| `CollectFallDamageRules` | `(client, position, rules)` | server | A landing collects rules. Append `{ scale = n, priority = n }` tables. |
| `ShouldTakeFallDamage` | `(client, speed)` | server | A landing is judged, after the cushion and protection checks. Return `false` to cancel it. |
| `ModifyFallDamage` | `(client, damage, speed, position)` | server | The damage is calculated. Return a number to replace it. |
| `OnPlayerFallDamage` | `(client, damage, speed)` | server | Damage is dealt. |

See [hooks/index.md](../../hooks/index.md) for the full list.

## Notes

- **Shared registries persist across reloads.** `Define`, `Register` and `RegisterType` overwrite their own entry and keep their order. An entry deleted from disk lingers until the map restarts. This is intended, because the declaring files may not run in the same pass.
- **Remove and Undefine do not despawn.** Call `RespawnAll` after removing a record that has a live entity.
- **Config `Spawn` does not place an NPC.** The hl2rp template file says map configs "instantiate" templates through `Spawn`. `Spawn` only stores a record, so no entity appears from that call alone.
- **Dialogue `canDo` gets a different second argument on each side.** The client passes only `client`. The server passes `(client, entity)`.
- **Dialogue `color` is not read.** The type's source comment mentions a per-choice `color`, but no menu code reads it. Do not rely on it.
- **Vendor `storeId` is not read.** It appears only in the example comment. Nothing in the framework reads it.
- **Dispenser lockers refill on cleanup.** Death, disconnect, an inventory wipe and an inventory load all strip the dispensed row and unlock its source NPC. Do not stamp `sourceNpc` on your own rows.
- **Entity menu reserves Use even when nothing is offered.** A `Supports` that returns `true` blocks the entity's plain Use. If every `CanRun` then fails, the press does nothing. Keep `Supports` tight, or gate the action behind `modifier`.
- **Entity menu input comes from the client.** Check its type and range in `CanRun`, as shown in the reward example.
- **Entity menu sessions expire after 60 seconds.** A session also closes when the player moves out of reach or changes character.
- **Zone `data` keys cannot replace core fields.** `data.name`, `data.type`, `data.priority`, `data.flags`, `data.data`, `data.effects`, `data.threat`, `data.color` and `data.category` are overwritten. Use `altName` for a display name.
- **Custom zone types need the editor table.** Add the type to `marauth.zone.editor.types` as well, or Build Mode refuses it.
- **The zones addon does not read `AABB`.** Built-in types define it, but nothing calls it. Leave it out of new types.
- **Legacy effect ids are inert.** The hl2rp seeds contain `dispatch` entries, and nothing registers or reads that id. The effect runner skips unregistered ids.
- **Only players are tracked.** `OnZoneEntered` and its siblings receive a player in `entity` today, because only players are tracked.
- **Effects run on the server.** The client receives membership hooks for the local player only.
- **A fall damage cushion is spent before the cancel hook runs.** `JudgeLanding` clears the cushion, then checks protection, then calls `ShouldTakeFallDamage`.
- **`ModifyFallDamage` runs after the lethal floor.** A landing at or above `MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED` is already at least the player's health plus armor when the hook runs, so the hook can lower it.
- **Fall damage regions are not saved.** Register them from config on every boot.
