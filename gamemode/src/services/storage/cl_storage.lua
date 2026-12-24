---@class marauth.storage
---@field openSessions table<number, table> recordID -> { id, type, charID, invID, title, admin, inventory, slots, classes }; `slots` (`{ equipment, apparel }`) is set for containers with character slots.
---@field activeRecordID number|nil The record the F1 inventory tab currently has open; nil when no container session is up.
--- Client-side storage cache. Keys the open container session by invID so live updates (`storage.sync`) fan out to whichever grid currently shows it. Which panel occupies the tab's left pane (container grid or inspect view) is decided by `marauth.tab.inventory` in `services/inventory/cl_ui.lua`.
---@realm client
marauth.storage = marauth.storage or {}

-- recordID -> { id, type, charID, invID, title, admin, inventory }
marauth.storage.openSessions = marauth.storage.openSessions or {}

-- The record the F1 inventory tab currently has open. Set when a session opens, cleared when it closes; the tab may still be showing the inspect view over the container's pane while this is set.
marauth.storage.activeRecordID = marauth.storage.activeRecordID or nil

--- Caches a session the server opened. Returns the inventory the caller should bind into the container grid.
---@realm client
---@param payload table Session fields from the server (recordID, invID, type, title, charID, admin, bSlots).
---@param mirror table Contents of the container, see `marauth.inventory:ReadChanges`.
---@return table|nil inventory The inventory, or nil when the contents are invalid.
function marauth.storage:StoreSession(payload, mirror)
    self.openSessions[payload.recordID] = {
        id     = payload.recordID,
        type   = payload.type,
        charID = payload.charID,
        invID  = payload.invID,
        title  = payload.title,
        admin  = payload.admin,
        bSlots = payload.bSlots,
    }

    local inventory = self:ApplyMirror(payload.invID, mirror)
    if ( !inventory ) then
        self.openSessions[payload.recordID] = nil
    end

    return inventory
end

--- Rebuilds the cached inventory of every open session showing `invID`.
---@realm client
---@param invID number Inventory id whose cached session should be refreshed.
---@param mirror table Contents of the container, see `marauth.inventory:ReadChanges`.
---@return table|nil inventory The rebuilt inventory, or nil when invalid.
---@return number|nil recordID The record the inventory belongs to, or nil when none matched.
function marauth.storage:ApplyMirror(invID, mirror)
    local inventory = marauth.inventory:Deserialize(mirror)
    if ( !istable(inventory) ) then return nil, nil end

    inventory.durability = mirror.durability

    local recordID

    for id, session in pairs(self.openSessions) do
        if ( session.invID == invID ) then
            session.inventory = inventory
            session.slots = session.bSlots and { equipment = mirror.equipment, apparel = mirror.apparel } or nil
            session.classes = mirror.classes
            recordID = id
        end
    end

    return inventory, recordID
end

--- Drops the cache entry for `recordID` and clears the active flag if it was the one on screen.
---@realm client
---@param recordID number Record id of the session to forget.
function marauth.storage:ForgetSession(recordID)
    recordID = tonumber(recordID)
    if ( !recordID ) then return end

    self.openSessions[recordID] = nil

    if ( self.activeRecordID == recordID ) then
        self.activeRecordID = nil
    end
end

--- Returns the cached session the F1 inventory tab currently has open, if any. Also serves as the "is there somewhere to store to" test for the Store item action.
---@realm client
---@return table|nil session The open session table, or nil when no container is open.
function marauth.storage:GetActiveSession()
    if ( !self.activeRecordID ) then return nil end

    return self.openSessions[self.activeRecordID]
end

--- Marks which cached record is the one currently shown in the container grid.
---@realm client
---@param recordID number Record id to flag as active.
function marauth.storage:SetActiveRecordID(recordID)
    self.activeRecordID = tonumber(recordID)
end
