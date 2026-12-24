--- Server-side net handlers for storage open/close/move. The move handler reuses the existing inventory mutator pipeline (Move / MoveStack / SplitStack) but routes through `marauth.storage` so we can enforce per-session access and fan out updates to linked openers.
---@realm server

--- Returns the session + record + inventory triple for a client's open container, or nils plus a fail code.
---@realm server
---@param client Player The player whose open storage session to resolve.
---@return table|nil session The active storage session, or nil on failure.
---@return table|nil record The resolved storage record, or nil on failure.
---@return table|nil inventory The container inventory, or nil on failure.
---@return string|nil code A failure code ("NO_SESSION" / "NO_INVENTORY") when the lookup failed, otherwise nil.
local function getOpen(client)
    local session, record = marauth.storage:GetSession(client)
    if ( !istable(session) ) then return nil, nil, nil, "NO_SESSION" end

    local inventory = marauth.inventory:Get(session.invID)
    if ( !istable(inventory) ) then return nil, nil, nil, "NO_INVENTORY" end

    return session, record, inventory, nil
end

--- Sends a failed `storage.actionResult` to the client with a code and human-readable reason.
---@realm server
---@param client Player The player to notify.
---@param code? string Machine-readable failure code; defaults to "FAILED".
---@param reason? string Phrase reference or text the client shows; defaults to `@storage.action.failed`.
local function reportFail(client, code, reason)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local payload = {
        ok = false,
        code = tostring(code or "FAILED"),
        reason = tostring(reason or "@storage.action.failed"),
    }

    net.Start("marauth.storage.actionResult")
        net.WriteTable(payload)
    net.Send(client)
end

--- Open: client sends the entity it's looking at; server resolves the binding, the record, runs access, and replies with the snapshot. The entity rides along on the session so the range check keeps following it.
---@realm server
---@param client Player The player requesting to open a container.
---@param entIndex number Entity index of the storage entity the client is looking at.
net.Receive("marauth.storage.open", function(len, client)
    local entIndex = net.ReadUInt(32)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local entity = ents.GetByIndex(tonumber(entIndex) or 0)
    if ( !IsValid(entity) ) then return reportFail(client, "NO_ENTITY", "@storage.object.gone") end

    if ( client:EyePos():Distance(entity:GetPos()) > MARAUTH_STORAGE_TRACE_DISTANCE * 1.5 ) then
        return reportFail(client, "OUT_OF_RANGE", "@storage.range")
    end

    local bindingKey = marauth.storage:GetEntityBindingKey(entity)
    if ( !bindingKey ) then return reportFail(client, "UNBOUND", "@storage.unbound") end

    marauth.storage:ResolveRecordForBinding(bindingKey, client, function(record, refusal)
        if ( !istable(record) ) then return reportFail(client, "UNAVAILABLE", isstring(refusal) and refusal or "@storage.unregistered") end
        if ( !marauth.storage:CanAccess(client, record) ) then return reportFail(client, "ACCESS", "@storage.access") end

        marauth.storage:Open(client, record, { entity = entity })
    end)
end)

--- Close: tears down the calling client's active storage session.
---@realm server
---@param client Player The player closing their open container.
net.Receive("marauth.storage.close", function(len, client)
    marauth.storage:Close(client)
end)

--- Item move within an open container. Mirrors `inventory.move` against the container inventory; the server-side access check happens once when the session opens and again here in case the policy changed mid-session.
---@realm server
---@param client Player The player performing the move.
---@param rowID number Row id of the item being moved.
---@param x number Target grid X coordinate.
---@param y number Target grid Y coordinate.
net.Receive("marauth.storage.move", function(len, client)
    local rowID = net.ReadUInt(32)
    local x = net.ReadUInt(16)
    local y = net.ReadUInt(16)

    local session, _record, inventory, err = getOpen(client)
    if ( err ) then return reportFail(client, err) end

    local ok, code = inventory:MoveItem(rowID, x, y)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

--- Moves an entire stack to a new grid position within the open container.
---@realm server
---@param client Player The player performing the stack move.
---@param rowID number Row id of the stack being moved.
---@param x number Target grid X coordinate.
---@param y number Target grid Y coordinate.
net.Receive("marauth.storage.moveStack", function(len, client)
    local rowID = net.ReadUInt(32)
    local x = net.ReadUInt(16)
    local y = net.ReadUInt(16)

    local session, _record, inventory, err = getOpen(client)
    if ( err ) then return reportFail(client, err) end

    local ok, code = inventory:MoveStack(rowID, x, y)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

--- Splits a stack in the open container, taking `takeCount` items into a new row.
---@realm server
---@param client Player The player performing the split.
---@param rowID number Row id of the stack being split.
---@param takeCount number Number of items to peel off into the new stack.
net.Receive("marauth.storage.splitStack", function(len, client)
    local rowID = net.ReadUInt(32)
    local takeCount = net.ReadFloat()

    local session, _record, inventory, err = getOpen(client)
    if ( err ) then return reportFail(client, err) end

    local ok, code = inventory:SplitStack(rowID, takeCount)
    if ( !ok ) then return reportFail(client, code or "BLOCKED") end
end)

-- Player-facing wording for the reasons a sort moves nothing.
local SORT_REFUSALS = {
    BUSY = "@storage.transaction.busy",
    NO_SPACE = "@storage.sort.nospace",
}

--- Sorts the open container, which `marauth.storage:CanSort` limits to the player's own private storage.
---@realm server
---@param client Player The player sorting their container.
net.Receive("marauth.storage.sort", function(len, client)
    local _session, record, inventory, err = getOpen(client)
    if ( err ) then return reportFail(client, err) end

    if ( !marauth.storage:CanSort(client, record:GetType(), record:GetCharID()) ) then
        return reportFail(client, "ACCESS", "@storage.sort.own")
    end

    local ok, code = inventory:Sort()
    if ( !ok ) then return reportFail(client, code, SORT_REFUSALS[code]) end
end)

--- Resolves the record of a client's open container, the inventory a transfer in `direction` takes rows out of and the one it puts them into, or nils plus a fail code.
---@realm server
---@param client Player The player performing the transfer.
---@param direction string Transfer direction, either "toContainer" or "toBackpack".
---@return table|nil record The open storage record, or nil on failure.
---@return table|nil from The inventory the rows leave, or nil on failure.
---@return table|nil to The inventory the rows land in, or nil on failure.
---@return string|nil code A failure code when the lookup failed, otherwise nil.
---@return string|nil reason Human-readable failure reason, when the code has one.
local function getTransferEnds(client, direction)
    local _session, record, container, err = getOpen(client)
    if ( err ) then return nil, nil, nil, err end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return nil, nil, nil, "NO_CHARACTER" end

    local backpack = character:GetInventory()
    if ( !istable(backpack) ) then return nil, nil, nil, "NO_INVENTORY" end

    if ( backpack.bAtomicExchange or container.bAtomicExchange ) then return nil, nil, nil, "BUSY", "@storage.transaction.busy" end
    if ( backpack == container ) then return nil, nil, nil, "BAD_INVENTORY" end

    if ( direction == "toContainer" ) then return record, backpack, container end
    if ( direction == "toBackpack" ) then return record, container, backpack end

    return nil, nil, nil, "BAD_DIRECTION"
end

--- Fires `OnStorageItemTransferred(client, record, definition, rowID, direction, from, to)` for one row that changed inventory. Every path that moves a row between a player and an open container ends here, once the row has landed and nothing can refuse it any more.
---@realm server
---@param client Player The player who moved the row.
---@param record table The open storage record.
---@param definition table Item definition of the row.
---@param rowID number Row id that moved.
---@param direction string Transfer direction, either "toContainer" or "toBackpack".
---@param from table The inventory the row left.
---@param to table The inventory the row landed in.
function marauth.storage:ReportTransfer(client, record, definition, rowID, direction, from, to)
    hook.Run("OnStorageItemTransferred", client, record, definition, rowID, direction, from, to)
end

--- Cross-inventory transfer: pulls a row out of the player's backpack and drops it into the open container (or vice versa). Footprint + stacking validation routes through the existing inventory grid helpers. Deposits refuse issued rows, because the issued-items pipeline only counts what a character carries and would mint a stored row again on the next spawn, and then ask the record's type through `CanDepositItem`; withdrawals ask it through `CanWithdrawItem`. A completed move reports through `ReportTransfer`.
---@realm server
---@param client Player The player performing the transfer.
---@param direction string Transfer direction, either "toContainer" or "toBackpack".
---@param rowID number Row id of the item being transferred.
---@param x number|nil Explicit target grid X coordinate, or nil to first-empty fallback.
---@param y number|nil Explicit target grid Y coordinate, or nil to first-empty fallback.
---@param actionName? string Container-enabled action to perform after taking the item.
---@param bDeferSync? boolean Leave change notifications to the caller during a bulk transfer.
---@param nextAnchor? function Placer from `INVENTORY:GetPlacer` shared across a bulk transfer, used instead of `x` and `y`.
---@return boolean bSuccess Whether the row was transferred.
---@return string|nil code Failure code.
---@return string|nil reason Human-readable failure reason.
function marauth.storage:TransferItem(client, direction, rowID, x, y, actionName, bDeferSync, nextAnchor)
    local record, from, to, err, refusal = getTransferEnds(client, direction)
    if ( err ) then return false, err, refusal end

    rowID = tonumber(rowID)
    if ( !rowID or rowID != rowID or rowID < 1 or rowID == math.huge or rowID != math.floor(rowID) ) then return false, "NO_SUCH_ITEM" end

    local entry, definition = from:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    local row = marauth.item.row:Get(rowID)
    if ( !istable(row) or row.class != entry.class or row.invID != from.id ) then return false, "NO_SUCH_ITEM" end
    if ( row.data["transaction.inventory"] ) then return false, "ITEM_BUSY", "@storage.item.busy" end

    if ( direction == "toContainer" ) then
        if ( row.data.bIssued ) then return false, "ISSUED_ITEM", "@storage.issued" end

        local bAllowed, reason = self:CanDepositItem(client, record:GetType(), record, rowID, definition)
        if ( !bAllowed ) then return false, "NO_DEPOSIT", reason or "@storage.deposit.refused" end
    else
        local bAllowed, reason = self:CanWithdrawItem(client, record:GetType(), record, rowID, definition)
        if ( !bAllowed ) then return false, "NO_WITHDRAW", reason or "@storage.withdraw.refused" end
    end

    if ( actionName != nil ) then
        if ( direction != "toBackpack" or !isstring(actionName) ) then return false, "BAD_ACTION" end

        local bAllowed = false
        for _, action in ipairs(marauth.item:CollectActions(definition)) do
            if ( action.name == actionName and action.bAllowContainer == true and isfunction(action.OnReceived) ) then
                bAllowed = true
                break
            end
        end

        if ( !bAllowed ) then return false, "BAD_ACTION", "@storage.action.unavailable" end
    end

    local class = entry.class
    local targetX, targetY = (nextAnchor or to:GetPlacer(class, x, y))()
    if ( !targetX ) then return false, "NO_SPACE", "@storage.room" end

    local originalX, originalY = entry.x, entry.y
    if ( !from:_DetachItem(rowID) ) then return false, "DROP_FAILED" end

    if ( !to:_AttachItem(rowID, class, targetX, targetY) ) then
        from:_AttachItem(rowID, class, originalX, originalY)
        return false, "DROP_FAILED"
    end

    if ( actionName != nil ) then
        local bSuccess, code, reason = marauth.inventory:PerformAction(client, rowID, actionName)
        if ( !bSuccess ) then
            if ( to:GetItem(rowID) and to:_DetachItem(rowID) ) then
                from:_AttachItem(rowID, class, originalX, originalY)
            end

            from:InventoryChanged()
            to:InventoryChanged()
            return false, code, reason or "@storage.action.refused"
        end
    end

    if ( !bDeferSync ) then
        from:InventoryChanged()
        to:InventoryChanged()
    end

    self:ReportTransfer(client, record, definition, rowID, direction, from, to)

    return true
end

--- Performs a validated single-row transfer for the requesting player.
---@realm server
net.Receive("marauth.storage.transfer", function(len, client)
    local direction = net.ReadString()
    local rowID = net.ReadUInt(32)

    local x
    if ( net.ReadBool() ) then
        x = net.ReadUInt(16)
    end

    local y
    if ( net.ReadBool() ) then
        y = net.ReadUInt(16)
    end

    local actionName
    if ( net.ReadBool() ) then
        actionName = net.ReadString()
    end

    local bSuccess, code, reason = marauth.storage:TransferItem(client, direction, rowID, x, y, actionName)
    if ( !bSuccess ) then reportFail(client, code, reason) end
end)

-- Refusals that belong to one row rather than to the transfer, so a stack transfer steps past them instead of stranding the rest of the stack behind an issued, reserved or rule-refused row.
local STACK_ROW_REFUSALS = {
    NO_SUCH_ITEM = true,
    ITEM_BUSY = true,
    ISSUED_ITEM = true,
    NO_DEPOSIT = true,
    NO_WITHDRAW = true,
}

--- Transfers every row stacked with `rowID` between the player's backpack and the open container in one request, dragged row first. Each row goes through `TransferItem`, so it is validated like a single transfer, and one shared placer lands the rows together: the stack arrives in one cell, and a row that no longer fits there (the stack hit `maxStack`) falls back to the next stack or free cell. Rows refused on their own are skipped; running out of room or losing the session ends the transfer.
---@realm server
---@param client Player The player performing the transfer.
---@param direction string Transfer direction, either "toContainer" or "toBackpack".
---@param rowID number Row id of the dragged row.
---@param x number|nil Explicit target grid X coordinate, or nil to first-empty fallback.
---@param y number|nil Explicit target grid Y coordinate, or nil to first-empty fallback.
---@return number moved Number of rows transferred.
---@return string|nil code Failure code of the first row that stayed behind, or nil when the whole stack moved.
---@return string|nil reason Human-readable failure reason.
function marauth.storage:TransferStack(client, direction, rowID, x, y)
    local _record, from, to, err, refusal = getTransferEnds(client, direction)
    if ( err ) then return 0, err, refusal end

    rowID = tonumber(rowID)
    local source = rowID and from.items[rowID] or nil
    if ( !istable(source) ) then return 0, "NO_SUCH_ITEM" end

    local rowIDs = {}
    for id, entry in pairs(from.items) do
        if ( id != rowID and istable(entry) and entry.class == source.class and entry.x == source.x and entry.y == source.y ) then
            rowIDs[#rowIDs + 1] = id
        end
    end

    table.sort(rowIDs)
    table.insert(rowIDs, 1, rowID)

    local nextAnchor = to:GetPlacer(source.class, x, y)
    local moved, failCode, failReason = 0, nil, nil
    for _, id in ipairs(rowIDs) do
        local bSuccess, code, reason = self:TransferItem(client, direction, id, nil, nil, nil, true, nextAnchor)
        if ( bSuccess ) then
            moved = moved + 1
        else
            if ( !failCode ) then failCode, failReason = code, reason end
            if ( !STACK_ROW_REFUSALS[code] ) then break end
        end
    end

    if ( moved > 0 ) then
        from:InventoryChanged()
        to:InventoryChanged()
    end

    return moved, failCode, failReason
end

--- Performs a validated whole-stack transfer for the requesting player, reporting why any part of the stack stayed behind.
---@realm server
net.Receive("marauth.storage.transferStack", function(len, client)
    local direction = net.ReadString()
    local rowID = net.ReadUInt(32)

    local x
    if ( net.ReadBool() ) then
        x = net.ReadUInt(16)
    end

    local y
    if ( net.ReadBool() ) then
        y = net.ReadUInt(16)
    end

    local moved, code, reason = marauth.storage:TransferStack(client, direction, rowID, x, y)
    if ( !code ) then return end

    if ( moved > 0 and code == "NO_SPACE" ) then
        reason = "@storage.room.stack"
    end

    reportFail(client, code, reason)
end)

--- Reads the row in one slot of a slot map shaped like `character.equipment` or `character.apparel`.
---@realm server
---@param slots table|nil Slot map.
---@param slotKey string Slot key.
---@param miscIndex number|nil Misc slot index.
---@return number|nil rowID
local function readSlot(slots, slotKey, miscIndex)
    if ( !istable(slots) ) then return nil end

    local value = slots[slotKey]
    if ( slotKey == MARAUTH_EQUIPMENT_MISC ) then
        value = istable(value) and ( value[miscIndex] or value[tostring(miscIndex)] ) or nil
    end

    value = tonumber(value)

    return ( value and value > 0 ) and value or nil
end

--- Takes the item in one of the open container's character slots, for a type that exposes them through `GetSlots` and `ReleaseSlot`, and puts it in the player's backpack at the requested cell or the first free one. The type's `CanWithdraw` rule applies as it does to the grid.
---@realm server
---@param client Player Player taking the item.
---@param slotKind string `"equipment"` or `"apparel"`.
---@param slotKey string Equipment or apparel slot key.
---@param miscIndex number|nil Misc slot index when slotKey is `MARAUTH_EQUIPMENT_MISC`.
---@param x number|nil Requested backpack column.
---@param y number|nil Requested backpack row.
---@return boolean bSuccess Whether the item was taken.
---@return string|nil code Failure code.
---@return string|nil reason Human-readable failure reason.
function marauth.storage:TakeSlot(client, slotKind, slotKey, miscIndex, x, y)
    local _session, record, container, err = getOpen(client)
    if ( err ) then return false, err end

    local typeDef = record:GetTypeDef()
    if ( !istable(typeDef) or !isfunction(typeDef.GetSlots) or !isfunction(typeDef.ReleaseSlot) ) then return false, "BAD_SLOT" end
    if ( slotKind != "equipment" and slotKind != "apparel" ) then return false, "BAD_SLOT" end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false, "NO_CHARACTER" end

    local backpack = character:GetInventory()
    if ( !istable(backpack) ) then return false, "NO_INVENTORY" end
    if ( backpack.bAtomicExchange or container.bAtomicExchange ) then return false, "BUSY", "@storage.transaction.busy" end

    miscIndex = tonumber(miscIndex)
    if ( !isstring(slotKey) ) then return false, "BAD_SLOT" end
    if ( slotKind == "equipment" and !backpack:IsValidEquipmentSlot(slotKey, miscIndex) ) then return false, "BAD_SLOT" end
    if ( slotKind == "apparel" and !backpack:IsValidApparelSlot(slotKey) ) then return false, "BAD_SLOT" end

    local slots = typeDef.GetSlots(record)
    local rowID = readSlot(istable(slots) and slots[slotKind] or nil, slotKey, slotKind == "equipment" and miscIndex or nil)
    if ( !rowID ) then return false, "NO_SUCH_ITEM" end

    local class = marauth.item.row:GetClass(rowID)
    local definition = marauth.item:Get(class)
    if ( !istable(definition) ) then return false, "NO_SUCH_ITEM" end

    local bAllowed, reason = self:CanWithdrawItem(client, record:GetType(), record, rowID, definition)
    if ( !bAllowed ) then return false, "NO_WITHDRAW", reason or "@storage.withdraw.refused" end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1

    local targetX, targetY = tonumber(x), tonumber(y)
    if ( !targetX or !targetY or targetX != math.floor(targetX) or targetY != math.floor(targetY)
        or !backpack:IsBackpackRectFree(targetX, targetY, width, height, nil, class) ) then
        targetX, targetY = backpack:FindStackOrEmptyPosition(class)
        if ( !targetX ) then return false, "NO_SPACE", "@storage.room" end
    end

    local bReleased, code, refusal = typeDef.ReleaseSlot(client, record, slotKind, slotKey, miscIndex)
    if ( !bReleased ) then return false, code or "BLOCKED", isstring(refusal) and refusal or nil end

    if ( !backpack:_AttachItem(rowID, class, targetX, targetY) ) then
        if ( !IsValid(marauth.item.world:Spawn(class, rowID, table.Copy(marauth.item.row:GetData(rowID)), client:GetPos())) ) then
            marauth.item.row:Delete(rowID)
        end

        container:InventoryChanged()
        return false, "DROP_FAILED", "@storage.fell"
    end

    backpack:InventoryChanged()
    container:InventoryChanged()

    self:ReportTransfer(client, record, definition, rowID, "toBackpack", container, backpack)

    return true
end

--- Takes one item out of the open container's character slots for the requesting player.
---@realm server
net.Receive("marauth.storage.takeSlot", function(len, client)
    local slotKind = net.ReadString()
    local slotKey = net.ReadString()

    local miscIndex
    if ( net.ReadBool() ) then
        miscIndex = net.ReadUInt(8)
    end

    local x
    if ( net.ReadBool() ) then
        x = net.ReadUInt(16)
    end

    local y
    if ( net.ReadBool() ) then
        y = net.ReadUInt(16)
    end

    local bSuccess, code, reason = marauth.storage:TakeSlot(client, slotKind, slotKey, miscIndex, x, y)
    if ( !bSuccess ) then reportFail(client, code, reason) end
end)

--- Fan out container snapshots to every session whose invID matches. Piggybacks on the change-debounce: the inventory's own sync timer fires once per debounce window for the owning player, and we hook the same hook to push linked-storage updates.
---@realm server
---@param inventory table The inventory that changed.
hook.Add("OnInventoryChanged", "marauth.storage.broadcast", function(inventory)
    if ( !istable(inventory) ) then return end

    local watched = false
    local invID = inventory:GetID()
    for _, session in pairs(marauth.storage.sessions) do
        if ( session.invID == invID ) then watched = true break end
    end

    if ( !watched ) then return end

    local timerName = "marauth.storage.broadcast." .. tostring(invID)
    if ( timer.Exists(timerName) ) then return end

    timer.Create(timerName, 0, 1, function()
        if ( !istable(inventory) ) then return end

        marauth.storage:BroadcastInventoryUpdate(inventory)
    end)
end)

--- A viewer lost track of the container it has open and wants a full copy.
---@realm server
net.Receive("marauth.storage.requestSync", function(len, client)
    local session, record = marauth.storage:GetSession(client)
    if ( !session ) then return end

    marauth.storage:LoadInventoryForRecord(record, function(bSuccess, inventory)
        if ( !bSuccess or !istable(inventory) or !IsValid(client) ) then return end

        marauth.storage:SyncSession(client, inventory, true)
    end)
end)
