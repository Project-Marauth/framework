--- Server receivers for the barber. Every one treats the sender as the only trustworthy thing in the message: the actor is the connection it arrived on, and any target has to have consented for itself.
---@realm server

local function refuse(client, reason)
    net.Start("marauth.barber.refused")
        net.WriteString(reason)
    net.Send(client)
end

-- There is deliberately no receiver for "open the panel" or "ask that person": both are reached through the kit's own item actions, which already run on the server. A net message a client could send to open a styling panel would be one more surface to guard for no gain.

--- The subject's answer. Only ever reaches the request that named this exact player, because the pending table is keyed by them.
net.Receive("marauth.barber.respond", function(len, client)
    local bAccept = net.ReadBool()

    if ( bAccept != true ) then
        local entry = marauth.barber.pending[client:SteamID64()]
        marauth.barber:Clear(client)

        if ( istable(entry) and marauth.util:IsValidPlayer(entry.actor) ) then
            refuse(entry.actor, MARAUTH_BARBER_FAIL_NO_CONSENT)
        end

        return
    end

    local actor = marauth.barber:Accept(client)
    if ( !marauth.util:IsValidPlayer(actor) ) then return end
    if ( !marauth.barber:InRange(actor, client) ) then return refuse(actor, MARAUTH_BARBER_FAIL_RANGE) end
    if ( !marauth.barber:HasKit(actor) ) then return refuse(actor, MARAUTH_BARBER_FAIL_NO_KIT) end

    net.Start("marauth.barber.open")
        net.WritePlayer(client)
        net.WriteBool(false)
    net.Send(actor)
end)


--- Applies a submitted style. The last line of defence: the subject is re-resolved, consent re-checked, the kit re-checked, range re-checked and the style itself re-validated against the target's model, because everything that was true when the panel opened may have stopped being true since.
net.Receive("marauth.barber.style", function(len, client)
    local target = net.ReadPlayer()
    local style = net.ReadTable()

    if ( !istable(style) ) then return end
    if ( !marauth.util:IsValidPlayer(target) ) then return refuse(client, MARAUTH_BARBER_FAIL_NO_TARGET) end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return refuse(client, MARAUTH_BARBER_FAIL_NO_TARGET) end

    local bAdmin = client:HasPrivilege(MARAUTH_PRIV_BARBER_ADMIN)

    if ( !bAdmin ) then
        if ( !marauth.barber:HasKit(client) ) then return refuse(client, MARAUTH_BARBER_FAIL_NO_KIT) end
        if ( !marauth.barber:HasConsent(client, target) ) then return refuse(client, MARAUTH_BARBER_FAIL_NO_CONSENT) end
        if ( !marauth.barber:InRange(client, target) ) then return refuse(client, MARAUTH_BARBER_FAIL_RANGE) end
    end

    local bValid, reason = marauth.barber:IsValidStyle(character, style)
    if ( !bValid ) then return refuse(client, reason) end

    if ( bAdmin and client != target ) then
        marauth.barber:Apply(character, style, client)
        marauth.barber:Clear(target)

        marauth.util:PrintDebug("[Barber] " .. client:SteamName() .. " restyled " .. target:SteamName() .. " via the staff editor")
        return
    end

    marauth.interaction:Begin(client, {
        duration = MARAUTH_BARBER_DURATION,
        label = client == target and "@barber.interaction.self" or "@barber.interaction.other",
        cancelOnMovement = true,
        ctx = { target = target, style = style },
        onCheck = function(actor, ctx)
            if ( !marauth.util:IsValidPlayer(ctx.target) ) then return false end
            if ( !marauth.barber:HasKit(actor) ) then return false end
            if ( !marauth.barber:InRange(actor, ctx.target) ) then return false end

            return true
        end,
        onComplete = function(actor, ctx)
            local liveCharacter = IsValid(ctx.target) and ctx.target:GetCharacter() or nil
            if ( !istable(liveCharacter) ) then return end
            if ( actor != ctx.target and !marauth.barber:HasConsent(actor, ctx.target) ) then return end

            marauth.barber:Apply(liveCharacter, ctx.style, actor)
            marauth.barber:Clear(ctx.target)
        end,
    })
end)
