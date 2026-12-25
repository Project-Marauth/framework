# From Helix

Helix is the NebulousCloud roleplay framework, with an `ix.*` namespace, plugins and a schema folder. Its layout is close to a Marauth schema, so the folders carry over. The big differences are in state and plumbing. Helix stores character fields as registered columns and networks with raw `net` messages. Marauth stores character state as stored sync vars and also uses raw `net`, with one registered string per message and server-side checks on every payload.

## At a glance

| Helix | Marauth |
| --- | --- |
| `ix` table, `Schema` table | `marauth` table, `SCHEMA` table |
| `DeriveGamemode("helix")` | `DeriveGamemode("marauth")` |
| `plugins/<name>/sh_plugin.lua`, `PLUGIN` | `gamemode/addons/<name>/`, `boot.lua`, `ADDON` |
| `ix.util.Include` (realm from prefix) | `marauth.util:Include(path, realm)` (realm from folder inside addons) |
| `FACTION`, `FACTION.index` | `FACTION`, `FACTION.index` (registry in `marauth.faction`) |
| `CLASS` with `CLASS.faction` | `CLASS` with `CLASS.faction` as id or index |
| `ITEM.functions` | `ITEM.actions`; `OnUse` on `base_consumable` |
| `ix.char.RegisterVar` | none; `SetStoredSyncVar` / `GetStoredSyncVar` |
| `GiveMoney`, `TakeMoney`, `HasMoney` | `GiveCurrency`, `TakeCurrency`, `HasCurrency` |
| `inventory:Add`, `Remove`, `HasItem` | `character:GiveItem`, `TakeItem`, `HasItem` |
| `ix.command.Add` | `marauth.command:Add` |
| `ix.chat.Register` | `marauth.chat:Add` |
| `ix.config.Add` / `ix.config.Get` | `MARAUTH_CONFIG_*` globals |
| `ix.option.Add` / `ix.option.Get` | `marauth.option:Add` / `marauth.option:Get` |
| `net.Start`, `net.Receive` | `net.Start`, `net.Receive`, with each string registered by `util.AddNetworkString` on the server |
| `SetNetVar`, `SetLocalVar` | `SetSyncVar`, `SetLocalSyncVar` |
| `mysql` builder, `ix_*` tables | `marauth.mysql`, `marauth.database:Table(key)` |
| `ix.data.Set` / `Get` | `marauth.util:WriteJSON` / `ReadJSON` with `BuildDataPath` |
| `client:Notify`, `NotifyLocalized` | `PLAYER:Notify(text, typeId, duration)`; no localized form |
| `ix.log.AddType` / `ix.log.Add` | none; `marauth.util:Print*` for the console |
| `ix.flag.Add` | whitelists or usergroup privileges |
| `adminOnly`, `superAdminOnly`, CAMI | `bAdminOnly`, `bSuperAdminOnly`, `marauth.usergroup:RegisterPrivilege` |
| `CreateMenuButtons` hook | `CreateTabButtons` hook |
| `surface.CreateFont("ixMediumFont")` | `marauth.fonts:Create("marauth.<context>.<style>")` |
| `ix.config.Get("color")` | `MARAUTH_COLOR_*` constants |

## Layout

Helix realms files by prefix everywhere. Marauth still reads the prefixes outside addons, but inside an addon the folder decides the realm.

```text
helix schema                       marauth schema
  schema/                            src/
    sh_schema.lua                      boot.lua              SCHEMA fields
    sv_*.lua, cl_*.lua                 factions/, classes/, items/
    factions/, classes/, items/        config/               MARAUTH_CONFIG_*
  plugins/<name>/                      hooks/                SCHEMA:HookName
    sh_plugin.lua      (PLUGIN)      addons/<name>/
    sv_*.lua, cl_*.lua                 boot.lua              ADDON fields
                                       shared/ server/ client/  realm by folder
```

Move each Helix plugin to an addon folder. `sv_` files go in `server/`, `cl_` files in `client/` and `sh_` files in `shared/`. Schema code goes in `gamemode/src/`.

## Factions and classes

### Helix

```lua
-- schema/factions/sh_police.lua
FACTION.name = "Police"
FACTION.color = Color(50, 80, 150)
FACTION.models = {"models/player/police.mdl"}
FACTION.isDefault = false
FACTION.pay = 100

FACTION_POLICE = FACTION.index
```

### Marauth

```lua
-- gamemode/src/factions/sh_police.lua
FACTION.name = "Police"
FACTION.color = MARAUTH_COLOR_FACTION_POLICE
FACTION.abbreviation = "POL"
FACTION.whitelistId = "police"
FACTION.models = {
    Model("models/player/police.mdl"),
}

FACTION_POLICE = FACTION.index
```

`MARAUTH_COLOR_FACTION_POLICE` is an example. Define your own color, because the framework does not define faction colors.

- `isDefault` has no field. A faction with no `whitelistId` has no whitelist gate. Turn gates on with `MARAUTH_CONFIG_WHITELIST_ENABLED`, and set the starting faction with `MARAUTH_CONFIG_DEFAULT_FACTION`.
- `pay` has no equivalent. Marauth has no timed payroll. Use `marauth.progression:GiveFactionXP` or build a payroll addon.
- `weapons` becomes `issuedItems`, which takes item ids. Each weapon needs an item definition.
- `GetDefaultName` has no equivalent. Players type their own name, and `CanUseCharacterName` validates it.
- `OnSpawn` becomes the `OnCharacterSpawn(client, character)` schema hook. Check the faction inside it.
- Helix class `limit`, `isDefault` and `CanSwitchTo` have no Marauth field. Gate class changes in your code before you call `character:JoinClass(index)`. Classes do have `whitelistId`, `quizID` and `issuedItems`.

## Items

### Helix

```lua
-- schema/items/sh_water_bottle.lua
ITEM.name = "Water Bottle"
ITEM.model = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.width = 1
ITEM.height = 1

ITEM.functions.Drink = {
    name = "Drink",
    icon = "icon16/cup.png",
    OnRun = function(item)
        local client = item.player
        client:SetHealth(math.min(client:Health() + 10, client:GetMaxHealth()))
    end
}
```

### Marauth

```lua
-- gamemode/src/items/sh_water_bottle.lua
ITEM.name = "Water Bottle"
ITEM.model = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.category = MARAUTH_ITEM_PROVISION
ITEM.width = 1
ITEM.height = 1
ITEM.stackable = true
ITEM.maxStack = 6

function ITEM:OnUse(client, entry, rowID)
    client:SetHealth(math.min(client:Health() + 10, client:GetMaxHealth()))
end
```

- A function `OnUse` selects `base_consumable`, which adds the Use action. Set `ITEM.base` only to make it explicit.
- Helix removes the item unless `OnRun` returns `false`. Marauth removes the row after `OnUse` unless `ITEM.consumeOnUse = false`.
- Helix drop and take map to the base actions Drop (30) and Take (5). Marauth adds Store (25) and Split (40), which Helix does not have. For a custom verb, add an `ITEM.actions` entry with `OnCanRun(item, origin, ctx)` and `OnRun(item, origin, ctx)`. `origin.kind` is `backpack`, `container`, `equipment` or `apparel`. Actions run in two halves, see [Item functions become actions](README.md#item-functions-become-actions).
- Helix `item:GetData` and `item:SetData` act on one instance. Marauth `ITEM:GetData` and `ITEM:SetData` act on the definition. For per-row data use `marauth.item.row:GetData(rowID)` and `marauth.item.row:UpdateData(rowID, data)`.
- Helix adds quantity as separate instances. Marauth stacks through `stackable` and `maxStack`, and a stackable with `maxStack` under 5 gets 32.
- `OnInstanced`, `OnRemoved` and `OnTransferred` have no per-item counterpart. Use the hooks in the Hooks section.

## Characters and money

### Helix

```lua
ix.char.RegisterVar("nickname", {
    field = "nickname",
    fieldType = ix.type.string,
    default = "",
})

character:SetNickname("Rook")
character:GiveMoney(50)
print(ix.currency.Get(50))
```

### Marauth

```lua
character:SetStoredSyncVar("nickname", "Rook")
print(character:GetStoredSyncVar("nickname", ""))
character:GiveCurrency(50, "default", "starter purse")
print(marauth.currency:Format(50, true))
```

- Marauth has no variable registry and no `GetData` or `SetData` on characters. Use `GetStoredSyncVar` and `SetStoredSyncVar`.
- Helix character `data` is owner-only by default. Keep a Marauth key private with `SetDataRestriction(key, syncType, recipientArg)`, or register it with `marauth.character:RegisterPrivateData(key, bPrefix)`.
- `CHARACTER:GiveCurrency(amount, currencyType, reason)`, `TakeCurrency`, `HasCurrency(amount, currencyType)` and `GetCurrency(currencyType)` replace the money calls. `GetCurrency` returns nil for an unknown type. Marauth has no call to register a new currency. The default type is `default`.
- Helix attributes map to progression: `marauth.progression:GiveSkillXP(character, skillID, amount, bIgnoreModifiers)`.
- Helix flags map to a whitelist (`marauth.whitelist:Grant(character, whitelistID, granter)`) or a usergroup privilege.
- Helix recognition maps to the recognition addon: `marauth.recognition:Introduce`, `Knows` and `IsConcealed`.

## Inventory

Helix inventory calls return a boolean and an error string. Marauth shortcuts return `bSuccess, rowIDs, code`.

### Helix

```lua
local ok, reason = character:GetInventory():Add("water_bottle", 2)

if ( !ok ) then
    client:NotifyLocalized(reason)
end

character:GetInventory():Remove(itemID)
print(character:GetInventory():HasItem("water_bottle"))
```

### Marauth

```lua
local bSuccess, rowIDs, code = character:GiveItem("water_bottle", 2)

if ( !bSuccess ) then
    client:Notify("No room: " .. tostring(code))
end

character:TakeItem("water_bottle", 1)
character:GetInventory():RemoveRow(rowID)
print(character:HasItem("water_bottle"))
```

| Helix | Marauth | Notes |
| --- | --- | --- |
| `"noOwner"` from `Add` when quantity is below 1 | `NO_INVENTORY` | Marauth sends this when the character has no backpack. |
| none catalogued | `NO_SPACE`, `UNKNOWN_CLASS`, `NOT_ENOUGH`, `BUSY`, `NO_CHARACTER` | `NOT_ENOUGH` comes from `TakeItem`. |

There is no `WRONG_KIND` code. Helix bags are items that hold an inventory. Marauth has no bag base, so use storage types (`marauth.storage:RegisterType`) for containers.

## Commands

| Helix `ix.type` | Marauth `MARAUTH_TYPE` |
| --- | --- |
| `string`, `text`, `number`, `player`, `character`, `bool` | same names |
| `ix.type.optional` (bit flag) | `optional = true` on the argument |
| `steamid`, `color`, `vector`, `array` | none; take a string and resolve it |

### Helix

```lua
ix.command.Add("Roll", {
    description = "@cmdRoll",
    arguments = bit.bor(ix.type.number, ix.type.optional),
    OnRun = function(self, client, maximum)
        ix.chat.Send(client, "roll", tostring(math.random(0, maximum or 100)))
    end
})
```

### Marauth

```lua
marauth.command:Add("roll", {
    displayName = "Roll",
    description = "Rolls a number from zero to the maximum.",
    arguments = {
        { name = "maximum", type = MARAUTH_TYPE.number, optional = true, min = 0, max = 1000000, decimals = 0 },
    },
    OnRun = function(def, caller, maximum)
        marauth.chat:Send(caller, "roll", tostring(math.random(0, maximum or 100)))
    end,
})
```

- `adminOnly` becomes `bAdminOnly`, and `superAdminOnly` becomes `bSuperAdminOnly`. The default privilege is `command.<name>`, and `privilege` overrides it.
- For a veto beyond the privilege check, use `CanRun(caller, ...)` in place of Helix `OnCheckAccess`.
- A string returned from `OnRun` goes through `marauth.command:PrintResult`. Helix notifies the caller.
- Marauth has no `@phrase` localization, so write the description directly.

## Chat

### Helix

```lua
ix.chat.Register("gossip", {
    format = "%s (quietly): \"%s\"",
    color = Color(200, 200, 200),
    CanHear = 120,
    prefix = {"/gossip"},
    deadCanChat = false,
})
```

### Marauth

```lua
marauth.chat:Add("gossip", {
    displayName = "Gossip",
    description = "Speak quietly to people nearby.",
    prefix = "/gossip",
    hearDistance = 120,
    color = MARAUTH_COLOR_GRAY,
    font = "marauth.chat.text",
    OnRun = function(this, speaker, text, data)
        return "<color=200,200,200>" .. speaker:GetDisplayName() .. " (quietly): " .. text
    end,
})
```

- Helix `format` becomes the markup returned from `OnRun`. A numeric `CanHear` becomes `hearDistance`.
- `deadCanChat` becomes `bDeadCanSpeak`. A custom `CanSay(this, speaker, text, data)` replaces the default check.
- Helix `indicator` and `GetColor` have no field. The server fires `PlayerTypingStateChanged(client, bTyping)` for typing state.
- `ix.chat.Send(speaker, type, text, bAnonymous, receivers, data)` becomes `marauth.chat:Send(speaker, uniqueID, text, data, receivers)`. Marauth has no anonymous flag.

## Config and options

### Helix

```lua
ix.config.Add("maxCharacters", 5, "The maximum number of characters.", nil, {
    data = {min = 1, max = 50},
    category = "characters"
})
print(ix.config.Get("maxCharacters"))

ix.option.Add("animationScale", ix.type.number, 1, {
    category = "appearance", min = 0.3, max = 2, decimals = 1
})
```

### Marauth

```lua
-- gamemode/src/config/sh_general.lua
MARAUTH_CONFIG_CHARACTER_LIMIT = 5
print(MARAUTH_CONFIG_CHARACTER_LIMIT)

marauth.option:Add("animationScale", "number", 1, {
    category = "Appearance",
    name = "Animation scale",
    description = "How fast animations play.",
    min = 0.3,
    max = 2,
    decimals = 1,
})
```

- Marauth has no config service and no config setter. Read `MARAUTH_CONFIG_*` globals directly. Keep server-only values in `config/sv_*.lua`.
- Helix config callbacks and `data.min`/`data.max` have no equivalent. Clamp values in your code.
- Helix option types map to `"boolean"`, `"number"` and `"string"`. Helix `ix.type.array` has no type, so use `"string"` with `choices`.
- `bNetworked` becomes `networked`. Read the server copy with `marauth.option:Get(client, optionID, fallback)`.

## Networking

Helix `ix.net` is a store for net vars, not a message layer. Marauth sends messages with stock `net`, one registered string per message, and replicates state through sync vars.

### Helix

```lua
util.AddNetworkString("ixBuyWater")
net.Receive("ixBuyWater", function(length, client)
    local count = net.ReadUInt(8)
end)
```

### Marauth

Register the string once on the server. In an addon, put the call in `gamemode/addons/<name>/server/network_strings.lua`. The handler checks the entity, its distance from the player and the count:

```lua
util.AddNetworkString("myschema.buy")

net.Receive("myschema.buy", function(len, client)
    local vendor = net.ReadEntity()
    local count = net.ReadUInt(8)

    if ( !IsValid(vendor) or client:GetPos():Distance(vendor:GetPos()) > 150 ) then return end
    if ( count < 1 or count > 5 ) then return end

    client:GiveItem("water_bottle", count)
end)
```

The client sends the vendor and a count of two:

```lua
net.Start("myschema.buy")
    net.WriteEntity(vendor)
    net.WriteUInt(2, 8)
net.SendToServer()
```

Validate every payload on the server: type, range, distance and permission. Check that the entity is the kind you expect, not only that it is valid. Some Helix handlers trust the client, so do not copy that. Names that start with `marauth.` get the flood guard's cooldown and budget. `myschema.buy` does not, so limit how often its handler runs if clients can spam it.

Net vars become sync vars:

| Helix | Marauth | Notes |
| --- | --- | --- |
| `entity:SetNetVar(key, value, receiver)` | `entity:SetSyncVar(key, value, syncType, recipientArg)` | Default sync type is `MARAUTH_SYNC_TYPE_ALL`. |
| `entity:GetNetVar(key, default)` | `entity:GetSyncVar(key, fallback)` | Reads on both realms. |
| `client:SetLocalVar(key, value)` | `client:SetLocalSyncVar(key, value)` | Owner only. |
| `SetNetVar(key, value)` (global) | none found | Keep the value on an entity you own, or in a schema table. |
| `character:SetData(key, value)` | `character:SetStoredSyncVar(key, value, syncType, recipientArg)` | Persisted and replicated. |

Use `marauth.sync.enums.TYPE` values, or the `MARAUTH_SYNC_TYPE_*` globals, to limit recipients. `EntitySyncVarChanged` fires on each change.

## Persistence

Helix queries name tables with the `ix_` prefix on a global `mysql`. Marauth queries use `marauth.mysql` with `marauth.database:Table(key)`, which returns `<prefix>_<key>`. The prefix comes from `MARAUTH_CONFIG_DATABASE.prefix`.

### Helix

```lua
local query = mysql:Select("ix_characters")
    query:Select("name")
    query:Where("id", characterID)
    query:Callback(function(result) end)
query:Execute()
```

### Marauth

```lua
local query = marauth.mysql:Select(marauth.database:Table("characters"))
    query:Select("name")
    query:Where("id", characterID)
    query:Callback(function(result, status) end)
query:Execute()
```

| Helix | Marauth | Notes |
| --- | --- | --- |
| `ix.db.AddToSchema` through `RegisterVar` | `marauth.database.tables.<key>` definition | Set before boot. Marauth creates and migrates the table. |
| `ix.db.LoadTables` | `OnDatabaseTablesReady` hook | Put boot-time reads here. |
| `Callback(function(result, status, lastID))` | `Callback(function(result, status, lastInsertID))` | Same shape. |
| `Where(key, nil)` | `Where` with nil | Marauth turns nil into `IS NULL`. |

Data files map to `BuildDataPath` scopes:

| Helix call | Marauth |
| --- | --- |
| `ix.data.Set(key, value, true)` (global) | `marauth.util:BuildDataPath(key, { scope = "global" })` |
| `ix.data.Set(key, value)` (schema) | `{ scope = "project" }`, the default |
| `ix.data.Set(key, value, false, false)` (per map) | `{ scope = "map" }` |

Then write with `marauth.util:WriteJSON(path, tbl)` and read with `ReadJSON(path)`, which returns nil when the file is missing. Helix `SaveData` runs on a timer and at shutdown. Marauth has no such hook, so write when the value changes. For busy inventory writes, see `MARAUTH_CONFIG_INVENTORY_SAVE_DEBOUNCE`.

## Hooks

Helix hooks run through `hook.Run`. Check each argument list in the [hooks index](../../hooks/index.md) before you port a handler.

| Helix hook | Marauth hook | Notes |
| --- | --- | --- |
| `CharacterLoaded(character)` | `OnCharacterLoaded(client, character)` | Server side. Marauth passes the client. |
| `PlayerLoadedCharacter(client, character, currentChar)` | `OnCharacterSet(client, character)` | No previous character argument. |
| `CanPlayerUseCharacter(client, character)` | `CanPlayerUseCharacter(client, character)` | Same name. Return false to block. |
| `OnCharacterCreated(client, character)` | `OnCharacterCreated(client, character)` | Same shape. |
| `CanPlayerCreateCharacter(client, payload)` | `CanPlayerCreateCharacter(client, createData)` | Return false with a reason. |
| `GetDefaultCharacterName(client, faction)` | none | Players type their own name. |
| `CharacterVarChanged(char, key, old, new)` | `CharacterStoredSyncVarChanged(character, key, value, previous)` | Stored sync vars only. |
| `CanPlayerInteractItem(client, action, item, data)` | `CanPlayerPerformItemAction(client, item, actionName)` | No `data` argument. |
| `CanPlayerEquipItem(client, item)` | `CanPlayerEquipItem(client, definition, rowID, slotKey, miscIndex)` | Passes the slot. |
| `CanPlayerDropItem(client, item)` | `CanPlayerDropItem(client, definition, rowID)` | Same purpose. |
| `CanPlayerTakeItem(client, item)` | `CanPlayerPickUpItem(client, entity)` | World pickup. |
| `PlayerJoinedClass(client, class, oldClass)` | `OnCharacterClassChanged(character, classIndex, prevClassIndex)` | Passes the character. |
| `PlayerMessageSend(speaker, chatType, text, bAnon, receivers, rawText, data)` | `PlayerMessageSend(speaker, uniqueID, rawText, text, receivers, data)` | Argument order differs. |
| `PrePlayerMessageSend(speaker, chatType, text, bAnon)` | `CanPlayerSendMessage(speaker, uniqueID, text, data)` | Return false to block. |
| `PostPlayerSay(client, ...)` | `PostPlayerSay(speaker, uniqueID, text, data)` | Same purpose. |
| `PlayerLoadout(client)` | `OnCharacterLoadout(client, character)` | Character-level loadout. |
| `OnCharacterDeleted(client, id, isCurrent)` | `OnCharacterDeleted(client, charID, character)` | Passes the deleted character. |
| `GetMaxPlayerCharacter(client)` | `GetCharacterLimit` | The hook can change the limit per player. |
| `CreateMenuButtons(tabs)` | `CreateTabButtons(buttons)` | A list, not a keyed table. |
| `OnCharacterDisconnect` | `PlayerDisconnected(client)` | Closest match. |
| `CanPlayerUseDoor`, `CanPlayerUseBusiness`, `CanPlayerEarnSalary` | none | Build as addons. |
| `SaveData`, `PersistenceSave`, `PersistenceLoad` | none | Write on change. |
| `LoadFonts(font, genericFont)` | none | Call `marauth.fonts:Refresh()`. |

## UI

### Helix

```lua
hook.Add("CreateMenuButtons", "ixHelp", function(tabs)
    tabs["help"] = function(container)
        container:Add("ixHelpMenu")
    end
end)

surface.CreateFont("ixMediumFont", {font = "Roboto", size = 24})
```

### Marauth

```lua
hook.Add("CreateTabButtons", "myschema.tab.buttons", function(buttons)
    buttons[#buttons + 1] = {
        title = "Trade",
        description = "Browse listings.",
        glyph = "coins",
        panel = "marauth.tab.myschema_trade",
    }
end)

marauth.fonts:Create("marauth.myschema.label", "Roboto", 24)
```

- Use `MARAUTH_COLOR_*` from `src/ui/sh_colors.lua`. Define schema colors in your own colors file. `ix.config.Get("color")` has no counterpart.
- Helix `derma.DefineSkin` has no equivalent. Use the shared components and `marauth.kit` (see [UI and HUD](../06-ui-and-hud.md)).
- Helix `ix.bar.Add` has no counterpart. Draw the bar in a HUD layer: `marauth.hud:RegisterLayer(id, { event = "HUDPaintBar", shader = "none" })`, then draw in `ADDON:HUDPaintBar()`.

## Systems to rebuild or replace

- **Doors**: build as an addon. Marauth has only engine door helpers (`ENTITY:IsDoor`, `IsLocked`, `GetDoorPartner`).
- **Business**: `marauth.marketing` covers player-to-player listings. Build an NPC shop as an addon.
- **Vendors**: build as an addon.
- **Containers and bags**: `marauth.storage:RegisterType` and `CreateTransientRecord`. See the [storage](../../libraries/marauth/storage.md) page.
- **Attributes**: progression skills. **Flags**: whitelists and privileges. **Recognition**: the recognition addon.
- **Area**: the zones addon (`gamemode/addons/zones`), with `OnZoneEntered(entity, zone)` and `OnZoneExited(entity, zone)`.
- **Observer, third person, map scenes**: `marauth.admin.observer`, the `thirdperson` addon and the `scenes` addon (main menu scenes).
- **Save items, prop protection, permakill**: no counterpart. Build as addons.
- **Stamina**: `marauth.stamina`, described in [Framework Systems](../08-framework-systems.md).
- **Spawns**: the spawn service, with `spawns` on factions and classes.

## Checklist

1. Create the schema with `DeriveGamemode("marauth")`, and set `MARAUTH_CONFIG_DATABASE.prefix` before boot.
2. Move each Helix `schema/` file into `gamemode/src/`, and each plugin into `gamemode/addons/<name>/`.
3. Rewrite factions and classes with `whitelistId`, `max`, `sortOrder` and `issuedItems`. Replace `isDefault` with `MARAUTH_CONFIG_DEFAULT_FACTION`.
4. Rewrite `ITEM.functions` as `ITEM.actions` or an `OnUse` method on a base. Replace per-instance `item:SetData` with `marauth.item.row:UpdateData`.
5. Replace `RegisterVar` with `SetStoredSyncVar`, and each money call with the currency calls.
6. Rewrite each `ix.command.Add` with `MARAUTH_TYPE` arguments and each `ix.chat.Register` as `marauth.chat:Add`.
7. Register each `net.Receive` string with `util.AddNetworkString` in a server file, validate each payload, and turn net vars into sync vars.
8. Replace `mysql` calls with `marauth.mysql` and `marauth.database:Table(key)`, and move each `ix.data` file to `BuildDataPath`.
9. Move `ix.config` values into `MARAUTH_CONFIG_*` globals, and `ix.option` into `marauth.option:Add`.
10. Replace `ix.log` and `print` with `marauth.util:Print*`, and rebuild the UI on `CreateTabButtons` and `marauth.fonts`.
