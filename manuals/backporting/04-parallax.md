# From Parallax

Parallax (`ax.*` namespace, MIT, version 2.3.38 in the source you port from) is the closest relative to Marauth, which follows the same practices. Most concepts carry over under new names, so this is the shortest port in this section. The big differences: Marauth has no character variable registry and no currency registry, its items are typed rows with actions and stacking, and its addons use realm folders instead of filename prefixes.

## At a glance

| Parallax | Marauth |
| --- | --- |
| `ax` global table | `marauth` tables (no `ax` global) |
| `DeriveGamemode("parallax")` | `DeriveGamemode("marauth")` |
| `gamemode/schema/` | `gamemode/src/` |
| `modules/<name>/` with `MODULE` | `gamemode/addons/<name>/` with `ADDON` |
| `ax.util:Include(path, realm)` | `marauth.util:Include(path, realm, bForce)` |
| `ax.util:IncludeDirectory(dir, fromLua, toSkip, timeFilter)` | `marauth.util:IncludeDirectory(dir, fromLua, toSkip)` (no `timeFilter`) |
| `ax.faction:Get(id)` | `marauth.faction:Get(id)`, `GetByIndex(index)` |
| `FACTION.isDefault` | None. Use `MARAUTH_CONFIG_DEFAULT_FACTION` and `FACTION.whitelistId`. |
| `CLASS.faction` (index) | `CLASS.faction` (id or index) |
| `ITEM:AddAction(name, {...})` | `ITEM.actions = { {name, order, OnCanRun, OnRun} }` |
| Action `OnRun` returns `true` to remove the item | `ITEM:OnUse(client, entry, rowID)`, consumed unless `consumeOnUse = false` |
| `item:GetData` / `SetData` (per row) | `marauth.item.row:GetData(rowID)` / `UpdateData(rowID, data)` |
| `inventory:AddItem(class, data, callback)` | `client:GiveItem(class, count, data)` returns `bSuccess, rowIDs, code` |
| No player item shortcuts | `client:GiveItem`, `TakeItem`, `HasItem`, `CountItem`, `HasSpaceFor` |
| No stacking | `ITEM.stackable`, `ITEM.maxStack` |
| `ax.character:RegisterVar(name, def)` | None. Use `CHARACTER:GetStoredSyncVar` / `SetStoredSyncVar`. |
| `character:GetCurrency(uniqueID)`, `AddCurrency` | `CHARACTER:GetCurrency(currencyType?)`, `GiveCurrency(amount, currencyType?, reason?)` |
| `ax.currencies:Register(id, data)` | None. Currency types cannot be registered. |
| `ax.flag` | None. Use whitelists or privileges. |
| `adminOnly` / `player:IsAdmin()` | `bAdminOnly` / `client:HasPrivilege(id)` |
| `ax.command:Add(name, def)` | `marauth.command:Add(name, def)` |
| `ax.chat:Add(key, def)` | `marauth.chat:Add(uniqueID, def)` |
| `ax.config:Add` / `ax.config:Get` | `MARAUTH_CONFIG_*` globals |
| `ax.option:Add` / `Get` / `Set` | `marauth.option:Add`, `Get`, `Set` |
| `ax.net:Hook` / `ax.net:Start` | `net.Receive` / `net.Start`, with each string registered by `util.AddNetworkString` on the server |
| `ENTITY:SetRelay` / `GetRelay` | `ENTITY:SetSyncVar` / `GetSyncVar`. No global relay. |
| `ax.database:AddToSchema` and the global `mysql` builder | `marauth.database.tables`, `marauth.mysql`, `marauth.database:Table(key)` |
| `ax.data:Get` / `Set` | `marauth.util:ReadJSON` / `WriteJSON` with `BuildDataPath` |
| `player:Notify(text, "error", length)` | `client:Notify(text, MARAUTH_TYPE_ERROR, duration)` |
| `ax.util:Print*` | `marauth.util:Print*` |
| `PopulateTabButtons` (fills `buttons[key]`) | `CreateTabButtons` hook (appends entries) |
| `ax.font:CreateFamily` (`ax.<name>`) | `marauth.fonts:Create` (`marauth.<context>.<style>`) |
| `ax.theme` and glass helpers | None. Use `MARAUTH_COLOR_*`. |

## Layout

```text
Parallax schema                      Marauth schema
<schema>/                            <schema>/
  <schema>.txt  "base" "parallax"      <schema>.txt  "base" "marauth"
  gamemode/                            gamemode/
    init.lua    DeriveGamemode         init.lua    DeriveGamemode("marauth")
    schema/                              src/
      boot.lua  SCHEMA fields              boot.lua  SCHEMA fields
      factions/ classes/ items/            factions/ classes/ items/
      hooks/ config/ languages/            items/base/ hooks/ config/
      libraries/ meta/ core/ ...           config/maps/ core/ meta/ ...
    modules/<name>/boot.lua              addons/<name>/boot.lua
```

Parallax decides realm from the filename prefix everywhere. Marauth decides it from the prefix only outside an addon (the framework's `src/` and your schema's `src/`). Inside an addon, the `shared/`, `server/` and `client/` folders decide the realm, and filenames carry no prefix.

| Parallax file | Marauth location |
| --- | --- |
| `modules/x/libraries/sh_util.lua` | `addons/x/shared/util.lua` |
| `modules/x/hooks/sv_hooks.lua` | `addons/x/server/hooks.lua` |
| `modules/x/hooks/cl_hooks.lua` | `addons/x/client/hooks.lua` |
| `modules/x/interface/cl_panel.lua` | `addons/x/client/vgui/panel.lua` |
| `schema/hooks/sh_hooks.lua` | `src/hooks/sh_hooks.lua` (prefix still decides) |

A folder addon's `boot.lua` sets `ADDON.name`, `ADDON.description` and `ADDON.author`. The schema loader finds every addon under your schema's `gamemode/addons/` on its own, so there is no module list to keep. Marauth has no `rq_` prefix, so a file that must run before a sibling calls `marauth.addon:Require("name")`.

## Factions and classes

### Parallax

```lua
-- schema/factions/sh_citizen.lua
FACTION.name = "Citizen"
FACTION.description = "Ordinary residents."
FACTION.color = Color(120, 180, 255)
FACTION.isDefault = true
FACTION.models = {
    "models/humans/group01/male_07.mdl",
}

FACTION_CITIZEN = FACTION.index
```

### Marauth

```lua
-- src/factions/sh_citizen.lua
FACTION.name = "Citizen"
FACTION.description = "Ordinary residents."
FACTION.color = Color(120, 180, 255)
FACTION.abbreviation = "CIT"
FACTION.models = {
    "models/humans/group01/male_07.mdl",
}

FACTION_CITIZEN = FACTION.index
```

```lua
-- src/config/sh_general.lua
MARAUTH_CONFIG_DEFAULT_FACTION = FACTION_CITIZEN
MARAUTH_CONFIG_WHITELIST_ENABLED = true
```

- `isDefault` has no counterpart. The default faction comes from `MARAUTH_CONFIG_DEFAULT_FACTION`. A faction that needs a grant sets `FACTION.whitelistId`, and the gate is `MARAUTH_CONFIG_WHITELIST_ENABLED`.
- Whitelists are per character (`marauth.whitelist:Grant(character, whitelistID, granter)`). Parallax keeps them in `player:GetData("whitelists")`, which has no direct port.
- `FACTION.icon` goes to `team.SetUp` in both frameworks. Keep it a path string.
- `FACTION.max` is new. `marauth.faction:GetMaxPlayerCount` reads it.
- Parallax `GetDefaultName` and `CanBecome` have no Marauth counterpart. Use `OnCharacterFactionChanged` for reactions and an addon hook for gates.
- Classes: Parallax `ax.class:CanBecome` and the `CanPlayerBecomeClass` hook have no framework counterpart. The `npcs` addon uses that hook name with a different signature, so do not reuse it. Parallax ranks have no Marauth equivalent. Build a rank registry as an addon if you need one.

## Items

### Parallax

```lua
-- schema/items/sh_water_bottle.lua
ITEM.name = "Water Bottle"
ITEM.description = "A sealed bottle of water."
ITEM.model = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.width = 1
ITEM.height = 2

ITEM:AddAction("drink", {
    name = "Drink",
    CanUse = function(action, client, item)
        if ( client:Health() >= client:GetMaxHealth() ) then return false, "You are not thirsty." end
        return true
    end,
    OnRun = function(action, client, item)
        client:SetHealth(math.min(client:GetMaxHealth(), client:Health() + 5))
        return true
    end
})
```

### Marauth

```lua
-- src/items/sh_water_bottle.lua
ITEM.name = "Water Bottle"
ITEM.description = "A sealed bottle of water."
ITEM.model = "models/props_junk/garbage_plasticbottle003a.mdl"
ITEM.width = 1
ITEM.height = 2
ITEM.stackable = true
ITEM.maxStack = 4

function ITEM:OnUse(client, entry, rowID)
    local character = client:GetCharacter()
    if ( !character ) then return false end

    character:ModifyNeed(MARAUTH_NEED_THIRST, 10)
end
```

- Marauth picks `base_consumable` automatically when a definition has an `OnUse` function (`src/services/item/sh_item.lua:85-100`). `base_food` already carries `hunger`, `thirst`, `energy` and `health`, so many food items need no `OnUse`.
- `OnUse` returning `false` means not applied, and the row is kept. Any other return applies the item and consumes the row unless `ITEM.consumeOnUse = false`.
- Parallax `OnRun` returning `true` removes the item. A Marauth custom action removes its row on the server. `marauth.item.row:Delete(rowID)` returns `false` while a row is locked, so check the result.
- Marauth actions take `(item, origin, ctx)`, where `origin.kind` is `backpack`, `container`, `equipment` or `apparel`. They are menu verbs, not the use path (`src/services/item/sh_item.lua:181-216`). Actions run in two halves, see [Item functions become actions](README.md#item-functions-become-actions).
- Stacking: `stackable` allows stacks and `maxStack` caps them. Non-stackable items are forced to `maxStack = 1`. A stackable item with no `maxStack`, or one under 5, is set to `MARAUTH_DEFAULT_MAX_STACK` (32). Parallax items never stack, so choose a limit for each item you port.
- Size: Marauth has no weight field, only the grid footprint (`width`, `height`). Parallax `ITEM.weight` has no port.
- Per-row data: Parallax `item:GetData(key)` becomes `marauth.item.row:GetData(rowID).key`, which never returns `nil`. Marauth `ITEM:GetData` reads per-definition data, which is a different thing.
- Marauth items have no lifecycle methods such as `OnEquip` or `OnPickup`. Use the equip and wear hooks `OnItemEquipped` and `OnApparelWorn` (`src/services/inventory/sv_meta.lua:675`, `:858`), or the pickup hook in the table below.
- Equipment: a Parallax weapon becomes an item with `ITEM.equipSlot` (`primary`, `secondary`, `tertiary`, `armor` or `misc`) on `base_equipment`, equipped with `client:GiveItemEquipped(class, slotKey, miscIndex?, data?)`. Clothing uses `apparelSlot` on `base_apparel`.

## Characters and money

Marauth stores character data on the `CHARACTER` metatable (`marauth.character.meta`, `src/services/character/sh_character.lua:9`) through stored sync vars. There is no variable registry.

### Parallax

```lua
ax.character:RegisterVar("example", {
    field = "example",
    fieldType = ax.type.string,
    default = "",
})

local characterMeta = ax.character.meta
function characterMeta:GetExample()
    return self:GetData("example", false)
end
```

### Marauth

```lua
-- src/meta/sh_character.lua
function marauth.character.meta:GetExample()
    return self:GetStoredSyncVar("example", false)
end

function marauth.character.meta:SetExample(value)
    self:SetStoredSyncVar("example", value)
end
```

Money. Parallax registers currencies with `ax.currencies:Register`. Marauth ships one default currency (`default`, singular `dollar`, symbol `$`), and currency types cannot be registered. Admin commands read `marauth.currency.stored` directly.

```lua
-- Parallax
character:AddCurrency(25, "credits")

-- Marauth
character:GiveCurrency(25, "default", "starter purse")
```

- Marauth money calls take a reason. `GiveCurrency` fires `CanCharacterGiveCurrency` before it writes.
- `TakeCurrency` floors at zero. `marauth.currency:Transfer(sender, recipient, amount, callback)` moves money atomically.
- Marauth currency methods live on the character only.
- Flags (`ax.flag`) map to whitelists (`marauth.whitelist`) or usergroup privileges.
- Recognition maps to the recognition addon (`marauth.recognition:Introduce`, `Knows`, `IsConcealed`).
- Attributes map to progression skills (`marauth.progression:GiveSkillXP`, `GetSkillProgress`).

## Inventory

Marauth gives you shortcuts on the player and the character. Each mutator returns a success flag, a value and a failure code.

### Parallax

```lua
local inventory = character:GetInventory()
inventory:AddItem("water_bottle", { temperature = 4 }, function(itemObject) end)

if ( inventory:HasItem("water_bottle") ) then
    -- the character has one
end
```

### Marauth

```lua
local bSuccess, rowIDs, code = client:GiveItem("example_water", 2, { temperature = 4 })
if ( !bSuccess ) then
    client:Notify("No room: " .. tostring(code), MARAUTH_TYPE_ERROR, 5)
end

if ( client:HasItem("example_water") ) then
    client:TakeItem("example_water", 1)
end
```

| Failure code | Meaning |
| --- | --- |
| `NO_INVENTORY` | The player or character has no backpack |
| `NO_SPACE` | `AddItem` has no room |
| `UNKNOWN_CLASS` | The class is not registered |
| `NOT_ENOUGH` | `TakeItem` found fewer rows than `count` |
| `BUSY` | `AddItem` during an atomic exchange |
| `BLOCKED` | Equip, move or wear was refused |

`WRONG_KIND` is not a Marauth code. Some addon branches compare against it, but nothing returns it. Parallax reports failure as `false, reason` with a string. Marauth reports a code, so map codes to messages in your schema. `client:HasSpaceFor(class, count)` and `CountItem(class)` cover checks that Parallax does without a shortcut.

## Commands

Both frameworks call `OnRun(def, caller, ...)`. Most field names change.

### Parallax

```lua
ax.command:Add("PlyWhitelist", {
    description = "Whitelist a player for a faction.",
    adminOnly = true,
    arguments = {
        { name = "target", type = ax.type.player },
        { name = "faction", type = ax.type.string },
    },
    OnRun = function(def, client, target, faction)
        return "Done."
    end,
})
```

### Marauth

```lua
marauth.command:Add("PlyWhitelist", {
    description = "Whitelist a player for a faction.",
    bAdminOnly = true,
    arguments = {
        { name = "target", type = MARAUTH_TYPE.player },
        { name = "faction", type = MARAUTH_TYPE.string },
    },
    OnRun = function(def, caller, target, faction)
        return "Done."
    end,
})
```

- `adminOnly` becomes `bAdminOnly`, `superAdminOnly` becomes `bSuperAdminOnly`, and `alias` becomes `aliases`.
- `ax.type.*` becomes `MARAUTH_TYPE.*` (`player`, `character`, `number`, `text`, `string`, `bool`).
- Parallax `CanRun(def, caller)` becomes `CanRun(caller, ...)`. Check the argument order of each one you port.
- Marauth checks the privilege (default `command.<name>`) before `CanRun`. `MARAUTH_CONFIG_USERGROUP_PROVIDE_CAMI` controls whether Marauth provides CAMI.

## Chat

Both frameworks register a chat class with a key, a definition table, and `CanHear(this, speaker, listener, data)` and `CanSay` callbacks. Marauth adds an `OnRun` that returns the markup to display.

### Parallax

```lua
ax.chat:Add("gossip", {
    name = "Gossip",
    prefix = { "/gossip" },
    hearDistance = 120,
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
    spamPoints = 0.5,
    OnRun = function(this, speaker, text, data)
        return "<color=200,200,200>" .. speaker:GetDisplayName() .. " (quietly): " .. text
    end,
})
```

- `name` becomes `displayName`. Marauth already ships `ic`, `ooc`, `looc`, `me`, `it`, `yell`, `whisper`, `event`, `ac` and `roll`, so check before adding a duplicate.
- Send with `marauth.chat:Send(speaker, uniqueID, text, data?, receivers?)`.
- Length is capped by `MARAUTH_CONFIG_CHAT_MESSAGE_MAX` (512), and `spamPoints` feeds the spam check.

## Config and options

Marauth has no config service. Its config is a set of `MARAUTH_CONFIG_*` globals that you read directly. Put server-only values in `src/config/sv_general.lua` and per-map overrides in `src/config/maps/<map>.lua`.

```lua
-- Parallax
ax.config:Add("example_setting", ax.type.bool, true, { category = "Example" })
local bOn = ax.config:Get("example_setting")

-- Marauth: src/config/sh_general.lua
MARAUTH_CONFIG_EXAMPLE_SETTING = true

-- Marauth: elsewhere
local bOn = MARAUTH_CONFIG_EXAMPLE_SETTING
```

Options are per client. Marauth takes a type string and a `category`, `name` and `description`:

```lua
marauth.option:Add("ui.compactChat", "boolean", false, {
    category = "Interface",
    name = "Compact chat",
    description = "Show chat lines without the speaker's name on a second line.",
})

local bCompact = marauth.option:Get("ui.compactChat", false)
```

On the server, pass the client first: `marauth.option:Get(client, "ui.compactChat", false)`. Localization has no Marauth counterpart. Write strings directly.

## Networking

Parallax's `ax.net` calls map to stock `net` in Marauth. Each message has its own string, registered once on the server with `util.AddNetworkString`. Each value is written and read by hand, in the same order. Validate every payload on the server.

### Parallax

```lua
ax.net:Hook("example.setLevel", function(client, level)
    client:SetData("level", level)
end)

ax.net:Start("example.setLevel", 5)
```

### Marauth

```lua
-- Server: register the string in the strings file of the feature that owns it
util.AddNetworkString("example.setLevel")

-- Server: the receiver
net.Receive("example.setLevel", function(len, client)
    local level = net.ReadUInt(4)
    if ( level > 10 ) then return end

    local character = client:GetCharacter()
    if ( !character ) then return end

    character:SetStoredSyncVar("level", level)
end)

-- Client
net.Start("example.setLevel")
    net.WriteUInt(5, 4)
net.SendToServer()
```

- Only names that start with `marauth.` are covered by the flood guard. `example.setLevel` has no prefix, so it gets no cooldown and no budget. A schema string either uses the `marauth.` prefix or limits its own calls in the receiver.
- The flood guard checks only messages that clients send. For a `marauth.` name, a second message inside `MARAUTH_CONFIG_NET_COOLDOWN` (0.1 s) is dropped, not queued. Each player is also held to `MARAUTH_CONFIG_NET_BUDGET` (120) messages a second across all names.
- For a message a client sends on its own clock, such as held keys, call `marauth.flood:Exempt("marauth.<name>")`. It skips the cooldown but still counts against the budget.
- Stock net has no `StartOmit`, `StartPVS` or `StartPAS`. Call `net.Start`, write the values, then send with `net.SendOmit(client)`, `net.SendPVS(pos)` or `net.SendPAS(pos)`.
- A handler that acts on another player or a world entity must also check distance. Staff actions must check `client:HasPrivilege(id)`.
- Entity relay (`ent:SetRelay(name, value, bNoNetworking, recipients)`) becomes `ent:SetSyncVar(var, value, syncType?, recipientArg?)`, where `syncType` is a `MARAUTH_SYNC_TYPE_*` constant. Read with `ENTITY:GetSyncVar(var, fallback)`. Marauth has no global relay, so store global values on an entity or in a JSON file.

## Persistence

Marauth declares each table in `marauth.database.tables` and queries through `marauth.mysql`, using the name returned by `marauth.database:Table(key)`. That name carries your schema's prefix.

### Parallax

```lua
ax.database:AddToSchema("ax_characters", "description", ax.type.text)

local query = mysql:Select("ax_items")
query:Where("id", itemID)
query:Callback(function(result, status) end)
query:Execute()
```

### Marauth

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

local query = marauth.mysql:Select(marauth.database:Table("myschema_stash"))
query:Where("characterID", characterID)
query:Callback(function(result, status)
    if ( status == false ) then
        marauth.util:PrintError("Stash query failed: " .. tostring(result))
    end
end)
query:Execute()
```

- JSON: Parallax `ax.data:Get(key, default, { scope = "map" })` becomes `marauth.util:ReadJSON(path)`, with `path` from `marauth.util:BuildDataPath(key, { scope = "map" })`. `ax.data:Set` becomes `WriteJSON`. Marauth scopes are `project` (default), `global` and `map`, but the root folder is `marauth/`, not the gamemode folder name.
- Use `marauth.database:Batch(statements, callback)` for atomic writes and `Defer(sqlText, parameters)` for buffered writes. Nothing waits on `Defer`.
- The connection comes from `MARAUTH_CONFIG_DATABASE`, which `data/marauth/database.json` can override. Parallax reads `gamemodes/<schema>/database.yml`.
- Run boot-time reads from `OnDatabaseTablesReady`.
- Give a column only to data you query or index. Keep everything else in a JSON `data` column.

## Hooks

| Parallax hook | Marauth hook | Notes |
| --- | --- | --- |
| `PlayerLoadedCharacter(client, character, previous)` | `OnCharacterLoaded(client, character)` | Server. No previous character. |
| `PlayerUnloadedCharacter(client, character)` | `PreCharacterUnloaded(client, character)` | Server, before the unload. The client has `OnCharacterUnloaded`. |
| `PlayerCreatedCharacter(client, character)` | `OnCharacterCreated(client, character)` | Server. |
| `PlayerDeletedCharacter(client, id)` | `OnCharacterDeleted(client, charID, character)` | `client` may be nil. |
| `CanPlayerLoadCharacter(client, character, previous)` | `CanPlayerUseCharacter(client, character)` | Return `false` to refuse. |
| `CanCreateCharacter(client, payload)` | `CanPlayerCreateCharacter(client, createData)` | Return `false, reason` to refuse. |
| `CanPlayerBecomeFaction(factionTable, client)` | `CanCreateCharacterInFaction(client, index)` | Runs only for a non-default faction. |
| `OnCharacterFactionChanged(character, value, previous, ...)` | `OnCharacterFactionChanged(character, factionIndex, prevFactionIndex)` | Fires from `JoinFaction`. |
| `OnCharacterClassChanged(character, value, previous, ...)` | `OnCharacterClassChanged(character, classIndex, prevClassIndex)` | Fires from `JoinClass`. |
| `CharacterDataChanged(char, name, key, value)` | `CharacterStoredSyncVarChanged(character, key, value, previous)` | Per stored key. |
| `PlayerLoadout(client)` | `OnCharacterLoadout(client, character)` | Runs for gear after the character loads. |
| `PlayerSpawn(client)`, `PlayerReady(client)`, `PlayerDisconnected(client)` | Same names | Engine-level GM hooks. |
| `CanPlayerInteractItem(client, item, action, context)` | `CanPlayerPerformItemAction(client, item, actionName)` | No context argument. |
| `OnPlayerItemTake(client, entity, item)` | `OnItemPickedUp(client, definition, rowCount, extras, entity)` | Pickup from the world. |
| `CanTransferItem(...)` | None | Nearest: `CanPlayerPickUpItem(client, entity)`. |
| `CanPlayerRunCommand(caller, def)` | `CanPlayerRunCommand(caller, def)` | Same shape. |
| `CanPlayerSendMessage(speaker, chatType, text, data)` | `CanPlayerSendMessage(speaker, uniqueID, text, data)` | Same shape. |
| `OnSchemaLoaded()` | `OnSchemaLoaded()` | Same. |
| `OnModuleLoaded(MODULE)` | `OnAddonLoaded(addon)` | Once per addon. |
| `OnZoneEntered(client, zone)` | `OnZoneEntered(entity, zone)` (zones addon) | `OnZoneExited` takes the same arguments. |
| `OnDatabaseTablesCreated()` | `OnDatabaseTablesReady()` | Also `OnDatabaseTablesFailed`. |
| `OnConfigChanged` / `OnOptionChanged` | None for config. Options take `OnChanged(oldValue, newValue)` in their `data`. | |
| `HUDPaint()`, `HUDShouldDraw(name)` | `GM:HUDPaint()`, `GM:HUDShouldDraw(name)` | Same names. |

## UI

Tabs. Parallax fills a table keyed by tab name. Marauth appends entries in the `CreateTabButtons` hook, and each entry takes `title`, `description`, `glyph`, `order`, and either `panel` (a vgui name) or `action` (a function).

```lua
-- Parallax
hook.Add("PopulateTabButtons", "myschema.trade", function(buttons)
    buttons["trade"] = { Populate = function(this, panel) end }
end)

-- Marauth
hook.Add("CreateTabButtons", "myschema.tab.trade", function(buttons)
    buttons[#buttons + 1] = {
        title = "Trade",
        description = "Browse listings.",
        glyph = "coins",
        panel = "marauth.tab.myschema_trade",
    }
end)
```

Help pages use `CreateHelpTabs(tabs)`.

Fonts. Parallax makes `ax.<name>` families with `ax.font:CreateFamily`. Marauth uses `marauth.fonts:Create(name, font, size, additional?)` with names like `marauth.chat.text`. Sizes scale through `ScreenScaleH`.

Colors. Parallax's theme helpers (`ax.theme:Get`, `DrawGlassPanel`) have no counterpart. Use the `MARAUTH_COLOR_*` constants in `src/ui/sh_colors.lua`, and `ColorAlpha` for opacity.

HUD. Both draw in `HUDPaint`. Marauth can also route a named layer through a shader with `marauth.hud:RegisterLayer(id, { event, shader, order })`. Shader ids include `none`, `curve`, `crt`, `hologram`, `glass`, `glitch` and `focus`.

Menus. Build them on `marauth.kit`, not on the `ax.*` derma panels. Read [UI and HUD](../06-ui-and-hud.md) first.

## Systems to rebuild or replace

- **Admin module:** the admin addon, with privileges (`marauth.usergroup`) and CAMI mirroring.
- **Animations (ARC9, WOS):** the animation service and the `GetPlayerPose` hook. Confirm the bridge you need.
- **Chatbox:** built into the chat service (`src/services/chat/`).
- **Containers:** `marauth.storage:RegisterType` and `RegisterEntityBinding`.
- **Currencies:** built in (`marauth.currency`), with the default currency only.
- **Doors:** build as an addon. Marauth has only the engine door helpers (`ENTITY:IsLocked`, `IsDoor`, `GetDoorPartner`).
- **Map scenes, weapon safety, third person, proximity, 3D text, join security, spawn save, intro, environment (`ax.ENV`):** build as addons.
- **Recognition:** the recognition addon.
- **Spawns:** the spawn service (`marauth.spawn`, faction `spawns`, `PlayerShouldSelectSpawn`, `OnPlayerSpawnSelected`).
- **Vendors:** no vendor NPC. Use market listings (`marauth.marketing`) or crafting (`marauth.crafting`).
- **Zones:** the zones addon, with `OnZoneEntered` and `OnZoneExited`.
- **Movement:** `PLAYER:ApplyMovementSpeeds` and the stamina service (`marauth.stamina`).
- **PAC3:** the PAC service (`marauth.pac`).
- **Voice:** the voice service (`CanPlayerTransmitVoice`, `GetPlayerVoiceRange`).

## Checklist

1. Copy `marauth-skeleton`, rename it, set `MARAUTH_CONFIG_DATABASE.prefix`, and use `DeriveGamemode("marauth")` in `init.lua` and `cl_init.lua`.
2. Write `<schema>.txt` with `"base" "marauth"`. Move factions to `src/factions/`, classes to `src/classes/`, and items to `src/items/`.
3. Replace `isDefault` with `MARAUTH_CONFIG_DEFAULT_FACTION`, and move whitelists to `FACTION.whitelistId` and `marauth.whitelist:Grant`.
4. Rewrite each Parallax action as `ITEM:OnUse` or an `ITEM.actions` entry. Set `stackable` and `maxStack` on every item.
5. Turn each character variable into a stored sync var with accessors on `marauth.character.meta`. Move money calls to `GiveCurrency`, `TakeCurrency` and `SetCurrency`, with a reason.
6. Rewrite `inventory:AddItem` and `:HasItem` as `client:GiveItem`, `client:HasItem` and `client:TakeItem`, and handle the failure codes above.
7. Move each `modules/<name>/` to `gamemode/addons/<name>/` with a `boot.lua`. Move prefixed files into `shared/`, `server/` and `client/`.
8. Replace `ax.net` with stock `net`, registering each string with `util.AddNetworkString` on the server. Replace `SetRelay` with `SetSyncVar`, and the `mysql` builder with `marauth.mysql` and `marauth.database:Table`. Validate every payload on the server.
9. Rewrite tabs and fonts with `CreateTabButtons`, `marauth.fonts:Create` and `MARAUTH_COLOR_*`. Replace theme helpers with plain drawing.
10. Replace `ax.util:Print*` with `marauth.util:Print*`, and drop `timeFilter` from `IncludeDirectory`.
11. Test each addon on a copy of your server, and check the realm of each file and the boot log.

Read [Addons and File Loading](../03-addons-and-file-loading.md), [Players, Characters and Inventories](../05-players-characters-and-inventories.md) and [Networking and Persistence](../04-networking-and-persistence.md) before you start. API pages: [item](../../libraries/marauth/item.md), [faction](../../libraries/marauth/faction.md), [class](../../libraries/marauth/class.md), [character](../../libraries/marauth/character.md), [inventory](../../libraries/marauth/inventory.md), [command](../../libraries/marauth/command.md), [chat](../../libraries/marauth/chat.md), [option](../../libraries/marauth/option.md), [net](../04-networking-and-persistence.md#receiving), [database](../../libraries/marauth/database.md), [currency](../../libraries/marauth/currency.md) and [util](../../libraries/marauth/util.md). Hook index: [hooks](../../hooks/index.md).
