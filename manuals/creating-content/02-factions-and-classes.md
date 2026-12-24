# Factions and Classes

A faction is a top-level team. It sets the team color, the model pool, spawn zones, progression and the rules every member shares. A class is a role inside one faction, with its own model, access rules and issued gear. Put faction files in `gamemode/src/factions/` and class files in `gamemode/src/classes/`, or in the same folders inside an addon. Each file runs with a global `FACTION` or `CLASS` table, and the framework registers that table when the file finishes. Factions are registered by `src/services/faction/sh_faction.lua` and classes by `src/services/faction/sh_class.lua`, both through the shared registry. Files load in the shared realm.

## Minimal example

```lua
-- gamemode/src/factions/sh_citizen.lua
FACTION.name = "Citizens"
FACTION.models = {
    "models/humans/group01/male_01.mdl",
}

FACTION_CITIZEN = FACTION.index
```

```lua
-- gamemode/src/classes/sh_unemployed.lua
CLASS.name = "Unemployed"
CLASS.faction = FACTION_CITIZEN

CLASS_UNEMPLOYED = CLASS.index
```

Set `MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN` in your config so new characters start in the faction. See [Persistence and config](#persistence-and-config).

## Ids and indexes

| Name | Set by | Description |
| --- | --- | --- |
| `id` | Loader, from the file name | String key for `marauth.faction:Get(id)` and `marauth.class:Get(id)`. The name has any `sh_`, `sv_` or `cl_` prefix removed, so `sh_citizen.lua` becomes `citizen`. |
| `index` | Loader | Number, starting at 1, in registration order. `0` means none. Characters store it as `character.faction` and `character.class`. |

The framework does not create globals for indexes. Schemas do, so code never hard-codes a number. The skeleton uses `FACTION_CITIZEN` and `CLASS_CITIZEN_UNEMPLOYED`. Assign the global at the bottom of the file, after the fields.

## FACTION fields

Every field is optional unless the table says otherwise. Set them on `FACTION` in the file.

### Identity

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | Set by the loader | File name without the prefix. Do not set it in the file. |
| `index` | number | Set by the loader | Assigned before the file runs, so `FACTION.index` works at the bottom of the file. Kept when the same id registers again. |
| `name` | string | None | Team label, the faction name in the F1 progression tab, scoreboard group, nameplate subtitle and admin output. The team label falls back to `Faction <id>`. |
| `description` | string | None | Body text on the faction detail page in the F1 progression tab. Hidden when empty. |
| `color` | Color | `Color(255, 255, 255)` | Team color, scoreboard group color, nameplate color and progression bars. |
| `icon` | string or IMaterial | `icon16/user.png` | Material path, such as `icon16/shield.png`, or a material. Drawn on the nameplate, the inventory, the class picker and the Progression tab's Factions page. `marauth.faction:GetIconMaterial(faction)` returns it as a material on the client. |

### Models

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `models` | table | `FACTION_DEFAULT_MODELS` | Model pool. A flat list of model paths, or `{ male = {...}, female = {...} }`. Either gender key may be missing. Every path is precached when the faction registers. |
| `bGenderless` | boolean | `false` | Hides the gender choice in the character creator. Only applies to a flat `models` list. |
| `bNoGrooming` | boolean | `false` | Skips the creator's Hair step. The character gets the first hair and beard style the model offers. The server still accepts any style that is legal for the model. |
| `bNoOutfit` | boolean | `false` | Skips the creator's Clothing step. The character starts with no garments, and the server refuses any sent. |

- A character is `female` when its model is in any faction's `female` list. Otherwise it is `male`.
- Character creation accepts only a model from the chosen faction's pool.
- On a faction change, the framework keeps the saved model when the new pool lists it. It keeps the current model when the pool lists that. Otherwise it picks one. For a gendered pool the pick comes from the list for the character's gender.
- A pool with only `male` or only `female` matches neither branch, so the model does not change. Declare both keys.

### Appearance and hands

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `model` | string | None | One model path that replaces the pool while the faction is active. It wins over `models`. |
| `skin` | number | `0` | Skin applied when the faction is applied. A character whose saved model is applied keeps the saved skin. |
| `bodygroups` | table | None | Bodygroup layer under apparel and equipment. Keys are bodygroup indexes or names. A `male` or `female` sub-table applies by gender. A sub-table keyed by a model path applies to that model only. |
| `hands` | string or table | None | First-person hands. A string is the model path. A table takes `model`, `skin`, `body`, `matchBodySkin` and `matchBodygroups`. When unset, the hands come from the player's own model. |
| `animations` | table | None | Hold type overrides keyed by hold type name. Each value replaces the model's animation table for that hold type. |
| `apparentName` | string, table or function | None | The name other players see. See the note below the table. |

`apparentName` works like this:

- A string shows to every viewer outside the faction. Members see the real name.
- A table is keyed by viewer class index or viewer faction index, with an optional `default` key. The class index is checked first. A value of `false` falls back to the real name.
- A function receives `(record, target, viewer)`. It returns a string, or `nil` to fall back to the real name.

### Vocal sounds

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `painSounds` | table or function | Config `MARAUTH_CONFIG_VOCAL_PAIN` | Sound paths for pain. `false` mutes the kind. A function receives `(client, character)` and returns the list. |
| `deathSounds` | table or function | Config `MARAUTH_CONFIG_VOCAL_DEATH` | Sound paths for death. Same rules as `painSounds`. |
| `yawnSounds` | table or function | Config `MARAUTH_CONFIG_VOCAL_YAWN` | Sound paths for yawns. Same rules as `painSounds`. |
| `painSoundLevel`, `deathSoundLevel`, `yawnSoundLevel` | number | Config `..._LEVEL`, then `75` | Sound level for each kind. |
| `painSoundPitch`, `deathSoundPitch`, `yawnSoundPitch` | number or `{ min, max }` | Config `..._PITCH`, then `100` | Sound pitch for each kind. A range is rolled for each sound. |

### Spawning

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `spawns` | table | None | Zones per map: `{ [mapName] = { [zoneLabel] = { Vector, ... } } }`. A class with spawns for the map replaces this table. It does not merge with it. |
| `bSelectSpawnOnRespawn` | boolean | `false` | Opens the spawn picker after a respawn. A class value wins when set. |
| `bSelectSpawnOnLeave` | boolean | `false` | When a living character leaves this faction for the default faction with no class, the spawn picker opens. Read on the faction only. |
| `bReturnToLastZone` | boolean | `false` | Offers the zone the character left in on their next load. The last zone addon reads it. A class value wins when set. |

### Capacity and access

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `whitelistId` | string | None | Whitelist id a character needs to join. Enforced when `MARAUTH_CONFIG_WHITELIST_ENABLED` is `true`. A character passes with a grant or the matching privilege. |
| `privilege` | boolean or string | None | `true` registers a usergroup privilege named after the faction id. A string names it. A `whitelistId` names it before `true` does. Nothing checks it at join time. |
| `joinable` | boolean | `true` | `false` blocks joining this faction through the NPC class picker. |
| `max` | number | None | Shown as the cap in the class picker header when the NPC record sets none. Not enforced. |

### Progression

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `maxLevel` | number | `MARAUTH_CONFIG_FACTION_MAX_LEVEL` (99) | Highest faction level. A value below 1, such as `-1`, opts the faction out of progression views and awards. |
| `xpPerLevel` | number | `MARAUTH_CONFIG_FACTION_XP_PER_LEVEL` (200) | Experience for each level. `0` disables progression for the faction. |

### Issued items

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `issuedItems` | table | None | Items issued to every member. Entries are item ids, or `{ class = "id", count = N }`. Duplicate ids add up. A class entry with the same id replaces the faction's count. |
| `bStowApparel` | boolean | `false` | While the issued uniform is on, the character's personal worn apparel is parked. It comes back when the uniform comes off. |
| `issuedApparelKeepSlots` | table | None | Apparel slots that stay worn while `bStowApparel` parks the rest. Set each kept slot to `true`, such as `{ head = true }`. |

### Movement and exemptions

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `walkSpeed` | number | `MARAUTH_CONFIG_SPEED_WALK` | Walk speed. A class value wins when set. |
| `runSpeed` | number | `MARAUTH_CONFIG_SPEED_RUN` | Run speed. A class value wins when set. |
| `slowWalkSpeed` | number | `MARAUTH_CONFIG_SPEED_SLOW_WALK` | Slow walk speed. A class value wins when set. |
| `crouchedWalkSpeed` | number | `MARAUTH_CONFIG_SPEED_CROUCH_FRACTION` | Crouched walk speed as a fraction of walk speed. A class value wins when set. |
| `ladderClimbSpeed` | number | `MARAUTH_CONFIG_SPEED_LADDER` | Ladder climb speed. A class value wins when set. |
| `jumpPower` | number | `MARAUTH_CONFIG_JUMP_POWER` | Jump power. A class value wins when set. |
| `bIgnoreStamina` | boolean | `false` | Members never drain sprint stamina. Read on the faction only. |
| `bIgnoreNeeds` | boolean | `false` | Members are exempt from the needs meters. Read on the faction only. |
| `bIgnoreEyesight` | boolean | `false` | Members never get vision impairment. Read on the faction only. |
| `bIgnoreFallDamage` | boolean | `false` | Members take no fall damage. A class value wins when set. |

### Life and death

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bResetOnDeath` | boolean | `false` | Dying returns the character to `MARAUTH_CONFIG_DEFAULT_FACTION` and `MARAUTH_CONFIG_DEFAULT_CLASS`. A class value wins when set. |

### Faction callbacks

The framework calls these methods on the faction table itself. Each runs under `pcall`. An error logs with the faction id, and the transition carries on.

| Callback | Arguments | Return value | When |
| --- | --- | --- | --- |
| `OnLeave` | `(character, newIndex, prevIndex)` | Ignored. It cannot stop the change. | Runs on the faction being left, before the index changes. |
| `OnSet` | `(character, newIndex, prevIndex)` | Ignored. It cannot stop the change. | Runs on the faction being entered, after the index changes and before `OnCharacterFactionChanged`. |

### Read by schema addons

These fields belong to the HL2RP schema addons. The framework does not read them. Each is listed here because the addon that reads it is part of the same stack.

| Field | Type | Default | Read by | Description |
| --- | --- | --- | --- | --- |
| `bCivilian` | boolean | `false` | HL2RP player meta (`IsCivilian`) | Puts the faction on the city register as civilian. |
| `waterproof` | number, 0 to 1 | None | HL2RP warmth addon | Share of rain the faction keeps off. Clamped to 0 through 1. |
| `bIgnoreSanity` | boolean | None | HL2RP sanity addon | Members do not lose sanity. A class value wins when set. |
| `sanityResistance` | number, 0 to 1 | None | HL2RP sanity addon | Share of each sanity loss the member shrugs off. A class value wins when set. |
| `footstepProfile` | string | None | HL2RP footsteps addon | Footstep profile name. A class value wins when set. |

## CLASS fields

Every field is optional unless the table says otherwise. Set them on `CLASS` in the file. Most appearance, spawn, sound and speed fields behave as they do on a faction. The shared table below says where they differ.

### Class identity

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | Set by the loader | File name without the prefix. Do not set it in the file. |
| `index` | number | Set by the loader | Assigned before the file runs, as with factions. Use it for a `CLASS_*` global. |
| `faction` | string or number | Required | Faction id or index. A string resolves when the class registers, so the faction file must load first. An unknown value logs an error and sets the faction to `0`, which leaves the class with no faction. |
| `name` | string | None | Name in admin readouts, the class picker and the admin ESP overlay. |
| `description` | string | None | Text in the class picker's detail pane. |
| `sortOrder` | number | Registration index | Order inside the faction, lowest first. |
| `color` | Color | None | Label color for the admin ESP overlay. |

### Class appearance

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `previewAnim` | string | None | Animation the class picker and the inventory preview play on the model. Read on classes only. |

### Class capacity and access

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `max` | number | None, no cap | Cap on how many online players may hold the class. Above 0 and below 1, it is a share of online players, rounded and at least 1. From 1 up, it is a count. Enforced by the NPC class picker, not by `JoinClass`. |
| `joinable` | boolean | `true` | `false` hides the class in the class picker and blocks joining it. |
| `quizID` | string | None | Id of a registered quiz. The picker shows Take Quiz and blocks joining until the character passes it. See the [quiz library](../../libraries/marauth/quiz.md). |
| `whitelistId` | string | None | Whitelist the character needs for this class. Same behavior as the faction field. |
| `privilege` | boolean or string | None | Same behavior as the faction field. |

### Class progression ladder

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `factionLevel` | number | `0` | Faction level for this rung of the career ladder. |
| `rankPoints` | number | `0` | Rank points for this rung. |
| `civicPoints` | number | `0` | Civic points for this rung. |

The framework reads these three when it builds a faction's career ladder. Schemas decide what each value means.

### Shared with FACTION

Each row reads the same field as on a faction. The "Class behavior" column says what changes when the class sets it.

| Field | Type | Class behavior |
| --- | --- | --- |
| `model`, `models` | string, table | Applied on a class change, using the same rules as the faction pool. |
| `skin` | number | Applied on a class change. |
| `bodygroups` | table | Applied as a class overlay after the faction layer. |
| `hands` | string or table | Read only when the class's `faction` matches the character's faction. The class value wins over the faction's. |
| `animations` | table | Class value is checked first, per hold type. |
| `apparentName` | string, table or function | Class value is checked first. Members of the same class see the real name. |
| `spawns` | table | Replaces the faction's table for the map. |
| `bSelectSpawnOnRespawn`, `bReturnToLastZone`, `bIgnoreFallDamage`, `bResetOnDeath` | boolean | Class value wins when set. |
| `issuedItems` | table | Merged over the faction list. A class entry with the same id replaces the faction count. |
| `whitelistId`, `privilege` | string, boolean | Checked separately. Passing the faction's whitelist does not pass the class's, or the reverse. |
| `painSounds`, `deathSounds`, `yawnSounds` and their level and pitch fields | table, function, number | Class value is checked first. `false` mutes the kind. |
| `walkSpeed`, `runSpeed`, `slowWalkSpeed`, `crouchedWalkSpeed`, `ladderClimbSpeed`, `jumpPower` | number | Class value is used only when the class's `faction` matches the character's faction. |
| `bIgnoreSanity`, `sanityResistance`, `footstepProfile` | HL2RP addon fields | Class value is checked first. |

### Class callbacks

| Callback | Arguments | Return value | When |
| --- | --- | --- | --- |
| `OnLeave` | `(character, newIndex, prevIndex)` | Ignored. It cannot stop the change. | Runs on the class being left, before the index changes. |
| `OnSet` | `(character, newIndex, prevIndex)` | Ignored. It cannot stop the change. | Runs on the class being entered, after the index changes and before `OnCharacterClassChanged`. |

Classes have no other methods that the framework calls.

## Joining and leaving roles

Use these methods on the character. They run on the server.

| Method | Argument | Returns | Hooks and callbacks fired |
| --- | --- | --- | --- |
| `character:JoinFaction(value)` | Faction index or id | `true` when the faction changed | `CharacterFactionTransition`, then old faction `OnLeave`, new faction `OnSet`, `OnCharacterFactionChanged`. |
| `character:JoinClass(value)` | Class index or id. `0` clears the class. | `true` when the class changed | Old class `OnLeave`, new class `OnSet`, `OnCharacterClassChanged`. |
| `character:JoinFactionAndClass(factionValue, classValue)` | Faction and class, each an index or id. Class `0` means none. | `true` when either changed | Every `OnLeave`, then the index changes, then every `OnSet`, then the changed hooks. `CharacterFactionTransition` runs only when the faction changes. |
| `character:SetFaction(index)` | Faction index | Nothing | Raw setter. No callbacks, no hooks. It still pins the faction and sets the team. Prefer `JoinFaction`. |
| `character:SetClass(index)` | Class index | Nothing | Raw setter. No callbacks, no hooks. Prefer `JoinClass`. |

- `JoinFaction` returns `false` without a change when the value does not resolve or the faction is already set.
- `JoinClass` returns `false` when the value does not resolve, and when the class is already set. It does not check that the class belongs to the character's faction.
- `JoinFaction` leaves the class alone. The old faction's class stays on the character until you also join a class.
- `CharacterFactionTransition` can claim the change. A listener that returns `true` must call `perform()` exactly once. The change still commits.
- After every join, the framework recomputes apparel and appearance, then syncs the character to clients.

Lookup helpers:

| Call | Returns |
| --- | --- |
| `marauth.faction:Get(id)`, `GetByIndex(index)` | Faction table or `nil`. See the [faction library](../../libraries/marauth/faction.md). |
| `marauth.faction:GetAll()`, `Exists(id)` | Factions in index order, or a boolean. |
| `marauth.class:Get(id)`, `GetByIndex(index)`, `GetAll()`, `Exists(id)` | The same for classes. See the [class library](../../libraries/marauth/class.md). |
| `marauth.class:GetByFaction(factionIndex)` | Classes of one faction, sorted by `sortOrder`. |
| `character:GetFaction()`, `GetFactionTable()` | Faction index (`0` when none), and the table or `nil`. |
| `character:GetClass()`, `GetClassTable()` | Class index (`0` when none), and the table or `nil`. |

## Access and gates

The framework checks these gates in only some places. Code that calls the join methods directly skips all of them.

| Where | Faction checks | Class checks |
| --- | --- | --- |
| Character creation | Only `MARAUTH_CONFIG_DEFAULT_FACTION` is creatable, unless `CanCreateCharacterInFaction` allows another. The whitelist applies when enabled. The model must be in the faction pool. | None. New characters have no class. |
| NPC class picker (npcs addon) | `joinable` on the faction, the faction whitelist and the blacklist. | `joinable`, `max`, `quizID`, the class whitelist and the blacklist. Schema requirement rows also run. Then `CanPlayerBecomeClass` listeners run. |
| Whitelist revoke | A character who no longer holds a barred faction or class goes back to the default faction and the default class. | Same as the faction column. |
| Privileges | Registered for roles with `privilege` or `whitelistId`. Not checked at join time. | Same. |

- The whitelist gate only works when `MARAUTH_CONFIG_WHITELIST_ENABLED` is `true`. It is `false` by default.
- The class picker's quiz gate and whitelist gate both listen to `CanPlayerBecomeClass`. Your own gates should use the same hook.
- `marauth.whitelist:CanUseRole(character, kind, definition)` runs the whitelist check for one role. Use it before calling `JoinClass` in your own code.
- `marauth.usergroup:CanUseRole(client, kind, definition)` checks the privilege. The framework does not call it, so call it yourself if you want a privilege to gate a join.

## Persistence and config

| Data | Where it lives | On restore |
| --- | --- | --- |
| Faction | `character.data`, as the registered faction id | Resolved by id when `MARAUTH_CONFIG_PERSIST_FACTION` is `true`. A missing id falls back to `MARAUTH_CONFIG_DEFAULT_FACTION`. |
| Class | Not stored | Set to `MARAUTH_CONFIG_DEFAULT_CLASS`. The schema must join the class again, from `OnCharacterInventoryLoaded`. |

| Setting | Default | Effect |
| --- | --- | --- |
| `MARAUTH_CONFIG_DEFAULT_FACTION` | `0` | Faction a new character gets when the creator asks for none, the reset target for death and whitelist revoke, and the fallback for a missing pin. |
| `MARAUTH_CONFIG_DEFAULT_CLASS` | `0` | Class a restored character gets, the reset target, and the class bots join. |
| `MARAUTH_CONFIG_PERSIST_FACTION` | `true` | Keeps the faction across sessions. Set it to `false` for factions assigned fresh each session. |
| `MARAUTH_CONFIG_WHITELIST_ENABLED` | `false` | Turns on whitelist gating. With it off, every role is open. |
| `MARAUTH_CONFIG_FACTION_MAX_LEVEL` | `99` | Default `maxLevel`. |
| `MARAUTH_CONFIG_FACTION_XP_PER_LEVEL` | `200` | Default `xpPerLevel`. |

## Full example

A faction and a class, using most of the fields above. The values are examples. Replace the names and paths with your own.

```lua
-- gamemode/src/factions/sh_dockworkers.lua
FACTION.name = "Dockworkers"
FACTION.description = "Laborers on the harbor. They keep the cranes running and the cargo moving."
FACTION.color = Color(196, 150, 72)
FACTION.icon = "icon16/anchor.png"

FACTION.models = {
    male = {
        "models/humans/group01/male_02.mdl",
        "models/humans/group01/male_03.mdl",
    },
    female = {
        "models/humans/group01/female_01.mdl",
    },
}
FACTION.bodygroups = {
    [2] = 1,
    female = {
        [3] = 1,
    },
}
FACTION.hands = {
    model = "models/weapons/c_arms_citizen.mdl",
    matchBodySkin = true,
}
FACTION.apparentName = "Dockhand"

FACTION.painSounds = {
    "vo/npc/male01/pain01.wav",
    "vo/npc/male01/pain02.wav",
}
FACTION.deathSoundLevel = 80

FACTION.walkSpeed = 110
FACTION.runSpeed = 230

FACTION.maxLevel = 8
FACTION.xpPerLevel = 150

FACTION.issuedItems = {
    "example_coveralls",
    { class = "example_water", count = 2 },
}

FACTION.spawns = {
    ["rp_harbor"] = {
        ["Docks"] = {
            Vector(-812, 1140, 64),
            Vector(-790, 1162, 64),
        },
    },
}
FACTION.bSelectSpawnOnLeave = true
FACTION.bReturnToLastZone = true

function FACTION:OnSet(character, newIndex, prevIndex)
    character:SetStoredSyncVar("dockPass", true)
end

FACTION_DOCKWORKERS = FACTION.index
```

```lua
-- gamemode/src/classes/sh_crane_operator.lua
CLASS.name = "Crane Operator"
CLASS.description = "Runs the harbor cranes. Passing the certification exam is required."
CLASS.faction = FACTION_DOCKWORKERS
CLASS.sortOrder = 2

CLASS.model = "models/humans/group01/male_05.mdl"
CLASS.skin = 1
CLASS.bodygroups = {
    [1] = 2,
}

CLASS.max = 0.25
CLASS.quizID = "crane_certification"
CLASS.whitelistId = "crane"

CLASS.factionLevel = 3
CLASS.rankPoints = 2
CLASS.civicPoints = 0

CLASS.issuedItems = {
    { class = "example_hardhat", count = 1 },
}
CLASS.spawns = {
    ["rp_harbor"] = {
        ["Crane Yard"] = {
            Vector(-640, 1488, 96),
        },
    },
}
CLASS.bReturnToLastZone = false
CLASS.painSoundLevel = 70

function CLASS:OnSet(character, newIndex, prevIndex)
    character:SetStoredSyncVar("craneLicense", true)
end

CLASS_CRANE_OPERATOR = CLASS.index
```

## Related hooks

| Hook | Arguments | Fires when | Notes |
| --- | --- | --- | --- |
| `CharacterFactionTransition` | `character, targetIndex, prevIndex, perform` | Before a faction change commits. | Return `true` to claim the change. You must then call `perform()` exactly once. Return nothing to let it run. |
| `OnCharacterFactionChanged` | `character, factionIndex, prevFactionIndex` | After the faction changes, after the faction's `OnSet`. | The framework's handler applies the faction's model, skin and movement speeds. |
| `OnCharacterClassChanged` | `character, classIndex, prevClassIndex` | After the class changes, after the class's `OnSet`. | The framework's handler applies the class's model, skin and movement speeds. |
| `CanCreateCharacterInFaction` | `client, factionIndex` | A creation request names a faction other than the default. | Return `true` to allow it. The default is closed. |
| `CanPlayerCreateCharacter` | `client, createData` | After creation validation, before the character is saved. | Return `false` and a reason to refuse. `createData.faction` holds the index. |
| `OnCharacterCreated` | `client, character` | After a character is created. | Set the starting class here with `JoinClass`. |
| `OnCharacterInventoryLoaded` | `client, character, inventory` | After a loaded character's backpack, equipped and worn items are ready. | Join a saved or default class here. `OnCharacterLoaded` runs earlier, before any item is loaded. |
| `CanPlayerBecomeClass` | `client, character, faction, class, npc, record` | The NPC class picker, before it commits a role change. | Return `false` and a reason to deny. The whitelist, blacklist and quiz gates listen here. |
| `GetClassPlayerCount` | `classIndex` | The class picker counts players for `max`. | Return a number to override the count. |
| `OnCharacterWhitelistGranted` | `character, whitelistID, granter` | After a whitelist grant. | `granter` may be `nil`. |
| `OnCharacterWhitelistRevoked` | `character, whitelistID, granter` | After a whitelist revoke. | The framework then moves a character off a role they no longer hold. |
| `OnCharacterSpawn` | `client, character` | Each spawn. | The framework tops up issued items here. |
| `PlayerDeath` | `client` | Each death. | The framework resets roles with `bResetOnDeath` on the next tick. |
| `PlayerShouldSelectSpawn` | `client, character, reason` | Before the spawn picker opens. `reason` is `"load"`, `"faction"` or `"respawn"`. | Return `false` to skip the picker. |
| `GetPlayerVocalSounds` | `client, kind, value` | When a pain or death sound list resolves. | Return a non-`nil` value to replace the resolved list. |
| `OnFactionXPChanged` | `character, faction, xp, previous` | Faction experience changes. | Server side. |
| `OnFactionLevelUp` | `character, faction, level, previousLevel` | A faction level is gained. | Server side. |
| `PlayerSetHandsModel` | `client, hands` | The first-person hands are set. | This is a `GM` method. It applies the hands from the class, then the faction, then the player's model. |

## Notes

- Faction and class files run in the shared realm, on both client and server. Keep server-only calls inside callbacks and hooks.
- Load order is factions, then classes, then items, then addons. A class can name its faction as a string only when that faction's file loaded first.
- Issued item ids resolve when a character gets its loadout. An unknown id logs a warning, and the rest of the loadout still issues.
- Renaming a file changes the id. Stored faction pins by the old id then fall back to the default. Class strings that name the old id log an error and set the faction to `0`.
- Re-registering an id keeps its index, so `FACTION_DOCKWORKERS` stays valid across reloads.
- The framework adds a `GetModels` method to every faction before its file runs. Do not define your own.
- `abbreviation` is set by the skeleton as a convention. No framework code reads it.
- `handsModel` is set by the HL2RP schema on classes and factions. The framework's hands code reads only `hands`. Use `hands`.
- Movement speeds and hands skip a class whose `faction` does not match the character's faction. The model, skin and bodygroup code does not check it.
- `JoinFaction` does not re-apply the class's model. Use `JoinFactionAndClass` when both change, so the class's values apply last.
- `max`, `joinable` and `quizID` only apply in the NPC class picker. `JoinClass` skips them.
- `privilege` names a usergroup privilege and registers it. Nothing in the framework checks it when a character joins.
- `bSelectSpawnOnLeave` is read on the faction only, and a class value does not override it.
- Chat and voice addons use the word `class` for their own registries. Those are not `CLASS` tables.
- Class `model` and `models` are not precached by the registry. Factions precache their own pools.

See also: [Schema and addons](01-schema-and-addons.md), [Items](03-items.md), [Progression and access](08-progression-and-access.md), [NPCs, menus and zones](09-npcs-menus-and-zones.md), [Creating a schema](../02-creating-a-schema.md), [Addons and file loading](../03-addons-and-file-loading.md), [Character meta](../../meta/character.md) and the [hooks index](../../hooks/index.md).
