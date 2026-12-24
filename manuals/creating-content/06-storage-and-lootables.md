# Storage, Lootables and Gathering

Storage types, lootable types and gathering types cover the three ways items move between the world and a player. A storage type describes a container you open and move items in and out of. A lootable type describes a container you search for random drops. A gathering type describes a resource node you harvest with a tool. None of them use a file loader. You register each one with a function call:

- `marauth.storage:RegisterType(id, def)` is defined in `src/services/storage/sh_storage.lua`. Call it from a shared file.
- `marauth.lootable:RegisterType(id, def)` is defined in `src/services/lootable/sh_lootable.lua`. Call it from a server-realm file, so drop tables and chances never reach clients. The HL2RP schema keeps them in `src/config/sv_lootables.lua`.
- `marauth.gathering:RegisterType(id, definition)` is defined in `addons/crafting/shared/ecosystem/registry.lua`. Call it from a shared file once the `crafting_ecosystem` addon has loaded. The HL2RP schema calls it from `ADDON:RegisterGathering()` in `addons/crafting_content`, which runs from `OnSchemaLoaded`.

## Minimal example

Each registry needs only a few fields to work.

### Storage

```lua
marauth.storage:RegisterType("footlocker", {
    name   = "Footlocker",
    width  = 4,
    height = 2,
    access = MARAUTH_STORAGE_ACCESS_SHARED_GLOBAL,
})

marauth.storage:RegisterEntityBinding("rp_example", {
    { pos = Vector(1024, 512, 64), class = "prop_physics", type = "footlocker" },
})
```

Put the binding in the map's file, `config/maps/<mapname>.lua`, and replace `rp_example` with your map's name. See [Creating a Schema](../02-creating-a-schema.md) for per-map data.

### Lootable

```lua
marauth.lootable:RegisterType("crate_wooden", {
    name   = "Wooden Crate",
    models = { "models/props_junk/wood_crate001a.mdl" },
    drops  = {
        { item = "mat_wood", amount = { min = 1, max = 3 }, chance = 70 },
        { item = "junk_emptybcan", amount = 1, chance = 25 },
    },
})
```

### Gathering

```lua
marauth.gathering:RegisterType("wood", {
    name   = "Dead Wood",
    model  = "models/props_debris/wood_board04a.mdl",
    tool   = "weapon_hatchet",
    output = "mat_wood",
})
```

The item classes in these examples must be registered item definitions. The lootable service warns at boot about drop entries that name an unknown item.

## Storage types

`marauth.storage:RegisterType(id, def)` stores `def` under `id` in `marauth.storage.types`. The function sets `id`, `name`, `title`, `width`, `height` and `access` on the table you pass. Calling it again with the same id replaces the definition, so a Lua refresh picks up your edits. An empty id or a non-table `def` prints an error and registers nothing.

### Identity and grid

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | `string` | The first argument | Stable id. The framework saves it as the `type` of every record. Do not change it once records exist. |
| `name` | `string` | The id | Human label. Used as the nameplate fallback, as the title fallback and as the source name in owned-item counts. |
| `title` | `string` | `name` in upper case | Header above the container grid. A record's own `data.title` overrides it. |
| `width` | `number` | `MARAUTH_INVENTORY_DEFAULT_WIDTH` (5) | Grid columns. `CreateRecord` sizes the backing inventory from it. |
| `height` | `number` | `MARAUTH_INVENTORY_DEFAULT_HEIGHT` (4) | Grid rows. |
| `icon` | `string` | `nil` | Material path. The client nameplate uses it when no `nameplate` callback returns a table or string. |

### Access

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `access` | `string` | `"shared_global"` | `MARAUTH_STORAGE_ACCESS_PRIVATE` (`"private"`) allows the owning character only. `MARAUTH_STORAGE_ACCESS_SHARED_GLOBAL` (`"shared_global"`) allows anyone. `MARAUTH_STORAGE_ACCESS_SHARED_GROUP` (`"shared_group"`) allows the owner and every character id in the record's `data.accessList`. Any other value denies everyone. |
| `CanAccess` | `function(client, record)` | `nil` | Replaces the `access` rule when set. Return `true` to allow. Any other value denies, including `nil`. The server checks it on every open, every transfer and every session message. |

### Binding resolution

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `Resolve` | `function(storage, bindingKey, client, callback)` | `nil` | Replaces the default lookup from a world binding to a record. `storage` is `marauth.storage`. Call `callback(record)` with the record, or `callback(nil, refusal)` with a player-facing refusal. Call the callback exactly once on every path. |

Without `Resolve`, the framework uses the first rule that applies:

1. A record attached to the binding with `AttachRecordToBinding`.
2. For a type that is not private, a new record created for the binding on first use, with `data.bindingKey` set.
3. For a private type, no record. The player gets a generic refusal. Only a grant or a direct `marauth.storage:Open` call can reach such a record. The lootable service depends on this.

### Deposits and withdrawals

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `CanDeposit` | `function(client, record, rowID, definition)` | `nil` | Runs before an item moves from the player's backpack into the container. Return `false`, optionally with a reason string, to refuse. Any other value allows. The client also calls it with the cached session, so it must read only its arguments. |
| `CanWithdraw` | `function(client, record, rowID, definition)` | `nil` | Runs before an item moves from the container into the player's backpack. Return `false`, optionally with a reason string, to refuse. Any other value allows. Only the server calls it. It also runs for slot takes. |

`rowID` is the item row and `definition` is its item definition. The reason string appears to the player as the refusal message.

### Character slots

A container can show the worn and held items of a person, as a search does. Two callbacks handle that. Both are needed before a player can take from a slot.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `GetSlots` | `function(record)` returns `table` or `nil` | `nil` | Returns `{ equipment = {...}, apparel = {...} }`, shaped like `character.equipment` and `character.apparel`. The inventory tab draws these slots beside the grid. Equipment slots hold one row id each, except misc slots, which hold a table keyed by misc index. Return `nil` when there is nothing to show. |
| `ReleaseSlot` | `function(client, record, slotKind, slotKey, miscIndex)` returns `boolean, code, reason` | `nil` | Releases the row in that slot and leaves it loose, so the take can place it in the taker's backpack. `slotKind` is `"equipment"` or `"apparel"`. `miscIndex` is set for misc slots. Return `false` with a machine code and a player-facing reason to refuse. The framework uses `BLOCKED` when you give no code. |

Without `ReleaseSlot`, the slots are view only, and a take fails with `BAD_SLOT`.

### Nameplate

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `nameplate` | `function(typeDef, entity, viewer)` returns `table`, `string` or `nil` | `nil` | Client-side. A table is used as the nameplate, with `name`, `subtitle`, `icon` and `color`. A string becomes the nameplate name. Return `nil` to use the default label. The arguments are the type definition, the bound entity and the local player. The doc block in `sh_storage.lua` names them `(record, client)`, but the call passes the three values above. |

The framework reads only the fields listed on this page: `name`, `title`, `width`, `height`, `access`, `CanAccess`, `CanDeposit`, `CanWithdraw`, `GetSlots`, `ReleaseSlot`, `Resolve`, `nameplate` and `icon`. Do not add other fields for the framework to read.

## Records and transient records

A record ties one storage type to one owner and one inventory. The `storage` table saves each record as `id`, `type`, `charID`, `invID` and `data` (JSON). The server loads every row at boot into `marauth.storage.records`. Read the cache with `marauth.storage:GetRecord`.

### Record methods

These methods exist on every record the storage API returns.

| Method | Returns | Description |
| --- | --- | --- |
| `record:GetID()` | `number` | The record id. Transient records have negative ids. |
| `record:GetType()` | `string` | The storage type id. |
| `record:GetCharID()` | `number` | The owning character id, or 0 when unowned. |
| `record:GetInvID()` | `number` | The backing inventory id, or 0. |
| `record:GetData()` | `table` | The data table. A new empty table when none is stored. |
| `record:IsTransient()` | `boolean` | Whether the record is an in-memory view. |
| `record:GetTypeDef()` | `table` or `nil` | The type definition for the record's type. |
| `record:GetTitle()` | `string` | `data.title`, then the type's title, then `"STORAGE"`. |
| `record:GetInventory()` | `table` or `nil` | The live inventory for the record. |
| `record:GetOwner()` | `Player` or `nil` | The player who is currently playing the owning character. |

### Record functions

| Function | Realm | Description |
| --- | --- | --- |
| `RegisterRecord(record)` | shared | Caches `record` under its positive numeric `id` and sets the record metatable. It adds an empty `data` table when one is missing. Returns the record, or `nil` when `id` is missing or below 1. It writes nothing to the database. |
| `CreateRecord(typeID, charID, data, callback)` | server | Creates an inventory sized from the type, inserts the row and caches the record. `data` is optional. `callback(success, record)` runs when it finishes. An unknown type calls `callback(false)`. A `charID` of 0 means unowned. |
| `CreateTransientRecord(typeID, inventory, data)` | server | Creates an in-memory view over a live inventory. See [Transient records](#transient-records). |
| `ForgetTransientRecord(record)` | server | Closes every session on a transient record and drops it from the cache. |
| `GetRecord(recordID)` | shared | Returns the cached record, or `nil`. |
| `ForEachRecord(callback, predicate)` | shared | Calls `callback(record)` for each cached saved record that `predicate(record)` accepts. A `nil` predicate accepts all. Transient records are always skipped. |
| `SaveRecord(record, callback)` | server | Writes the type, owner, inventory id and data. It does not save the inventory. Call `marauth.inventory:Save` for that. |
| `LoadInventoryForRecord(record, callback)` | server | Returns the record's inventory, restoring it from the database when needed. `callback(success, inventory)`. |
| `Open(client, record, opts)` | server | Opens a session for the player. `opts.admin` skips `CanAccess`. `opts.entity` anchors the range check to a world entity. Returns `true`, or `false` with a code. |
| `Close(client)` | server | Ends the player's session. |
| `ReassignRecord(record, newCharID)` | server | Changes the owner and refreshes the bound entities' ownership stamps. Refuses transient records. |
| `LinkRecords(recordA, recordB)` | server | Points record B at record A's inventory, so both share contents. |
| `DeleteRecord(record, callback)` | server | Wipes the record and deletes its inventory row when no other record uses it. Then it deletes the record row. Refuses transient records. |

### Data keys the framework reads

| Key | Read by | Meaning |
| --- | --- | --- |
| `title` | `GetTitle` | Header text for this record instead of the type title. |
| `accessList` | `shared_group` access | Character ids allowed to open the record, beside the owner. |
| `bindingKey` | Written by the default `Resolve`. Read by the lootable service | The binding a record was created for. The lootable service reads it at boot to link containers to records. |
| `groupID` | The `groups` addon | The group that owns a group storage record. |

Add your own keys in `data` for your own addon. The framework does not read them.

### RegisterRecord

Use `RegisterRecord` for a record that already has a database row, for example when you rebuild a cache. Use `CreateRecord` for every new container. A record that `RegisterRecord` caches but that has no row does not survive a restart.

### Transient records

`CreateTransientRecord(typeID, inventory, data)` makes a record that looks onto a live inventory without touching the database. Use it when a player should search or move items in something that already exists, such as a living character's backpack. The inventory must be the instance `marauth.inventory:Get` returns for its id, or the function returns `nil`.

The record takes a negative id, so no database row can share it. `ForEachRecord` skips it. Reassign, clear, delete and link refuse it. The record stays in memory until you call `ForgetTransientRecord`.

```lua
local record = marauth.storage:CreateTransientRecord("belongings", inventory, { target = target })
if ( !istable(record) ) then return end

marauth.storage:Open(client, record, { entity = body })
```

Give the type a `CanAccess` that checks a grant you store. Otherwise any player who can reach the record can open it. The frisk and death drops addons do this. Call `ForgetTransientRecord(record)` when the search ends.

## Entity bindings

`marauth.storage:RegisterEntityBinding(mapName, list)` tells the server which world entities belong to which storage type. Call it while the schema loads, before `InitPostEntity`. That event runs the binding sweep. Each call replaces the whole list for that map, so a live reload does not stack duplicates.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `pos` | `Vector` | Required | World position of the entity. The sweep binds the nearest matching entity within `MARAUTH_STORAGE_BINDING_TOLERANCE` (24 units). |
| `type` | `string` | Required | Storage type id. The entry is skipped at bind time when the type is not registered. |
| `class` | `string` or `table` | `MARAUTH_STORAGE_DEFAULT_CLASSES` (`prop_door_rotating`, `func_door_rotating`, `func_door`) | One class name or a list of class names to search. |
| `groupKey` | `string` | `""` | Label that groups bindings together. Shared group types use it. |
| `key` | `string` | `"map\|x,y,z"` from the rounded position | Binding key. Set it yourself when the key must not change if the entity moves. |

An entry without a `pos` vector or a `type` string is skipped without a message. An entry with no matching entity within tolerance logs a warning and is skipped.

The sweep also binds any entity whose targetname starts with `marauth_storage_`. The name is `marauth_storage_<typeID>` or `marauth_storage_<typeID>_<groupKey>`. Run `marauth_storage_debug` on the server console to see which entries matched and how far away the nearest entity was.

Bindings are a definition. A binding becomes a record when the player first resolves it. For a shared type, that record is created on first use. For a private type, `Resolve` decides.

## Lootable types

`marauth.lootable:RegisterType(id, def)` stores `def` in `marauth.lootable.types`. Calling it again with the same id replaces the definition in place. The model index is rebuilt for that id on every call. The framework also registers a storage type named `lootable` for the records these containers use. Do not use that id for your own storage type.

### Identity and container

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | `string` | The id | Nameplate label and grid title. Also the label in `/lootablelist`. |
| `models` | `table` | `nil` | World model paths that resolve to this type when a placement names no type. Paths are lowercased. A model belongs to one type. If a later type claims a model, a warning prints and the later type wins. |
| `width` | `number` | `MARAUTH_INVENTORY_DEFAULT_WIDTH` (5) | Grid columns. The service applies it to the backing inventory when a record is created and again on any search where it has changed. |
| `height` | `number` | `MARAUTH_INVENTORY_DEFAULT_HEIGHT` (4) | Grid rows. |
| `maxItems` | `number` | 6 | Most item rows one roll can place. `bonusItemsPerLevels` adds rows on top of this. The cap counts rows, so a stack that fits in one row counts once. |
| `refillTime` | `number` (seconds) | 300 | How long a roll lasts. The first search after this time wipes the container and rerolls it. `0` rerolls on every search. |

### Drops

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `drops` | `table` | `{}` | List of drop entries. The roll goes through them in the order you write them, and it stops when `maxItems` is reached. |
| `bNeverEmpty` | `boolean` | `false` | When a roll places nothing, place one drop picked by weight from the entries the searcher can reach. The container is never bare for a whole refill window. |

Each drop entry takes these fields:

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `item` | `string` | Required | Item class. An unknown class is skipped, and the boot check warns about it. |
| `amount` | `number` or `{ min, max }` | `1` | How many to place. A table picks a random count from `min` to `max`. |
| `chance` | `number` | `100` | Percent chance from 0 to 100 that the entry places anything. `100` always places it. |
| `minLevel` | `number` | `1` | The entry never rolls for a searcher below this skill level. |
| `maxChance` | `number` | `nil` | Chance at the skill ceiling. The chance rises in a straight line from `chance` at `minLevel` to this value at level `MARAUTH_CONFIG_SKILL_MAX_LEVEL` (99). |

### Searching and locks

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `searchTime` | `number` (seconds) | 3 | Length of the search dial. It is halved for a character who has already searched this container. |
| `searchSound` | `string` | `nil` | Sound played on the container when a search starts. |
| `openSound` | `string` | `nil` | Sound played when a search opens the container. |
| `bLocked` | `boolean` | `false` | The container starts locked. The first use forces it open, and a second use searches it. |
| `forceOpenTime` | `number` (seconds) | 8 | Length of the force-open dial. |
| `lockBreakSound` | `string` | `nil` | Sound played when a force-open finishes. |

### Gating

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `factions` | `table` | `nil` | Allow-list of faction indexes and faction uniqueIDs. An empty or missing list allows everyone. |
| `requiredItem` | `string` | `nil` | Item class the searcher must carry, checked with `client:HasItem`. |
| `CanSearch` | `function(client, entity)` | `nil` | Return `false`, with an optional denial message, to refuse. Any other value allows. The check runs before each dial, again when the dial finishes, and on each storage message while the container is open. |

The `CanPlayerSearchLootable` hook runs as well. See [Related hooks](#related-hooks).

### Skill and experience

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `scavengeSkill` | `string` | `"scavenging"` (`MARAUTH_CONFIG_SKILL_SCAVENGING`) | Skill that gates the container and receives `scavengeXP`. When the id is not a registered skill, the level gate and the level-scaled rolls turn off. |
| `scavengeLevel` | `number` | 1 | Minimum level in that skill to search or force the container. Values below 1 become 1. |
| `scavengeXP` | `number` | `nil` | Experience paid only on a search that rerolled the container. A container that still holds its loot pays nothing, so it cannot be farmed for experience. |
| `bonusItemsPerLevels` | `number` | `nil` | One extra item row for every this many levels above `scavengeLevel`. |

The searcher whose search triggers a refill sets the roll. Their level decides the chances and the row cap for everyone who opens the container until the next refill.

Experience is paid by the progression service's `OnLootableSearched` listener, not by the lootable service itself.

### Per-container overrides

A container can override some type fields with its own `lootOverrides` table. The World Editor writes this table for model-backed containers. Only these fields can be overridden: `name`, `bLocked`, `searchTime`, `forceOpenTime`, `refillTime` and `maxItems`. Each one must have the right type, or it is ignored. Drops, factions, `CanSearch` and the grid size always come from the type.

### Loot volumes in the World Editor

A loot volume turns any cabinet, drawer or shelf into a lootable container. It needs no lootable model.

1. Place a `marauth_loot_volume` entity from the World Editor's catalogue. It is an admin-only spawnable in the Marauth category.
2. Set its loot profile. The `loot_volume` editor type offers every id in `marauth.lootable.types`. The choice is saved in the entity's `LootType` data table, which is not the same as a model container's `lootType` field.
3. Adjust the hitbox with the `HitboxMins` and `HitboxMaxs` data tables. Builders see the box in Build Mode. Everyone else sees nothing.

The volume is invisible and not solid. Aiming at the box and pressing Use calls `marauth.lootable:BeginUse`, and every rule on this page applies from that point. A volume with no profile is inert. Its nameplate reads "No loot profile".

The record key comes from the volume's position. Moving a volume starts fresh contents, because the old record belongs to the old position.

## Gathering types

`marauth.gathering:RegisterType(id, definition)` copies `definition` and stores the copy under `id` in `marauth.gathering.types`. It returns `true` on success. It returns `false` without a message when `id` is empty, `definition` is not a table, `output` is not a string or `tool` is not a string.

### Yield and tool

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `output` | `string` | Required | Item class granted for each harvest. |
| `tool` | `string` | Required | Item class of the tool the harvester must carry. The tool is looked up in the equipped items first, then the backpack. A broken tool does not count. |
| `count` | `number` | 1 | Items granted per harvest. Values below 1 become 1. |
| `name` | `string` | The id | Label in the World Editor's resource picker and in the admin ESP. |

Tool wear uses the tool item's durability costs under the `tool` context. See [marauth.durability](../../libraries/marauth/durability.md).

### Harvesting

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `duration` | `number` (seconds) | 2 | Length of the harvest dial. |
| `skill` | `string` | `nil` | Skill that gates the harvest and receives `xp`. When `nil`, nothing is gated and no experience is paid. |
| `level` | `number` | 1 | Minimum level in `skill`. It is checked only when `skill` is set. |
| `xp` | `number` | `nil` | Experience per harvest, paid to `skill`. The progression service applies its XP multiplier on top. |
| `CanHarvest` | `function(client, node)` | `nil` | Return `false` to refuse the harvest. Any other value allows. |

A harvester must stand within 128 units of the node. The node's `Use` starts the harvest through `marauth.gathering:Harvest`.

### Stock and replenishment

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `stock` | `number` | 13 | Charges a node holds when it is full. Each harvest takes one. |
| `replenishDelay` | `number` (seconds) | 55 | Wait after a harvest before the first charge comes back. |
| `replenishInterval` | `number` (seconds) | 10 | Seconds for each charge to return once refilling has started. Values below 1 become 1. |

Stock is kept in memory, keyed by the node entity. Removing the node clears it. A new node starts full. The World Editor saves and restores the depleted stock of an edited node, as long as the node still uses the same resource type.

### Mesh and placement

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `model` | `string` | `nil` | Model of the node. A node with no valid model removes itself with a warning, so always set one. |

Place nodes with the `marauth_resource_node` entity. The World Editor's "Resource node" type stores the type id in `config.resourceType`. The node is static and uses `SIMPLE_USE`.

## Full example

These examples are adapted from the HL2RP schema. The names are generic, and the item classes are the ones the HL2RP schema already defines.

### Personal locker

A personal locker that each character owns. The type refuses contraband, and each character gets their own record.

```lua
marauth.storage:RegisterType("locker_personal", {
    name   = "Personal Locker",
    title  = "PERSONAL LOCKER",
    width  = 6,
    height = 4,
    access = MARAUTH_STORAGE_ACCESS_PRIVATE,
    icon   = "example/icons/locker.png",

    nameplate = function(typeDef, entity, viewer)
        local ownerID = entity:GetNW2Int("marauth.storage.charID", 0)
        local character = viewer:GetCharacter()
        local bOwned = istable(character) and character:GetID() == ownerID

        return {
            name     = typeDef.name,
            subtitle = bOwned and "Yours" or "Locked",
            color    = MARAUTH_COLOR_WHITE,
        }
    end,

    Resolve = function(storage, bindingKey, client, callback)
        if ( CLIENT ) then
            callback(nil)
            return
        end

        local character = client:GetCharacter()
        if ( !istable(character) ) then
            callback(nil, "You need a character to use that.")
            return
        end

        local charID = character:GetID()
        local found

        storage:ForEachRecord(function(record)
            found = record
        end, function(record)
            return record:GetType() == "locker_personal" and record:GetCharID() == charID
        end)

        if ( istable(found) ) then
            callback(found)
            return
        end

        storage:CreateRecord("locker_personal", charID, nil, function(bSuccess, record)
            callback(bSuccess and record or nil)
        end)
    end,

    CanDeposit = function(client, record, rowID, definition)
        if ( istable(definition) and definition.canConfiscate == true ) then
            return false, "Contraband can't be kept in personal storage."
        end

        return true
    end,
})

marauth.storage:RegisterEntityBinding("rp_example", {
    { pos = Vector(-512, 2048, 64), class = "prop_physics", type = "locker_personal" },
    { pos = Vector(-448, 2048, 64), class = "prop_physics", type = "locker_personal" },
})
```

`ForEachRecord` scans every record each time someone opens a locker. A larger server should keep an index by character id instead. The HL2RP personal storage addon does that in `marauth.personalStorage.records`.

### Supply crate

A locked supply crate. A crowbar or wrench forces it open. Only the citizen faction can search it.

```lua
local PRY_TOOLS = { "weapon_crowbar", "weapon_wrench" }

local function canPryOpen(client, entity)
    if ( !IsValid(entity) or !entity:GetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false) ) then return true end

    for i = 1, #PRY_TOOLS do
        if ( client:HasItem(PRY_TOOLS[i]) ) then return true end
    end

    return false, "You need a prying tool to force this open."
end

marauth.lootable:RegisterType("supply_crate", {
    name           = "Supply Crate",
    models         = { "models/items/item_item_crate.mdl" },
    width          = 4,
    height         = 4,
    refillTime     = 7200,
    maxItems       = 5,
    bonusItemsPerLevels = 10,
    bLocked        = true,
    forceOpenTime  = 10,
    lockBreakSound = "physics/wood/wood_crate_break3.wav",
    searchTime     = 3,
    searchSound    = "physics/wood/wood_strain1.wav",
    openSound      = "physics/wood/wood_crate_impact_soft2.wav",
    factions       = { "citizen" },
    scavengeXP     = 120,
    scavengeLevel  = 35,
    bNeverEmpty    = true,
    CanSearch      = canPryOpen,
    drops = {
        { item = "medical_cprkit", amount = 1, chance = 100 },
        { item = "mat_wood", amount = { min = 1, max = 3 }, chance = 60, maxChance = 90 },
        { item = "junk_emptybcan", amount = 1, chance = 40, minLevel = 10 },
    },
})
```

Entries in `factions` are compared with the faction's `id`, so use the ids your own schema defines.

### Scrap metal node

A node of scrap metal. A character who is near death cannot harvest it, and the harvester needs a wrench that is equipped or in the backpack.

```lua
marauth.gathering:RegisterType("scrap_metal", {
    name              = "Scrap Metal",
    model             = "models/props_debris/metal_panel01a.mdl",
    tool              = "weapon_wrench",
    output            = "mat_steel",
    count             = 1,
    stock             = 13,
    duration          = 2,
    replenishDelay    = 55,
    replenishInterval = 10,
    skill             = "scavenging",
    level             = 1,
    xp                = 20,

    CanHarvest = function(client, node)
        return !client:IsNearDeath()
    end,
})
```

Call this from `OnSchemaLoaded` in a shared addon, as the HL2RP schema does. The `marauth.gathering` table comes from the `crafting_ecosystem` addon's boot file, which may load after yours.

## Related hooks

| Hook | Realm | Arguments | When it fires |
| --- | --- | --- | --- |
| `CanPlayerSearchLootable` | server | `client`, `entity`, `typeDef` | Each search or force-open gate check. Return `false`, with an optional reason, to refuse. The HL2RP `sv_lootable_access` addon defines it as `ADDON:CanPlayerSearchLootable(client)` to keep Civil Protection out. |
| `OnLootableForcedOpen` | server | `client`, `entity`, `record` | A locked container is forced open and its lock cleared. |
| `OnLootableSearched` | server | `client`, `entity`, `record`, `bFresh` | A search finishes and the storage session opens. `bFresh` is `true` when this search rerolled the container. The progression service pays `scavengeXP` here. |
| `OnLootableRolled` | server | `entity`, `record`, `typeDef`, `added`, `client`, `level` | A roll finishes. `added` counts item rows. `client` is `nil` and `level` is 1 for an admin reroll. |
| `OnLootablesRegenerated` | server | `count` | `/lootableregenerate` expires the containers it found. |
| `OnStorageOpened` | server | `client`, `record`, `inventory` | Any storage session opens, lootable containers included. |
| `OnStorageClosed` | server | `client`, `record` | Any storage session closes. |
| `OnStorageItemTransferred` | server | `client`, `record`, `definition`, `rowID`, `direction`, `from`, `to` | A row moves between a player and a container. `direction` is `"toContainer"` or `"toBackpack"`. |
| `OnStorageRecordCreated` | server | `record` | `CreateRecord` succeeds. |
| `OnStorageRecordDeleted` | server | `recordID` | `DeleteRecord` succeeds. |
| `OnStorageRecordReassigned` | server | `record`, `previousCharID`, `newCharID` | `ReassignRecord` changes the owner. |
| `OnStorageRecordLinked` | server | `recordA`, `recordB` | `LinkRecords` points one record at another's inventory. |
| `OnStorageRecordsLoaded` | server | none | Boot hydration finishes. The binding sweep and the lootable record index both run on this hook. |
| `OnStorageBindingRegistered` | server | `bindingKey`, `binding` | The sweep binds an entity. |
| `OnStorageBindingAttached` | server | `bindingKey`, `record` | A record is attached to a binding. |
| `OnStorageBindingDetached` | server | `bindingKey`, `record` | An attachment is removed. `record` is the one that was attached. |
| `OnStorageContainerOpened` | client | `recordID`, `inventory`, `title` | The client receives a session. |
| `OnStorageContainerSnapshot` | client | `recordID`, `inventory` | The contents of an open container change. |
| `OnStorageContainerClosed` | client | `recordID` | The client's session closes. |
| `OnItemDurabilityChanged` | server | `client`, `definition`, `rowID`, `updated`, `previous`, `context` | A harvest wears the tool. For gathering, `definition` is the tool, and `context` is `"gathering"`. |
| `OnGatheringStockChanged` | client | `node`, `amount`, `maximum` | A harvest updates the stock a client sees on a node. |

## Notes

- **Access defaults to shared.** A type with no `access` gives every player the same record for each binding. Set `MARAUTH_STORAGE_ACCESS_PRIVATE` for personal storage.
- **Private types need a grant or `Resolve`.** A private type with no `Resolve` cannot be opened through a binding at all. The lootable service depends on that to keep its records out of the binding path.
- **`CanAccess` must return exactly `true`.** A truthy value like a table denies access.
- **Only `false` refuses in `CanDeposit` and `CanWithdraw`.** Returning `nil` allows the transfer, so return `true` when you mean to allow.
- **`CanDeposit` runs on the client.** The inventory tab calls it with the cached session to paint refused drags red. Do not read server state inside it.
- **Slots need two callbacks.** Give a type both `GetSlots` and `ReleaseSlot`, or takes fail with `BAD_SLOT`.
- **Private types with their own `CanAccess` never sort.** The sort button appears only for private types that use the `access` rule, not a custom `CanAccess`.
- **Type ids are saved.** Renaming a storage type or lootable type orphans the records and containers that point at it.
- **Binding keys follow positions.** A binding key without an explicit `key` comes from the rounded position. Moving the entity gives it a new key, and so a new record. Set `key` yourself when a container must keep its contents across a move.
- **`RegisterEntityBinding` runs before the sweep.** Register bindings while the schema loads. The sweep also runs on `PostCleanupMap` and after `OnStorageRecordsLoaded`, so re-registering is safe on a reload.
- **Transient records stay until forgotten.** Call `ForgetTransientRecord` when the view ends, or the record stays in memory.
- **`CanSearch` runs on every message.** A lootable's `CanSearch` runs again on every storage message while the container is open. If it starts refusing, the session closes. Keep it cheap and free of side effects.
- **Locks re-arm after a refill.** A locked type locks again once its refill window has passed, but only after a roll that happened after the last force-open.
- **The halved search time is per character.** `searchedCharacters` lives on the entity in memory. A restart resets it.
- **`bShuffleDrops` is read but not documented.** When it is `true`, the roll places `chance = 100` entries first and shuffles the rest. The `RegisterType` doc block does not list it. Check `sv_lootable.lua` before you rely on it.
- **`description` is not read.** The HL2RP schema sets it, but no framework code reads it. Leave it out of your definitions.
- **Model containers call `BeginUse`.** A model-backed container hands its Use press to `marauth.lootable:BeginUse(client, entity)`. Loot volumes do the same from the server's `KeyPress` hook.
- **Gathering types are read on every harvest.** The exception is `model`, which the node reads when it spawns. A Lua refresh changes the other fields at the next harvest.
- **Gathering needs both `output` and `tool`.** `RegisterType` returns `false` with no message when one is missing. Check the return value when a type does not appear.
- **Gathering XP goes through the progression multiplier.** `xp` is the base amount, and the progression XP multiplier applies to it.
- **Admin commands.** `/lootablerefresh` rerolls the container you are looking at. `/lootableregenerate` expires every searched container. `/lootablelist` prints the registered types and live counts. `/storageadmin` opens the storage record panel.
- **Related pages.** Read [marauth.storage](../../libraries/marauth/storage.md), [marauth.lootable](../../libraries/marauth/lootable.md) and [marauth.gathering](../../libraries/marauth/gathering.md) for the full function lists. Item definitions are covered in `03-items.md`. Recipes and workbenches are in `07-crafting.md`.
