# Code Style and Logging

Every Marauth repo (framework, schemas and addons) follows one strict GLua style. Code that works but breaks these rules still needs fixing. Log through the framework printers, never bare `print`, `MsgC` or `ErrorNoHalt`.

## Style

- 4 spaces, no tabs. `end` goes on its own line, with one statement per line.
- Calls and definitions have no inner spaces: `print(value)`, `func()`, `tbl = {}`, `function foo(arg1, arg2)`.
- Conditions keep spaces inside the parentheses: `if ( a == b ) then`. Calls inside a condition stay unspaced: `if ( !IsValid(client) ) then return end`.
- Locals and fields are `lowerCamelCase`, with a `b` prefix on booleans (`bNoNetworking`). Functions and methods are `PascalCase`. True constants are `SCREAMING_SNAKE_CASE`, such as `MARAUTH_COLOR_*`.
- Files are `lower_snake_case.lua`. Framework files carry a realm prefix (`sh_`, `cl_`, `sv_`), while addons use realm folders (see [Addons and File Loading](03-addons-and-file-loading.md)).
- Use `:` when the function takes `self` and `.` for static helpers. Do not mix the two in one API.
- Use `!` and `!=`, not `not` and `~=`. Use `IsValid()` for entities and `isstring`, `istable` and friends instead of `type()`.
- Prefer guard clauses and early returns to nesting. Public behavior lives in named functions, and hooks delegate to them:

```lua
hook.Add("PlayerSpawn", "MyAddon.PlayerSpawn", function(client)
    myAddon:HandlePlayerSpawn(client)
end)
```

- Put a blank line before and after any multi-line block, and after a run of one-line guards.
- Net strings are namespaced (`"myfeature.action"`), and every payload is validated on the server (see [Networking and Persistence](04-networking-and-persistence.md)).

## Comments and docs

- Public functions get GLuaLS `---@` annotations above them. The [API reference](../libraries/index.md) is built from these.
- Every doc line starts with `---`. Use `---@realm`, `---@param name type desc` and `---@return type desc`. Use `---@class marauth.<name>` on a library table and `---@field` for stored fields. Do not use ldoc tags such as `-- @param`.
- Prose stays on one line however long it is. Docs must match behavior.
- No comments inside a function body. Put the reasoning in the doc block above the function, or leave it out. A `---@type` annotation on a local is the only exception.

```lua
--- Adds an item to the player's inventory.
---@realm server
---@param client Player The target player.
---@return boolean success Whether the item was added.
function inventory:AddItem(client)
end
```

## Printers

All five live on `marauth.util`, and each prefixes its output with `[MARAUTH]`:

| Call | Color | Use it for |
| --- | --- | --- |
| `marauth.util:Print(...)` | blue | Information that is always visible |
| `marauth.util:PrintSuccess(...)` | green | Confirmations, such as an addon loading |
| `marauth.util:PrintWarning(...)` | orange | A recoverable problem. Prefer it over `ErrorNoHalt`. |
| `marauth.util:PrintError(...)` | red, with stack trace | A non-recoverable problem. It never throws. |
| `marauth.util:PrintDebug(...)` | gray | Chatty output. Shown only when `developer` is on and `marauth_debug_realm` covers the realm (1 client, 2 server, 3 both). |

## Error philosophy

Framework-internal problems log a warning or an error and return `false` or `nil`. They do not throw. When you load code dynamically or run a user-supplied callback, wrap it in `pcall` and route failures through `PrintWarning`:

```lua
local bSuccess, err = pcall(optionalCallback, arg)
if ( !bSuccess ) then
    marauth.util:PrintWarning("my_feature: callback failed: " .. tostring(err))
end
```

Reserve `error(...)` for when continuing would corrupt state. If you are about to call it, reconsider.

## Events for server logs

Printers are for whoever reads the console. Anything that needs a lasting record, such as the Relay addon, listens for events instead. Each event fires on the server only after the change has succeeded, so a listener can trust what it is told. None of them fire every frame. A few examples:

- `OnCharacterCurrencyChanged(character, currencyType, value, previous, reason)`: a balance moved, including through `/setchardata`.
- `OnCurrencyTransferred(sender, recipient, amount)`: a transfer between two characters committed.
- `OnPlayerKicked(client, reason, source)`: fires just before the engine drops the player.
- `OnBanIssued(entry, staff)`: the ban list changed. The entry can hold an address, so pick the fields you forward.

The full list is in the [hooks reference](../hooks/index.md). Keep listeners cheap. A listener that does real work on every event should count or throttle instead.

## Conventions

- Tag messages with a short prefix, such as `[DB]`, `[NET]` or the addon name (`[access]`).
- Keep `Print` quiet. Anything chatty goes through `PrintDebug`.
- Database callbacks receive `(result, status)`. Log `PrintSuccess` when the status is good and `PrintError` with the result otherwise (see [Networking and Persistence](04-networking-and-persistence.md)).
