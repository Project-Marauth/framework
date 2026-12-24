--- Server-side item condition: the mutators that spend it, the break that ends a row's working life, and the engine glue that charges the three kinds of work the framework can recognise on its own (a Use verb completing, a strike landing, a hit being absorbed). Everything writes through `marauth.item.row`, so a condition is persisted by the same `marauth_items.data` column that already carries magazines and issued flags and needs no schema of its own.
---@realm server

-- Writes a resolved condition onto a row and queues the DB update. The caller is expected to have confirmed the row exists: `marauth.item.row:GetData` hands back a throwaway table for a row it has never heard of, and writing into that would look like it worked and persist nothing.
local function storeValue(rowID, value)
    local data = marauth.item.row:GetData(rowID)
    data[MARAUTH_DATA_DURABILITY] = value

    marauth.item.row:UpdateData(rowID, data)
end

-- Resolves the player currently holding a row, whether it sits in their backpack or in one of their equipment / apparel slots. The inventory back-link answers the backpack case outright; equipped and worn rows carry `invID = 0` by design, so those fall through to a walk of the loaded characters. Only the bare `:Set` / `:Damage` entry points pay for that walk: every automatic charge already knows whose hands the row is in and passes the player straight through.
local function findHolder(rowID)
    local cached = marauth.item.row:Get(rowID)
    local invID = istable(cached) and tonumber(cached.invID) or 0

    if ( invID > 0 ) then
        local inventory = marauth.inventory:Get(invID)
        if ( istable(inventory) ) then
            local owner = inventory:GetOwner()
            if ( marauth.util:IsValidPlayer(owner) ) then return owner end
        end
    end

    for _, client in player.Iterator() do
        local character = client:GetCharacter()
        if ( !istable(character) ) then continue end

        for _, _, _, id in character:IterEquipment() do
            if ( id == rowID ) then return client end
        end

        for _, _, id in character:IterApparel() do
            if ( id == rowID ) then return client end
        end
    end

    return nil
end

-- ---------------------------------------------------------------------------
-- Networking
-- ---------------------------------------------------------------------------
-- Condition is private to its holder, so every send is targeted and none is ever broadcast. Two shapes share one message: the full map that rides along with an inventory reload, and the single-entry patch a charge produces. The client merges either, which keeps a melee exchange at one small message per landed hit instead of a full inventory round trip.

--- Pushes one row's condition to the player holding it.
---@realm server
---@param client Player|nil The holder. A nil or departed player is a silent no-op.
---@param rowID number marauth_items.id of the row.
---@param value number The condition to publish.
function marauth.durability:Push(client, rowID, value)
    if ( !IsValid(client) or !marauth.util:IsValidPlayer(client) ) then return end

    local values = { [rowID] = value }

    net.Start("marauth.durability.set")
        net.WriteTable(values)
    net.Send(client)
end

--- Builds the `{ rowID = condition }` map for everything a character is holding, for the inventory payload to carry. Only rows that have actually been worn appear: an untouched row stores nothing, and the client resolves a missing entry as full, so a fresh character's payload carries an empty table rather than one entry per item.
---@realm server
---@param character table The character whose rows to collect.
---@param inventory table The character's inventory.
---@return table values Map of `rowID` to stored condition; may be empty.
function marauth.durability:BuildPayload(character, inventory)
    local values = {}
    if ( !self:IsEnabled() ) then return values end

    local function collect(rowID)
        local stored = tonumber(marauth.item.row:GetData(rowID)[MARAUTH_DATA_DURABILITY])
        if ( stored == nil ) then return end

        values[rowID] = stored
    end

    if ( istable(inventory) and istable(inventory.items) ) then
        for rowID in pairs(inventory.items) do
            collect(rowID)
        end
    end

    if ( !istable(character) ) then return values end

    for _, _, _, rowID in character:IterEquipment() do
        collect(rowID)
    end

    for _, _, rowID in character:IterApparel() do
        collect(rowID)
    end

    return values
end

-- ---------------------------------------------------------------------------
-- Mutators
-- ---------------------------------------------------------------------------

--- Sets a row's condition outright, clamped into its item's range. The write, the push to the holder and the `OnItemDurabilityChanged` hook are all skipped when the clamped value matches what the row already holds, so a charge of zero points costs nothing anywhere. Crossing to zero from above breaks the row; see `:Break`.
---@realm server
---@param rowID number marauth_items.id of the row.
---@param value number The condition to set.
---@param context? string A `MARAUTH_DURABILITY_CONTEXT_*` value describing what caused the change, passed to the hooks.
---@param client? Player The holder, when the caller already knows it. Resolved by a search when omitted.
---@return boolean ok
---@return string|nil failureCode One of the `MARAUTH_DURABILITY_FAIL_*` codes when ok is false.
---@return number|nil value The stored condition after the call.
function marauth.durability:Set(rowID, value, context, client)
    if ( marauth.inventory.rowLocks and marauth.inventory.rowLocks[tonumber(rowID)] ) then return false, "BUSY" end
    if ( !self:IsEnabled() ) then return false, MARAUTH_DURABILITY_FAIL_DISABLED end

    rowID = tonumber(rowID)
    if ( !rowID or rowID <= 0 ) then return false, MARAUTH_DURABILITY_FAIL_NO_SUCH_ROW end

    local cached = marauth.item.row:Get(rowID)
    if ( !istable(cached) ) then return false, MARAUTH_DURABILITY_FAIL_NO_SUCH_ROW end

    local definition = marauth.item:Get(cached.class)
    if ( !self:IsTracked(definition) ) then return false, MARAUTH_DURABILITY_FAIL_NOT_TRACKED end

    local previous, max = self:Resolve(rowID, definition)
    local updated = math.Clamp(math.Round(tonumber(value) or 0, 2), MARAUTH_DURABILITY_BROKEN, max)
    if ( updated == previous ) then return true, nil, previous end

    storeValue(rowID, updated)

    if ( !marauth.util:IsValidPlayer(client) ) then
        client = findHolder(rowID)
    end

    self:Push(client, rowID, updated)

    hook.Run("OnItemDurabilityChanged", client, definition, rowID, updated, previous, context)

    if ( updated <= MARAUTH_DURABILITY_BROKEN and previous > MARAUTH_DURABILITY_BROKEN ) then
        self:Break(client, definition, rowID, context)
    end

    return true, nil, updated
end

--- Takes `amount` condition points off a row. The ordinary way to spend condition when the caller has already worked out the cost itself; anything charging an item for work it just did should call `:Consume` instead and let the item price its own wear.
---@realm server
---@param rowID number marauth_items.id of the row.
---@param amount number Points to remove. Must be positive.
---@param context? string A `MARAUTH_DURABILITY_CONTEXT_*` value describing what caused the loss.
---@param client? Player The holder, when the caller already knows it.
---@return boolean ok
---@return string|nil failureCode
---@return number|nil value The stored condition after the call.
function marauth.durability:Damage(rowID, amount, context, client)
    amount = tonumber(amount) or 0
    if ( amount <= 0 ) then return false, MARAUTH_DURABILITY_FAIL_BAD_AMOUNT end

    local current = self:Resolve(rowID)
    if ( current == nil ) then return false, MARAUTH_DURABILITY_FAIL_NOT_TRACKED end

    return self:Set(rowID, current - amount, context, client)
end

--- Charges a row for one unit of work in `context`, at whatever that work costs its item. This is the entry point for gameplay: the caller says what was done, the item says what that costs, and an item that prices the context at zero (or opts out of durability entirely) is charged nothing. Rows that are already broken are refused rather than charged, so nothing can be spent past the end of an item's life. Fires `ModifyItemWearCost(client, definition, rowID, context, cost)` on the resolved cost, a numeric return replaces it.
---@realm server
---@param rowID number marauth_items.id of the row.
---@param context string A `MARAUTH_DURABILITY_CONTEXT_*` value, or any string the schema has invented and the item prices.
---@param client? Player The player doing the work, when there is one.
---@param scale? number Multiplier on the resolved cost, for work that comes in varying sizes (a harder hit, a longer weld). Defaults to 1.
---@return boolean ok
---@return string|nil failureCode
---@return number|nil value The stored condition after the call.
function marauth.durability:Consume(rowID, context, client, scale)
    if ( !self:IsEnabled() ) then return false, MARAUTH_DURABILITY_FAIL_DISABLED end

    rowID = tonumber(rowID)
    local cached = rowID and marauth.item.row:Get(rowID) or nil
    if ( !istable(cached) ) then return false, MARAUTH_DURABILITY_FAIL_NO_SUCH_ROW end

    if ( self:IsBroken(rowID) ) then return false, MARAUTH_DURABILITY_FAIL_BROKEN end

    local definition = marauth.item:Get(cached.class)
    local cost = self:GetCost(definition, context, client, rowID) * ( tonumber(scale) or 1 )

    local override = hook.Run("ModifyItemWearCost", client, definition, rowID, context, cost)
    if ( isnumber(override) and override == override ) then cost = math.max(0, override) end
    if ( cost <= 0 ) then return false, MARAUTH_DURABILITY_FAIL_NO_COST end

    return self:Damage(rowID, cost, context, client)
end

--- Charges whatever a character has in an equipment slot, if anything. Sugar for the common case where the caller knows the slot rather than the row: a schema charging the tool in the misc bar, or a faction ability wearing down the armor plate that made it possible.
---@realm server
---@param character table The character wearing the gear.
---@param slotKey string Equipment slot key (MARAUTH_EQUIPMENT_*).
---@param miscIndex? number Required when slotKey is MARAUTH_EQUIPMENT_MISC.
---@param context string A `MARAUTH_DURABILITY_CONTEXT_*` value.
---@param scale? number Multiplier on the resolved cost.
---@return boolean ok
---@return string|nil failureCode
function marauth.durability:ConsumeEquipped(character, slotKey, miscIndex, context, scale)
    if ( !istable(character) ) then return false, MARAUTH_DURABILITY_FAIL_NO_SUCH_ROW end

    local _, rowID = character:GetEquippedItem(slotKey, miscIndex)
    if ( !rowID ) then return false, MARAUTH_DURABILITY_FAIL_NO_SUCH_ROW end

    return self:Consume(rowID, context, character:GetPlayer(), scale)
end

--- Restores condition to a row. Nothing in the framework ever calls this: breaking is permanent by design, and a broken row stays refused by every equip, wear and use path for the rest of its existence. It exists so a schema that wants repair benches, field kits or an admin correction has a supported way to do it rather than writing the row data by hand, and a schema that wants breakage to stay final simply never calls it.
---@realm server
---@param rowID number marauth_items.id of the row.
---@param amount? number Points to restore. Defaults to a full repair.
---@param client? Player The holder, when the caller already knows it.
---@return boolean ok
---@return string|nil failureCode
---@return number|nil value The stored condition after the call.
function marauth.durability:Repair(rowID, amount, client)
    local current, max = self:Resolve(rowID)
    if ( current == nil ) then return false, MARAUTH_DURABILITY_FAIL_NOT_TRACKED end

    amount = tonumber(amount)
    local target = amount and ( current + math.max(0, amount) ) or max

    return self:Set(rowID, target, nil, client)
end

-- ---------------------------------------------------------------------------
-- Breaking
-- ---------------------------------------------------------------------------
-- A row at zero is finished. It is not destroyed and not taken away: it keeps its place in the inventory, keeps its per-instance data, saves and restores like any other row, and can still be dropped or handed to somebody else. What it loses is the ability to be worn or worked: `INVENTORY:Equip`, `INVENTORY:Wear`, the equip and use action timers and `CHARACTER:ApplyLoadout` all refuse it from here on, and `CHARACTER:GetDamageScale` stops counting whatever protection it used to provide.

--- Ends a row's working life. Announces it, tells the holder, and hands the release of whatever slot it occupies to the next tick. The deferral matters: a weapon usually breaks from inside `EntityTakeDamage`, and stripping the very entity the engine is mid-way through resolving damage for is not something to do inline.
---@realm server
---@param client Player|nil The holder, when there is one.
---@param definition table The row's item definition.
---@param rowID number marauth_items.id of the row.
---@param context? string The wear context that finished it off.
function marauth.durability:Break(client, definition, rowID, context)
    marauth.util:PrintDebug("[DURABILITY] Row " .. tostring(rowID) .. " (" .. tostring(definition.id) .. ") broke via " .. tostring(context or "unknown"))

    hook.Run("OnItemBroken", client, definition, rowID, context)

    if ( !marauth.util:IsValidPlayer(client) ) then return end

    if ( MARAUTH_CONFIG_DURABILITY_NOTIFY != false and isfunction(client.Notify) ) then
        client:Notify(marauth.language:Pack("durability.broken", definition.name), MARAUTH_TYPE_ALERT)
    end

    timer.Simple(0, function()
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        marauth.durability:ReleaseBroken(client, rowID)
    end)
end

--- Takes a broken row out of the slot it occupies and puts it back in the backpack. A backpack with no room for it leaves the row where it is, which is survivable rather than a dead end: the loadout and protection paths skip broken rows regardless of which slot they are sitting in, so the item is already inert and the player can drop it or make room at their leisure.
---@realm server
---@param client Player The holder.
---@param rowID number marauth_items.id of the row.
function marauth.durability:ReleaseBroken(client, rowID)
    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local inventory = character.inventory
    if ( !istable(inventory) ) then return end

    for slotKey, miscIndex, _, id in character:IterEquipment() do
        if ( id != rowID ) then continue end

        inventory:Unequip(character, slotKey, miscIndex)
        character:ApplyLoadout()

        if ( marauth.character and isfunction(marauth.character.Save) ) then
            marauth.character:Save(character)
        end

        return
    end

    for slotKey, _, id in character:IterApparel() do
        if ( id != rowID ) then continue end

        inventory:Unwear(character, slotKey)
        character:ApplyApparel()

        if ( marauth.character and isfunction(marauth.character.Save) ) then
            marauth.character:Save(character)
        end

        return
    end
end

-- ---------------------------------------------------------------------------
-- Automatic wear
-- ---------------------------------------------------------------------------
-- Three kinds of work the framework can recognise without any help from the schema. Everything else (lockpicking, welding, splicing, crafting) is the schema's to charge, through `:Consume` at the point its own action succeeds, which is also the only place that knows whether it did.

-- Maps a damage event onto a wear context, or nil when the damage is nothing a held item did (an explosion, a fall, fire, a car). Melee is tested first because a few melee bases carry a bullet flag alongside their club damage for the tracer effects.
local function contextForDamage(dmginfo)
    if ( dmginfo:IsDamageType(DMG_CLUB) or dmginfo:IsDamageType(DMG_SLASH) ) then
        return MARAUTH_DURABILITY_CONTEXT_MELEE
    end

    if ( dmginfo:IsBulletDamage() ) then
        return MARAUTH_DURABILITY_CONTEXT_FIRE
    end

    return nil
end

-- Resolves the weapon a player dealt damage with. A shot names its weapon as the inflictor, so bullets are taken at their word and nothing else is accepted for them. A swing frequently names the player instead, which is why melee alone falls back to whatever they are holding.
local function weaponForDamage(attacker, dmginfo, context)
    local inflictor = dmginfo:GetInflictor()
    if ( IsValid(inflictor) and inflictor:IsWeapon() and inflictor:GetOwner() == attacker ) then
        return inflictor
    end

    if ( context != MARAUTH_DURABILITY_CONTEXT_MELEE ) then return nil end

    return attacker:GetActiveWeapon()
end

-- Finds the equipped row backing a SWEP class. Items name their weapon with `ITEM.class`, and only equipped rows produce weapons, so this is the whole mapping from a thing in the player's hands back to the row that has to pay for it. Nothing found means the weapon is not framework gear (an admin tool, a schema SWEP handed out directly) and no charge is due.
local function equippedRowForWeapon(character, weaponClass)
    for _, _, definition, rowID in character:IterEquipment() do
        if ( istable(definition) and definition.class == weaponClass ) then return rowID end
    end

    return nil
end

--- Charges an attacker's weapon for a hit that landed. Per hit rather than per swing or per trigger pull, so missing costs nothing and a shotgun's pellets are each their own small charge, which is the honest reading of how much work the gun just did.
---@realm server
---@param target Entity The entity that took the damage.
---@param dmginfo CTakeDamageInfo The damage being dealt.
function marauth.durability:HandleAttackerWear(target, dmginfo)
    if ( !self:IsEnabled() ) then return end

    local attacker = dmginfo:GetAttacker()
    if ( !IsValid(attacker) or !attacker:IsPlayer() ) then return end
    if ( attacker == target ) then return end

    local context = contextForDamage(dmginfo)
    if ( !context ) then return end

    local character = attacker:GetCharacter()
    if ( !istable(character) ) then return end

    local weapon = weaponForDamage(attacker, dmginfo, context)
    if ( !IsValid(weapon) ) then return end

    local rowID = equippedRowForWeapon(character, weapon:GetClass())
    if ( !rowID ) then return end

    self:Consume(rowID, context, attacker)
end

--- Charges a victim's protective gear for a hit it absorbed. Only pieces that actually cover the hitgroup that was struck pay, so a helmet is not worn down by a shot to the leg, and the charge scales with how hard the hit was against `MARAUTH_DURABILITY_IMPACT_UNIT`.
---
--- Called from the framework's own `ScalePlayerDamage` listener in `hooks/sv_hooks.lua` rather than from a second listener of its own, and deliberately: two listeners on one event have no defined order, so a charge registered separately would be priced off the incoming damage or off the already-reduced damage depending on which way the hook table happened to iterate. Driven from inside the one listener it is always the incoming damage, which is the number the gear actually stopped.
---@realm server
---@param client Player The player being hit.
---@param hitgroup number HITGROUP_* enum.
---@param dmginfo CTakeDamageInfo The damage being dealt, before any protection has been applied to it.
function marauth.durability:HandleProtectionWear(client, hitgroup, dmginfo)
    if ( !self:IsEnabled() ) then return end
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local damage = math.max(0, dmginfo:GetDamage())
    if ( damage <= 0 ) then return end

    local unit = math.max(1, tonumber(MARAUTH_DURABILITY_IMPACT_UNIT) or 25)
    local scale = math.Clamp(damage / unit, MARAUTH_DURABILITY_IMPACT_SCALE_MIN, MARAUTH_DURABILITY_IMPACT_SCALE_MAX)

    for _, definition, rowID in character:IterApparel() do
        if ( !self:ProtectsHitgroup(definition, hitgroup, rowID) ) then continue end

        self:Consume(rowID, MARAUTH_DURABILITY_CONTEXT_IMPACT, client, scale)
    end

    local armorDefinition, armorRowID = character:GetEquippedItem(MARAUTH_EQUIPMENT_ARMOR)
    if ( self:ProtectsHitgroup(armorDefinition, hitgroup, armorRowID) ) then
        self:Consume(armorRowID, MARAUTH_DURABILITY_CONTEXT_IMPACT, client, scale)
    end
end

--- Charges a row for a Use verb that completed and did something. A use that the item refused (a bandage on somebody already at full health) costs nothing, and a use that consumed the row is already gone by the time this runs, so only the tools and reusable kit ever reach the charge.
---@realm server
---@param client Player The player who used the item.
---@param definition table The item definition that was used.
---@param rowID number marauth_items.id of the row that was used.
---@param bSuccess boolean Whether the item's own `OnUse` reported the use as applied.
function marauth.durability:HandleUseWear(client, definition, rowID, bSuccess)
    if ( !self:IsEnabled() ) then return end
    if ( bSuccess == false ) then return end

    self:Consume(rowID, self:GetUseContext(definition), client)
end

hook.Add("EntityTakeDamage", "marauth.durability.attackerWear", function(target, dmginfo)
    marauth.durability:HandleAttackerWear(target, dmginfo)
end)

hook.Add("OnItemUsed", "marauth.durability.useWear", function(client, definition, entry, rowID, bSuccess)
    marauth.durability:HandleUseWear(client, definition, rowID, bSuccess)
end)
