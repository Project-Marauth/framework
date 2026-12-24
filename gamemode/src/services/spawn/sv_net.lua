--- Server receiver for spawn selection. Everything the client sends is treated as a suggestion: the sequence proves the click belongs to the current opening and the label is re-resolved against the character's live zones, never against the list that happened to be sent when the picker opened.
---@realm server

--- Tells the client why their pick was rejected and, when a selection is still open, re-sends it so they are never left staring at a dead menu.
---@realm server
---@param client Player Player to refuse.
---@param reason string Human-readable sentence shown as a notification.
---@param bResend? boolean Re-send the current selection after refusing.
local function refuse(client, reason, bResend)
    net.Start("marauth.spawn.refused")
        net.WriteString(reason)
    net.Send(client)

    marauth.util:PrintDebug("Refused spawn selection for " .. client:Nick() .. ": " .. reason)

    if ( bResend ) then
        marauth.spawn:Resend(client)
    end
end

--- Commits a player's chosen spawn zone.
---@realm server
---@param client Player The requesting player.
---@param sequence number The sequence echoed back from the `spawn.open` payload.
---@param label string The chosen zone label.
net.Receive("marauth.spawn.select", function(len, client)
    local sequence = net.ReadUInt(32)
    local label = net.ReadString()

    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local session = marauth.spawn:GetSession(client)
    if ( !session ) then
        refuse(client, "@spawn.refuse.expired")
        return
    end

    if ( tonumber(sequence) != session.sequence ) then
        refuse(client, "@spawn.refuse.noLongerCurrent", true)
        return
    end

    if ( !isstring(label) or label == "" or #label > 128 ) then
        refuse(client, "@spawn.refuse.malformed", true)
        return
    end

    local character = client:GetCharacter()
    if ( !istable(character) ) then
        refuse(client, "@spawn.refuse.notPlaying")
        marauth.spawn:Cancel(client)
        return
    end

    if ( !marauth.spawn:GetLoadOption(client, label) and !table.HasValue(marauth.spawn:GetZoneLabels(character), label) ) then
        refuse(client, "@spawn.refuse.notAvailable", true)
        return
    end

    local position = session.points and session.points[label] or marauth.spawn:PickPointInZone(character, label)
    if ( !position ) then
        refuse(client, "@spawn.refuse.unresolved", true)
        return
    end

    marauth.spawn:Commit(client, position, label)
end)
