--- Net handlers behind the Funnels section. Every one checks the section's privilege through `marauth.admin:CanAccessSection` before reading anything, so a modified client cannot pull reports it was never shown. The network strings and the packing are in `shared/net.lua`.
---@realm server

local funnels = marauth.funnels

--- Whether a player may read funnel reports right now.
---@realm server
---@param client Player
---@return boolean
local function canRead(client)
    if ( !funnels:IsActive() or !marauth.util:IsValidPlayer(client) ) then return false end
    if ( !istable(marauth.admin) or !isfunction(marauth.admin.CanAccessSection) ) then return false end

    return marauth.admin:CanAccessSection(client, "funnels")
end

--- Packs a report to send, leaving out the rarest milestones when the whole list would not fit in one message. Funnels are always kept whole.
---@realm server
---@param report table
---@return string|nil packed
---@return boolean bCompressed
function funnels:PackReport(report)
    local packed, bCompressed = self:Pack(report)
    if ( packed ) then return packed, bCompressed end

    local milestones = {}
    for i = 1, #report.milestones do
        milestones[i] = report.milestones[i]
    end

    table.sort(milestones, function(a, b) return a.n > b.n end)

    local total = #milestones
    local trimmed = {}
    for key, value in pairs(report) do
        trimmed[key] = value
    end

    local keep = total
    while ( keep > 0 ) do
        keep = math.floor(keep / 2)

        trimmed.milestones = {}
        for i = 1, keep do
            trimmed.milestones[i] = milestones[i]
        end

        packed, bCompressed = self:Pack(trimmed)
        if ( packed ) then
            marauth.util:PrintWarning("[funnels] The report lists " .. total .. " milestones, too many for one message; sending the " .. keep .. " reached most often.")
            return packed, bCompressed
        end
    end

    return nil, false
end

net.Receive(MARAUTH_FUNNELS_NET_REQUEST, function(len, client)
    local filter = funnels:ReadFilter()
    local bFresh = net.ReadBool()

    if ( !canRead(client) ) then return end

    if ( bFresh ) then
        funnels.reportCache[funnels:GetFilterKey(filter)] = nil
    end

    funnels:GetReport(filter, function(report)
        if ( !IsValid(client) ) then return end

        local packed, bCompressed = funnels:PackReport(report)
        if ( !packed ) then
            marauth.util:PrintWarning("[funnels] A report could not be packed to send to " .. tostring(client) .. ".")
            return
        end

        net.Start(MARAUTH_FUNNELS_NET_REPORT)
            funnels:WritePacked(packed, bCompressed)
        net.Send(client)
    end)
end)

net.Receive(MARAUTH_FUNNELS_NET_MILESTONE, function(len, client)
    local subject = net.ReadString()
    local id = net.ReadString()
    local filter = funnels:ReadFilter()

    if ( !canRead(client) ) then return end
    if ( !funnels:IsSubject(subject) or !funnels:IsValidID(id) ) then return end

    funnels:BuildMilestoneDetail(subject, id, filter, function(detail)
        if ( !IsValid(client) ) then return end

        local packed, bCompressed = funnels:Pack(detail)
        if ( !packed ) then return end

        net.Start(MARAUTH_FUNNELS_NET_MILESTONE)
            funnels:WritePacked(packed, bCompressed)
        net.Send(client)
    end)
end)
