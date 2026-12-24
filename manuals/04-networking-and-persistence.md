# Networking and Persistence

Cross-realm messages go through `marauth.net`, never raw `net.Start` or `net.Receive`. The wrapper sends everything over one net string (`"marauth.net.msg"`), encodes payloads with the binary SFS serializer, queues sends so `net.Start` calls never overlap, and rate-limits clients per message name.

## Receiving

```lua
marauth.net:Hook("player.countryCode", function(client, code)
    if ( !isstring(code) or #code != 2 ) then return end

    client:SetSyncVar("countryCode", string.lower(code))
end)
```

Server callbacks receive `(client, ...)`. Client callbacks receive `(...)`. Registering the same name twice silently overwrites the first handler, so namespace names by feature: `"character.create"`, `"ambience.play"`, never a bare `"update"`.

Pass `bNoDelay = true` as the third argument to `:Hook` to skip the server-side cooldown (0.1 seconds per player per message name). Use it sparingly.

## Sending

On the server, `Start` takes `nil` for everyone, a player or a list of players. `StartOmit` sends to everyone except one target, and `StartPVS` and `StartPAS` send to the players near a position:

```lua
marauth.net:Start(nil, "name", ...)             -- broadcast
marauth.net:Start(client, "name", ...)          -- one player
marauth.net:StartPVS(position, "name", ...)     -- players in PVS
```

On the client, `marauth.net:Start("name", ...)` always goes to the server. Arguments are serialized as they are, so tables, vectors, angles and colors all round-trip. Large payloads are split and reassembled automatically.

## Validate everything

The server is the source of truth. Before acting on a payload, check its types (`isstring`, `istable`, `isnumber`), bound its lengths and check values against your own registries. The two-character guard above is that pattern in miniature. Never let a client-sent value reach persistence unvalidated.

## Entity sync vars

For entity state that clients should see, use sync vars instead of ad-hoc net messages. `ent:SetSyncVar` broadcasts to everyone, `client:SetLocalSyncVar` reaches only the owning player, and `ent:GetSyncVar(var, fallback)` works on both realms. Sync vars reach late joiners automatically. A net message you send by hand does not.

## SQL through marauth.database and marauth.mysql

Durable state (players, characters, inventories, items) lives in SQL behind `marauth.database`. The backend is SQLite by default and needs no setup. To use MySQL, set `MARAUTH_CONFIG_DATABASE` (module, host, credentials) in your schema's server config. Table creation fires `OnDatabaseTablesReady`, which is where any code that reads the database at boot belongs.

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
- Never call `net.Start("marauth.net.msg")` yourself. You would corrupt an in-flight queued message.
- One handler per message name. Grep before you name a new one.
- Client-visible per-player state goes in a sync var. Durable state goes in SQL or JSON.
- New durable field? Put it in the row's `data` JSON blob first, and add a real column only when you need to query or index by it.
- Per-player state that must survive a reconnect belongs in `character.data` or a column, never in a Lua global.
- Never write raw `sql.Query` outside the database service. You would lose the MySQL and SQLite abstraction and the prefix handling.
- Don't invent a fourth storage path.
