--- Server-side network handlers for the director addon. All routes are admin-gated except the skip request (which is gated by the active cutscene's `skippable` flag).

--- Returns whether the given player is a valid, connected admin allowed to use the director editor routes.
---@realm server
---@param client Player Player to check.
---@return boolean bIsAdmin True if the player is a valid admin.
local function isAdmin(client)
    return marauth.util:IsValidPlayer(client) and IsValid(client) and client:HasPrivilege(MARAUTH_PRIV_EDIT_DIRECTOR)
end

-- Skip request from a viewer ---------------------------------------------------

net.Receive("marauth.director.cutscene.skip", function(len, client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local id = marauth.director:GetActiveFor(client)
    if ( !id ) then return end

    local cutscene = marauth.director:Get(id)
    if ( !istable(cutscene) or cutscene.skippable == false ) then return end

    marauth.director:Stop(client)
end)

-- Editor: list summaries -------------------------------------------------------

net.Receive("marauth.director.editor.list", function(len, client)
    if ( !isAdmin(client) ) then
        marauth.util:PrintWarning("director.editor.list rejected for non-admin", client)
        return
    end

    local summaries = {}
    for id, cutscene in pairs(marauth.director:GetAll()) do
        summaries[#summaries + 1] = {
            id          = cutscene.id,
            name        = cutscene.name        or cutscene.id,
            description = cutscene.description or "",
            map         = cutscene.map,
            duration    = cutscene.duration    or 0,
        }
    end

    local packed = sfs.encode(summaries)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.director.editor.list.ack")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end)

-- Editor: load full cutscene ---------------------------------------------------

net.Receive("marauth.director.editor.load", function(len, client)
    local id = net.ReadString()
    if ( !isAdmin(client) ) then
        marauth.util:PrintWarning("director.editor.load rejected for non-admin", client)
        return
    end

    if ( !isstring(id) or id == "" ) then return end

    local cutscene = marauth.director:Get(id)
    if ( !istable(cutscene) ) then return end

    local packed = sfs.encode(marauth.director:SerializeCutscene(cutscene))
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.director.editor.load.ack")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end)

-- Editor: save -----------------------------------------------------------------

net.Receive("marauth.director.editor.save", function(len, client)
    local payload = net.ReadTable()
    if ( !isAdmin(client) ) then
        marauth.util:PrintWarning("director.editor.save rejected for non-admin", client)
        return
    end

    if ( !istable(payload) ) then return end

    local cutscene = marauth.director:DeserializeCutscene(payload)
    if ( !istable(cutscene) ) then
        marauth.util:PrintWarning("director.editor.save received undecodable payload from", client)
        return
    end

    if ( !marauth.director:Save(cutscene, client) ) then
        marauth.util:PrintWarning("director.editor.save failed for cutscene '" .. tostring(cutscene.id) .. "'")
        return
    end

    marauth.util:PrintSuccess("[DIRECTOR] Cutscene '" .. cutscene.id .. "' saved by", client)

    local summaries = {}
    for id, c in pairs(marauth.director:GetAll()) do
        summaries[#summaries + 1] = {
            id          = c.id,
            name        = c.name        or c.id,
            description = c.description or "",
            map         = c.map,
            duration    = c.duration    or 0,
        }
    end

    for _, ply in player.Iterator() do
        if ( isAdmin(ply) ) then
            local packed = sfs.encode(summaries)
            local bCompressed = #packed > 60000

            if ( bCompressed ) then
                packed = util.Compress(packed)
            end

            net.Start("marauth.director.editor.list.ack")
                net.WriteBool(bCompressed)
                net.WriteUInt(#packed, 16)
                net.WriteData(packed, #packed)
            net.Send(ply)
        end
    end
end)

-- Editor: delete ---------------------------------------------------------------

net.Receive("marauth.director.editor.delete", function(len, client)
    local id = net.ReadString()
    if ( !isAdmin(client) ) then
        marauth.util:PrintWarning("director.editor.delete rejected for non-admin", client)
        return
    end

    if ( !isstring(id) or id == "" ) then return end
    if ( !marauth.director:Delete(id, client) ) then return end

    marauth.util:PrintSuccess("[DIRECTOR] Cutscene '" .. id .. "' deleted by", client)

    for _, ply in player.Iterator() do
        if ( isAdmin(ply) ) then
            net.Start("marauth.director.editor.deleted")
                net.WriteString(id)
            net.Send(ply)
        end
    end
end)

-- Editor: trigger play ---------------------------------------------------------

net.Receive("marauth.director.editor.play", function(len, client)
    local request = net.ReadTable()
    if ( !isAdmin(client) ) then
        marauth.util:PrintWarning("director.editor.play rejected for non-admin", client)
        return
    end

    if ( !istable(request) or !isstring(request.id) ) then return end

    local target = request.target
    if ( target == "self" ) then
        marauth.director:Play(client, request.id, client)
    elseif ( target == "broadcast" or target == nil ) then
        marauth.director:Play(nil, request.id, client)
    elseif ( isstring(target) ) then
        local found = nil
        for _, ply in player.Iterator() do
            if ( ply:SteamID64() == target ) then
                found = ply
                break
            end
        end

        if ( IsValid(found) ) then
            marauth.director:Play(found, request.id, client)
        end
    end
end)
