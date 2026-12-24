--- Client-side receivers + Request* senders for the storage subsystem. The inventory tab subscribes to `OnStorageContainerOpened` / `OnStorageContainerClosed` so its trace logic can flip the left half between inspect and the container grid.
---@realm client

--- A container is opening. Its contents follow on `storage.sync`, so the session waits in `pendingSession` until the last of those is in.
---@realm client
net.Receive("marauth.storage.opened", function()
    if ( !net.ReadBool() ) then
        marauth.storage.pendingSession = nil

        if ( marauth.notifications and marauth.notifications.Add ) then
            marauth.notifications:Add("@storage.open.failed", 4, MARAUTH_TYPE_ALERT or 1)
        end

        return
    end

    marauth.storage.pendingSession = {
        recordID = net.ReadInt(32),
        invID = net.ReadInt(32),
        type = net.ReadString(),
        title = net.ReadString(),
        charID = net.ReadInt(32),
        admin = net.ReadBool(),
        bSlots = net.ReadBool(),
    }
end)

--- Contents of the open container, sent and patched the same way as the player's own inventory. The first complete sync opens the container, later ones refresh it.
---@realm client
net.Receive("marauth.storage.sync", function()
    local bFull = net.ReadBool()
    local revision = net.ReadUInt(16)
    local invID = net.ReadInt(32)
    local mirror = marauth.storage.mirror

    if ( bFull ) then
        mirror = marauth.inventory:CreateMirror(invID)
        marauth.storage.mirror = mirror
    elseif ( !mirror or mirror.id != invID or revision != ( mirror.revision + 1 ) % 65536 ) then
        if ( mirror ) then
            marauth.storage.mirror = nil

            net.Start("marauth.storage.requestSync")
            net.SendToServer()
        end

        return
    end

    mirror.revision = revision

    if ( !marauth.inventory:ReadChanges(mirror) ) then return end

    local pending = marauth.storage.pendingSession
    if ( pending and pending.invID == invID ) then
        marauth.storage.pendingSession = nil

        local inventory = marauth.storage:StoreSession(pending, mirror)
        if ( !inventory ) then return end

        marauth.storage:SetActiveRecordID(pending.recordID)
        hook.Run("OnStorageContainerOpened", pending.recordID, inventory, pending.title)
        return
    end

    local inventory, recordID = marauth.storage:ApplyMirror(invID, mirror)
    if ( !inventory ) then return end

    hook.Run("OnStorageContainerSnapshot", recordID, inventory)
end)

net.Receive("marauth.storage.closed", function()
    local payload = net.ReadTable()
    if ( !istable(payload) ) then return end

    marauth.storage:ForgetSession(payload.recordID)
    hook.Run("OnStorageContainerClosed", payload.recordID)
end)

net.Receive("marauth.storage.actionResult", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or payload.ok ) then return end

    if ( marauth.notifications and marauth.notifications.Add ) then
        marauth.notifications:Add(payload.reason or "@storage.actionresult.failed", 4, MARAUTH_TYPE_ALERT or 1)
    end
end)

-- Server asks the client to open F1 + the inventory tab. The tab's own trace logic figures out which storage entity to open.
net.Receive("marauth.storage.requestMenu", function()
    if ( !IsValid(marauth.ui.tab) ) then
        vgui.Create("marauth.tab")
    end

    timer.Simple(0, function()
        if ( !IsValid(marauth.ui.tab) ) then return end
        if ( !isfunction(marauth.ui.tab.OpenInventoryTab) ) then return end

        marauth.ui.tab:OpenInventoryTab()
    end)
end)

-- ---------------------------------------------------------------------------
-- Request* senders
-- ---------------------------------------------------------------------------

--- Asks the server to open the storage container backed by the given entity.
---@realm client
---@param entity Entity The storage entity to open.
function marauth.storage:RequestOpen(entity)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end
    if ( !IsValid(entity) ) then return end

    net.Start("marauth.storage.open")
        net.WriteUInt(entity:EntIndex(), 32)
    net.SendToServer()
end

--- Asks the server to close the currently open storage container.
---@realm client
function marauth.storage:RequestClose()
    net.Start("marauth.storage.close")
    net.SendToServer()
end

--- Asks the server to move an item to a new slot within the open container.
---@realm client
---@param rowID number Inventory row id of the item to move.
---@param x number Target column (1-based).
---@param y number Target row (1-based).
function marauth.storage:RequestMove(rowID, x, y)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.move")
        net.WriteUInt(rowID, 32)
        net.WriteUInt(x, 16)
        net.WriteUInt(y, 16)
    net.SendToServer()
end

--- Asks the server to move a whole stack to a new slot within the open container.
---@realm client
---@param rowID number Inventory row id of the stack to move.
---@param x number Target column (1-based).
---@param y number Target row (1-based).
function marauth.storage:RequestMoveStack(rowID, x, y)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.moveStack")
        net.WriteUInt(rowID, 32)
        net.WriteUInt(x, 16)
        net.WriteUInt(y, 16)
    net.SendToServer()
end

--- Asks the server to split a stack, taking the given count into a new slot.
---@realm client
---@param rowID number Inventory row id of the stack to split.
---@param takeCount number Number of items to peel off into the new stack.
function marauth.storage:RequestSplitStack(rowID, takeCount)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.splitStack")
        net.WriteUInt(rowID, 32)
        net.WriteFloat(takeCount)
    net.SendToServer()
end

--- Asks the server to sort the open container.
---@realm client
function marauth.storage:RequestSort()
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.sort")
    net.SendToServer()
end

--- Cross-inventory transfer between the player backpack and the open container.
---@realm client
---@param direction string "toContainer" or "toBackpack".
---@param rowID number Inventory row id of the item to transfer.
---@param x? number Target column (1-based); pass nil for first-empty.
---@param y? number Target row (1-based); pass nil for first-empty.
---@param actionName? string Container-enabled item action to run after taking the row.
function marauth.storage:RequestTransfer(direction, rowID, x, y, actionName)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.transfer")
        net.WriteString(direction)
        net.WriteUInt(rowID, 32)
        net.WriteBool(x != nil)
        if ( x != nil ) then
            net.WriteUInt(x, 16)
        end
        net.WriteBool(y != nil)
        if ( y != nil ) then
            net.WriteUInt(y, 16)
        end
        net.WriteBool(actionName != nil)
        if ( actionName != nil ) then
            net.WriteString(actionName)
        end
    net.SendToServer()
end

--- Cross-inventory transfer of a whole stack between the player backpack and the open container. The server moves every row stacked with `rowID`, overflowing into the next stack or free cell when the target cell fills up.
---@realm client
---@param direction string "toContainer" or "toBackpack".
---@param rowID number Inventory row id of the dragged row in the stack.
---@param x? number Target column (1-based); pass nil for first-empty.
---@param y? number Target row (1-based); pass nil for first-empty.
function marauth.storage:RequestTransferStack(direction, rowID, x, y)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.transferStack")
        net.WriteString(direction)
        net.WriteUInt(rowID, 32)
        net.WriteBool(x != nil)
        if ( x != nil ) then
            net.WriteUInt(x, 16)
        end
        net.WriteBool(y != nil)
        if ( y != nil ) then
            net.WriteUInt(y, 16)
        end
    net.SendToServer()
end

--- Asks the server to take the item in one of the open container's character slots into the backpack.
---@realm client
---@param slotKind string `"equipment"` or `"apparel"`.
---@param slotKey string Equipment or apparel slot key.
---@param miscIndex? number Misc slot index when slotKey is `MARAUTH_EQUIPMENT_MISC`.
---@param x? number Target column (1-based); pass nil for first-empty.
---@param y? number Target row (1-based); pass nil for first-empty.
function marauth.storage:RequestTakeSlot(slotKind, slotKey, miscIndex, x, y)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.storage.takeSlot")
        net.WriteString(slotKind)
        net.WriteString(slotKey)
        net.WriteBool(miscIndex != nil)
        if ( miscIndex != nil ) then
            net.WriteUInt(miscIndex, 8)
        end
        net.WriteBool(x != nil)
        if ( x != nil ) then
            net.WriteUInt(x, 16)
        end
        net.WriteBool(y != nil)
        if ( y != nil ) then
            net.WriteUInt(y, 16)
        end
    net.SendToServer()
end
