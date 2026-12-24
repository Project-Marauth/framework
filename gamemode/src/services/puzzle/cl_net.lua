--- Client-side puzzle net handlers: `puzzle.open` sets the sphere up, `puzzle.update` applies what the server decided about a batch of moves, and `puzzle.close` takes it down.
---@realm client

net.Receive("marauth.puzzle.open", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) or !isstring(payload.type) ) then return end

    marauth.puzzle:Open(payload)
end)

net.Receive("marauth.puzzle.update", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) ) then return end

    marauth.puzzle:Update(payload)
end)

net.Receive("marauth.puzzle.close", function()
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) ) then return end

    marauth.puzzle:Close(payload)
end)
