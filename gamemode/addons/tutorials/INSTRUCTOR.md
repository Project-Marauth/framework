# Game instructor

The instructor is part of `marauth.tutorial`, alongside the existing checklist guides. Lessons decide when contextual hints should open, close, succeed, or yield to a higher-priority opportunity. Checklist completion and rewards remain server-authoritative and separate from instructor learning.

Settings → Tutorials contains **Contextual instructor hints** and **Instructor style**. The style choices are **Marauth** (default) and **Source**. Changing style preserves active opportunities and character learning. `gameinstructor_enable` and `sv_gameinstructor_disable` provide the original enable/disable controls. `gameinstructor_reset_counts` repeats the requesting character's instructor lessons without resetting guide rewards.

Marauth style follows the crafting skill advancement cinematic: light DIN headings, letterspaced eyebrows, outward-growing hairline rules, soft text shadows, staggered title glyphs, and a delayed binding reveal. Hints stay compact and do not capture input. Source style has its own icon-and-caption painter. `ShowHint` also accepts a `title` display extension; focused guides supply their current step title automatically.

Set `icon_target_center = true` to anchor an entity hint at `WorldSpaceCenter()`
instead of its origin. The center follows tilted/moving props and is included in
the server fallback position. Existing icon offsets apply after centering.
Entity-menu hints show dropped item names and pickup instructions at their center.
Schemas can return field overrides from `GetEntityMenuInstructorHint(client, target)`
to describe available interactions. Changes to the title or caption refresh the
visible opportunity without requiring the player to leave interaction range.

The upstream primary-attack example remains available but opens only when schema code explicitly dispatches `instructor_primaryattack`; issuing a weapon does not automatically ask an HL2RP player to shoot. Native Source game events referenced by lessons are subscribed through GMod's game-event bridge. Custom game events require schema code to call `DispatchEvent`.

## Authoring

All server entry points live on `marauth.tutorial.instructor`:

| Method | Contract |
| --- | --- |
| `RegisterLesson(name, definition)` | Register or replace a native definition. Returns success. Source variable names belong in `fields`; ordered event arrays belong in `events`. |
| `LoadLessons(path)` | Read a mounted GAME KeyValues file. Returns success. Repeated keys, event alternatives, and action order are preserved. |
| `ReloadLessons()` | Close file-authored opportunities and reload `scripts/mod_lessons.txt`, then `scripts/instructor_lessons.txt`, each from the first `gamemodes/<folder>/content/` in the gamemode chain (schema first). Mod definitions take precedence. The bare GAME path is not used: mounted games ship their own lesson files, and CS:GO's invisible `playerhurt bumper` showed an empty hint on every hit. Learning is retained. |
| `DispatchEvent(client, name, payload)` | Deliver an authoritative event to one character's lesson engine. Defaults `userid` to that recipient. |
| `ShowHint(client, name, fields)` | Open a registered lesson directly, or an ephemeral hint when the name is unregistered. Returns the opportunity or nil. |
| `StopHint(client, name)` | Stop a lesson, map hint name, or guide hint for that recipient. Omitting the name stops all their opportunities. |
| `SetGroupEnabled(name, enabled, client)` | Toggle a recipient's group. Omitting the client changes the server-wide group policy. |
| `ResetLearning(client, name)` | Reset one lesson's counters, or all instructor counters when the name is omitted. Guide completion and rewards are retained. |

Native lesson example:

```lua
marauth.tutorial.instructor:RegisterLesson("first_pickup", {
    instanceType = 2,
    successLimit = 1,
    fields = {
        caption = "Use this item to pick it up",
        onscreen_icon = "use_binding",
        binding = "+use",
        timeout = 8,
    },
    events = {
        open = {
            {
                name = "item_available",
                elements = {
                    {key = "local_player is", value = "player userid"},
                    {key = "icon_target set", value = "entity target"},
                },
            },
        },
        success = {
            {
                name = "item_collected",
                elements = {
                    {key = "local_player is", value = "player userid"},
                    {key = "void close", value = "void"},
                },
            },
        },
    },
})
```

Dispatch `item_available` with `{target = entity:EntIndex()}` to the intended player. Dispatch `item_collected` only after a successful server-side pickup. An instructor success updates learning; it does not complete a checklist step.

A checklist step may declare `Instructor = "lesson_name"`, or an instructor descriptor:

```lua
Instructor = {
    lesson = "first_pickup",
    fields = {
        caption = "Collect the nearby item",
    },
    ResolveTarget = function(client)
        return FindNearbyTutorialItem(client)
    end,
},
```

The `lesson` reference is optional. Descriptors without one create contextual hints from the step's display text. `ResolveTarget` runs server-side and returns an entity. The focused unfinished required step owns the hint; completion, unfocusing, abandonment, role changes, and restarts reconcile it without replaying reward callbacks.

On the client, `RegisterPanelTarget(name, panelOrResolver)` and `UnregisterPanelTarget(name)` resolve `vgui_target_name`. Resolver functions receive `vgui_target_lookup`. Panel hints draw above VGUI; world hints draw in the ordinary HUD pass so shader warping cannot displace them from their targets. `LoadTextures(path)` accepts Source texture dictionaries; `LoadTextureManifest(path)` preloads material manifests.

## Source-to-port inventory

The reference is [kolessios/source-instructor](https://github.com/kolessios/source-instructor/tree/94d4e9963b68e9d8e3280a759d9bd8c00b154362), commit `94d4e9963b68e9d8e3280a759d9bd8c00b154362`. The following lists the implemented vocabulary; it does not imply every combination has passed live gameplay validation.

| Area | Implemented fields or behavior |
| --- | --- |
| Definition metadata | `instance_type`, `fixed_instances_max`, `replace_only_when_stopped`, `team`, `only_keyboard`, `only_gamepad`, `display_limit`, `success_limit`, repeated `prereq` |
| Events | Ordered `open`, `close`, `success`, `onopen`, and `update` blocks, including repeated event names |
| Script state | `void`, `local_player`, `output`, `entity1`, `entity2`, `string1`, `string2`, `integer1`, `integer2`, `float1`, `float2` |
| Target variables | `icon_target`, `vgui_target_name`, `vgui_target_lookup`, `vgui_target_edge`, `fixed_position_x`, `fixed_position_y`, `fixed_position`, `no_icon_target`, `allow_nodraw_target`, `icon_offset`, `icon_relative_offset`, `range` |
| Presentation variables | `visible`, `show_when_occluded`, `no_offscreen`, `force_caption`, `onscreen_icon`, `offscreen_icon`, `flags`, `caption_color`, `caption`, `caption_param`, `binding`, `gamepad_binding`, `start_sound` |
| Scheduling variables | `group`, `priority`, `replace_key`, `lock_duration`, `can_open_when_dead`, `bump_with_timeout_when_learned`, `can_timeout_while_inactive`, `timeout`, `update_interval` |
| Types | `void`, `float`, `int`, `integer`, `short`, `long`, `bool`, `string`, `player` (userid), `entity` (entity index), `convar`; explicit `null`, optional `?`, negation `!` |
| Flow actions | `scope in`, `scope out`, `close`, `success`, `lock`, `present complete`, `present start`, `present end`, `reference open` |
| Value actions | `set`, `add` (including string concatenation), `subtract`, `multiply`, `is`, `less than`, `has prefix`, `has bit`, `bit count is`, `bit count less than` |
| Entity actions | `get distance`, `get angular distance`, `get player display name`, `classname is`, `modelname is`, `team is`, `health less than`, `health percentage less than` |
| Weapon actions | `get active weapon`, `weapon is`, `weapon has`, `get active weapon slot`, `get weapon slot`, `get weapon in slot`, `clip percentage less than`, `weapon ammo low`, `weapon ammo full`, `weapon ammo empty`, `weapon can use` |
| Interaction actions | `use target is`, `get use target`, `get potential use target` |
| Policies | Multiple open, single open, bounded replacement by replace key, newest single active; priority-zero coexistence, lock windows, prerequisites, group toggles, active/inactive timeouts, learned priority bumps |
| Effects | Slow/fast/urgent size and alpha pulses, narrow/wide shake, static placement, no-offscreen, force-caption, fade-out and fade-in flags; 0.3-second fades, 2.25-second presentation hold, 1.75-second transition, 4-second sound cooldown |
| Learning | Display after 1.5 visible seconds, success once per opportunity, counters capped at authored limits, `version number` success-limit upgrades reset counters, per-character persistence |
| Lifecycle events | `gameinstructor_draw`, `gameinstructor_nodraw`, `set_instructor_group_enabled`, `round_start`, `round_end`, `player_death`, `player_team`, `map_transition`, `game_newmap`; unload/disconnect/shutdown cleanup |
| Texture input | Original icon atlas and VMT/VTF assets, texture manifests and dictionaries, localization `#tokens`, caption parameters, current bindings and up to eight alternate binding choices |

### GMod adaptations

- Source's local client lesson engine is evaluated per recipient on the server. Only locator snapshots and explicitly declared presentation convars cross the network. Client display reports cannot complete gameplay guides or award rewards.
- Source's save-file counts live in the character's persisted tutorial data. Existing transient tutorial data is retained and copied into stored data on save. Tutorial data is excluded from public character projections.
- Weapon slots and carry limits use GMod weapon and ammo APIs. `get weapon in slot` follows the reference's zero-based carried-weapon index. `get active weapon` selects `entity1` or `entity2`; display-name lookup selects `string1` or `string2`. Clip percentage uses 0–100, health percentage uses 0–1, and low reserve ammo is below one third of maximum carry.
- The reference leaves several weapon/use operations disabled or unfinished. GMod supplies these through carried weapons, `PlayerCanPickupWeapon`, and a bounded eye trace. Use-target checks use a 128-unit range; a schema's actual interaction handler still decides whether an action succeeds.
- Controller keys use GMod key names rather than Valve's proprietary controller glyph font. Source style uses a Tahoma fallback for the reference's unbundled Trade Gothic font. No engine binary, split-screen account storage, or proprietary font dependency is required.
- Named VGUI targets use an explicit live-panel registry. Server-only or out-of-PVS map targets have position snapshots as a locator fallback.
- There are at most 64 open opportunities and ten displayed locators per recipient. Definition files are bounded to 2 MiB and 32 nesting levels. Unknown mod-specific actions and malformed scripts produce bounded diagnostics through framework logging.

## Hammer

The original definitions are shipped in `tools/hammer/instructor.fgd`. Include them in the mapper's game configuration.

`env_instructor_hint` supports `ShowHint` and `EndHint`. The original keyvalues are retained: `hint_replace_key`, `hint_target`, `hint_static`, `hint_allow_nodraw_target`, `hint_caption`, `hint_activator_caption`, `hint_color`, `hint_forcecaption`, `hint_icon_onscreen`, `hint_icon_offscreen`, `hint_nooffscreen`, `hint_binding`, `hint_icon_offset`, `hint_pulseoption`, `hint_alphaoption`, `hint_shakeoption`, `hint_local_player_only`, `hint_timeout`, and `hint_range`.

`ShowHint` may name a player recipient. Invalid named recipients are rejected rather than broadcast. Activator-only hints and activator-specific captions remain private to their intended recipient. `info_target_instructor_hint` provides a map target; native entity implementations are checked before scripted fallbacks are registered. Existing native hints are bridged through map I/O interception.

## Validation and remaining live checks

Local, ignored GLua validation covers the original lesson file, duplicate event alternatives, malformed syntax, all instance policies, scoped actions, priorities/locks, learning/persistence, recipient isolation, map keyvalues/I/O, declared convars, guide registration and role gates, forged checklist completion, reward-safe restarts, and obsolete-hook removal. The current suite passes 205 assertions in an isolated environment inside GMod's GLua runtime. It does not mutate live player progress.

Both styles were visually inspected in isolated client previews, including render-target captures at 1920?1080 and 1280?960; the original 57-icon atlas loaded successfully. The Marauth painter follows the crafting advancement cinematic, with animated rules, staggered DIN titles, soft shadows, wrapped details, and a separated binding prompt. Full client/server gameplay completion, actual database reconnect durability, moving/offscreen targets, panel targeting, controller hardware, and scanner transitions remain live acceptance checks. The available bridge has an HL2RP schema client and no attached server realm. Fresh client/server loading of the new files and reconnect/hot-reload lifecycle behavior also need live acceptance; isolated validation covers those state transitions without a database. No production deployment or restart was performed.

## Attribution

The original instructor implementation and assets are by Valve Corporation; upstream source carries `Copyright © 1996-2008, Valve Corporation, All rights reserved.` The SDK 2013 reference integration is maintained in the supplied kolessios repository. Original lesson, texture, material, and FGD files retain their upstream contents. The GLua integration uses Marauth's loader, networking, character persistence, options, typography, and rendering facilities.
