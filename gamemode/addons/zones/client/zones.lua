local incoming

--- Rehydrates shared geometry records from the authoritative server projection.
---@param payload table
local function ReceiveRegistry(payload)
    if ( !istable(payload) or !istable(payload.zones) ) then
        return
    end

    if ( !incoming or incoming.token != payload.token ) then
        incoming = { token = payload.token, total = payload.total, pages = {}, settings = payload.settings }
    end

    incoming.pages[payload.page] = payload.zones

    for pageIndex = 1, incoming.total do
        if ( !incoming.pages[pageIndex] ) then
            return
        end
    end

    local stored = {}
    for pageIndex = 1, incoming.total do
        for _, zone in ipairs(incoming.pages[pageIndex]) do
            stored[zone.id] = zone
        end
    end

    marauth.zone.stored = stored
    marauth.zone.layoutSettings = incoming.settings or {}
    incoming = nil
    marauth.zone:RebuildCaches()
    hook.Run("marauth.zone.synced")

    if ( marauth.zone.editor.HandleZonesSynced ) then
        marauth.zone.editor:HandleZonesSynced()
    end
end

net.Receive("marauth.zone.registry", function()
    local payload = net.ReadTable()
    ReceiveRegistry(payload)
end)

local lastShownID = ""

net.Receive("marauth.zone.changed", function()
    local newID = net.ReadString()
    local oldID = net.ReadString()

    if ( !isstring(newID) ) then
        return
    end

    local zone = newID != "" and (marauth.zone.logical[newID] or marauth.zone:Get(newID)) or nil
    hook.Run("OnZoneChangedClient", zone, oldID)

    if ( newID == "" ) then
        lastShownID = ""
    end

    if ( !zone or zone.id == lastShownID ) then
        return
    end

    lastShownID = zone.id

    if ( marauth.zone.ui ) then
        marauth.zone.ui:Show(zone, { oldID = oldID })
    end
end)

net.Receive("marauth.zones.editor.commit", function()
    local payload = net.ReadTable()

    marauth.zone.editor:HandleCommit(payload)
end)

net.Receive("marauth.zones.editor.state", function()
    local payload = net.ReadTable()

    marauth.zone.editor:HandleStatePayload(payload)
end)
