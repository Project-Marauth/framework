# Backporting

These guides help you bring a schema, plugin or module written for another Garry's Mod framework over to Marauth. Each one maps the other framework's concepts onto Marauth's, shows the same definition written both ways, and lists the systems that have no direct counterpart.

Read [Getting Started](../01-getting-started.md), [Creating a Schema](../02-creating-a-schema.md) and [Addons and File Loading](../03-addons-and-file-loading.md) first. The guides below assume you know where a Marauth schema keeps its factions, items and addons.

| Guide | Coming from |
| --- | --- |
| [From Clockwork](01-clockwork.md) | Clockwork by Cloud Sixteen: `Clockwork.*` libraries, plugins, `ITEM` and `COMMAND` objects. |
| [From NutScript](02-nutscript.md) | NutScript 1.x: `nut.*` libraries, plugins, character variables and item functions. |
| [From Helix](03-helix.md) | Helix: `ix.*` libraries, plugins, `ix.command`, `ix.chat` and the `mysql` query builder. |
| [From Parallax](04-parallax.md) | Parallax: `ax.*` libraries and modules. Marauth follows the same practices as Parallax, so this is the shortest path. |
| [From impulse](05-impulse.md) | impulse by vin: teams, sync vars, the single-character player model and ops. |
| [From DarkRP](06-darkrp.md) | DarkRP: jobs, custom entities and shipments, DarkRPVars and `darkrpmodification`. |

## How to port

Port in layers, and get each layer booting before you start the next.

1. **Inventory what you have.** List the factions or jobs, classes, items, commands, chat types, config values and plugins. Note every table the old code saved to.
2. **Start from the skeleton.** Copy `marauth-skeleton`, rename it and set its database prefix. Do not try to run old files unchanged inside Marauth.
3. **Move the data definitions.** Factions, classes and items are plain tables in every framework. Rewrite them into `src/factions/`, `src/classes/` and `src/items/` with Marauth's field names.
4. **Move the gameplay.** Each plugin or module becomes an addon under `gamemode/addons/<name>/`. Realm comes from its `shared/`, `server/` and `client/` folders, not filename prefixes.
5. **Rewire the plumbing.** Replace the old net library with stock `net`: register each string with `util.AddNetworkString`, send with `net.Start`, and read with `net.Receive`. Replace the old database layer with `marauth.database`, and loose `print` calls with `marauth.util:Print*`. See [Networking and Persistence](../04-networking-and-persistence.md).
6. **Rebuild the UI last.** Old derma rarely fits Marauth's menus. Use the shared fonts, colors and components described in [UI and HUD](../06-ui-and-hud.md).

## Item functions become actions

Every framework here has some form of item menu function that runs on the server: Clockwork's `customFunctions`, NutScript's and Helix's `ITEM.functions`, Parallax's actions and impulse's use names. In Marauth the menu verb is an entry in `ITEM.actions`, and it runs in two halves. `OnCanRun` and `OnRun` run on the client, in the inventory's inspect panel. `OnRun` asks the server to act with `marauth.inventory:RequestAction`, and the server runs `OnReceived` after its own checks:

```lua
ITEM.actions = {
    {
        name = "myschema.read",
        label = "Read",
        order = 15,
        OnCanRun = function(item, origin)
            return origin.kind == "backpack"
        end,
        OnRun = function(item, origin, ctx)
            marauth.inventory:RequestAction(ctx.rowID, "myschema.read")
        end,
        OnReceived = function(item, client, rowID)
            client:Notify("The page is blank.")
        end,
    },
}
```

Before `OnReceived` runs, the server confirms that the row is in the player's own inventory and fires `CanPlayerPerformItemAction(client, item, actionName)`. An optional `OnCanReceive` on the action can refuse as well. The server calls it as a method, so it receives `(action, item, client)`. Return `false` from `OnReceived`, optionally followed by a failure code and a reason, to reject the action. Put every rule that matters in `OnCanReceive` or `OnReceived`, never only in `OnCanRun`.

For the plain "use and consume" case you do not need an action at all. Give the item an `OnUse(client, entry, rowID)` method and it gets the Use verb from `base_consumable`.

## What never carries over

- **Player data.** Each framework stores characters, inventories and money in its own tables and formats. Marauth does not read them. If you must keep progress, write a one-off server script that reads the old rows and creates Marauth characters through the framework API, and run it once on a copy of the database.
- **Trust in the client.** Some older frameworks act on client-sent values without checking them. Every `net.Receive` handler you port must check types, ranges, distance and permission on the server again.
- **Global namespaces.** Do not recreate `Clockwork`, `nut`, `ix`, `ax`, `impulse` or `DarkRP` as compatibility shims. Put your own code on `marauth.<yourschema>` and call the Marauth API directly.

The style every ported file should follow is in [Code Style and Logging](../07-code-style-and-logging.md).
