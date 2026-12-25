# Manuals

These guides introduce you to Marauth. Read them in order: they go from "I have the files" to "I am shipping a schema with my own gameplay", and each one stays short so you can get through the whole path in an afternoon.

| Guide | What it covers |
| --- | --- |
| [Getting Started](01-getting-started.md) | What Marauth is, installing it, first boot, and where things live. |
| [Creating a Schema](02-creating-a-schema.md) | Building your own game from the skeleton: factions, classes, items, config and hooks. |
| [Addons and File Loading](03-addons-and-file-loading.md) | Packaging gameplay as addons, and how files are loaded into the right realm. |
| [Networking and Persistence](04-networking-and-persistence.md) | Sending data with `net` and the flood guard, and storing it through SQL, JSON and player options. |
| [Players, Characters and Inventories](05-players-characters-and-inventories.md) | The accessors you call for characters, items, equipment and failure codes. |
| [UI and HUD](06-ui-and-hud.md) | Fonts, colors, panels, menu tabs and the shader-backed HUD layers. |
| [Code Style and Logging](07-code-style-and-logging.md) | The GLua style every Marauth repo follows, and the framework printers. |
| [Framework Systems](08-framework-systems.md) | A tour of the systems Marauth already ships, so you build on them instead of beside them. |
| [Versioning and Releases](09-versioning-and-releases.md) | How every push becomes an `A.B.cc` release, and how to version your own schema. |

## Subcategories

Guides you only need for one job sit in their own subcategory, so the main path above stays short.

| Subcategory | What it covers |
| --- | --- |
| [Creating Content](creating-content/README.md) | Every field of factions, classes, items, commands, chat classes, options, storage, crafting and the other registries. |
| [Backporting](backporting/README.md) | Bringing a schema or plugin over from Clockwork, NutScript, Helix, Parallax, impulse or DarkRP. |

The manuals tell you how the pieces fit together. The generated [API Reference](../libraries/index.md), [Metatables](../meta/index.md) and [Hooks](../hooks/index.md) give every function's exact signature.
