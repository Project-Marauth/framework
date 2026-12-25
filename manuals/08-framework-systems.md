# Framework Systems

Marauth ships a lot of gameplay already. Before you build something, check this page: the system you need may exist, and the ones that do exist give you hooks to shape them from your schema instead of replacing them. Each entry says what the system does, where it lives and what you call. The [API Reference](../libraries/index.md) and [Hooks](../hooks/index.md) have every signature.

## Players in the world

### Spawn selection

Roles that declare spawn zones get a picker whenever a character enters the world in them, and `GM:PlayerSelectSpawn` draws from those zones every other time, so a role with spawn data never lands on an `info_player_start`. A role with a single zone is placed silently unless `MARAUTH_CONFIG_SPAWN_SELECT_SINGLE` is on.

- Lives in `gamemode/src/services/spawn/`, reading `FACTION.spawns` (map name, then labelled zone, then a list of Vectors). `CLASS.spawns` replaces its faction's table outright.
- `bSelectSpawnOnRespawn` on a faction or class reopens the picker after a death; `bSelectSpawnOnLeave` on a faction moves a character who flags off to the default role.
- `bReturnToLastZone` on a faction or class returns a character to the zone they left the world in, on a random navmesh hiding spot (the `last_zone` addon). A zone can refuse returns from its World Editor inspector.
- `PlayerShouldSelectSpawn` vetoes an offer, `GetPlayerSpawnAngles` sets the arrival facing, and the server-side `CollectLoadSpawnOptions(client, character, options)` hook adds one-off rows as `{ label, subtext, points }`.

### Player ragdolls

`marauth.ragdoll` turns a living player into a physical body, suppresses their control, and recovers them later with their weapons and ammunition. It also owns the corpse left on death and the camera used while a body is down. Near-death owns the medical state built on top of it, and Sandbox-spawned ragdolls are separate.

- Lives in `gamemode/src/services/ragdoll/` (`marauth.ragdoll`).
- `marauth.ragdoll:Ragdoll(client, options)`: server call; options are `reason` (default `"generic"`), `duration` (omit or 0 for indefinite) and `dmginfo`. Returns the body, or nil.
- `marauth.ragdoll:Restore(client)`: server call; returns false if space is blocked or a hook vetoes recovery.
- `client:SetRagdolled(bState, options)`, `client:IsRagdolled()`, `client:GetRagdollBody()`: player shortcuts for the same state.
- `marauth.ragdoll:GetTimeRemaining(client)`: seconds until timed recovery, or nil when indefinite or inactive.
- `CanPlayerRestoreRagdoll(client, body, reason)`: hook; return false to block recovery.

### Death drops and searching bodies

Items marked `dropOnDeath` leave a character when they die and stay on the body, where anyone with a character can search them. A downed body can be searched too, and a downed owner is told when it happens. A developer marks items in the item definition, then gates the flow with hooks.

- Lives in `gamemode/addons/death_drops/` (`marauth.deathDrops`).
- Set `dropOnDeath = true` on an item definition. Bound items and issued gear never drop.
- Set `brokenVariant = "<item class>"` on issued gear so a body yields salvage, not working role gear. `MARAUTH_CONFIG_DEATHDROPS_ISSUED_BROKEN_VARIANTS` turns this off.
- Hook `CanItemDropOnDeath(client, definition, rowID)` vetoes single rows by returning `false`.
- Hook `CanPlayerSearchBody(client, body, owner)` gates searches (return `false, reason`). `OnPlayerSearchedBody(client, body, record)` fires when the belongings open.

### Searching restrained people

Anyone with a character can search a restrained person from the entity menu, such as a Civil Protection officer going through a cuffed citizen's pockets. The search opens the person's own bag without copying anything, so whatever the searcher does not take stays with them. The framework has no restraints of its own, so a schema decides who counts as restrained.

- Lives in `gamemode/addons/frisk/` (`marauth.frisk`).
- Hook `IsPlayerRestrained(client)` returns `true` for a restrained player. `marauth.frisk:IsRestrained(client)` asks the same question.
- Hook `CanPlayerSearchPlayer(client, target)` gates the search. `OnPlayerSearchedPlayer(client, target, record)` fires when the bag opens.
- `MARAUTH_CONFIG_FRISK_DURATION` (5 seconds) and `MARAUTH_CONFIG_FRISK_DISTANCE` (128 units) set the search timing and range.
- A storage type's `CanWithdraw` stops an item being taken. `marauth.storage:CreateTransientRecord` makes the temporary record that looks onto a live bag.

### Dragging restrained people

Anyone can take hold of a restrained person from the entity menu and walk them along, such as a Civil Protection officer moving a cuffed citizen to a cell. The person follows behind and crouches when you crouch, and an unconscious body is pulled by the chest. The hold ends by itself when the person is freed or goes down, or when either player changes character or leaves.

- Lives in `gamemode/addons/drag/` (`marauth.drag`).
- Hook `CanPlayerDragPlayer(client, target)` gates a hold (return `false, reason`). `OnPlayerDragStarted` and `OnPlayerDragEnded` announce it.
- `marauth.drag:Start(client, body)` and `marauth.drag:Stop(client, reason)` drive a hold from server code. `GetDragger` and `GetTarget` read who holds whom on both realms.
- `MARAUTH_CONFIG_DRAG_REACH`, `MARAUTH_CONFIG_DRAG_FOLLOW_DISTANCE`, `MARAUTH_CONFIG_DRAG_BREAK_DISTANCE` and `MARAUTH_CONFIG_DRAG_SPEED_FACTOR` tune the hold. Set them in the schema after the addon loads.

### Tiredness

Running out of rest shows on screen, in sound and in chat. Eyelids sag, vision doubles, yawns start, and the character nods off before collapsing at 1 rest. Yawns are the part other people notice, since they are heard across a room and are catching.

- Lives in `gamemode/addons/exhaustion/` (`marauth.exhaustion`).
- `MARAUTH_EXHAUSTION_TIRED_LEVEL` (35), `MARAUTH_EXHAUSTION_THRESHOLD` (1) and `MARAUTH_EXHAUSTION_DURATION` (30 seconds) set when it starts and how long a collapse lasts. The constants sit at the top of `boot.lua`.
- Hooks `CanPlayerYawn(client)` and `CanPlayerPassOut(client)` return `false` to stop a yawn or spare someone from collapsing.
- `FACTION.yawnSounds` and `CLASS.yawnSounds` give a role its own yawn voice, or `false` for none. Factions with `bIgnoreNeeds` never get tired.
- `marauth.exhaustion.emotes` holds the chat line pools by key. `MARAUTH_EXHAUSTION_EMOTES = false` turns the lines off.

## Building the world

### Build Mode and zones

Build Mode lets staff edit the saved map layout live, in game. Props, spawn points, zones and event layers all live in one authored layout per schema and map, and they survive cleanup and restart. Build Mode grants no Sandbox rights, so staff still need the normal spawn and tool privileges. Zones are box, sphere, PVS or trace volumes that drive effects such as safe zones, radiation and ambience. Old Lua and JSON placements were imported once and are now edited in Build Mode.

- Lives in `gamemode/addons/builder/` and `gamemode/addons/zones/` (`marauth.builder`, `marauth.zone`).
- `marauth.builder:RegisterEditorType(id, definition)` adds a placeable type with typed fields, a catalogue and an optional server `Validate` rule.
- `marauth.builder:RegisterAdapter(class, definition)` (server), or a `GetBuildData` method on the entity, saves a scripted entity's authored settings and leaves its live state out. The definition is declarative (`fields`, `dataTables`, `setters`, `legacyClasses`, `bPreservePhysics`) with optional `CaptureData`, `CopyData`, `RestoreData` and `PostRestore` callbacks for anything else. The builder registers only framework classes; each addon or schema registers its own, the way hl2rp's `addons/build_mode` does.
- `marauth.builder:RegisterInternalClass(class)` (both realms) marks a helper entity another system owns, so Build Mode never offers or saves it.
- Build Mode is opened only from F1 > Admin > Build Mode, a dashboard of the map's figures, mode switches, tools, restore errors, recent changes and snapshots. Browsing the layout itself is the World Editor's job.
- `marauth.builder:RegisterEnvironmentField(field)` adds a map-wide property, read on both realms with `GetEnvironmentValue(id, fallback)`.
- `marauth.builder:RegisterZoneField`, `RegisterZoneTemplate` and `RegisterZoneAction` add schema zone settings, catalogue templates and inspector buttons.
- Zones nest. The highest-priority zone a player stands in decides their zone, and every effect it does not set itself (ambience, restriction, radiation, fall damage and so on) comes from the highest-priority larger zone around it that does. A restricted zone with no allowed factions admits nobody.
- `marauth.zone.effects:Register(id, handler)` adds a gameplay effect that zones enable through their flags and data. `marauth.zone:AtPos`, `VisibleZones` and `BlendFor` evaluate zones, and the `OnZoneLayoutLoaded` hook fires after every zone load or edit.

### World Editor

The World Editor is the dark, Hammer-style workspace for Build Mode. It shows four views (camera, top, front and side), a tool strip and a docked panel with the Objects list, the Catalogue and the Map tab. Edits go straight into the live layout, with native undo, a shared History tab and named snapshots.

- Lives in `gamemode/addons/builder/client/vgui/` (`marauth.builder.editor`).
- Open it from the Build Mode panel with **World Editor**. F6 is the default key, and it can be rebound in settings.
- **Catalogue** places props, scripted entities, NPC templates, lootables, zones, spawn points and prefabs. **Objects** finds saved placements by name, class, creator, group or layer.
- Selecting several objects shows the settings they share in the inspector, marked **Mixed** where they differ, and **Apply** sets the changed fields on all of them. Zones of any shape edit together, so a set of zones can be made restricted in one step. Positions, bounds and typed maps stay per object.
- The zone tool (**Shift+B**) draws box zones. **Fit room** sizes the selected box to the room around the perspective camera.
- Placing from the Catalogue in the camera view rests the object's bounds on the world or prop surface under the cursor, so a model whose origin is at its centre does not sink into the floor. Grid snapping still applies across the surface, but the height comes from the surface itself. **Map > Snap to surfaces** turns this off, and holding Alt bypasses it like grid snapping. **Drop to surface** (**End**) lowers the selection onto the first surface below any part of it as one undoable move.
- `marauth.builder.editor:BeginWorldPick(message, callback)` arms one click on the map and calls back with the trace, for things the layout does not own, such as doors.
- The editor camera moves on its own. The character stays put, and the camera grants no observer, immunity or teleport power.
- `MarauthBuilderGetPlacementPoint` lets a schema choose the placement point on the client. The inspector edits authored settings only, while inventories, vendor stock and storage contents stay with their gameplay systems.

### Map labels

Mappers can leave notes in Mallet or Hammer++ with the `editor_text` point entity, and staff can read them in game, in the same place and facing the same way. `/maplabels` shows or hides them. They start hidden, and only staff receive them.

**Never put a password or any other secret in a label.** The text stays in the BSP file that every client downloads, so anyone can read it there, even though the game only shows it to staff.

- Lives in `gamemode/addons/editor_text/` (`marauth.editorText`).
- Keys: `message` (`\n` starts a new line), `textsize` (line height in units, 10 by default), `color` (`R G B`, white by default), `angles` and `origin`. Labels with no text or an unusable size are skipped.
- `admin.editorText` allows the command and is checked again on every request. Admin groups hold it by default. A schema with strict usergroups has to grant it in its own staff ladder.
- **Map Label Distance** in the Observer settings sets how far away labels are drawn.
- The server removes each `editor_text` entity as soon as it has read it, so labels use no entity slots and cannot serve as spawn points or zones.
- For text every player should see, use Garry's Mod's own `point_worldtext`, which has the same `message`, `textsize`, `color` and `angles` keys.

## Trade and chat

### Selling items in the world

Anyone can put an item they carry up for sale with **Market** in the inventory. The listing stands frozen in the world until someone buys it, steals it, confiscates it, or the seller takes it back. Buyers pay from carried money straight into the seller's carried money.

- Lives in `gamemode/addons/marketing/` (`marauth.marketing`).
- Bound items and issued gear (`bIssued`) can't be sold. An item with `canConfiscate = true` can be seized from a listing, but only where the schema allows it through `CanPlayerConfiscateMarketItem`.
- An item with `canMarketDisplay = true` offers **Not for sale, only on show** in the price prompt. Such a listing asks no price and nobody can buy it, but it can still be stolen while the seller is away. HL2RP sets it on written notes so a page can stand as a notice or a price list.
- Hooks `CanPlayerMarketItem`, `CanPlayerPurchaseMarketItem` and `CanPlayerStealMarketItem` gate each action (return `false, reason`). `OnMarketingItemPlaced`, `OnMarketingItemPurchased`, `OnMarketingItemStolen`, `OnMarketingItemConfiscated` and `OnMarketingItemWithdrawn` announce each change.
- `marauth.marketing:Place`, `:Purchase`, `:Steal`, `:Confiscate`, `:Withdraw`, `:SetPrice`, `:SetCurrency` and `:TakeDown` do the same as the menu from server code. Each returns `bSuccess, message`, except `TakeDown`.
- `MARAUTH_CONFIG_MARKETING_LISTING_LIMIT`, `_PRICE_MIN`, `_PRICE_MAX`, `_PLACE_DISTANCE`, `_OWNER_DISTANCE` and `_STEAL_COOLDOWN` set the limits. Set them in the schema after the addon loads.

### Recorded voice lines

The `voices` addon plays recorded lines when chat text matches a registered phrase. Each speaker has an independent clip queue, and the server enforces role, recipient and queue limits. Schemas register voice classes and recordings, and players browse the phrases in F1 Help.

- Lives in `gamemode/addons/voices/` (`marauth.voices`).
- `marauth.voices:DefineClass(id, { name, priority?, CanUse })`: registers a voice pack; `CanUse(client)` must return a boolean.
- `marauth.voices:ClearClass(id)`: clears a pack's old recordings; call it before the pack's `Register` calls.
- `marauth.voices:Register(uniqueID, data)`: adds a recording with `classID`, `text`, `sound` (path under `sound/`), `duration` (required for OGG), and optional `category`, `trigger`, `triggers` or `bNonverbal`.
- F1 > Settings > Voice Lines, "Keyword matching sensitivity": per-player slider, 0 (off) by default, that lets short keyword lists expand into a full spoken line.

## Running the server

### Workshop content gate

A schema can require joining players to have its Steam Workshop content installed. Players who fail the check are kicked and sent to the collection page. The gate runs only when enforcement is on and the schema sets a collection or a manual list, and the schema only sets fields while the framework does the checking.

- Lives in `gamemode/src/services/workshop/` (`marauth.workshop`).
- `SCHEMA.workshopCollection`: the collection id, resolved into its child addon ids through Steam.
- `SCHEMA.workshopAddons`: a manual id list, merged into the required set and used if the lookup fails.
- `SCHEMA.workshopEnforce`, `SCHEMA.workshopRequireAll`, `SCHEMA.workshopKickMessage`: per-schema overrides of the matching `MARAUTH_CONFIG_WORKSHOP_*` keys.
- `MARAUTH_CONFIG_WORKSHOP_REQUIRE_ALL`: false (default) kicks only players with none of the addons; true requires all of them.
- `MARAUTH_CONFIG_WORKSHOP_TIMEOUT`: kicks a client that never reports back within N seconds; 0 (default) disables it.

### Server access

The access roster decides which Steam accounts may connect while the server is closed. Rejection happens in `CheckPassword`, before any download, so the reason shows in the connect dialog. Accounts on the platform's playtester whitelist receive a managed pass automatically while Relay is connected.

- Lives in `gamemode/addons/admin/` (`marauth.admin.access`; server side in `server/access/`, shared side in `shared/access.lua`).
- `marauth.admin.access:Evaluate(steamID64)`: returns `bAllowed, reason, entry` from memory; a deny always outranks an allow.
- `marauth.admin.access:SyncPlaytesters(entries)`: server-only; takes a complete array of `{ steamID64, name }` records from the authenticated Relay command.
- `marauth.admin.access:IsPlaytester(steamID64)` reports managed membership; `GetRoster` merges the visible passes.
- `MARAUTH_PRIV_ACCESS_BYPASS` (`admin.access.bypass`): lets a usergroup connect to a closed server; admin groups hold it by default.
- Console: `accesstoggle` (superadmin) opens or closes the server; `accesscheck <SteamID64>` explains an account's decision.

### Support tickets

Players open and follow their support tickets from F1, Help, Support, and staff work the same queue from F1, Admin, Support. The tickets live on the platform and the website, not on the game server, so a reply written in one place shows up in the others. A server without Relay simply shows the desk as unavailable.

- Lives in `gamemode/addons/admin/` (`server/tickets/`, `client/vgui/tickets/`, `shared/tickets.lua`) (`marauth.admin.tickets`).
- `admin.tickets.open` lets a player open tickets and reply to their own. Denying it still lets them read the tickets they have.
- `admin.section.tickets` shows the Support section to staff. The platform also checks the staff member's website role for each action.
- `admin.tickets.board` (superadmin by default) adds a button to the Support section that hides the ticket HUD from all other staff, or shows it again. The choice applies to the whole server and survives a restart. Staff can still work the queue from F1.
- `marauth.admin.tickets:SetBackend({ name, IsAvailable, Send })` registers a backend. Relay is the reference backend, and requests time out after 12 seconds.
- `OnTicketUpdated(update)` runs on the server for any ticket change, and `OnPlayerOpenedTicket(client, summary)` runs when a player opens one.
- `MARAUTH_CONFIG_TICKETS_WEBSITE` sets the website link used until the platform reports its own address.

### Moderation and records

Staff warn, kick, ban, mute, gag and time players out of OOC chat, and keep private notes. Each action is a record against the account, written on the game server first so it applies at once. With Relay connected, records also reach the website, and staff read them and anyone's profile in F1, Admin, Records.

- Lives in `gamemode/addons/admin/` (`server/moderation/`, `shared/moderation.lua`) (`marauth.admin.moderation`).
- Mutes, gags, OOC timeouts and bans last for a set time or until lifted, and a lift stays on the record. Warnings, kicks and notes can be struck off instead.
- `CanPlayerSendMessage`, `CanPlayerTransmitVoice` and `CanPlayerRunCommand` enforce the restrictions in chat, voice and commands.
- `OnPlayerModerated(entry, staff)` and `OnModerationLifted(entry, staff)` run on the server. `marauth.player:ReportSanction` sends any sanction through `OnPlayerSanctioned`.
- Privileges `admin.records.view`, `admin.moderation.warn`, `.kick`, `.mute`, `.gag`, `.ooc` and `.note` gate each action. `admin.moderation.remove` strikes records and is superadmin by default.
- Bans stay with `marauth.ban`. Staff bans sync to the platform, automated bans stay local, and `MARAUTH_CONFIG_MODERATION_SYNC` turns syncing off.

### In-game logs

Staff watch what happens on the server in F1, Admin, Logs: an overview of the last day, a live feed of records and a list of connected players. The records are kept in the server's own database with nothing extra to install, and their wording matches the website. For a developer the key point is that a new event is one registered type and one call.

- Lives in `gamemode/addons/admin/` (`server/logs/`, `shared/logs/`, `client/vgui/logs/`) (`marauth.admin.logs`).
- Recording something new: register the type once in a shared file with `marauth.admin.logs:RegisterType(id, { category, label, summary })`, then call `logs:Add(id, payload)`. Ids are snake_case with no dots.
- Build the payload with `logs:Snapshot(client)` for the actor and `logs:AddTarget(payload, target)` for a second person. `Add` queues the record and writes it within a second, so it is safe inside any hook.
- Use `logs:Throttle(key, seconds)` to keep the first of a burst, or `logs:Coalesce(type, key, seconds, open)` to fold a burst into one record.
- `logs:Listen(hook, name, listener)` attaches a listener that cannot break the action it records. `MARAUTH_CONFIG_LOGS_RETENTION_DAYS` (14) and `MARAUTH_CONFIG_LOGS_MAX_ROWS` set how much is kept.
## Everything else

These systems have no section of their own yet. Their namespaces are the place to start in the [API Reference](../libraries/index.md).

- **Permissions**: `marauth.usergroup` is the CAMI admin layer with inheritance, allow and deny lists, immunity and `client:HasPrivilege`. Check privileges with it instead of `IsAdmin()`.
- **Progression and role gates**: `marauth.progression` holds skills, faction XP and point pools. `marauth.whitelist` and `marauth.blacklist` gate classes in the class picker.
- **Needs and movement**: `marauth.needs` (hunger, thirst and sleep), `marauth.stamina` (sprint stamina) and `marauth.falldamage` (replaces engine fall damage, with cushions and per-zone scaling).
- **Items**: `marauth.durability` (item condition, wear and permanent breaks) and `marauth.pac` (cosmetic parts worn on bones, through PAC3 when it is installed).
- **Animation**: `marauth.actionwheel` (the hold-G wheel of gestures and emotes) and `marauth.posing` (placing sit and lie poses onto the world).
- **Placed spots**: `marauth.beds`, `marauth.waterSources` and `marauth.lootVolumes` are invisible volumes placed over props in the World Editor for resting, drinking and looting.
- **Exams**: `marauth.quiz` runs timed, sectioned exams with a pass mark.
- **Staff tools**: `marauth.admin.observer` (noclip observing), `marauth.admin.esp` (world overlay), `marauth.admin.physgun` (picking players up) and `marauth.admin.duty` (`/offduty` and `/onduty`).
- **Accounts and networking**: `marauth.accountLink` limits players without a linked Discord account, and `marauth.transmit` stops sending props past the map's far clip plane.
