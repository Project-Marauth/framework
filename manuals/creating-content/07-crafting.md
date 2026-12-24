# Crafting

Crafting has three kinds of definition: **recipes** (what a craft consumes and makes), **workbenches** (the stations that run recipes) and **blueprints** (the design a character must learn before it can craft some recipes). The crafting service in `src/services/crafting/` stores them in `marauth.crafting.recipes`, `marauth.crafting.workbenches` and `marauth.crafting.blueprints`. The framework never reads recipes out of item files by itself. Your schema's addon does that: it passes each item to `marauth.crafting:NormalizeItem` and hands the result to `marauth.crafting:RegisterRecipe`. You can also skip items and pass a plain table to `RegisterRecipe`. Repair and cooking live in `addons/crafting/` and have their own registries.

## Minimal example

Put this in an addon's `shared/` folder (see [Addons and file loading](../03-addons-and-file-loading.md)). The `bandage` and `cloth` items must already be registered.

```lua
local ADDON = ADDON

--- Registers one bench and one recipe once every item exists.
---@realm shared
function ADDON:OnSchemaLoaded()
    marauth.crafting:RegisterWorkbench("crafting", {
        name = "Crafting Bench",
        model = "models/props_c17/furnituretable002a.mdl",
    })

    marauth.crafting:RegisterRecipe("bandage", {
        ingredients = { cloth = 2 },
        outputs = { bandage = 1 },
        workbenches = { crafting = true },
    }, "my_schema")
end
```

## Recipes

A recipe is registered under an ID, and that ID should be the item's own ID. The hl2rp schema declares recipes on its item files and lets an addon convert them. The fields below are the item fields that `NormalizeItem` reads. The table after them lists the fields a recipe holds once it is registered.

### Item fields

`NormalizeItem(definition)` returns `nil` when `craftingRecipe` is missing or empty.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `craftingRecipe` | table | none, required | Consumed inputs, `{ [class] = count }`. |
| `craftingTools` | table | `{}` | Tools, `{ [class] = count }`. A tool is not consumed. It stays out of the backpack while the craft is queued and wears down at claim. |
| `craftingGiveBack` | table | `{}` | Items returned when the craft finishes, `{ [class] = count }`. See the give-back rules below. |
| `craftingReturnInputs` | table | `{}` | Returned class mapped to the consumed class whose quantity scales it, `{ [returned] = consumed }`. |
| `craftingScalableInputs` | table | `{}` | Input classes that cost more at low skill, `{ [class] = true }`. |
| `craftingOutputCount` | number | `1` | How many of the item one craft makes. Floored, minimum 1. |
| `craftingCategory` | string | the item's `category` | Group label shown in the recipe list. |
| `craftingSkill` | string | `nil` | Skill that gates and pays the craft. It must be a registered skill. |
| `craftingSkillLevel` | number | `1` | Skill level needed to start the craft. |
| `craftingXP` | number | `0` | Skill experience paid when the craft is claimed. |
| `craftingWorkbenches` | table | `{ [craftingSkill or "crafting"] = true }` | Workbench IDs the craft runs at, `{ [id] = true }`. |
| `craftingBlueprint` | string | `nil` | Blueprint ID the character must know before the craft starts. |
| `craftTime` | number | `5` | Seconds per craft. |
| `craftingReusableTool` | boolean | `nil` | Set on an item that another recipe gives back. See the give-back rules. |

`name`, `description` and `model` are copied onto the recipe. The output is the item itself, `{ [id] = craftingOutputCount }`.

Real hl2rp item files set these fields. `food_breadroll` is a cooking recipe with two materials:

```lua
ITEM.craftingCategory = "Ingredients"
ITEM.craftingRecipe = {
    mat_dough = 1,
    mat_margarine = 1,
}
ITEM.craftingSkill = "cooking"
ITEM.craftingSkillLevel = 1
ITEM.craftingXP = 64
```

`ammo_crossbowbolt` is a crafting recipe that consumes steel and a reusable tool:

```lua
ITEM.craftingCategory = "Ammunition"
ITEM.craftingRecipe = {
    mat_steel = 6,
    weapon_bcd = 1,
}
ITEM.craftingGiveBack = {
    weapon_bcd = 1,
}
ITEM.craftingSkill = "crafting"
ITEM.craftingSkillLevel = 80
ITEM.craftingXP = 400
```

#### Give-back rules

For each class in `craftingGiveBack`, `NormalizeItem` checks the count against `craftingRecipe`:

- **Count equals the input count, and the class is a tool.** The class is a tool when it is in `craftingTools` or its item sets `craftingReusableTool`. It is not consumed. It returns at claim.
- **Count equals the input count, and the class is not a tool.** The class becomes a return that scales with that input.
- **Count differs from the input count.** The class is a fixed return.

`food_cookedhumanmeat` lists `junk_skillet` in both `craftingRecipe` and `craftingGiveBack`. The skillet is a tool, not a consumed input, because the hl2rp content addon sets `craftingReusableTool` on it.

### Recipe registry fields

These are the fields `RegisterRecipe(id, definition, source)` stores. It copies the table and fills the defaults below.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | the ID | Recipe title. |
| `description` | string | `nil` | Text on the detail panel. |
| `model` | string | `nil` | Read only to tell recipe versions apart. The preview shows the output item's model. |
| `category` | string | `nil` | Group label shown above the title. |
| `ingredients` | table | `{}` | Consumed inputs, `{ [class] = count }`. Each count is a whole number from 1 to 1024. |
| `tools` | table | `{}` | Tools, `{ [class] = count }`. Each count is a whole number from 1 to 1024. |
| `outputs` | table | `{ [id] = 1 }` | Items made, `{ [class] = count }`. Must not be empty. |
| `returns` | table | `{}` | Fixed returns, `{ [class] = count }`. |
| `returnInputs` | table | `{}` | Returned class mapped to consumed class. Both must exist in `returns` and `ingredients`. |
| `scalableInputs` | table | `{}` | Ingredient classes priced by skill, `{ [class] = true }`. Each must be an ingredient. |
| `workbenches` | table | `{}` | Workbench IDs, `{ [id] = true }`. Must not be empty. |
| `craftingSkill` | string | `nil` | Skill. It must be registered. |
| `craftingSkillLevel` | number | `1` | Minimum skill level. Clamped to at least 1. |
| `craftingXP` | number | `0` | XP paid at claim. Clamped to at least 0. |
| `duration` | number | `5` | Seconds per craft. Clamped to at least 1. |
| `blueprint` | string | `nil` | Blueprint ID the character must know. It must be registered. |
| `repeatGroup` | string | the recipe ID | Recipes that share this value share repeat fatigue in the progression service. Use it for colour variants of one item. |
| `source` | string | `"framework"` | Owning package, used by `RemoveRecipesBySource`. The third argument to `RegisterRecipe` wins over this field. |

`RegisterRecipe` returns `false` and changes nothing when the ID is empty, the definition is not a table, a count in `ingredients`, `tools`, `outputs` or `returns` is not a whole number from 1 to 1024, `outputs` is empty, or a duration, skill level or XP is not a finite number. It does not print a warning, so check the return value.

## Workbenches

A workbench is a crafting capability group, such as "the bench that can repair". A station entity points at one with its `stationID`, and recipes list the workbench IDs they run at. hl2rp's placed bench sets `ENT.stationID = "crafting"` on a child of `marauth_crafting_station`.

### RegisterWorkbench

`marauth.crafting:RegisterWorkbench(id, definition)` stores a copy under `id` and sets `id` and `uniqueID` on it. It returns `false` when the ID is empty or the definition is not a table.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | the ID | Name in the station's service list and in recipe station lists. |
| `model` | string | `models/props_combine/combine_interface001.mdl` | Model of a placed station. The fallback is applied by the station entity, not the registry. |
| `scale` | number | `1` | Model scale. Applied only when above 0 and not 1. |
| `bRepair` | boolean | `nil` | Offers item repair at this station. |
| `bResearch` | boolean | `nil` | Offers research and reverse engineering at this station. |
| `CanUse` | function | `nil` | `CanUse(client, station)`. Return `false` to deny use with `ACCESS_DENIED`. |

hl2rp's crafting bench, with its `skill` key left out because nothing reads it:

```lua
marauth.crafting:RegisterWorkbench("crafting", {
    name = "Crafting Bench",
    model = "models/willardnetworks/skills/craftingstation.mdl",
    bRepair = true,
    bResearch = true,
})
```

### RegisterWorkbenchAlias

`marauth.crafting:RegisterWorkbenchAlias(id, target)` points a retired ID at the workbench that replaced it. Stations placed under the old ID then resolve to the new one through `ResolveWorkbenchID`.

| Argument | Type | Description |
| --- | --- | --- |
| `id` | string | The retired workbench ID. |
| `target` | string | The live workbench ID. Must not equal `id`. |

The call returns `false` when either argument is empty, or when they match. It also removes any workbench registered under `id`. hl2rp retires four old bench IDs to `crafting`:

```lua
local RETIRED_STATIONS = { "chemistry", "healing", "repair", "weapon_bench" }

for _, id in ipairs(RETIRED_STATIONS) do marauth.crafting:RegisterWorkbenchAlias(id, "crafting") end
```

## Blueprints

A blueprint is a design a character studies once. A recipe with `craftingBlueprint` cannot start until the character knows that blueprint. The framework stores and gates blueprints. Your schema decides how characters get them, for example from an item, from loot or from research.

### RegisterBlueprint

`marauth.crafting:RegisterBlueprint(id, definition, source)` stores a copy under `id`. It returns `false` when the ID is empty or the definition is not a table.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | `nil` | Title in the study prompt and the recipe detail. The UI falls back to the ID. |
| `item` | string | `nil` | Item class given when research or reverse engineering draws up the design. |
| `recipe` | string | `nil` | Recipe ID. Its skill and level set the research requirement, and its XP sets the research reward. |
| `aliases` | table | `{}` | Older blueprint IDs, as a list. A character who knows any of them also knows this blueprint. |
| `studyTime` | number | `60` | Seconds to study the blueprint item. |
| `consume` | boolean | `true` | Set to `false` to keep the blueprint item after study. |
| `source` | string | `"framework"` | Owning package. The third argument wins over this field. |

hl2rp registers one blueprint for a family of colour variants and lists the older IDs as aliases:

```lua
marauth.crafting:RegisterBlueprint(id, {
    name = name .. " Blueprint",
    item = id,
    recipe = variants[1].id,
    aliases = aliases,
}, "hl2rp")
```

### Blueprint items

A blueprint item carries `blueprintID`. Its `OnUse` calls `LearnBlueprint`, which studies the item and consumes it only when the learning and the inventory removal commit together. Return `false` from `OnUse` so the Use verb does not also consume it.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `blueprintID` | string | `nil` | Blueprint this item teaches. The framework also accepts a `blueprint` field and a `blueprintID` on the backpack row. |

```lua
ITEM.name = "Stewed Meat Blueprint"
ITEM.description = "A technical design for stewed meat. Learn it permanently for this character."
ITEM.model = "models/props_lab/clipboard.mdl"
ITEM.category = MARAUTH_ITEM_DOCUMENT
ITEM.stackable = false
ITEM.dropOnDeath = true
ITEM.blueprintID = "blueprint_stewedmeat"

function ITEM:OnUse(client, entry, rowID)
    if ( SERVER ) then marauth.crafting:LearnBlueprint(client, rowID) end

    return false
end
```

## Repair

Repair is a service, not a registry. A station with `bRepair` lets a player restore a worn backpack item to full condition for materials. Nothing is registered for it. You set the station flag, and you can set the item's materials. The code is in `addons/crafting/server/ecosystem/repair.lua`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bRepair` (workbench) | boolean | `nil` | Must be `true` for repair to run at that station. |
| `repairMaterials` (item) | table | `nil` | Exact materials, `{ [class] = count }`. Replaces the default list. The counts are full costs. |
| `craftingRecipe` (item) | table | none | Used when `repairMaterials` is not set. Each entry counts as a repair material when its item category is `material` and its class is not in `craftingGiveBack`. |

Repair follows these rules:

- Only a row with condition above 0 and below its maximum can be repaired. A broken row (0) cannot.
- The operation takes 5 seconds, labelled "Repairing...". It cancels when the player moves.
- Each material costs `floor(count * 0.5 * (1 - value / maximum))`. A cost that rounds to 0 is dropped.
- Materials come from other backpack rows. The item being repaired is not consumed.
- On completion, the condition is set to the maximum, and `OnItemDurabilityChanged` fires with context `repair`.

The purple trench coat (`torso_trench_purple`) has four materials in its `craftingRecipe`: `mat_aramidfiber` 2, `mat_leather` 6, `mat_cloth` 8 and `mat_sewingthread` 4. Its `buttoned_beige` entry is apparel, so it is not a material. At 50 of 100 condition, the repair costs 1 leather, 2 cloth and 1 sewing thread. The 2 aramid fiber round down to 0 and are dropped.

## Cooking

Cooking has two registries on `marauth.crafting.cooking`, cookware and preparations, declared in `addons/crafting/shared/ecosystem/registry.lua`, plus a few settings fields. None of them read item recipes. Cookware turns one item into a portable station. A preparation turns one ingredient into another at a station. Meals combine food, an optional drink and an optional extra. A recipe that cooks lists the cookware's station ID in its `workbenches`, so cookware and recipes connect through workbench IDs.

### RegisterCookware

`marauth.crafting.cooking:RegisterCookware(id, definition)` registers a station that deploys from an item. `id` is the station ID, and it must also be a registered workbench. The call returns `false` unless `item` is a string.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `item` | string | none, required | Item class that deploys as this station. |

Registering cookware adds a "Place Cookware" action to the item, from the backpack only. Deploying spawns a `marauth_portable_cookware` in front of the player. The player must aim at a surface within 96 units, and the item's condition must not be broken. The station keeps the original item row. Using the station opens the crafting workspace for its workbench.

```lua
marauth.crafting.cooking:RegisterCookware("skillet", { item = "junk_skillet" })
```

### RegisterPreparation

`marauth.crafting.cooking:RegisterPreparation(id, definition)` registers a transform. The call returns `false` unless `input` and `output` are strings. The player picks an ingredient row whose item class equals `input`, and the row is consumed.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `input` | string | none, required | Item class consumed. |
| `output` | string | none, required | Item class given back. |
| `count` | number | `1` | How many outputs are given. |
| `duration` | number | `3` | Seconds to prepare. |
| `station` | string | `"food_preparation"` | Workbench ID the player must use. |
| `skill` | string | `nil` | Skill that gates and pays the preparation. |
| `level` | number | `1` | Skill level needed. Checked only when `skill` is set. |
| `xp` | number | `0` | Skill XP paid on completion. Nothing is paid without `skill`. |

hl2rp's bread slicing is a preparation:

```lua
cooking:RegisterPreparation("bread_slicing", {
    input = "food_breadroll",
    output = "food_breadslice",
    count = 6,
    duration = 3,
    skill = "cooking",
    level = 1,
    xp = 24,
    station = "food_preparation",
})
```

### Cooking settings

These fields on `marauth.crafting.cooking` control meal composing. Set them in your schema.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `mealClass` | string | `nil` | Item class of a composed meal. Composing is refused until it names a registered item. |
| `mealStation` | string | `"food_preparation"` | Workbench where meals are composed. |
| `mealBenefit` | number | `0.2` | Share added to the positive hunger and thirst of a meal. |
| `skill` | string | `"cooking"` | Skill used for meal XP and the extra-ingredient gate. |
| `mealDuration` | number | `3` | Seconds to compose a meal. |
| `mealXP` | number | `0` | Skill XP paid per composed meal. |
| `extraLevel` | number | `90` | Skill level needed to add an extra ingredient. |

hl2rp sets `mealClass = "food_composed_meal"`, `mealStation = "food_preparation"` and `mealBenefit = 0.2`.

### Meal item fields

These fields on the items that go into a meal are read by `ComposeMeal`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `bMealFood` | boolean | `nil` | The item can be the food of a meal. |
| `bMealDrink` | boolean | `nil` | The item can be the drink of a meal. |
| `bMealExtra` | boolean | `nil` | The item can be the extra ingredient. hl2rp sets it on dried spices, dried herbs and salt. |
| `useResult` | table | `nil` | Packaging given back for each ingredient used in a meal, `{ [class] = count }`. |
| `hunger` | number | `0` | Hunger value added to the meal. Read from the food and drink items. |
| `thirst` | number | `0` | Thirst value added to the meal. Read from the food and drink items. |

## Full example

This example uses generic names. It is one item file and one addon file. The blueprint item is the one shown under [Blueprint items](#blueprint-items). The items `food_rawmeat` and `tool_skillet` must also be registered.

The item file is `gamemode/src/items/food/sh_food_stewedmeat.lua`:

```lua
ITEM.name = "Stewed Meat"
ITEM.description = "Meat simmered in a pan until it falls apart."

ITEM.base = "base_food"
ITEM.category = MARAUTH_ITEM_PROVISION
ITEM.model = "models/mosi/fnv/props/food/moleratsteak.mdl"
ITEM.dropOnDeath = true

ITEM.hunger = 20
ITEM.thirst = -8

ITEM.craftingCategory = "Meats"
ITEM.craftingRecipe = {
    food_rawmeat = 1,
    tool_skillet = 1,
}
ITEM.craftingGiveBack = {
    tool_skillet = 1,
}
ITEM.craftingWorkbenches = {
    cooking_stove = true,
    skillet = true,
}
ITEM.craftingSkill = "cooking"
ITEM.craftingSkillLevel = 20
ITEM.craftingXP = 148
ITEM.craftingBlueprint = "blueprint_stewedmeat"
ITEM.craftTime = 15
```

The addon file is `gamemode/addons/my_crafting/shared/content.lua`:

```lua
local ADDON = ADDON

--- Rebuilds this schema's stations, cookware, blueprints and recipes once every item, skill and companion addon has loaded.
---@realm shared
function ADDON:OnSchemaLoaded()
    marauth.crafting:RemoveRecipesBySource("my_schema")

    marauth.crafting:RegisterWorkbench("crafting", {
        name = "Crafting Bench",
        model = "models/props_c17/furnituretable002a.mdl",
        bRepair = true,
        bResearch = true,
    })

    marauth.crafting:RegisterWorkbench("cooking_stove", {
        name = "Cooking Stove",
        model = "models/props_c17/furniturestove001a.mdl",
    })

    marauth.crafting:RegisterWorkbench("skillet", {
        name = "Skillet",
        model = "models/props_c17/metalPot002a.mdl",
    })

    marauth.crafting:RegisterWorkbenchAlias("old_bench", "crafting")

    marauth.crafting.cooking:RegisterCookware("skillet", { item = "tool_skillet" })

    local tool = marauth.item:Get("tool_skillet")
    if ( tool ) then tool.craftingReusableTool = true end

    marauth.crafting:RegisterBlueprint("blueprint_stewedmeat", {
        name = "Stewed Meat Blueprint",
        item = "blueprint_stewedmeat",
        recipe = "food_stewedmeat",
        studyTime = 60,
    }, "my_schema")

    local ids = table.GetKeys(marauth.item:GetAll())
    table.sort(ids)

    for _, id in ipairs(ids) do
        local recipe = marauth.crafting:NormalizeItem(marauth.item:Get(id))
        if ( recipe ) then marauth.crafting:RegisterRecipe(id, recipe, "my_schema") end
    end

    for _, issue in ipairs(marauth.crafting:ValidateRecipes("my_schema")) do
        marauth.util:PrintWarning("[Crafting] " .. issue.recipeID .. " has an unresolved " .. issue.field .. ": " .. issue.reference)
    end
end
```

## Related hooks

Every hook here runs on the server unless the realm column says otherwise. See the [hooks index](../../hooks/index.md) for the full list.

| Hook | Realm | Arguments | When it fires |
| --- | --- | --- | --- |
| `CanPlayerStartCraft` | server | `client, station, recipeID, count` | Before a submission is quoted. Return `false`, optionally with a reason string, to refuse it. |
| `ModifyCraftDuration` | server | `client, station, recipeID, duration` | When each job is queued. Return a number of seconds to replace the duration. |
| `ModifyCraftOutputs` | server | `client, station, job, outputs` | When a finished job is claimed. Return `{ [class] = count }` to replace the outputs. Invalid entries are dropped, and the original outputs stay when none are valid. |
| `OnCraftingClaimed` | server | `client, station, completed` | After a claim commits. `completed` is an array of the finished jobs. |
| `OnBlueprintLearned` | server | `client, id, blueprint` | After a study commits. |
| `OnBlueprintResearched` | server | `client, id, blueprint, bFirst` | After research draws up a blueprint item. `bFirst` is true the first time the design is worked out. |
| `OnItemReverseEngineered` | server | `client, definition, id, blueprint, bFirst` | After reverse engineering takes an item apart. `bFirst` is true the first time the design is worked out. |
| `OnItemDurabilityChanged` | server | `client, definition, rowID, updated, previous, context` | When a claim wears a tool (context `crafting`) or a repair restores an item (context `repair`). |
| `OnCraftingRepairQuoted` | client | `station, bAllowed, quote, code` | When the server answers a repair quote. |
| `OnSchemaLoaded` | shared | none | After the schema and every addon's items are mounted. Register recipes and blueprints here. |

## Notes

- **Nothing reads item recipes on its own.** `NormalizeItem` runs only where your addon calls it. Without that call, `craftingRecipe` on an item does nothing, except that repair reads it.
- **Register in `OnSchemaLoaded`.** Items and skills must exist first. `NormalizeItem` copies the item's values when it runs, so later edits to the item do not reach its recipe. Call `RemoveRecipesBySource(source)` first, so a rebuild replaces only your own recipes and blueprints. That call also removes blueprints with the same source.
- **Use the item's ID as the recipe ID.** `NormalizeItem` makes the output `{ [item id] = count }`. Register the recipe under that same ID, as the examples do, so the recipe ID and its output name the same item.
- **Registering the same ID replaces the old entry silently.** This applies to recipes, workbenches and blueprints.
- **Validation checks references, not logic.** `ValidateRecipes(source)` checks that each item, workbench, skill and blueprint exists, and that `returnInputs` and `scalableInputs` line up. It resets and sets `bInvalid` on each recipe, so do not set that field yourself. An invalid recipe cannot start (`INVALID_RECIPE`), and its queued jobs are refunded the next time the owner claims at a compatible bench. Call it after all registries are filled.
- **Use live workbench IDs.** `ValidateRecipes` accepts a retired ID, because it resolves through the alias. `Quote` compares the station's resolved ID against the raw keys, so a retired key reports `WRONG_STATION` at every bench.
- **Aliases resolve one step.** Point an alias at a live workbench, not at another alias. Lookups resolve the alias before the workbench table, so a workbench registered under a retired ID is never returned.
- **hl2rp registers `cooking_stove` twice.** It appears in `src/core/sh_workbenches.lua` and in its `crafting_content` addon. Keep one.
- **A skill-less recipe cannot have a level above 1.** With no `craftingSkill`, `Quote` compares level 1 against `craftingSkillLevel`. Once the other checks pass, such a recipe fails with `SKILL_REQUIRED`.
- **The raw-material price is a global.** `MARAUTH_CONFIG_CRAFTING_RAW_MULTIPLIER` is not defined by any shipped config. When unset it is 2. The price of each `craftingScalableInputs` class starts at that multiplier at skill level 1 and falls to 1 at the skill's max level.
- **Stored but unread keys.** The `skill` key on a workbench, which hl2rp sets on its crafting bench, is never read. `RegisterCookware` stores a `recipes` key, which hl2rp passes, and nothing reads it. The `NewRecipe` class has a singular `workbench` default that nothing reads. Do not rely on any of them.
- **Class defaults leak into copies.** `NewRecipe()` and `NewWorkbench()` return tables with class defaults. `table.Copy` keeps the metatable, so an unset `name` becomes "Undefined Recipe" or "Undefined Workbench", and an unset `model` becomes the placeholder model. Set those fields yourself. Set `workbenches` on a recipe built from `NewRecipe()`. No shipped content uses `NewRecipe()`, and the `OnStartCrafting` and `OnFinishCrafting` methods on it are never called.
- **Queued tools return at claim.** A tool is held while a job needs it, and it returns to the backpack once no remaining job uses it. Each claim wears tools in the `crafting` context. A broken tool cannot be used.
- **Craft XP is paid at claim.** It goes through the skill, which may bank it as practice first. Repeats of one `repeatGroup` pay less. See [Progression](../../libraries/marauth/progression.md).
- **A character can queue 10 crafts.** `QUEUE_LIMIT` is a fixed constant in `addons/crafting/server/queue.lua`.
- **Blueprint studying can fail for a few reasons.** The character must still be the same one, must not move, and must not already know the design. `KnowsBlueprint` counts the `aliases` of each blueprint.
- **Research is outside this page.** Research and reverse engineering use the blueprint's `item` and `recipe` fields. Their answers come from `marauth.crafting:RegisterResearch`, in `addons/crafting/server/research.lua`.

### Refusal codes

| Source | Codes |
| --- | --- |
| `Quote` | `UNKNOWN_RECIPE`, `NO_CHARACTER`, `INVALID_RECIPE`, `WRONG_STATION`, `SKILL_REQUIRED`, `BLUEPRINT_REQUIRED`, `MISSING_MATERIALS` |
| Queueing | `QUEUE_FULL`, `BATCH_TOO_LARGE`, `BAD_AMOUNT`, `MISSING_TOOLS`, `TOOL_WORN`, `NOT_ALLOWED` (or the reason `CanPlayerStartCraft` returns) |
| Claiming | `NOTHING_READY` |
| Station access | `INVALID_PLAYER`, `INTERACTION_BLOCKED`, `NO_CHARACTER`, `LOADING`, `INVALID_STATION`, `UNKNOWN_STATION`, `TOO_FAR`, `ACCESS_DENIED` |
| Repair | `INVALID_STATION`, `INVALID_ROW`, `NOT_REPAIRABLE`, `MISSING_MATERIALS` |
