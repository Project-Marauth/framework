# From impulse

impulse is a roleplay framework by vin, built on Sandbox. It ships teams with ranks, a sync variable system, a MySQL layer, numbered chat classes and a staff toolset called ops. Marauth covers the same ground with different shapes. The two biggest differences: impulse keeps one character per SteamID, with money, XP and skills on the player row, while Marauth lets a player own several characters and keeps that state per character.

Read [Players, Characters and Inventories](../05-players-characters-and-inventories.md) and [Networking and Persistence](../04-networking-and-persistence.md) before you port the data layer.

## At a glance

| impulse | Marauth |
| --- | --- |
| `impulse.*` global table | `marauth.<schema>` (your own table) |
| `DeriveGamemode("sandbox")` | `DeriveGamemode("marauth")` |
| Filename prefixes (`sv_`, `sh_`, `cl_`) | Realm folders inside addons |
| Plugin with `PLUGIN:Hook` functions | Addon with `ADDON:Hook` methods |
| `impulse.Teams.Define` | `FACTION` file in `src/factions/` |
| Team `classes` | `CLASS` file in `src/classes/` |
| Team `ranks` | No direct equivalent (see Teams and ranks) |
| `impulse.RegisterItem` with `UniqueID` | `ITEM` file; the id comes from the filename |
| `ply:GiveInventoryItem` / `TakeInventoryItemClass` | `client:GiveItem` / `client:TakeItem` |
| `ply:GiveMoney` / `TakeMoney` | `character:GiveCurrency` / `TakeCurrency` |
| `SYNC_*` sync variables | `SetSyncVar`, `SetLocalSyncVar`, `SetStoredSyncVar` |
| `impulse.RegisterChatCommand` | `marauth.command:Add` |
| Numbered `impulse.RegisterChatClass` | `marauth.chat:Add` with a name |
| `impulse.Config.*` | `MARAUTH_CONFIG_*` globals in `config/` |
| `impulse.DefineSetting` | `marauth.option:Add` |
| `net.Receive` / `netstream` | `net.Receive` / `net.Start`, with each string registered by `util.AddNetworkString`. No `netstream` equivalent, so page large payloads. |
| `mysql:Select("impulse_players")` | `marauth.mysql:Select(marauth.database:Table("characters"))` |
| `impulse.Data.Write` / `Read` | Schema table, or `marauth.util:WriteJSON` / `ReadJSON` |
| `ply:Notify(text)` | `client:Notify(text, typeId, duration)` |
| `MsgC` and `print` | `marauth.util:Print*` |
| `ply:IsAdmin()` and usergroup checks | `client:HasPrivilege(id)` |
| F1 main menu tabs | `CreateTabButtons` hook |
| `Impulse-Elements<size>` fonts | `marauth.fonts:Create("marauth.<context>.<style>", ...)` |
| `impulse.Config.MainColour` | Your `MARAUTH_COLOR_*` constants |
| ops (`plugins/ops`) | Admin addon (`marauth.admin.*` and admin commands) |

## Layout

impulse keeps the framework and the schema in separate folders and reads realm from filename prefixes. Marauth keeps the framework in `src/` and puts gameplay in addons.

```text
impulse framework             Marauth schema
  gamemode/core/ libs/          gamemode/
  plugins/<name>/                 init.lua  cl_init.lua
  entities/                       src/
myschema/schema/                    boot.lua  config/  factions/
  teams/ items/ benches/            classes/  items/  hooks/
  config/ maps/ scripts/          addons/<name>/
  plugins/<name>/                   boot.lua  shared/  server/  client/
```

| Source | Realm rule |
| --- | --- |
| impulse | `sv_` server, `sh_` shared, `cl_` client. A file with no prefix is skipped. |
| Marauth inside an addon | The `shared/`, `server/` or `client/` folder decides. No prefix. |
| Marauth outside an addon | `sh_` or no prefix is shared, `cl_` client, `sv_` server. |

See [Addons and File Loading](../03-addons-and-file-loading.md).

## Teams and ranks

impulse defines a team in one table, with classes and ranks nested inside it. Marauth splits the same data into a faction file and one class file per role.

The impulse version comes first.

```lua
TEAM_CITIZEN = impulse.Teams.Define({
    name = "Citizen",
    color = Color(80, 140, 200),
    model = "models/player/group03/male_04.mdl",
    loadout = { "weapon_pistol" },
    limit = 40,
    classes = { [1] = { name = "Unemployed" } },
    ranks = { [1] = { name = "Recruit" } },
})
```

The Marauth version follows.

```lua
FACTION.name = "Citizen"
FACTION.color = MARAUTH_COLOR_INFO
FACTION.abbreviation = "CIT"
FACTION.max = 0.4
FACTION.models = {
    Model("models/player/group03/male_04.mdl"),
}
FACTION.issuedItems = {
    example_water = 1,
}

FACTION_CITIZEN = FACTION.index
```

```lua
CLASS.name = "Unemployed"
CLASS.faction = FACTION_CITIZEN
CLASS.sortOrder = 1

CLASS_CITIZEN_UNEMPLOYED = CLASS.index
```

- `FACTION.index` is assigned by the framework. Declare the global yourself, as the skeleton does. impulse's `TEAM_*` globals work the same way.
- `limit` maps to `FACTION.max`, read as a fraction or a count.
- `model`, `color` and `loadout` map to `FACTION.models`, `FACTION.color` and `FACTION.issuedItems`. `issuedItems` takes item ids and counts, not weapon classes. Give weapons in a `SCHEMA:OnCharacterLoadout(client, character)` hook with `client:Give(class)`.
- `donatorOnly` maps to `FACTION.privilege = true`, or to a privilege id string. Grant that privilege to a usergroup instead of checking `IsDonator()`.
- `xp` has no field, and Marauth has no join gate by XP. Build the check in `CanPlayerBecomeClass` or before you call `character:JoinFaction`.
- `quiz` maps to `CLASS.quizID`, which `marauth.quiz:Register` backs.
- `doorGroup`, `cp` and `customCheck` have no direct counterpart. Keep the data in your own tables and check it in a hook.

Ranks have no marauth layer. Model each rank as a `CLASS` in the same faction, since classes carry their own `models`, `issuedItems`, `whitelistId`, `quizID` and `privilege`. Or model rank progress as a progression skill (`marauth.progression.skill:Register`, as the hl2rp schema does). Ranks that swap loadouts in place need an addon.

Set `MARAUTH_CONFIG_DEFAULT_FACTION` to the index that new characters start in.

## Items

One item with a custom use, written both ways. The impulse version comes first.

```lua
local ITEM = {}
ITEM.UniqueID = "water_bottle"
ITEM.Name = "Water Bottle"
ITEM.Model = "models/props_junk/PopCan01a.mdl"
ITEM.Category = "Drinks"
ITEM.Weight = 0.5
ITEM.OnUse = function(item, ply, trEnt)
    ply:FeedHunger(10)
    return true
end
impulse.RegisterItem(ITEM)
```

The Marauth version follows.

```lua
-- gamemode/src/items/sh_example_water.lua
ITEM.name = "Water Bottle"
ITEM.model = "models/props_junk/PopCan01a.mdl"
ITEM.category = MARAUTH_ITEM_PROVISION
ITEM.base = "base_consumable"
ITEM.stackable = true
ITEM.maxStack = 5
ITEM.width = 1
ITEM.height = 2

function ITEM:OnUse(client, entry, rowID)
    if ( !IsValid(client) ) then return false end

    client:GetCharacter():ModifyNeed(MARAUTH_NEED_THIRST, 20)
end
```

- **Removal.** impulse removes the item when `OnUse` returns `true`. Marauth removes one row when `OnUse` applies, and keeps it when `OnUse` returns `false` or `consumeOnUse = false` is set.
- **Base.** `base_consumable` provides Use. `base_equipment` and `base_apparel` provide Equip and Wear.
- **Weight.** Marauth has no weight. `width` and `height` set the grid footprint, and `stackable` with `maxStack` sets stacking.
- **Timed use.** `UseWorkBarTime` maps to `actionLength`, which runs through `marauth.interaction`.
- **Target use.** `ShouldTraceUse` has no counterpart. Build the trace in an `ITEM.actions` entry, or refuse in the `CanPlayerUseItem(client, definition, rowID)` hook.
- **Equip.** Use `CanPlayerEquipItem(client, definition, rowID, slotKey, miscIndex)` and `OnItemEquipped(inventory, definition, rowID, slotKey, miscIndex)`. Items have no equip method.
- **Weapons.** impulse `WeaponClass` has no field. Build the give and strip in an addon hook.
- **Confiscation.** impulse `Illegal` has no direct field. Marauth's `canConfiscate` is read by the marketing addon, so check `HasConfiscatable` on the inventory before you rely on it.
- **Per-row data.** Use `client:GiveItem(class, count, data)` and `marauth.item.row:GetData(rowID)`.
- **Menu verbs.** impulse `UseName` and `EquipName` become `ITEM.actions` entries with `OnCanRun` and `OnRun`. Actions run in two halves, see [Item functions become actions](README.md#item-functions-become-actions).

## Characters and money

impulse stores one `impulse_players` row per SteamID. That row holds the RP name, XP, money, bank money, skills, ammo, model, skin and a JSON `data` blob, and each inventory row points back to it. Marauth splits this in two:

- **Character data** belongs to one character. Use `character:SetStoredSyncVar(key, value, syncType, recipientArg)` and `character:GetStoredSyncVar(key, default)`. Values are saved in `character.data`. Characters have no `GetData` or `SetData`.
- **Account data** belongs to the SteamID across all characters. The framework owns the `players` table, keyed by `steamID64`. Keep your own account data in a schema table declared with `marauth.database.tables`, keyed the same way.

Money becomes currency on the character:

```lua
ply:GiveMoney(25)    -- impulse
```

```lua
character:GiveCurrency(25, "default", "payment")
character:TakeCurrency(10, "default", "purchase")
character:SetCurrency(100, "default", "starting purse")
```

- Marauth ships one currency, `default`, and has no bank balance. Keep a bank balance as a stored sync var, or add an entry to `marauth.currency.stored`, which the admin commands read. There is no currency registration API, so test this first.
- `marauth.currency:Transfer(sender, recipient, amount, callback)` is atomic. Use it for player payments.
- `ply:SetRPName(name, true)` becomes `character:SetName(name, actor)`.
- impulse `SYNC_XP` becomes `marauth.progression:GiveSkillXP(character, skillID, amount)`.

### Sync variables

impulse declares each var with `impulse.Sync.RegisterVar(SYNC_INT)` and a fixed wire width. Marauth has three scopes:

| impulse | Marauth | Scope |
| --- | --- | --- |
| `ply:SetSyncVar(SYNC_X, v, true)` | `client:SetSyncVar(key, value, syncType, recipientArg)` | Networked on the entity, not saved |
| `ply:SetLocalSyncVar(SYNC_X, v)` | `client:SetLocalSyncVar(key, value)` | Owner only, not saved |
| A field on `impulse_players` | `character:SetStoredSyncVar(key, value, ...)` | Saved on the character |

`syncType` takes `marauth.sync.enums.TYPE` values (`ALL`, `PAS`, `PVS`, `RECIPIENTS`, `RECIPIENTS_OMIT`). impulse always sends to everyone. Keep large tables out of sync vars and store them as JSON.

Some defaults map to framework features: `SYNC_RPNAME` to `character:GetName()`, `SYNC_CLASS` and `SYNC_RANK` to `GetClass()` and `GetFaction()`, `SYNC_HUNGER` to `marauth.needs`, `SYNC_TYPING` to the `PlayerTypingStateChanged` hook. `SYNC_ARRESTED`, `SYNC_BROKENLEGS`, `SYNC_TROPHYPOINTS` and `SYNC_INCOGNITO` have no counterpart. Build them as sync vars with your own hooks.

## Inventory

Every marauth mutator returns `(bSuccess, value, code)`. impulse returns an id or nothing, with no reason.

```lua
local invid = ply:GiveInventoryItem("water_bottle", 1)      -- impulse
if ply:HasInventoryItem("water_bottle", 2) then
    ply:TakeInventoryItemClass("water_bottle", 1, 2)
end
```

```lua
local bSuccess, rowIDs, code = client:GiveItem("example_water", 3)
if ( !bSuccess ) then
    client:Notify("No room: " .. tostring(code))
    return
end

if ( client:CountItem("example_water") >= 2 ) then
    client:TakeItem("example_water", 2)
end
```

| Need | impulse | Marauth |
| --- | --- | --- |
| Give | `GiveInventoryItem(class, storetype, ...)` | `GiveItem(class, count, data)` |
| Take | `TakeInventoryItem(invid)`, `TakeInventoryItemClass` | `TakeItem(class, count)`, `inventory:RemoveRow(rowID)` |
| Has | `HasInventoryItem(class, amount)` | `HasItem(class)`, `CountItem(class)` |
| Room | `CanHoldItem(class, amount)` | `HasSpaceFor(class, count)` |
| Clear | `ClearInventory(storetype)` | `inventory:Wipe(character)` |
| Storage | `storetype` 2 | `marauth.storage:RegisterType(id, def)` |

Failure codes include `NO_INVENTORY`, `NO_SPACE`, `UNKNOWN_CLASS`, `NOT_ENOUGH`, `BLOCKED` and `BUSY`. Show the code when it matters. Equipment slots are `primary`, `secondary`, `tertiary`, `armor` and `misc`. Apparel slots are `head`, `face`, `eyes`, `torso`, `hands`, `legs` and `feet`.

impulse restricted items have no counterpart. Flag them in per-row data and clear them in your own code.

## Commands

The impulse version comes first.

```lua
impulse.RegisterChatCommand("/warn", {
    description = "Warns the specified player (reason is required).",
    requiresArg = true,
    adminOnly = true,
    onRun = function(ply, arg, rawText)
        local plyTarget = impulse.FindPlayer(arg[1])
        if not plyTarget then
            return ply:Notify("Could not find player.")
        end
    end
})
```

The Marauth version follows.

```lua
marauth.command:Add("warn", {
    displayName = "Warn",
    description = "Warns the specified player. A reason is required.",
    category = "Moderation",
    bAdminOnly = true,
    arguments = {
        { name = "target", type = MARAUTH_TYPE.player },
        { name = "reason", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, reason)
        if ( !IsValid(target) ) then
            return "Could not find that player."
        end
    end,
})
```

- Any argument without `optional = true` is required, so `requiresArg` is not needed. Types are `MARAUTH_TYPE.player`, `character`, `number`, `text`, `string` and `bool`. A final `text` argument takes the rest of the line.
- `adminOnly`, `superAdminOnly` and `managementOnly` become `bAdminOnly`, `bSuperAdminOnly` and `bManagementOnly`. There is no `leadAdminOnly`. Use `privilege = "..."`.
- `requiresAlive` and `cooldown` have no flags. Check `client:Alive()` in `OnRun`, and keep a cooldown on the caller.
- The admin addon already ships `warn`, `kick`, `mute`, `gag`, `note`, `records`, `goto`, `bring`, `respawn` and `giveitem`.

## Chat

impulse numbers its chat classes and sends them with `SendChatClassMessage(id, text, speaker)`. Marauth names them.

```lua
marauth.chat:Add("gossip", {
    displayName = "Gossip",
    description = "Speak quietly to people nearby.",
    prefix = "/gossip",
    hearDistance = 120,
    color = MARAUTH_COLOR_GRAY,
    font = "marauth.chat.text",
    spamPoints = 0.5,
    OnRun = function(this, speaker, text, data)
        return "<color=200,200,200>" .. speaker:GetDisplayName() .. " (quietly): " .. text
    end,
})
```

- Send a line with `marauth.chat:Send(speaker, uniqueID, text, data, receivers)`. Range comes from `hearDistance`, not from a loop over `player.GetAll()`.
- `TalkDistance`, `YellDistance` and `WhisperDistance` become `hearDistance` on the `ic`, `yell` and `whisper` classes, which ship with the framework. `/me`, `/it`, `/roll` and `/ac` are the `me`, `it`, `roll` and `ac` classes.
- impulse's OOC limit becomes `spamPoints`, which the framework's spam guard checks. `bGlobal` makes a class heard everywhere.
- Radio is an addon (`addons/radio`). Private messages (`/pm`, `/reply`) have no counterpart, so build them as a chat class. Group chat belongs to the groups addon.

## Config and options

impulse's `impulse.Config` is one table that the schema fills. Marauth uses `MARAUTH_CONFIG_*` globals in `gamemode/src/config/`, with per-map files in `config/maps/`.

```lua
MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN
MARAUTH_CONFIG_CHARACTER_LIMIT = 3
MARAUTH_CONFIG_WHITELIST_ENABLED = true
```

- `StartingMoney` and `StartingBankMoney` become starting currency in a `SCHEMA:OnCharacterCreated` hook.
- `MainColour` and `RankColours` become your own `MARAUTH_COLOR_*` constants in `src/core/`.
- `XPGet` and `XPTime` become your own timer that awards through progression. Marauth has no built-in timed XP.
- `DisabledPlugins` becomes `return false` from the addon's `boot.lua`.
- `CurrencyPrefix` and `CurrencyName` become `marauth.currency:Format`.
- Webhook URLs and keys go in `config/sv_general.lua`. Database details use `MARAUTH_CONFIG_DATABASE`, which `data/marauth/database.json` can override.

Client settings move from `impulse.DefineSetting` (cookies) to ConVar-backed options:

```lua
marauth.option:Add("ui.compactChat", "boolean", false, {
    category = "Interface",
    name = "Compact chat",
    description = "Show chat lines without the speaker's name on a second line.",
})
```

Read with `marauth.option:Get(id, fallback)` and write with `marauth.option:Set(id, value)`.

## Networking

impulse adds strings with `util.AddNetworkString`, reads them with `net.Receive`, and uses `netstream` for larger payloads. Marauth uses stock `net` for both. Each message gets its own string, registered once on the server. A message is capped at 64 KB, so page anything larger.

```lua
-- Server: register the string in the strings file of the feature that owns it
util.AddNetworkString("example.water.rename")

-- Server: the receiver
net.Receive("example.water.rename", function(len, client)
    local name = net.ReadString()
    if ( name == "" or #name > 24 ) then return end

    local character = client:GetCharacter()
    if ( !character ) then return end

    character:SetName(name, client)
end)

-- Client
net.Start("example.water.rename")
    net.WriteString("New Name")
net.SendToServer()
```

- Send with `net.Send(client)` for one player, `net.Send(players)` for a list, `net.Broadcast()` for everyone, or `net.SendOmit`, `net.SendPVS` and `net.SendPAS` for the other targets. Call each after the writes. The flood guard only limits messages that clients send, so these are not limited.
- Only names that start with `marauth.` get the flood guard. It allows one message per `MARAUTH_CONFIG_NET_COOLDOWN` (0.1 s) per name, and `MARAUTH_CONFIG_NET_BUDGET` (120) messages a second per player. A message inside the cooldown is dropped, not queued.
- The `example.` name above gets neither limit. A schema string either uses the `marauth.` prefix or keeps its own cooldown in the receiver. For input on its own clock, such as held keys, call `marauth.flood:Exempt("marauth.<name>")`, which skips the cooldown but still counts against the budget.
- The guard never reads the payload. Check type, range, length, distance and permission in every handler. A client value is a request, not a fact.

## Persistence

impulse creates its tables in `GM:DatabaseConnected` under hard-coded `impulse_*` names. Marauth declares tables and builds the names from a prefix.

```lua
marauth.database.tables.myschema_stash = {
    key = "myschema_stash",
    primaryKey = "id",
    columns = {
        { "id", "INT NOT NULL AUTO_INCREMENT" },
        { "characterID", "INT UNSIGNED" },
        { "data", "TEXT" },
    },
}
```

```lua
local query = marauth.mysql:Select(marauth.database:Table("characters"))
query:Select("data")
query:Where("id", characterID)
query:Callback(function(result, status)
    if ( status == false ) then return end
end)
query:Execute()
```

- `marauth.database:Table(key)` adds the schema prefix. Do not hard-code `impulse_` names.
- `DatabaseConnected` becomes `OnDatabaseTablesReady` for boot-time reads.
- `impulse.Data.Write` and `Read` become a schema table, or JSON through `marauth.util:WriteJSON` and `ReadJSON`. The per-map door file becomes `marauth.util:BuildDataPath(key, {scope = "map"})`.
- `marauth.database:Batch` writes atomically and `Defer` buffers a write for the tick.
- The `data` blob on `impulse_players` has no counterpart. Move each field to a character stored sync var or a schema table.

## Hooks

| impulse hook | Marauth hook | Notes |
| --- | --- | --- |
| `PlayerInitialSpawn` | `PlayerReady` | impulse loads data here. Marauth sends the ready signal once the client is up. |
| `PostSetupPlayer` | `OnCharacterLoaded(client, character)` | Character is active. Do setup here. |
| `PlayerLoadout` | `OnCharacterLoadout(client, character)` | Starting weapons and items. |
| `OnPlayerChangedTeam` | `OnCharacterFactionChanged(character, factionIndex, prevFactionIndex)` | Faction changed. |
| `PlayerChangeClass` | `OnCharacterClassChanged(character, classIndex, prevClassIndex)` | Class changed. |
| `CanPlayerChangeTeam` | `CanPlayerBecomeClass(client, character, faction, class)` | Veto for class changes. Check `CharacterFactionTransition` before you use it to veto faction switches. |
| `PlayerSay` | `CanPlayerSendMessage(speaker, uniqueID, text, data)` | Chat veto. |
| `ChatClassMessageSend` | `PlayerMessageSend(speaker, uniqueID, rawText, text, receivers, data)` | Runs before the send. |
| `PlayerPickupItem` | `OnItemPickedUp(client, definition, rowCount, extras, entity)` | Pickup. |
| `PlayerDropItem` | `OnItemDropped(owner, definition, count)` | Drop. |
| `PlayerCanEquipItem` | `CanPlayerEquipItem(client, definition, rowID, slotKey, miscIndex)` | Equip veto. |
| `CanUseInventory` | `CanPlayerPerformItemAction(client, item, actionName)` | Per action. There is no blanket inventory gate. |
| `PlayerGetXP` | `OnSkillXPChanged(character, skillID, xp, previous)` | Skill XP. |
| `PlayerRPNameChanged` | `OnCharacterRenamed(character, name, previous, actor)` | Rename. |
| `PlayerShouldGetHungry` | `CanChangeCharacterNeed(character, id, delta)` | Needs veto. |
| `OnSchemaLoaded` | `OnSchemaLoaded` | Same name. |
| `playerCanUnlockLock` | none | Doors are not part of Marauth. |
| `PlayerLegsBroken`, `OnAchievementAchieved` | none | Build as addons. |
| `CreateSyncVars`, `DefineSettings` | none | Marauth sync vars need no registration. Call `marauth.option:Add` at load. |

Schema hooks are `function SCHEMA:Name(...)` in `src/hooks/`. impulse plugin hooks are `function PLUGIN:Name(...)` with `self` set to nil. Marauth's `ADDON:Name(...)` receives the real `self`.

## UI

- **F1 tabs.** impulse's main menu tabs become buttons from a `CreateTabButtons(buttons)` hook. Each button sets `title`, `description`, `glyph` and `panel`. See [UI and HUD](../06-ui-and-hud.md).
- **Team picker (F4).** Factions and classes are picked through the character flow, and the class picker asks `CanPlayerBecomeClass` before it commits. Build new screens with the menu kit (`marauth.kit`).
- **Fonts and colors.** Use `marauth.fonts:Create` and your own `MARAUTH_COLOR_*` constants. The framework's colors are in `src/ui/sh_colors.lua`.
- **HUD.** Use `marauth.hud:RegisterLayer(id, def)` when you want a shader, and `GM:HUDPaint` otherwise.

## Systems to rebuild or replace

- **Ops reports** (`/report`, `/rc`, `/rcl`, `/rgoto`, `/rmsg`): support tickets, `marauth.admin.tickets`.
- **Kick, ban and warn**: the moderation commands, with `marauth.ban` and `marauth.admin.moderation`.
- **Staff logs** (`impulse.Ops.NewLog`, Slack and Discord webhooks): `marauth.admin.logs`, with `marauth.admin.logs:RegisterType` for each event type.
- **Duty, physgun, observer, ESP and roster**: `marauth.admin.duty`, `marauth.admin.physgun`, `marauth.admin.observer`, `marauth.admin.esp` and `marauth.admin.access`.
- **Teleports** (`/goto`, `/bring`): the `goto` and `bring` commands. `/return` and `/zgoto` need your own code or the zones addon.
- **AutoMod and anti-cheat**: `marauth.anticheat` covers part of it. AutoMod's bans depended on GExtension or VyHub, which Marauth does not use.
- **Event manager**: check `marauth.director` before you build one.
- **Doors and door groups**: build as an addon. `ENTITY:IsDoor` and `ENTITY:IsLocked` are read helpers.
- **Buyables and vendors**: `marauth.marketing` for player listings. Vendor NPCs need an addon.
- **Crafting benches and mixtures**: `marauth.crafting:RegisterWorkbench` and `marauth.crafting:NewRecipe()`, with `RECIPE:CanCraft(client)`.
- **Arrest and jail**: the frisk and drag addons for restraint, and the `IsPlayerRestrained` hook. Build jail as an addon.
- **Hunger**: `marauth.needs`. **Loot cabinets**: `marauth.lootable`. **Zones**: the zones addon.
- **Groups**: the groups addon. **Cosmetics**: `marauth.appearance` and `marauth.pac`.
- **ATM and bank**: per-character currency and `marauth.currency:Transfer`.
- **Achievements, refunds, signals, AFK, relationships, family sharing**: build as addons, or use the platform.

## Checklist

1. Copy `marauth-skeleton`, rename it, and set `MARAUTH_CONFIG_DATABASE.prefix` in `init.lua`.
2. Map each impulse team to a `FACTION` file, and each class to a `CLASS` with `CLASS.faction`. Decide where each rank goes.
3. Set `MARAUTH_CONFIG_DEFAULT_FACTION`. Set `FACTION.privilege` on donator factions and grant those privileges to usergroups.
4. Rewrite each `RegisterItem` as an `ITEM` with `id`. Replace `Weight` with `width` and `height`. Return `false` from `OnUse` when it does not apply.
5. Split each `impulse_players` field into a character stored sync var, a schema table row, or currency. Replace each `SYNC_*` call using the table in Characters and money.
6. Rewrite each command with `marauth.command:Add` and its `arguments`. Rewrite each chat class with `marauth.chat:Add`, and move ranges into `hearDistance`.
7. Move `impulse.Config.*` into `MARAUTH_CONFIG_*` globals, and server secrets into `config/sv_general.lua`.
8. Register each message string with `util.AddNetworkString` on the server. Replace every `netstream.Hook` with `net.Receive`. Replace each `netstream.Start` sent from the server with `net.Start` and `net.Send`, and each one sent from a client with `net.Start` and `net.SendToServer`. Check type, range, length, distance and permission in every handler.
9. Replace every `impulse_*` table name with `marauth.database:Table(...)`, and declare your own tables in `marauth.database.tables`.
10. Map ops commands to the admin addon's commands and sections. Build the rest as addons under `gamemode/addons/`.
11. Replace `MsgC` and `print` with `marauth.util:Print*`. Rebuild the UI last, with the menu kit and `marauth.fonts`.
12. Test with two characters on one account. Money, inventory, faction and skills must stay with the character you switch away from.
