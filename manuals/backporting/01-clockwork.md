# From Clockwork

Clockwork is a roleplay framework by Cloud Sixteen, with `Clockwork.*` libraries for factions, classes, items, commands, chat, plugins and characters. Clockwork is no longer maintained, and it depended on CloudAuthX, a binary licensing module the code calls at boot. Port the data and the ideas, not the code. Marauth differs in two ways that matter most: schemas declare factions, classes and items as files the loader fills in, and gameplay lives in addons with realm folders. Permissions are privileges and whitelists, not letters in a string, and character data is a set of stored sync vars.

## At a glance

| Clockwork | Marauth |
| --- | --- |
| `Clockwork.*` libraries | `marauth.*` services, see the [API index](../../libraries/index.md) |
| `DeriveGamemode("clockwork")` | `DeriveGamemode("marauth")` |
| Plugin in `plugins/<name>/` with `plugin.ini` | Addon in `gamemode/addons/<name>/` with `boot.lua` |
| `Clockwork.kernel:IncludePrefixed` | `marauth.util:Include(path, realm)` |
| Realm from filename prefix | Realm from `shared/`, `server/`, `client/` inside an addon |
| `Clockwork.faction:New` ... `:Register()` | `FACTION.name = ...` in a file, `FACTION_X = FACTION.index` |
| `Clockwork.class:New` ... `:Register()` | `CLASS.name = ...`, `CLASS.faction = FACTION_X` |
| `Clockwork.item:New()`, `ITEM:Register()` | One file per item in `src/items/`, id from the filename |
| `ITEM:OnUse` returns `nil` or `false` | `ITEM:OnUse(client, entry, rowID)` |
| `player:GetCharacterData` / `SetCharacterData` | `CHARACTER:GetStoredSyncVar` / `SetStoredSyncVar` |
| `Clockwork.player:GiveCash`, `GetCash` | `CHARACTER:GiveCurrency`, `GetCurrency` |
| `Clockwork.attribute:Register`, `Clockwork.attributes:Progress` | Progression skills, `marauth.progression:GiveSkillXP` |
| `Clockwork.flag:Add`, `Clockwork.player:HasFlags` | `marauth.usergroup:RegisterPrivilege`, `PLAYER:HasPrivilege`, whitelists |
| `player:GiveItem` returns a boolean | `client:GiveItem(class, count, data)` returns `bSuccess, rowIDs, code` |
| `Clockwork.command:New` ... `COMMAND:Register()` | `marauth.command:Add(name, def)` |
| `Clockwork.chatBox:RegisterClass`, `AddInRadius` | `marauth.chat:Add(uniqueID, def)`, `marauth.chat:Send` |
| `Clockwork.config:Add(key, value, ...)` | `MARAUTH_CONFIG_*` globals in `gamemode/src/config/` |
| `Clockwork.setting:AddCheckBox` | `marauth.option:Add(id, type, default, data)` |
| `Clockwork.datastream:Hook` / `Start` | `net.Receive` / `net.Start`, with the string registered by `util.AddNetworkString` |
| `Clockwork.database:Select` / `Insert` / `Update` | `marauth.mysql`, tables from `marauth.database:Table(key)` |
| `Clockwork.kernel:SaveSchemaData` | `marauth.util:WriteJSON` / `ReadJSON` with `BuildDataPath` |
| `Clockwork.player:Notify(player, text, class, icon)` | `PLAYER:Notify(text, typeId, duration)` |
| `Clockwork.kernel:PrintLog` / `ServerLog` | `marauth.util:PrintWarning`, `PrintError`, `PrintDebug` |
| `Clockwork.MenuItems:Add` | Hook `CreateTabButtons(buttons)` |
| `Clockwork.fonts:Add(name, fontTable)` | `marauth.fonts:Create(name, font, size)` |
| `Clockwork.option:SetColor` in a theme | `MARAUTH_COLOR_*` constants |
| `Clockwork.bars:Add` (HUD bars) | `marauth.hud:RegisterLayer` (no bar registry) |

## Layout

A Clockwork schema keeps everything under `schema/` (`sh_schema.lua` includes the rest with `IncludePrefixed`), with `factions/`, `classes/`, `items/`, `commands/` and `attributes/` folders, and plugins under `plugins/<name>/plugin/`. A Marauth schema keeps factions, classes and items in `gamemode/src/` (items in `src/items/base/` load first), with `hooks/`, `config/` and `core/`. Plugins become addons under `gamemode/addons/<name>/`.

Realm works differently. Clockwork uses the filename prefix everywhere, and a file with no prefix is never sent to clients. Marauth uses the prefix only outside an addon. Inside an addon the prefix does not decide realm, so move each file into `shared/`, `server/` or `client/` instead.

## Factions and classes

### Clockwork

```lua
local FACTION = Clockwork.faction:New("Example Faction");
FACTION.isWhitelisted = false;
FACTION.models = {
	female = {"models/path/to/model.mdl"},
	male = {"models/path/to/model.mdl"}
};
FACTION_EXAMPLE = FACTION:Register();

local CLASS = Clockwork.class:New("Example Class");
CLASS.factions = {FACTION_EXAMPLE};
CLASS.isDefault = true;
CLASS_EXAMPLE = CLASS:Register();
```

### Marauth

The loader provides `FACTION` and `CLASS`. You assign fields and read back the index, one faction or class per file:

```lua
FACTION.name = "Example Faction"
FACTION.abbreviation = "EXAMPLE"
FACTION.whitelistId = "example"
FACTION.models = {
    Model("models/player/combine_super_soldier.mdl"),
}

FACTION_EXAMPLE = FACTION.index
```

```lua
CLASS.name = "Example Class"
CLASS.faction = FACTION_EXAMPLE
CLASS.sortOrder = 1

CLASS_EXAMPLE = CLASS.index
```

Field notes:
- In Clockwork, `Register` returns the name for a faction and the index for a class. In Marauth, both are read from `.index`.
- `isWhitelisted = true` becomes `whitelistId`, granted with `marauth.whitelist:Grant` ([whitelist](../../libraries/marauth/whitelist.md)).
- `isDefault` has no class-level counterpart. The starting faction is `MARAUTH_CONFIG_DEFAULT_FACTION`.
- `limit` becomes `FACTION.max`, a count or a fraction.

## Items

Clockwork items carry `weight`, `space`, `cost` and `business`. Marauth items carry a grid footprint and stacking. There is no weight, price or `access` field. Price is set when a listing is placed through [marketing](../../libraries/marauth/marketing.md).

### Clockwork

```lua
local ITEM = Clockwork.item:New();
ITEM.name = "Bandage";
ITEM.uniqueID = "bandage";
ITEM.model = "models/props_junk/popcan01a.mdl";
ITEM.weight = 1;

function ITEM:OnUse(player, itemEntity)
	player:SetHealth(math.min(player:Health() + 10, player:GetMaxHealth()));
end;

ITEM:Register();
```

### Marauth

The file `gamemode/src/items/sh_bandage.lua` creates the item `bandage` from its filename. There is no `New` or `Register` call:

```lua
ITEM.name = "Bandage"
ITEM.description = "A roll of cloth for small wounds."
ITEM.base = "base_consumable"
ITEM.model = "models/props_junk/popcan01a.mdl"
ITEM.stackable = true
ITEM.maxStack = 5

function ITEM:OnUse(client, entry, rowID)
    client:SetHealth(math.min(client:Health() + 10, client:GetMaxHealth()))
end
```

Field notes:
- A Marauth `OnUse` that returns nothing consumes the row. Return `false` to leave it unapplied. Set `ITEM.consumeOnUse = false` to keep the row after a successful use.
- `customFunctions` and `OnCustomFunction` become `ITEM.actions`, menu verbs with `OnCanRun` and `OnRun` (see [item](../../libraries/marauth/item.md)). Actions run in two halves, see [Item functions become actions](README.md#item-functions-become-actions).
- `ITEM.actionLength` makes the use timed through `marauth.interaction`.
- `width` and `height` set the footprint, default 1. A stackable item whose `maxStack` is under 5 is raised to 32.
- Per-definition data uses `ITEM:SetData`. Per-row data is passed to `GiveItem(class, count, data)` and changed with `marauth.item.row:UpdateData`.
- Lifecycle methods such as `OnEquip` and `OnPickup` do not exist. Use the item hooks in the table below.

## Characters and money

Clockwork keeps per-character values in a `data` table, read with `GetCharacterData` and written with `SetCharacterData`. The `SetCharacterData` definition is not in the Clockwork clone (its call sites exist, the body does not), so do not copy the pattern. Marauth has no variable registry. Any key is stored when you write it:

```lua
character:SetStoredSyncVar("starterPurse", true)
local starterPurse = character:GetStoredSyncVar("starterPurse", false)
```

Mark owner-only keys with `marauth.character:RegisterPrivateData(key, bPrefix)`. Clockwork's `networked` argument maps to the `syncType` argument.

### Clockwork

```lua
Clockwork.player:GiveCash(player, 25, "a reward");
local cash = player:GetCash();
```

### Marauth

```lua
character:GiveCurrency(25, "default", "a reward")
local balance = character:GetCurrency("default")
```

Field notes:
- `GetCash` returns 0 when Clockwork's `cash_enabled` is off. Marauth has no switch, so skip the currency calls in a schema without money.
- `"default"` is the built-in currency. Marauth has no function to register another type.

Attributes are numeric stats raised with `Clockwork.attributes:Progress`. Marauth uses progression skills instead. A skill is an experience bar keyed by an id your schema chooses (no registration call exists in source). Experience lives in `character.data` under the `MARAUTH_DATA_SKILL_PREFIX` ("skill.") key:

```lua
marauth.progression:GiveSkillXP(character, "scavenging", 10)
marauth.progression:ApplyBooster(character, "scavenging", 2, 600)
```

Map `maximum` to `MARAUTH_CONFIG_SKILL_MAX_LEVEL` (default 99). React to `OnSkillLevelUp` where Clockwork sent attribute messages.

Flags are one-letter permissions, with `s`, `a` and `o` reserved for tiers. Marauth splits them into privileges (what a usergroup may do, see [usergroup](../../libraries/marauth/usergroup.md)) and whitelists (who may play a faction or class, see [whitelist](../../libraries/marauth/whitelist.md)). Do not port letters. Register one privilege per action and check it:

```lua
marauth.usergroup:RegisterPrivilege("myschema.items.give", {
    name = "Give Items",
    category = MARAUTH_PRIV_CATEGORY_GENERAL,
    minAccess = "admin",
})

if ( !client:HasPrivilege("myschema.items.give") ) then return end
```

Clockwork's `Clockwork.player:IsAdmin` tested flag `o`. In Marauth use `client:IsAdmin()` and `client:IsSuperAdmin()`, which are tier-aware.

## Inventory

Clockwork's `GiveItem` returns `false` and a language key when the bag is full. Marauth returns a failure code in the third value.

### Clockwork

```lua
if ( !player:GiveItem(itemTable) ) then
	Clockwork.player:Notify(player, {"YourInventoryFull"});
end;
```

### Marauth

```lua
local bSuccess, rowIDs, code = client:GiveItem("bandage", 2)
if ( !bSuccess ) then
    client:Notify("No room: " .. tostring(code), MARAUTH_TYPE_NOTICE)
end

client:TakeItem("bandage", 1)
```

Codes that map to Clockwork cases: `NO_SPACE` (bag full), `UNKNOWN_CLASS`, `NO_INVENTORY`, `NOT_ENOUGH` (take), `BLOCKED` and `BUSY`. Check `HasItem`, `CountItem` or `HasSpaceFor(class, count)` first. Clockwork's `WRONG_KIND` does not exist in Marauth. A Clockwork storage container becomes a storage type, defined with `marauth.storage:RegisterType` ([storage](../../libraries/marauth/storage.md)).

## Commands

Clockwork commands check `access` letters inside `OnRun`. Marauth commands name a privilege and typed arguments, and the framework runs the check before the handler.

### Clockwork

```lua
local COMMAND = Clockwork.command:New("CharGiveItem");
COMMAND.access = "s";
COMMAND.arguments = 2;
COMMAND.alias = {"PlyGiveItem"};

function COMMAND:OnRun(player, arguments)
	if (Clockwork.player:HasFlags(player, "G")) then
		-- give the item
	end;
end;

COMMAND:Register();
```

### Marauth

```lua
marauth.command:Add("giveitem", {
    displayName = "Give Item",
    description = "Give an item to a character.",
    aliases = {"plygiveitem"},
    privilege = "myschema.items.give",
    arguments = {
        { name = "target", type = MARAUTH_TYPE.character },
        { name = "item", type = MARAUTH_TYPE.text },
        { name = "count", type = MARAUTH_TYPE.number, optional = true, default = 1, min = 1, max = 10, decimals = 0 },
    },
    OnRun = function(def, caller, target, item, count)
        local bSuccess, _, code = target:GiveItem(item, count)

        if ( !bSuccess ) then
            return "Could not give the item: " .. tostring(code)
        end
    end,
})
```

Field notes:
- Clockwork's `arguments` is a count. Marauth's is a typed table: `player`, `character`, `number`, `text`, `string` or `bool`.
- Marauth strips the `/` and `!` prefixes from aliases.
- Clockwork's death and ragdoll flags (`CMD_DEAD`, `CMD_RAGDOLLED`) have no field. Check `caller:IsRagdolled()` inside `CanRun`.
- A returned string is printed to the caller.

## Chat

Clockwork registers chat classes on the client and sends with `AddInRadius`. Marauth defines each class with `marauth.chat:Add` and sends with `marauth.chat:Send`. Marauth already ships `ic`, `ooc`, `looc`, `me`, `it`, `yell`, `whisper`, `event`, `ac` and `roll`, so tune those before you add a class.

### Clockwork

```lua
-- client: the callback receives the line info; its body is omitted (see cl_chatbox.lua:1132)
Clockwork.chatBox:RegisterDefaultClass("gossip", "ic", function(info) end);

-- server: radius in units
Clockwork.chatBox:AddInRadius(player, "gossip", text, player:GetPos(), 120);
```

### Marauth

```lua
marauth.chat:Add("gossip", {
    displayName  = "Gossip",
    prefix       = "/gossip",
    hearDistance = 120,
    color        = MARAUTH_COLOR_GRAY,
    font         = "marauth.chat.text",
    OnRun = function(this, speaker, text, data)
        return "<color=200,200,200>" .. speaker:GetDisplayName() .. " (quietly): " .. text
    end,
})

marauth.chat:Send(speaker, "gossip", text)
```

`hearDistance` uses the same units as Clockwork's radius. Clockwork's `talk_radius` is a config value, so set the range on each class. `OnRun` returns the line the listeners see. Clockwork voice commands map to the Voice Lines addon (`gamemode/addons/voices`), which plays recorded phrases from chat. For the voice service, see [voice](../../libraries/marauth/voice.md).

## Config and options

Clockwork stores settings with `Clockwork.config:Add(key, value, isShared, ...)` and reads them with `Get(key):Get()`. Marauth has no config service. Each setting is a `MARAUTH_CONFIG_*` global in `gamemode/src/config/`, and per-map overrides go in `config/maps/<map>.lua`:

```lua
-- gamemode/src/config/sh_general.lua
MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN
MARAUTH_CONFIG_WHITELIST_ENABLED = true
MARAUTH_CONFIG_CHAT_MESSAGE_MAX = 256
```

Clockwork's `Clockwork.setting` ConVar options map to `marauth.option:Add`, which takes a type and a default:

```lua
marauth.option:Add("ui.compactChat", "boolean", false, {
    category = "Interface",
    name = "Compact chat",
})
```

Theme colors and fonts (`Clockwork.option:SetColor`, `SetFont`) become your own globals in `src/core/` and the `MARAUTH_COLOR_*` constants. Marauth ships no language layer, so Clockwork's `CW_ENGLISH` strings become plain text.

## Networking

Clockwork's datastream has `Hook(name, callback)` on both realms and `Start` on each side. Marauth uses stock Garry's Mod `net` instead. Each message gets its own string. The server registers it once with `util.AddNetworkString`, in `gamemode/addons/<name>/server/network_strings.lua` for an addon. `net.Receive` reads the values in the order they were written. On the server the callback takes `(len, client)`, not `(client, ...)`.

The flood guard only checks names that start with `marauth.`. It lets each name through once per `MARAUTH_CONFIG_NET_COOLDOWN` (0.1 seconds by default), and each player may send `MARAUTH_CONFIG_NET_BUDGET` messages a second (120 by default). A `marauth.` name that a client sends on its own clock can skip the cooldown with `marauth.flood:Exempt(name)`. A schema string such as `myschema.say` is not checked at all. Name it `marauth.myschema.<action>` to get the guard, or keep the name and limit its rate in the receiver.

### Clockwork

```lua
-- client: send a chat line
Clockwork.datastream:Start("PlayerSay", text);
```

### Marauth

```lua
util.AddNetworkString("myschema.say")

net.Receive("myschema.say", function(len, client)
    local text = net.ReadString()

    if ( !marauth.util:IsValidPlayer(client) ) then return end
    if ( !isstring(text) or #text > MARAUTH_CONFIG_CHAT_MESSAGE_MAX ) then return end

    marauth.chat:HandleSay(client, text)
end)
```

The client sends the line with the same string:

```lua
net.Start("myschema.say")
    net.WriteString(text)
net.SendToServer()
```

Validate every payload on the server. Never assume the client sent what you expect. Check the type, the length, the range, the distance and the privilege each time. From the server, use `net.SendPVS(position)` or `net.SendPAS(position)` for messages only nearby players should get.

## Persistence

Clockwork's query builder is `Clockwork.database`, with table names from config. Marauth's builder is `marauth.mysql`, server only, with tables from `marauth.database:Table(key)`:

### Clockwork

```lua
local queryObj = Clockwork.database:Update(charactersTable);
	queryObj:SetValue("_Name", name);
	queryObj:AddWhere("_CharacterID = ?", characterID);
queryObj:Push();
```

### Marauth

```lua
local query = marauth.mysql:Update(marauth.database:Table("characters"))
query:Update("name", character.name)
query:Where("id", character.id)
query:Execute()
```

Declare your own table with `marauth.database.tables.<key>` before `GM:Initialize` runs. For data files, Clockwork's `SaveSchemaData` writes a serialised file. Marauth uses `marauth.util:BuildDataPath(key, { scope = "map" })` with `WriteJSON` and `ReadJSON`. Use a column only when you query or index by it, and keep the rest in the row's `data` JSON ([networking and persistence](../04-networking-and-persistence.md)).

## Hooks

Clockwork hooks mapped to their nearest Marauth hook. "none" means Marauth has no counterpart. Both sides veto by returning `false`.

| Clockwork hook | Marauth hook | Notes |
| --- | --- | --- |
| `ClockworkSchemaLoaded` | `OnSchemaLoaded` | Runs after factions, classes, items and addons load. |
| `ClockworkInitialized` | `OnDatabaseTablesReady` | Put boot-time database reads here. |
| `ClockworkAddSharedVars` | none | Sync vars need no registration. |
| `PlayerCharacterLoaded` | `OnCharacterLoaded(client, character)` | Server. |
| `PlayerCharacterCreated` | `OnCharacterCreated(client, character)` | Server. |
| `PlayerCanCreateCharacter` | `CanPlayerCreateCharacter(client, createData)` | Argument is the create payload. |
| `PlayerCanUseCharacter` | `CanPlayerUseCharacter(client, character)` | Return `false` to refuse. |
| `PlayerCanSwitchCharacter` | `CanPlayerLeaveCharacter(client, character)` | Approximate. Marauth switches through the Main menu. |
| `PlayerNameChanged` | `OnCharacterRenamed(character, name, previous, actor)` | Server. |
| `PlayerLoadout` | `OnCharacterLoadout(client, character)` | Server. Give starter items here. |
| `PlayerCanUseItem` | `CanPlayerUseItem(client, definition, rowID)` | Server. |
| `PlayerUseItem` | `OnItemUsed(player, definition, entry, rowID, bApplied)` | Server, after the use. |
| `PlayerItemGiven` / `PlayerItemTaken` | `OnInventoryChanged(inventory)` | Nearest only. |
| `PlayerCanDropItem` / `PlayerDropItem` | `CanPlayerDropItem` / `OnItemDropped` | Server. |
| `PlayerCanUseCommand` | `CanPlayerRunCommand(caller, def)` | Runs after the privilege and `CanRun` checks. |
| `PostCommandUsed` | `PostPlayerRunCommand(caller, def, values, result, activityText)` | Server. |
| `ChatBoxAdjustInfo` / `PlayerCanSeePlayersChat` | `CanPlayerReceiveMessage(listener, speaker, uniqueID, text, data)` | Server, per listener. |
| `PlayerCashUpdated` | `OnCharacterCurrencyChanged(character, currencyType, value, previous, reason)` | Server. |
| `PlayerFlagsGiven` / `PlayerFlagsTaken` | `OnCharacterWhitelistGranted` / `OnCharacterWhitelistRevoked` | Whitelists only. Privilege changes fire `OnUsergroupPrivilegesChanged`. |
| `OnPlayerUserGroupSet` | `OnPlayerUsergroupChanged(client, current, previous)` | Server. |
| `GetFallDamage` | `ModifyFallDamage(client, damage, speed, position)` | Use `ShouldTakeFallDamage` to veto. |
| `PlayerRagdolled` | `OnPlayerRagdolled(client, body, reason)` | Server. |
| `PlayerSaveData` / `SaveData` | none | Marauth writes changes as they happen. |
| `PlayerLimbTakeDamage` | none | Build as an addon. |
| `PlayerDoesHaveFlag` | none | Use `client:HasPrivilege(id)`. |

## UI

Clockwork's menu is a list of `Clockwork.MenuItems` entries. Marauth's F1 tabs come from one hook that fills a list:

```lua
hook.Add("CreateTabButtons", "myschema.tab.buttons", function(buttons)
    buttons[#buttons + 1] = {
        title = "Trade",
        description = "Browse listings.",
        glyph = "coins",
        panel = "marauth.tab.myschema_trade",
    }
end)
```

Build panels with the menu kit (`marauth.kit`) and read [UI and HUD](../06-ui-and-hud.md). Name fonts `marauth.<context>.<style>` with `marauth.fonts:Create`. Colors are the `MARAUTH_COLOR_*` constants plus your schema's own in `src/core/`. Clockwork's HUD bars have no counterpart. Draw a layer with `marauth.hud:RegisterLayer(id, { event, shader, order })`, or hide the framework HUD through `ShouldDrawMarauthHUD` ([HUD](../../libraries/marauth/hud.md)).

## Systems to rebuild or replace

- Attributes: progression skills ([progression](../../libraries/marauth/progression.md)).
- Flags: privileges and whitelists.
- Business and vendors: market listings ([marketing](../../libraries/marauth/marketing.md)) and [crafting](../../libraries/marauth/crafting.md). An NPC vendor is an addon.
- Doors (locks, ownership): not in the framework. Build an addon on `ENTITY:IsDoor`, `GetDoorPartner` and `IsLocked`.
- Recognition and introductions: [recognition](../../libraries/marauth/recognition.md). Physical descriptions are a sync var you set.
- Limb damage, diseases and traits: not in the framework. Build as addons.
- Wages: no timed payroll. Build a timer addon that calls `GiveCurrency`.
- Death drops and belongings: the `death_drops` addon with the `dropOnDeath` item field.
- Quiz, fall damage and ragdolls: `marauth.quiz`, `marauth.falldamage` and `marauth.ragdoll`.
- Center hints: none. Use `PLAYER:Notify`, with types from `marauth.notifications:RegisterType`.
- Admin log feed: the in-game logs, `marauth.admin.logs`. Register a type with `marauth.admin.logs:RegisterType(id, { category, label, summary })` in a shared file, then record with `marauth.admin.logs:Add(id, payload)` on the server.

## Checklist

1. Read Clockwork's README and confirm the status. Note what you need from the source, since its code depends on CloudAuthX and will not run on Marauth.
2. Copy `marauth-skeleton`, rename it, and set `MARAUTH_CONFIG_DATABASE.prefix`.
3. Port factions, one file each. Set `FACTION_X = FACTION.index` and `MARAUTH_CONFIG_DEFAULT_FACTION`.
4. Port classes and items, one file each. Replace `space` with `width` and `height`, and drop `weight`, `cost`, `business` and `access`.
5. Replace flag letters with privileges, one per action, and use whitelists for faction and class access.
6. Replace attributes with skills. Choose the skill ids and cap levels with `MARAUTH_CONFIG_SKILL_MAX_LEVEL`.
7. Replace character data keys with stored sync vars. Mark owner-only keys with `RegisterPrivateData`.
8. Port commands to `marauth.command:Add`, with typed arguments and a privilege.
9. Port chat by tuning the built-in classes first, then add the rest with `marauth.chat:Add`.
10. Replace each datastream with a stock `net` string named `myschema.<action>`, registered with `util.AddNetworkString`, and validate every payload on the server.
11. Replace each query with `marauth.mysql`, and declare tables with `marauth.database.tables`.
12. Port each plugin to an addon with `boot.lua` and realm folders. Rebuild the UI last.
