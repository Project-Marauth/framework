# Privileges, Notifications, Logs and Credits

This page covers the registration calls behind staff authority and player feedback: privileges and usergroups, notification popups, in-game log types, the Help credits tab, guided tutorials, F1 Admin sections and currency types. Most of them are function calls. Currency is a table entry. Put each registration in a `shared/` file inside an addon, such as `gamemode/addons/<name>/shared/`, so both realms know the same ids. The one exception is tutorials. Their callbacks run on the server, so register them from a `server/` file. For where addon files go, read [Addons and File Loading](../03-addons-and-file-loading.md). The API reference lives in [usergroup](../../libraries/marauth/usergroup.md), [notifications](../../libraries/marauth/notifications.md), [admin](../../libraries/marauth/admin.md), [credits](../../libraries/marauth/credits.md), [tutorial](../../libraries/marauth/tutorial.md) and [currency](../../libraries/marauth/currency.md).

## Minimal example

```lua
-- gamemode/addons/dispatch/shared/privileges.lua
marauth.usergroup:RegisterPrivilege("dispatch.manage", {
    name = "Manage Dispatch",
    description = "Open and close dispatch calls.",
})
```

```lua
-- Server code, when a player tries to close a call
if ( !client:HasPrivilege("dispatch.manage") ) then
    client:Notify("You may not close calls.", MARAUTH_TYPE_ERROR)
    return
end
```

## Privileges: `marauth.usergroup:RegisterPrivilege`

Declares a privilege id that a usergroup can hold. Privileges are declared, not discovered. An id nobody registered fails closed, so a typo denies access instead of granting it. The first argument is the id, a string dot-namespaced by family, such as `dispatch.manage`. The second argument is a table:

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | the id | Display name in the F1 Admin usergroup editor. |
| `description` | string | `""` | Text shown under the name in the editor. |
| `category` | string | `"General"` | Editor group. Exact ids, command names and id prefixes decide the group first, so this is only the fallback. Use a `MARAUTH_PRIV_CATEGORY_*` constant. |
| `minAccess` | `"user"`, `"admin"` or `"superadmin"` | `"admin"` | Lowest engine tier that holds the privilege when no group states a verdict. Any other value becomes `admin`. |
| `parent` | string | none | Privilege a group falls back to when its own ladder says nothing about this one. The parent is asked in full, so holding the parent grants this privilege too. Ignored when it names the privilege itself. |
| `bHidden` | boolean | `false` | Keeps the privilege out of the editor grid. It still resolves. |

The function returns the stored privilege table, or nil when the id is not a non-empty string. Re-registering an id updates the existing entry in place.

### How a privilege resolves

1. Walk the group's ladder, nearest first. At each level, `deny` is checked before `allow`. The first level with a verdict decides.
2. If no level speaks to it, ask the `parent` privilege the same way, then its parent.
3. If still nothing decides, compare `minAccess` with the group's tier. With `MARAUTH_CONFIG_USERGROUP_STRICT` on, only privileges with `minAccess = "user"` pass by default. HL2RP turns strict mode on, so an admin-level privilege that no rank grants belongs to the top tier alone.
4. A group whose tier is `superadmin` holds every privilege, before any of the steps above.

Sets accept a trailing `*` wildcard. An exact key beats a wildcard, and the longest matching prefix beats a shorter one.

## Role privileges: `marauth.usergroup:RegisterRolePrivileges`

The framework runs this function itself on `OnSchemaLoaded`. Schemas do not call it. It walks every faction and class and registers a privilege for each one that opts in. Only opted-in roles get a privilege, so open roles stay open.

| Opt in with | Privilege id | Category | On |
| --- | --- | --- | --- |
| `FACTION.privilege = true` | `role.faction.<registry id>` | Roles & Whitelists | Faction |
| `FACTION.privilege = "<id>"` | `<id>` | Roles & Whitelists | Faction |
| `FACTION.whitelistId = "<id>"` | `role.faction.<id>` | Roles & Whitelists | Faction |
| `CLASS.privilege = true` | `role.class.<registry id>` | Roles & Whitelists | Class |
| `CLASS.privilege = "<id>"` | `<id>` | Roles & Whitelists | Class |
| `CLASS.whitelistId = "<id>"` | `role.class.<id>` | Roles & Whitelists | Class |

The generated privileges use the default `minAccess` of `admin`. In strict mode, only the top tier passes the whitelist bypass unless a rank grants the privilege. `marauth.usergroup:CanUseRole(client, kind, definition)` reads these ids. Read [Progression and Access](08-progression-and-access.md) for how whitelists use them.

## Usergroups: `marauth.usergroup:Register`

Stores one group in the in-memory registry and normalizes it. The framework calls it for every row it loads from the database and for every seed it writes on first boot. Schemas do not normally call it. The ladder a schema ships belongs in the seed table, described in the next section. `Register` does not write to the database. A direct call lasts until the next boot, which reloads the groups from the database.

The function returns the stored group, or nil when the definition is not a table or the id is invalid. It also lowercases the id and rejects any id that does not start with a letter, or that holds characters other than letters, digits, underscores and hyphens, or that runs past 32 characters.

### Identity

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `uniqueID` | string | required | Group id. It is also the engine usergroup name, so `SetUserGroup` and `IsAdmin()` keep working. |
| `name` | string | the id | Display name in the panel and in the group sync. |
| `id` | number | `0` | Database row id. The database sets it on insert, so leave it alone. |
| `createdAt` | number | `0` | Unix time the group was created. The seed writer sets it to `os.time()`. |

### Ladder and tier

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `inherits` | string | `""` | Group this one sits under on the privilege ladder. Its allow and deny sets are checked after this group's own. An empty value ends the ladder here. |
| `tier` | `"user"`, `"admin"` or `"superadmin"` | unset | Engine tier, which is what `IsAdmin`, `IsSuperAdmin` and CAMI report. If unset, the group takes the tier of the first group up its ladder that states one, or `user` if none does. The three base ids are always their own tier. Any other value is dropped. |

Only the top tier (`superadmin`) holds every privilege outright. Give that tier to one account only, the server owner.

### Immunity and presentation

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `immunity` | integer, 0 to 100 | `0` | Who may act on whom. A group may act on another only when its immunity is strictly higher. Equal immunity blocks. Immunity is not inherited. Fractions are dropped and values are clamped. |
| `color` | `Color` or `{ r, g, b }` | `MARAUTH_COLOR_WHITE` | Colour the panel and the group sync use for this group. |
| `tag` | string | `""` | Stored, mirrored to every client, and compared with the seed in the panel. No framework screen draws it. |

### Access

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `allow` | table | `{}` | Privilege ids this group holds, each set to `true`. Keys may end with `*`, such as `command.*`. |
| `deny` | table | `{}` | Privilege ids this group refuses, each set to `true`. Deny is checked before allow at every level. Remove a grant by deleting its key, not by storing `false`. |

### Limits, tools and protection

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `limits` | table | `{}` | Spawn caps, keyed by `props`, `ragdolls`, `npcs`, `vehicles`, `effects`, `sents`, `balloons`, `lamps`, `lights`, `thrusters` or `wheels`. A number is the cap, and `-1` means unlimited. A key no level sets falls back to the stock `sbox_max*` convar. |
| `tools` | table | `{}` | Toolgun modes. `tools.allow` and `tools.deny` map a mode name to `true`. The key `*` covers every mode. A non-empty allow list narrows the group to the modes it names. |
| `bProtected` | boolean | `false` | Protected groups cannot be deleted. The boot recreates missing protected groups. Seeds written at first boot default to protected unless they set `bProtected = false`. |

## Ladder seeds: `MARAUTH_CONFIG_USERGROUPS_DEFAULT`

This is the config table the framework seeds from. It is not a function. An empty `usergroups` table is filled from it on first boot. The three base groups are always recreated. A schema appends its own ladder to the table from a shared config file. HL2RP does this in `src/config/sh_usergroups.lua`. Each entry is keyed by the group id, and it takes the same fields as `Register` except `uniqueID`, `id` and `createdAt`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| key | string | required | Group id. |
| `name` | string | the key | Display name. |
| `color` | `Color` | white | Colour. |
| `tier` | string | unset | Optional engine tier. |
| `immunity` | integer | `0` | Immunity. |
| `inherits` | string | `""` | Ladder parent. |
| `allow` | table | `{}` | Privilege ids held. |
| `deny` | table | `{}` | Privilege ids refused. |
| `limits` | table | `{}` | Spawn caps. |
| `tools` | table | `{}` | Toolgun allow and deny. |
| `tag` | string | `""` | Stored tag. |
| `bProtected` | boolean | `true` | Set `false` for schema groups, so they stay editable and deletable. |

## Notification types: `marauth.notifications:RegisterType`

Registers a popup type, and publishes it as a global named `MARAUTH_TYPE_<NAME>`. The first argument is the name, which is uppercased to build the global. The second argument is a table.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| name (argument) | string | required | Upper-cased into the global. `"DISPATCH"` creates `MARAUTH_TYPE_DISPATCH`. |
| `title` | string | the name | Label shown before the text. |
| `color` | `Color` | `MARAUTH_COLOR_WHITE` | Colour of the popup text. |

The function returns the numeric id. It reuses the id from an existing global of the same name, so re-registering keeps the id. A new type takes the next free number.

The framework registers these before any schema loads:

| Global | Title |
| --- | --- |
| `MARAUTH_TYPE_NOTICE` | Notice |
| `MARAUTH_TYPE_INFO` | Info |
| `MARAUTH_TYPE_WARNING` | Warning |
| `MARAUTH_TYPE_TIP` | Tip |
| `MARAUTH_TYPE_SUCCESS` | Success |
| `MARAUTH_TYPE_ALERT` | Alert |
| `MARAUTH_TYPE_ERROR` | Error |
| `MARAUTH_TYPE_ADMIN` | Admin |
| `MARAUTH_TYPE_PUSH` | Push |

### Sending: `client:Notify`

`PLAYER:Notify` exists on both realms. On the server it sends the popup to that player. On the client it shows the popup locally.

| Argument | Type | Default | Description |
| --- | --- | --- | --- |
| `text` | string | required | Body text. Empty text is ignored. |
| `typeId` | number | `MARAUTH_TYPE_NOTICE` | Registered type id. An unknown id on the client falls back to Notice. |
| `duration` | number | `7` | Seconds the popup stays up. |

For a broadcast, call `marauth.notifications:Send(target, text, typeId, duration)` on the server. A `nil` target sends to everyone. On the client, the low-level call is `marauth.notifications:Add(text, duration, typeId)`. Its order differs from `Notify`. Use `Notify` in game code.

## In-game log types: `marauth.admin.logs:RegisterType`

Registers a type that the Logs page in F1 Admin can file, filter and read. The first argument is the id. The framework's own types use the platform's ids, so a record reads the same in game and on the website. Your ids must be snake_case and contain no dots. The second argument is a table.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| id (argument) | string | required | Snake_case id, no dots. |
| `category` | string | required | One of the category ids below. An unknown category fails the registration. |
| `label` | string | the id, humanized | Name shown in the type picker and on each record. |
| `summary` | function(payload) returning string | required | Builds the one-line sentence a record reads as. A summary that errors or returns nothing falls back to the label and the target. |

The function returns `true` on success and `false` when the id, category or summary is wrong.

| Category id | Name |
| --- | --- |
| `moderation` | Moderation |
| `members` | Members |
| `messages` | Messages |
| `characters` | Characters |
| `items` | Items |
| `economy` | Economy |
| `combat` | Combat |
| `world` | World |
| `progression` | Progression |
| `server` | Server |
| `staff` | Staff actions |

Use the helpers on `marauth.admin.logs` inside a summary. `logs:Actor(payload)` gives the character name, or the Steam name when no character was loaded. `logs:Target(payload)`, `logs:Item(payload)`, `logs:Reason(payload)` and `logs:Delta(delta)` do the same for their parts of a sentence.

### Writing a record: `marauth.admin.logs:Add`

Server only. Queues a record and returns it. The record is written within a second, and then pushed to every open Logs page that its filter allows. `Add` never blocks the action being logged.

| Argument | Type | Default | Description |
| --- | --- | --- | --- |
| `id` (argument) | string | required | A registered type id. An unregistered id still saves, under Server, with a humanized label. |
| `payload` | table | `{}` | The facts the summary reads. |

The payload keys the framework reads:

| Key | Type | Stored as | Description |
| --- | --- | --- | --- |
| `steamId` | SteamID64 string | actor id | The person who acted. Pass a string, not a number. Anything else is stored empty. |
| `name` | string | actor name | Their Steam name, cut to 96 bytes. |
| `charName` | string | none | Character name. The summary uses it through `logs:Actor`. |
| `charId` | number | none | Character id. |
| `targetSteamId` | SteamID64 string | target id | A second person. Filing a record under a target also puts it in that person's history. |
| `targetName` | string | target name | The second person's name. |
| `itemId`, `itemName`, `count` | string, string, number | none | Read by `logs:Item` and `logs:Items`. |

`logs:Snapshot(client, character)` fills `name`, `steamId`, `charId` and `charName` for you. `logs:AddTarget(payload, target)` fills the target keys. Any other key you add is kept in the record's JSON `data`. That JSON is capped at 1500 bytes. A larger payload keeps only its plain fields, long text is cut, and `bTrimmed` is set.

## Credits: `marauth.credits:AddSection` and `marauth.credits:Add`

Feeds the Credits tab in Help. Sections are groups. Entries sit inside a section, and each one is a name with an optional role and link.

### Sections: `AddSection(id, title, order)`

| Argument | Type | Default | Description |
| --- | --- | --- | --- |
| `id` | string | required | Section id. Calling it again with the same id retitles or reorders the section. |
| `title` | string | the id | Header text. |
| `order` | number | `100`, or the current order | Lower renders first. A second call that leaves it out keeps the existing order. |

### Entries: `Add(sectionID, entry)`

Creates the section, titled with its id, if it does not exist yet.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `name` | string | required | Entry name. It is also the key inside the section, so re-adding a name updates that entry. |
| `role` | string | none | Line of text under the name. |
| `url` | string | none | Makes the row a link. |
| `order` | number | `100`, or the entry's current order | Sort weight within the section. Ties keep registration order. |

Entries with no name are refused with a warning. Sections with no entries are not shown.

## Guided tutorials: `marauth.tutorial:Register`

Registers a guide made of steps. The function takes one definition table, validates it, and stores it. It returns `true` on success, or `false` and a reason when validation fails. Registering an id that already exists replaces it, which is what makes hot reload safe.

### Definition

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `ID` | string | required | Unique id. Saved progress is keyed by it, so renaming an id orphans progress. |
| `Name` | string | required | Title in the tutorial list. |
| `Description` | string | none | Text under the title in the tutorial tab. |
| `Category` | string | `"General"` | Heading the guide is listed under. |
| `Faction` | faction index | none | Only that faction can see and start the guide. |
| `CompletionMode` | `"required"` or `"all"` | `"required"` | `required` completes when every step with `Required = true` is done. `all` needs every step. |
| `Repeatable` | boolean | `false` | A completed guide may be started again. |
| `AutoStart` | boolean | `false` | Starts when a character loads, if `AutoStartCondition` returns `true`. The tutorial config flag `bAutoStartEnabled` turns this off for every guide. |
| `AutoStartCondition` | function(client) returning boolean | none | Only a result of exactly `true` starts the guide. An error stops it. |
| `CanAccess` | function(client) returning boolean | none | Must return `true` for the guide to show and run. |
| `RewardsDisplay` | string | none | Text under a Rewards heading in the tab. It is display text only. The framework grants nothing from it. |
| `OnStart` | function(client) | none | Runs when the guide starts. |
| `OnComplete` | function(client) | none | Runs when the guide completes. |
| `Steps` | array | required | At least one step. Step ids must be unique within the guide. |

### Step

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| `ID` | string | required | Unique within the guide. |
| `Name` | string | required | Step title. |
| `Description` | string | none | Body text in the tab and the HUD. |
| `Hint` | string | none | Text in the next-step panel and the HUD, shown after the description. |
| `CompletionMode` | `"manual"`, `"hook"` or `"condition"` | `"manual"` | `manual`: the player presses Mark Done. `hook`: a GMod hook completes it. `condition`: a polled check completes it. |
| `Required` | boolean | `true` | Counts toward a `required` guide's completion. |
| `Instructor` | string or table | none | Lesson the in-game instructor uses for this step. |
| `HookName` | string | required for `hook` | Hook to listen for. |
| `HookMatcher` | function(client, ...) returning boolean | required for `hook` | Called for each online player whose guide is running and whose step is still open. The player comes first, then the hook's arguments. Return `true` to complete the step. An error is logged and the step stays open. |
| `ConditionCheck` | function(client) returning boolean | required for `condition` | Polled on the server. Return `true` to complete the step. |
| `ConditionInterval` | number, seconds | `1` | Seconds between checks for this step. |
| `OnComplete` | function(client) | none | Runs when the step completes. |

## F1 Admin sections: `marauth.admin:RegisterSection`

Adds a section to the F1 Admin tab. The tab is a host. Each section owns its own panel. The function takes an id and a table, and returns `true` on success. It refuses a missing or empty `panel`.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| id (argument) | string | required | Section id. |
| `name` | string | the id | Tab title, and the tooltip title. |
| `description` | string | `""` | Tooltip text. When set, it is also the privilege description. |
| `panel` | string | required | Name of the client vgui panel class that fills the content area. Only the name travels, so the server never loads the vgui. |
| `order` | number | `100` | Sort weight. Lower sits higher in the rail. |
| `privilege` | string | `"admin.section.<id>"` | Privilege that opens the section. Registered for you. |
| `bSuperAdminOnly` | boolean | `false` | Sets the auto-registered privilege to the `superadmin` tier. |

The framework registers the privilege with the name `<name> Section` and the Admin Panel category. Every server handler behind the section checks the privilege again, so hiding the tab is not security.

Do not pass a `privilege` id that another registration already uses. Re-registering an id overwrites its name, description, category and minimum tier.

## Currency types: `marauth.currency.stored`

There is no registration function for currency. Currency types are entries in `marauth.currency.stored`, which is a shared table. Assign an entry in a shared config file so both realms have it. The `default` entry always exists, and it is the currency used when no other is named.

| Field | Type | Default | Description |
| --- | --- | --- | --- |
| key (the id) | string | required | Lowercase id. Admin commands lowercase their input, so a mixed-case id cannot be targeted from a command. The balance is stored as `currency_<id>`. |
| `singular` | string | `"dollar"` on `default` | Name for a balance of 1. `Format` also falls back to it when `plural` is missing, so set it on every type. |
| `plural` | string | `singular` | Name for every other balance. |
| `symbol` | string | none | Prefix used when `Format` is asked for the symbol. Blank when missing. |

Balances are owner-only. The framework marks every `currency_*` key as private, so only the owning player receives it.

## Full example

These four files belong to a generic `dispatch` addon and its schema config. They register a privilege, a seed group that holds it, a notification type, a log type, a credits entry, an admin section, a tutorial and a currency.

```lua
-- gamemode/src/config/sh_usergroups.lua
MARAUTH_CONFIG_USERGROUPS_DEFAULT["dispatch_lead"] = {
    name = "Dispatch Lead",
    color = Color(92, 160, 216),
    tag = "DSP",
    immunity = 65,
    inherits = "admin",
    allow = { ["dispatch.manage"] = true },
    deny = {},
    limits = { props = 200 },
    bProtected = false,
}
```

```lua
-- gamemode/addons/dispatch/shared/staff.lua
local logs = marauth.admin.logs

marauth.usergroup:RegisterPrivilege("dispatch.manage", {
    name = "Manage Dispatch",
    description = "Open, close and reassign dispatch calls.",
    category = MARAUTH_PRIV_CATEGORY_CONTROL,
    minAccess = MARAUTH_USERGROUP_ID_ADMIN,
})

marauth.notifications:RegisterType("DISPATCH", {
    title = "Dispatch",
    color = Color(92, 160, 216),
})

logs:RegisterType("dispatch_call_closed", {
    category = "staff",
    label = "Dispatch call closed",
    summary = function(payload)
        return logs:Actor(payload) .. " closed call " .. tostring(payload.callID) .. logs:Reason(payload)
    end,
})

marauth.credits:AddSection("dispatch", "Dispatch", 45)
marauth.credits:Add("dispatch", {
    name = "Your Name",
    role = "Dispatch scripts",
    url = "https://example.com",
})

marauth.admin:RegisterSection("dispatch", {
    name = "Dispatch",
    description = "Calls that are open, closed and reassigned.",
    panel = "marauth.admin.section.dispatch",
    order = 12,
})
```

```lua
-- gamemode/addons/dispatch/server/tutorials.lua
local function matchOwnCall(client, callOwner)
    return callOwner == client
end

marauth.tutorial:Register({
    ID = "dispatch_basics",
    Name = "Dispatch Basics",
    Description = "Open a call and close it again.",
    Category = "Dispatch",
    Steps = {
        {
            ID = "open_call",
            Name = "Open a call",
            Description = "Use the dispatch terminal and open a new call.",
            Hint = "Press Use on the terminal, then choose New Call.",
            CompletionMode = "hook",
            HookName = "OnDispatchCallOpened",
            HookMatcher = matchOwnCall,
        },
        {
            ID = "read_brief",
            Name = "Read the brief",
            Description = "Open your call and read the brief.",
            CompletionMode = "manual",
        },
    },
})
```

```lua
-- gamemode/addons/dispatch/shared/currency.lua
marauth.currency.stored.scrip = {
    singular = "scrip",
    plural = "scrip",
    symbol = "SC",
}
```

## Related hooks

Hooks that fire for these definitions and their runtime. Realm is where the hook runs. See the [hook index](../../hooks/index.md) for the full list.

| Hook | Realm | Arguments | Fires when |
| --- | --- | --- | --- |
| `CanPlayerAssignUsergroup` | server | `actor`, `steamID64`, `groupID` | Before a staff member moves an account to a group, from the panel or `setgroup`. Return `false`, and optionally a reason, to refuse. Not fired for the console. |
| `OnUsergroupAssigned` | server | `steamID64`, `groupID`, `previous`, `actor` | After any assignment. |
| `OnUsergroupCreated` | server | `group`, `actor` | After a group is created. |
| `OnUsergroupEdited` | server | `group`, `fields`, `actor` | After a group's identity fields change. |
| `OnUsergroupPrivilegesChanged` | server | `group`, `granted`, `revoked`, `denied`, `undenied`, `actor` | After a group's verdicts change. |
| `OnUsergroupDeleted` | server | `uniqueID`, `fallback`, `actor` | After a group is deleted. |
| `OnUsergroupsReset` | server | `removed`, `actor` | After every group is reset to the config. |
| `GetPlayerEffectiveUserGroup` | shared | `client` | On every acting-side check. Return a group id to use that group instead of the assigned one. Off-duty staff resolve as `user` this way. |
| `GetNotificationsTop` | client | none | Each frame the popups stack. Return the y position, a number. The default is 32. |
| `CanPlayerStartTutorial` | server | `client`, `tid` | Before a guide starts. Return `false` to refuse. |
| `MarauthTutorialRegistered` | shared | `tid` | After a guide registers. |
| `MarauthTutorialStarted` | server | `client`, `tid` | After a guide starts. |
| `MarauthTutorialStepCompleted` | server | `client`, `tid`, `sid` | After a step completes. |
| `MarauthTutorialCompleted` | server | `client`, `tid` | The first time a guide completes. |
| `MarauthTutorialRestarted` | server | `client`, `tid` | After a guide restarts. |
| `MarauthTutorialAbandoned` | server | `client`, `tid` | After a guide is abandoned. |
| `OnLogRecorded` | server | `entry` | Once for each record written to the logs table. |
| `CanCharacterGiveCurrency` | server | `character`, `amount`, `currencyType`, `reason` | Before `GiveCurrency` writes. Return `false` to refuse. |
| `CanCharacterTakeCurrency` | server | `character`, `amount`, `currencyType`, `reason` | Before `TakeCurrency` writes. Return `false` to refuse. |
| `OnCharacterCurrencyChanged` | server | `character`, `currencyType`, `value`, `previous`, `reason` | After a balance is written. |
| `CanPlayerTransferCurrency` | server | `client`, `sender`, `recipient`, `amount` | Before a transfer. Return `false`, and optionally a reason, to refuse. |
| `OnCurrencyTransferred` | server | `sender`, `recipient`, `amount` | After a transfer completes. |

## Notes

- Notification argument order differs between realms. `PLAYER:Notify(text, typeId, duration)` takes the type first. The client call `marauth.notifications:Add(text, duration, typeId)` takes the duration first. Use `Notify` everywhere in game code.
- Ids for notification types are assigned in the order types register. Register every custom type in a shared file, so the server and the client agree on each id. A client that does not know an id shows the popup as Notice.
- Give privileges their own ids. Re-registering an id overwrites its name, description, category and minimum tier. This also happens silently when a section is given a privilege id that already exists.
- Privileges are declared, so register every id a ladder seed names on the server. The panel drops ids the server does not know, so a seed that names one shows as "Differs" in the panel forever. Chat prefix commands such as `command.ac` exist only on the client, so leave them out of seeds.
- `minAccess` defaults to `admin`. Set `"user"` only for something every player may do. In strict mode, a privilege that no rank grants belongs to the top tier alone.
- Seeds fill an empty `usergroups` table on first boot, and a group is rebuilt from its seed when you reset it to config. Editing a seed later does not change a live server. Change the seed, then reset the group with `groupresetconfig <id>` or the panel's Reset To Config. Panel edits persist until a reset.
- Hot-refresh trap: re-running the framework's `sh_config.lua` resets `MARAUTH_CONFIG_USERGROUPS_DEFAULT` to the three base seeds until the schema config runs again. Check that the whole ladder is in the table before running `groupreset`. Otherwise every schema group is deleted.
- Gate on privileges, not on tiers or names. Use `client:HasPrivilege(id)`. Avoid `IsAdmin()`, `IsSuperAdmin()` and `GetUserGroup()`. Off-duty staff resolve through the effective group, so `HasPrivilege` is the check that respects duty.
- Immunity is checked for you on commands. Commands that take a player or character argument are gated before their handler runs, so do not write a `CanTarget` check inside `OnRun`. Read [Commands and Chat](04-commands-and-chat.md) for the command side.
- Log type ids are part of the record. Once a type is in the table, renaming it leaves old records under the old id. Choose the id once.
- Logs must not change the action they record. A listener that fails is printed and ignored. To record a hook without risk, use `marauth.admin.logs:Listen(event, name, listener)`. Its listener's return value is discarded.
- Credits re-adds replace fields. Re-adding a name replaces `role` and `url`, so omitted values are cleared. The order is kept when you leave it out.
- Tutorial callbacks never reach the client. The registry sync sends the definition without its functions. Keep `CanAccess`, `AutoStartCondition`, `HookMatcher`, `ConditionCheck` and every `OnStart` or `OnComplete` on the server.
- A manual step is completed by the player pressing Mark Done. The server checks that the step is manual before it accepts the request.
- Admin section panels are client code. The server still checks the section privilege on every handler, so a hidden tab protects nothing on its own.
- Currency types are read on both realms, so assign them in a shared file. Keep the `default` entry. Marketing and the admin commands read it.
- Command privileges are created for you. Each command registers `command.<name>`, and a command that gives, sets or takes a character resource should use `bManagementOnly`, which places it under the Management parent. See [Commands and Chat](04-commands-and-chat.md).
