--- Server-side puzzle net handlers. `puzzle.move` carries a batch of moves for the open session and `puzzle.cancel` closes it. Both are checked against the session the server holds; the client never says which puzzle, tier or mode it plays.
---@realm server

net.Receive("marauth.puzzle.move", function(len, client)
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) or !istable(payload.moves) ) then return end

    local input = ( payload.input == "press" or payload.input == "input" ) and payload.input or nil

    marauth.puzzle:Move(client, payload.token, payload.moves, input)
end)

net.Receive("marauth.puzzle.cancel", function(len, client)
    local payload = net.ReadTable()
    if ( !istable(payload) or !isstring(payload.token) ) then return end

    local session = marauth.puzzle:GetSession(client)
    if ( !session or session.token != payload.token ) then return end

    marauth.puzzle:Pause(session, MARAUTH_PUZZLE_REASON_CANCELLED)
end)
