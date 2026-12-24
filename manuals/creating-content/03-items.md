# Items

An item is one kind of thing a character can carry, wear or equip: a bottle, a rifle, a helmet, a box of rounds. Each `ITEM` file defines one item. The loader runs the file with a global `ITEM` already set to a new item table, then passes that table to `marauth.item:Register`. Schema items go in `gamemode/src/items/`. Addon items go in `gamemode/addons/<name>/items/`. A `base/` folder inside either one loads first. The item id comes from the filename with any `sh_`, `sv_` or `cl_` prefix removed, so `sh_example_water.lua` registers `example_water`. The loader sets `id` for you.

Item files load on both realms. The loader includes each file as shared, so clients receive the file and every function in it. Read the [Notes](#notes) before you put anything secret in an item.

## Minimal example

```lua
-- gamemode/src/items/sh_scrap_metal.lua
ITEM.name  = "Scrap Metal"
ITEM.model = "models/props_junk/garbage_metalcan001a.mdl"
```

With no other fields, the item derives from `base_item`. Its backpack verbs are Drop and Split. Take and Store appear only while a container is open. Give it out with `client:GiveItem("scrap_metal")`. For the file layout around items, see [Creating a Schema](../02-creating-a-schema.md).

## Identity and display

Registered by `src/services/item/sh_item.lua`.

### Identity

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | The item id | Display name in the inventory, the spawn menu and the inspect panel. `marauth.item:Get` also accepts this name, case-insensitively. |
| `description` | string | `""` | Text shown on the inspect panel. |
| `category` | string | nil | One of the `MARAUTH_ITEM_*` constants below. Groups items in the inventory and the spawn menu. An item with no category shows as Miscellaneous. |

Set `category` to one of these constants. A category that is not in the list shows its id with the first letter capitalized.

| Constant | Id | Label |
| --- | --- | --- |
| `MARAUTH_ITEM_WEAPON` | `weapon` | Weapons |
| `MARAUTH_ITEM_AMMUNITION` | `ammunition` | Ammunition |
| `MARAUTH_ITEM_ARMOR` | `armor` | Armor |
| `MARAUTH_ITEM_APPAREL` | `apparel` | Apparel |
| `MARAUTH_ITEM_GEAR` | `gear` | Gear |
| `MARAUTH_ITEM_MEDICAL` | `medical` | Medical |
| `MARAUTH_ITEM_PROVISION` | `provision` | Provisions |
| `MARAUTH_ITEM_MATERIAL` | `material` | Materials |
| `MARAUTH_ITEM_SALVAGE` | `salvage` | Salvage |
| `MARAUTH_ITEM_SUPPLY` | `supply` | Supplies |
| `MARAUTH_ITEM_DOCUMENT` | `document` | Documents |
| `MARAUTH_ITEM_CURRENCY` | `currency` | Currency |
| `MARAUTH_ITEM_DEPLOYABLE` | `deployable` | Deployables |

Category is mostly for display. The crafting ecosystem's repair logic is one place that checks `MARAUTH_ITEM_MATERIAL` directly.

### Appearance

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `model` | string | nil | World model, and the model the inventory icon draws. Without one the icon is empty. |
| `skin` | number | `0` | Skin used for the icon, the spawn-menu preview and the market listing. It does not skin whoever wears the item. |
| `iconCamData` | table | nil | Icon camera: `pos` (Vector), `ang` (Angle), `fov` (number) and `entAng` (Angle, which pins the model's world angles). Without a field, the icon keeps the default framing for it. |
| `GetWorldModel(rowID)` | method | nil | Optional. Returns the model a market listing of this row stands as. Falls back to `model`. |

Tune `iconCamData` live with the `marauth_icon_cam_editor` console command. Pass an item id as the argument to load that item.

## Size and stacking

Registered by `src/services/item/sh_item.lua` and read by the inventory grid.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `width` | number | `1` | Grid cells across. |
| `height` | number | `1` | Grid cells down. |
| `stackable` | boolean | nil | `true` lets rows of this item stack. When nil, the item stacks only if `maxStack` is above 1. |
| `maxStack` | number | `32` | Largest stack. Stackable items with a missing value, or a value below 5, become 32 (`MARAUTH_DEFAULT_MAX_STACK`). Items that do not stack are forced to 1. |

## Bases and inheritance

Registered by `src/services/item/sh_item.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `isBase` | boolean | `false` | Marks the file as a parent for other items. A base is a template, not something to give out. |
| `base` | string | Automatic | Id of the parent base. Set it yourself when you need a specific parent. |

### How the base is chosen

1. If `isBase` is `true`, the file is a base and gets no automatic parent.
2. If `base` is a string, that id is the parent. If the parent is not registered yet, the item inherits nothing until it is. Children attach when the parent registers, even when it registers later.
3. Otherwise the framework picks one of these, but only if it is registered:
    - `base_apparel` when `apparelSlot` is a string.
    - `base_equipment` when `equipSlot` is a string.
    - `base_consumable` when `OnUse` is a function.
    - `base_item` in every other case.

If an item sets both `apparelSlot` and `equipSlot`, a warning prints and the default base is `base_apparel`. Set only one of them.

### Framework bases

| Base id | Parent | Adds | Also sets |
| --- | --- | --- | --- |
| `base_item` | none | Take (order 5, from an open container only), Store (25, to an open container), Drop (30), Split (40), and Market (45, installed by the marketing addon) | Nothing |
| `base_consumable` | `base_item` | Use (10). Allows the verb from a container. | Nothing |
| `base_equipment` | `base_item` | Equip (20), Unequip (10) | Nothing |
| `base_apparel` | `base_item` | Wear (20, allowed from a container), Take Off (10) | Nothing |
| `base_food` | `base_consumable` | Nothing beyond Use | `category` provision, `stackable`, `maxStack` 8, `dropOnDeath`, `actionLength` 3. Adds the need fields and `OnUse`, covered below. |
| `base_medical` | `base_consumable` | Nothing beyond Use | `category` medical, `maxStack` 6, `dropOnDeath`, `actionLength` 5, `health` 10, `healthCap` 1, `healingXP` 25. Adds `GetHealing` and `OnUse`. |
| `base_ammo` | `base_consumable` | Nothing beyond Use | `category` ammunition, `maxStack` 8, `dropOnDeath`, `actionLength` 1.5, `ammoType` "pistol", `ammoAmount` 30. Adds `OnUse`. |

The base files are in `src/items/base/`. Food, medical and ammo are the only framework bases that add fields of their own.

### Food fields

Read by `base_food` in `src/items/base/sh_base_food.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `hunger`, `thirst`, `energy` | number | `0` | Points restored on a 100-point meter. Negative values are allowed and take points away. |
| `health` | number | `0` | Flat health restored on top of the needs. |
| `useResult` | table | nil | Packaging left behind, as `{ [itemID] = count }`. Given to the user after a use. |
| `OnItemConsume(client)` | method | nil | Optional. Called after the food is consumed. |
| `GetStatEffects(client, entry, rowID)` | method | Built in | Point changes keyed by bar id. The inventory hover preview reads it. |

### Medical fields

Read by `base_medical` in `src/items/base/sh_base_medical.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `health` | number | `10` | Health restored per application. |
| `healthCap` | number | `1` | Share of maximum health this item can carry the user up to, as a fraction. |
| `healingXP` | number | `25` | Experience for a successful application, paid to `healingSkill` or the healing skill. |
| `GetHealing(client)` | method | Built in | Health this application would really restore, after the cap. |

### Ammo fields

Read by `base_ammo` in `src/items/base/sh_base_ammo.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `ammoType` | string | `"pistol"` | Engine ammo type the box feeds. An unknown type prints a warning and the box is kept. |
| `ammoAmount` | number | `30` | Rounds given to the reserve pool per box. |

### What does not inherit

- `name` and `description`. The loader sets them on every item, so a child always shows its own name unless it sets one.
- `stackable` and `maxStack`. Registration normalizes these before the parent is attached, so a derived item that does not set `stackable` registers as non-stackable. The food, medical and ammo bases restate them for this reason.
- Everything else inherits through the chain, including `category`, `model`, `actionLength`, `dropOnDeath`, `OnUse` and `actions`.

## Use

Read by `src/services/item/sv_item.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `OnUse` | function | nil | Makes the item usable. The server calls it as `ITEM:OnUse(client, entry, rowID)` when the Use timer ends. Return `false` when nothing applied. Without it, the Use request fails with `NOT_USEABLE`. |
| `consumeOnUse` | boolean | `true` | Set `false` to keep the row after a use that applied. |
| `actionLength` | number or function | `0` | Seconds the Use timer runs. `0` applies the use at once. A function is called with the user and returns the seconds. |
| `actionExtraTable` | table | nil | Look of the Use timer. See the keys below. |

`actionExtraTable` keys:

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `ActionTimeRemainingText` | string | "Using..." | Timer label. Text with no spaces that looks like a dotted key, such as `marauth.kit.x`, is ignored. |
| `ActionColor` | Color | nil | Timer bar color. |
| `CancelOnAnyMovement` | boolean | `true` | Whether moving cancels the timer. |

`actionExtraTable` applies to Use only. The Equip timer does not read it.

The server runs a use in this order:

1. `CanPlayerUseItem` runs. Return `false` to refuse with `USE_BLOCKED`.
2. The timer starts for `actionLength` seconds. A broken row, or a row in the middle of an exchange, cancels it.
3. When the timer ends, `OnUse` runs. Return `false` for not applied.
4. If the use applied and `consumeOnUse` is not `false`, the row is removed.
5. `OnItemUsed` runs with `bApplied`.

Failure codes from the Use request are `INVALID_PLAYER`, `NO_INVENTORY`, `NO_SUCH_ITEM`, `UNKNOWN_ITEM`, `NOT_USEABLE`, `ITEM_BROKEN` and `USE_BLOCKED`.

## Actions

Read by `marauth.item:CollectActions` in `src/services/item/sh_item.lua`. The inspect panel builds its buttons from it.

`ITEM.actions` is an array of action tables. Each one adds a verb to the item.

```lua
ITEM.actions = {
    {
        name  = "Inspect Seal",
        order = 35,
        OnCanRun = function(item, origin)
            return origin.kind == "backpack"
        end,
        OnRun = function(item, origin, ctx)
            marauth.inventory:RequestAction(ctx.rowID, "Inspect Seal")
        end,
        OnReceived = function(entry, client, rowID)
            if ( !IsValid(client) ) then return false, "INVALID_PLAYER" end

            client:EmitSound("buttons/button15.wav")

            return true
        end,
    },
}
```

### Action fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | Required | Action id. A derived item replaces an inherited verb by reusing its `name`. |
| `label` | string or function | `name` | Button text. A function is called as `label(definition, origin, context)`. A nil or non-string result falls back to `name`. |
| `order` | number | `50` | Sort order. Lower sorts first. The first button is the primary one. |
| `glyph` | string | By name | Icon name for the button. The base verbs have default icons. Other names draw no icon unless you set one. |
| `OnCanRun` | function | Shown | Client. Called as `OnCanRun(definition, origin, context)`. Return a truthy value to show the button. A `false` or nil result hides it. |
| `OnRun` | function | nil | Client. Called as `OnRun(definition, origin, context)` when the button is pressed. Usually it calls `marauth.inventory:RequestAction(context.rowID, name)`. |
| `OnReceived` | function | nil | Server. Called as `OnReceived(entry, client, rowID)`. `entry` is the row, not the definition. Return `false`, an optional failure code and an optional reason to refuse. Without it, the server refuses the request with `BAD_ACTION`. |
| `OnCanReceive` | function | nil | Server. Optional gate that runs before `OnReceived`. It is called with colon syntax, so the first argument is the action table, then `entry` and `client`. Return `false` to refuse. |
| `bAllowContainer` | boolean | `false` | Lets the verb run on a row inside an open container. The row moves to the backpack first, then `OnReceived` runs. Needs `OnReceived`. |

### Origin and context

`origin` describes where the row sits.

| Key | Type | Description |
| --- | --- | --- |
| `kind` | string | `backpack`, `container`, `equipment` or `apparel`. |
| `slot` | string | Equipment or apparel slot key. Set for `equipment` and `apparel`. |
| `miscIndex` | number | Misc slot index. Set for `equipment` in the misc slot. |

`context` describes the press.

| Key | Type | Description |
| --- | --- | --- |
| `panel` | Panel | The inspect panel that is open. |
| `rowID` | number | The row to act on. |
| `stackCount` | number | Rows in the stack, for backpack rows. |
| `bBroken` | boolean | `true` when the row is at zero condition. |

### Client and server split

1. `OnCanRun` and `OnRun` run on the client. They decide what to show and what to request.
2. `RequestAction` sends `inventory.performAction` with the row id and the action name.
3. The server checks that the caller owns the row and can interact. It then runs `CanPlayerPerformItemAction`, then `OnCanReceive` when set, then `OnReceived`.
4. A verb with `bAllowContainer` takes the other path. The storage service moves the row to the backpack, then runs the same `OnReceived`.

The base verbs follow this pattern. Their `OnRun` functions call the inventory or storage service. Only Use and Wear define `OnReceived`, because they are the two verbs that can also run from a container.

## Equipment and apparel

Read by `src/services/inventory/sv_meta.lua`, `src/services/item/sv_item.lua` and `src/services/character/sv_meta.lua`.

### Slots

Equipment slot keys, from `src/services/enums/sh_enums.lua`:

| Key | Notes |
| --- | --- |
| `primary` | One item. |
| `secondary` | One item. |
| `tertiary` | One item. |
| `armor` | One item. |
| `misc` | An array of 7 slots. Equip needs a `miscIndex`. |

Apparel slot keys:

| Key |
| --- |
| `head` |
| `face` |
| `eyes` |
| `torso` |
| `hands` |
| `legs` |
| `feet` |

### Equipment fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `equipSlot` | string | nil | Equipment slot the item goes in. Equipping into any other slot fails with `EQUIP_BLOCKED`. |
| `equipLength` | number or function | `2` | Seconds the Equip timer runs. A `function(client)` returning seconds is also accepted, for example a longer equip in combat. |
| `canUnequip` | method | nil | Called as `definition:canUnequip(owner, character, rowID, slotKey, miscIndex)`. Return `false`, and an optional reason, to block removal. Death drops and frisk use the same veto. |
| `playerModel` | string | nil | Replaces the wearer's model while equipped. The first equipped item that sets one wins, checked in this order: armor, primary, secondary, tertiary, misc. |

### Apparel fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `apparelSlot` | string | nil | Apparel slot the item is worn in. Wearing is immediate, with no timer. |
| `bCreationOutfit` | boolean | `false` | Offers the item as a starting garment for its apparel slot during character creation. |

### Appearance while worn

These fields apply while the item is worn or equipped. Each one can come from apparel, equipment, or both.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `playerBodygroups` | table | nil | Bodygroups applied to the wearer. Layers apply in order, and later layers win: flat entries first, then a `male` or `female` sub-table, then a sub-table keyed by the exact model path. Keys are a bodygroup index or its name. Values are numbers. |
| `proxyColors` | table | nil | Material proxy colors. Keys are proxy names such as `HeadGearColor`. Values are a Color or a Vector in 0 to 1. Apparel merges first, then equipment, so equipment wins. |

Example of the bodygroup layers:

```lua
ITEM.playerBodygroups = {
    visor = 1,
    male = {
        straps = 1,
    },
}
```

### Protection

These fields are read by the character's damage scaling and by the durability service. Hit groups are the `HITGROUP_*` enums. Worn apparel and the equipped armor slot are both read, and each field can appear on either kind of item.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `damageReduction` | table | nil | `{ [HITGROUP_*] = fraction }` of damage removed from a hit. |
| `hitGroupReduction` | table | nil | Same shape as `damageReduction`. The framework adds it to `damageReduction` and treats the two as one total. |
| `hitGroupMultiplier` | table | nil | `{ [HITGROUP_*] = fraction }` of damage that still lands. Clamped to 0 to 1, and multiplied after the reductions. |

The reductions from every worn apparel piece and the equipped armor add together, then the total is subtracted from 1. Multipliers multiply. A broken piece contributes nothing.

### Weapons

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `class` | string | nil | SWEP class the item gives when equipped. This is the weapon's class, not the item id. If the SWEP is not installed, the item gives no weapon and raises no error. |

```lua
-- gamemode/src/items/weapons/sh_example_rifle.lua
ITEM.name        = "Example Rifle"
ITEM.category    = MARAUTH_ITEM_WEAPON
ITEM.equipSlot   = MARAUTH_EQUIPMENT_PRIMARY
ITEM.class       = "tfa_example_rifle"
ITEM.model       = "models/weapons/w_example_rifle.mdl"
ITEM.equipLength = 1.5
ITEM.stackable   = false
```

### Cosmetic parts

`pacPart` and `pacData` attach a cosmetic part to the wearer. Read [PAC](../../libraries/marauth/pac.md) for the part spec, the bone names and how parts replicate.

## Durability

Registered by `src/services/durability/sh_durability.lua`. Costs are applied by `src/services/durability/sv_durability.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `noDurability` | boolean | `false` | Opts the item out of condition. Inherited, so a base can opt out a whole family. |
| `maxDurability` | number | `100` | Condition a new row starts at, and its ceiling. |
| `durabilityCosts` | table | nil | Costs per wear context: `{ [context] = points }`. |
| `durabilityLossOnUse` | number | nil | Shorthand cost for the `use` context. |
| `durabilityLossOnHit` | number | nil | Shorthand cost for the `melee` context. |
| `durabilityLossOnFire` | number | nil | Shorthand cost for the `fire` context. |
| `durabilityLossOnTool` | number | nil | Shorthand cost for the `tool` context. |
| `durabilityLossOnDamage` | number | nil | Shorthand cost for the `impact` context. |
| `durabilityContext` | string | `"use"` | Context the Use verb charges. A lockpick would set `"tool"`. |
| `GetDurabilityCost(context, client, rowID)` | method | nil | Return a number to price the work. Return nil to fall through to the declared costs. |
| `brokenVariant` | string | nil | Item id left on the body when an issued row dies. Only read by death drops. It is ignored unless that item exists. |

Costs resolve in this order, and the first answer wins: `GetDurabilityCost`, then `durabilityCosts`, then the shorthand field, then the framework default.

Framework defaults per context:

| Context | Default cost | Shorthand field |
| --- | --- | --- |
| `use` | 0 | `durabilityLossOnUse` |
| `melee` | 1 | `durabilityLossOnHit` |
| `fire` | 0.1 | `durabilityLossOnFire` |
| `tool` | 0 | `durabilityLossOnTool` |
| `impact` | 0.5 | `durabilityLossOnDamage` |

Impact costs scale with damage. A hit of 25 counts as one impact charge. Harder or softer hits scale from there, clamped between 0.25 and 4 times the cost.

An item is tracked, and shows a condition, when it does not set `noDurability` and is not a base, and it also meets one of these:

- It sets `maxDurability`, `durabilityCosts`, a shorthand cost or a `GetDurabilityCost` method.
- It has an `equipSlot` or an `apparelSlot`.
- It has a Use verb and `consumeOnUse` is `false`.

An untracked item costs nothing in every context.

Condition is stored on the row, not the definition. A row at zero is broken. It stays in the inventory and keeps its data. Use and Equip refuse it with `ITEM_BROKEN`, and the Use, Equip and Wear verbs hide on a broken row.

## Death, market and trade flags

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `dropOnDeath` | boolean | `false` | The item stays on the body when the owner dies, and can be searched there. The food, medical and ammo bases set it to `true`. |
| `permanent` | boolean | `false` | The item cannot be dropped, sold, frisked or death dropped. The Drop verb is hidden. The server refuses a drop with `DROP_BOUND`. |
| `soulBound` | boolean | `false` | Same checks as `permanent`. Both flags are read in the same places. |
| `canMarketDisplay` | boolean | `false` | The item can go on show in a market listing with no buyer. Meant for things like a posted notice. |
| `canConfiscate` | boolean | `false` | Marks the item as contraband. The admin inventory commands with the illegal-only filter pick it up, and the market can confiscate it. |

`permanent` and `soulBound` also block the Market verb, so these items never reach a listing.

## Per-row and per-definition data

Some values belong to the definition, and some belong to each row.

| Kind | Where it lives | How you set it | How you read it |
| --- | --- | --- | --- |
| Definition | The registered `ITEM` table | Edit the file and reload | Read the field directly, or use `marauth.item:Get(id)` |
| Row | The `marauth_items` row for one instance | Pass `data` to `client:GiveItem(class, count, data)` or `GiveItemEquipped` or `GiveItemWorn` | `marauth.item.row:GetData(rowID)` |

Row data is written with `marauth.item.row:UpdateData(rowID, data)` on the server. Keys the framework itself writes or reads:

| Key | Set by | Meaning |
| --- | --- | --- |
| `bIssued` | The issue flow | The row came from the faction or class loadout. |
| `durability` | The durability service | The row's condition. Written once the row takes wear, so a missing value means untouched. |
| `blueprintID` | Your code, when one row should teach a different blueprint | The crafting addon checks it before the definition's `blueprintID`. |

`ITEM:GetData` and `ITEM:SetData` read and write a per-definition table, not row data. `GetData` returns the fallback until `SetData` has stored a value.

## Issued items

Issued items come from the `issuedItems` list on a faction and on a class. Read [Factions and Classes](02-factions-and-classes.md) for the list. An entry is a class id, or `{ class = "...", count = N }`. For the same class, the class count overrides the faction count. Read by `src/services/item/sh_item.lua`, and issued by `src/services/item/sv_item.lua`.

- Each issued row gets `bIssued = true` as row data.
- Equipment goes into its equipment slot, and apparel goes into its apparel slot.
- If the backpack has no room, the row is deleted and a warning prints.
- If no misc slot is free, the row stays loose in the backpack.
- An issued row cannot be dropped (`ISSUED_NO_DROP`), swapped out of an equipment slot (`ISSUED_NO_UNEQUIP`) or sold.
- The `CanKeepIssuedItem` hook decides whether a row survives a strip or a refresh.

## Crafting, breakdown and cooking fields

These fields belong to the crafting addons. Read [Crafting](07-crafting.md) for how recipes, workbenches and repair work.

### Recipes

Read by `src/services/crafting/sh_recipes.lua` and by the crafting addon.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `craftingRecipe` | table | nil | Ingredients as `{ [class] = count }`. An item with a recipe can be crafted. |
| `craftingTools` | table | nil | Tools the craft needs. They are not used up. |
| `craftingGiveBack` | table | nil | Inputs handed back to the crafter. |
| `craftingReturnInputs` | table | nil | Extra input returns, read alongside `craftingGiveBack`. |
| `craftingScalableInputs` | table | nil | Ingredient classes whose count scales with the cost multiplier. |
| `craftingReusableTool` | boolean | `false` | On an input item. When the recipe returns that same item, it counts as a reusable tool. |
| `craftingOutputCount` | number | `1` | Copies of the item one craft makes. |
| `craftingCategory` | string | `category` | Category the recipe is listed under. |
| `craftingSkill` | string | nil | Skill the recipe is gated behind and trains. Workbenches default to the `"crafting"` key when this is nil. |
| `craftingSkillLevel` | number | nil | Skill level needed to craft. |
| `craftingXP` | number | nil | Experience paid to `craftingSkill` on a completed craft. |
| `craftingBlueprint` | string | nil | Blueprint the recipe belongs to. |
| `craftingWorkbenches` | table | `{ [craftingSkill or "crafting"] = true }` | Workbench keys that can run the recipe. |
| `craftTime` | number | `5` | Seconds a craft takes. |
| `repairMaterials` | table | Derived | Materials a repair uses. Without it, the repair uses the recipe's material ingredients. Read by the crafting ecosystem. |
| `blueprintID` | string | nil | Blueprint a blueprint item teaches. Read by the crafting addon. |

### Breakdown

Read by the `crafting_ecosystem` addon.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `breakdownResult` | table | nil | Items a breakdown returns, as `{ [class] = count }`. Its presence makes the item breakable. |
| `breakdownSound` | string | nil | Sound played when the breakdown finishes. |
| `scavengeSkill` | string | `MARAUTH_CONFIG_SKILL_SCAVENGING` | Skill the breakdown trains. |
| `scavengeXP` | number | nil | Experience the breakdown pays. |

### Cooking

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `useResult` | table | nil | Packaging that a cooking recipe leaves behind, read from each ingredient. The food base also reads it on Use. |

## Near death, water, radio and eyesight fields

These fields belong to addons. Each one is read by that addon only.

### Near death

Read by the `near_death` addon. A casualty's state decides whether an item stabilises them or raises them.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bNearDeathStabilise` | boolean | `false` | Stabilises a casualty who is not yet stable. |
| `bNearDeathRaise` | boolean | `false` | Raises a stabilised casualty. |
| `bNearDeathRaiseUnstable` | boolean | `false` | With `bNearDeathRaise`, also raises a casualty who is not stable. |
| `nearDeathLength` | number or function | nil | Seconds the treatment timer runs. A function is called with the medic. |
| `nearDeathRaiseLength` | number or function | nil | Seconds for a raise. Used in place of `nearDeathLength` when raising. |
| `nearDeathReviveHealth` | number | nil | Health passed to the raise. |
| `nearDeathLabel` | string | "Performing CPR..." or "Reviving..." | Timer label. |
| `nearDeathColor` | Color | Blood color | Color of the treatment timer. |
| `bNearDeathConsume` | boolean | `true` | `false` keeps the item after treatment. |

### Water sources

Read by the `water_sources` addon.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `fillsInto` | string | nil | Item id the container becomes when filled at a sink. |
| `fillsIntoClean` | string | nil | Item id the container becomes when filled at a clean source. Falls back to `fillsInto`. |

### Radio and eyesight

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bIsRadio` | boolean | `false` | Marks an equipped item as a radio. Read by the `radio` addon. |
| `correctsVision` | boolean | `false` | Worn vision correction. Read by the `eyesight` addon. |

## Full example

This helmet is adapted from the HL2RP apparel files and renamed for a generic schema. It uses most of the fields above.

```lua
-- gamemode/src/items/apparel/sh_field_helmet.lua
ITEM.name        = "Field Helmet"
ITEM.description = "A scuffed helmet with a cracked visor. It turns aside some of what comes at the head."

ITEM.category    = MARAUTH_ITEM_APPAREL
ITEM.apparelSlot = MARAUTH_APPAREL_HEAD

ITEM.model  = "models/example/field_helmet.mdl"
ITEM.skin   = 0
ITEM.width  = 2
ITEM.height = 2

ITEM.iconCamData = {
    pos    = Vector(0, 8, 6),
    ang    = Angle(0, 180, 0),
    entAng = Angle(0, 90, 0),
    fov    = 22,
}

ITEM.stackable   = false
ITEM.dropOnDeath = true

ITEM.playerBodygroups = {
    visor = 1,
    male = {
        straps = 1,
    },
}

ITEM.proxyColors = {
    HeadGearColor = Color(96, 102, 88),
}

ITEM.damageReduction = {
    [HITGROUP_HEAD] = 0.35,
}

ITEM.maxDurability = 80
ITEM.durabilityCosts = {
    [MARAUTH_DURABILITY_CONTEXT_IMPACT] = 0.75,
}
ITEM.brokenVariant = "field_helmet_cracked"

ITEM.canConfiscate = false
```

Give it out with `client:GiveItemWorn("field_helmet", MARAUTH_APPAREL_HEAD)`, or put it in the backpack with `client:GiveItem("field_helmet")` and let the player wear it.

## Related hooks

Every hook below runs on the server unless the table says otherwise. A `false` return refuses the action. Read [the hooks index](../../hooks/index.md) for the full list.

| Hook | Arguments | Fires |
| --- | --- | --- |
| `OnItemRegistered` (shared) | `(itemTable)` | After each item registers, including on reload. |
| `CanPlayerUseItem` | `(client, definition, rowID)` | Before a Use timer starts. Return `false` with a reason to refuse. |
| `OnItemUsed` | `(client, definition, entry, rowID, bApplied)` | After a Use finishes. `bApplied` is `false` when `OnUse` returned `false`. |
| `CanPlayerEquipItem` | `(client, definition, rowID, slotKey, miscIndex)` | Before an Equip timer starts. |
| `OnItemEquipped` | `(inventory, definition, rowID, slotKey, miscIndex)` | After a row lands in an equipment slot. |
| `OnItemUnequipped` | `(inventory, definition, rowID, slotKey, miscIndex)` | After a row leaves an equipment slot. |
| `CanPlayerWearItem` | `(client, definition, rowID, slotKey)` | Before apparel is worn. |
| `OnApparelWorn` | `(inventory, definition, rowID, slotKey)` | After apparel is worn. |
| `OnApparelRemoved` | `(inventory, definition, rowID, slotKey)` | After apparel comes off. |
| `CanPlayerDropItem` | `(client, definition, rowID)` | Before a row is dropped from the backpack or a slot. |
| `OnItemDropped` | `(owner, definition, count, extras, entity)` | After a drop spawns its world entity. |
| `CanPlayerPickUpItem` | `(client, entity)` | Before a world item is picked up. |
| `OnItemPickedUp` | `(client, definition, rowCount, extras, entity)` | After a world item is picked up. |
| `CanPlayerPerformItemAction` | `(client, item, actionName)` | Before a server action runs. `item` is the row. |
| `CanKeepIssuedItem` | `(character, rowID, current)` | When issued rows are stripped or reconciled. Return `true` to keep the row. |
| `OnItemBroken` | `(client, definition, rowID, context)` | When a row reaches zero condition. |
| `OnItemDurabilityChanged` | `(client, definition, rowID, updated, previous, context)` | When a row's condition changes. |
| `ModifyItemWearCost` | `(client, definition, rowID, context, cost)` | Before a wear cost is applied. Return a number to replace the cost. |
| `OnInventoryChanged` | `(inventory)` | After an inventory changes. |
| `OnStaffItemGiven` | `(caller, target, definition, count)` | After staff give an item through the admin tools. |

## Notes

- **Item files reach clients.** The loader includes each file as shared. Keep secret answers, server-only rolls and anything a player should not read out of `ITEM` functions. Put that logic on the server.
- **Server actions must check everything.** `OnRun` is client code, and anyone can send a request. The server checks that the caller owns the row and may interact, but your `OnReceived` must still check the state it depends on.
- **Stacking has to be restated.** A derived item must set `stackable` itself. Otherwise it registers as non-stackable, even when its base is stackable.
- **Pick one slot kind.** An item that sets both `apparelSlot` and `equipSlot` gets a warning, and its default base is `base_apparel`.
- **Equip and Use have separate timers.** The Equip timer reads `equipLength`, not `actionLength`. `actionLength` only affects the Use timer. Near-death timers read their own `nearDeath*` fields.
- **`OnCanReceive` gets the action first.** It is called with colon syntax, so the first argument is the action table. Declare it as `function(action, entry, client)` and do not expect the row first.
- **Unknown fields do nothing.** Some schema files set fields that no framework code reads, such as `level`, `store` and `worth` on the barber kit and the HL2RP armor files. Remove fields that do nothing so the next author is not misled.
- **Reload behavior.** A refresh skips item files that have not changed. Registering an item again replaces the entry with the same id. Registering a base again re-attaches the items that name it as their parent.
- **Drop flags.** `permanent` and `soulBound` hide the Drop verb and block the server drop. Issued rows cannot be dropped either, and their reason is `ISSUED_NO_DROP`.
- **Broken rows stay.** A broken row keeps its place in the inventory and its data. It is not deleted. Use and Equip refuse it until it is repaired.
- **Hook argument order varies.** One unequip path in the inventory service passes the previous definition and the previous row id where the other paths pass the definition and row id. Check the argument list in the table above against the call you are hooking.
