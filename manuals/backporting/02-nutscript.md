# From NutScript

NutScript 1.x is a roleplay framework on Sandbox with the `nut.*` namespace. It loads factions, classes, items and commands from folders, and it puts gameplay in plugins. Marauth has the same kinds of things in a different shape: registries for factions, classes and items, addons for gameplay, and no character variable registry or in-game config editor. The biggest changes are that character data goes through sync vars, and that item menu functions become `ITEM.actions`.

## At a glance

| NutScript | Marauth |
| --- | --- |
| `nut.*` namespace | `marauth.*` namespace |
| `SCHEMA` in `schema/sh_schema.lua` | `SCHEMA` with `gamemode/src/boot.lua` |
| `DeriveGamemode("sandbox")` | `DeriveGamemode("marauth")` |
| `PLUGIN` in `plugins/<name>/sh_plugin.lua` | `ADDON` in `gamemode/addons/<name>/boot.lua` |
| `nut.util.include`, `includeDir` | `marauth.util:Include`, `IncludeDirectory` |
| `FACTION` in `factions/` | `FACTION` in `src/factions/` |
| `CLASS` in `classes/` | `CLASS` in `src/classes/` |
| `ITEM` in `items/` | `ITEM` in `src/items/` |
| `ITEM.functions` | `ITEM.actions`, and `ITEM:OnUse` for consuming |
| `nut.char.registerVar` | No registry. `SetStoredSyncVar`, `GetStoredSyncVar` |
| `char:giveMoney`, `takeMoney`, `hasMoney` | `GiveCurrency`, `TakeCurrency`, `HasCurrency` |
| `char:getInv()`, `inv:add`, `inv:remove`, `inv:hasItem` | `client:GiveItem`, `client:TakeItem`, `client:HasItem` |
| `nut.command.add` | `marauth.command:Add` |
| `nut.chat.register`, `nut.chat.send` | `marauth.chat:Add`, `marauth.chat:Send` |
| `nut.config.add`, `nut.config.get` | `MARAUTH_CONFIG_*` globals, set in files |
| `netstream.Hook`, `netstream.Start` | `net.Receive`, `net.Start`, with each string registered by `util.AddNetworkString` |
| `setNetVar`, `getNetVar`, `setLocalVar` | `SetSyncVar`, `GetSyncVar`, `SetLocalSyncVar` |
| `nut.db.*` | `marauth.database:Table` with `marauth.mysql` |
| `nut.data.set`, `nut.data.get` | `marauth.util:WriteJSON`, `ReadJSON`, `BuildDataPath` |
| `client:notify`, `notifyLocalized` | `client:Notify(text, typeId, duration)` |
| `nut.log.add` | `marauth.admin.logs:Add(id, payload)` after `RegisterType`; `marauth.util:Print*` for console output |
| `IsAdmin`, `adminOnly`, flags | `HasPrivilege`, `marauth.usergroup:RegisterPrivilege`, `bAdminOnly` |
| `CreateMenuButtons(tabs)` | `CreateTabButtons(buttons)` |
| `surface.CreateFont` names such as `nutMediumFont` | `marauth.fonts:Create` with `marauth.<context>.<style>` names |
| `nut.config.get("color")` | `MARAUTH_COLOR_*` constants |

## Layout

NutScript loads a schema's `schema/` folder as the schema plugin, and reads `gamemode/plugins/` and `gamemode/preload/` at boot. Marauth loads `src/` by registry and `addons/` by realm.

```text
NutScript schema                 Marauth schema
  init.lua, cl_init.lua            marauth-skeleton.txt   "base" "marauth"
  preload/                         gamemode/
  plugins/                           init.lua, cl_init.lua
  schema/                            src/
    sh_schema.lua                      boot.lua, config/
    factions/ classes/ items/          factions/ classes/ items/ (base/ first)
    plugins/                           hooks/
    libs/ derma/ entities/             addons/<name>/
    languages/                           boot.lua
                                         shared/ server/ client/ entities/
```

Realm works differently. NutScript reads the filename prefix everywhere. Marauth reads the prefix only outside an addon, and inside an addon the realm folder decides.

| NutScript file | Marauth location |
| --- | --- |
| `plugins/<name>/sh_plugin.lua` | `addons/<name>/boot.lua` |
| `libs/sh_*.lua` | `addons/<name>/shared/` |
| `sv_*.lua` | `addons/<name>/server/` |
| `cl_*.lua` | `addons/<name>/client/` |
| `derma/` | `addons/<name>/client/vgui/` |

See [Addons and File Loading](../03-addons-and-file-loading.md) for the load order.

## Factions and classes

### NutScript

A faction in `schema/factions/`. The loader requires `name`, `desc` and `color`:

```lua
FACTION.name = "Citizen"
FACTION.desc = "A civilian of the city."
FACTION.color = Color(150, 150, 150)
FACTION.models = {"models/humans/group01/male_01.mdl"}
```

A class in `schema/classes/`. Its `faction` must be a valid team index:

```lua
CLASS.name = "Unemployed"
CLASS.desc = "No job."
CLASS.faction = nut.faction.getIndex("citizen")
CLASS.limit = 0
```

### Marauth

A faction in `src/factions/`:

```lua
FACTION.name = "Citizen"
FACTION.description = "The default faction."
FACTION.color = MARAUTH_COLOR_GRAY
FACTION.models = {
    Model("models/player/group01/male_01.mdl"),
}

FACTION_CITIZEN = FACTION.index
```

A class in `src/classes/`:

```lua
CLASS.name = "Unemployed"
CLASS.description = "No job."
CLASS.faction = FACTION_CITIZEN
CLASS.sortOrder = 1
```

Field notes:

- `desc` becomes `description`. `FACTION_CITIZEN = FACTION.index` is a schema convention from the skeleton, not a framework feature.
- NutScript's `isDefault` lets every faction join without a whitelist. Marauth has no `isDefault`. Set the starting faction with `MARAUTH_CONFIG_DEFAULT_FACTION`, and gate others with `FACTION.whitelistId` and `MARAUTH_CONFIG_WHITELIST_ENABLED = true`.
- `FACTION.max` caps a faction through `marauth.faction:GetMaxPlayerCount`. There is no class-level join limit. Build one as an addon if you need it.
- NutScript's `onCanBe` has no marauth method. Gate a class with `CLASS.whitelistId` or `CLASS.quizID`.
- `onSet` and `onLeave` become the `OnCharacterClassChanged` hook.
- `char:joinClass(class)` becomes `character:JoinClass(classIndex)`. `char:setFaction` becomes `character:JoinFaction(value)`, which takes an index or an id.

## Items

Both frameworks register items from folders and let an item inherit from a base. Marauth takes the item id from the filename, so `items/sh_water.lua` becomes `"water"`. Its `base_consumable` provides the Use verb, and the `OnUse` method runs on use.

### NutScript

A drink with a custom function. The function gets `item.player`, and when it returns nothing the item is removed:

```lua
ITEM.name = "Bottle of Water"
ITEM.desc = "A plain bottle of water."
ITEM.model = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.width = 1
ITEM.height = 2
ITEM.isStackable = true
ITEM.maxQuantity = 8

ITEM.functions.Drink = {
    tip = "Drink the water.",
    icon = "icon16/drink.png",
    onRun = function(item)
        local client = item.player
        client:SetHealth(math.min(client:Health() + 10, client:GetMaxHealth()))
    end
}
```

### Marauth

A file in `src/items/`:

```lua
ITEM.name = "Bottle of Water"
ITEM.description = "A plain bottle of water."
ITEM.base = "base_consumable"
ITEM.category = MARAUTH_ITEM_PROVISION
ITEM.model = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.width = 1
ITEM.height = 2
ITEM.stackable = true
ITEM.maxStack = 8

function ITEM:OnUse(client, entry, rowID)
    client:SetHealth(math.min(client:Health() + 10, client:GetMaxHealth()))
end
```

Field notes:

- Each action in `ITEM.actions` has `name`, `order` (default 50), `OnCanRun(item, origin, ctx)` and `OnRun(item, origin, ctx)`. `origin.kind` is `backpack`, `container`, `equipment` or `apparel`. `ctx` carries `panel`, `rowID`, `stackCount` and `bBroken`, not the player. Actions run in two halves, see [Item functions become actions](README.md#item-functions-become-actions).
- `OnUse` returns `false` when the item was not applied. Otherwise the row is consumed, unless the definition sets `consumeOnUse = false`.
- `OnItemUsed(player, definition, entry, rowID, bApplied)` is the server hook after any use.
- `ITEM:hook` and `ITEM:postHook` have no direct equivalent. Put the logic in `OnUse` or an action's `OnRun`.
- A stackable item whose `maxStack` is missing or under 5 gets `MARAUTH_DEFAULT_MAX_STACK` (32). `width` and `height` carry over as the grid footprint.
- NutScript's `ITEM.price` has no marauth field. Prices belong to a market listing (`marauth.marketing`).
- `ITEM.category` is a `MARAUTH_ITEM_*` constant, not a free string.
- NutScript's `item:getData` and `setData` are per instance. Marauth's `ITEM:GetData` and `ITEM:SetData` are per definition. For per row data, attach it with `client:GiveItem(class, count, data)` and use `marauth.item.row:GetData(rowID)` and `:UpdateData(rowID, data)`.
- Marauth has no item weight.

## Characters and money

### Character variables

NutScript's `registerVar` generates a getter and setter for each variable. Marauth has no variable registry. Choose the storage that fits:

| Need | NutScript | Marauth |
| --- | --- | --- |
| Saved with the character | `registerVar` with `field` | `SetStoredSyncVar`, `GetStoredSyncVar` |
| Saved, owner only | `registerVar` with `isLocal` | `marauth.character:RegisterPrivateData(key, false)` |
| Not saved, to everyone | `setNetVar` on the character | `SetSyncVar` |
| Not saved, owner only | `setLocalVar` | `SetLocalSyncVar` |
| Name | `char:getName`, `setName` | `GetName`, `SetName(name, actor)` |
| Description | `registerVar` `desc` with `minDescLen` | No counterpart. Store it as a stored sync var and validate it yourself |

### NutScript

```lua
nut.char.registerVar("title", {
    field = "_title",
    default = "",
    isLocal = true
})

client:getChar():setTitle("Doctor")
local title = client:getChar():getTitle()
```

### Marauth

```lua
marauth.character:RegisterPrivateData("title", false)

local character = client:GetCharacter()
if ( !character ) then return end

character:SetStoredSyncVar("title", "Doctor")
local title = character:GetStoredSyncVar("title", "")
```

Marauth has no per variable default. Pass the fallback to each `GetStoredSyncVar` call. Do not use `GetData`, which the old manuals show and which does not exist. `CanPlayerCreateCharacter(client, createData)` validates creation, and `CanUseCharacterName(client, name)` checks names.

### Money

NutScript keeps one money value per character. Marauth keeps a balance per currency type. The default type is `default`, with the symbol `$`.

NutScript:

```lua
local char = client:getChar()

if ( char:hasMoney(25) ) then
    char:takeMoney(25)
end
```

Marauth:

```lua
local character = client:GetCharacter()

if ( character and character:HasCurrency(25) ) then
    character:TakeCurrency(25, "default", "purchase")
end
```

`nut.currency.set` has no counterpart. Marauth has no function to register a currency type. Use `marauth.currency:Format` for display and `marauth.currency:Transfer` for atomic trades between two characters.

### Attributes, flags and recognition

- **Attributes** (`nut.attribs`): use progression skills, `marauth.progression:GiveSkillXP`, `SetSkillXP`, `GetSkillProgress` and `LevelForXP`.
- **Flags** (`nut.flag.add`, `giveFlags`): use `marauth.whitelist` and `marauth.blacklist` for access, and usergroup privileges for staff tools. Flag callbacks have no marauth form.
- **Recognition** (`char:recognize`, `doesRecognize`): use the recognition addon: `marauth.recognition:Introduce`, `Knows` and `IsConcealed`.

## Inventory

NutScript works on the inventory object and on item instances. Marauth exposes shortcuts on the player and character. Every mutator returns `(bSuccess, value, code)`.

### NutScript

```lua
local inv = client:getChar():getInv()

if ( inv:getItemCount("water") < 2 ) then
    nut.item.instance(inv:getID(), "water", {}, 0, 0)
end

if ( inv:hasItem("water") ) then
    inv:getFirstItemOfType("water"):remove()
end
```

### Marauth

```lua
local bSuccess, rowIDs, code = client:GiveItem("water", 2)

if ( !bSuccess ) then
    client:Notify("No room: " .. tostring(code))
end

if ( client:HasItem("water") ) then
    client:TakeItem("water", 1)
end
```

NutScript returns no codes from these calls. Marauth returns these as the third value:

| Code | Meaning |
| --- | --- |
| `NO_INVENTORY` | The player or character has no backpack |
| `UNKNOWN_CLASS` | The item id is not registered |
| `NO_SPACE` | The grid has no room for the count |
| `NOT_ENOUGH` | `TakeItem` could not find enough |
| `BUSY` | `AddItem` ran during an atomic exchange |
| `BLOCKED` | An equip, move or wear was refused |
| `BAD_SLOT`, `WRONG_SLOT`, `SLOT_OCCUPIED` | An equipment or apparel slot check failed |
| `UNKNOWN_ITEM`, `NOT_USEABLE`, `USE_BLOCKED` | An item use was refused |

NutScript has no slot system. Marauth equipment slots are `primary`, `secondary`, `tertiary`, `armor` and `misc`. Apparel slots are `head`, `face`, `eyes`, `torso`, `hands`, `legs` and `feet`. Use `client:GiveItemEquipped(class, slotKey, miscIndex, data)` to put an item straight into a slot. Storage containers come from `marauth.storage:RegisterType`.

## Commands

### NutScript

```lua
nut.command.add("givemoney", {
    syntax = "<number amount>",
    adminOnly = true,
    onRun = function(client, arguments)
        local amount = math.floor(tonumber(arguments[1]) or 0)

        if ( amount <= 0 ) then
            return L("invalidArg", client, 1)
        end

        client:getChar():giveMoney(amount)
    end
})
```

### Marauth

```lua
marauth.command:Add("givemoney", {
    description = "Give yourself money.",
    bAdminOnly = true,
    arguments = {
        { name = "amount", type = MARAUTH_TYPE.number, min = 1, decimals = 0 },
    },
    OnRun = function(def, caller, amount)
        local character = caller:GetCharacter()

        if ( !character ) then
            return "You have no character."
        end

        character:GiveCurrency(amount, "default", "givemoney")
    end
})
```

Field notes:

- `syntax` is replaced by the typed `arguments` table, and marauth builds the help text from it. The types are `MARAUTH_TYPE.player`, `.character`, `.number`, `.text`, `.string` and `.bool`.
- `adminOnly` becomes `bAdminOnly`. `superAdminOnly` becomes `bSuperAdminOnly`.
- NutScript's `group` list has no direct field. Register a privilege with `marauth.usergroup:RegisterPrivilege` and set `privilege` on the command. The default is `command.<name>`.
- `alias` becomes `aliases`. A returned string is printed through `marauth.command:PrintResult`.
- `L()` has no counterpart. Return plain text.

## Chat

### NutScript

```lua
nut.chat.register("gossip", {
    format = "%s says quietly \"%s\"",
    radius = 120,
    prefix = "/gossip",
    color = Color(200, 200, 200),
    deadCanChat = false
})

nut.chat.send(client, "gossip", text)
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

marauth.chat:Send(client, "gossip", text)
```

- `radius` becomes `hearDistance`, in units. `format` becomes `OnRun`, which returns the markup.
- `onCanSay` becomes `CanSay`. `deadCanChat` becomes `bDeadCanSpeak`.
- `filter` (the chatbox buttons) is not a field of a marauth chat class. Read [Chatbox](../../libraries/marauth/chatbox.md) before you port filter buttons.
- The receivers list goes last in `Send`. Pass `{ client }` for a private line.

## Config and options

NutScript's config values can be changed by a super admin while the server runs. Marauth has no runtime config service. Values are `MARAUTH_CONFIG_*` globals that the schema sets at boot.

### NutScript

```lua
nut.config.add("chatRange", 280, "How far IC chat carries.", nil, {
    category = "chat",
    data = {min = 50, max = 1000}
})

local range = nut.config.get("chatRange", 280)
```

### Marauth

In `gamemode/src/config/sh_general.lua`:

```lua
MARAUTH_CONFIG_CHARACTER_LIMIT = 3
```

- Put your own values in `src/config/` and read them through a global your schema owns. Per-map overrides go in `config/maps/<map>.lua`, loaded by `marauth.schema:LoadConfig`.
- The admin config editor has no counterpart. Decide your values before boot.
- For settings a player chooses, use `marauth.option:Add(optionID, type, default, data)`, then `marauth.option:Get` and `marauth.option:Set`.

Localisation. NutScript ships `L()` and language files. Marauth has no localisation layer, and its strings are plain English.

## Networking

NutScript sends messages with `netstream` and replicates state with net vars. Marauth sends each message on its own string with stock `net`, and replicates state through sync vars.

### NutScript

```lua
netstream.Hook("myschema.trade", function(client, amount)
    client:getChar():giveMoney(amount)
end)

netstream.Start("myschema.trade", 10)
```

### Marauth

Register the string once on the server. In an addon, put the call in `gamemode/addons/<name>/server/network_strings.lua`. The client sends only a count, and the server sets the price:

```lua
util.AddNetworkString("myschema.trade")

net.Receive("myschema.trade", function(len, client)
    local count = net.ReadUInt(8)
    if ( count < 1 or count > 5 ) then return end

    local character = client:GetCharacter()
    if ( !character ) then return end

    local price = count * 5
    if ( !character:HasCurrency(price) ) then return end

    local bSuccess = client:GiveItem("water", count)
    if ( !bSuccess ) then return end

    character:TakeCurrency(price, "default", "trade")
end)
```

The client sends a count of two with the same string:

```lua
net.Start("myschema.trade")
    net.WriteUInt(2, 8)
net.SendToServer()
```

The NutScript handler trusts the amount and the caller. Do not port that. Validate every payload on the server: the range, the character, the price and whether the item fits. The flood guard only checks names that start with `marauth.`. It lets each name through once per `MARAUTH_CONFIG_NET_COOLDOWN` (0.1 seconds by default), and each player may send `MARAUTH_CONFIG_NET_BUDGET` messages a second (120 by default). A schema string such as `myschema.trade` gets neither, so limit how often its handler runs if clients can spam it. The guard does not check types or permissions for you either way.

| NutScript | Marauth |
| --- | --- |
| `client:setNetVar(key, value)` | `client:SetSyncVar(key, value, marauth.sync.enums.TYPE.ALL)` |
| `client:getNetVar(key, default)` | `client:GetSyncVar(key, default)` |
| `client:setLocalVar(key, value)` | `client:SetLocalSyncVar(key, value)` |
| `setNetVar(key, value)` (global) | No global sync var. Use a sync var on a fixed entity |

Marauth picks recipients with `marauth.sync.enums.TYPE` (`ALL`, `PAS`, `PVS`, `RECIPIENTS`, `RECIPIENTS_OMIT`). NutScript sends every net var to everyone, so choose a set on purpose. Sync vars are not saved. Use stored sync vars for anything that must survive a restart.

## Persistence

NutScript writes SQL with `nut.db` and data files with `nut.data`. Marauth writes SQL with `marauth.mysql`, which takes table names from `marauth.database:Table`, and writes JSON with `marauth.util`.

### NutScript

```lua
nut.db.updateTable(data, function()
    hook.Run("CharacterPostSave", self)
end, nil, "_id = "..self:getID())
```

### Marauth

```lua
local query = marauth.mysql:Update(marauth.database:Table("characters"))
query:Update("name", character.name)
query:Where("id", character.id)
query:Callback(function(result, status)
    if ( status == false ) then
        marauth.util:PrintError("Failed to update character " .. tostring(character.id) .. ": " .. tostring(result))
    end
end)
query:Execute()
```

Schema tables are declared in `marauth.database.tables` and named `<prefix>_<key>`, where the prefix comes from `MARAUTH_CONFIG_DATABASE.prefix`:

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

- `nut.db.select` returns a promise. Marauth reads rows in a query `Callback`.
- Use `marauth.database:Batch` for atomic writes and `marauth.database:Defer` for buffered writes.
- Do boot-time reads in `OnDatabaseTablesReady`. Marauth has no `LoadData` or `SaveData` hook.

### Data files

NutScript writes pON files under `nutscript/<schema>/<map>/`. Marauth writes JSON:

```lua
local path = marauth.util:BuildDataPath("zones", { scope = "map" })
marauth.util:WriteJSON(path, zoneTable)
local restored = marauth.util:ReadJSON(path)
```

`BuildDataPath` takes `scope = "project"` (default), `"global"` or `"map"`. Old pON files do not load. Keep old data with a one-off script on a copy of the database.

## Hooks

A schema's `SCHEMA:Method` functions become hooks automatically. Marauth reuses a few NutScript names and changes the arguments of others.

| NutScript hook | Marauth hook | Notes |
| --- | --- | --- |
| `InitializedSchema`, `InitializedPlugins` | `OnSchemaLoaded` (sh) | Fires once after the schema and its addons load |
| `PluginLoaded` | `OnAddonLoaded(addon)` (sh) | Fires after each addon |
| `PluginShouldLoad` | none | Return `false` from the addon's `boot.lua` |
| `DatabaseConnected` | `DatabaseConnected` (sv) | Same name |
| `NutScriptTablesLoaded`, `LoadData` | `OnDatabaseTablesReady` (sv) | Boot-time reads |
| `ShutDown` | `GM:ShutDown` (sv) | Engine hook |
| `CharacterLoaded`, `PlayerLoadedChar` | `OnCharacterLoaded(client, character)` (sv) | Fires when the character is embodied |
| `CanPlayerUseChar` | `CanPlayerUseCharacter(client, character)` (sv) | Return `false` to refuse |
| `CanPlayerCreateCharacter` | `CanPlayerCreateCharacter(client, createData)` (sv) | Return `false` with a reason |
| `OnCharCreated` | `OnCharacterCreated(client, character)` (sv) | No original payload |
| `OnCharVarChanged` | `CharacterStoredSyncVarChanged(character, key, value, previous)` (sh) | Stored sync vars only |
| `OnPlayerJoinClass` | `OnCharacterClassChanged(character, classIndex, prevClassIndex)` (sv) | Takes indices |
| `CanPlayerInteractItem` | `CanPlayerPerformItemAction(client, item, actionName)` (sv) | Gates action verbs |
| `OnPlayerInteractItem` | `OnItemUsed(player, definition, entry, rowID, bApplied)` (sv) | After `OnUse` |
| `CanPlayerDropItem` | `CanPlayerDropItem(client, definition, rowID)` (sv) | Same name, new arguments |
| `CanPlayerTakeItem` | `CanPlayerPickUpItem(client, entity)` (sv) | World pickups |
| `CanPlayerUseCommand` | `CanPlayerRunCommand(caller, def)` (sv) | Before the handler |
| `PlayerMessageSend` | `PlayerMessageSend(speaker, uniqueID, rawText, text, receivers, data)` (sv) | Can replace the text |
| `OnChatReceived` | `OnChatMessageAdded(speaker, uniqueID, text, data, args)` (cl) | Client side |
| `PlayerLoadout` | `OnCharacterLoadout(client, character)` (sv) | Starting kit |
| `PlayerSpawn` | `PlayerSpawn(client)` (sv) | Engine hook |
| `PlayerDisconnected` | `PlayerDisconnected(client)` (sv) | Same name |
| `CreateMenuButtons` | `CreateTabButtons(buttons)` (cl) | F1 tabs |
| `CanPlayerJoinClass`, `CanPlayerUseDoor`, `CharacterFlagCheck` | none | No counterpart |

## UI

### Menu tabs

### NutScript

```lua
hook.Add("CreateMenuButtons", "myschema.tab", function(tabs)
    tabs["Trade"] = "<html>...</html>"
end)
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
```

Entries take `title`, `description`, `icon`, `glyph`, `panel` (a vgui name) or `action`, and `order`. See [UI and HUD](../06-ui-and-hud.md).

### Fonts and colors

NutScript creates fonts with `surface.CreateFont` in a `LoadFonts` hook and reads them by name, such as `nutMediumFont`. Marauth registers named fonts with `marauth.fonts:Create(name, font, size)`, using `marauth.<context>.<style>` names. Call `marauth.fonts:Refresh()` to rebuild them.

NutScript reads a theme color with `nut.config.get("color")`. Marauth colors are constants such as `MARAUTH_COLOR_WHITE`, `MARAUTH_COLOR_GRAY` and `MARAUTH_COLOR_ERROR`, with no theme config. Use `ColorAlpha` for opacity.

### HUD bars

NutScript draws bars with `nut.bar.add(getValue, color, priority, identifier)`. Marauth has no bar API, so draw the bar as a HUD layer:

```lua
marauth.hud:RegisterLayer("myschema.stamina", {
    event = "HUDPaintStamina",
    shader = "none",
    order = 100,
})

function ADDON:HUDPaintStamina()
    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    draw.RoundedBox(4, 16, ScrH() - 32, 200, 8, MARAUTH_COLOR_WHITE)
end
```

`none` is the shipped identity shader. See [HUD](../../libraries/marauth/hud.md) before you add one.

## Systems to rebuild or replace

- **Doors** (`plugins/doors`): build as an addon. The framework has door reads only (`IsDoor`, `GetDoorPartner`, `IsLocked`).
- **Business and vendors**: player listings in `marauth.marketing`, workbenches in `marauth.crafting`. An NPC vendor is an addon.
- **Storage** (`plugins/storage`): `marauth.storage:RegisterType`.
- **Attributes, flags, recognition**: see the Characters section.
- **Stamina** (`plugins/stamina`): see [Stamina](../../libraries/marauth/stamina.md). `OnPlayerExhausted` and `OnPlayerRecovered` exist.
- **Area** (`plugins/area`): the zones addon (`gamemode/addons/zones`), with `OnZoneEntered(entity, zone)` and `OnZoneExited(entity, zone)`.
- **Third person, scoreboard, intro**: the framework ships its own (the `thirdperson` and `intro` addons and the scoreboard service). Do not port the NutScript versions.
- **Voice** (`plugins/newvoice`): `CanPlayerTransmitVoice` and `GetPlayerVoiceRange`.
- **Weapon raise** (`plugins/raiseweapons`): `PLAYER:IsWeaponRaised`, `SetWeaponRaised`, and `OnWeaponRaisedChanged`.
- **Typing** (`plugins/typing`): `PlayerTypingStateChanged`.
- **Spawns** (`plugins/spawns`): `PlayerSelectSpawn` and `OnPlayerSpawnSelected`.
- **Character select** (`plugins/multichar`): the marauth selection screen. Do not port the NutScript panels.
- **Death** (`plugins/permakill`, `deathscreen`): `OnPlayerRagdolled` and `OnPlayerCorpseFinalized`.
- **Plugin config** (`plugins/pluginconfig`): return `false` from `boot.lua` to skip an addon.
- **Logs** (`nut.log`): the in-game logs, `marauth.admin.logs`. Register a type with `marauth.admin.logs:RegisterType(id, { category, label, summary })` in a shared file, then record with `marauth.admin.logs:Add(id, payload)` on the server.

## Checklist

1. Start from `marauth-skeleton`. Set the manifest to `"base" "marauth"`, set `MARAUTH_CONFIG_DATABASE.prefix`, and use `DeriveGamemode("marauth")`.
2. Move factions and classes into `src/factions/` and `src/classes/`. Set `MARAUTH_CONFIG_DEFAULT_FACTION`, and replace `isDefault` with `whitelistId` where a faction must be gated.
3. Move items into `src/items/`. Turn `functions` into `actions`, consume callbacks into `OnUse`, and `isStackable` and `maxQuantity` into `stackable` and `maxStack`.
4. List every `registerVar` and choose its storage: stored sync var, private stored sync var, sync var or local sync var. Do this before porting any reads.
5. Move money to currency. Convert old balances with a one-off script on a copy of the database, never at runtime.
6. Move commands to `marauth.command:Add`. Type each argument, and map `adminOnly` and `group` to `bAdminOnly` and a privilege.
7. Move each plugin to `gamemode/addons/<name>/` with a `boot.lua`. Replace `sh_`, `sv_` and `cl_` prefixes with `shared/`, `server/` and `client/` folders.
8. Replace `netstream` with stock `net` strings registered by `util.AddNetworkString`, and replace net vars with sync vars. Check every payload on the server for type, range, distance and permission.
9. Replace `nut.db` with `marauth.database.tables`, `marauth.database:Table` and `marauth.mysql`. Replace `nut.data` with `WriteJSON` and `BuildDataPath`.
10. Rebuild the F1 tabs with `CreateTabButtons`, fonts with `marauth.fonts:Create`, bars as HUD layers, and colors with `MARAUTH_COLOR_*`.
11. Boot the server and read the console. A broken file logs a warning and the boot continues, so the log is the only sign.
