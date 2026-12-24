--- Screen effect: applies a full-screen colour tint to occupants while they remain inside the zone.
marauth.zone.effects:Register("screen", {
    --- Stores the configured screen tint colour on the player when they enter.
    ---@realm shared
    ---@param client Player The player entering the zone.
    ---@param zone table The zone definition being entered.
    ---@param params table Effect parameters; expects a `tint` Color or {r,g,b,a} table.
    OnEnter = function(client, zone, params)
        if ( !SERVER ) then
            return
        end

        local tint = params.tint
        if ( !istable(tint) and !IsColor(tint) ) then
            return
        end

        client:SetLocalSyncVar("zone.screenTint", {
            tint.r or tint[1] or 0,
            tint.g or tint[2] or 0,
            tint.b or tint[3] or 0,
            tint.a or tint[4] or 80,
        })
    end,

    --- Clears the stored screen tint when the player leaves.
    ---@realm shared
    ---@param client Player The player exiting the zone.
    ---@param zone table The zone definition being exited.
    ---@param params table Effect parameters supplied by the zone definition.
    OnExit = function(client, zone, params)
        if ( !SERVER ) then
            return
        end

        client:SetLocalSyncVar("zone.screenTint", nil)
    end,
})

if ( CLIENT ) then
    hook.Add("HUDPaint", "marauth.zone.screenTint", function()
        local client = marauth.client
        if ( !IsValid(client) ) then
            return
        end

        local tint = client:GetSyncVar("zone.screenTint", nil)
        if ( !istable(tint) ) then
            return
        end

        marauth.render.Draw(0, 0, 0, ScrW(), ScrH(), Color(tint[1] or 0, tint[2] or 0, tint[3] or 0, tint[4] or 80))
    end)
end
