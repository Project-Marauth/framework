--- Client half of the draw state mirror: keeps each player's `EF_NODRAW` in line with `MARAUTH_PLAYER_NODRAW_SYNCVAR`. The engine flag can be left stale on a client after the server cleared it, which made players invisible until a full update; the SyncVar arrives over the reliable net channel and is the source of truth here. The same sweep applies the server's hull width and detaches networked entities left stuck on the local view model by client-only state.
---@realm client

-- When each player's drawn state was first seen disagreeing with the server, keyed by player. Weak keys, so a player who leaves mid-disagreement drops out on their own.
marauth.player.noDrawMismatch = marauth.player.noDrawMismatch or setmetatable({}, { __mode = "k" })

--- Whether a player's drawn state can be compared against the mirror. The engine sets `EF_NODRAW` itself for the dead, for observers and for passengers a vehicle hides, without going through `SetNoDraw`, so those players are left alone; a dormant player is left alone because their flag is refreshed when they come back into view.
---@realm client
---@param target Player
---@return boolean bComparable
function marauth.player:CanReconcileNoDraw(target)
    if ( !IsValid(target) or target == LocalPlayer() ) then return false end
    if ( target:IsDormant() or !target:Alive() ) then return false end
    if ( target:InVehicle() ) then return false end
    if ( target:GetObserverMode() != OBS_MODE_NONE ) then return false end

    return true
end

--- Corrects every player whose drawn state has disagreed with the server for longer than `MARAUTH_PLAYER_NODRAW_GRACE`. A correction is logged, so how often the engine leaves the flag stale can be read from the client console.
---@realm client
function marauth.player:ReconcileNoDraw()
    local mismatch = self.noDrawMismatch
    local now = CurTime()

    for _, target in player.Iterator() do
        if ( !self:CanReconcileNoDraw(target) ) then
            mismatch[target] = nil
            continue
        end

        local bNoDraw = target:GetSyncVar(MARAUTH_PLAYER_NODRAW_SYNCVAR, false) == true

        if ( target:GetNoDraw() == bNoDraw ) then
            mismatch[target] = nil
            continue
        end

        local since = mismatch[target]

        if ( since == nil ) then
            mismatch[target] = now
            continue
        end

        if ( now - since < MARAUTH_PLAYER_NODRAW_GRACE ) then continue end

        mismatch[target] = nil
        target:SetNoDraw(bNoDraw)

        marauth.util:PrintWarning("Corrected a stale draw state on " .. target:Nick() .. " (now " .. ( bNoDraw and "hidden" or "visible" ) .. ").")
    end
end

--- Whether a child of the local view model is a networked entity that only client Lua put there. Hands, weapons and clientside models belong on the view model; a networked prop never does, and one found there was glued on by a stale `gmod_hands` attach (seen live with an Industrial shipment crate covering a player's eyes).
---@realm client
---@param child Entity
---@param hands Entity
---@return boolean bStray
function marauth.player:IsStrayViewModelChild(child, hands)
    if ( !IsValid(child) or child == hands ) then return false end
    if ( child:EntIndex() <= 0 or child:IsWeapon() ) then return false end
    if ( child:GetClass() == "gmod_hands" or child:GetClass() == "viewmodel" ) then return false end

    return true
end

--- Detaches every networked entity stuck on the local player's view models and puts it back where the server has it. The server never parents props to a view model, so the network update that would undo the client-side parent never comes and the entity stays on the player's face until a rejoin.
---@realm client
function marauth.player:ReconcileViewModelChildren()
    local client = LocalPlayer()
    if ( !IsValid(client) ) then return end

    local hands = client:GetHands()

    for index = 0, 2 do
        local viewModel = client:GetViewModel(index)
        if ( !IsValid(viewModel) ) then continue end

        for _, child in ipairs(viewModel:GetChildren()) do
            if ( !self:IsStrayViewModelChild(child, hands) ) then continue end

            child:RemoveEffects(EF_BONEMERGE)
            child:SetParent(NULL)
            child:SetPos(child:GetNetworkOrigin())
            child:SetAngles(child:GetNetworkAngles())

            marauth.util:PrintWarning("Detached " .. tostring(child) .. " from the view model, where only client state had put it.")
        end
    end
end

--- Applies the server's hull width from `MARAUTH_PLAYER_HULL_SYNCVAR` to `target` when it differs from the hull the client holds, so movement prediction and traces use the same hull as the server.
---@realm client
---@param target Player
function marauth.player:ReconcileHull(target)
    if ( !IsValid(target) ) then return end

    local width = target:GetSyncVar(MARAUTH_PLAYER_HULL_SYNCVAR)
    if ( !isnumber(width) or target:GetHullWidth() == width ) then return end

    target:SetHullWidth(width)
end

hook.Add("EntitySyncVarChanged", "marauth.player.hull", function(entity, var)
    if ( var != MARAUTH_PLAYER_HULL_SYNCVAR or !entity:IsPlayer() ) then return end

    marauth.player:ReconcileHull(entity)
end)

timer.Create("marauth.player.nodraw", MARAUTH_PLAYER_NODRAW_SWEEP_INTERVAL, 0, function()
    marauth.player:ReconcileNoDraw()
    marauth.player:ReconcileViewModelChildren()

    for _, target in player.Iterator() do
        marauth.player:ReconcileHull(target)
    end
end)
