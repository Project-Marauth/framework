---@class marauth.deathDrops
--- Server half of the belongings a body carries: which body holds whose items, moving marked items off a character and onto their body, handing them back when a downed character is raised, and discarding them with the body when it goes.
---
--- A downed body only takes its owner's items the first time somebody searches it, so being downed and revived without anyone looking costs nothing. Death and disconnecting while down move everything that is left.
---
--- Rows leave the owner synchronously and wait in `pending` until the body's container exists, because creating it is a database round trip; whatever is still pending when the body disappears is returned or deleted with it.
---@realm server
---@field bodies table Body entity -> body data, for every body this addon has touched.
---@field owners table Owner SteamID64 -> the body they are lying on while downed.

marauth.deathDrops.bodies = marauth.deathDrops.bodies or {}
marauth.deathDrops.owners = marauth.deathDrops.owners or {}

--- Returns the data kept for a body, creating it on first touch. The owner, their character and their backpack size are captured then, while the owner is still embodied, so a later death or disconnect reads the same values.
---@realm server
---@param body Entity Player body.
---@param owner? Player Player lying on it, when known.
---@return table|nil data Body data, or nil when the body is gone.
function marauth.deathDrops:Track(body, owner)
    local data = self.bodies[body]
    if ( istable(data) ) then return data end
    if ( !IsValid(body) ) then return nil end

    data = {
        ownerSteamID64 = body:GetSyncVar("ragdoll.owner", ""),
        ownerCharID = 0,
        width = MARAUTH_INVENTORY_DEFAULT_WIDTH,
        height = MARAUTH_INVENTORY_DEFAULT_HEIGHT,
        pending = {},
        origins = {},
        slots = { equipment = {}, apparel = {} },
        callbacks = {},
    }

    local character = IsValid(owner) and owner:GetCharacter() or nil
    if ( istable(character) ) then
        data.ownerSteamID64 = owner:SteamID64()
        data.ownerCharID = character:GetID()

        local inventory = character:GetInventory()
        if ( istable(inventory) ) then
            data.width = tonumber(inventory.width) or data.width
            data.height = tonumber(inventory.height) or data.height
        end
    end

    self.bodies[body] = data

    return data
end

--- Remembers the body a character went down on, so a disconnect can still find it after the ragdoll and near-death services have let go of it.
---@realm server
---@param client Player Downed player.
---@param body Entity Their body.
function marauth.deathDrops:TrackDowned(client, body)
    if ( !IsValid(body) or !self:Track(body, client) ) then return end

    self.owners[client:SteamID64()] = body
end

--- Whether a row leaves its owner when they die. The item must declare `dropOnDeath`; issued rows are role gear the issued-items pipeline deletes anyway, bound items never leave their owner, and a row mid-transaction belongs to that transaction. Schemas veto individual rows with `CanItemDropOnDeath`.
---@realm server
---@param client Player Owner of the row.
---@param definition table|nil Item definition.
---@param rowID number Row id.
---@return boolean bDrops
function marauth.deathDrops:IsDeathDrop(client, definition, rowID)
    if ( !istable(definition) or definition.dropOnDeath != true ) then return false end
    if ( definition.permanent or definition.soulBound ) then return false end

    local data = marauth.item.row:GetData(rowID)
    if ( data.bIssued or data["transaction.inventory"] ) then return false end

    return hook.Run("CanItemDropOnDeath", client, definition, rowID) != false
end

--- Returns the broken variant an issued row leaves on its owner's corpse, or nil. Issued gear is deleted on death, so a killer would otherwise find nothing where the owner's weapon was; the variant is the salvage item the schema names in `ITEM.brokenVariant` (a broken pistol for a pistol), so the body yields parts and never working role gear. Schemas veto rows with `CanIssuedItemLeaveBrokenVariant`.
---@realm server
---@param client Player Owner of the row.
---@param definition table|nil Item definition.
---@param rowID number Row id.
---@return string|nil class Item class of the broken variant.
function marauth.deathDrops:GetBrokenVariant(client, definition, rowID)
    if ( !MARAUTH_CONFIG_DEATHDROPS_ISSUED_BROKEN_VARIANTS ) then return nil end
    if ( !istable(definition) or !isstring(definition.brokenVariant) or definition.permanent or definition.soulBound ) then return nil end
    if ( !istable(marauth.item:Get(definition.brokenVariant)) ) then return nil end
    if ( marauth.item.row:GetData(rowID).bIssued != true ) then return nil end
    if ( hook.Run("CanIssuedItemLeaveBrokenVariant", client, definition, rowID) == false ) then return nil end

    return definition.brokenVariant
end

--- Mints the broken variant of every issued item a dying character holds, equipped or carried. The issued rows themselves stay where they are for the death strip to delete; the variants come back loose for the body's grid, since a salvage item has no slot to lie in.
---@realm server
---@param client Player Owner.
---@return table minted Array of `{ rowID, class, origin }`.
function marauth.deathDrops:MintBrokenVariants(client)
    local minted = {}

    local character = client:GetCharacter()
    local inventory = istable(character) and character:GetInventory() or nil
    if ( !istable(inventory) or inventory.bAtomicExchange ) then return minted end

    local classes = {}
    for _, _, definition, rowID in character:IterEquipment() do
        classes[#classes + 1] = self:GetBrokenVariant(client, definition, rowID)
    end

    for _, definition, rowID in character:IterApparel() do
        classes[#classes + 1] = self:GetBrokenVariant(client, definition, rowID)
    end

    for rowID, _, definition in inventory:Items_Iter() do
        classes[#classes + 1] = self:GetBrokenVariant(client, definition, rowID)
    end

    for i = 1, #classes do
        local rowID = marauth.item.row:Insert(classes[i])
        if ( rowID ) then
            minted[#minted + 1] = { rowID = rowID, class = classes[i], origin = { kind = "backpack" } }
        end
    end

    return minted
end

--- Takes every death drop off a character: equipped and worn items through `ReleaseEquipment` / `ReleaseApparel` (so the weapon is stripped, magazines are captured and bodygroups recompute), backpack rows by detaching them. Each row comes back loose with a note of where it was, so it can be put back. A `canUnequip` veto keeps the item where it is. Both the inventory and the character are saved straight away, so a crash cannot leave the character still pointing at rows that now lie on a body.
---@realm server
---@param client Player Owner.
---@return table taken Array of `{ rowID, class, origin }`.
function marauth.deathDrops:DetachDrops(client)
    local taken = {}

    local character = client:GetCharacter()
    local inventory = istable(character) and character:GetInventory() or nil
    if ( !istable(inventory) or inventory.bAtomicExchange ) then return taken end

    local equipped = {}
    for slotKey, miscIndex, definition, rowID in character:IterEquipment() do
        if ( self:IsDeathDrop(client, definition, rowID) ) then
            equipped[#equipped + 1] = { rowID = rowID, class = definition.id, origin = { kind = "equipment", slot = slotKey, miscIndex = miscIndex } }
        end
    end

    for i = 1, #equipped do
        local item = equipped[i]
        if ( inventory:ReleaseEquipment(character, item.origin.slot, item.origin.miscIndex) ) then
            taken[#taken + 1] = item
        end
    end

    local worn = {}
    for slotKey, definition, rowID in character:IterApparel() do
        if ( self:IsDeathDrop(client, definition, rowID) ) then
            worn[#worn + 1] = { rowID = rowID, class = definition.id, origin = { kind = "apparel", slot = slotKey } }
        end
    end

    for i = 1, #worn do
        local item = worn[i]
        if ( inventory:ReleaseApparel(character, item.origin.slot) ) then
            taken[#taken + 1] = item
        end
    end

    local carried = {}
    for rowID, entry, definition in inventory:Items_Iter() do
        if ( self:IsDeathDrop(client, definition, rowID) ) then
            carried[#carried + 1] = { rowID = rowID, class = entry.class, origin = { kind = "backpack", x = entry.x, y = entry.y } }
        end
    end

    for i = 1, #carried do
        if ( inventory:_DetachItem(carried[i].rowID) ) then
            taken[#taken + 1] = carried[i]
        end
    end

    if ( taken[1] != nil ) then
        inventory:InventoryChanged()
        marauth.inventory:Save(inventory)
        marauth.character:Save(character)
    end

    return taken
end

--- Moves a character's remaining death drops onto their body and settles them into its container.
---@realm server
---@param client Player Owner.
---@param body Entity Their body.
---@return number count Rows taken off the owner by this call.
function marauth.deathDrops:DropToBody(client, body)
    local data = self:Track(body, client)
    if ( !istable(data) ) then return 0 end

    local taken = self:DetachDrops(client)
    for i = 1, #taken do
        data.pending[#data.pending + 1] = taken[i]
    end

    if ( data.pending[1] != nil ) then
        self:Settle(body)
    end

    return #taken
end

--- Resolves (or creates) the storage record behind a body and calls back with it and its inventory, or with nil on failure. Concurrent callers share one INSERT through the pending-callback queue and are answered in the order they asked, which is what lets a search queued behind a drop see the dropped items. A record created for a body that vanished meanwhile is deleted again.
---@realm server
---@param body Entity Player body.
---@param callback function function(record|nil, inventory|nil)
function marauth.deathDrops:EnsureContainer(body, callback)
    local data = self.bodies[body]
    if ( !istable(data) ) then
        callback(nil)
        return
    end

    local record = data.recordID and marauth.storage:GetRecord(data.recordID) or nil
    if ( istable(record) ) then
        marauth.storage:LoadInventoryForRecord(record, function(bLoaded, inventory)
            if ( !bLoaded ) then
                callback(nil)
                return
            end

            callback(record, inventory)
        end)

        return
    end

    data.callbacks[#data.callbacks + 1] = callback
    if ( data.bPendingCreate ) then return end

    data.bPendingCreate = true

    marauth.storage:CreateRecord(MARAUTH_DEATHDROPS_STORAGE_TYPE, data.ownerCharID, { ownerSteamID64 = data.ownerSteamID64 }, function(bCreated, created)
        data.bPendingCreate = false

        local callbacks = data.callbacks
        data.callbacks = {}

        if ( !bCreated or !istable(created) or self.bodies[body] != data ) then
            if ( bCreated and istable(created) ) then
                marauth.storage:DeleteRecord(created)
            end

            for i = 1, #callbacks do
                callbacks[i](nil)
            end

            return
        end

        data.recordID = created:GetID()

        local inventory = created:GetInventory()
        if ( istable(inventory) ) then
            inventory.width = data.width
            inventory.height = data.height
        end

        for i = 1, #callbacks do
            callbacks[i](created, inventory)
        end
    end)
end

--- Finds a cell for `class` in a body's container, adding rows up to `MARAUTH_CONFIG_DEATHDROPS_MAX_ROWS` when the owner was carrying more than their backpack size holds (equipped and worn items never took backpack space).
---@realm server
---@param inventory table Body container.
---@param class string Item class.
---@return number|nil x
---@return number|nil y
local function findRoom(inventory, class)
    local x, y = inventory:FindStackOrEmptyPosition(class)

    while ( !x and inventory.height < MARAUTH_CONFIG_DEATHDROPS_MAX_ROWS ) do
        inventory.height = inventory.height + 1
        x, y = inventory:FindStackOrEmptyPosition(class)
    end

    return x, y
end

--- Reads the row held in one of a body's slots.
---@realm server
---@param map table Body slot map, shaped like `character.equipment` or `character.apparel`.
---@param slotKey string Slot key.
---@param miscIndex number|nil Misc slot index.
---@return number|nil rowID
local function getSlot(map, slotKey, miscIndex)
    if ( slotKey == MARAUTH_EQUIPMENT_MISC ) then
        return istable(map[slotKey]) and map[slotKey][miscIndex] or nil
    end

    return map[slotKey]
end

--- Writes or clears the row held in one of a body's slots.
---@realm server
---@param map table Body slot map.
---@param slotKey string Slot key.
---@param miscIndex number|nil Misc slot index.
---@param rowID number|nil Row to hold, or nil to clear.
local function setSlot(map, slotKey, miscIndex, rowID)
    if ( slotKey == MARAUTH_EQUIPMENT_MISC ) then
        map[slotKey] = istable(map[slotKey]) and map[slotKey] or {}
        map[slotKey][miscIndex] = rowID
        return
    end

    map[slotKey] = rowID
end

--- Keeps an item that was equipped or worn in the same slot on the body, so a search shows it where its owner carried it. The row stays loose (its owning inventory is none) and is listed in the record's data, which is what lets `PurgeOrphans` delete it after a crash.
---@realm server
---@param data table Body data.
---@param item table `{ rowID, class, origin }`.
---@return boolean bHeld False when it was carried in the backpack, or its slot is already taken.
local function holdInSlot(data, item)
    local origin = item.origin
    if ( !istable(origin) or !isstring(origin.slot) ) then return false end
    if ( origin.kind != "equipment" and origin.kind != "apparel" ) then return false end

    local miscIndex = origin.kind == "equipment" and origin.miscIndex or nil
    if ( origin.slot == MARAUTH_EQUIPMENT_MISC and !isnumber(miscIndex) ) then return false end

    local map = data.slots[origin.kind]
    if ( getSlot(map, origin.slot, miscIndex) ) then return false end

    setSlot(map, origin.slot, miscIndex, item.rowID)

    return true
end

--- Returns the body data whose container is a record, or nil.
---@realm server
---@param recordID number Body record id.
---@return table|nil data
function marauth.deathDrops:GetBodyByRecordID(recordID)
    for _, data in pairs(self.bodies) do
        if ( data.recordID == recordID ) then return data end
    end

    return nil
end

--- Returns copies of a body's slots for a search, `{ equipment, apparel }` shaped like `character.equipment` and `character.apparel`.
---@realm server
---@param record table Body record.
---@return table|nil slots
function marauth.deathDrops:GetRecordSlots(record)
    local data = self:GetBodyByRecordID(record:GetID())
    if ( !istable(data) ) then return nil end

    return table.Copy(data.slots)
end

--- Lets go of the row in one of a body's slots so a searcher can take it, and saves the record's list of held rows.
---@realm server
---@param record table Body record.
---@param slotKind string `"equipment"` or `"apparel"`.
---@param slotKey string Slot key.
---@param miscIndex number|nil Misc slot index.
---@return boolean bReleased
---@return string|nil code
function marauth.deathDrops:ReleaseRecordSlot(record, slotKind, slotKey, miscIndex)
    local data = self:GetBodyByRecordID(record:GetID())
    local map = istable(data) and data.slots[slotKind] or nil
    if ( slotKind != "equipment" ) then miscIndex = nil end
    if ( !istable(map) or !getSlot(map, slotKey, miscIndex) ) then return false, "NO_SUCH_ITEM" end

    setSlot(map, slotKey, miscIndex, nil)
    record:GetData().slots = data.slots
    marauth.storage:SaveRecord(record)

    return true
end

--- Takes every row out of a body's slots, with the slot each came from as its origin.
---@realm server
---@param data table Body data, or anything with a `slots` table of the same shape.
---@return table items Array of `{ rowID, class, origin }`.
local function drainSlots(data)
    local items = {}
    for slotKind, map in pairs(istable(data.slots) and data.slots or {}) do
        for slotKey, value in pairs(istable(map) and map or {}) do
            local bMisc = slotKey == MARAUTH_EQUIPMENT_MISC
            local rows = bMisc and istable(value) and value or { [0] = value }
            for miscIndex, rowID in pairs(rows) do
                items[#items + 1] = {
                    rowID = rowID,
                    class = marauth.item.row:GetClass(rowID),
                    origin = { kind = slotKind, slot = slotKey, miscIndex = bMisc and tonumber(miscIndex) or nil },
                }
            end
        end
    end

    data.slots = { equipment = {}, apparel = {} }

    return items
end

--- Places every pending row into the body's container once it exists: equipped and worn items into the same slot on the body, everything else into the grid. Anything that will not fit, or a container that could not be created, spills onto the ground at the body instead of being lost.
---@realm server
---@param body Entity Player body.
function marauth.deathDrops:Settle(body)
    self:EnsureContainer(body, function(record, inventory)
        local data = self.bodies[body]
        if ( !istable(data) or data.pending[1] == nil ) then return end

        local pending = data.pending
        data.pending = {}

        if ( !istable(inventory) ) then
            self:Spill(pending, body:GetPos())
            return
        end

        local leftovers = {}
        local placed = 0
        local held = 0
        for i = 1, #pending do
            local item = pending[i]

            if ( holdInSlot(data, item) ) then
                held = held + 1
                continue
            end

            local x, y = findRoom(inventory, item.class)

            if ( x and inventory:_AttachItem(item.rowID, item.class, x, y) ) then
                data.origins[item.rowID] = item.origin
                placed = placed + 1
            else
                leftovers[#leftovers + 1] = item
            end
        end

        if ( held > 0 and istable(record) ) then
            record:GetData().slots = data.slots
            marauth.storage:SaveRecord(record)
        end

        if ( placed > 0 or held > 0 ) then
            inventory:InventoryChanged()
            marauth.inventory:Save(inventory)
        end

        if ( leftovers[1] != nil ) then
            self:Spill(leftovers, body:GetPos())
        end
    end)
end

--- Drops loose rows into the world as ordinary item entities. Rows that cannot be spawned are deleted, since nothing else would ever reach them again.
---@realm server
---@param items table Array of `{ rowID, class }`.
---@param position Vector Where to drop them.
function marauth.deathDrops:Spill(items, position)
    for i = 1, #items do
        local item = items[i]
        local extras = table.Copy(marauth.item.row:GetData(item.rowID))

        if ( !IsValid(marauth.item.world:Spawn(item.class, item.rowID, extras, position)) ) then
            marauth.item.row:Delete(item.rowID)
        end
    end
end

--- Puts one returned row back where its owner had it: an equipped or worn item straight into its old slot when that is still free, firing the same hooks `GrantEquipped` / `GrantWorn` do, and anything else into its old backpack cell or the first one free.
---@realm server
---@param character table Owner's character.
---@param inventory table Owner's inventory.
---@param item table `{ rowID, class, origin }`.
---@return boolean bPlaced False when there was nowhere to put it.
local function putBack(character, inventory, item)
    local definition = marauth.item:Get(item.class)
    if ( !istable(definition) ) then return false end

    local origin = istable(item.origin) and item.origin or {}

    if ( origin.kind == "equipment" and inventory:IsValidEquipmentSlot(origin.slot, origin.miscIndex) and !character:GetEquipment(origin.slot, origin.miscIndex) ) then
        character:SetEquipment(origin.slot, origin.miscIndex, item.rowID)
        hook.Run("OnItemEquipped", inventory, definition, item.rowID, origin.slot, origin.miscIndex)
        return true
    end

    if ( origin.kind == "apparel" and inventory:IsValidApparelSlot(origin.slot) and !character:GetApparel(origin.slot) ) then
        character:SetApparel(origin.slot, item.rowID)
        hook.Run("OnApparelWorn", inventory, definition, item.rowID, origin.slot)
        return true
    end

    local x, y
    local width = tonumber(definition.width) or 1
    local height = tonumber(definition.height) or 1
    if ( origin.kind == "backpack" and isnumber(origin.x) and isnumber(origin.y) and inventory:IsBackpackRectFree(origin.x, origin.y, width, height, nil, item.class) ) then
        x, y = origin.x, origin.y
    else
        x, y = inventory:FindStackOrEmptyPosition(item.class)
    end

    if ( !x ) then return false end

    return inventory:_AttachItem(item.rowID, item.class, x, y) == true
end

--- Hands a raised character back whatever is still on their body: the container's rows, the rows held in its slots, and anything still waiting to be placed. What does not fit is dropped at their feet.
---@realm server
---@param data table Body data.
---@param client Player Owner, alive and on the same character.
---@param container table|nil The body's container inventory, when it exists.
function marauth.deathDrops:ReturnDrops(data, client, container)
    local items = data.pending
    data.pending = {}

    for _, item in ipairs(drainSlots(data)) do
        items[#items + 1] = item
    end

    if ( istable(container) ) then
        local rowIDs = {}
        for rowID in pairs(container.items) do
            rowIDs[#rowIDs + 1] = rowID
        end

        table.sort(rowIDs)

        for i = 1, #rowIDs do
            local rowID = rowIDs[i]
            local entry = container.items[rowID]

            if ( container:_DetachItem(rowID) ) then
                items[#items + 1] = { rowID = rowID, class = entry.class, origin = data.origins[rowID] }
            end
        end

        container:InventoryChanged()
    end

    if ( items[1] == nil ) then return end

    local character = client:GetCharacter()
    local inventory = istable(character) and character:GetInventory() or nil
    if ( !istable(inventory) or inventory.bAtomicExchange ) then
        self:Spill(items, client:GetPos())
        return
    end

    local spilled = {}
    for i = 1, #items do
        if ( !putBack(character, inventory, items[i]) ) then
            spilled[#spilled + 1] = items[i]
        end
    end

    inventory:InventoryChanged()
    marauth.inventory:Save(inventory)
    marauth.character:Save(character)

    if ( spilled[1] != nil ) then
        self:Spill(spilled, client:GetPos())
    end
end

--- Closes every storage session showing a record, telling each viewer so their inventory tab lets go of it.
---@realm server
---@param record table Body record.
function marauth.deathDrops:CloseRecord(record)
    local recordID = record:GetID()

    for steamID64, session in pairs(marauth.storage.sessions) do
        if ( session.recordID != recordID ) then continue end

        local viewer = player.GetBySteamID64(steamID64)
        if ( IsValid(viewer) ) then
            marauth.storage:Close(viewer)
        else
            marauth.storage.sessions[steamID64] = nil
        end
    end
end

--- Throws away whatever a body still carries: rows waiting to be placed and rows held in its slots are deleted outright, and the container record goes with its contents.
---@realm server
---@param data table Body data.
function marauth.deathDrops:Discard(data)
    for i = 1, #data.pending do
        marauth.item.row:Delete(data.pending[i].rowID)
    end

    data.pending = {}

    for _, item in ipairs(drainSlots(data)) do
        marauth.item.row:Delete(item.rowID)
    end

    local record = data.recordID and marauth.storage:GetRecord(data.recordID) or nil
    if ( !istable(record) ) then return end

    self:CloseRecord(record)
    marauth.storage:DeleteRecord(record)
end

--- Settles a body's belongings when the body leaves the world. A downed body going away because its owner was raised hands everything back to them; a corpse, or a downed body whose owner is gone or dead, takes its belongings with it.
---@realm server
---@param body Entity Removed body.
function marauth.deathDrops:HandleBodyRemoved(body)
    local data = self.bodies[body]
    if ( !istable(data) ) then return end

    self.bodies[body] = nil

    if ( self.owners[data.ownerSteamID64] == body ) then
        self.owners[data.ownerSteamID64] = nil
    end

    local owner = !data.bCorpse and marauth.util:GetPlayerBySteamID64(data.ownerSteamID64) or nil
    local character = IsValid(owner) and owner:Alive() and owner:GetCharacter() or nil

    if ( istable(character) and character:GetID() == data.ownerCharID ) then
        local record = data.recordID and marauth.storage:GetRecord(data.recordID) or nil
        if ( istable(record) ) then
            self:CloseRecord(record)
        end

        self:ReturnDrops(data, owner, istable(record) and record:GetInventory() or nil)
    end

    self:Discard(data)
end

--- Captures how a dying character looked to everybody at that moment: their real name, faction and class, whether their face was covered, and the name every connected character saw them as. The per-viewer names are what keep a corpse showing "Metrocop" to a citizen and a designation to another unit after the owner has respawned as something else.
---@realm server
---@param client Player Dying player.
---@return table identity
function marauth.deathDrops:CaptureIdentity(client)
    local character = client:GetCharacter()

    local identity = {
        charID = istable(character) and character:GetID() or 0,
        name = client:GetName(),
        faction = client:Team(),
        class = istable(character) and character:GetClass() or 0,
        bConcealed = client:GetSyncVar("identityConcealed", false) == true,
        names = {},
    }

    if ( istable(character) and istable(marauth.recognition) ) then
        identity.recognitionKey, identity.recognizedName = marauth.recognition:GetIdentity(client)
    end

    for _, viewer in player.Iterator() do
        local viewerCharacter = viewer != client and viewer:GetCharacter() or nil
        if ( istable(viewerCharacter) ) then
            identity.names[viewerCharacter:GetID()] = client:GetDisplayName(viewer, "world")
        end
    end

    return identity
end

--- Resolves the name a viewer sees on a corpse from its death-time identity. Characters present at the death get exactly what they saw then; anybody else sees the name they were introduced to only if they knew the deceased and their face was uncovered.
---@realm server
---@param identity table Identity from `CaptureIdentity`.
---@param viewer Player Viewing player.
---@return string name
function marauth.deathDrops:ResolveIdentityName(identity, viewer)
    local character = viewer:GetCharacter()
    local charID = istable(character) and character:GetID() or 0

    local seen = identity.names[charID]
    if ( isstring(seen) ) then return seen end

    if ( charID == identity.charID or !istable(marauth.recognition) ) then return identity.name end
    if ( identity.bConcealed or !istable(character) ) then return "@deathdrops.name.unrecognized" end

    local known = character:GetStoredSyncVar("recognition", {})

    return istable(known) and known[identity.recognitionKey or tostring(identity.charID)] == true and (identity.recognizedName or identity.name) or "@deathdrops.name.unrecognized"
end

--- Describes the person on a body for one viewer: the name they see, the faction and class shown beside it, whether the body is a corpse or a downed casualty, and whether it is the viewer's own character's body. A corpse answers from its death-time identity; a downed body from its living owner.
---@realm server
---@param body Entity Player body.
---@param viewer Player Viewing player.
---@return table identity `{ name, faction, class, state, bSelf }`.
function marauth.deathDrops:DescribeBody(body, viewer)
    local state = self:GetBodyState(body)
    local viewerCharacter = viewer:GetCharacter()
    local viewerCharID = istable(viewerCharacter) and viewerCharacter:GetID() or 0

    local data = self.bodies[body]
    if ( istable(data) and istable(data.identity) ) then
        return {
            name = self:ResolveIdentityName(data.identity, viewer),
            faction = data.identity.faction,
            class = data.identity.class,
            state = state,
            bSelf = viewerCharID != 0 and data.identity.charID == viewerCharID,
        }
    end

    local owner = marauth.ragdoll:GetOwner(body)
    local character = IsValid(owner) and owner:GetCharacter() or nil
    if ( istable(character) ) then
        return {
            name = owner:GetDisplayName(viewer, "world"),
            faction = owner:Team(),
            class = character:GetClass(),
            state = state,
            bSelf = owner == viewer,
        }
    end

    return { name = "@deathdrops.name.unknown", faction = 0, class = 0, state = state, bSelf = false }
end

--- Turns a player's body into a searchable corpse: its identity is fixed as it is now, every client learns it is a corpse, all remaining death drops move onto it, and each issued item with a broken variant leaves that variant.
---@realm server
---@param client Player Owner.
---@param body Entity Their body.
---@return number count Rows taken off the owner or minted onto the body.
function marauth.deathDrops:MakeLootable(client, body)
    local data = self:Track(body, client)
    if ( !istable(data) ) then return 0 end

    data.bCorpse = true
    data.identity = self:CaptureIdentity(client)
    body:SetSyncVar("deathDrops.corpse", true)

    if ( self.owners[client:SteamID64()] == body ) then
        self.owners[client:SteamID64()] = nil
    end

    local minted = self:MintBrokenVariants(client)
    for i = 1, #minted do
        data.pending[#data.pending + 1] = minted[i]
    end

    return self:DropToBody(client, body) + #minted
end

--- Handles a death: the body becomes a searchable corpse and, when it carries anything, lives `MARAUTH_CONFIG_DEATHDROPS_CORPSE_LIFETIME` seconds so somebody has the time to find it.
---@realm server
---@param client Player Player that died.
---@param body Entity Their corpse.
function marauth.deathDrops:HandleDeath(client, body)
    if ( !IsValid(body) or !istable(client:GetCharacter()) ) then return end

    local count = self:MakeLootable(client, body)
    local data = self.bodies[body]

    if ( count > 0 or ( istable(data) and data.recordID ) ) then
        marauth.ragdoll:SetLifetime(body, MARAUTH_CONFIG_DEATHDROPS_CORPSE_LIFETIME)
    end
end

--- Disconnecting while downed counts as dying for death drops, so leaving the server is no way to keep them; the body then lingers for the near-death orphan lifetime.
---@realm server
---@param client Player Disconnecting player.
function marauth.deathDrops:HandleDisconnect(client)
    local steamID64 = client:SteamID64()
    local body = self.owners[steamID64]
    self.owners[steamID64] = nil

    local data = IsValid(body) and self.bodies[body] or nil
    if ( istable(data) and !data.bCorpse and istable(client:GetCharacter()) ) then
        self:MakeLootable(client, body)
    end
end

--- Deletes body records no live body owns, together with their contents. Bodies never survive a restart, so these are what a crash left behind; the live check keeps a late re-hydrate from deleting a body somebody is standing over.
---@realm server
function marauth.deathDrops:PurgeOrphans()
    local live = {}
    for _, data in pairs(self.bodies) do
        if ( data.recordID ) then
            live[data.recordID] = true
        end
    end

    local stale = {}
    marauth.storage:ForEachRecord(function(record)
        stale[#stale + 1] = record
    end, function(record)
        return record:GetType() == MARAUTH_DEATHDROPS_STORAGE_TYPE and !live[record:GetID()]
    end)

    for i = 1, #stale do
        for _, item in ipairs(drainSlots({ slots = stale[i]:GetData().slots })) do
            marauth.item.row:Delete(tonumber(item.rowID))
        end

        marauth.storage:DeleteRecord(stale[i])
    end

    if ( stale[1] != nil ) then
        marauth.util:Print(string.format("[Death Drops] Removed %d body container(s) left over from a previous session.", #stale))
    end
end
