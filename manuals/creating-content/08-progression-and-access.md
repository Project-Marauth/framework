# Progression, Needs, Whitelists and Quizzes

Progression, needs, whitelists, blacklists and quizzes decide how a character grows, what it needs to keep going, and which roles it may take. Most of them are registries you fill with a function call, not files that fill a global. Skills, faction levels and point pools are registered with `marauth.progression` from a shared config file. Needs are registered with `marauth.needs:Register` from a shared file. Blacklist features are registered with `marauth.blacklist:RegisterFeature`. Quizzes are registered with `marauth.quiz:Register` from a server file, and hl2rp keeps one quiz per file. Whitelists are different: a whitelist id is a plain field on the faction and class files that it gates.

Read [Framework Systems](../08-framework-systems.md) for how these systems relate to the rest of the framework, and [Factions and Classes](02-factions-and-classes.md) for the `FACTION` and `CLASS` files that declare whitelist and quiz ids.

## Minimal example

Register a skill from a shared config file, then award experience in it from server code:

```lua
-- gamemode/src/config/sh_progression.lua
marauth.progression.skill:Register("cooking", {
    name = "Culinary Arts",
    title = "Cook",
})
```

```lua
-- Server code, when a character finishes a meal
character:GiveSkillXP("cooking", 50)
```

## Skills

A skill is an experience bar with a level, a proficiency tier and a rank name. Its curve is exponential, so the first levels come quickly and the last ones take a long time. The framework registers no skills of its own. Every award into a skill that nobody registered is refused, so a typo in an item's `craftingSkill` shows up as a failure instead of quietly collecting experience.

### Registration

`marauth.progression.skill:Register(id, data)` returns `true`, or `false` when `id` is not a non-empty string. It is registered in `src/services/progression/sh_skill.lua`. Registering an existing id replaces its definition and keeps its milestone list.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` (argument) | string | Required | Lower_snake_case id. Items (`craftingSkill`), config and staff commands use this value. |
| `name` | string | The id | The name a player reads, such as "Culinary Arts". |
| `title` | string | `name` | The practitioner noun the rank is built from. With the tier "Journeyman" and the title "Cook", the rank reads "Journeyman Cook". |
| `description` | string | `""` | Paragraph shown on the skill card. |
| `order` | number | `50` | Display order, lowest first. Ties sort by id. |
| `icon` | Material | `nil` | Icon on the skill card. The hl2rp schema passes `MARAUTH_MATERIAL_ICON_*` values. |
| `color` | Color | `MARAUTH_COLOR_GRAY_LIGHT` | Accent for the card and its bar. A value that is not a `Color` is ignored. |
| `maxLevel` | number | Global ceiling | Caps this skill below `MARAUTH_CONFIG_SKILL_MAX_LEVEL`. The value is floored and clamped between 1 and the global ceiling. |
| `bConsolidate` | boolean | `true` | Set to `false` to pay awards at once instead of banking them as practice. |
| `sources` | string[] | `{}` | Short phrases listed under "How to practice" on the skill card. |

### Curve and tiers

The step into level `L` costs `floor(83 * 1.07 ^ (L - 2))` experience. The total to reach a level is the sum of every step up to it. Level 1 costs nothing, and zero experience reads as level 1, never 0.

| Level | Total experience |
| --- | --- |
| 2 | 83 |
| 10 | 990 |
| 20 | 3,094 |
| 50 | 31,435 |
| 90 | 487,577 |
| 99 | 897,417 |

These values are the defaults. The curve is built when the schema loads, and stored experience is the raw total, so retuning the constants re-derives every level without a migration.

| Constant | Default | Defined in | Meaning |
| --- | --- | --- | --- |
| `MARAUTH_CONFIG_SKILL_MAX_LEVEL` | `99` | `sh_config.lua` | Highest level any skill can reach. Override it in your schema config. |
| `MARAUTH_CONFIG_SKILL_TIER_STEP` | `10` | `sh_config.lua` | Levels per proficiency tier. |
| `MARAUTH_SKILL_BASE_COST` | `83` | `sh_enums.lua` | Cost of the step into level 2. |
| `MARAUTH_SKILL_GROWTH` | `1.07` | `sh_enums.lua` | Multiplier applied to each following step. |

The tier is `floor(level / MARAUTH_CONFIG_SKILL_TIER_STEP) + 1`, capped at the last named tier. The names are Novice, Amateur, Apprentice, Adept, Journeyman, Professional, Veteran, Expert, Master and Grandmaster. With the default step, levels 1 to 9 read as Novice, and Journeyman starts at level 40.

### Milestones

A milestone is a named point on a skill's ladder. The framework creates two kinds:

| Kind | Created by | Lands on | Name |
| --- | --- | --- | --- |
| `proficiency` | The rebuild on `OnSchemaLoaded`, one per tier | The first level of each tier after Novice: 10, 20 and so on | `<Tier> <title>`, such as "Apprentice Cook" at level 20 |
| `unlock` | The rebuild, from every item with `craftingSkill` and `craftingSkillLevel` | The item's `craftingSkillLevel` | The item's name |

Items with `hideMilestone = true` are skipped. To add an unlock, set `craftingSkill` and `craftingSkillLevel` on the item file. Nothing else is needed. Read [Items](03-items.md) for the item fields.

You can also call `marauth.progression.skill:AddMilestone(skillID, level, data)` yourself. The rebuild clears each skill's milestone list when the schema loads, so a milestone added while files load is lost. Call it after the schema is ready, and prefer item unlocks.

| `AddMilestone` field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | Required | Name shown when the milestone is reached. |
| `description` | string | `""` | Text shown on the ladder. |
| `icon` | Material | `nil` | Icon shown on the ladder. |
| `kind` | string | `"unlock"` | `"proficiency"` or `"unlock"`. |
| `bHidden` | boolean | `false` | Hidden milestones are listed nowhere and announce nothing. |

### Skill methods

| Method | Realm | Returns | Description |
| --- | --- | --- | --- |
| `GetSkillXP(skillID)` | Shared | number | Raw stored experience. |
| `GetSkillLevel(skillID)` | Shared | number | Current level. |
| `GetSkillTier(skillID)` | Shared | string | Proficiency tier name, such as "Journeyman". |
| `GetSkillProgress(skillID)` | Shared | level, into, needed, fraction | Everything a progress bar needs. |
| `GetSkillBooster(skillID)` | Shared | multiplier, endTime | Active booster. `1` and `0` when none. |
| `GiveSkillXP(skillID, amount, bIgnoreModifiers)` | Server | bSuccess, level or code | Awards experience through the modifiers described below. |
| `SetSkillXP(skillID, xp)` | Server | bSuccess, level or code | Sets raw experience. No modifiers apply. |
| `SetSkillLevel(skillID, level)` | Server | bSuccess, level or code | Sets the level. Levelling down discards progress in the level being left. |

Failures return a `MARAUTH_PROGRESSION_FAIL_*` code, such as `INVALID_SKILL` or `BAD_AMOUNT`.

### How an award is modified

`GiveSkillXP` applies these steps in order. Pass `bIgnoreModifiers = true` for a staff grant, where the number typed is the number awarded. That skips every step below.

1. **Rate.** The amount is multiplied by `MARAUTH_CONFIG_XP_MULTIPLIER` and the character's booster. The `GetSkillXPMultiplier` hook can return a number to replace the whole rate.
2. **Rounding.** A fractional result is rounded at random. The fraction is the chance of one more point, so a rate of 1.5 pays an award of 1 as either 1 or 2.
3. **Bonus.** Banked flat experience from `GiveBonus` is added, then cleared.
4. **Practice.** If the skill uses practice, the amount banks as practice. Otherwise it is added to experience.

Boosters are temporary multipliers. `marauth.progression:ApplyBooster(character, skillID, multiplier, duration)` takes a multiplier above 1 and a duration in seconds. Applying the same multiplier again extends the deadline. A lower multiplier is refused while a booster is live. `marauth.progression:ClearBooster(character, skillID)` is the only way to remove one early.

`marauth.progression:SetBonus` and `marauth.progression:GiveBonus` bank flat experience that the next award into the skill consumes whole.

### Practice and sleep

With `MARAUTH_CONFIG_PRACTICE_ENABLED` on, an award through `GiveSkillXP` banks as practice instead of experience, unless it is a staff grant. Practice becomes experience only when the character sleeps. A skill with `bConsolidate = false` always pays at once, and so does every award when the switch is off. Staged awards, which crafting and other transactions use, can set `bImmediate` to pay at once.

| Setting | Default | Meaning |
| --- | --- | --- |
| `MARAUTH_CONFIG_PRACTICE_ENABLED` | `true` | Master switch. |
| `MARAUTH_CONFIG_PRACTICE_CAP_LEVELS` | `1.5` | Cap is this many times the cost of the next level. |
| `MARAUTH_CONFIG_PRACTICE_CAP_MIN` | `1500` | The cap never falls below this. Practice past the cap is lost. |
| `MARAUTH_CONFIG_PRACTICE_BED_FRACTION` | `0.3` | Share of held practice slept on in a bed. |
| `MARAUTH_CONFIG_PRACTICE_BED_MINIMUM` | `25` | Least practice slept on per skill in a bed. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_BED` | `1` | Experience paid per point slept on in a bed. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_WELL_RESTED` | `1.15` | Quality in a bed when hunger and thirst are both at or above the well-fed level. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_PASSED_OUT` | `0.6` | Quality when the character passes out. |
| `MARAUTH_CONFIG_PRACTICE_QUALITY_OFFLINE` | `0.85` | Quality on the return after a long absence. |
| `MARAUTH_CONFIG_PRACTICE_WELL_FED_LEVEL` | `50` | Hunger and thirst level that earns the well-rested quality. |
| `MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS` | `1800` | Absence that triggers the offline sleep. |
| `MARAUTH_CONFIG_PRACTICE_DEATH_LOSS` | `0.5` | Share of unslept practice lost on death. |

| Trigger | Share slept | Quality | Source |
| --- | --- | --- | --- |
| Bed tick (`OnPlayerSleepTick`) | 30% of what is held, at least 25 per skill | 1, or 1.15 when well fed | `sv_practice.lua`, fired by the beds addon |
| Passed out (`OnPlayerPassedOut`) | All of it | 0.6 | `sv_practice.lua`, fired by the exhaustion addon |
| Returning after `MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS` | All of it | 0.85 | `marauth.progression:ConsolidateOffline` on character load |
| Death (`PlayerDeath`) | Loses half of the unslept practice | None | Practice lost is not experience |

Practice is capped per skill. The cap is the larger of `MARAUTH_CONFIG_PRACTICE_CAP_MIN` and `MARAUTH_CONFIG_PRACTICE_CAP_LEVELS` times the cost of the next level.

Repeat crafts pay less each time. That rule is covered on [Crafting](07-crafting.md).

## Faction experience

Faction experience is a separate, linear track with one level per faction. Standing is stored against the faction's string id, so adding or removing a faction file never re-points anyone's progress. Changing class inside a faction keeps the standing. Each faction keeps its own total, so leaving a faction keeps the standing earned in it.

### Faction fields

Set these on the `FACTION` table in a faction file.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `xpPerLevel` | number | `MARAUTH_CONFIG_FACTION_XP_PER_LEVEL` (200) | Cost step. A value of 0 turns progression off. |
| `maxLevel` | number | `MARAUTH_CONFIG_FACTION_MAX_LEVEL` (99) | Level ceiling. A value below 1, such as `-1`, means the faction has no progression and refuses every award. |

The step into level `L` costs `L * xpPerLevel`. The total to reach level `N` is `xpPerLevel * (2 + 3 + ... + N)`. With the defaults, level 2 starts at 400 experience and level 3 starts at 1000.

### Class fields read by the career ladder

`marauth.progression.faction:GetRankLadder` reads these fields from each `CLASS` in a faction. The framework does not gate on them. The schema's requirement rows do, such as the hl2rp rows that check `factionLevel`, `rankPoints` and `civicPoints`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `factionLevel` | number | `0` | Faction level the class asks for. |
| `rankPoints` | number | `0` | Rank points the class asks for. |
| `civicPoints` | number | `0` | Civic points the class asks for. |
| `whitelistId` | string | `nil` | Whitelist the class asks for. See [Whitelists](#whitelists). |

### Faction methods

| Method | Realm | Description |
| --- | --- | --- |
| `GetFactionXP(faction)` | Shared | Raw experience in a faction. Defaults to the character's current faction. |
| `GetFactionLevel(faction)` | Shared | Level in a faction. A faction without progression reads 1. |
| `GiveFactionXP(amount, faction, bIgnoreModifiers)` | Server | Awards experience. Only `MARAUTH_CONFIG_XP_MULTIPLIER` applies. Boosters, bonuses, the rate hook and practice do not. |
| `SetFactionXP(xp, faction)` | Server | Sets raw experience, clamped to the ceiling. |

```lua
-- gamemode/src/factions/sh_citizen.lua
FACTION.name = "Citizen"
FACTION.xpPerLevel = 150
FACTION.maxLevel = 20
```

## Point pools

A point pool is a clamped whole-number balance with optional named tiers. A loyalty rating, a rank currency and an augmentation budget are all pools. They differ only in their numbers. Register pools from a shared config file with `marauth.progression.points:Register(id, data)`, which is implemented in `src/services/progression/sh_points.lua`. Registering an existing id replaces it.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` (argument) | string | Required | Lower_snake_case id, such as `"loyalty"`. |
| `name` | string | The id | Name of the pool. |
| `label` | string | `"Points"` | Short label used for the balance. |
| `description` | string | `""` | Paragraph shown on the pool card. |
| `order` | number | `50` | Display order, lowest first. |
| `max` | integer | `0` | Upper clamp. `0` means uncapped. |
| `default` | integer | `0` | Balance used when the character has never set one. |
| `icon` | Material | `nil` | Icon on the pool card. |
| `color` | Color | `MARAUTH_COLOR_GRAY_LIGHT` | Accent for the card. |
| `tiers` | table[] | `{}` | Tier bands, described below. |

Each tier is a table. The framework sorts tiers by `threshold` and reads the highest one the balance has reached.

| Tier field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | `"tier" .. index` | Identifier for the tier. |
| `name` | string | The id | Name shown for the tier. |
| `threshold` | integer | `0` | Balance needed to reach the tier. |
| `color` | Color | `nil` | Read by the Standing page to tint the tier. |

Any other field on a tier comes back unchanged from `GetPointTier`. hl2rp puts `payBonus`, `rationItem` and `color` on its tiers, and whatever pays the wage reads them back.

```lua
marauth.progression.points:Register("loyalty", {
    name = "Civil Status",
    label = "Civic Points",
    description = "The Union's assessment of your usefulness as a citizen.",
    max = 1000,
    default = 25,
    tiers = {
        { id = "noncitizen", name = "Non-Citizen", threshold = 0, payBonus = 0 },
        { id = "standard", name = "Standard Citizen", threshold = 25, payBonus = 0 },
        { id = "priority3", name = "Priority 3 Citizen", threshold = 250, payBonus = 2 },
    },
})

marauth.character:RegisterPrivateData("points.loyalty")
```

`RegisterPrivateData("points.loyalty")` keeps the balance owner-only. hl2rp does this so other players never receive it.

### Point pool methods

| Method | Realm | Returns | Description |
| --- | --- | --- | --- |
| `GetPoints(poolID)` | Shared | number | Balance, clamped to the pool's range. |
| `GetPointTier(poolID)` | Shared | table or nil | Tier table as registered, with extra fields. |
| `GivePoints(poolID, amount)` | Server | bSuccess, value or code | Adds. Refuses amounts of 0 or less with `BAD_AMOUNT`. |
| `TakePoints(poolID, amount)` | Server | bSuccess, value or code | Subtracts. Refuses with `NOT_ENOUGH` instead of clamping to zero. |
| `SetPoints(poolID, value)` | Server | bSuccess, value or code | Sets the balance, clamped to `max`. |

## Needs

Needs are meters that drain in real time and are refilled by items. Hunger, thirst and rest ship with the framework. A schema adds more with `marauth.needs:Register(id, data)`, from a shared file, in `src/services/needs/sh_needs.lua`. Re-registering an id replaces it.

### Need fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `id` (argument) | string | Required | Lower_snake_case id. The constants `MARAUTH_NEED_*` cover the three shipped needs. |
| `name` | string | The id | Name of the meter. |
| `order` | number | `50` | Display order, lowest first. |
| `max` | number | `MARAUTH_NEED_DEFAULT_MAX` (100) | Full value. The minimum is 1. |
| `decay` | number | `0` | Points lost per real minute while the character is alive and loaded. `0` never drains. The server scales it to the tick interval. |
| `color` | Color | `MARAUTH_COLOR_GRAY_LIGHT` | Color of the meter. |
| `icon` | string | `nil` | Glyph shown on the dial. See `marauth.glyph`. |
| `labels` | table | `{}` | Display label for each tier, keyed by `MARAUTH_NEED_TIER_*`. A missing label shows the name. |
| `OnDepleted` | function | `nil` | Called on every tick while the level is 0. Receives `(client, character, need)`. |

A need's level is stored in `character.data` under `needs.<id>`. Its precise value is kept in memory and only the whole number is saved.

### Tiers

The tier comes from the fraction of `max` that is left.

| Tier constant | Value | Fraction | Meaning |
| --- | --- | --- | --- |
| `MARAUTH_NEED_TIER_EMPTY` | `"empty"` | Exactly 0 | Depletion effects apply. |
| `MARAUTH_NEED_TIER_CRITICAL` | `"critical"` | 0 to 0.15 | Severe. |
| `MARAUTH_NEED_TIER_LOW` | `"low"` | Above 0.15 to 0.35 | Low. |
| `MARAUTH_NEED_TIER_FINE` | `"fine"` | Above 0.35 | Fine. |

### Shipped needs

| Need | `order` | `decay` | Empty after | Depletion |
| --- | --- | --- | --- | --- |
| `hunger` | 10 | `100 / 360` | 6 hours | 1 damage per tick |
| `thirst` | 20 | `100 / 300` | 5 hours | 2 damage per tick |
| `energy` (named "Rest") | 30 | `100 / 360` | 6 hours | None. Rest never deals damage. |

The tick runs every `MARAUTH_NEED_TICK_INTERVAL` seconds (5). Depletion damage is built into the framework for hunger and thirst only. Any other need reaches its effects through `OnDepleted`.

Death sets every need to a random level between 25% and 50% of its `max`, so dying is never a cheap refill.

Factions with `FACTION.bIgnoreNeeds = true` never drain, never deplete and are not changed by food or drink.

### Example

hl2rp registers its warmth need in `addons/warmth/shared/warmth.lua`:

```lua
marauth.needs:Register(MARAUTH_NEED_WARMTH, {
    name = "Warmth",
    order = 40,
    max = MARAUTH_WARMTH_MAX,
    decay = 0,
    color = Color(232, 140, 70),
    icon = "flame",
    labels = {
        [MARAUTH_NEED_TIER_FINE] = "Warm",
        [MARAUTH_NEED_TIER_LOW] = "Chilled",
        [MARAUTH_NEED_TIER_CRITICAL] = "Freezing",
        [MARAUTH_NEED_TIER_EMPTY] = "Hypothermic",
    },
    OnDepleted = function(client, character, need)
        marauth.warmth:OnDepleted(client, character)
    end,
})
```

Warmth has no passive drain (`decay = 0`), so the addon adjusts it directly and the `OnDepleted` callback handles the cold.

### Need methods

| Method | Realm | Description |
| --- | --- | --- |
| `GetNeed(needID)` | Shared | Level, clamped into range. An unset need reads as full. |
| `GetNeedFraction(needID)` | Shared | Level as a 0 to 1 fraction. |
| `GetNeedTier(needID)` | Shared | One of the `MARAUTH_NEED_TIER_*` values. |
| `SetNeed(needID, value)` | Server | Sets the level outright. |
| `ModifyNeed(needID, delta)` | Server | Adds `delta`. Food and drink call this. Negative values drain. |

## Whitelists

A whitelist is a string id that a role declares and that a character must hold to take the role. Unlike progression, a whitelist cannot be earned by playing. It is granted to one character by an exam or by staff, or it comes from a usergroup privilege.

### Declaring a gate

Set `whitelistId` on a faction or class file.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `FACTION.whitelistId` | string | `nil` | Whitelist the faction requires. An empty string is treated as no gate. |
| `CLASS.whitelistId` | string | `nil` | Whitelist the class requires. Several classes can share one id. |

A role with no `whitelistId` is open to everyone. Once any role declares an id, the framework knows that id and can grant it. Declared ids are collected when the schema loads, so a new id only becomes grantable after a schema load.

```lua
-- gamemode/src/classes/sh_guard_officer.lua
CLASS.name = "Guard Officer"
CLASS.faction = FACTION_CITIZEN
CLASS.whitelistId = "guard_officer"
```

hl2rp declares `cp_entry` on several Civil Protection ranks, and `transhuman` on its faction.

### Settings

| Setting | Type | Default | Description |
| --- | --- | --- | --- |
| `MARAUTH_CONFIG_WHITELIST_ENABLED` | boolean | `false` | Turns the gate on. It is read at call time, so a change applies without a restart. While it is off, every role reads as open and the requirement row disappears. |

The default is off. A schema that declares whitelists but leaves this switch off has every gated role open. If gated classes are open to everyone, check this switch first. hl2rp turns it on.

### Functions

| Function | Realm | Returns | Description |
| --- | --- | --- | --- |
| `marauth.whitelist:IsEnabled()` | Shared | boolean | Reads `MARAUTH_CONFIG_WHITELIST_ENABLED`. |
| `marauth.whitelist:GetRequired(definition)` | Shared | string or nil | The id a faction or class demands. |
| `marauth.whitelist:Has(character, id, kind)` | Shared | boolean | `true` when the character holds a grant for the id, or when the account has the `role.<kind>.<id>` privilege. `kind` is `"class"` (default) or `"faction"`. |
| `marauth.whitelist:CanUseRole(character, kind, definition)` | Shared | boolean, missing id | Open roles and a disabled gate always pass. |
| `marauth.whitelist:GetAll(character)` | Shared | string[] | Ids granted to the character. Privileges are not listed. |
| `marauth.whitelist:IsValidID(id)` | Shared | boolean | Whether some role declares the id. |
| `marauth.whitelist:Grant(character, id, granter)` | Server | bSuccess, reason | Grants the id and saves the character. |
| `marauth.whitelist:Revoke(character, id, granter)` | Server | bSuccess, reason | Removes a grant. It does not touch privileges. |
| `marauth.whitelist:GrantOffline(steamID64, characterID, id, granter, callback)` | Server | Callback `(bSuccess, reason)` | Grants to a character whose player is not connected. |

`Grant` and `Revoke` return one of these reason codes when they refuse.

| Code | Meaning |
| --- | --- |
| `MARAUTH_WHITELIST_FAIL_NO_CHARACTER` | No character was given. |
| `MARAUTH_WHITELIST_FAIL_UNKNOWN_ID` | No registered role declares the id. A typo is refused rather than stored. |
| `MARAUTH_WHITELIST_FAIL_ALREADY` | The character already holds the grant. |
| `MARAUTH_WHITELIST_FAIL_NOT_HELD` | `Revoke` found no grant to remove. |

Grants are stored as `whitelist.<id>` in `character.data`, so the same account can hold a whitelist on one character and not on another. Granting writes through `SetStoredSyncVar`, which is the right cost for a rare, deliberate action.

```lua
marauth.whitelist:Grant(character, "guard_officer", caller)
marauth.whitelist:Revoke(character, "guard_officer", caller)
```

Staff can run `/grantwhitelist` and `/revokewhitelist`, and list grants with `/whitelists`.

### Enforcement

The framework does not check a whitelist when you call `character:JoinClass` or `character:JoinFaction`. Those are commit primitives and gate nothing. The gate is the `CanPlayerBecomeClass` hook, which the class picker NPC runs before it changes a role. The whitelist listener in `src/services/whitelist/sv_hooks.lua` answers it, after the blacklist check. Denials show the player a sentence such as "You are not whitelisted for that class."

When a whitelist is revoked from a character who holds the role it guards, that character is moved to `MARAUTH_CONFIG_DEFAULT_FACTION` and `MARAUTH_CONFIG_DEFAULT_CLASS`. A living character is respawned.

Character creation has its own rule. A faction other than the default one can only be created when the `CanCreateCharacterInFaction` hook returns `true` for it. The framework does not check whitelists at creation.

## Blacklists

A blacklist bars a SteamID64 from one faction, one class or one registered feature. It is held against the account, not the character, so rerolling a character does not clear it.

### Features

`marauth.blacklist:RegisterFeature(id, name)` registers a feature that can be barred. It returns `true`.

| Argument | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | Required | Lower_snake_case id, such as `"voice"`. |
| `name` | string | The id | Label staff see. |

Registering a feature only makes it available. The system that owns the feature has to call `marauth.blacklist:IsFeatureBlocked`. hl2rp registers `voice`, `ooc`, `looc`, `advert`, `physgun` and `toolgun` in `src/config/sh_progression.lua`. No system in the framework or hl2rp calls `IsFeatureBlocked` yet, so those features are not enforced.

### Adding and removing

`marauth.blacklist:Add(steamID64, scope, target, seconds, reason, issuer)` is server only. It returns `true` and the entry, or `false` and an error string.

| Argument | Type | Default | Description |
| --- | --- | --- | --- |
| `steamID64` | string | Required | SteamID64 of the account. |
| `scope` | string | Required | `MARAUTH_BLACKLIST_SCOPE_FACTION` (`"faction"`), `MARAUTH_BLACKLIST_SCOPE_CLASS` (`"class"`) or `MARAUTH_BLACKLIST_SCOPE_FEATURE` (`"feature"`). |
| `target` | string | Required | Faction id, class id or feature id. |
| `seconds` | number | `0` | How long the entry lasts. `0` is permanent. |
| `reason` | string | `""` | Shown to the player. Trimmed and limited to 255 characters. |
| `issuer` | Player | `nil` | Staff member. Recorded as `"CONSOLE"` when absent. |

An entry for the same scope and target replaces the old one. `marauth.blacklist:Remove(steamID64, scope, target, issuer)` removes one.

| Entry field | Type | Description |
| --- | --- | --- |
| `id` | number | Database id. |
| `steamID64` | string | Account the entry bars. |
| `scope` | string | `"faction"`, `"class"` or `"feature"`. |
| `target` | string | The id the entry applies to. |
| `reason` | string | Reason text. |
| `issuedBy` | string | Issuer's SteamID64, or `"CONSOLE"`. |
| `issuedAt` | number | Unix time of issue. |
| `expires` | number | Unix time of expiry, or `0` when permanent. |

```lua
marauth.blacklist:RegisterFeature("voice", "Voice Chat")

local bOk, entry = marauth.blacklist:Add(target:SteamID64(), MARAUTH_BLACKLIST_SCOPE_CLASS, "guard_officer", 86400, "Misuse of authority", caller)
if ( !bOk ) then
    caller:ChatPrint(entry)
end
```

Every add also records a note on the player's sanction history through `marauth.player:ReportSanction`. Staff can use `/blacklist`, `/unblacklist` and `/blacklists`.

### Checks

| Function | Realm | Returns | Description |
| --- | --- | --- | --- |
| `marauth.blacklist:Is(client, scope, target)` | Shared | boolean, entry | Whether the player is barred from the target. |
| `marauth.blacklist:IsFeatureBlocked(client, featureID)` | Shared | boolean, entry | Sugar over `Is` for the feature scope. |
| `marauth.blacklist:GetFor(client)` | Shared | table | Active entries. On a client this only answers for the local player. |
| `marauth.blacklist:GetFeatures()` | Shared | table | Registered features, sorted by id. |

The class picker checks the class scope, then the faction scope, before any whitelist. A denial reads "You are blacklisted from that class:" followed by the entry's reason. The hl2rp vortigaunt addon checks the class scope too: a blacklist on the freed vortigaunt class stops an enslaved vortigaunt from being released.

## Quizzes

A quiz is a timed, sectioned exam with a pass mark. Quiz definitions exist only on the server, so they belong in a `sv_` file. hl2rp keeps one quiz per file in `src/core/`. The client receives a brief, the drawn questions with their choices in a per-attempt order, and a result. It never receives which choice is correct.

Call `marauth.quiz:Register(quizID, definition)`. If the definition has no questions, or any question is malformed, the registration is refused and an error names the problem. The quiz is then not registered at all.

### Quiz fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | The id | Title on the brief and the result. |
| `description` | string | `nil` | Paragraph shown on the brief. |
| `guide` | table | `nil` | `{ name, url }` the quiz is based on. Linked from the brief and the result. The `url` must start with `https://`, or the guide is dropped with a warning. `name` defaults to "Guide". |
| `questionCount` | number | Whole pool | Questions drawn per attempt. `nil`, `0` or more than the pool means the whole pool. |
| `passScore` | number | `nil` | Pass mark. A value above 0 and up to 1 is a fraction of the questions drawn. A value above 1 is a count of correct answers. `nil` means every drawn question. |
| `timeLimit` | number | `300` | Seconds per attempt. Never below 30. `sessionTimeout` is read when `timeLimit` is missing. |
| `cooldown` | number | `0` | Seconds the player is locked out after a fail or a forfeit. A pass never arms it. |
| `bForfeitOnLeave` | boolean | `true` | Leaving, disconnecting or switching character after the attempt begins counts as a fail. |
| `passMessage` | string | `nil` | Line on the result screen after a pass. |
| `failMessage` | string | `nil` | Line on the result screen after a fail. |
| `grantsWhitelist` | string | `nil` | Whitelist id granted on a pass. See [Whitelists](#whitelists). |
| `requiredFactions` | table or string or number | `nil` | Factions allowed to take the quiz, by id or index. `nil` allows any. |
| `requiredClasses` | table or string or number | `nil` | Classes allowed to take the quiz, by id or index. `nil` allows any. |
| `questions` | table[] | Required | The question pool. |

The registration fills in more fields on the same table, such as `drawCount`, `passMark` and `sectionSizes`. Read them through the quiz service, not from the definition.

### Question fields

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `question` | string | Required | The question text. |
| `section` | string | `"General"` | Heading in the guide the question comes from. Draws are spread across sections, and the result lists sections with misses. |
| `choices` | table[] | Required | At least two entries. Each is `{ text = string, bCorrect = boolean }`, where `text` is required. At least one choice must be correct. |
| `bMultiple` | boolean | `false` | Select-all-that-apply. The player may pick any number of choices. |
| `maxSelections` | number | `1` | Cap on picks for a question that is not `bMultiple`. Several correct choices need a `maxSelections` at least as large as their count. |

A question scores only when the picks are exactly the correct set. Unanswered and malformed answers count as wrong. Choices are shuffled for every attempt.

### Draws and scoring

The draw is proportional. Each section gets a share of the questions drawn in proportion to its size in the pool, with the largest remainders taking the leftover places. Questions within a section are picked at random, then the whole set is shuffled. A pool with no sections is one section.

If `questionCount` is at least the pool size, every question is drawn and only the order changes.

The pass mark is worked out from the number drawn, not from the pool. For example, `questionCount = 30` with `passScore = 0.8` needs 24 correct answers.

| `passScore` | Pass mark for 30 questions drawn |
| --- | --- |
| `nil` | 30 |
| `0.8` | 24 |
| `24` | 24 |

After a submit, the result carries up to five sections with misses, most missed first. Keep section names identical to the headings in the guide, because the result is the player's list of what to revise.

### Timing, forfeits and cooldowns

| Rule | Value | Notes |
| --- | --- | --- |
| Brief timeout | 300 seconds | A brief that is opened but never begun is dropped after this. Fixed in the code. |
| Submit grace | 10 seconds | A submit within this grace after the time limit still scores. Fixed in the code. |
| Sweep | Every 5 seconds | Forfeits begun attempts that have run past their limit and grace. |
| Minimum `timeLimit` | 30 seconds | Smaller values are raised to 30. |

A pass is permanent. It stores `quiz.passed.<id>` on the character, and the quiz refuses a second attempt with `ALREADY_PASSED`. A fail or a forfeit stores a cooldown instead. Only quizzes with a `cooldown` above zero consult the `GetQuizCooldown` hook.

With `bForfeitOnLeave` left on, leaving after the attempt begins counts as a fail and arms the cooldown. If you set it to `false`, leaving drops the attempt with no result and no cooldown, so the player can start again at once. Only set it to `false` on purpose.

The account-link addon lengthens the cooldown for unlinked accounts through `GetQuizCooldown`, multiplying it by `MARAUTH_CONFIG_UNLINKED_QUIZ_COOLDOWN_SCALE` (4 by default).

### Refusal codes

`marauth.quiz:Start` and `marauth.quiz:Begin` return a `MARAUTH_QUIZ_REASON_*` code when they refuse, and a `CanQuizStart` hook can return one from `Begin`. `marauth.quiz:GetReasonMessage(reason, client, quizID)` turns it into text.

| Code | Value | Meaning |
| --- | --- | --- |
| `MARAUTH_QUIZ_REASON_INELIGIBLE` | `"ineligible"` | Faction or class filter, or no character. |
| `MARAUTH_QUIZ_REASON_ON_COOLDOWN` | `"on_cooldown"` | The cooldown is still running. |
| `MARAUTH_QUIZ_REASON_ALREADY_PASSED` | `"already_passed"` | The quiz was passed already. |
| `MARAUTH_QUIZ_REASON_IN_PROGRESS` | `"in_progress"` | An attempt has begun and not finished. |
| `MARAUTH_QUIZ_REASON_SESSION_EXPIRED` | `"session_expired"` | The brief timed out, or the token does not match. |
| `MARAUTH_QUIZ_REASON_UNKNOWN_QUIZ` | `"unknown_quiz"` | No quiz with that id is registered. |
| `MARAUTH_QUIZ_REASON_NO_SESSION` | `"no_session"` | No examination is open. |
| `MARAUTH_QUIZ_REASON_MALFORMED` | `"malformed"` | The request could not be read. |

### Linking a quiz to a class

A class opts in by setting `CLASS.quizID` to a registered quiz id. Faction files have no quiz field, and the framework never reads `FACTION.quizID`.

```lua
-- gamemode/src/classes/sh_guard_recruit.lua
CLASS.name = "Guard Recruit"
CLASS.faction = FACTION_CITIZEN
CLASS.quizID = "guard_entry"
```

Once a class has a `quizID`, the following happens in the class picker NPC:

1. The picker shows a "Quiz" requirement row that reads Passed or Required, and a "Take Quiz" action until the player has passed.
2. "Take Quiz" checks the other requirements, then calls `marauth.quiz:Start`.
3. The `CanPlayerBecomeClass` listener refuses the join until `HasPassedQuiz` is true, so the requirement cannot be skipped by a client that ignores the button.

Staff can grant the pass with `/passclassrequirements`, which runs the `grant` function of each unmet requirement row. The quiz admin commands `marauth_quiz_start <quiz_id> [steamid]` and `marauth_quiz_reset <quiz_id> [steamid]` need the `MARAUTH_PRIV_EDIT_QUIZ` privilege. The reset clears the pass and the cooldown.

## Full example

A quiz with most of its fields set, followed by an officer class that the quiz unlocks. The quiz lives in a server file:

```lua
-- gamemode/src/core/sv_quiz_guard.lua
marauth.quiz:Register("guard_entry", {
    name = "Guard Entry Examination",
    description = "Four questions from the guard handbook. Read the whole handbook before you begin.",
    guide = {
        name = "Guard Handbook",
        url = "https://example.com/guard-handbook",
    },
    questionCount = 3,
    passScore = 2,
    timeLimit = 900,
    cooldown = 3600,
    bForfeitOnLeave = true,
    requiredFactions = { "citizen" },
    grantsWhitelist = "guard_officer",
    passMessage = "You are cleared to serve as a guard officer.",
    failMessage = "You did not reach the pass mark. Revise the sections listed below.",
    questions = {
        {
            section = "Conduct",
            question = "A citizen keeps stepping into your path while you patrol. What does the handbook say to do?",
            choices = {
                { text = "Tell them clearly to step back, and keep the conversation short", bCorrect = true },
                { text = "Let them talk, since rapport keeps the block calm" },
                { text = "Detain them for approaching a guard" },
            },
        },
        {
            section = "Conduct",
            question = "Which of these should you report to a supervisor?",
            bMultiple = true,
            choices = {
                { text = "A guard who ignores a curfew order", bCorrect = true },
                { text = "A citizen asking the time" },
                { text = "A door left open on a supply run", bCorrect = true },
            },
        },
        {
            section = "Access",
            question = "Who may open a sealed supply crate?",
            choices = {
                { text = "A guard with a signed work order", bCorrect = true },
                { text = "Any citizen with a spare key" },
            },
        },
        {
            section = "Access",
            question = "What is the first step before entering a restricted sector?",
            choices = {
                { text = "Check in with the duty officer", bCorrect = true },
                { text = "Enter, then check in later" },
                { text = "Radio the sector, then enter without waiting" },
            },
        },
    },
})
```

```lua
-- gamemode/src/classes/sh_guard_officer.lua
CLASS.name = "Guard Officer"
CLASS.faction = FACTION_CITIZEN
CLASS.whitelistId = "guard_officer"
CLASS.sortOrder = 2
```

With `passScore = 2`, the player needs two correct answers out of the three drawn. The officer class is open only to characters that hold the `guard_officer` grant, which the quiz gives on a pass.

## Related hooks

| Hook | Fires for | Arguments | Return value | Realm |
| --- | --- | --- | --- | --- |
| `GetSkillXPMultiplier` | Skill awards | `(player, skillID, amount, multiplier)` | A number replaces the whole rate, never below 0. Anything else keeps it. | Server |
| `OnSkillXPChanged` | Skill experience | `(character, skillID, xp, previousXP)` | None | Both |
| `OnSkillLevelUp` | Skill level | `(character, skillID, level, previousLevel)` | None | Both |
| `OnSkillMilestoneReached` | Each milestone passed | `(character, skillID, milestone)` | None | Both |
| `OnSkillBoosterChanged` | Booster applied or cleared | `(character, skillID, multiplier, endTime)` | None | Server |
| `OnSkillBonusChanged` | Bonus banked or consumed | `(character, skillID, amount)` | None | Server |
| `OnSkillPracticeChanged` | Practice banked or slept | `(character, skillID, value, previous)` | None | Both |
| `OnSkillsConsolidated` | Practice converted | `(character, gains, reason)`, reason `"bed"`, `"passedOut"` or `"offline"` | None | Server |
| `OnFactionXPChanged` | Faction experience | `(character, faction, xp, previousXP)` | None | Both |
| `OnFactionLevelUp` | Faction level | `(character, faction, level, previousLevel)` | None | Both |
| `OnPointsChanged` | Point pool balance | `(character, poolID, value, previous)` | None | Both |
| `OnPointTierChanged` | Point pool tier | `(character, poolID, tier, previousTier)` | None | Both |
| `ModifyCharacterNeedDelta` | Any need change | `(character, needID, delta)` | A number replaces `delta`. `0` cancels the change. | Server |
| `CanChangeCharacterNeed` | Any need change | `(character, needID, delta)` | `false` refuses the change. | Server |
| `OnNeedChanged` | Whole-number need change | Server: `(character, needID, value, previous)`. Client: `(character, needID, value)` only. | None | Both |
| `OnNeedTierChanged` | Need tier change | `(character, needID, tier, previousTier)` | None. The character is saved. | Server |
| `CanPlayerBecomeClass` | Class picker join | `(client, character, faction, class, npc, record)` | `false` plus a reason refuses the join. | Server listeners |
| `OnCharacterWhitelistGranted` | A grant | `(character, whitelistID, granter)` | None | Server |
| `OnCharacterWhitelistRevoked` | A revoke | `(character, whitelistID, granter)` | None | Server |
| `OnBlacklistAdded` | A blacklist entry | `(entry, issuer)` | None | Server |
| `OnBlacklistRemoved` | A blacklist entry removed | `(steamID64, scope, target, issuer)` | None | Server |
| `CanQuizStart` | Quiz begin | `(client, quizID)` | `false` plus a `MARAUTH_QUIZ_REASON_*` code refuses. | Server |
| `OnQuizOpened` | Brief sent | `(client, quizID)` | None | Server |
| `OnQuizStarted` | Questions drawn, clock started | `(client, quizID)` | None | Server |
| `OnQuizCompleted` | Result finalized | `(client, quizID, bPass, report)` | None | Server |
| `GetQuizCooldown` | Cooldown armed | `(client, quizID, base)` | A number replaces `base`. | Server |

The `report` table for `OnQuizCompleted` has `score`, `total`, `passMark` and `review` (an array of `{ section, missed }`, at most five). A submitted attempt also has `duration`. A forfeited attempt has `bForfeit = true`, a score of 0 and an empty review.

Progression hooks fire on both realms with the same names, so one listener can watch both. Clients receive the previous value as the last argument, as the server does. A full state load sets `bFull` and fires none of them, so a character who spawns with five skills already levelled is not told so one by one.

## Notes

- **Register from the right realm.** Skills, pools, needs and blacklist features are call-based, so register them from a shared file, such as `src/config/sh_progression.lua`. Quizzes must be registered from a server file, since their definitions never reach clients.
- **Awards to an unknown skill fail.** `GiveSkillXP` returns `INVALID_SKILL` for an id that nobody registered. Check the `craftingSkill` on items against the skill ids.
- **`name` and `id` are different on purpose.** A skill's id is what config and commands use, and its name is what players read. Renaming the id orphans every item that names it.
- **Faction experience takes the global rate only.** `GiveFactionXP` ignores boosters, bonuses, practice and the `GetSkillXPMultiplier` hook.
- **Practice lapses.** Practice past the cap is lost, and death removes half of what is unslept. Passing out pays only 0.6 per point, so a character who sleeps in a bed keeps more of the award. Staff grants never bank.
- **Re-registering replaces the definition.** A skill keeps its milestones across a re-registration. A pool, need, quiz or blacklist feature is replaced wholesale.
- **Do not write progression state directly.** Use the `Give`, `Set` and `Modify` methods. They save on the right boundaries and replicate to the owner. Writing `character.data` skips both.
- **Whitelist ids are known only after a schema load.** A new id is grantable after the schema loads, not after a file edit alone.
- **A typo in `grantsWhitelist` grants nothing and says nothing.** The quiz still records the pass, and the whitelist listener returns quietly when `Grant` refuses the id. Declare the id on a role, and check it with `marauth.whitelist:IsValidID`.
- **`JoinClass` skips the gate.** Only the class picker runs `CanPlayerBecomeClass`. Code that changes a role directly has to check `marauth.whitelist:CanUseRole` itself.
- **`maxSelections` above 1 also turns a question into multi-select on the client.** Scoring still requires the exact correct set.
- **Quiz sections are revision lists.** Use the same wording as the guide headings. The result names a section only when a question in it was missed, so a vague section name sends the player nowhere.
- **Faction quiz ids do nothing.** Put `quizID` on classes only.
- **Blacklisted features need an owner.** Registering `voice` does not stop voice chat until the voice system calls `IsFeatureBlocked`.
- **Need decay is per real minute.** Use `decay = 100 / 360` for a meter that empties in six hours. The tick interval is not your concern.
- **Client need hooks get three arguments.** The previous value is only sent to the server listener.
- **Staff commands.** Progression commands live in `addons/admin/shared/commands/progression*.lua`, for example `/giveskillxp`, `/givepoints` and `/resetprogression`. Whitelist and blacklist commands live in `whitelist.lua`, for example `/grantwhitelist` and `/blacklist`.

For the exact signatures of each function, see [Progression](../../libraries/marauth/progression.md), [Needs](../../libraries/marauth/needs.md), [Whitelist](../../libraries/marauth/whitelist.md), [Blacklist](../../libraries/marauth/blacklist.md) and [Quiz](../../libraries/marauth/quiz.md). For the character accessors, see [Character](../../meta/character.md). For every hook, see the [Hooks](../../hooks/index.md) reference.
