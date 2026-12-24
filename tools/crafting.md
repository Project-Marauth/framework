# Crafting

Marauth owns the reusable recipe registry, character queue, station validation, blueprint learning, native workspace and inventory transactions. The sibling `marauth-hl2rp` schema owns item identities, ingredient classifications, recipes, skills, blueprint items, station variants, resource registrations and map placements. The related gathering, salvage, repair, cooking and neutral production APIs live in `gamemode/addons/crafting/`.

## Registries and reloads

Register shared content after the item and progression registries exist. Station groups use `marauth.crafting:RegisterWorkbench(id, definition)`. Recipes use `RegisterRecipe(id, definition, source)` and blueprints use `RegisterBlueprint(id, definition, source)`.

On each package rebuild, call `RemoveRecipesBySource(source)`, register that package's complete current content, then call `ValidateRecipes(source)`. Validation reports unresolved item, skill, station, blueprint and packaging references and marks affected recipes unavailable. Other packages' recipes remain registered. `crafting_content` uses source `hl2rp`. Keep item definitions required by completed jobs available until those jobs can be claimed. Removed or invalid unfinished recipes become refund claims through `RefundMissing(character)`.

The former shipped `test_recipe` and `test_workbench` registrations are explicitly removed when the shared service reloads. A loaded addon's `OnLoaded` runs after its libraries and entity definitions load; unchanged addons are skipped by the existing loader.

```lua
marauth.crafting:RegisterRecipe("example_component", {
    name = "Example Component",
    category = "Components",
    ingredients = {mat_steel = 2, mat_weaponparts = 1},
    scalableInputs = {mat_steel = true},
    tools = {tool_screwdriver = 1},
    outputs = {example_component = 1},
    workbenches = {crafting = true},
    craftingSkill = "crafting",
    craftingSkillLevel = 10,
    craftingXP = 20,
    duration = 15,
}, "example_package")
```

`NormalizeItem(itemDefinition)` adapts existing `craftingRecipe`, `craftingGiveBack`, `craftingTools`, `craftingScalableInputs`, `craftingWorkbenches`, `craftingBlueprint`, `craftingOutputCount`, `craftingReturnInputs` and `craftTime` declarations. Outputs default to one instance of the recipe identity. Empty output manifests, invalid quantities and counts over 1024 are rejected at registration.

## Costs, tools and packaging

The default raw-material multiplier decreases continuously from 2 at skill level 1 to 1 at that skill's registered maximum. `MARAUTH_CONFIG_CRAFTING_RAW_MULTIPLIER` changes the starting multiplier; mastery remains 1. Only `scalableInputs` change. Components, donor items and reusable tools retain authored counts. Each input rounds upward for one craft before multiplying by batch quantity. A batch is one atomic submission containing distinct FIFO jobs, bounded by the character's ten remaining queue slots.

Reusable tools are explicit `tools`. When adapting item declarations, an equal-count giveback becomes a same-instance tool only if its item definition has `craftingReusableTool = true` or the recipe explicitly lists it in `craftingTools`. Equal-count packaging otherwise remains a consumed input plus an output return. For associated packaging, link the returned class to its consumed source:

```lua
ingredients = {sealed_material = 2},
scalableInputs = {sealed_material = true},
returns = {empty_container = 2},
returnInputs = {empty_container = "sealed_material"},
```

The return follows the actual quoted input ratio. Same-class packaging links are inferred by `NormalizeItem`. Distinct returned packaging needs an explicit link if its consumed source scales. Authored fixed food/container inputs remain fixed.

Broken and issued rows are excluded from submission selection. Tools use the actual original row IDs and share those instances across jobs at the same physical station in the character queue. Their reserved `crafting` durability costs must fit the remaining condition. Successful output claims commit the configured wear; cancellation of unfinished work charges no wear. Tools still needed by completed unclaimed work remain reserved through disconnect. Instance data survives escrow, restoration and world drops.

## Stations and builder integration

`marauth_crafting_station` is the framework base. It exposes `GetWorkbenchID()` and inherits `bCraftingStation = true`. A schema variant sets `ENT.Base = "marauth_crafting_station"` and `ENT.stationID` to a registered group. The group's model is assigned during initialization.

For a generic server spawn, set `entity.stationID` before `Spawn()`. The scenery loader can do this in the definition's `onPreSpawn(definition, entity)` callback. Existing builder entity tools discover registered `marauth_*` classes automatically, so schema station variants use the existing entity placement, save and export workflow. From the client builder toolkit, placement uses `marauth.builder.toolkit:Place("entity", position, angles, {class = "marauth_crafting_bench", model = registeredModel})`; its existing server privilege and placement checks apply.

`CanUseStation(client, station, stationType?)` checks the active living character, inventory interaction permission, the sanctioned station marker, registered capability and a 160-unit range. Optional group `CanUse(client, station)` and entity `CanPlayerUse(client)` checks enforce further restrictions. Portable cookware adds owner and original tool-row checks through the latter. Queues belong to characters, so finished work can be claimed at any station listed in its accepted recipe's compatible groups.

## Queue and blueprint lifecycle

The queue has ten slots total, including finished output and refund claims. Accepted inputs detach from the backpack into durable escrow. Each job binds to its physical submission station and stores attended progress rather than an offline deadline. Only the first unfinished FIFO job advances while its owning character is active, alive and within the validated station range. Leaving the station, losing access, character switching or station removal pauses progress. Server downtime never contributes crafting time. The client displays server-authoritative queued, running, paused, complete and refund states.

The accepted station retains a stable binding during its lifetime, including movement and Lua refresh. A still-existing cached entity takes precedence over position matching; another nearby bench cannot take over its jobs. After entity restoration, authored placement IDs identify the bench. Stations without placement IDs use their saved class, group, map and position, and ambiguous matches fail closed.

Queue cards show the output icon, recipe title, a wrapped status with a full tooltip and a progress bar; the strip scrolls sideways when the queue outgrows it. Pause reasons distinguish distance, missing stations or definitions, access restrictions, character/inventory availability and failed progress saves. Owner-only progress heartbeats continue every two seconds for outstanding queues, including missing-station pauses. Six seconds without a received update displays a waiting-for-server status using the last saved progress; it does not imply completion or offline work.

The active owning character can cancel queued, running or paused unfinished work. Cancellation restores original inputs and released tools when they fit; otherwise it persists a refund claim without losing rows or granting XP. Finished output is claim-only. Claims consume completed escrow inputs and commit outputs, linked packaging, tool wear and existing progression rewards together. A full backpack or SQL failure leaves every claim available. Claim attempts produce all compatible ready work together; nothing partially appears. Every claim and cancellation derives authority from the sending player's active character, never from a supplied character identifier or the bench's other users.

Disconnect releases unfinished ingredients and eligible tools into world drops at their bound bench, including queues paused by an earlier character switch on that account. The release and its durable drop journal commit together; world spawning follows the commit at a bounded rate. Failed spawning remains recoverable from the journal. Missing or invalid station bindings retain durable original-row refunds. Completed output remains private to its character. World drops follow ordinary pickup rules and do not grant access to the former owner's private queue.

Blueprint item definitions use `blueprintID` (legacy `blueprint` is also accepted), with an optional instance `data.blueprintID` override. The registered blueprint defaults to a 60-second study and consumption on successful learning; `studyTime` and `consume = false` configure those behaviors. Existing timed-interaction movement, damage and death cancellation applies. Completion rechecks the active character and original item row. Knowledge and item removal commit together, and studying an already known blueprint leaves the item intact.

Private blueprint snapshots include `characterID` and are sent only to the active owner. Clients discard snapshots for a different character. Favorites are client-local `crafting.favorites` options. Neither jobs nor blueprint knowledge is placed in public character JSON.

The catalog combines output variants with the same model, category, source, consumed inputs, scaling, reusable tools, returns, stations, skill requirements, time, XP and output quantity into one recipe tile. Multi-output recipes remain separate. A colour swatch picker inside the recipe (named option chips when the variants declare no proxy colours) chooses the concrete item; previews, blueprint eligibility, quantities and submission use that variant's existing recipe ID. Searching an individual color finds its group, and favorites on any variant keep the group discoverable. Blueprint knowledge, saved jobs and server validation retain their existing identities.

The workspace leads each recipe with one status banner naming the first thing in the way, in the order a player would fix it: skill, blueprint, materials, workbench, then queue space. Materials and tools show have/need gauges, the batch stepper offers the largest affordable quantity, and the craft button carries the blocking reason when disabled. The catalog adds a Ready only filter, live per-category counts that follow search and filters, and readiness labels on every tile. Bench services sit under the category rail, and the empty details pane explains the crafting loop.

## Transactions, load barriers and recovery

Persistence uses the configured database prefix: `<prefix>_crafting`, alongside `<prefix>_items`, `<prefix>_inventories` and `<prefix>_characters`. Crafting stores one private state row per character, including job snapshots, escrow references and learned blueprint IDs. Its state column is `LONGTEXT` for large raw-material reservations.

`inventory:Exchange(spec, callback)` is the transaction boundary. Crafting supplies inventory removals, escrow transfers, restorations, outputs, updates and private-state SQL statements. Claim XP comes from `progression:StageCraftAwards(character, completedJobs)`, whose statements join the same batch and whose publisher runs only after commit. `database:Batch` serializes the connection and rolls back on failure. Ordinary inventory mutations are locked while an exchange is in flight; crafting also holds a character queue lock.

An escrow row remains in SQL with `invID = 0` and private `data["transaction.inventory"]` identifying its inventory. Restoration validates ownership and uses the current original row data. Equipped owner-zero rows without that escrow marker cannot be claimed. `Exchange.release` relinquishes escrow ownership without creating a new row; `Exchange.pickup` atomically places an unreserved loose row into a backpack. Journal-backed rows carry an opaque `transaction.worldDrop` token that committed pickup consumes, preventing later equipment changes from making an old journal respawn a picked-up item. Keeping those rows in SQL also keeps their IDs within the database's allocation ceiling.

Legacy wall-clock jobs cannot establish attended work or physical station identity. Their reserved rows migrate to private refund claims. They do not produce new completed output from an elapsed legacy deadline. Versioned attended progress is retained across restarts and reloads.

Fresh database initialization waits for table creation and migration completion. Hot reload uses `ProvisionPersistence()` and `CreateTable(definition, callback)` when necessary; `bPersistenceReady` opens only after success. Character crafting loads from `OnCharacterInventoryLoaded`, after the backpack and equipment hydration barrier. Loading verifies every referenced escrow row's class and private inventory ownership before mutations are allowed. Unknown, missing or non-escrow rows fail closed. The client receives a loading or database failure response instead of fabricated replacement items.

For recovery, preserve the crafting state and original item rows together. Reintroduce missing registered item classes before claiming already started jobs. Resolve failed SQL/table provisioning and reopen the station to retry loading. Do not delete crafting records, remove original escrow rows or manufacture replacement outputs to clear a failed claim. Successful character deletion removes its private crafting state and remaining escrow rows through the database wrapper.

Submission requests include `(station, recipeID, count, quoteToken, requestID)`. The owner/station token fingerprints inventory eligibility, skills, blueprints, queue contents, recipe values and configuration. The server rejects changed quotes and duplicate deliveries, recalculates costs, and consumes accepted request identities. UI state is informational; server checks authorize every mutation.

## Validation

`tools/tests/crafting.lua` loads production registry, queue, attendance and blueprint code into an isolated GLua environment. It covers multiplier endpoints, fixed costs, packaging classification, issued exclusion, batch rounding, FIFO limits, same-instance tools, durable refunds with a full backpack, removed definitions, failed claims, duplicate/stale requests, exactly-once rewards, pause/resume, restart without unattended gains, foreign-character rejection, disconnect journal recovery and owner-only blueprint publication. Its exchange mock tests the backend contract; actual SQL and inventory batch integration belongs to `tools/tests/inventory_transactions.lua`.

`tools/tests/crafting_save_coordination.lua` runs the production SQL scheduler, exchange publisher, character/inventory save methods and progression mutators against an isolated asynchronous driver. It verifies that ordinary saves issued during a claim encode committed XP after publication, preserve unrelated character data and retain later ordinary XP across both commit and rollback.

`tools/tests/crafting_session.lua` loads the production client receivers into an isolated UI environment. It rejects delayed snapshots, results and blueprint messages from another character, and checks that local character unload removes the workspace and clears shared tool/issued-row mirrors.

`tools/tests/crafting_recovery.lua` returns a test runner with `Run(callback)`. It creates dedicated temporary character, inventory and item SQL rows, runs the production exchange, progression staging and queue code against the actual configured database, and attaches no live player. It clears the fixture's crafting and escrow caches, rehydrates pending FIFO jobs through SQL, replaces the isolated station, checks exactly-once claims and original tool identity, and verifies missing-recipe refunds. Cleanup deletes and verifies all fixture SQL rows and removes its temporary item registrations. This establishes cache recovery and durable escrow hydration; it does not simulate a process restart.

For a real process restart check, call the same runner's `Prepare(callback)` before restarting. It reserves two three-second FIFO jobs, checkpoints one second of attended progress and writes `DATA/marauth/qa/crafting_recovery.json` through the framework JSON wrapper. After restarting, call `Resume(callback)`. Resume verifies a different runtime token, database prefix, fixture ownership, original input/tool IDs, accepted bench identity and unchanged partial progress despite elapsed downtime. It then exercises explicit nearby attendance, claims both outputs once and verifies durable XP/tool condition. It removes all fixture SQL rows and clears the manifest through the wrapper. A same-process Resume or repeated Prepare preserves the pending fixture and reports the reason.

`tools/tests/world_item_transactions.lua` exercises the production world pickup handler and exchange in an isolated asynchronous environment. Staged drops, escrow, concurrent use, rollback, stale duplicate entities and missing journal-backed rows cannot create copies. Committed pickup preserves original identity and condition while consuming the durable drop token.

Live client/server, persistence restart and map placement evidence should accompany the release. Compile-only or mocked tests do not establish those outcomes.
