# Balance Funnels

Funnels measure how long players take to reach the milestones that matter for your balance, counted in hours actually played. A milestone is a moment in a character's or an account's life, such as getting an item, reaching a skill level or joining a faction. Each one is recorded once, the first time it happens, with the play time it took. A funnel is an ordered list of milestones. The F1 Admin tab reports how many players reached each step, how long they took and how many are still on the way.

Funnels only report. They never change rates, prices or rewards. You read the numbers and change your own configuration.

The addon lives in `gamemode/addons/funnels`. The API reference is [funnels](../../libraries/marauth/funnels.md).

## Turning funnels on

Funnels are off by default. While they are off, the addon creates no tables, records nothing and adds no admin section. Turn them on in your schema's configuration:

```lua
-- gamemode/schema/config/sh_config.lua, or wherever your schema sets MARAUTH_CONFIG_* values
MARAUTH_CONFIG_FUNNELS_ENABLED = true
MARAUTH_CONFIG_FUNNELS_VERSION = "1"
```

Change `MARAUTH_CONFIG_FUNNELS_VERSION` whenever you change rates, prices or drop chances. Every character and account is stamped with the version it was first tracked under, and every milestone with the version it was reached under. The report can then show one balance on its own and compare versions side by side.

## What is recorded on its own

| Milestone id | When |
| --- | --- |
| `item:<class>` | The first time a character holds an item of that class, however it arrived. Issued gear is ignored. Items staff give are recorded but never counted. |
| `skill:<id>:<level>` | Each skill level passed. A jump of several levels records each one. |
| `standing:<faction>:<level>` | Each faction standing level passed. |
| `points:<pool>:<tier>` | Each point pool tier reached. |
| `faction:<id>`, `class:<id>` | Joining a faction or taking a class. |
| `whitelist:<id>`, `quiz:<id>`, `blueprint:<id>` | Being whitelisted, passing a quiz, learning a blueprint. |
| `group:joined`, `group:founded`, `group:rank:<rank>` | Joining or founding a group, and each group rank held. |
| `currency:<type>:<amount>` | A balance reaching each step of `MARAUTH_CONFIG_FUNNELS_CURRENCY_STEPS`. |
| `character:played:<hours>` | Each mark of `MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS`. |
| `character:death`, `character:crafted` | First death and first claimed craft. Their counts keep going up. |
| `account:joined`, `account:character`, `account:played:<hours>` | An account's first join, each character it makes and its time on the server. |
| `tutorial:<id>` | An account finishing a tutorial. |

A character's milestones are timed on its own play time. The framework keeps no running total for accounts, so account milestones are timed from when funnels first saw the account.

## Tracking from now

Funnels start counting when they are turned on. A character made in the last hour counts as seen from the start. An older character is tracked from partway through. The items it already holds and the play time marks it already passed are recorded as a baseline that never counts, and anything it reaches afterwards counts normally. An account that existed before tracking began never counts, because its earlier time on the server is unknown. The report leaves both out unless **Earlier** is switched on.

## Your own milestones

Call `marauth.funnels:Reach` from server code when something your schema cares about happens. Give your milestone ids a first part of your own, such as `shop:`, so they never clash with the framework's.

```lua
-- Server code, when a player opens their own shop
marauth.funnels:Reach(client:GetCharacter(), "shop:opened")
```

| Argument | Type | Description |
| --- | --- | --- |
| `character` | table | The character that reached it. |
| `id` | string | Milestone id. Letters, digits and `_ - . : /`, up to 128 characters. |
| `opts` | table, optional | `bOnce`: repeats are ignored instead of counted. `bExcluded`: recorded but never counted, for something staff handed out. |

`marauth.funnels:ReachAccount(client, id, opts)` does the same for the account, timed on the account's clock. Both return false while funnels are off, so you can call them unconditionally.

To give a milestone a readable name and a chip in the report, register it from a `shared/` file:

```lua
marauth.funnels:RegisterMilestone("shop:opened", {
    name = "Opened a shop",
    category = "economy",
})
```

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | the id | Line shown in the report. May be a phrase reference. |
| `description` | string | `""` | Longer text. |
| `category` | string | `"custom"` | Report chip: `items`, `skills`, `roles`, `economy`, `playtime`, `account` or `custom` (shown as Other). |
| `subject` | string | `"character"` | `"character"` or `"account"`. |

Unregistered milestones are still recorded and listed under their id.

## Funnels: `marauth.funnels:RegisterFunnel`

Register funnels from a `shared/` file so the report can name them on the client.

```lua
marauth.funnels:RegisterFunnel("shopkeeper", {
    name = "Becoming a shopkeeper",
    description = "From a first wage to running a shop.",
    steps = {
        { milestone = "currency:default:1000", name = "Had 1,000", target = 3 },
        { milestone = "skill:crafting:20", target = 10 },
        { milestone = "item:cash_register", name = "Got a cash register" },
        { milestone = "shop:opened", target = 25 },
    },
})
```

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | the id | Funnel name. May be a phrase reference. |
| `description` | string | `""` | Shown under the name. |
| `subject` | string | `"character"` | `"account"` follows accounts instead. |
| `steps` | table | required | Milestone ids, or `{ milestone, name?, target? }` tables. `target` is the play time, in hours, you mean the step to take. The report marks the median as on target, slower or faster. |
| `order` | number | `100` | Sort weight in the list. |

A step counts those who reached it and every step before it, in any order. The rest of the previous step's group is split into still playing, stalled (not seen for `MARAUTH_CONFIG_FUNNELS_STALLED_DAYS`) and gone (character deleted).

Steps can be added to a funnel later, and the report shows them over all the data recorded so far. Nothing has to be registered before the milestones are reached.

The framework registers **Onboarding** for accounts and **Play Time** for characters. Set `MARAUTH_CONFIG_FUNNELS_DEFAULTS = false` to drop them, or call `marauth.funnels:RemoveFunnel(id)`.

## Config

| Value | Default | Description |
| --- | --- | --- |
| `MARAUTH_CONFIG_FUNNELS_ENABLED` | `false` | Whether funnels record anything. |
| `MARAUTH_CONFIG_FUNNELS_VERSION` | `"1"` | Balance version stamped on new records. Up to 32 characters. |
| `MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS` | `{ 1, 2, 5, 10, 25, 50, 100, 250 }` | Play time marks recorded for characters and accounts. |
| `MARAUTH_CONFIG_FUNNELS_CURRENCY_STEPS` | `{ 100, 1000, 10000, 100000, 1000000 }` | Balances recorded per currency. |
| `MARAUTH_CONFIG_FUNNELS_ITEMS` | `true` | Whether `item:<class>` milestones are recorded. |
| `MARAUTH_CONFIG_FUNNELS_DEFAULTS` | `true` | Whether the framework's own funnels are registered. |
| `MARAUTH_CONFIG_FUNNELS_STALLED_DAYS` | `14` | Days unplayed before someone counts as stalled. |
| `MARAUTH_CONFIG_FUNNELS_SMALL_SAMPLE` | `5` | Below this many, the report warns that a figure is too thin to balance on. |
| `MARAUTH_CONFIG_FUNNELS_CHART_COLOR` | `Color(51, 140, 237)` | The one data colour the charts draw in. Everything else is grey. Pick a mid-light, saturated colour that stands out on the menu background and differs from the success, warning and error colours. |
| `MARAUTH_CONFIG_FUNNELS_CHART_SURFACE` | `Color(18, 18, 20)` | The menu background behind the charts. It is drawn as a thin ring around median dots so they stay readable where they cross a line. |

## The report

The Funnels section of the F1 Admin tab needs the `admin.section.funnels` privilege, which admins hold by default. The controls at the top pick the cohort:

- **Version.** Only characters and accounts first tracked under that balance version.
- **Faction.** Only characters in that faction now. Account funnels ignore it.
- **Staff.** Include staff characters and accounts. They are left out by default.
- **Earlier.** Include those tracked from partway through.

The **Funnels** chip lists your funnels. The other chips list every milestone recorded, with how many reached it and the average play time. **Export** saves the report as a CSV file in your own `data/marauth/funnels/` folder.

A funnel opens with four figures: the cohort, the share that reaches the last step, the median play time to get there and the biggest drop. Two charts follow:

- **Where they drop off.** One bar per step, as a share of the cohort. The grey left showing past a bar is who was lost at that step, and the largest loss is marked. Hover a step to see how many of those missing are still playing, have stalled or are gone.
- **Play time to reach each step.** A row per step: a bar over the middle half, a dot at the median and a thin line from fastest to slowest. A dashed tick marks the step's target.

A milestone opens with how many reached it, the median and the middle half. Up to three charts follow:

- **Share that has it, by hours played.** A steep climb means most players get there at about the same time; a long tail means a few take far longer.
- **Play time brackets.** How many got there within each span of play time.
- **By balance version.** The same rows as the funnel's time chart, one per version. The current version is in colour, or the latest one if the current version has none yet.

Play time axes are logarithmic, so minutes and hundreds of hours fit on one line. Every chart shows its exact figures on hover, and the same figures are written out as text under the charts.

### Showing it off

A balance version whose name starts with `demo` is treated as made up. While one is counted, the report's header reads **Simulated data**. Seed demonstration data only under such a version, and give it player ids that no real player can have, so it can be deleted without touching real records:

```sql
DELETE FROM <prefix>_funnels_character_milestones WHERE version LIKE 'demo-%';
DELETE FROM <prefix>_funnels_account_milestones WHERE version LIKE 'demo-%';
DELETE FROM <prefix>_funnels_characters WHERE version LIKE 'demo-%';
DELETE FROM <prefix>_funnels_accounts WHERE version LIKE 'demo-%';
```

Never set `MARAUTH_CONFIG_FUNNELS_VERSION` to a `demo` version on a live server, or real players will be recorded as made up.

## Hooks

| Hook | Realm | Arguments | When |
| --- | --- | --- | --- |
| `OnFunnelMilestoneReached` | server | `subject`, `subjectID`, `id`, `playTime`, `bExcluded` | A milestone was reached for the first time. `subjectID` is the character id or the SteamID64. |
| `OnFunnelsReport` | client | `report` | A report arrived for the Funnels section. |
| `OnFunnelsMilestone` | client | `subject`, `id` | One milestone's detail arrived. |
