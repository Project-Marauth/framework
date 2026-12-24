--- Server net handlers for the admin storage UI. Every handler gates on the `storage.admin` privilege and logs the action with the actor's steamID64 so audit trails are easy to grep.
---@realm server

--- Validates that the caller is a valid admin player, logging and refusing non-admin attempts.
---@realm server
---@param client Player The player attempting the admin action.
---@return boolean bAllowed True when the caller is a valid admin, false otherwise.
local function adminGate(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    if ( !client:HasPrivilege(MARAUTH_PRIV_STORAGE_ADMIN) ) then
        marauth.util:PrintWarning("[STORAGE] '" .. client:SteamName() .. "' attempted a storage admin call without the privilege")
        return false
    end

    return true
end

--- Returns a wire-friendly summary row for a record. The character-name lookup walks loaded characters first; offline owners fall back to the raw id.
---@realm server
---@param record table The storage record to summarize.
---@return table summary A flat table of id, type, charID, charName, invID, entity, items, and title fields.
local function summarize(record)
    local charName = ""
    if ( record:GetCharID() > 0 ) then
        for _, c in player.Iterator() do
            local character = c:GetCharacter()
            if ( istable(character) and ( tonumber(character.id) or 0 ) == record:GetCharID() ) then
                charName = character:GetName() or ""
                break
            end
        end
    end

    local entityDesc = ""
    for key, binding in pairs(marauth.storage.bindings) do
        if ( marauth.storage.bindingRecord[key] == record:GetID() and IsValid(binding.entity) ) then
            entityDesc = string.format("%s @ %s", binding.entity:GetClass(), tostring(binding.entity:GetPos()))
            break
        end
    end

    local inventory = marauth.inventory:Get(record:GetInvID())
    local items = 0
    if ( istable(inventory) and istable(inventory.items) ) then
        for _ in pairs(inventory.items) do items = items + 1 end
    end

    return {
        id       = record:GetID(),
        type     = record:GetType(),
        charID   = record:GetCharID(),
        charName = charName,
        invID    = record:GetInvID(),
        entity   = entityDesc,
        items    = items,
        title    = record:GetTitle(),
    }
end

--- Admin: replies with a sorted list of summary rows for every storage record.
---@realm server
---@param client Player The admin requesting the record list.
net.Receive("marauth.storage.admin.list", function(len, client)
    if ( !adminGate(client) ) then return end

    local rows = {}
    marauth.storage:ForEachRecord(function(record)
        rows[#rows + 1] = summarize(record)
    end)

    table.sort(rows, function(a, b) return a.id < b.id end)

    local packed = sfs.encode({ rows = rows })
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.storage.admin.list")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(client)
end)

--- Admin: opens a record's container with admin privileges, bypassing ownership access checks.
---@realm server
---@param client Player The admin opening the record.
---@param recordID number Id of the storage record to open.
net.Receive("marauth.storage.admin.open", function(len, client)
    local recordID = net.ReadUInt(32)
    if ( !adminGate(client) ) then return end

    local record = marauth.storage:GetRecord(recordID)
    if ( !istable(record) or record:IsTransient() ) then return end

    marauth.util:Print(string.format("[STORAGE] admin %s opened record %d", client:SteamID64(), record:GetID()))
    marauth.storage:Open(client, record, { admin = true })
end)

--- Admin: applies a mutation to a record. Supported `payload.op` values are "reassign", "detach", "clear", "delete", and "link".
---@realm server
---@param client Player The admin performing the mutation.
---@param payload table Mutation descriptor with recordID, op, and op-specific fields (charID / otherID).
net.Receive("marauth.storage.admin.mutate", function(len, client)
    local payload = net.ReadTable()
    if ( !adminGate(client) ) then return end
    if ( !istable(payload) ) then return end

    local record = marauth.storage:GetRecord(payload.recordID)
    if ( !istable(record) or record:IsTransient() ) then return end

    local op = tostring(payload.op or "")
    marauth.util:Print(string.format("[STORAGE] admin %s mutate op=%s record=%d",
        client:SteamID64(), op, record:GetID()))

    if ( op == "reassign" ) then
        marauth.storage:ReassignRecord(record, tonumber(payload.charID) or 0)
    elseif ( op == "detach" ) then
        for key, attachedID in pairs(marauth.storage.bindingRecord) do
            if ( attachedID == record:GetID() ) then
                marauth.storage:DetachRecordFromBinding(key)
            end
        end
    elseif ( op == "clear" ) then
        marauth.storage:ClearRecord(record)
    elseif ( op == "delete" ) then
        marauth.storage:DeleteRecord(record)
    elseif ( op == "link" ) then
        local other = marauth.storage:GetRecord(tonumber(payload.otherID))
        if ( istable(other) ) then marauth.storage:LinkRecords(record, other) end
    end
end)
