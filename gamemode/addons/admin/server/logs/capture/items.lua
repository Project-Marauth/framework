--- Records items changing hands and state: picked up and dropped, used, worn, moved through storage, crafted, broken, given and taken by staff. Item extras never reach a record, which names the item and nothing about the row beyond its id.
---@realm server

local logs = marauth.admin.logs

local USE_WINDOW = 30
local SLOT_THROTTLE = 30
local TRANSFER_WINDOW = 5
local CONTAINER_THROTTLE = 60
local STAFF_SPAWN_WINDOW = 10

-- Storage types whose moves are recorded under their own name rather than as a plain container transfer.
local TRANSFER_TYPES = {
    body = "corpse_looted",
    frisk = "frisk_item_taken",
    lootable = "lootable_item_taken",
}

--- Opens the running count of one item used or spawned by one player.
---@realm server
---@param client Player
---@param definition table
---@return table payload
function logs:OpenItemRecord(client, definition)
    return self:AddItem(self:Snapshot(client), definition, 0)
end

--- Records an item picked up from the world or dropped into it.
---@realm server
---@param id string Log type id.
---@param client Player
---@param definition table
---@param count number
---@param entity Entity|nil
function logs:RecordWorldItem(id, client, definition, count, entity)
    if ( !self:IsHuman(client) or !istable(definition) ) then return end

    local payload = self:AddItem(self:Snapshot(client), definition, tonumber(count) or 1)
    payload.rowId = IsValid(entity) and isfunction(entity.GetRowID) and entity:GetRowID() or nil
    self:Add(id, payload)
end

--- Counts an item use that took effect.
---@realm server
---@param client Player
---@param definition table
---@param bApplied boolean
function logs:OnItemUsedLogged(client, definition, bApplied)
    if ( !bApplied or !self:IsHuman(client) ) then return end

    local payload = self:Coalesce("item_use", client:SteamID64() .. ":" .. definition.id, USE_WINDOW, function()
        return logs:OpenItemRecord(client, definition)
    end)

    payload.count = payload.count + 1
end

--- Records something going into or out of a character's slots. Issued gear is handed out and collected by the framework on every spawn, so only a player's own choices are recorded.
---@realm server
---@param id string Log type id.
---@param inventory table
---@param definition table
---@param rowID number
---@param slotKey string
function logs:RecordSlotChange(id, inventory, definition, rowID, slotKey)
    local client = inventory:GetOwner()
    if ( !self:IsHuman(client) or marauth.item.row:GetData(rowID).bIssued ) then return end
    if ( !self:Throttle(id .. ":" .. client:SteamID64() .. ":" .. definition.id, SLOT_THROTTLE) ) then return end

    local payload = self:AddItem(self:Snapshot(client), definition, 1)
    payload.slot = tostring(slotKey)
    payload.rowId = rowID
    self:Add(id, payload)
end

--- Works out whose belongings an open storage record holds: the person being searched, whoever a body belongs to, or the inventory's owner.
---@realm server
---@param client Player
---@param record table
---@param inventory table The container side of the move.
---@return Player|nil owner
function logs:StorageOwner(client, record, inventory)
    local target = record:GetData().target
    if ( isentity(target) and IsValid(target) ) then return target end

    local grants = marauth.deathDrops and marauth.deathDrops.grants
    local grant = grants and grants[client:SteamID64()]
    if ( istable(grant) and IsValid(grant.body) ) then return marauth.ragdoll:GetOwner(grant.body) end

    return inventory:GetOwner()
end

--- Opens the record for rows of one item moving one way through a container, which a stack does in a burst.
---@realm server
---@param client Player
---@param record table
---@param definition table
---@param rowID number
---@param direction string
---@param from table
---@param to table
---@return table payload
function logs:OpenTransferRecord(client, record, definition, rowID, direction, from, to)
    local payload = self:AddItem(self:Snapshot(client), definition, 0)
    payload.rowId = rowID
    payload.from = from:GetID()
    payload.to = to:GetID()
    payload.direction = direction
    payload.storageType = record:GetType()
    payload.title = isfunction(record.GetTitle) and record:GetTitle() or nil

    local owner = self:StorageOwner(client, record, direction == "toContainer" and to or from)
    if ( owner != client ) then
        self:AddTarget(payload, owner)
    end

    return payload
end

--- Counts rows moved between a player and an open container. Looting a body, searching someone or emptying a lootable is recorded under its own name.
---@realm server
---@param client Player
---@param record table
---@param definition table
---@param rowID number
---@param direction string
---@param from table
---@param to table
function logs:OnStorageTransferLogged(client, record, definition, rowID, direction, from, to)
    if ( !self:IsHuman(client) ) then return end

    local id = TRANSFER_TYPES[record:GetType()] or "item_transfer"
    local key = client:SteamID64() .. ":" .. record:GetID() .. ":" .. tostring(direction) .. ":" .. definition.id
    local payload = self:Coalesce(id, key, TRANSFER_WINDOW, function()
        return logs:OpenTransferRecord(client, record, definition, rowID, direction, from, to)
    end)

    payload.count = payload.count + 1
end

--- Records shared storage opened. Bodies, searches and lootables have their own records, so opening one of those is not repeated here.
---@realm server
---@param client Player
---@param record table
function logs:OnStorageOpenedLogged(client, record)
    if ( !self:IsHuman(client) or TRANSFER_TYPES[record:GetType()] ) then return end
    if ( !self:Throttle("container_opened:" .. client:SteamID64() .. ":" .. record:GetID(), CONTAINER_THROTTLE) ) then return end

    local payload = self:Snapshot(client)
    payload.recordId = record:GetID()
    payload.storageType = record:GetType()
    payload.title = record:GetTitle()
    self:Add("container_opened", payload)
end

--- Records a lootable searched.
---@realm server
---@param client Player
---@param entity Entity
---@param record table
---@param bFresh boolean Whether this search rolled new contents.
function logs:OnLootableSearchedLogged(client, entity, record, bFresh)
    if ( !self:IsHuman(client) ) then return end
    if ( !self:Throttle("lootable_searched:" .. client:SteamID64() .. ":" .. record:GetID(), CONTAINER_THROTTLE) ) then return end

    local payload = self:Snapshot(client)
    payload.recordId = record:GetID()
    payload.lootableClass = entity:GetClass()
    payload.fresh = bFresh == true
    self:Add("lootable_searched", payload)
end

--- Records a locked lootable forced open.
---@realm server
---@param client Player
---@param entity Entity
---@param record table
function logs:OnLootableForcedLogged(client, entity, record)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.recordId = record:GetID()
    payload.lootableClass = entity:GetClass()
    self:Add("lootable_forced", payload)
end

--- Records a search of a restrained person.
---@realm server
---@param client Player
---@param target Player
function logs:OnPlayerSearchedLogged(client, target)
    if ( !self:IsHuman(client) or !self:IsHuman(target) ) then return end

    self:Add("player_searched", self:AddTarget(self:Snapshot(client), target))
end

--- Records finished crafting jobs collected from a station.
---@realm server
---@param client Player
---@param completed table Jobs collected.
function logs:OnCraftingClaimedLogged(client, completed)
    if ( !self:IsHuman(client) or !istable(completed) ) then return end

    local recipes = {}
    for index, job in ipairs(completed) do
        recipes[index] = tostring(job.recipeID)
    end

    local payload = self:Snapshot(client)
    payload.count = #completed
    payload.recipes = recipes
    self:Add("item_crafted", payload)
end

--- Records a blueprint learned.
---@realm server
---@param client Player
---@param id string
---@param blueprint table
function logs:OnBlueprintLearnedLogged(client, id, blueprint)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Snapshot(client)
    payload.blueprintId = tostring(id)
    payload.blueprintName = istable(blueprint) and blueprint.name or nil
    self:Add("blueprint_learned", payload)
end

--- Records an item wearing out for good.
---@realm server
---@param client Player
---@param definition table
---@param rowID number
---@param context string What wore it out.
function logs:OnItemBrokenLogged(client, definition, rowID, context)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:AddItem(self:Snapshot(client), definition, 1)
    payload.rowId = rowID
    payload.context = tostring(context)
    self:Add("item_broke", payload)
end

--- Records a repair. Every other durability change is wear from ordinary use, which fires far too often to be worth a record.
---@realm server
---@param client Player
---@param definition table
---@param rowID number
---@param value number
---@param previous number
---@param context string
function logs:OnDurabilityLogged(client, definition, rowID, value, previous, context)
    if ( context != "repair" or !self:IsHuman(client) ) then return end

    local payload = self:AddItem(self:Snapshot(client), definition, 1)
    payload.rowId = rowID
    payload.from = previous
    payload.to = value
    self:Add("item_repaired", payload)
end

--- Records an item taken apart for materials.
---@realm server
---@param client Player
---@param definition table
---@param rowID number
function logs:OnItemDismantledLogged(client, definition, rowID)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:AddItem(self:Snapshot(client), definition, 1)
    payload.rowId = rowID
    self:Add("item_dismantled", payload)
end

--- Records staff moving items in or out of someone's backpack. A burst of the same item between the same two people, such as clicking it in the spawn menu over and over, is folded into one record with the total.
---@realm server
---@param id string Log type id.
---@param caller Player|nil
---@param target Player
---@param definition table
---@param count number
function logs:RecordStaffItem(id, caller, target, definition, count)
    if ( !self:IsHuman(target) or !istable(definition) ) then return end

    local callerKey = self:IsHuman(caller) and caller:SteamID64() or "console"
    local key = callerKey .. ":" .. target:SteamID64() .. ":" .. definition.id
    local payload = self:Coalesce(id, key, STAFF_SPAWN_WINDOW, function()
        return logs:AddItem(logs:AddTarget(logs:StaffRecord(caller), target), definition, 0)
    end)

    payload.count = payload.count + ( tonumber(count) or 1 )
end

--- Counts items staff dropped into the world from the spawn menu.
---@realm server
---@param client Player
---@param definition table
function logs:OnStaffItemSpawnedLogged(client, definition)
    if ( !self:IsHuman(client) ) then return end

    local payload = self:Coalesce("item_spawned_by_staff", client:SteamID64() .. ":" .. definition.id, STAFF_SPAWN_WINDOW, function()
        return logs:OpenItemRecord(client, definition)
    end)

    payload.count = payload.count + 1
end

--- Records staff clearing someone's inventory.
---@realm server
---@param caller Player|nil
---@param target Player
---@param count number
---@param scope string
function logs:OnInventoryClearedLogged(caller, target, count, scope)
    if ( !self:IsHuman(target) ) then return end

    local payload = self:AddTarget(self:StaffRecord(caller), target)
    payload.count = count
    payload.scope = scope
    self:Add("inventory_cleared_by_staff", payload)
end

--- Records a finished requisition collected.
---@realm server
---@param client Player
---@param entry table Catalogue entry.
function logs:OnRequisitionClaimedLogged(client, entry)
    if ( !self:IsHuman(client) or !istable(entry) ) then return end

    local payload = self:Snapshot(client)
    payload.itemId = entry.item
    payload.count = entry.count or 1
    self:Add("requisition_collected", payload)
end

logs:Listen("OnItemPickedUp", "items.pickup", function(client, definition, count, extras, entity)
    logs:RecordWorldItem("item_pickup", client, definition, count, entity)
end)

logs:Listen("OnItemDropped", "items.drop", function(client, definition, count, extras, entity)
    logs:RecordWorldItem("item_drop", client, definition, count, entity)
end)

logs:Listen("OnItemUsed", "items.used", function(client, definition, entry, rowID, bApplied)
    logs:OnItemUsedLogged(client, definition, bApplied)
end)

logs:Listen("OnItemEquipped", "items.equipped", function(inventory, definition, rowID, slotKey)
    logs:RecordSlotChange("item_equip", inventory, definition, rowID, slotKey)
end)

logs:Listen("OnItemUnequipped", "items.unequipped", function(inventory, definition, rowID, slotKey)
    logs:RecordSlotChange("item_unequip", inventory, definition, rowID, slotKey)
end)

logs:Listen("OnApparelWorn", "items.worn", function(inventory, definition, rowID, slotKey)
    logs:RecordSlotChange("apparel_worn", inventory, definition, rowID, slotKey)
end)

logs:Listen("OnApparelRemoved", "items.removed", function(inventory, definition, rowID, slotKey)
    logs:RecordSlotChange("apparel_removed", inventory, definition, rowID, slotKey)
end)

logs:Listen("OnStorageItemTransferred", "items.transferred", function(client, record, definition, rowID, direction, from, to)
    logs:OnStorageTransferLogged(client, record, definition, rowID, direction, from, to)
end)

logs:Listen("OnStorageOpened", "items.container", function(client, record)
    logs:OnStorageOpenedLogged(client, record)
end)

logs:Listen("OnLootableSearched", "items.lootable", function(client, entity, record, bFresh)
    logs:OnLootableSearchedLogged(client, entity, record, bFresh)
end)

logs:Listen("OnLootableForcedOpen", "items.forced", function(client, entity, record)
    logs:OnLootableForcedLogged(client, entity, record)
end)

logs:Listen("OnPlayerSearchedPlayer", "items.searched", function(client, target)
    logs:OnPlayerSearchedLogged(client, target)
end)

logs:Listen("OnCraftingClaimed", "items.crafted", function(client, station, completed)
    logs:OnCraftingClaimedLogged(client, completed)
end)

logs:Listen("OnBlueprintLearned", "items.blueprint", function(client, id, blueprint)
    logs:OnBlueprintLearnedLogged(client, id, blueprint)
end)

logs:Listen("OnItemBroken", "items.broken", function(client, definition, rowID, context)
    logs:OnItemBrokenLogged(client, definition, rowID, context)
end)

logs:Listen("OnItemDurabilityChanged", "items.durability", function(client, definition, rowID, value, previous, context)
    logs:OnDurabilityLogged(client, definition, rowID, value, previous, context)
end)

logs:Listen("OnItemBrokenDown", "items.dismantled", function(client, definition, rowID)
    logs:OnItemDismantledLogged(client, definition, rowID)
end)

logs:Listen("OnStaffItemGiven", "items.staff.given", function(caller, target, definition, count)
    logs:RecordStaffItem("item_given_by_staff", caller, target, definition, count)
end)

logs:Listen("OnStaffItemTaken", "items.staff.taken", function(caller, target, definition, count)
    logs:RecordStaffItem("item_taken_by_staff", caller, target, definition, count)
end)

logs:Listen("OnStaffItemSpawned", "items.staff.spawned", function(client, definition)
    logs:OnStaffItemSpawnedLogged(client, definition)
end)

logs:Listen("OnStaffInventoryCleared", "items.staff.cleared", function(caller, target, count, scope)
    logs:OnInventoryClearedLogged(caller, target, count, scope)
end)

logs:Listen("OnRequisitionClaimed", "items.requisition.claimed", function(client, station, entry)
    logs:OnRequisitionClaimedLogged(client, entry)
end)
