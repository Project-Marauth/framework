# Related crafting systems

The framework addon `gamemode/addons/crafting/` supplies gathering, breakdown, repair, food preparation, meal composition, portable cookware, and production coordination. Schemas register content and policies. HL2RP item names, factions, factory quantities, sounds, package manifests, destinations, and rewards remain in `marauth-hl2rp`.

Ordinary recipes, tools, blueprints, queues, cancellation and claims belong to the separate crafting service and addon. Related operations use the same inventory transaction boundary rather than removing ingredients before attempting their output grants.

## Inventory and progression boundary

`inventory:Exchange(spec, callback)` applies combined removals, grants, row updates, escrow changes and additional SQL statements. `callback(ok, result, code)` reports the result. `spec.publish(result)` runs after commit; failed transactions never run it. Another exchange against a locked inventory rejects with `BUSY`.

Related operations stage skill awards through `marauth.progression:StageSkillAward(character, skillID, amount)`. Its statements join the inventory transaction, and its publisher runs after commit. Tool wear uses `spec.updates` on the selected item row. Gathering stock changes only in the successful publisher.

Timed operations revalidate the active character, living player, nearby station or node, exact owned rows, and operation requirements during the interaction and again at completion. Issued backpack items cannot be selected as ingredients, salvage sources or repair targets. Factory role policy is supplied by the schema.

Durability zero remains permanent breakage. The ordinary durability service defers release of broken equipped items with `timer.Simple(0)`, so `Unequip` runs after the exchange releases its row and inventory locks. A full backpack can leave the broken item in its slot; normal loadout, protection and use checks still treat it as inert.

## Gathering

Register a resource with `marauth.gathering:RegisterType(id, definition)` and assign that id to a `marauth_resource_node` entity's `resourceType`.

| Field | Meaning |
| --- | --- |
| `name`, `model` | Schema presentation and world model |
| `tool` | Required carried or equipped item class |
| `output`, `count` | Registered output class and integer yield |
| `skill`, `level`, `xp` | Optional skill requirement and committed award |
| `duration` | Timed interaction length; default 2 seconds |
| `stock` | Shared node charges; default 13 |
| `replenishDelay` | Delay after a successful harvest; default 55 seconds |
| `replenishInterval` | Subsequent charge interval; default 10 seconds |
| `CanHarvest(client, node)` | Optional schema eligibility callback |

Stock is shared by every character using the node. A pending exchange reserves the node, preventing another completion from spending the same last charge. Failure, including `BUSY` or insufficient backpack space, clears the reservation without consuming stock, awarding XP or publishing tool wear. Replenishment is calculated from elapsed server time when stock is next checked. Node stock is runtime state and resets when the node is removed or the server restarts.

## Breakdown and repair

An item with `breakdownResult = {class = count}` receives the generic **Break Down** inventory action. The source row and every declared output participate in one exchange. `scavengeSkill` and `scavengeXP` define the staged award; the configured scavenging skill is the fallback.

`marauth.crafting.repair:Quote(client, rowID, station)` returns `allowed, quote, code`. A quote contains `rowID`, `value`, `maximum`, and `materials`. `:Begin(client, rowID, station)` performs the timed repair at any station whose workbench definition sets `bRepair`. Retired station IDs can be pointed at their replacement with `marauth.crafting:RegisterWorkbenchAlias(id, target)`.

Explicit `repairMaterials` overrides the fallback. Otherwise the fallback uses ordinary material-category ingredients from `craftingRecipe`, excluding returned tools, donor equipment and packaging. Each price is `floor(materialCount * 0.5 * missingConditionFraction)`. Zero quantities are omitted, so small amounts of wear can require no materials. Repair restores the same positive-condition row to its maximum; pristine, untracked and permanently broken rows are refused.

## Preparation, cookware and meals

`marauth.crafting.cooking:RegisterPreparation(id, definition)` declares `input`, `output`, `count`, `duration`, `station`, and optional `skill`, `level`, `xp`. `:Prepare(client, station, preparationID, rowID)` transforms one exact input row. HL2RP registers bread slicing as one bread roll into six slices at `food_preparation`.

`RegisterCookware(stationID, {item = class, recipes = {recipeID = true}})` records the portable variant and adds **Place Cookware** to that item. Recipe compatibility and reusable tool requirements still use the ordinary recipe registry. Placement creates an owner-bound `marauth_portable_cookware` station while retaining the original item instance. The station accepts its owner's original backpack row or that row's owned crafting escrow. Losing ownership, losing the character, missing the row or breaking the item removes the temporary station.

`ComposeMeal(client, station, foodRowID, drinkRowID, title, extraRowID)` combines distinct owned rows. The cooked food must declare `bMealFood`; an optional drink must declare `bMealDrink`; an optional extra must declare `bMealExtra`. The extra requires cooking level 90 by default. Composed meals cannot be used recursively as ingredients.

Schema settings on `marauth.crafting.cooking` include `mealClass`, `mealStation`, `skill`, `mealXP`, `mealDuration`, `mealBenefit` and `extraLevel`. The default composition benefit is 20% to positive hunger and thirst restoration, for every eligible meal. Negative penalties are retained. Nutrition is bounded to the normal need range.

The output row stores `mealTitle`, `mealHunger`, `mealThirst`, `mealSourceFood`, `mealSourceDrink`, `mealSourceExtra` and `mealLevel`. The schema's meal item reads that row when consumed. Titles are trimmed plain text with control characters removed and a 64-byte maximum; markup characters remain plain text and are escaped by the inventory inspect renderer. Returned ingredient packaging is included in the same exchange.

## Neutral production contracts

`marauth.production` supplies the reusable mechanics:

| Method | Contract |
| --- | --- |
| `Begin(client, station, policy, context, duration, label)` | Reserve a station and run a revalidated timed action |
| `Check`, `Release`, `Cancel` | Validate and release only the matching reservation |
| `CanProcessBatch(count, required, fuel, fuelCost, outputAllowed)` | Validate complete inputs, optional fuel and output selection without consumption |
| `BoundsOverlap(first, second, margin)` | Test physical intake or delivery contact |
| `CanAcceptInput(station, cargo, policy)` | Validate free cargo, allowed classes, carrier policy, constraints, reservation, capacity and contact |
| `SpawnOutput(station, class, policy)` | Create actual output bounds and reject obstruction or positions outside the world |
| `CanDeliver(cargo, destination, policy)` | Validate an unused provenance record and physical delivery requirements |
| `Exchange(client, spec, validate, callback)` | Apply inventory-facing production or disassembly through the atomic inventory service |

A timed policy declares `actions`, `CanOperate(client, station)`, `CanStart(client, station)` and `OnComplete(client, station, context)`. Optional callbacks are `OnStarted`, `OnProgress`, `OnReleased` and `OnCancelled`. Schema adapters own the policy's quantities, eligibility and effects.

The HL2RP adapter uses these contracts for shipment extraction, machine material/fuel intake, manufacturing, packaging and delivery. Machine input and fuel consumption happen only after a clear product output exists. Packaging transfers the schema's contents manifest before clearing its batch. The schema keeps workforce duration scaling, role checks, cues and diagnostics.

Physical factory stock, fuel, cargo and delivery records retain the existing runtime behavior. They are not durable recipe jobs. Factory delivery reward calls remain schema-owned and retain their existing payout behavior; the new neutral validation helpers do not make those world-entity rewards a database transaction.

## Validation and practical limits

`tools/tests/crafting_ecosystem.lua` runs in an isolated GLua environment. It covers repair restrictions, preparation and salvage grants, per-row meals, extra-level gating, portable tool ownership, shared stock contention and replenishment, failure publication, 100 `BUSY` rejections through the actual exchange method, deferred broken-equipment release, production reservations, blocked output and loot ordering.

`tools/tests/industrial_ecosystem.lua` runs on the server using transient production entities and physical cargo. It retrieves and docks shipments, extracts materials, fills a real machine batch, checks blocked-output preservation, manufactures products, packages a manifest and delivers it once with zero credits or civic points. It restores the temporary output/courier/sound adapters and removes test entities even when an assertion fails. It requires a map machine as the origin for clear output-volume probes.

`tools/tests/crafting_map_routes.lua` is a read-only City 24 layout audit. It resolves model mappings, explicit loot types and per-container overrides, then distinguishes current physical loot witnesses from the captured builder fixture. It walks directed player-navmesh adjacency from resource area 20, samples nearby standing positions within the actual loot interaction distances, and reports portal witnesses between the resource area, weapon bench and preparation table. It also reports current closed and locked doors without opening them or evaluating a character's access.

The current fixture contains 160 captured builder placements plus 52 hardcoded placements: 212 total, with 154 civilian economy sources after excluding Combine containers, corpses and fish cages. The debug map currently has only the 52 hardcoded physical witnesses. The audit must keep these counts separate; those debug witnesses alone do not represent the authored economy. Captured positions are checked against existing world geometry without spawning their container models.

In the checked map, the authored civilian sample found 130 points in the resource area's directed navmesh component, nine in other components and fifteen without a clear sampled standing point. The captured builder portion accounts for 97, five and two respectively. These are conservative sampling results: a missing sample does not prove a player cannot reach a container. Both representative station routes have adjacency witnesses, while standing-hull portal traces encounter doors, benches or world geometry. They do not verify a complete civilian walkthrough or the four-hour/twelve-hour economy targets. Navmesh direction, crouching, jumps, ladders, role permissions and mutable doors require separate player validation.

These checks do not exercise player inventory SQL with a real character, workforce role transitions during a live timed action, carrying controls, multiplayer latency, rendered factory cues, or MySQL disconnect/recovery. The isolated timer tests and physical factory regression complement a normal operator walkthrough; they do not replace it.

To run a test in the server GLua console or MCP, compile its `GAME` path and execute the returned function:

```lua
local path = "gamemodes/marauth/tools/tests/crafting_ecosystem.lua"
local chunk = CompileString(assert(file.Read(path, "GAME")), path, false)
assert(isfunction(chunk), chunk)
return chunk()
```
