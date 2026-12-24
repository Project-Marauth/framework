--- Dispenser NPC type. A single-action interactable that hands out (or recalls) a specific equipment item, gated by a faction whitelist. Unlike `class_picker` it doesn't open a menu: +use either mints the item straight into the configured equipment slot or deletes the row when the same item is already worn. The dispensed item never enters the player's backpack, so anything that can't be reached via this NPC stays unreachable.
--
-- Each dispenser holds a single charge: handing the item out locks the NPC (wireframe material, +use refused) until the suit comes back via return, player death, or disconnect. The "source" NPC is stamped onto the row at dispense time (`data.sourceNpc`) so the recall path always replenishes the correct locker even when the player returns at a different NPC.
--
-- Schemas register dispenser NPCs via:
--   marauth.npc:Register("hev.container.1", {
--       type = "dispenser",
--       pos  = Vector(...),
--       data = {
--           item     = "armor_hev_suit_mk4",
--           slot     = MARAUTH_EQUIPMENT_ARMOR,
--           factions = { "intern", "press" },
--       },
--   })

---@class marauth.npc.dispenser
--- Dispenser NPC type: hands out (or recalls) a single faction-gated equipment item per +use.
marauth.npc.dispenser = marauth.npc.dispenser or {}

-- Wireframe material applied when the NPC is empty. Schemas can override per-record via `record.data.lockedMaterial` to use a different visual.
local DEFAULT_LOCKED_MATERIAL = "models/wireframe"

local function recordData(record)
    if ( !istable(record) ) then return nil end

    return istable(record.data) and record.data or nil
end

local function recordItemClass(record)
    local data = recordData(record)
    if ( !data ) then return nil end

    local class = data.item
    if ( !isstring(class) or class == "" ) then return nil end

    return class
end

local function recordSlot(record)
    local data = recordData(record)
    if ( !data ) then return nil end

    local slot = data.slot
    if ( !isstring(slot) or slot == "" ) then return nil end

    return slot
end

local function recordFactionList(record)
    local data = recordData(record)
    if ( !data ) then return nil end

    return istable(data.factions) and data.factions or nil
end

local function recordLockedMaterial(record)
    local data = recordData(record)
    if ( !data ) then return DEFAULT_LOCKED_MATERIAL end

    local material = data.lockedMaterial

    return isstring(material) and material or DEFAULT_LOCKED_MATERIAL
end

--- True when the supplied faction (table from `marauth.faction:GetByIndex`) appears in the record's `data.factions` whitelist. Entries may be string ids or numeric indices so schemas can mix forms freely.
---@realm shared
---@param record table NPC registration record.
---@param faction table|nil Faction table from `marauth.faction:GetByIndex`.
---@return boolean
local function isFactionAllowed(record, faction)
    local list = recordFactionList(record)
    if ( !list or !istable(faction) ) then return false end

    for i = 1, #list do
        local entry = list[i]
        if ( isstring(entry) and entry == faction.id ) then return true end
        if ( isnumber(entry) and entry == faction.index ) then return true end
    end

    return false
end

local function isOurItemEquipped(character, record)
    if ( !istable(character) or !isfunction(character.GetEquipmentClass) ) then return false end

    local slot = recordSlot(record)
    local class = recordItemClass(record)
    if ( !slot or !class ) then return false end

    return character:GetEquipmentClass(slot) == class
end

local function validate(record)
    local data = recordData(record)
    if ( !data ) then return false, "missing data table" end
    if ( !isstring(data.item) or data.item == "" ) then return false, "data.item missing" end
    if ( !isstring(data.slot) or data.slot == "" ) then return false, "data.slot missing" end

    if ( !istable(data.factions) or #data.factions == 0 ) then
        return false, "data.factions must be a non-empty list"
    end

    return true
end

local function getItemDisplayName(record)
    local class = recordItemClass(record)
    if ( !class ) then return "@npcs.dispenser.item" end

    local definition = marauth.item:Get(class)
    if ( istable(definition) and isstring(definition.name) and definition.name != "" ) then
        return definition.name
    end

    return class
end

-- ---------------------------------------------------------------------------
-- Availability (lock / unlock)
-- ---------------------------------------------------------------------------

--- True when the dispenser entity is currently holding a charge. Reads the synced `dispenserAvailable` flag, defaulting to true so a newly-spawned NPC with no state yet behaves as full.
---@realm shared
---@param entity Entity The `marauth_npc` entity.
---@return boolean
function marauth.npc.dispenser:IsAvailable(entity)
    if ( !IsValid(entity) ) then return false end

    return entity:GetSyncVar("dispenserAvailable", true) == true
end

local function buildPhrase(record, entity)
    local itemName = getItemDisplayName(record)

    if ( CLIENT and IsValid(marauth.client) ) then
        local character = marauth.client:GetCharacter()
        if ( istable(character) ) then
            local bAvailable = !IsValid(entity) or marauth.npc.dispenser:IsAvailable(entity)

            if ( isOurItemEquipped(character, record) ) then
                if ( bAvailable ) then
                    return marauth.language:Get("npcs.dispenser.stocked", itemName)
                end

                return marauth.language:Get("npcs.dispenser.return", itemName)
            end

            if ( !bAvailable ) then
                return marauth.language:Get("npcs.dispenser.empty", itemName)
            end

            local factionIndex = isfunction(character.GetFaction) and character:GetFaction() or 0
            local faction = isnumber(factionIndex) and factionIndex > 0 and marauth.faction:GetByIndex(factionIndex) or nil
            if ( !isFactionAllowed(record, faction) ) then
                return marauth.language:Get("npcs.dispenser.restricted")
            end
        end
    end

    return marauth.language:Get("npcs.dispenser.equip", itemName)
end

if ( SERVER ) then
    --- Marks a dispenser entity as empty: pushes the synced availability flag down to clients and applies the locked material so the NPC reads as inactive at a glance.
    ---@realm server
    ---@param entity Entity The `marauth_npc` entity.
    function marauth.npc.dispenser:Lock(entity)
        if ( !IsValid(entity) ) then return end

        entity:SetSyncVar("dispenserAvailable", false)

        local record = entity:GetRecord()
        entity:SetMaterial(recordLockedMaterial(record))
        entity:SetColor(MARAUTH_COLOR_GRAY)
    end

    --- Marks a dispenser entity as ready for another dispense. Inverse of `Lock`.
    ---@realm server
    ---@param entity Entity The `marauth_npc` entity.
    function marauth.npc.dispenser:Unlock(entity)
        if ( !IsValid(entity) ) then return end

        entity:SetSyncVar("dispenserAvailable", true)
        entity:SetMaterial("")
        entity:SetColor(MARAUTH_COLOR_WHITE)
    end

    --- Convenience: resolve an entity from a registration id and unlock it. Used by the cleanup paths that only know which NPC issued a suit (via `data.sourceNpc`), not the live entity handle.
    ---@realm server
    ---@param npcId string The NPC registration id.
    function marauth.npc.dispenser:UnlockById(npcId)
        local entity = marauth.npc:FindEntity(npcId)
        if ( IsValid(entity) ) then self:Unlock(entity) end
    end

    local function getInventory(character)
        return istable(character) and istable(character.inventory) and character.inventory or nil
    end

    -- Locates the equipped row id whose class matches the dispenser's item AND whose row data carries a `sourceNpc` field. Returns rowID + the stored data so the caller can both delete the row and refill the source NPC.
    local function findEquippedSuitRow(character, record)
        local slot = recordSlot(record)
        local expectedClass = recordItemClass(record)
        if ( !slot or !expectedClass ) then return nil end

        local definition, rowID, data = character:GetEquippedItem(slot)
        if ( !definition or definition.id != expectedClass ) then return nil end

        return rowID, data or {}
    end

    local function dispenseItem(client, character, record, entity)
        local slot = recordSlot(record)
        local class = recordItemClass(record)
        local itemName = getItemDisplayName(record)

        local ok, _, code = character:GiveItemEquipped(class, slot, nil, { sourceNpc = record.id })
        if ( !ok ) then
            if ( code == "NO_INVENTORY" or code == "NO_CHARACTER" ) then
                marauth.npc:SendResult(client, false, "@npcs.result.inventory")
            elseif ( code == "SLOT_OCCUPIED" ) then
                marauth.npc:SendResult(client, false, "@npcs.result.occupied")
            elseif ( code == "BAD_SLOT" or code == "UNKNOWN_CLASS" or code == "WRONG_KIND" or code == "WRONG_SLOT" ) then
                marauth.npc:SendResult(client, false, "@npcs.result.misconfigured")
            else
                marauth.npc:SendResult(client, false, marauth.language:Pack("npcs.dispenser.issue", itemName))
            end

            return
        end

        marauth.npc.dispenser:Lock(entity)

        if ( marauth.character and marauth.character.Save ) then
            marauth.character:Save(character)
        end

        marauth.npc:SendResult(client, true)
    end

    local function returnItem(client, character, record)
        local slot = recordSlot(record)
        local itemName = getItemDisplayName(record)
        local inventory = getInventory(character)
        local rowID, rowData = findEquippedSuitRow(character, record)
        if ( !rowID ) then
            marauth.npc:SendResult(client, false, marauth.language:Pack("npcs.dispenser.notwearing", itemName))
            return
        end

        local definition = marauth.item:Get(recordItemClass(record))

        character:SetEquipment(slot, nil, nil)
        marauth.item.row:Delete(rowID)

        if ( inventory ) then
            inventory:InventoryChanged()

            if ( istable(definition) ) then
                hook.Run("OnItemUnequipped", inventory, definition, rowID, slot, nil)
            end
        end

        local sourceNpc = rowData and rowData.sourceNpc
        if ( isstring(sourceNpc) ) then
            marauth.npc.dispenser:UnlockById(sourceNpc)
        end

        if ( marauth.character and marauth.character.Save ) then
            marauth.character:Save(character)
        end

        marauth.npc:SendResult(client, true)
    end

    local function onUse(client, entity, record)
        if ( client:GetPos():DistToSqr(entity:GetPos()) > marauth.npc.USE_RANGE_SQR ) then
            marauth.npc:SendResult(client, false, "@npcs.result.far")
            return
        end

        local character = client:GetCharacter()
        if ( !istable(character) or !isnumber(character.id) ) then
            marauth.npc:SendResult(client, false, "@npcs.result.nocharacter")
            return
        end

        local itemName = getItemDisplayName(record)

        if ( isOurItemEquipped(character, record) ) then
            if ( marauth.npc.dispenser:IsAvailable(entity) ) then
                marauth.npc:SendResult(client, false, "@npcs.result.stocked")
                return
            end

            returnItem(client, character, record)
            return
        end

        if ( !marauth.npc.dispenser:IsAvailable(entity) ) then
            marauth.npc:SendResult(client, false, "@npcs.result.empty")
            return
        end

        local factionIndex = isfunction(character.GetFaction) and character:GetFaction() or 0
        local faction = isnumber(factionIndex) and factionIndex > 0 and marauth.faction:GetByIndex(factionIndex) or nil
        if ( !isFactionAllowed(record, faction) ) then
            marauth.npc:SendResult(client, false, "@npcs.result.restricted")
            return
        end

        dispenseItem(client, character, record, entity)
    end

    -- True when any online player is currently wearing a dispenser-issued suit stamped with this NPC's id. Used by `onSpawn` to restore the locked-locker state after a `RespawnAll`, which would otherwise reset every NPC to available while suits are still out in the world.
    local function anyPlayerHoldsSuitFromNpc(npcId)
        for _, client in player.Iterator() do
            if ( !marauth.util:IsValidPlayer(client) ) then continue end

            for _, _, _, _, data in client:IterEquipment() do
                if ( istable(data) and data.sourceNpc == npcId ) then return true end
            end
        end

        return false
    end

    local function onSpawn(entity, record)
        if ( anyPlayerHoldsSuitFromNpc(record.id) ) then
            marauth.npc.dispenser:Lock(entity)
        else
            marauth.npc.dispenser:Unlock(entity)
        end
    end

    -- ---------------------------------------------------------------------------
    -- Death / disconnect / reconnect cleanup
    -- ---------------------------------------------------------------------------
    -- Any equipped row carrying `data.sourceNpc` is a dispenser-issued charge. Death, disconnect, and crash-recovery (via OnCharacterInventoryLoaded) all funnel through `CleanupCharacter`: the row is dropped, the slot is cleared, and the source NPC is unlocked so its locker refills.

    -- Iterates equipment slots, collects every row whose cached data carries a sourceNpc string, and returns them as `{ {slotKey, miscIndex, rowID, sourceNpc, class}, ... }`. Apparel is skipped: dispensers only stamp equipment-slot rows.
    local function gatherDispensedRows(character)
        local found = {}

        for slotKey, miscIndex, definition, rowID, data in character:IterEquipment() do
            if ( !istable(data) or !isstring(data.sourceNpc) ) then continue end

            found[#found + 1] = {
                slotKey   = slotKey,
                miscIndex = miscIndex,
                rowID     = rowID,
                sourceNpc = data.sourceNpc,
                class     = istable(definition) and definition.id or "",
            }
        end

        return found
    end

    --- Strips every dispenser-issued row from a character, refilling the source NPC for each one. Idempotent: a clean character is a no-op. Used by PlayerDeath, PlayerDisconnected, and the OnCharacterInventoryLoaded safety-net so a crash-truncated session can't leave a locker stuck empty forever.
    ---@realm server
    ---@param character table The character object to clean up.
    function marauth.npc.dispenser:CleanupCharacter(character)
        if ( !istable(character) ) then return end

        local rows = gatherDispensedRows(character)
        if ( #rows == 0 ) then return end

        local inventory = istable(character.inventory) and character.inventory or nil

        for i = 1, #rows do
            local row = rows[i]

            character:SetEquipment(row.slotKey, row.miscIndex, nil)
            marauth.item.row:Delete(row.rowID)

            self:UnlockById(row.sourceNpc)

            if ( inventory and isstring(row.class) ) then
                local definition = marauth.item:Get(row.class)
                if ( istable(definition) ) then
                    hook.Run("OnItemUnequipped", inventory, definition, row.rowID, row.slotKey, row.miscIndex)
                end
            end
        end

        if ( inventory ) then
            inventory:InventoryChanged()
        end

        if ( marauth.character and marauth.character.Save ) then
            marauth.character:Save(character)
        end
    end

    hook.Add("PlayerDeath", "marauth.npc.dispenser.cleanup", function(client)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        local character = client:GetCharacter()
        if ( !istable(character) ) then return end

        marauth.npc.dispenser:CleanupCharacter(character)
    end)

    hook.Add("PlayerDisconnected", "marauth.npc.dispenser.cleanup", function(client)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        local character = client:GetCharacter()
        if ( !istable(character) ) then return end

        marauth.npc.dispenser:CleanupCharacter(character)
    end)

    -- Crash recovery: a session that ended via server crash skips PlayerDisconnected, so a player's suit row can survive into the next session with its sourceNpc still flagged. Sweeping on inventory load (which fires after the equipment rowIDs hydrate) restores the invariant.
    hook.Add("OnCharacterInventoryLoaded", "marauth.npc.dispenser.cleanup", function(_, character)
        if ( !istable(character) ) then return end

        marauth.npc.dispenser:CleanupCharacter(character)
    end)

    -- Flag-on / flag-off transitions through the class picker call `INVENTORY:Wipe` which would otherwise nuke the suit row out from under us: sourceNpc data is gone before the wipe-finished hook fires. The wipe-begin hook runs before any row is destroyed, so the cleanup pass can still read `data.sourceNpc` and refill the locker.
    hook.Add("OnInventoryWipeBegin", "marauth.npc.dispenser.cleanup", function(_, character)
        if ( !istable(character) ) then return end

        marauth.npc.dispenser:CleanupCharacter(character)
    end)

    marauth.npc:RegisterType("dispenser", {
        label       = "@npcs.type.dispenser",
        validate    = validate,
        buildPhrase = buildPhrase,
        onSpawn     = onSpawn,
        onUse       = onUse,
    })
    return
end

marauth.npc:RegisterType("dispenser", {
    label       = "@npcs.type.dispenser",
    validate    = validate,
    buildPhrase = buildPhrase,
})
