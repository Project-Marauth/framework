--- Engine events that close an open puzzle: a jump, a hit, death, a second Use press, leaving, changing character. A timer checks reach, the tool in hand and a hack's time.
---@realm server

local SWEEP_INTERVAL = 0.25

timer.Create("marauth.puzzle.sweep", SWEEP_INTERVAL, 0, function()
    if ( !marauth or !marauth.puzzle or !next(marauth.puzzle.sessions) ) then return end

    marauth.puzzle:Sweep()
end)

hook.Add("KeyPress", "marauth.puzzle.keys", function(client, key)
    if ( key == IN_JUMP ) then
        marauth.puzzle:Interrupt(client)
    elseif ( key == IN_USE ) then
        marauth.puzzle:OnUsePressed(client)
    end
end)

hook.Add("EntityTakeDamage", "marauth.puzzle.hurt", function(target, damage)
    if ( !target:IsPlayer() or damage:GetDamage() <= 0 ) then return end

    marauth.puzzle:Interrupt(target)
end)

hook.Add("PlayerDeath", "marauth.puzzle.death", function(client)
    marauth.puzzle:Interrupt(client)
end)

hook.Add("PreCharacterUnloaded", "marauth.puzzle.unload", function(client)
    marauth.puzzle:Interrupt(client, MARAUTH_PUZZLE_REASON_CANCELLED)
    marauth.puzzle.paused[client] = nil
end)

hook.Add("PlayerDisconnected", "marauth.puzzle.forget", function(client)
    marauth.puzzle:Forget(client)
end)
