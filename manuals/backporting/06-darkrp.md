# From DarkRP

DarkRP is a job-based roleplay gamemode, not a framework. It derives from Sandbox (`DeriveGamemode("sandbox")`, `gamemode/init.lua:7`), loads its own modules, and gives each player one RP name, one job at a time and one wallet. Marauth is further from DarkRP than the other guides here, because Marauth has characters. The question changes from "what job is this player" to "which faction and class is this character". Most DarkRP features become a schema plus addons, and several (doors, arrest, laws, lockdown) have no framework equivalent.

## At a glance

| DarkRP | Marauth |
| --- | --- |
| `GM.Config.*` (`gamemode/config/config.lua`) | `MARAUTH_CONFIG_*` globals in `src/config/` |
| `DarkRP.createJob` | `FACTION` plus `CLASS` files in `src/factions/` and `src/classes/` |
| `TEAM_*` globals | `FACTION_*` and `CLASS_*`, set from `.index` |
| `GAMEMODE.DefaultTeam` | `MARAUTH_CONFIG_DEFAULT_FACTION` |
| `DarkRP.createEntity`, `createShipment` | `ITEM` files in `src/items/`, plus an addon for any shop |
| `DarkRP.createAmmoType`, `createFood` | `ITEM` with base `base_ammo` or `base_food` |
| DarkRPVars (`setDarkRPVar`, `getDarkRPVar`) | Sync vars: `ENTITY:SetSyncVar`, `SetLocalSyncVar`, `GetSyncVar` |
| `ply:addMoney`, `ply:canAfford` | `CHARACTER:GiveCurrency`, `TakeCurrency`, `HasCurrency` |
| `DarkRP.payPlayer` | `marauth.currency:Transfer` |
| `DarkRP.defineChatCommand` | `marauth.command:Add` |
| `DarkRP.definePrivilegedChatCommand` | `marauth.command:Add` with `privilege` |
| `DarkRP.talkToRange`, `talkToPerson` | `marauth.chat:Add` classes, `marauth.chat:Send` |
| `DarkRP.notify` | `PLAYER:Notify` |
| `DarkRP.getPhrase` | None. Strings are plain English |
| `darkrpmodification/lua/darkrp_modules/` | `gamemode/addons/<name>/` |
| `darkrpmodification/lua/darkrp_customthings/` | `src/factions/`, `src/classes/`, `src/items/` |
| `darkrpmodification/lua/darkrp_config/` | `src/config/` |
| `darkrpmodification/lua/darkrp_language/` | None |
| `MySQLite.query`, `begin`, `commit` | `marauth.mysql` builders, `marauth.database:Batch` |
| `darkrp_player` table | `characters` table plus `currency_<type>` stored sync vars |
| `util.AddNetworkString`, `net.Start` | Same stock calls. Register each string once on the server, before its first `net.Start`. |
| `DarkRP.log` | `marauth.util:Print*` |
| `ply:IsAdmin()`, `IsSuperAdmin()` | `client:IsAdmin()`, `client:IsSuperAdmin()` (tier-aware) |
| CAMI calls | `client:HasPrivilege(id)` |
| `HUDShouldDraw` | `GM:HUDShouldDraw(name)` (client) |
| F4 tabs (`DarkRP.addF4MenuTab`) | `CreateTabButtons` hook (F1) |
| `surface.CreateFont` (`DarkRPHUD1`) | `marauth.fonts:Create("marauth.<context>.<style>", ...)` |
| Team colour | `FACTION.color`; `MARAUTH_COLOR_*` for UI |

## Layout

DarkRP keeps core code in `gamemode/` and asks server owners to customise it from the DarkRPMod addon. A Marauth schema keeps everything in its own gamemode folder.

```text
DarkRP (gamemode)                       Marauth schema
  gamemode/config/config.lua              gamemode/src/config/sh_general.lua
  gamemode/modules/<name>/sh_*.lua        gamemode/addons/<name>/shared/
  gamemode/modules/<name>/sv_*.lua        gamemode/addons/<name>/server/
  gamemode/modules/<name>/cl_*.lua        gamemode/addons/<name>/client/
  entities/entities/, entities/weapons/   gamemode/addons/<name>/entities/

darkrpmodification (addon)              Marauth schema
  darkrp_customthings/jobs.lua            src/factions/ and src/classes/
  darkrp_customthings/shipments.lua       src/items/, or an addon for a shop
  darkrp_customthings/entities.lua        an addon with its own entities
  darkrp_customthings/ammo.lua, food.lua  src/items/ with base_ammo, base_food
  darkrp_customthings/categories.lua      ITEM.category ids
  darkrp_customthings/agendas.lua, groupchats.lua, doorgroups.lua,
  darkrp_customthings/demotegroups.lua    addons (no framework equivalent)
  darkrp_config/settings.lua              src/config/
  darkrp_config/disabled_defaults.lua     delete; Marauth ships no default jobs
  darkrp_modules/<name>/                  gamemode/addons/<name>/
  darkrp_language/                        none
```

Realm works differently. DarkRP uses `sh_`, `sv_` and `cl_` prefixes in each module folder. Inside a Marauth addon the `shared/`, `server/` and `client/` folders decide the realm, and filename prefixes apply only outside addons. See [Addons and File Loading](../03-addons-and-file-loading.md).

## Jobs

DarkRP puts a job on a player. Marauth splits that job in two. A **faction** is the group a character belongs to, such as Citizen or Civil Protection. A **class** is a role inside that faction, such as Unemployed or Medic. A character has one faction and at most one class.

A DarkRP job is one table (`gamemode/config/jobrelated.lua:8`):

```lua
TEAM_CITIZEN = DarkRP.createJob("Citizen", {
    color = Color(20, 150, 20, 255),
    model = {"models/player/Group01/Male_01.mdl"},
    description = [[The most basic level of society.]],
    weapons = {},
    command = "citizen",
    max = 0,
    salary = GAMEMODE.Config.normalsalary,
    admin = 0,
    vote = false,
    hasLicense = false,
    candemote = false,
    category = "Citizens",
})
```

The same definition in Marauth is a faction file and a class file. The framework sets `.index` on each, and you copy it into a global:

```lua
-- gamemode/src/factions/sh_citizen.lua
FACTION.name = "Citizen"
FACTION.description = "The most basic level of society."
FACTION.color = Color(20, 150, 20, 255)
FACTION.abbreviation = "CIT"
FACTION.models = {
    "models/player/Group01/Male_01.mdl",
}
FACTION.issuedItems = {
    example_water = 1,
}

FACTION_CITIZEN = FACTION.index
```

```lua
-- gamemode/src/classes/sh_citizen_unemployed.lua
CLASS.name = "Unemployed"
CLASS.description = "A citizen with no role in city life."
CLASS.faction = FACTION_CITIZEN
CLASS.sortOrder = 1

CLASS_CITIZEN_UNEMPLOYED = CLASS.index
```

Field notes:

- `model` becomes `FACTION.models`. A `{ male = {...}, female = {...} }` pool is also accepted.
- `weapons` becomes `FACTION.issuedItems` or `CLASS.issuedItems`, a `{ class = count }` table. Marauth issues items. A weapon is an item with `equipSlot = "primary"` (see Items).
- `max` becomes `FACTION.max` or `CLASS.max`. `FACTION.max` takes a count or a fraction.
- `command` has no equivalent. Switch with `character:JoinFaction`, `JoinClass` or `JoinFactionAndClass`, and add a command if players need one.
- `salary` has no equivalent. There is no timed payroll (see Systems).
- `vote` and `hasLicense` become `CLASS.quizID` and `whitelistId` (on the class or faction).
- `candemote` and `NeedToChangeFrom` have no equivalent.
- `customCheck` has no class-level veto. For a faction change, `CharacterFactionTransition(character, targetIndex, prevIndex, perform)` runs first. For a class change, check your rule before `character:JoinClass`. For creation, `CanCreateCharacterInFaction(client, index)` gates the faction.
- `admin` becomes a privilege checked with `client:HasPrivilege(id)`, not a number on the job.
- `PlayerSpawn`, `PlayerLoadout`, `PlayerSetModel` and `PlayerSelectSpawn` become hooks. Per-character work goes in `OnCharacterSpawn` and `OnCharacterLoadout(client, character)`.
- `GAMEMODE.DefaultTeam` becomes `MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN` in `src/config/sh_general.lua`.

| DarkRP | Marauth |
| --- | --- |
| `OnPlayerChangedTeam(ply, before, after)` | `OnCharacterFactionChanged(character, factionIndex, prevFactionIndex)` and `OnCharacterClassChanged(character, classIndex, prevClassIndex)` |
| `ply:changeTeam(t, force)` | `character:JoinFaction(value)`, `JoinClass(value)`, `JoinFactionAndClass(f, c)` |

## Items

DarkRP has three kinds of purchase: shipments (crates of guns), buyable entities (printers, drug labs) and ammo or food from the F4 menu. Marauth has one kind of thing, the **item**, which is a row in an inventory that can be carried, worn, equipped, used, dropped or stored. A shop is an addon that sells items.

A DarkRP shipment (`gamemode/config/addentities.lua:1`):

```lua
DarkRP.createShipment("Desert eagle", {
    model = "models/weapons/w_pist_deagle.mdl",
    entity = "weapon_deagle2",
    price = 215,
    amount = 10,
    separate = true,
    pricesep = 215,
    noship = true,
    allowed = {TEAM_GUN},
    category = "Pistols",
})
```

The Marauth equivalent is an item file. This one uses `base_food`, which adds the `hunger`, `thirst`, `energy` and `health` fields and a Use action:

```lua
-- gamemode/src/items/sh_example_water.lua
ITEM.name = "Water Bottle"
ITEM.description = "A sealed bottle of water."
ITEM.model = "models/props_junk/PopCan01a.mdl"
ITEM.base = "base_food"
ITEM.stackable = true
ITEM.maxStack = 5
ITEM.thirst = 25

function ITEM:OnUse(client, entry, rowID)
    client:Notify("You drink the water.", MARAUTH_TYPE_NOTICE, 4)
end
```

- A shipment has no counterpart. Sell single items. A crate, if you need one, is an item.
- `separate`, `pricesep` and `allowed` are shop rules. Move them into your shop addon, which checks the buyer's faction or class.
- A purchased weapon: give the SWEP in `OnItemEquipped(inventory, definition, rowID, slotKey, miscIndex)` and remove it in `OnItemUnequipped`. Get the player with `inventory:GetOwner()`.
- `DarkRP.createAmmoType` becomes an item with `base_ammo` (`ammoType`, `ammoAmount`).
- `droppocketdeath` maps to the item field `dropOnDeath`. Money on death is a currency drop you build in your own `PlayerDeath` override.
- `DarkRP.createEntity` (printers, drug labs, microwaves) has no framework counterpart. Build those as addons with their own entities.
- `removeclassitems` has no default. Handle it in the faction or class change hooks.
- Drop and pickup vetoes: `CanPlayerDropItem(client, definition, rowID)` and `CanPlayerPickUpItem(client, entity)` replace `canDropWeapon` and `PlayerCanPickupWeapon`.

## Characters and money

DarkRP keeps money, salary and RP name on the player, in `darkrp_player` keyed by SteamID64. Marauth keeps them on the character. Money is a **currency** with a type, not a plain number.

```lua
-- DarkRP
if ( ply:canAfford(50) ) then
    DarkRP.payPlayer(ply, target, 50)
end
```

```lua
-- Marauth
if ( character:HasCurrency(50) ) then
    marauth.currency:Transfer(character, targetCharacter, 50)
end
```

| DarkRP | Marauth |
| --- | --- |
| `ply:getDarkRPVar("money")` | `character:GetCurrency()` (default type) |
| `ply:addMoney(n)` | `character:GiveCurrency(n, "default", reason)` |
| `ply:addMoney(-n)` | `character:TakeCurrency(n, "default", reason)` (floored at 0) |
| `DarkRP.payPlayer` | `marauth.currency:Transfer(sender, recipient, amount, callback?)`, atomic |
| `DarkRP.createMoneyBag(pos, n)` | `marauth.currency:Spawn(amount, pos, currencyClass, angs)` |
| `GM:playerWalletChanged` | `OnCharacterCurrencyChanged(character, currencyType, value, previous, reason)` |

Salary has no counterpart. Build a payroll addon with `client:CreateTimer` (player timers are namespaced by SteamID64) that calls `character:GiveCurrency`. Progression awards (`marauth.progression:GiveFactionXP`) are a different system.

DarkRP's `rpname` is one name per account. Marauth's name is per character: `character:SetName(name, actor)` fires `OnCharacterRenamed`, and `CanUseCharacterName(client, name)` is the name gate. DarkRP's licence and jail DarkRPVars have no framework equivalent. Licences are whitelists (`whitelistId`, `marauth.whitelist:Grant`).

## Inventory

Use the shortcuts. Each returns `(bSuccess, value, code)`.

```lua
-- Marauth
local bSuccess, rowIDs, code = client:GiveItem("example_water", 2)
if ( !bSuccess ) then
    client:Notify("No room: " .. tostring(code), MARAUTH_TYPE_NOTICE, 4)
end

client:TakeItem("example_water", 1)
```

Codes you may see: `NO_INVENTORY`, `UNKNOWN_CLASS`, `NO_SPACE`, `NOT_ENOUGH`, `BUSY`, `BLOCKED`. There is no `WRONG_KIND`. DarkRP's `ply:Give` and `StripWeapon` have no direct equivalent; a weapon is an item (see Items).

## Commands

DarkRP commands take a raw string. Marauth commands are registered once with typed arguments.

```lua
-- DarkRP
local function SetRPName(ply, args)
    if ( args == "" ) then
        DarkRP.notify(ply, 1, 4, DarkRP.getPhrase("invalid_x", DarkRP.getPhrase("arguments"), ""))
        return ""
    end

    ply:setRPName(args)
    return ""
end
DarkRP.definePrivilegedChatCommand("forcerpname", "DarkRP_AdminCommands", SetRPName)
```

```lua
-- Marauth
marauth.command:Add("setname", {
    displayName = "Set Name",
    description = "Rename a character.",
    category = "Admin",
    privilege = "myschema.command.setname",
    arguments = {
        { name = "target", type = MARAUTH_TYPE.character },
        { name = "name", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, name)
        target:SetName(name, caller)
    end,
})
```

Argument types are `MARAUTH_TYPE.player`, `character`, `number`, `text`, `string` and `bool`. The framework checks each argument before `OnRun`. Register the privilege with `marauth.usergroup:RegisterPrivilege`. `bAdminOnly` is the simple gate, and `CanRun(caller, ...)` is a veto after the privilege check.

| DarkRP | Marauth |
| --- | --- |
| `defineChatCommand(cmd, fn)` | `marauth.command:Add(cmd, { OnRun = fn })` |
| `definePrivilegedChatCommand(cmd, priv, fn)` | `marauth.command:Add(cmd, { privilege = priv, OnRun = fn })` |
| `condition = fn` | `CanRun(caller, ...)` |
| `declareChatCommand{ delay = 1.5 }` | No built-in delay. Use your own check |

## Chat

DarkRP chat prefixes (`/w`, `/y`, `/me`, `/ooc`) each return text and a say function. Marauth models each one as a **chat class** with its own range, colour, font and formatting.

```lua
-- DarkRP
local function Whisper(ply, args)
    local DoSay = function(text)
        DarkRP.talkToRange(ply, "(Whisper) " .. ply:Nick(), text, GAMEMODE.Config.whisperDistance)
    end
    return args, DoSay
end
DarkRP.defineChatCommand("w", Whisper, 1.5)
```

```lua
-- Marauth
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

Default classes cover most DarkRP speech: `ic` (local say, `hearDistance = 400`), `ooc`, `looc`, `me`, `it`, `yell`, `whisper`, `event`, `ac` and `roll`. `GM.Config.talkDistance` and the other distance keys become `hearDistance` on each class. `marauth.chat:Send(speaker, uniqueID, text, data?, receivers?)` replaces `talkToPerson` when you pass a receiver list. Radio is an addon in the framework (`addons/radio`).

`/advert` does not exist in Marauth. `/pm` and `/g` (group chat) are not default classes: build them as addons, using `receivers` for private lines.

## Config and options

DarkRP reads `GM.Config`, overridden by `darkrp_config/settings.lua`. Marauth reads `MARAUTH_CONFIG_*` globals. There is no `marauth.config` table.

```lua
-- gamemode/src/config/sh_general.lua
MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN
MARAUTH_CONFIG_WHITELIST_ENABLED = true
MARAUTH_CONFIG_CHARACTER_LIMIT = 3
```

| DarkRP `GM.Config` | Marauth |
| --- | --- |
| `normalsalary`, `paydelay`, `changejobtime`, `doorcost`, `maxdoors` | No counterpart. Keep them in your addon's own config table |
| `license` | Whitelists (`MARAUTH_CONFIG_WHITELIST_ENABLED`) |
| `talkDistance`, `whisperDistance`, `yellDistance`, `meDistance` | `hearDistance` on each chat class |
| `enforceplayermodel` | The faction `models` pool |

Server-only values go in `src/config/sv_general.lua`. Map-specific overrides go in `src/config/maps/<map>.lua`. Player-changed settings use `marauth.option:Add(optionID, type, default, data)`, which DarkRP has no equivalent for.

## Networking

DarkRPVars become sync vars for state. `net` messages stay stock `net`: register each string once on the server with `util.AddNetworkString`, then send with `net.Start`.

```lua
-- DarkRP
ply:setDarkRPVar("agenda", "Hold the line.")
ply:setSelfDarkRPVar("salary", 45)
```

```lua
-- Marauth
client:SetSyncVar("agenda", "Hold the line.", MARAUTH_SYNC_TYPE_ALL)
client:SetLocalSyncVar("salary", 45)
```

`MARAUTH_SYNC_TYPE_*` picks the recipients (`ALL`, `PAS`, `PVS`, `RECIPIENTS`, `RECIPIENTS_OMIT`). `SetLocalSyncVar` sends to the owner only, which is `setSelfDarkRPVar`. No registration is needed. A value that must survive a restart goes through `SetStoredSyncVar` on the character. DarkRPVarChanged becomes `EntitySyncVarChanged` and `CharacterStoredSyncVarChanged`.

```lua
-- Server: register the string in the strings file of the feature that owns it
util.AddNetworkString("myschema.drink")

-- Server: the receiver, which validates the payload
net.Receive("myschema.drink", function(len, client)
    local itemClass = net.ReadString()
    if ( itemClass == "" or #itemClass > 64 ) then return end
    if ( !client:HasItem(itemClass) ) then return end

    client:TakeItem(itemClass, 1)
end)

-- Client
net.Start("myschema.drink")
    net.WriteString("water")
net.SendToServer()
```

The handler checks that the player holds the item before it takes one. A handler that acts on another player or a world entity must also check distance and, for staff actions, `client:HasPrivilege(id)`.

Only names that start with `marauth.` get the flood guard's cooldown and budget. `myschema.drink` has no such prefix, so it is unthrottled. Either give the string the `marauth.` prefix, or keep your own cooldown in the receiver.

## Persistence

DarkRP writes SQL through `MySQLite`, which queues and transacts. Marauth writes through `marauth.mysql` (the query builder) and `marauth.database` (table definitions, batches and deferred writes).

```lua
-- DarkRP
MySQLite.query(
    "UPDATE darkrp_player SET wallet = " .. tostring(amount) .. " WHERE uid = " .. ply:SteamID64(),
    function() end,
    function(err) print(err) end
)
```

```lua
-- Marauth
local query = marauth.mysql:Update(marauth.database:Table("characters"))
query:Update("data", marauth.util:EncodeJSON(data))
query:Where("id", character.id)
query:Callback(function(result, status)
    if ( status == false ) then
        marauth.util:PrintError("Failed to update character " .. tostring(character.id) .. ": " .. tostring(result))
    end
end)
query:Execute()
```

Table names come from `marauth.database:Table(key)`, which applies your schema prefix. Never hardcode `darkrp_player`. Your own tables go in `marauth.database.tables.<key>`. The framework's `marauth.mysql` page is not in the API folder yet, so use [Database](../../libraries/marauth/database.md) for the table API.

| DarkRP | Marauth |
| --- | --- |
| `MySQLite.begin` / `queueQuery` / `commit` | `marauth.database:Batch(statements, callback)` |
| Fire-and-forget writes | `marauth.database:Defer(sqlText, parameters)` |
| `darkrp_player` row | `characters` row, `data` JSON, `currency_<type>` stored sync vars |
| JSON files | `marauth.util:WriteJSON`, `ReadJSON`, `BuildDataPath` |

Keep a column only when you query or index on it. Put the rest in the character's `data` JSON.

## Hooks

Only hooks confirmed in the framework are listed. "None" means no counterpart.

| DarkRP hook | Marauth hook | Notes |
| --- | --- | --- |
| `OnPlayerChangedTeam` | `OnCharacterFactionChanged`, `OnCharacterClassChanged` | Split |
| `playerCanChangeTeam` | `CharacterFactionTransition` | Faction only |
| `PlayerSpawn` | `PlayerSpawn`, `OnCharacterSpawn` | Use the character hook for character work |
| `PlayerLoadout` | `PlayerLoadout`, `OnCharacterLoadout` | Same split |
| `PlayerSelectSpawn` | `PlayerSelectSpawn` | Spawn picking is a service |
| `canDropWeapon` | `CanPlayerDropItem` | For items |
| `onPlayerChangedName` | `OnCharacterRenamed` | Per character |
| `playerWalletChanged` | `OnCharacterCurrencyChanged` | Per currency type |
| `onChatCommand` | `PostPlayerRunCommand` | Command result |
| `canChatCommand` | `CanPlayerRunCommand` | Command gate |
| `PlayerCanSeePlayersChat` | `CanPlayerReceiveMessage` | Receiver filter |
| `PostPlayerSay` | `PostPlayerSay` | Different arguments |
| `DarkRPVarChanged` | `EntitySyncVarChanged`, `CharacterStoredSyncVarChanged` | Network and stored values |
| `hungerUpdate` | `OnNeedChanged` | Needs system |
| `HUDShouldDraw` | `GM:HUDShouldDraw(name)` (client) | Engine HUD |
| `F4MenuTabs` | `CreateTabButtons` (client) | F1 tabs |
| `DarkRPFinishedLoading` | `OnSchemaLoaded` | Schema loaded |
| `DatabaseInitialized` | `OnDatabaseTablesReady` | Boot-time reads |
| `playerGetSalary`, `playerArrested`, `canBuyShipment`, `onKeysLocked`, `canVote` | None | Build as addons |

## UI

DarkRP's F4 menu is a property sheet of jobs, entities, shipments and guns. Marauth's F1 menu is built from tab buttons. Job selection has no direct equivalent: factions are picked at character creation, and class changes need your own menu.

```lua
hook.Add("CreateTabButtons", "myschema.tab.buttons", function(buttons)
    buttons[#buttons + 1] = {
        title = "Shop",
        description = "Buy supplies.",
        glyph = "coins",
        panel = "myschema.tab.shop",
    }
end)
```

Build panels with `marauth.kit` and the components in `src/ui/`. Read [UI and HUD](../06-ui-and-hud.md) before you rebuild a DarkRP panel.

DarkRP fonts (`DarkRPHUD1`, `Trebuchet24`) become `marauth.fonts:Create("marauth.<context>.<style>", "<font name>", size)`. Use `MARAUTH_COLOR_*`. A team colour becomes `FACTION.color`. HUD elements go on `marauth.hud:RegisterLayer(id, { event, shader, order })`. The framework has a scoreboard service (`src/services/scoreboard/cl_ui.lua`) whose API this manual does not cover.

## Systems to rebuild or replace

- **Jobs, pay and team bans**: faction and class switching is in the framework. Job cooldowns, demotion and team bans are an addon.
- **Shops and shipments**: a shop addon that sells items. `marauth.marketing` is player-to-player listings, not a vendor.
- **Printers, drug labs, gun labs, microwaves, tip jars**: addons with their own entities. `marauth.crafting` is not a drop-in replacement.
- **Payday**: addon using `CreateTimer` and `GiveCurrency`.
- **Cheques**: addon. Physical money uses `marauth.currency:Spawn`.
- **Doors, ownership, locks**: addon. The framework has only `ENTITY:IsLocked`, `IsDoor` and `GetDoorPartner`.
- **Arrest, jail, wanted, warrants**: addon, with flags in stored sync vars or addon tables.
- **Laws, lockdown, agendas, group chats, demote groups**: addons. Agenda text can be a sync var; group speech can be a chat class with `receivers`.
- **Lottery, votes, hitmen, events**: addons. The quiz system (`CanQuizStart`, `CLASS.quizID`) gates classes, not votes.
- **Hunger**: needs (`OnNeedChanged`). DarkRP's `hungermod` ships disabled.
- **Props and prop protection**: none in the framework (no FPP equivalent found). Build it or drop it.
- **Localisation**: none.
- **CAMI and FAdmin**: marauth mirrors CAMI when `MARAUTH_CONFIG_USERGROUP_PROVIDE_CAMI` is on (default `true`). Port CAMI checks to `HasPrivilege`.
- **AFK, sleep, chat sounds**: not in the framework. Build them as addons if you need them.

## Checklist

1. Start from `marauth-skeleton`. Set `DeriveGamemode("marauth")` and `MARAUTH_CONFIG_DATABASE.prefix`.
2. Split each DarkRP job into a faction file and a class file. Copy `.index` into `FACTION_*` and `CLASS_*`. Set `MARAUTH_CONFIG_DEFAULT_FACTION`.
3. Port each shipment, entity, ammo and food entry to an `ITEM` file. Use `base_food` and `base_ammo` where they fit.
4. Replace each `darkrpmodification` folder with a schema folder or an addon. Delete `disabled_defaults.lua`.
5. Replace DarkRPVars with sync vars. Move anything persistent to `SetStoredSyncVar`.
6. Replace money with currency. Rebuild salary with a payroll addon.
7. Port each `defineChatCommand` to `marauth.command:Add` with `privilege`. Port chat prefixes to chat classes.
8. Replace `MySQLite` calls with `marauth.mysql` builders and `darkrp_player` with the `characters` table.
9. Rebuild doors, arrest, laws, lockdown, agendas, group chats and demotion as addons, one folder each under `gamemode/addons/`.
10. Validate every `net.Receive` payload on the server. Check privileges with `HasPrivilege`.
11. Rebuild the F4 menu as F1 tab buttons, the HUD on `marauth.hud`, and fonts with `marauth.fonts`.
12. Test on a development server: each class change, each purchase, and each character save and reload.
