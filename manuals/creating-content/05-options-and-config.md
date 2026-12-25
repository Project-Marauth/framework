# Options and Config

Options are per-player settings. A schema or addon registers one with `marauth.option:Add`, and it shows up as a row on the Settings tab of the F1 menu. The client keeps the value in a ConVar, and a networked option is also sent to the server. Config is the other half: plain `MARAUTH_CONFIG_*` globals that hold the defaults for the framework and its addons. A schema overrides a default by assigning the same global in its `src/config/` folder. There is no config service object and no `marauth.config` table. The defaults live in `gamemode/src/services/config/sh_config.lua` and in the `config.lua` files of individual addons.

## Minimal example

An option, in `gamemode/addons/example/shared/options.lua`:

```lua
marauth.option:Add("example.showHints", "boolean", true, {
    category = "Interface",
    name = "Show Hints",
    description = "Shows a short tip the first time you open a menu.",
    networked = false,
})
```

Reading it on the client:

```lua
local bShowHints = marauth.option:Get("example.showHints", true)
```

A config override, in `gamemode/src/config/sh_general.lua`:

```lua
MARAUTH_CONFIG_CHARACTER_LIMIT = 4
```

## Options

`marauth.option:Add(optionID, type, default, data)` is defined in `src/services/option/sh_option.lua`. The Settings tab that draws the rows is `src/services/option/cl_ui_tab.lua`.

Register options from a `shared/` file. The client needs the definition to build the ConVar and the row. The server needs it too, because a networked value is dropped unless the server has registered the same id.

### Parameters

| Parameter | Type | Description |
| --- | --- | --- |
| `optionID` | string | Unique id. Dots group related options, such as `thirdperson.lerp.pos`. |
| `type` | string | `"boolean"`, `"number"`, `"string"`, or any other name. See the table below. |
| `default` | any | The value used when nothing is stored. For a keybind, the key that right-click restores. |
| `data` | table | Optional. Metadata for networking, callbacks and the Settings tab. See the data fields below. |

### Option types

| Type | Client storage | Control on the Settings tab | Accepted from the network |
| --- | --- | --- | --- |
| `"boolean"` | ConVar `marauth_option_<id>`, saved to the client config, `0` or `1` | Switch | Yes, if it is a boolean |
| `"number"` | ConVar, float | Key button with `bKeybind`, otherwise a slider. `choices` takes precedence. | Yes, if it is a finite number. Clamped to `min` and `max` when those are set. |
| `"string"` | ConVar, string | Segmented strip or dropdown when `choices` is set. Hidden otherwise. | Yes, up to 256 bytes |
| Any other name, such as `"table"` | No ConVar. Held in memory for the session only. | Choices control only, when `choices` is set | No. The server rejects it. |

Dots, dashes and whitespace in an id become `_` in the ConVar name, so `a.b` and `a_b` share one ConVar. Avoid ids that differ only in those characters.

### Data fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `networked` | boolean | `MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED`, which is `true` | When true, a change is sent to the server, which keeps it under the player's SteamID64 for `marauth.option:Get(client, ...)`. When false, only the client knows the value. |
| `OnChanged` | `function(oldValue, newValue)` | none | Runs on the client when the value changes. Never runs on the server. See Change callbacks and networking below. |
| `category` | string | none | The Settings page the row is listed under. Without a non-empty category the option stays hidden from the tab. |
| `privilege` | string | none | A privilege id, such as `MARAUTH_PRIV_ESP`. Players who do not hold it do not see the row. This only hides the row. It does not protect the value. |
| `name` | string | Derived from the id: the last dot segment, split at underscores, dashes and camelCase humps, with each word capitalized | The row label. |
| `description` | string | none | A line under the label and the tooltip. Trimmed. An empty string means none. The search also matches it. |
| `choices` | array | none | Each entry is a bare value, which is also its label, or `{ value = v, label = "..." }`. Shown as a segmented strip, or as a dropdown when the strip is too wide. |
| `min` | number | none. The slider uses `0`. | Lower bound of the slider. When set, the server also clamps incoming values to it. |
| `max` | number | none. The slider uses `1`. | Upper bound of the slider. When set, the server also clamps incoming values to it. |
| `step` | number | none, which leaves the slider free | Snap increment, counted from `min`. Zero or missing leaves the value free. |
| `decimals` | number | `0` when `step` is a whole number above zero, otherwise `2` | Places shown in the readout. The slider rounds to the same count. |
| `bKeybind` | boolean | none | On a `"number"` option, shows a key button. The button binds a `KEY_*`, `MOUSE_*` or mouse wheel code. Escape cancels a capture. Right-click restores the default. |

Two details matter for sliders. A number option with no `min` and `max` gets a slider from `0` to `1`, so set both when the range is different. The ConVar itself never clamps, so code that reads a number should clamp it to the same range, as the entity menu does.

### Which control a row gets

| Order | Condition | Control |
| --- | --- | --- |
| 1 | `bKeybind` is set and the type is `"number"` | Key button |
| 2 | `choices` is a table | Segmented strip or dropdown |
| 3 | The type is `"boolean"` | Switch |
| 4 | The type is `"number"` | Slider |
| none | Anything else | No row. The option still works through the API. |

### Reading and writing values

| Call | Realm | Behavior |
| --- | --- | --- |
| `marauth.option:Get(optionID, fallback)` | client | Returns the cached value when one is set, otherwise the ConVar value. For a registered boolean, number or string, the ConVar always answers, so `fallback` only applies to unregistered ids and to other types with nothing set. |
| `marauth.option:Set(optionID, value)` | client | Writes the ConVar, which fires the change callback. Other types update the in-memory value and call `OnChanged(nil, value)` directly. Numbers are not clamped here. |
| `marauth.option:Get(client, optionID, fallback)` | server | Returns the non-default value the client sent, or `fallback`. A default value is never stored. |
| `marauth.option:Set(client, optionID, value)` | server | Does nothing for an id the server has not registered. Otherwise it stores the value for that client without checking it, and sends `option.changed` to them. The client updates its cache only. Its ConVar and `OnChanged` are not touched. |

### Change callbacks and networking

- When a client's ConVar changes, the client updates its cache, clearing it when the value equals the default. It then calls `OnChanged(oldValue, newValue)`. When `networked` is true, it also sends `option.changed` to the server.
- The server accepts `option.changed` only for ids it has registered with `networked` set. It runs the value through a type check and clamp, then stores non-default values under the player's SteamID64. A default value clears the entry.
- The server's receiver skips the per-message cooldown but still counts against the per-client message budget.
- On join, the client sends every non-default networked value in one `option.replay` message, after `InitPostEntity`. The server accepts at most 256 entries.
- When the player disconnects, the server drops their entries.
- A non-networked option is never sent to the server, so a value the server set with `Set` stays stale once the player changes it.

### Settings tab

- Each category is a page. Pages and rows sort alphabetically, ignoring leading punctuation.
- The search field matches the id, label, category and description. Every word you type must match.
- The `privilege` check runs when the tab builds. A row for a player who does not hold the privilege is never created.
- Every control writes through `marauth.option:Set`, so a networked change reaches the server without extra code.

## Config

### Where the defaults live

| File | Realm | What it holds |
| --- | --- | --- |
| `gamemode/src/services/config/sh_config.lua` | shared | Defaults for the core framework systems. |
| `gamemode/src/services/database/sv_database.lua` | server | `MARAUTH_CONFIG_DATABASE`, the connection defaults. |
| `gamemode/addons/<addon>/shared/config.lua` | shared | Defaults owned by one addon. |
| `gamemode/addons/<addon>/server/config.lua` | server | Defaults for an addon that holds secrets or server-only tuning. |

`src/services/config/` holds only `boot.lua`, which places it in the `highest` service tier, and `sh_config.lua`. Files with the `sh_` prefix are sent to every client, because the loader calls `AddCSLuaFile` on them. Keep keys and webhooks in `sv_` files or in a server-only addon folder.

### Load order

| Step | Where | What runs |
| --- | --- | --- |
| 1 | `DeriveGamemode("marauth")`, run from the schema's `init.lua` | The framework boots. `sh_config.lua` sets every default, and `sv_database.lua` fills `MARAUTH_CONFIG_DATABASE`. Framework services register their options. |
| 2 | Schema `init.lua`, after the `DeriveGamemode` line | Your assignments here override step 1. The schema manual uses this for `MARAUTH_CONFIG_DATABASE.prefix`. |
| 3 | `GM:Initialize`, framework addons | Each framework addon's `config.lua` runs, and its options register. |
| 4 | `marauth.schema:Initialize`, schema boot, `src/`, factions, classes, items, schema addons | Schema addons run their config files and register their options. |
| 5 | `marauth.schema:LoadConfig`, same function | The `src/config/` folder loads. This is the last word on every global. |
| 6 | `GM:Initialize`, server, after the schema loads | The database connects with `MARAUTH_CONFIG_DATABASE`. Then `data/marauth/database.json` overrides the connection keys. |
| 7 | `OnSchemaLoaded` | Fires after step 5. Read schema values here if a hook needs them. |

### Overriding a default

| File | Realm | Use for |
| --- | --- | --- |
| `gamemode/src/config/sh_general.lua` | shared, sent to clients | Most overrides |
| `gamemode/src/config/sv_general.lua` | server only | Webhooks, API keys, and anything a client must not read |
| `gamemode/src/config/cl_*.lua` | client only | Client-only tuning |
| `gamemode/src/config/maps/<mapname>.lua` | shared | Overrides for one map. Loads only on that map. |
| `gamemode/src/config/maps/<mapname>/` | by filename prefix | Several files for one map |

- Assign the global. The schema file wins because it loads last, so a schema does not need `or`.
- Files with no prefix are shared.
- `src/config/` is skipped by the schema's autoload sweep. Only `LoadConfig` reads it.
- If the active map has no map config, the server prints a warning and carries on with the root config.
- On a reload pass the whole `src/config/` tree is included again, so schema values survive a refresh.
- The framework uses `MARAUTH_CONFIG_NET_BUDGET = MARAUTH_CONFIG_NET_BUDGET or 120` for a few globals. The form keeps a value that was set earlier, such as in `init.lua` or in a previous reload pass. Plain assignments reset on every re-run of the framework file.

### Catalogue of framework constants

Every name below is declared by the framework. The default is the value the code assigns. Tables are summarized.

#### Intro and menu music

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_MUSIC_MAIN` | `"music/hl2_song2.mp3"` | Track the character menu plays, relative to `sound/`. |
| `MARAUTH_CONFIG_MUSIC_INTRO` | `"music/hl2_song2.mp3"` | Track the intro plays. `MARAUTH_CONFIG_INTRO_MUSIC` is built from it. |

#### Intro sequence

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_INTRO_MUSIC` | `"sound/" .. MUSIC_INTRO` | Full path of the intro track. |
| `MARAUTH_CONFIG_INTRO_MUSIC_VOLUME` | `1.0` | Volume of the intro track. |
| `MARAUTH_CONFIG_INTRO_MUSIC_FADE_IN` | `0.3` | Seconds the track takes to fade in. |
| `MARAUTH_CONFIG_INTRO_MUSIC_FADE_OUT` | `5` | Seconds the track takes to fade out when the intro closes. |
| `MARAUTH_CONFIG_INTRO_LOGO_WIDTH` | `0.6` | Logo width as a share of the intro width. |
| `MARAUTH_CONFIG_INTRO_LOGO_ASPECT` | `2.9848` | Logo width divided by its height. |
| `MARAUTH_CONFIG_INTRO_LOGO_FADE_IN` | `0.5` | Seconds the logo takes to fade in. |
| `MARAUTH_CONFIG_INTRO_LOGO_DRAW_TIME` | `4.4` | Seconds the logo strokes take to draw on. Each stroke takes 1.2 seconds within this total. |
| `MARAUTH_CONFIG_INTRO_LOGO_HOLD` | `9.9` | Seconds after the logo starts before the intro closes on its own. Space closes it sooner. |
| `MARAUTH_CONFIG_INTRO_LOGO_HEADER` | `{0.3512, 0.4256}` | UV band of the small header line above the logo. |
| `MARAUTH_CONFIG_INTRO_LOGO_STROKES` | 21 rectangles | Pieces the logo draws in, each `{u0, v0, u1, v1, direction}`. Without them the logo reveals in even columns. |
| `MARAUTH_CONFIG_INTRO_SPRITE` | `MARAUTH_MATERIAL_GRADIENT_RADIAL` | Material of the drifting motes behind the text. |
| `MARAUTH_CONFIG_INTRO_PRE_TEXT_DELAY` | `11` | Seconds after the music starts before the narrative lines appear. |
| `MARAUTH_CONFIG_INTRO_TEXT_FADE_IN` | `0.5` | Seconds each narrative line takes to fade in. |
| `MARAUTH_CONFIG_INTRO_TEXT_HOLD` | `6` | Seconds the narrative lines stay on screen. |
| `MARAUTH_CONFIG_INTRO_TEXT_FADE_OUT` | `0.25` | Seconds the narrative lines take to fade out. |
| `MARAUTH_CONFIG_INTRO_PRE_DOSSIER_DELAY` | `1` | Seconds between the narrative fade-out and the dossier. |
| `MARAUTH_CONFIG_INTRO_DOSSIER_ROW_INTERVAL` | `3.6` | Seconds between the starts of successive dossier rows. |
| `MARAUTH_CONFIG_INTRO_DOSSIER_ROW_FADE_OUT` | `1` | Seconds the dossier rows take to fade out. |
| `MARAUTH_CONFIG_INTRO_DOSSIER_LINE_SOUNDS` | 3 `.ogg` paths | Typing cues. Each row uses the next cue in turn. |
| `MARAUTH_CONFIG_INTRO_DOSSIER_LINE_VOLUME` | `0.55` | Volume of the typing cues. |
| `MARAUTH_CONFIG_INTRO_POST_DOSSIER_DELAY` | `2.4` | Seconds after the dossier finishes typing before it fades. |
| `MARAUTH_CONFIG_INTRO_POST_DOSSIER_FADE_BUFFER` | `1.25` | Extra seconds after the dossier fades before the logo starts. |
| `MARAUTH_CONFIG_INTRO_TYPEWRITER_INTERVAL` | `0.055` | Seconds per character typed in the dossier. |
| `MARAUTH_CONFIG_INTRO_CLOSE_CHILD_FADE` | `2` | Seconds each element takes to fade when the intro closes. |
| `MARAUTH_CONFIG_INTRO_CLOSE_CHILD_DELAY` | `0.75` | Seconds before each element starts its close fade. |
| `MARAUTH_CONFIG_INTRO_CLOSE_DELAY` | `4.75` | Seconds after the close starts before the music fade and the stage removal. |
| `MARAUTH_CONFIG_INTRO_CLOSE_SOUND` | `"ambient/machines/keyboard2_clicks.wav"` | Sound played when Space skips the logo hold. |
| `MARAUTH_CONFIG_INTRO_LINES` | 2 strings | Narrative lines. `[b]...[/b]` marks bold text. |
| `MARAUTH_CONFIG_INTRO_DOSSIER` | 3 rows | `{label, value}` rows. The `{charname}` and `{map}` tokens expand when the intro shows. |

#### Usergroups

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_USERGROUPS_DEFAULT` | `user`, `admin` (immunity 50), `superadmin` (immunity 100) | Seed groups, written when the usergroup table is empty. The database is the source of truth after that. |
| `MARAUTH_CONFIG_USERGROUPS` | Built from the seeds | Legacy `{ name, color, rank }` view, rebuilt by `marauth.usergroup`. New code should call `marauth.usergroup:Get(id)`. |
| `MARAUTH_CONFIG_USERGROUP_PROVIDE_CAMI` | `true` | Whether marauth answers the CAMI access hooks. Set to false when another admin mod does. |
| `MARAUTH_CONFIG_USERGROUP_STAFF_IMMUNITY` | `50` | Immunity at which a group counts as staff for coarse checks, such as the access gate. |
| `MARAUTH_CONFIG_USERGROUP_STRICT` | `false` | When true, a privilege is held only where a group's own ladder grants it. The top tier still holds everything. |

#### Networking

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_NET_COOLDOWN` | `0.1` | Seconds between two messages of one name from one player. Receivers registered with `bNoDelay` skip it. |
| `MARAUTH_CONFIG_NET_BUDGET` | `120` | Most inbound messages one client may send per second, across every name. Zero or less turns it off. |
| `MARAUTH_CONFIG_NET_MAX_PENDING_CHUNKS` | `4` | Chunked uploads one client may have half-received at once. |

#### Chat

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_CHAT_MESSAGE_MAX` | `512` | Longest chat message, in bytes, that the server accepts and relays. |
| `MARAUTH_CONFIG_CHAT_SPAM_WARN` | `3` | Spam points at which the speaker is warned. |
| `MARAUTH_CONFIG_CHAT_SPAM_MUTE` | `4` | Spam points at which the speaker is muted automatically. |
| `MARAUTH_CONFIG_CHAT_SPAM_DECAY` | `10` | Seconds between decay ticks. Each tick removes one point from every player. |
| `MARAUTH_CONFIG_CHAT_SPAM_MUTE_DURATION` | `60` | Seconds the automatic mute lasts. |
| `MARAUTH_CONFIG_CHAT_OOC_ENABLED` | `true` | Whether global `/ooc` is open. Off stops it for everyone, staff included. Local OOC is unaffected. |
| `MARAUTH_CONFIG_CHAT_OOC_DELAY` | `5` | Minimum seconds between `/ooc` sends from one player. Admins bypass it. |
| `MARAUTH_CONFIG_CHAT_OOC_RATE_LIMIT` | `6` | Most `/ooc` sends per 10 minutes per player. Admins bypass it. |
| `MARAUTH_CONFIG_CHAT_VOICE_WHISPER` | `200` | Voice hearing distance for whisper, in units. Mirrors the whisper text class. |
| `MARAUTH_CONFIG_CHAT_VOICE_SPEAK` | `400` | Voice hearing distance for speech, in units. |
| `MARAUTH_CONFIG_CHAT_VOICE_YELL` | `700` | Voice hearing distance for yelling, in units. |
| `MARAUTH_CONFIG_CHAT_TYPING_DISTANCE` | `512` | Distance at which the typing dots fade out, in units. |
| `MARAUTH_CONFIG_CHAT_CONNECT_MESSAGES` | `true` | Print a joined line in chat when a player finishes connecting. |
| `MARAUTH_CONFIG_CHAT_DISCONNECT_MESSAGES` | `true` | Print a left line in chat when a player disconnects. |
| `MARAUTH_CONFIG_CHAT_CONNECTION_BOTS` | `false` | Count bots for the joined and left lines. |
| `MARAUTH_CONFIG_CHAT_DISCONNECT_REASON` | `true` | Add the engine's disconnect reason to the left line. |

#### Inventory

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_INVENTORY_SYNC_DEBOUNCE` | `0.05` | Seconds over which inventory changes are merged before the owner gets one update. |
| `MARAUTH_CONFIG_INVENTORY_SAVE_DEBOUNCE` | `5` | Seconds between an inventory change and its save. A crash can lose up to this much. |
| `MARAUTH_CONFIG_INTEGRITY_REPORT_CAP` | `35` | Most `inventory.integrityFailed` reports handled per net call. |

#### Progression

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_SKILL_MAX_LEVEL` | `99` | Level ceiling for skills that do not set `maxLevel`. |
| `MARAUTH_CONFIG_SKILL_TIER_STEP` | `10` | Levels per proficiency tier. |
| `MARAUTH_CONFIG_FACTION_MAX_LEVEL` | `99` | Level ceiling for factions that do not set `FACTION.maxLevel`. A value of `-1` on a faction turns its progression off. |
| `MARAUTH_CONFIG_FACTION_XP_PER_LEVEL` | `200` | Faction XP per level, on a linear curve, unless `FACTION.xpPerLevel` is set. |
| `MARAUTH_CONFIG_XP_MULTIPLIER` | `1` | Multiplier on every skill and faction award. Use it for events. |
| `MARAUTH_CONFIG_SKILL_SCAVENGING` | `"scavenging"` | Skill id that searched containers pay into. Does nothing until a schema registers that skill. `false` unwires it. |
| `MARAUTH_CONFIG_SKILL_HEALING` | `"healing"` | Skill id that treated injuries pay into. The same rules apply. |

#### Practice and sleep

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_PRACTICE_ENABLED` | `true` | When on, skill awards bank as practice and become XP only once the character sleeps or is away long enough. |
| `MARAUTH_CONFIG_PRACTICE_CAP_LEVELS` | `1.5` | Most practice a skill can bank, as a multiple of the XP of its next level. |
| `MARAUTH_CONFIG_PRACTICE_CAP_MIN` | `1500` | Floor for the practice cap. |
| `MARAUTH_CONFIG_PRACTICE_BED_FRACTION` | `0.3` | Share of banked practice that each bed tick turns into XP. |
| `MARAUTH_CONFIG_PRACTICE_BED_MINIMUM` | `25` | Least XP per skill that a bed tick turns into. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_BED` | `1` | Share of slept practice that pays out in a bed. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_WELL_RESTED` | `1.15` | Same, in a bed with food and water at or above the well-fed level. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_PASSED_OUT` | `0.6` | Same, when the character passed out. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_OFFLINE` | `0.85` | Same, when slept off while logged out. |
| `MARAUTH_CONFIG_PRACTICE_WELL_FED_LEVEL` | `50` | Food and water level that the well-rested quality needs. |
| `MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS` | `1800` | Seconds away before banked practice is slept on at the next load. |
| `MARAUTH_CONFIG_PRACTICE_DEATH_LOSS` | `0.5` | Share of unslept practice lost on death. |

#### Crafting repeats

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_CRAFT_REPEAT_DECAY` | `0.85` | Share of the previous craft's payment that each repeat pays. |
| `MARAUTH_CONFIG_CRAFT_REPEAT_FLOOR` | `0.25` | Lowest share a repeat pays. |
| `MARAUTH_CONFIG_CRAFT_REPEAT_RECOVERY` | `360` | Seconds for the repeat count to drop by one. |
| `MARAUTH_CONFIG_CRAFT_FIRST_BONUS` | `2` | Multiplier on the first craft of anything the character has never made. |

#### Blueprint research

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_RESEARCH_LEVEL_OFFSET` | `10` | Levels below a recipe's skill requirement at which its blueprint can be researched or reverse engineered. |
| `MARAUTH_CONFIG_RESEARCH_DURATION` | `10` | Seconds one bench experiment takes. |
| `MARAUTH_CONFIG_REVERSE_ENGINEER_DURATION` | `30` | Seconds that taking an item apart takes. |
| `MARAUTH_CONFIG_RESEARCH_DISCOVERY_XP_SCALE` | `3` | Raw XP for working out a design the first time, as a multiple of the recipe's `craftingXP`. |
| `MARAUTH_CONFIG_RESEARCH_COPY_XP_SCALE` | `0.5` | Raw XP for each further copy of a known design, as a multiple of `craftingXP`. |
| `MARAUTH_CONFIG_RESEARCH_INSIGHT_XP_SCALE` | `0.1` | Raw XP for each new insight from a failed experiment, as a multiple of `craftingXP`. |
| `MARAUTH_CONFIG_RESEARCH_MAX_PARTS` | `6` | Most distinct materials in one experiment. |
| `MARAUTH_CONFIG_RESEARCH_MAX_COUNT` | `10` | Most of any one material in one experiment. |

#### Whitelists and blacklists

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_WHITELIST_ENABLED` | `false` | Master switch for the role gate. When off, every whitelist check passes. It is read at call time. It is separate from `MARAUTH_CONFIG_ACCESS_ENFORCE`. |
| `MARAUTH_CONFIG_BLACKLIST_SWEEP_INTERVAL` | `60` | Seconds between blacklist expiry sweeps. A sweep never kicks anyone. |

#### Item use

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_USE_CANCEL_DIST` | `32` | Units a player may drift from where a Use action started before it cancels. |

#### Database

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_DATABASE` | `module = "sqlite"`, `host = "127.0.0.1"`, `port = 3306`, `username = ""`, `password = ""`, `database = "marauth"`, `prefix = "marauth"`, `thinkInterval = 1` | Connection settings. Server only. Keys you leave out keep these values. `data/marauth/database.json` overrides the connection keys at connect time. |
| `MARAUTH_CONFIG_DATABASE_DEFAULT_THINK` | `1` | Queue tick interval used when `MARAUTH_CONFIG_DATABASE.thinkInterval` is nil. |

#### Character and faction defaults

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_DEFAULT_FACTION` | `0` | Faction index given to new characters. |
| `MARAUTH_CONFIG_PERSIST_FACTION` | `true` | Whether a character keeps the faction it was last put into. Schemas that assign factions fresh each session set it to false. |
| `MARAUTH_CONFIG_DEFAULT_CLASS` | `0` | Class index for new characters and bots. `0` means no class. |
| `MARAUTH_CONFIG_CHARACTER_LIMIT` | `3` | Base character slots, passed through the `GetCharacterLimit` hook. |
| `MARAUTH_CONFIG_CHARACTER_LIMIT_MAX` | `12` | Ceiling on the resolved slot count. |
| `MARAUTH_CONFIG_CHARACTER_NAME_MIN` | `2` | Shortest character name the server accepts. |
| `MARAUTH_CONFIG_CHARACTER_NAME_MAX` | `32` | Longest character name the server accepts. |
| `MARAUTH_CONFIG_PLAYER_DATA_DEFAULT` | `"[]"` | `data` value written for a first-time player row. |
| `MARAUTH_CONFIG_BOT_DEFAULT_MODEL` | `"models/player/kleiner.mdl"` | Model for a bot when its faction has no model list or the lookup fails. |

#### Spawn selection

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_SPAWN_TIMEOUT` | `60` | Seconds a spawn picker stays open before the framework chooses for the player. |
| `MARAUTH_CONFIG_SPAWN_SELECT_SINGLE` | `false` | Whether a role with exactly one spawn zone still gets the picker. |

#### Movement

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_SPEED_WALK` | `68` | Walk speed in units per second, set on spawn. |
| `MARAUTH_CONFIG_SPEED_RUN` | `185` | Sprint speed in units per second, set on spawn. |
| `MARAUTH_CONFIG_SPEED_SLOW_WALK` | `95` | Slow-walk speed in units per second, set on spawn. |
| `MARAUTH_CONFIG_SPEED_CROUCH_FRACTION` | `0.5` | Crouched speed as a share of walk speed. |
| `MARAUTH_CONFIG_SPEED_LADDER` | `100` | Ladder climb speed in units per second, set on spawn. |
| `MARAUTH_CONFIG_JUMP_POWER` | `160` | Jump power set on spawn. |

#### Stamina

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_STAMINA_MAX` | `100` | Stamina ceiling. |
| `MARAUTH_CONFIG_STAMINA_DRAIN` | `8` | Points spent per second of running. Nothing else drains stamina. |
| `MARAUTH_CONFIG_STAMINA_REGEN` | `12.5` | Points recovered per second once the delay has passed. |
| `MARAUTH_CONFIG_STAMINA_REGEN_DELAY` | `1.5` | Seconds without running before recovery starts. |
| `MARAUTH_CONFIG_STAMINA_RECOVER_FRACTION` | `0.3` | Share of the meter a winded player must recover before sprinting again. |
| `MARAUTH_CONFIG_STAMINA_RUN_THRESHOLD` | `0.5` | How far (0 to 1) between walk and run speed the player must move for holding sprint to count as running. |

#### Fall damage

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_FALLDAMAGE_ENABLED` | `true` | Whether landings hurt where no region or zone says otherwise. Off makes fall damage opt-in. |
| `MARAUTH_CONFIG_FALLDAMAGE_SAFE_SPEED` | `330` | Impact speed, in units per second, that a landing must exceed before it hurts. |
| `MARAUTH_CONFIG_FALLDAMAGE_FATAL_SPEED` | `800` | Impact speed at which a landing deals `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE`. |
| `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE` | `100` | Damage dealt at `FATAL_SPEED`, before region and zone scaling. |
| `MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED` | `1000` | Impact speed that kills outright. Only places with fall damage switched off, a cushion, protection, an exempt faction or class, or a `ModifyFallDamage` hook can save the player. |
| `MARAUTH_CONFIG_FALLDAMAGE_SPAWN_PROTECTION` | `2` | Seconds after spawning in which landings deal no damage. |
| `MARAUTH_CONFIG_FALLDAMAGE_CROUCH_SCALE` | `0.8` | Damage multiplier for a player who lands crouched. |
| `MARAUTH_CONFIG_FALLDAMAGE_SURFACE_SCALES` | snow 0.6, slosh 0.7, sand 0.75, foliage 0.8, grass 0.9, dirt 0.9 | Damage multiplier by the `MAT_*` surface landed on. Unlisted surfaces take full damage. |
| `MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_DAMAGE` | `10` | Damage at or above which a landing hobbles the player. |
| `MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_DURATION` | `10` | Seconds a hobble lasts after a `FATAL_DAMAGE` landing. Lighter landings hobble for less time. |
| `MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_SPEED` | `0.3` | Share of movement speed left right after a `FATAL_DAMAGE` landing. |
| `MARAUTH_CONFIG_FALLDAMAGE_VIEW_PUNCH` | `20` | Strongest view kick, in degrees, from a `FATAL_DAMAGE` landing. |

#### Hands SWEP

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_HANDS_MAX_FORCE` | `16500` | Constraint force that holds a carried entity. Higher resists being torn free. |
| `MARAUTH_CONFIG_HANDS_DROP_VELOCITY_MAX` | `150` | Cap on the residual velocity a carried entity keeps when dropped. |
| `MARAUTH_CONFIG_HANDS_THROW_VELOCITY_MAX` | `150` | Cap on the launch velocity of a thrown entity. |
| `MARAUTH_CONFIG_HANDS_RANGE_MAX` | `96` | Hull trace reach, in units, for knocking, pushing and punching. |
| `MARAUTH_CONFIG_HANDS_CARRY_MASS_MAX` | `160` | Heaviest physics mass that can be picked up. |

#### Weapon raise

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_RAISE_TOGGLE_COOLDOWN` | `0.25` | Minimum seconds between raise toggles from any source. |
| `MARAUTH_CONFIG_RAISE_HOLD_TIME` | `0.45` | Seconds the reload key must be held to flip the raise state. A quick tap still reloads. |
| `MARAUTH_CONFIG_RAISE_TAP_WINDOW` | `0.5` | Most seconds between two primary-fire presses that count as a double-tap raise. |
| `MARAUTH_CONFIG_RAISE_TAP_COOLDOWN` | `0.04` | Minimum seconds between two accepted fire taps on a lowered weapon. |
| `MARAUTH_CONFIG_RAISE_TAP_FIRE_LOCK` | `0.3` | Seconds after a double-tap raise in which primary fire stays blocked. |
| `MARAUTH_CONFIG_RAISE_TAP_SOUND` | `"weapons/smg1/switch_single.wav"` | Click played for each fire press on a lowered weapon. An empty string makes it silent. |
| `MARAUTH_CONFIG_RAISE_TAP_SOUND_LEVEL` | `60` | Sound level (falloff distance) for the click. |
| `MARAUTH_CONFIG_RAISE_ALWAYS` | `gmod_camera`, `gmod_tool`, `swep_construction_kit`, `weapon_physgun`, each `true` | Weapon classes that stay raised and cannot be lowered. Add a class to keep it raised, or set a class to `nil` to let it be lowered. |
| `MARAUTH_CONFIG_BUILDING_TOOL_WEAPONS` | `gmod_tool`, `swep_construction_kit`, `weapon_physgun`, each `true` | Weapon classes for which the `+menu` bind opens the spawnmenu instead of the Marauth tab. |
| `MARAUTH_CONFIG_RAISE_VM_POS` | `Vector(8, -2, -1)` | Viewmodel offset while lowered. `SWEP.LoweredViewModelPos` overrides it per weapon. |
| `MARAUTH_CONFIG_RAISE_VM_ANG` | `Angle(-10, 35, -5)` | Viewmodel rotation while lowered. `SWEP.LoweredViewModelAng` overrides it per weapon. |
| `MARAUTH_CONFIG_RAISE_VM_SPEED` | `8` | Ease speed for the lowered viewmodel. Higher snaps faster. |

#### Option defaults

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED` | `true` | Value of `data.networked` when an option does not set it. Read when `marauth.option:Add` runs. |

#### Durability

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_DURABILITY` | `true` | Master switch for item condition. Off stops wear and breaks, and existing stored values are kept. |
| `MARAUTH_CONFIG_DURABILITY_NOTIFY` | `true` | Whether the owner is notified when an item breaks. |

#### PAC3 parts

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_PAC` | `true` | Master switch for cosmetic part attachment. Off makes `marauth.pac:Attach` refuse. |
| `MARAUTH_CONFIG_PAC_FALLBACK` | `true` | Use the framework's own bone renderer for parts when PAC3 is not installed. |

#### Player vocals

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_VOCAL_PAIN` | male 6 clips, female 6 clips | Pain sounds by gender, for roles that declare none. Roles override with `painSounds`. |
| `MARAUTH_CONFIG_VOCAL_PAIN_LEVEL` | `75` | Sound level for pain vocals. |
| `MARAUTH_CONFIG_VOCAL_PAIN_PITCH` | `{ 95, 105 }` | Pitch range rolled for each emission. A single number fixes the pitch. |
| `MARAUTH_CONFIG_VOCAL_PAIN_COOLDOWN` | `0.65` | Minimum seconds between pain vocals from one player. |
| `MARAUTH_CONFIG_VOCAL_DEATH` | male 3 clips, female 3 clips | Death sounds by gender. Roles override with `deathSounds`. |
| `MARAUTH_CONFIG_VOCAL_DEATH_LEVEL` | `85` | Sound level for death vocals. |
| `MARAUTH_CONFIG_VOCAL_DEATH_PITCH` | `{ 95, 105 }` | Pitch range for death vocals. |
| `MARAUTH_CONFIG_VOCAL_YAWN` | male 5 clips, female 1 clip | Yawn sounds by gender. A role set to `false` does not yawn. |
| `MARAUTH_CONFIG_VOCAL_YAWN_LEVEL` | `68` | Sound level for yawns. |
| `MARAUTH_CONFIG_VOCAL_YAWN_PITCH` | `{ 92, 108 }` | Pitch range for yawns. |

#### Ragdolls

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_RAGDOLL_LIFETIME` | `120` | Seconds a corpse stays in the world. `0` keeps it until something else removes it. |
| `MARAUTH_CONFIG_RAGDOLL_REMOVE_ON_SPAWN` | `false` | Remove a player's corpse when they respawn. |
| `MARAUTH_CONFIG_RAGDOLL_REMOVE_ON_DISCONNECT` | `false` | Remove a player's corpse when they disconnect. |
| `MARAUTH_CONFIG_RAGDOLL_VELOCITY_SCALE` | `1` | Share of the death velocity carried into every bone. `0` drops the corpse in place. |
| `MARAUTH_CONFIG_RAGDOLL_FORCE_SCALE` | `1` | Share of the killing blow's force applied to the nearest bone. `0` disables the punch. |
| `MARAUTH_CONFIG_RAGDOLL_IMPACT_WINDOW` | `1` | Seconds in which only the hardest impact on a living body counts. |
| `MARAUTH_CONFIG_RAGDOLL_DROP_CUSHION` | `3` | Seconds after the physgun lets go of a living body in which its next hard landing deals no damage. |

#### Workshop content gate

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_WORKSHOP_ENFORCE` | `true` | Master switch for the collection gate. A schema can override it with `SCHEMA.workshopEnforce`. |
| `MARAUTH_CONFIG_WORKSHOP_REQUIRE_ALL` | `false` | `false` kicks only players who have none of the addons. `true` requires every addon. A schema can override it with `SCHEMA.workshopRequireAll`. |
| `MARAUTH_CONFIG_WORKSHOP_KICK_MESSAGE` | "You are missing required server content. Subscribe to the workshop collection at %s, then reconnect." followed by a line about enabling addons | Kick text. A schema can override it with `SCHEMA.workshopKickMessage`. |
| `MARAUTH_CONFIG_WORKSHOP_CHECK_DELAY` | `5` | Seconds after a player's first spawn before the content check is sent. |
| `MARAUTH_CONFIG_WORKSHOP_TIMEOUT` | `0` | Seconds a client has to report its verdict before it is kicked. `0` disables the timeout. |

#### Logs

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_LOGS_RETENTION_DAYS` | `14` | Days a log record is kept before the hourly sweep removes it. `0` keeps everything, up to the row ceiling. |
| `MARAUTH_CONFIG_LOGS_MAX_ROWS` | `1000000` | Most log rows kept. The oldest go first. `0` means no ceiling. |
| `MARAUTH_CONFIG_LOGS_SEARCH_DAYS` | `7` | Days a free-text log search reaches back when no period is picked. |

#### Access gate

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_ACCESS_ENFORCE` | `false` | Seed for the connect gate. Once an admin toggles it in game, the state file wins. |
| `MARAUTH_CONFIG_ACCESS_ROOT` | `{}` | SteamID64s that always pass the gate, even when the database is unreachable. |
| `MARAUTH_CONFIG_ACCESS_URL` | `"https://project-marauth.com"` | Fills `{url}` in the access messages. Empty drops the token. |
| `MARAUTH_CONFIG_ACCESS_SWEEP_INTERVAL` | `60` | Seconds between expiry sweeps. |
| `MARAUTH_CONFIG_ACCESS_MESSAGES` | `not_listed`, `expired`, `denied`, `not_ready` | Rejection text per reason. The tokens `{reason}`, `{expiry}`, `{url}` and `{discord_url}` are filled in. `{discord_url}` takes `MARAUTH_CONFIG_LINK_DISCORD`. |

#### Bans

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_BAN_SWEEP_INTERVAL` | `60` | Seconds between ban sweeps, which drop lapsed bans from the live cache. |
| `MARAUTH_CONFIG_BAN_URL` | `""` | Appeal link that fills `{url}` in ban messages. Empty drops the token. |
| `MARAUTH_CONFIG_BAN_MESSAGES` | `banned`, `device`, `ip` | Disconnect text per ban kind. The tokens `{reason}`, `{expiry}` (or "never") and `{url}` are filled in. |

#### Moderation

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_MODERATION_SWEEP_INTERVAL` | `15` | Seconds between sweeps that end mutes, gags and timeouts, and retry unconfirmed platform syncs. |
| `MARAUTH_CONFIG_MODERATION_SYNC` | `true` | Record in-game sanctions on the platform through Relay when a backend is connected. |
| `MARAUTH_CONFIG_MODERATION_ANNOUNCE` | `kick`, `ban`, `ooc_timeout`, each `true` | Sanction kinds announced to everyone in chat. Staff always see them in the activity feed. |
| `MARAUTH_CONFIG_MODERATION_ANNOUNCE_REASON` | `true` | Include the staff member's reason in the announcement. |
| `MARAUTH_CONFIG_MODERATION_DURATIONS` | mute and gag: 15m, 1h, 1d, 1w, perm. ooc_timeout: 30m, 2h, 1d, 1w, perm. ban: 1d, 3d, 1w, 4w, perm. | Duration presets for the Records dialogs. The first entry is the default. |
| `MARAUTH_CONFIG_MODERATION_MUTED_COMMANDS` | `pm`, `reply`, each `true` | Commands a muted player cannot run, on top of the chat classes. Private messages skip the chat pipeline, so they must be listed here. |
| `MARAUTH_CONFIG_MODERATION_KICK_MESSAGE` | "You were kicked by staff. Reason: {reason}" | Kick text. The tokens `{reason}` and `{url}` are filled in. |
| `MARAUTH_CONFIG_MODERATION_RECORD_LIMIT` | `100` | Records read per person, newest first, from this server and from the platform. |

#### Addon: account link

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_UNLINKED_RESTRICTIONS` | `false` | Master switch for the limits on accounts without a linked Discord account. |
| `MARAUTH_CONFIG_UNLINKED_CHARACTER_LIMIT` | `1` | Character slots for unlinked accounts. It only ever lowers the limit. |
| `MARAUTH_CONFIG_UNLINKED_QUIZ_COOLDOWN_SCALE` | `4` | Multiplier on a failed quiz's cooldown for unlinked accounts. |
| `MARAUTH_CONFIG_ACCOUNT_LINK_URL` | `"https://project-marauth.com/account"` | Where players link their account. Named in the limit messages. |
| `MARAUTH_CONFIG_UNLINKED_NOTICE_DURATION` | `15` | Seconds the limits notice stays on screen. |

#### Addon: anticheat (server only)

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_ANTICHEAT_ENFORCE` | `false` | Seed for enforcement. Once toggled in game, the addon's state file wins. |
| `MARAUTH_CONFIG_ANTICHEAT_ACTIONS` | `vpn` kicks. `alt`, `evasion`, `familyshare` ban. `wipe`, `silent`, `forged`, `profile` flag. | Action for each detection kind once enforcement is on. |
| `MARAUTH_CONFIG_ANTICHEAT_AUTOBAN_LIMIT` | `5` | Automatic bans allowed inside the window before the addon disables enforcement and says so. |
| `MARAUTH_CONFIG_ANTICHEAT_AUTOBAN_WINDOW` | `600` | Seconds in the autoban window. |
| `MARAUTH_CONFIG_ANTICHEAT_LAN_EXEMPT` | `true` | LAN and loopback addresses are exempt from every check. |
| `MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY` | `""` | proxycheck.io API key. Blank disables proxy detection. |
| `MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_URL` | `"https://proxycheck.io/v2/"` | Lookup endpoint. |
| `MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_TIMEOUT` | `8` | Seconds before a lookup is abandoned. |
| `MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_TTL` | `21600` | Seconds a verdict is trusted. |
| `MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_ERROR_TTL` | `900` | Seconds before a failed lookup is retried. |
| `MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_CONCURRENCY` | `4` | Most lookups in flight at once. |
| `MARAUTH_CONFIG_ANTICHEAT_RISK_THRESHOLD` | `0` | Risk score at which an address counts as a proxy. `0` leaves only the provider's verdict. |
| `MARAUTH_CONFIG_ANTICHEAT_ASN_ALLOW` | `{}` | Autonomous systems never treated as proxies. |
| `MARAUTH_CONFIG_ANTICHEAT_COUNTRY_ALLOW` | `{}` | Country codes whose players are never treated as proxies. |
| `MARAUTH_CONFIG_ANTICHEAT_VPN_STRIKES` | `3` | Distinct proxy addresses on one account before repeated use counts as evasion. |
| `MARAUTH_CONFIG_ANTICHEAT_IDENTIFY_DELAY` | `8` | Seconds after a player's first spawn before their client is asked to identify. |
| `MARAUTH_CONFIG_ANTICHEAT_IDENTIFY_TIMEOUT` | `45` | Seconds to wait for the identify reply before the silence is recorded. |
| `MARAUTH_CONFIG_ANTICHEAT_SHARED_MACHINE_THRESHOLD` | `4` | Accounts one machine may carry before it stops counting as identifying. |
| `MARAUTH_CONFIG_ANTICHEAT_MATCH_CONFIDENCE` | `95` | How sure the comparison must be, in percent, before two installations count as the same one. |
| `MARAUTH_CONFIG_ANTICHEAT_MATCH_PRIOR` | `0.001` | Chance that a player uses one particular banned account's installation, before any trait is compared. |
| `MARAUTH_CONFIG_ANTICHEAT_TRAIT_SMOOTHING` | `50` | How many recorded installations the configured `commonness` values are worth. |
| `MARAUTH_CONFIG_ANTICHEAT_TRAITS` | 8 traits, each `{ stability, commonness }` with optional `group` and `bAnchor` | How likely each trait is to stay the same on one installation, and to be shared by strangers. |
| `MARAUTH_CONFIG_ANTICHEAT_STEAM_API_KEY` | `""` | Steam Web API key. Blank disables the profile score. |
| `MARAUTH_CONFIG_ANTICHEAT_PROFILE_THRESHOLD` | `55` | Profile score at which a flag is raised. |
| `MARAUTH_CONFIG_ANTICHEAT_PROFILE_SCORES` | private 20, fresh 30, nogames 15, vac 15, vac_recent 30, community 15, gamebanned 20, familyshared 10 | Points each Steam profile signal is worth. |
| `MARAUTH_CONFIG_ANTICHEAT_PROFILE_FRESH_DAYS` | `14` | Account age in days that counts as freshly created. |
| `MARAUTH_CONFIG_ANTICHEAT_PROFILE_VAC_RECENT_DAYS` | `180` | Age in days up to which a VAC ban scores as recent. |
| `MARAUTH_CONFIG_ANTICHEAT_MESSAGES` | one line per kind | Text shown to a removed player. |

#### Addon: auris

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_AURIS_LOGGER_ENABLED` | `true` | Whether Auris logs transcriptions at all. |
| `MARAUTH_CONFIG_AURIS_LOGGER_COOLDOWN` | `0.5` | Seconds a speaker waits between logged transcriptions. |
| `MARAUTH_CONFIG_AURIS_DISCORD_ENABLED` | `false` | Post transcriptions to Discord. Needs the webhook below. |
| `MARAUTH_CONFIG_AURIS_DISCORD_ATTACH_AUDIO` | `true` | Attach the raw voice clip, as WAV, to each post. |
| `MARAUTH_CONFIG_AURIS_DISCORD_WEBHOOK_URL` | `""` | Webhook URL. Server only. With Discord enabled and this blank, the bridge logs a warning and does not register. |
| `MARAUTH_CONFIG_AURIS_DISCORD_STEAM_API_KEY` | `""` | Optional Steam Web API key for speaker avatars. Server only. |

#### Addon: builder camera

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_BUILDER_CAMERA_RATE` | `5` | Camera updates per second the server accepts. Clamped to 1 to 10. |
| `MARAUTH_CONFIG_BUILDER_CAMERA_HEARTBEAT` | `1` | Seconds between idle camera heartbeats. The server clamps it between 0.2 and the smaller of 10 and half the timeout. |
| `MARAUTH_CONFIG_BUILDER_CAMERA_TIMEOUT` | `5` | Seconds without a heartbeat before the editor camera session expires. Clamped to 2 to 30. |

#### Addon: death drops

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_DEATHDROPS_SEARCH_CORPSE` | `4` | Seconds a search of a dead body takes. |
| `MARAUTH_CONFIG_DEATHDROPS_SEARCH_DOWNED` | `6` | Seconds a search of a downed, living body takes. |
| `MARAUTH_CONFIG_DEATHDROPS_CORPSE_LIFETIME` | `300` | Seconds a corpse with belongings stays. It replaces `MARAUTH_CONFIG_RAGDOLL_LIFETIME` for that body. |
| `MARAUTH_CONFIG_DEATHDROPS_DISTANCE` | `128` | Units between the searcher and the body during a search. |
| `MARAUTH_CONFIG_DEATHDROPS_ISSUED_BROKEN_VARIANTS` | `true` | Corpses carry the `brokenVariant` of each issued item, in place of the issued row. |
| `MARAUTH_CONFIG_DEATHDROPS_MAX_ROWS` | `16` | Most rows the belongings grid grows to. |
| `MARAUTH_CONFIG_DEATHDROPS_HARVEST_TIME` | `5` | Seconds it takes to cut gear free, where a schema requires it. |
| `MARAUTH_CONFIG_DEATHDROPS_MUTILATE_TIME` | `8` | Seconds it takes to butcher a corpse. |

#### Addon: discord error logger (server only)

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_DISCORD_ERROR_LOGGER_CHANNEL_WEBHOOK` | `""` | Discord webhook that receives server error reports. Blank turns the logger off. |

#### Addon: drag

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_DRAG_REACH` | `128` | Units from a player's eyes to the center of the person they take hold of. |
| `MARAUTH_CONFIG_DRAG_FOLLOW_DISTANCE` | `52` | Gap, in units, kept between the two players. |
| `MARAUTH_CONFIG_DRAG_BREAK_DISTANCE` | `220` | Distance at which the grip is lost. |
| `MARAUTH_CONFIG_DRAG_PULL_RATE` | `4` | Units per second of pull for each unit past the follow distance. |
| `MARAUTH_CONFIG_DRAG_SPEED_FACTOR` | `0.8` | Share of walk speed the dragger moves at. |
| `MARAUTH_CONFIG_DRAG_BODY_SPEED` | `150` | Fastest an unconscious body is pulled, in units per second. |
| `MARAUTH_CONFIG_DRAG_BODY_LIFT` | `32` | Height above the dragger's feet at which an unconscious body's chest is held. |

#### Addon: frisk

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_FRISK_DURATION` | `5` | Seconds a search takes. |
| `MARAUTH_CONFIG_FRISK_DISTANCE` | `128` | Units between the searcher and the person searched, during the search. |

#### Addon: groups

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_GROUP_CREATION_COST` | `0` | Currency charged to the founder when a group is created. |
| `MARAUTH_CONFIG_GROUP_MAX_LED` | `3` | Most groups one character may lead at the same time. 0 disables the limit. |
| `MARAUTH_CONFIG_GROUP_COLOR_PRESETS` | 12 named colors | Presets shown next to the custom color mixer. |
| `MARAUTH_CONFIG_GROUP_NAME_MIN` | `3` | Shortest group name. |
| `MARAUTH_CONFIG_GROUP_NAME_MAX` | `32` | Longest group name. |
| `MARAUTH_CONFIG_GROUP_NAME_FILTERS` | `{ "offensive" }` | Character name filter lists that group names are also checked against. |
| `MARAUTH_CONFIG_GROUP_ANNOUNCE_MAX` | `200` | Longest broadcast announcement. |
| `MARAUTH_CONFIG_GROUP_ANNOUNCE_HISTORY` | `10` | Announcements kept per group. |
| `MARAUTH_CONFIG_GROUP_MAX_MEMBERS` | `32` | Member cap. `0` disables it. |
| `MARAUTH_CONFIG_GROUP_INVITE_EXPIRE` | `300` | Seconds a pending invite stays open. `0` disables the timer. |
| `MARAUTH_CONFIG_GROUP_INVITE_COOLDOWN` | `10` | Seconds a character must wait between any two invites. `0` disables it. |
| `MARAUTH_CONFIG_GROUP_REINVITE_COOLDOWN` | `120` | Seconds before a group can invite the same character again. `0` disables it. |
| `MARAUTH_CONFIG_GROUP_MAX_RANKS` | `8` | Custom ranks a group may define, not counting the leader. |
| `MARAUTH_CONFIG_GROUP_STORAGE_WIDTH` | `8` | Width of the shared storage grid. |
| `MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_BASE` | `4` | Starting height of the shared storage grid. |
| `MARAUTH_CONFIG_GROUP_STORAGE_PER_MEMBER` | `2` | Members needed for each extra storage row. |
| `MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_MAX` | `12` | Tallest the shared storage grid may grow. |
| `MARAUTH_CONFIG_GROUP_ALIGNMENTS` | three sides: order, outlaw, neutral | Alignment list, each `{ id, name, material, color, description }`. Schemas replace it wholesale. |
| `MARAUTH_CONFIG_GROUP_EMBLEMS` | the emblem registry | Emblems a group can pick, each `{ id, name, material }`. Order sets the grid order. Do not change an `id` once groups exist. |

#### Addon: marketing

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_MARKETING_PRICE_MIN` | `1` | Lowest price a listing may ask. |
| `MARAUTH_CONFIG_MARKETING_PRICE_MAX` | `100000` | Highest price a listing may ask. |
| `MARAUTH_CONFIG_MARKETING_PLACE_DISTANCE` | `192` | Units from the seller's eyes where a listing may be set down. |
| `MARAUTH_CONFIG_MARKETING_OWNER_DISTANCE` | `512` | How close a living seller must be to their listing to stop anyone stealing it. |
| `MARAUTH_CONFIG_MARKETING_STEAL_COOLDOWN` | `180` | Seconds a thief must wait before listing anything themselves. |
| `MARAUTH_CONFIG_MARKETING_LISTING_LIMIT` | `5` | Listings one character may have standing at once. |

#### Addon: near death

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_NEARDEATH_ENABLED` | `true` | Master switch. Off makes a lethal blow kill outright. |
| `MARAUTH_CONFIG_NEARDEATH_BLEEDOUT` | `120` | Seconds a freshly downed character has before the bleedout turns into death. |
| `MARAUTH_CONFIG_NEARDEATH_DAMAGE_PENALTY` | `1.5` | Seconds removed from the bleedout clock per point of damage to a downed body. |
| `MARAUTH_CONFIG_NEARDEATH_EXECUTE_DAMAGE` | `40` | A single hit at or above this finishes a downed character. |
| `MARAUTH_CONFIG_NEARDEATH_BODY_GRACE` | `5` | Seconds after going down during which the body cannot be shot. |
| `MARAUTH_CONFIG_NEARDEATH_NEEDS_MULTIPLIER` | `0.5` | Multiplier on hunger and thirst damage to a downed character. `0` freezes it. |
| `MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY` | `0` | Bleedout rate once stabilised. `0` pauses it. |
| `MARAUTH_CONFIG_NEARDEATH_STABILISED_RECOVERY` | `300` | Seconds a stabilised character lies there before coming to on their own. `0` waits for someone to raise them. Only applies while the decay is `0`. |
| `MARAUTH_CONFIG_NEARDEATH_RECOVERY_PATIENCE` | `30` | Seconds a recovering character keeps trying to stand with no room around them, before they die there. |
| `MARAUTH_CONFIG_NEARDEATH_REVIVE_HEALTH` | `15` | Health a raised character returns with, unless their item overrides it. |
| `MARAUTH_CONFIG_NEARDEATH_STABILISE_TIME` | `10` | Seconds on the dial for a stabilising item that has no `nearDeathLength`. |
| `MARAUTH_CONFIG_NEARDEATH_RAISE_TIME` | `6` | Seconds on the dial for a raising item that has no `nearDeathLength`. |
| `MARAUTH_CONFIG_NEARDEATH_TREATMENT_TIME` | `30` | Suggested dial length for one long treatment. The addon does not read it. |
| `MARAUTH_CONFIG_NEARDEATH_REVIVE_DISTANCE` | `96` | Units a medic may be from the body before the dial cancels. |
| `MARAUTH_CONFIG_NEARDEATH_REVIVE_MOVE_DIST` | `24` | Units a medic may drift from where the dial started before it cancels. |
| `MARAUTH_CONFIG_NEARDEATH_CANCEL_ON_HURT` | `true` | Whether being hurt cancels a revive. Off resumes the dial with its remaining time. |
| `MARAUTH_CONFIG_NEARDEATH_DECEASED_WAIT` | `30` | Seconds a dead player spends on the DECEASED screen before respawn. |
| `MARAUTH_CONFIG_NEARDEATH_RAGDOLL_LIFETIME` | `0` | Lifetime for a downed body, through `marauth.ragdoll:SetLifetime`. `0` leaves removal to this addon. |
| `MARAUTH_CONFIG_NEARDEATH_ORPHAN_LIFETIME` | `30` | Seconds an abandoned body stays after its owner disconnects while downed. |
| `MARAUTH_CONFIG_NEARDEATH_BLOCK_BLAST` | `true` | Explosive killing blows skip near death and kill outright. |
| `MARAUTH_CONFIG_NEARDEATH_BLOCK_HEADSHOT` | `true` | Head shots skip near death and kill outright. |
| `MARAUTH_CONFIG_NEARDEATH_CHAT_CLASSES` | `me`, `it`, `looc`, `ooc`, each `true` | Chat classes a downed character may still use. |
| `MARAUTH_CONFIG_NEARDEATH_VOICE` | `false` | Whether bystanders can hear a downed character over voice. |
| `MARAUTH_CONFIG_NEARDEATH_DISCONNECT_WARNING` | "Disconnecting now will result in a temporary automatic ban." | Cosmetic warning under the overlay. The addon does not enforce it. |

#### Addon: tickets

| Name | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_TICKETS_WEBSITE` | `""` | Website link for tickets until the platform reports its own. Empty hides the website links. |

#### Not in the catalogue

`sh_config.lua` also declares `MARAUTH_EQUIPMENT_*`, `MARAUTH_APPAREL_*` and `MARAUTH_INVENTORY_DEFAULT_*`. They are slot names and sizes, not tunables, so they do not use the `MARAUTH_CONFIG_` prefix.

### Schema-supplied names

The framework reads these names but does not declare them. A schema must assign them, or the feature falls back to the reader's own default.

| Name | Read by | Shape |
| --- | --- | --- |
| `MARAUTH_CONFIG_FACE_SKINS` | `services/character/sh_character.lua` | Table keyed by model path. Each value is a list of face skin ids. Models without an entry use `MARAUTH_CHARACTER_DEFAULT_SKINS`. |
| `MARAUTH_CONFIG_HAIR_STYLES` | `services/appearance/sh_appearance.lua` | Table keyed by model path. Each value is an ordered list of hair submodel values. |
| `MARAUTH_CONFIG_BEARD_STYLES` | `services/appearance/sh_appearance.lua` | Table keyed by model path. Each value is an ordered list of beard submodel values. |
| `MARAUTH_CONFIG_HAIR_FLATTENED` | `services/appearance/sh_appearance.lua` | Table keyed by model path. Each value is `{ default = n, [style] = n }`, the submodel to show under headwear. |
| `MARAUTH_CONFIG_HAIR_COLORS` | `services/appearance/sh_appearance.lua` | Ordered list of `{ name, colors }` groups for the picker. |
| `MARAUTH_CONFIG_EYE_COLORS` | `services/appearance/sh_appearance.lua` | Ordered list of `{ id, name, band }`. `band` is the face skin band the color uses. |
| `MARAUTH_CONFIG_BUST_MODELS` | `services/appearance/sh_appearance.lua` | Set of model paths mapped to `true`. Only these models offer the bust size. |
| `MARAUTH_CONFIG_OUTFIT_PRESETS` | `services/character/sh_character.lua` | Ordered list of `{ id, name, description, outfit }`. `outfit` maps an apparel slot to an item id. |
| `MARAUTH_CONFIG_CRAFTING_RAW_MULTIPLIER` | `services/crafting/sh_recipes.lua`, `addons/crafting/server/queue.lua` | Number. The cost multiplier at the lowest crafting level, easing to `1` at the top level. Falls back to `2`. |
| `MARAUTH_CONFIG_LINK_DISCORD` | `addons/admin/shared/access.lua`, `services/inventory/cl_ui_tab.lua` | Discord invite URL. The access messages fall back to a built-in link. The inventory opens it without a fallback, so set it. |

The hl2rp schema declares every one of these except `MARAUTH_CONFIG_CRAFTING_RAW_MULTIPLIER`, in `src/config/sh_general.lua`. Use it as the working example.

## Full example

An options file, in `gamemode/addons/example/shared/options.lua`. `marauth.example:RebuildFonts()` stands in for whatever refresh your addon needs:

```lua
local function onScaleChanged(oldValue, newValue)
    marauth.example:RebuildFonts()
end

marauth.option:Add("example.showHints", "boolean", true, {
    category = "Interface",
    name = "Show Hints",
    description = "Shows a short tip the first time you open a menu.",
    networked = false,
})

marauth.option:Add("example.hudScale", "number", 1, {
    category = "Interface",
    name = "HUD Scale",
    description = "Size of the example HUD panel.",
    min = 0.5,
    max = 2,
    step = 0.05,
    decimals = 2,
    OnChanged = onScaleChanged,
})

marauth.option:Add("example.corner", "string", "top", {
    category = "Interface",
    name = "Panel Corner",
    description = "The corner the panel sits in.",
    choices = {
        { value = "top", label = "Top" },
        { value = "bottom", label = "Bottom" },
    },
})

marauth.option:Add("example.panelKey", "number", KEY_H, {
    category = "Keybinds",
    name = "Example Panel",
    description = "Opens the example panel.",
    bKeybind = true,
    networked = false,
})

marauth.option:Add("example.privateTool", "boolean", false, {
    category = "Admin",
    name = "Private Tool",
    privilege = MARAUTH_PRIV_ESP,
    networked = true,
})
```

Reading the values on the client:

```lua
local scale = marauth.option:Get("example.hudScale", 1)
local bShowHints = marauth.option:Get("example.showHints", true)
```

Reading a networked value on the server, inside a handler that has a `client`:

```lua
local bPrivateTool = marauth.option:Get(client, "example.privateTool", false)
```

A schema's config overrides, in `gamemode/src/config/sh_general.lua`:

```lua
MARAUTH_CONFIG_CHARACTER_LIMIT = 4
MARAUTH_CONFIG_SPEED_RUN = 210
MARAUTH_CONFIG_RAGDOLL_LIFETIME = 300
MARAUTH_CONFIG_CHAT_OOC_DELAY = 10
```

A server-only secret, in `gamemode/src/config/sv_general.lua`:

```lua
MARAUTH_CONFIG_ANTICHEAT_PROXYCHECK_KEY = "replace-with-your-key"
```

A map override, in `gamemode/src/config/maps/gm_construct.lua`:

```lua
MARAUTH_CONFIG_SPAWN_TIMEOUT = 30
```

## Related hooks

The option service fires no hook when a value changes. Use `OnChanged` for that, or read the option where you need it. The hooks below touch options or config.

| Hook | Realm | Fired by | Arguments | Purpose |
| --- | --- | --- | --- | --- |
| `InitPostEntity` | client | Registered by the option service under the id `marauth.option.replay` | none | Sends the client's non-default networked values to the server once it has joined. |
| `PlayerDisconnected` | server | `GM:PlayerDisconnected` | `client` | Calls `marauth.option:ClearPlayer` so the player's stored values are dropped. |
| `GetCharacterLimit` | server | `PLAYER:GetCharacterLimit` | `client`, `base` | Return a number to replace `MARAUTH_CONFIG_CHARACTER_LIMIT` for one player. Return nothing to keep the base. |
| `OnSchemaLoaded` | shared | `marauth.schema:Initialize` | none | Fires after `src/config/` has loaded, so schema overrides are in place. |

## Notes

- Register each option from a `shared/` file. An option registered only on the server never shows on the Settings tab. The server also drops any networked value for an id it has not registered.
- Pass `networked` on every option. The default comes from `MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED`, which is read when `Add` runs. Options that a framework service registers at boot read the value that existed then.
- `choices` is not checked on the server. The server accepts any string up to 256 bytes for a string option, so validate the value where you use it.
- The server never accepts a table-typed option, so its value stays on the client for the session.
- `privilege` only hides the row. Check the privilege on the server before you act on the value.
- Keep secrets in `sv_` files or in a server-only addon folder. Everything in a shared file is sent to every client.
- Do not copy a config value into a file-scope local. A schema override arrives after your file loads, so the local keeps the framework default. Read the global inside the function that needs it. The client inventory net code does this for `MARAUTH_CONFIG_INTEGRITY_REPORT_CAP`.
- The schema's `src/config/` folder is the last word, so a value there wins over every framework addon and schema addon config.
- Set the database prefix in `init.lua`, as [Creating a Schema](../02-creating-a-schema.md) shows.
- Reload passes re-include the whole `src/config/` tree, so a schema override survives a refresh.

For the full API, see [marauth.option](../../libraries/marauth/option.md), [marauth.schema](../../libraries/marauth/schema.md) and the [hooks index](../../hooks/index.md). For privileges that gate options, see [Privileges, Notifications, Logs and Credits](10-staff-and-feedback.md).
