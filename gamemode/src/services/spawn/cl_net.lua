--- Client receivers for spawn selection. Each one hands straight to the fade state machine in `cl_ui.lua`, which owns the ordering between the black screen, the payload and the overlay.
---@realm client

--- Opens (or re-opens) the picker. Arrives either behind a black the client already raised on prediction, or cold on the respawn path where nothing preceded it.
---@realm client
---@param payload table Selection payload: `sequence`, `reason`, and the `zones` array of `{ label, count, position, subtext? }`.
net.Receive("marauth.spawn.open", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or !istable(payload.zones) ) then return end

    marauth.spawn:Receive(payload)
end)

--- Confirms the teleport landed, which is the cue to lift the black onto the new position rather than a guess at it.
---@realm client
---@param position Vector Where the server placed the player.
net.Receive("marauth.spawn.close", function()
    local position = net.ReadVector()

    marauth.spawn:FinishCommit()
end)

--- Surfaces a refused pick. The server re-sends the selection alongside this whenever one is still open, so the overlay comes back with a corrected zone list.
---@realm client
---@param reason string Human-readable refusal.
net.Receive("marauth.spawn.refused", function()
    local reason = net.ReadString()
    if ( !isstring(reason) ) then return end

    marauth.spawn:OnRefused(reason)
end)
