--- Client receivers for the barber: opening the panel, answering a styling request, and reporting refusals.
---@realm client

-- Human wording for each refusal code. The server sends the code rather than a sentence so the copy lives on the client with the rest of the UI text.
local FAIL_TEXT = {
    [MARAUTH_BARBER_FAIL_NO_KIT]     = "@barber.fail.no_kit",
    [MARAUTH_BARBER_FAIL_NO_TARGET]  = "@barber.fail.no_target",
    [MARAUTH_BARBER_FAIL_NO_CONSENT] = "@barber.fail.no_consent",
    [MARAUTH_BARBER_FAIL_RANGE]      = "@barber.fail.range",
    [MARAUTH_BARBER_FAIL_INVALID]    = "@barber.fail.invalid",
    [MARAUTH_BARBER_FAIL_BUSY]       = "@barber.fail.busy",
}

net.Receive("marauth.barber.open", function()
    local target = net.ReadPlayer()
    local bAdmin = net.ReadBool()

    if ( IsValid(marauth.barber.panel) ) then
        marauth.barber.panel:Remove()
    end

    if ( !IsValid(target) ) then return end

    marauth.barber.panel = vgui.Create("marauth.barber.panel")
    marauth.barber.panel:SetTarget(target, bAdmin)
end)

net.Receive("marauth.barber.refused", function()
    local reason = net.ReadString()

    marauth.client:Notify(FAIL_TEXT[reason] or "@barber.fail.default", MARAUTH_TYPE_NOTICE)
end)

net.Receive("marauth.barber.awaiting", function()
    local target = net.ReadPlayer()
    if ( !IsValid(target) ) then return end

    marauth.client:Notify(marauth.language:Get("barber.awaiting", target:SteamName()), MARAUTH_TYPE_NOTICE)
end)

--- The consent prompt. Deliberately a plain yes / no on the subject's own screen: it is the only thing standing between a stylist and someone else's appearance, so it is never implied by proximity or by holding an item.
net.Receive("marauth.barber.asked", function()
    local actor = net.ReadPlayer()
    if ( !IsValid(actor) ) then return end

    Derma_Query(
        marauth.language:Get("barber.asked", actor:SteamName()),
        marauth.language:Get("barber.title"),
        marauth.language:Get("barber.button.allow"), function()
            net.Start("marauth.barber.respond")
                net.WriteBool(true)
            net.SendToServer()
        end,
        marauth.language:Get("barber.button.refuse"), function()
            net.Start("marauth.barber.respond")
                net.WriteBool(false)
            net.SendToServer()
        end
    )
end)
