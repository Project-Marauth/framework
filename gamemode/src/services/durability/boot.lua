-- Loads after `item` and `inventory` (tier "low"): the ITEM accessors in `sh_meta.lua` hang off `marauth.item.meta`, which does not exist until the item service has run, and the wear hooks read the item registry the inventory mutators populate.
SYSTEM.tier = "lowest"

---@class marauth.durability
--- Item condition. Every inventory row whose item can wear carries a percentage inside its own `marauth_items.data` blob, so two instances of the same class age independently and a row's condition follows it through equip, drop, pickup, storage and a server restart without any of those paths knowing the system exists. Work charges the row through `:Consume(rowID, context, ...)`, where the context names what was done and the item states what that costs it; reaching zero breaks the row permanently, which strips it out of its slot, bars it from ever being equipped, worn or used again, and leaves it sitting in the inventory as a broken object.
---@field values table Client-only mirror of `{ rowID = condition }` for every row the local player holds. Empty on the server, where the authoritative value is read straight off the row cache instead.
marauth.durability = marauth.durability or {}
marauth.durability.values = marauth.durability.values or {}
