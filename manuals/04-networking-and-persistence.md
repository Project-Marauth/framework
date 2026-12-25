# Networking and Persistence

Cross-realm messages use Garry's Mod's own `net` library: `net.Start`, `net.Write*`, `net.Read*` and `net.Receive`. Marauth adds no wrapper around it. What it adds is a naming rule and a server-side flood guard.

## Network strings

Every message has its own string, named `marauth.<feature>.<action>`, such as `marauth.radio.frequency`. Register each one once, on the server, in the strings file of the feature that owns it:

| Owner | File |
| --- | --- |
| A framework service | `gamemode/src/services/<name>/sv_network_strings.lua` |
| An addon | `gamemode/addons/<name>/server/network_strings.lua` |
| A scripted entity | its own `init.lua` |

```lua
util.AddNetworkString("marauth.player.countryCode")
```

Sending on a string that was never registered fails, so add the registration in the same change as the first `net.Start`.

## Receiving

```lua
net.Receive("marauth.player.countryCode", function(len, client)
    local code = net.ReadString()
    if ( !string.match(code, "^%a%a$") ) then return end

    client:SetSyncVar("countryCode", string.lower(code))
end)
```

Server receivers get `(len, client)`, and client receivers get `(len)`. Read the values in the order and with the bit counts they were written with. Registering the same string twice silently replaces the first receiver, so name strings by feature, never a bare `"update"`.

## Sending

```lua
net.Start("marauth.radio.incoming")
    net.WriteString(text)
net.Send(client)
```

On the server, finish with `net.Send(target)` for a player or a list of players, `net.Broadcast()` for everyone, `net.SendOmit(client)` for everyone but one, or `net.SendPVS(position)` and `net.SendPAS(position)` for the players near a position. On the client, finish with `net.SendToServer()`.

Prefer typed writers such as `net.WriteUInt` and `net.WriteBool`. `net.WriteTable` is fine for rare, irregular payloads. One message holds at most 64 KB, so split larger data over several messages.

## Flood guard

`marauth.flood` checks every client message whose string starts with `marauth.` before its receiver runs. Each player gets a cooldown per string (`MARAUTH_CONFIG_NET_COOLDOWN`, 0.1 seconds) and a budget across all of them (`MARAUTH_CONFIG_NET_BUDGET`, 120 messages a second). Messages over either limit are dropped, and `OnNetFloodDetected` fires when a player goes over the budget.

A message that a client sends rapidly by design, such as held input, can skip the cooldown but not the budget:

```lua
marauth.flood:Exempt("marauth.radio.transmit")
```

Strings with any other prefix are not guarded, so give them a cooldown of their own.

## Validate everything

The server is the source of truth. Before acting on a payload, check its types (`isstring`, `istable`, `isnumber`), bound its lengths and check values against your own registries. The two-letter check above is that pattern in miniature. Reading past the end of a message returns a default value instead of failing, so never trust the shape of what arrives. Never let a client-sent value reach persistence unvalidated.

## Entity sync vars

For entity state that clients should see, use sync vars instead of ad-hoc net messages. `ent:SetSyncVar` broadcasts to everyone, `client:SetLocalSyncVar` reaches only the owning player, and `ent:GetSyncVar(var, fallback)` works on both realms. Sync vars reach late joiners automatically. A net message you send by hand does not.

## SQL through marauth.database and marauth.mysql

Durable state (players, characters, inventories, items) lives in SQL behind `marauth.database`. The backend is SQLite by default and needs no setup. To use MySQL, install the [mysqloo](https://github.com/FredyH/MySQLOO) binary module and put the connection in `garrysmod/data/marauth/database.json`, which stays out of your repository:

```json
{ "module": "mysql", "host": "127.0.0.1", "port": 3306, "username": "", "password": "", "database": "marauth" }
```

The same keys can be set in `MARAUTH_CONFIG_DATABASE` in your schema's server config. Table creation fires `OnDatabaseTablesReady`, which is where any code that reads the database at boot belongs.

The core tables are `players` (keyed by `steamID64`), `characters`, `inventories`, `items` and `storage`. Each one has a `data` column of JSON for per-row fields.

Each schema can scope its tables with `MARAUTH_CONFIG_DATABASE.prefix`, set once in the server `init.lua` (see [Creating a Schema](02-creating-a-schema.md)). With prefix `marauth_myschema`, `characters` resolves to `marauth_myschema_characters`. Never hardcode a table name. Call `marauth.database:Table("characters")` instead.

`marauth.database` owns the tables, the prefix and batched writes (`:Table`, `:Batch`, `:Defer`). Queries themselves are built with the server-only `marauth.mysql` builder:

```lua
local query = marauth.mysql:Select(marauth.database:Table("characters"))
query:Where("id", characterID)
query:Callback(function(result, status)
    if ( status == false ) then return end

    PrintTable(result)
end)
query:Execute()
```

Every database call is asynchronous and takes a callback. Never block on a result.

```lua
query:Callback(function(result, status)
    if ( status ) then return end

    marauth.util:PrintError("Query failed: " .. tostring(result))
end)
```

## JSON under DATA

For cached configs, per-map files and developer dumps, use the `marauth.util` JSON helpers:

```lua
local path = marauth.util:BuildDataPath("zones", { scope = "map" })
marauth.util:WriteJSON(path, zoneTable)
local restored = marauth.util:ReadJSON(path)  -- nil when missing, not an error
```

Scopes are `"project"` (the default), `"global"` (shared across gamemodes) and `"map"` (per map). See [marauth.util](../libraries/marauth/util.md) for signatures.

## Player options

Per-player preferences that persist but do not need database columns go through `marauth.option`. Options registered there get settings UI, persistence and replication for free.

## Rules

- Server writes to SQL. Clients never touch `marauth.database`.
- One receiver per network string. Search the code before you name a new one.
- Check permission, distance and ownership on the server for every message, even when the menu already hides the button.
- Client-visible per-player state goes in a sync var. Durable state goes in SQL or JSON.
- New durable field? Put it in the row's `data` JSON blob first, and add a real column only when you need to query or index by it.
- Per-player state that must survive a reconnect belongs in `character.data` or a column, never in a Lua global.
- Never write raw `sql.Query` outside the database service. You would lose the MySQL and SQLite abstraction and the prefix handling.
- Don't invent a fourth storage path.
