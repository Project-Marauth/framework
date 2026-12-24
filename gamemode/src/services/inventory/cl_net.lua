--- Client-side inventory networking. Owns the `inventory.sync` receiver, runs an integrity check on the received payload, and exposes thin `marauth.inventory:Request*` senders so UI code does not need to know the exact net-message names.
---@realm client

-- Walks the received items map and lists rowIDs whose class isn't in the local registry. Mismatches usually mean the schema dropped an item between sessions; the server prunes those. The cap is read per call rather than snapshotted at file scope: this service loads with the `low` tier, long before `marauth.schema:LoadConfig` gives the schema its chance to override the framework default.
local function findUnknownIDs(inventory)
    local invalid = {}
    if ( !istable(inventory) or !istable(inventory.items) ) then
        return invalid
    end

    local reportCap = MARAUTH_CONFIG_INTEGRITY_REPORT_CAP

    for rowID, entry in pairs(inventory.items) do
        if ( istable(entry) and !marauth.item:Get(entry.class) ) then
            invalid[#invalid + 1] = rowID
            if ( #invalid >= reportCap ) then break end
        end
    end

    return invalid
end

--- Rebuilds the local character's inventory, equipment and apparel from the mirror and tells the UI. Before the character has arrived the result is parked and attached once it has.
---@realm client
function marauth.inventory:ApplyMirror()
    local client = marauth.client
    local mirror = self.mirror
    if ( !marauth.util:IsValidPlayer(client) or !istable(mirror) ) then return end

    local inventory = self:Deserialize(mirror)
    if ( !istable(inventory) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then
        local clientTable = client:GetTable()
        clientTable.marauth = clientTable.marauth or {}
        clientTable.marauth.pendingInventory = inventory
        clientTable.marauth.pendingEquipment = mirror.equipment
        clientTable.marauth.pendingApparel   = mirror.apparel
        clientTable.marauth.pendingClasses   = mirror.classes
        return
    end

    character.inventory   = inventory
    character.equipment   = mirror.equipment
    character.apparel     = mirror.apparel
    character.itemClasses = mirror.classes

    local invalid = findUnknownIDs(inventory)
    if ( #invalid > 0 ) then
        net.Start("marauth.inventory.integrityFailed")
            net.WriteUInt(#invalid, 16)
            for i = 1, #invalid do
                net.WriteInt(invalid[i], 32)
            end
        net.SendToServer()
    end

    hook.Run("OnInventoryUpdated", inventory)
end

--- Returns an empty copy of an inventory for `:ReadChanges` to fill.
---@realm client
---@param id number Inventory id.
---@return table mirror
function marauth.inventory:CreateMirror(id)
    return { id = id, items = {}, classes = {}, durability = {}, data = {}, equipment = {}, apparel = {} }
end

--- Reads the rest of a sync message, after its full flag, revision and id, and patches a mirror with it. The other end is `INVENTORY:SendChanges`.
---@realm client
---@param mirror table Copy of the inventory to patch.
---@return boolean bLast False while more messages of the same sync follow.
---@return table touched Map of every changed or removed row id to its condition, or to false when it has none.
function marauth.inventory:ReadChanges(mirror)
    local touched = {}

    if ( net.ReadBool() ) then
        mirror.width = net.ReadUInt(16)
        mirror.height = net.ReadUInt(16)
        mirror.data = net.ReadTable()
        mirror.equipment = net.ReadTable()
        mirror.apparel = net.ReadTable()
    end

    for i = 1, net.ReadUInt(16) do
        local rowID = net.ReadInt(32)

        mirror.items[rowID] = nil
        mirror.classes[rowID] = nil
        mirror.durability[rowID] = nil
        touched[rowID] = false
    end

    local classes = {}

    while ( net.ReadBool() ) do
        local rowID = net.ReadInt(32)
        local index = net.ReadUInt(12)
        local class = classes[index]

        if ( index == 0 ) then
            class = net.ReadString()
            classes[#classes + 1] = class
        end

        mirror.classes[rowID] = class
        mirror.items[rowID] = nil
        mirror.durability[rowID] = nil
        touched[rowID] = false

        if ( net.ReadBool() ) then
            mirror.items[rowID] = { class = class, x = net.ReadUInt(16), y = net.ReadUInt(16) }
        end

        if ( net.ReadBool() ) then
            mirror.durability[rowID] = net.ReadDouble()
            touched[rowID] = mirror.durability[rowID]
        end

        if ( net.ReadBool() ) then
            local data = net.ReadTable()
            if ( mirror.items[rowID] ) then mirror.items[rowID].data = data end
        end
    end

    return net.ReadBool(), touched
end

--- Applies one inventory message from the server. The client keeps a plain copy of what it was sent (`marauth.inventory.mirror`) and patches it; once the last message of a sync is in, the live inventory is rebuilt from that copy. A revision that does not follow the previous one means a message was missed, so the client asks for a full copy instead of drawing a wrong bag.
---@realm client
net.Receive("marauth.inventory.sync", function()
    local bFull = net.ReadBool()
    local revision = net.ReadUInt(16)
    local id = net.ReadInt(32)
    local mirror = marauth.inventory.mirror

    if ( bFull ) then
        mirror = marauth.inventory:CreateMirror(id)
        marauth.inventory.mirror = mirror
        marauth.durability:Replace({})
    elseif ( !mirror or mirror.id != id or revision != ( mirror.revision + 1 ) % 65536 ) then
        if ( mirror ) then
            marauth.inventory.mirror = nil
            marauth.inventory:RequestSync()
        end

        return
    end

    mirror.revision = revision

    local bLast, touched = marauth.inventory:ReadChanges(mirror)
    local conditions = {}

    for rowID, condition in pairs(touched) do
        marauth.durability.values[rowID] = nil
        conditions[rowID] = condition or nil
    end

    marauth.durability:Merge(conditions)

    if ( bLast ) then
        marauth.inventory:ApplyMirror()
    end
end)

-- Reattach a pending inventory once the character finally lands.
hook.Add("OnCharacterSet", "marauth.inventory.attachPending", function(client, character)
    if ( !marauth.util:IsValidPlayer(client) or !istable(character) ) then return end

    local clientTable = client:GetTable()
    if ( !istable(clientTable.marauth) ) then return end

    local pending = clientTable.marauth.pendingInventory
    if ( !istable(pending) ) then return end

    character.inventory   = pending
    character.equipment   = clientTable.marauth.pendingEquipment or {}
    character.apparel     = clientTable.marauth.pendingApparel or {}
    character.itemClasses = clientTable.marauth.pendingClasses or {}

    clientTable.marauth.pendingInventory = nil
    clientTable.marauth.pendingEquipment = nil
    clientTable.marauth.pendingApparel   = nil
    clientTable.marauth.pendingClasses   = nil

    hook.Run("OnInventoryUpdated", pending)
end)

-- ---------------------------------------------------------------------------
-- Action result handler
-- ---------------------------------------------------------------------------

net.Receive("marauth.inventory.actionResult", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or payload.ok ) then return end

    local reason = isstring(payload.reason) and marauth.language:Translate(payload.reason) or marauth.language:Get("inventory.action.failed")
    if ( marauth.notifications and marauth.notifications.Add ) then
        marauth.notifications:Add(reason, 4, MARAUTH_TYPE_ALERT or 1)
    end

    marauth.inventory:RequestSync()
end)

net.Receive("marauth.item.syncvar", function()
    local itemID = net.ReadType()
    local key = net.ReadString()
    local value = net.ReadType()

    local item = marauth.item.stored[itemID]
    if ( !istable(item) ) then return end

    item:SetData(key, value)
end)

-- ---------------------------------------------------------------------------
-- Request helpers (UI sugar)
-- ---------------------------------------------------------------------------

--- Asks the server to resend the full inventory payload.
---@realm client
function marauth.inventory:RequestSync()
    net.Start("marauth.inventory.requestSync")
    net.SendToServer()
end

--- Requests moving a single row to a backpack grid cell.
---@realm client
---@param rowID number Inventory row id to move.
---@param x number Target grid X.
---@param y number Target grid Y.
function marauth.inventory:RequestMove(rowID, x, y)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.move")
        net.WriteInt(rowID, 32)
        net.WriteInt(x, 16)
        net.WriteInt(y, 16)
    net.SendToServer()
end

--- Requests moving a whole stack to a backpack grid cell.
---@realm client
---@param rowID number Inventory row id to move.
---@param x number Target grid X.
---@param y number Target grid Y.
function marauth.inventory:RequestMoveStack(rowID, x, y)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.moveStack")
        net.WriteInt(rowID, 32)
        net.WriteInt(x, 16)
        net.WriteInt(y, 16)
    net.SendToServer()
end

--- Requests splitting `takeCount` items off a stack into a new row.
---@realm client
---@param rowID number Stack row id to split from.
---@param takeCount number Number of items to peel off.
function marauth.inventory:RequestSplitStack(rowID, takeCount)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.splitStack")
        net.WriteInt(rowID, 32)
        net.WriteUInt(takeCount, 32)
    net.SendToServer()
end

--- Requests swapping two misc equipment slots.
---@realm client
---@param fromIndex number Source misc slot index.
---@param toIndex number Destination misc slot index.
function marauth.inventory:RequestSwapMisc(fromIndex, toIndex)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.swapMisc")
        net.WriteUInt(fromIndex, 8)
        net.WriteUInt(toIndex, 8)
    net.SendToServer()
end

--- Requests dropping a row into the world.
---@realm client
---@param rowID number Inventory row id to drop.
function marauth.inventory:RequestDrop(rowID)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.drop")
        net.WriteInt(rowID, 32)
    net.SendToServer()
end

--- Requests dropping an equipped item straight from its slot into the world, without routing it back through the backpack first. Addressed by slot rather than by rowID because an equipped row isn't in the inventory's item map for the server to look up.
---@realm client
---@param slotKey string Equipment slot key to empty onto the ground.
---@param miscIndex? number Misc slot index when the target slot holds multiple items.
function marauth.inventory:RequestDropEquipped(slotKey, miscIndex)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.dropEquipped")
        net.WriteString(slotKey)
        net.WriteBool(miscIndex != nil)
        if ( miscIndex != nil ) then
            net.WriteUInt(miscIndex, 8)
        end
    net.SendToServer()
end

--- Apparel counterpart to `RequestDropEquipped`: drops a worn item straight off the character into the world.
---@realm client
---@param slotKey string Apparel slot key to empty onto the ground.
function marauth.inventory:RequestDropWorn(slotKey)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.dropWorn")
        net.WriteString(slotKey)
    net.SendToServer()
end

--- Requests equipping a row into an equipment slot.
---@realm client
---@param rowID number Inventory row id to equip.
---@param slotKey string Equipment slot key.
---@param miscIndex? number Misc slot index when the target slot holds multiple items.
function marauth.inventory:RequestEquip(rowID, slotKey, miscIndex)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.equip")
        net.WriteInt(rowID, 32)
        net.WriteString(slotKey)
        net.WriteBool(miscIndex != nil)
        if ( miscIndex != nil ) then
            net.WriteUInt(miscIndex, 8)
        end
    net.SendToServer()
end

--- Requests unequipping an item back into the backpack at an optional target cell.
---@realm client
---@param slotKey string Equipment slot key.
---@param miscIndex? number Misc slot index to unequip from.
---@param targetX? number Target backpack grid X.
---@param targetY? number Target backpack grid Y.
function marauth.inventory:RequestUnequip(slotKey, miscIndex, targetX, targetY)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.unequip")
        net.WriteString(slotKey)
        net.WriteBool(miscIndex != nil)
        if ( miscIndex != nil ) then
            net.WriteUInt(miscIndex, 8)
        end
        net.WriteBool(targetX != nil)
        if ( targetX != nil ) then
            net.WriteInt(targetX, 16)
        end
        net.WriteBool(targetY != nil)
        if ( targetY != nil ) then
            net.WriteInt(targetY, 16)
        end
    net.SendToServer()
end

--- Requests wearing an apparel row into an apparel slot.
---@realm client
---@param rowID number Inventory row id to wear.
---@param slotKey string Apparel slot key.
function marauth.inventory:RequestWear(rowID, slotKey)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.wear")
        net.WriteInt(rowID, 32)
        net.WriteString(slotKey)
    net.SendToServer()
end

--- Requests removing worn apparel back into the backpack at an optional target cell.
---@realm client
---@param slotKey string Apparel slot key.
---@param targetX? number Target backpack grid X.
---@param targetY? number Target backpack grid Y.
function marauth.inventory:RequestUnwear(slotKey, targetX, targetY)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.unwear")
        net.WriteString(slotKey)
        net.WriteBool(targetX != nil)
        if ( targetX != nil ) then
            net.WriteInt(targetX, 16)
        end
        net.WriteBool(targetY != nil)
        if ( targetY != nil ) then
            net.WriteInt(targetY, 16)
        end
    net.SendToServer()
end

--- Requests starting the use action on a row.
---@realm client
---@param rowID number Inventory row id to use.
function marauth.inventory:RequestUse(rowID)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.use")
        net.WriteInt(rowID, 32)
    net.SendToServer()
end

--- Requests running a named item action on a row.
---@realm client
---@param rowID number Inventory row id to act on.
---@param actionName string Registered action name.
function marauth.inventory:RequestAction(rowID, actionName)
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return end

    net.Start("marauth.inventory.performAction")
        net.WriteBool(rowID != nil)
        if ( rowID != nil ) then
            net.WriteInt(rowID, 32)
        end
        net.WriteString(actionName)
    net.SendToServer()
end
