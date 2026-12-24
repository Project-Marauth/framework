--- Client half of the lootable service. The loot UI deliberately REUSES the storage container view in the F1 inventory tab: the server's `lootable.open` push records which entity owns the freshly opened session and pops the tab, and the inventory composer's Think surfaces the cached session through `GetOpenSession`. This indirection exists because lootable entities carry no storage binding key: the tab's own trace flow can neither request nor keep these sessions alive, and a client-driven `storage.open` on them is deliberately impossible server-side.
---@realm client

-- Anchor of the lootable session the server last opened for us: { recordID, entity }. nil when none.
marauth.lootable.active = marauth.lootable.active or nil

--- Returns the entity, recordID, and cached storage session of the live lootable session. Self-cleaning: returns nil (and drops the anchor) when the entity died, the session cache was forgotten, or the player left take range: so the composer's close branch runs on the same tick the session stops being valid.
---@realm client
---@return Entity|nil entity The container entity anchoring the session.
---@return number|nil recordID The storage record id of the session.
---@return table|nil session The cached session from `marauth.storage.openSessions`.
function marauth.lootable:GetOpenSession()
    local active = self.active
    if ( !istable(active) ) then return nil end

    local session = marauth.storage.openSessions[active.recordID]
    if ( !istable(session) or !istable(session.inventory) ) then
        self.active = nil
        return nil
    end

    local entity = active.entity
    if ( !IsValid(entity) ) then
        self.active = nil
        return nil
    end

    local client = marauth.client
    if ( !IsValid(client) or client:EyePos():DistToSqr(entity:GetPos()) > ( MARAUTH_LOOTABLE_ACCESS_DISTANCE * MARAUTH_LOOTABLE_ACCESS_DISTANCE ) ) then
        self.active = nil
        return nil
    end

    return entity, active.recordID, session
end

--- Anchors a freshly opened search session to the entity it was taken from and surfaces the F1 inventory tab (the same flip "storage.requestMenu" performs for bound storage). The session itself must already have arrived via "storage.opened"; the multiplexed channel preserves order, so the composer's next Think finds it in the cache. Anything searched through a server-granted session, not only lootable containers, opens through here.
---@realm client
---@param recordID number Storage record id of the opened session.
---@param entity Entity Entity the session is anchored to.
function marauth.lootable:OpenSession(recordID, entity)
    recordID = tonumber(recordID)
    if ( !recordID or !IsValid(entity) ) then return end

    self.active = { recordID = recordID, entity = entity }

    if ( !IsValid(marauth.ui.tab) ) then
        vgui.Create("marauth.tab")
    end

    timer.Simple(0, function()
        if ( !IsValid(marauth.ui.tab) ) then return end
        if ( !isfunction(marauth.ui.tab.OpenInventoryTab) ) then return end

        marauth.ui.tab:OpenInventoryTab()
    end)
end

-- Server push after a completed search of a lootable container.
net.Receive("marauth.lootable.open", function()
    local recordID = net.ReadUInt(32)
    local entIndex = net.ReadUInt(32)

    marauth.lootable:OpenSession(recordID, ents.GetByIndex(tonumber(entIndex) or 0))
end)

-- A close for our record (walk-away, refill kicking every watcher, tab close) invalidates the anchor.
hook.Add("OnStorageContainerClosed", "marauth.lootable.sessionClosed", function(recordID)
    local active = marauth.lootable.active
    if ( istable(active) and active.recordID == recordID ) then
        marauth.lootable.active = nil
    end
end)

-- Any OTHER record opening replaces this player's single server-side session (doors / lockers do this silently), so the loot anchor must drop with it. Fires before "lootable.open" re-arms the anchor on a fresh search, so the ordering is safe for back-to-back lootables too.
hook.Add("OnStorageContainerOpened", "marauth.lootable.sessionSuperseded", function(recordID)
    local active = marauth.lootable.active
    if ( istable(active) and active.recordID != recordID ) then
        marauth.lootable.active = nil
    end
end)
