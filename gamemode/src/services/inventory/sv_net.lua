--- Server-side net handlers for client-driven inventory actions. Every handler resolves the requesting client's inventory + character, validates that the requested mutation matches the established API surface, and delegates to the corresponding INVENTORY:* method. Mutators internally call `InventoryChanged`, which the change-debounce listener turns into a single full-reload push back to the owner (see core/sv_inventory.lua).
---
--- Argument naming note: client-facing arguments are `rowID` (the marauth_items.id), reflecting the new schema. Internally that's the same numeric value the mutator methods expect.
---@realm server

-- Resolves (character, inventory) for the requesting client. Returns nil when the client has no character or inventory hasn't loaded yet.
local function getOwned(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return nil, nil end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return nil, nil end

    local inventory = character.inventory
    if ( !istable(inventory) ) then return nil, nil end

    return character, inventory
end

-- Shared mapping from mutator failure codes to user-facing reasons. Mutators (Move/Wear/Unwear/etc.) return a code; the net handlers below look up the wording here so the message reflects what actually went wrong (wrong slot vs. no space vs. item gone) instead of one generic "blocked" string.
local FAILURE_REASONS = {
    BUSY = "@inventory.fail.busy",
    INCAPACITATED = "@inventory.fail.incapacitated",
    RESTRAINED    = "@inventory.fail.restrained",
    NO_INVENTORY  = "@inventory.fail.no_inventory",
    NO_CHARACTER  = "@inventory.fail.no_character",
    NO_SUCH_ITEM  = "@inventory.fail.no_such_item",
    UNKNOWN_ITEM  = "@inventory.fail.unknown_item",
    INVALID_PLAYER = "@inventory.fail.invalid_player",
    BAD_SLOT      = "@inventory.fail.bad_slot",
    BAD_AMOUNT    = "@inventory.fail.bad_amount",
    BLOCKED       = "@inventory.fail.blocked",
    WRONG_KIND    = "@inventory.fail.wrong_kind",
    WRONG_SLOT    = "@inventory.fail.wrong_slot",
    NO_SPACE      = "@inventory.fail.no_space",
    NOT_EQUIPPED  = "@inventory.fail.not_equipped",
    NOT_WORN      = "@inventory.fail.not_worn",
    WHOLE_STACK   = "@inventory.fail.whole_stack",
    EQUIP_BLOCKED = "@inventory.fail.equip_blocked",
    UNEQUIP_BLOCKED = "@inventory.fail.unequip_blocked",
    ISSUED_NO_UNEQUIP = "@inventory.fail.issued_no_unequip",
    ISSUED_NO_DROP = "@inventory.fail.issued_no_drop",
    DROP_BOUND    = "@inventory.fail.drop_bound",
    DROP_FAILED   = "@inventory.fail.drop_failed",
    DROP_BLOCKED  = "@inventory.fail.drop_blocked",
    DROP_LIMIT    = "@inventory.fail.drop_limit",
    WEAR_BLOCKED  = "@inventory.fail.wear_blocked",
    NOT_USEABLE   = "@inventory.fail.not_useable",
    USE_BLOCKED   = "@inventory.fail.use_blocked",
    ITEM_BROKEN   = "@inventory.fail.item_broken",
}

-- Push an action-result message back to the requesting client. `reason` is optional; when nil we look up FAILURE_REASONS[code] so most call sites can pass just the code.
local function reportFail(client, code, reason)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    code = tostring(code or "FAILED")

    local payload = {
        ok     = false,
        code   = code,
        reason = tostring(reason or FAILURE_REASONS[code] or "@inventory.fail.generic"),
    }

    net.Start("marauth.inventory.actionResult")
        net.WriteTable(payload)
    net.Send(client)
end

net.Receive("marauth.inventory.move", function(len, client)
    local rowID = net.ReadInt(32)
    local x = net.ReadInt(16)
    local y = net.ReadInt(16)

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local _, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local ok, code = inventory:MoveItem(rowID, x, y)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

net.Receive("marauth.inventory.moveStack", function(len, client)
    local rowID = net.ReadInt(32)
    local x = net.ReadInt(16)
    local y = net.ReadInt(16)

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local _, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local ok, code = inventory:MoveStack(rowID, x, y)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

net.Receive("marauth.inventory.splitStack", function(len, client)
    local rowID = net.ReadInt(32)
    local takeCount = net.ReadUInt(32)

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local _, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local ok, code = inventory:SplitStack(rowID, takeCount)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

net.Receive("marauth.inventory.swapMisc", function(len, client)
    local fromIndex = net.ReadUInt(8)
    local toIndex = net.ReadUInt(8)

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local _, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return reportFail(client, "NO_CHARACTER") end

    local ok, code = inventory:SwapMisc(character, fromIndex, toIndex)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

-- Shared drop gate. Both flags mean "this can never reach the ground", so the check is the same wherever the row is being dropped from: the backpack, or straight out of a worn / equipped slot. Returns nil when the row is droppable, or a failure code to report back.
local function checkDroppable(rowID, definition)
    if ( !istable(definition) ) then return "NO_SUCH_ITEM" end

    if ( definition.permanent or definition.soulBound ) then
        marauth.util:PrintDebug("[INVENTORY] Refused drop of permanent item " .. tostring(definition.id))
        return "DROP_BOUND"
    end

    local cached = marauth.item.row:Get(tonumber(rowID))
    if ( istable(cached) and istable(cached.data) and cached.data.bIssued ) then
        return "ISSUED_NO_DROP"
    end

    return nil
end

--- Places an already-detached item or stack in front of the player, mirroring each row's data for pickup recovery.
local function spawnDroppedRow(client, rowID, class, rows)
    rowID = tonumber(rowID)

    local cached = marauth.item.row:Get(rowID)
    local extras = cached and istable(cached.data) and table.Copy(cached.data) or nil

    local trace = util.TraceLine({
        start  = client:EyePos(),
        endpos = client:EyePos() + client:GetAimVector() * 64,
        filter = client,
    })
    local dropPos = (trace.Hit and trace.HitPos or client:GetPos() + client:GetForward() * 32) + Vector(0, 0, 8)

    return marauth.item.world:Spawn(class, rowID, extras, dropPos, client, rows)
end

--- Client request to drop a backpack row, with its whole stack. Fires `CanPlayerDropItem(client, definition, rowID)` before anything is detached, return false (and a reason) to refuse.
---@realm server
net.Receive("marauth.inventory.drop", function(len, client)
    local rowID = net.ReadInt(32)

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local _, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end
    if ( inventory.bAtomicExchange ) then return reportFail(client, "BUSY") end
    if ( !marauth.item.world:CanDrop(client) ) then return reportFail(client, "DROP_LIMIT") end

    local entry, definition = inventory:GetItem(rowID)
    if ( !entry or !definition ) then
        return reportFail(client, "NO_SUCH_ITEM")
    end

    local bDropAllowed, dropReason = hook.Run("CanPlayerDropItem", client, definition, rowID)
    if ( bDropAllowed == false ) then return reportFail(client, "DROP_BLOCKED", dropReason) end

    local class = entry.class
    local stackIDs = {}

    for otherID, otherEntry in pairs(inventory.items) do
        if ( istable(otherEntry) and otherEntry.class == class and otherEntry.x == entry.x and otherEntry.y == entry.y ) then
            local code = checkDroppable(otherID, definition)
            if ( code ) then return reportFail(client, code) end

            local row = marauth.item.row:Get(otherID)
            if ( !row or row.class != class or row.invID != inventory.id or row.data["transaction.inventory"] ) then
                return reportFail(client, "DROP_FAILED")
            end

            if ( marauth.inventory.rowLocks[otherID] ) then return reportFail(client, "BUSY") end

            stackIDs[#stackIDs + 1] = otherID
        end
    end

    table.sort(stackIDs)

    local rows = {}
    for _, stackRowID in ipairs(stackIDs) do
        if ( !inventory:_DetachItem(stackRowID) ) then
            for _, row in ipairs(rows) do
                inventory:_AttachItem(row.id, class, entry.x, entry.y)
            end

            return reportFail(client, "DROP_FAILED")
        end

        rows[#rows + 1] = {id = stackRowID, data = table.Copy(marauth.item.row:GetData(stackRowID))}
    end

    if ( !IsValid(spawnDroppedRow(client, stackIDs[1], class, rows)) ) then
        for _, row in ipairs(rows) do
            inventory:_AttachItem(row.id, class, entry.x, entry.y)
        end

        return reportFail(client, "DROP_FAILED")
    end

    inventory:InventoryChanged()
end)

--- Straight from an equipment slot to the ground, skipping the backpack round trip. Addressed by slot because an equipped row has no entry in the inventory's items map to look up by id. The release runs the same veto, magazine capture and unequip hook a normal unequip would, so the player loses the SWEP exactly as they should. The row simply lands in the world instead of the grid. Fires `CanPlayerDropItem(client, definition, rowID)` before the slot is released, return false (and a reason) to refuse.
---@realm server
net.Receive("marauth.inventory.dropEquipped", function(len, client)
    local slotKey = net.ReadString()

    local miscIndex
    if ( net.ReadBool() ) then
        miscIndex = net.ReadUInt(8)
    end

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local character, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end
    if ( !marauth.item.world:CanDrop(client) ) then return reportFail(client, "DROP_LIMIT") end
    if ( !inventory:IsValidEquipmentSlot(slotKey, miscIndex) ) then return reportFail(client, "BAD_SLOT") end

    local definition, rowID = character:GetEquippedItem(slotKey, miscIndex)
    if ( !istable(definition) or !rowID or rowID <= 0 ) then return reportFail(client, "NOT_EQUIPPED") end

    local bDropAllowed, dropReason = hook.Run("CanPlayerDropItem", client, definition, rowID)
    if ( bDropAllowed == false ) then return reportFail(client, "DROP_BLOCKED", dropReason) end

    local code = checkDroppable(rowID, definition)
    if ( code ) then return reportFail(client, code) end

    local ok, failure, reason = inventory:ReleaseEquipment(character, slotKey, miscIndex)
    if ( !ok ) then return reportFail(client, failure or "DROP_FAILED", reason) end

    if ( !IsValid(spawnDroppedRow(client, rowID, definition.id)) ) then
        character:SetEquipment(slotKey, miscIndex, rowID)
        hook.Run("OnItemEquipped", inventory, definition, rowID, slotKey, miscIndex)
        inventory:InventoryChanged()

        return reportFail(client, "DROP_FAILED")
    end

    if ( marauth.character and marauth.character.Save ) then
        marauth.character:Save(character)
    end
end)

--- Apparel counterpart to `inventory.dropEquipped`. Fires `CanPlayerDropItem(client, definition, rowID)` before the slot is released, return false (and a reason) to refuse.
---@realm server
net.Receive("marauth.inventory.dropWorn", function(len, client)
    local slotKey = net.ReadString()

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local character, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end
    if ( !marauth.item.world:CanDrop(client) ) then return reportFail(client, "DROP_LIMIT") end
    if ( !inventory:IsValidApparelSlot(slotKey) ) then return reportFail(client, "BAD_SLOT") end

    local definition, rowID = character:GetWornItem(slotKey)
    if ( !istable(definition) or !rowID or rowID <= 0 ) then return reportFail(client, "NOT_WORN") end

    local bDropAllowed, dropReason = hook.Run("CanPlayerDropItem", client, definition, rowID)
    if ( bDropAllowed == false ) then return reportFail(client, "DROP_BLOCKED", dropReason) end

    local code = checkDroppable(rowID, definition)
    if ( code ) then return reportFail(client, code) end

    local ok, failure, reason = inventory:ReleaseApparel(character, slotKey)
    if ( !ok ) then return reportFail(client, failure or "DROP_FAILED", reason) end

    if ( !IsValid(spawnDroppedRow(client, rowID, definition.id)) ) then
        character:SetApparel(slotKey, rowID)
        hook.Run("OnApparelWorn", inventory, definition, rowID, slotKey)
        inventory:InventoryChanged()

        return reportFail(client, "DROP_FAILED")
    end

    if ( marauth.character and marauth.character.Save ) then
        marauth.character:Save(character)
    end
end)

-- Equip is gated behind a server-driven action timer (sv_item.lua's `marauth.item.equip:Begin`) so weapons / armor / misc don't snap-equip mid-fight. Apparel keeps the instant `inventory.wear` path below.

net.Receive("marauth.inventory.equip", function(len, client)
    local rowID = net.ReadInt(32)
    local slotKey = net.ReadString()

    local miscIndex
    if ( net.ReadBool() ) then
        miscIndex = net.ReadUInt(8)
    end

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    if ( !marauth.item or !marauth.item.equip ) then return reportFail(client, "EQUIP_BLOCKED") end

    local ok, code, reason = marauth.item.equip:Begin(client, rowID, slotKey, miscIndex)
    if ( !ok ) then return reportFail(client, code or "EQUIP_BLOCKED", reason) end
end)

net.Receive("marauth.inventory.unequip", function(len, client)
    local slotKey = net.ReadString()

    local miscIndex
    if ( net.ReadBool() ) then
        miscIndex = net.ReadUInt(8)
    end

    local targetX
    if ( net.ReadBool() ) then
        targetX = net.ReadInt(16)
    end

    local targetY
    if ( net.ReadBool() ) then
        targetY = net.ReadInt(16)
    end

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local character, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local ok, code, reason = inventory:Unequip(character, slotKey, miscIndex, targetX, targetY)
    if ( !ok ) then return reportFail(client, code or "BLOCKED", reason) end

    if ( marauth.character and marauth.character.Save ) then
        marauth.character:Save(character)
    end
end)

--- Client request to put a backpack row on an apparel slot. Fires `CanPlayerWearItem(client, definition, rowID, slotKey)` before the slot is touched, return false (and a reason) to refuse.
---@realm server
net.Receive("marauth.inventory.wear", function(len, client)
    local rowID = net.ReadInt(32)
    local slotKey = net.ReadString()

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local character, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local entry, definition = inventory:GetItem(tonumber(rowID))
    if ( !entry or !definition ) then return reportFail(client, "NO_SUCH_ITEM") end

    local bWearAllowed, wearReason = hook.Run("CanPlayerWearItem", client, definition, tonumber(rowID), slotKey)
    if ( bWearAllowed == false ) then return reportFail(client, "WEAR_BLOCKED", wearReason) end

    local ok, code = inventory:Wear(character, rowID, slotKey)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end

    if ( marauth.character and marauth.character.Save ) then
        marauth.character:Save(character)
    end
end)

net.Receive("marauth.inventory.unwear", function(len, client)
    local slotKey = net.ReadString()

    local targetX
    if ( net.ReadBool() ) then
        targetX = net.ReadInt(16)
    end

    local targetY
    if ( net.ReadBool() ) then
        targetY = net.ReadInt(16)
    end

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    local character, inventory = getOwned(client)
    if ( !inventory ) then return reportFail(client, "NO_INVENTORY") end

    local ok, code, reason = inventory:Unwear(character, slotKey, targetX, targetY)
    if ( !ok ) then return reportFail(client, code or "BLOCKED", reason) end

    if ( marauth.character and marauth.character.Save ) then
        marauth.character:Save(character)
    end
end)

-- Use lifecycle: Begin starts the interaction timer (sv_item.lua → marauth.interaction). Movement / damage / death cancellation and the client ESC-cancel are owned by the interaction service, so there's no item-specific cancel handler here.
net.Receive("marauth.inventory.use", function(len, client)
    local rowID = net.ReadInt(32)

    local bCanInteract, interactCode = marauth.inventory:CanInteract(client)
    if ( !bCanInteract ) then return reportFail(client, interactCode) end

    if ( !marauth.item or !marauth.item.use ) then return reportFail(client, "NOT_USEABLE") end

    local ok, code, reason = marauth.item.use:Begin(client, rowID)
    if ( !ok ) then return reportFail(client, code or "NOT_USEABLE", reason) end
end)

net.Receive("marauth.inventory.requestSync", function(len, client)
    local _, inventory = getOwned(client)
    if ( !inventory ) then return end

    inventory:NetworkToClient(client)
end)

-- The client walks every items map entry and reports any whose class is not present in the registry. We confirm + take those rows, then sync. Capped at 35 reports per call to defuse abusive clients.
net.Receive("marauth.inventory.integrityFailed", function(len, client)
    local reportedRowIDs = {}
    for i = 1, net.ReadUInt(16) do
        reportedRowIDs[i] = net.ReadInt(32)
    end

    if ( !istable(reportedRowIDs) ) then return end

    local _, inventory = getOwned(client)
    if ( !inventory ) then return end

    local cap = math.min(#reportedRowIDs, MARAUTH_CONFIG_INTEGRITY_REPORT_CAP)
    local removed = 0

    for i = 1, cap do
        local rowID = tonumber(reportedRowIDs[i])
        if ( rowID ) then
            local entry = inventory.items[rowID]
            if ( istable(entry) and !marauth.item:Get(entry.class) ) then
                inventory:RemoveRow(rowID)
                removed = removed + 1
            end
        end
    end

    if ( removed > 0 ) then
        marauth.util:PrintWarning("[INVENTORY] Pruned " .. removed .. " unknown-item row(s) for " .. client:SteamName())
    end
end)

--- Runs a registered action against an owned backpack row, retaining custom action gates and allowing callers to handle immediate rejection.
---@realm server
---@param client Player The requesting player.
---@param rowID number The owned item row.
---@param actionName string The registered action name.
---@return boolean bSuccess Whether the action was accepted.
---@return string|nil code Failure code on rejection.
---@return string|nil reason Optional denial message.
function marauth.inventory:PerformAction(client, rowID, actionName)
    local bCanInteract, interactCode = self:CanInteract(client)
    if ( !bCanInteract ) then return false, interactCode end
    if ( !isnumber(rowID) or !isstring(actionName) ) then return false, "BAD_ACTION" end

    local character, inventory = getOwned(client)
    if ( !character or !inventory ) then return false, "NO_INVENTORY" end
    if ( inventory.bAtomicExchange ) then return false, "BUSY" end

    local item, itemDefinition = inventory:GetItem(rowID)
    if ( !istable(item) or !istable(itemDefinition) ) then return false, "NO_SUCH_ITEM" end

    local actions = marauth.item:CollectActions(itemDefinition)
    local definition

    for i = 1, #actions do
        if ( actions[i].name == actionName ) then
            definition = actions[i]
            break
        end
    end

    if ( !definition or !isfunction(definition.OnReceived) ) then return false, "BAD_ACTION" end

    local try, catch = hook.Run("CanPlayerPerformItemAction", client, item, actionName, rowID)
    if ( try == false ) then
        return false, "ACTION_BLOCKED", catch
    end

    if ( definition.OnCanReceive ) then
        try, catch = definition:OnCanReceive(item, client)
        if ( try == false ) then
            return false, "ACTION_BLOCKED", catch
        end
    end

    local bSuccess, code, reason = definition.OnReceived(item, client, rowID)
    if ( bSuccess == false ) then return false, code or "ACTION_BLOCKED", reason end

    return true
end

net.Receive("marauth.inventory.performAction", function(len, client)
    local rowID
    if ( net.ReadBool() ) then
        rowID = net.ReadInt(32)
    end

    local actionName = net.ReadString()

    local bSuccess, code, reason = marauth.inventory:PerformAction(client, rowID, actionName)
    if ( !bSuccess ) then reportFail(client, code, reason) end
end)
