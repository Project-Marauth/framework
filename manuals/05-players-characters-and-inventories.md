# Players, Characters and Inventories

The framework extends the Player metatable and defines its own Character and Inventory classes. Always go through the accessor methods, and never read or write internals like `client.marauth.character`. The full method lists are in the [Player Meta](../meta/player.md), [Character Meta](../meta/character.md) and [Inventory Meta](../meta/inventory.md) references.

## Characters

A player owns a list of characters and has at most one active:

```lua
local character = client:GetCharacter()  -- active character, or nil
local all = client:GetCharacters()       -- loaded list, or {}
```

Character accessors include `:GetID()`, `:GetName()`, `:GetModel()`, `:GetSkin()` and `:GetStoredSyncVar(key, default)`, which reads the per-character `data` blob saved to the database. Write it with `:SetStoredSyncVar(key, value)` on the server. On the server, `client:SetCharacter(character)` activates a character, applies its model and skin, and broadcasts the change. A player without a loaded character gets `nil` from `GetCharacter()`, so most gameplay code should return early.

## Character slots

Players pick between their characters on the selection screen, which the main menu's Play button opens. A player with no characters skips both screens and lands on the creator. The number they may own comes from `client:GetCharacterLimit()`. The server resolves it from `MARAUTH_CONFIG_CHARACTER_LIMIT` through the `GetCharacterLimit` hook and clamps it to `MARAUTH_CONFIG_CHARACTER_LIMIT_MAX`:

```lua
hook.Add("GetCharacterLimit", "myschema.donatorSlots", function(client, base)
    if ( client:IsUserGroup("donator") ) then return base + 2 end
end)
```

The server is the only authority. It sends the number on `PlayerReady` and again when `OnPlayerUsergroupChanged` fires, and it re-validates every `character.create` payload before saving. Never gate anything on the client-side value.

Two optional gates, both closed by default, sit alongside it. `CanCreateCharacterInFaction(client, factionIndex)` returns `true` to allow a faction other than `MARAUTH_CONFIG_DEFAULT_FACTION`. `CanPlayerUseCharacter(client, character)` returns `false` to refuse a load, for bans, whitelists or event lockouts.

## Switching characters

Switching goes through the main menu. `client:SetCharacter` alone would swap the model and inventory out from under a live player, so `character.load` refuses any id other than the active one. To play someone else, the player leaves their character with the **Main menu** button at the foot of the F1 rail. The server allows this only when `marauth.character:CanLeave(client)` does, meaning the player is not dead, down or restrained and no `CanPlayerLeaveCharacter` listener refuses. It then saves the character, returns the player to selection and fires `OnPlayerLeftCharacter(client, character)`.

## Deleting a character

`marauth.character:Delete(character, callback)` is the only supported way to destroy one. It removes the worn and equipped rows, the backpack rows, the inventory, any storage records keyed to the character and finally the character row. It then fires `OnCharacterDeleted(client, charID, character)`, where `client` is nil when the owner is offline. Listeners that need the character's data before it goes use `PreCharacterDeleted(character)` instead. Deletion refuses a character that is currently embodied.

## Player timers

For anything timed and tied to a player, use the player timer helpers instead of raw `timer.Create`. They are namespaced by SteamID64 and cleaned up when the player leaves:

```lua
client:CreateTimer("myfeature.drip", 5, 0, function() end)
client:RemoveTimer("myfeature.drip")
```

## Items: use the shortcuts

Prefer the player and character shortcuts over reaching into the inventory yourself. They resolve the character, validate the inventory and forward to the right mutator. Both Player and Character have them. Reads work on both realms and mutators are server only. Every mutator returns `(bSuccess, value, code)`, where `code` is the failure reason when `bSuccess` is false:

```lua
client:HasItem("example_water")                 -- boolean
client:CountItem("example_water")               -- number
client:HasSpaceFor("example_water", 3)          -- boolean
local bSuccess, rowIDs, code = client:GiveItem("example_water", 2)
client:TakeItem("example_water", 1)
client:GiveItemEquipped("pistol", "secondary")  -- create and equip, skipping the backpack
client:GiveItemWorn("uniform", "torso")         -- same for apparel
```

## Equipment and apparel

Equipment slots are `primary`, `secondary`, `tertiary`, `armor` and `misc`. Apparel slots are `head`, `face`, `eyes`, `torso`, `hands`, `legs` and `feet`. Slots store bare row ids, and the resolvers follow row id to class to definition so you never have to. Apparel mirrors this with `:GetApparelClass`, `:GetWornItem` and `:IterApparel`:

```lua
local definition, rowID, data = client:GetEquippedItem("secondary")

for slotKey, miscIndex, definition, rowID, data in character:IterEquipment() do
    -- every occupied equipment slot, misc branch included
end
```

## Failure codes

When a mutator fails, the third return names why: `NO_INVENTORY`, `NO_CHARACTER`, `UNKNOWN_CLASS`, `NO_SPACE`, `NOT_ENOUGH`, `BLOCKED`, `BAD_SLOT`, `WRONG_SLOT`, `SLOT_OCCUPIED`, `NOT_EQUIPPED`, `NOT_WORN`, `NO_SUCH_ROW`, `NO_SUCH_ITEM`, `INSERT_FAILED`, `UNEQUIP_BLOCKED`, `ISSUED_NO_UNEQUIP`, `ITEM_BROKEN` and `BUSY`. Reuse this vocabulary in your own messages instead of inventing a parallel one.

## When to drop down a level

Use the `INVENTORY:*` mutators (`:AddItem`, `:RemoveRow`, `:Equip`, `:Wipe`, grid moves, `:Sort`) only when you already hold an inventory handle, such as in a storage container or world entity. Use the server-only `marauth.item.row:*` helpers when you have a row id and no slot context.

## Staff inventory commands

Inventory commands such as `/giveitem`, `/takeitem` and `/invlist` appear under **Inventory** in command help. They need admin access by default, and each has its own `command.<name>` privilege. Commands that change another player's items respect staff immunity.

## Rules

- Meta methods over field access, always.
- Reconnect-surviving state goes in `character.data` or the database. Client-visible state goes in a sync var, see [Networking and Persistence](04-networking-and-persistence.md).
- New Player methods belong in the framework's player service, not in an addon.
