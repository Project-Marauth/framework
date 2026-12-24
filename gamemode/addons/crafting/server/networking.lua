local CRAFTING = marauth.crafting

--- Replies to the owner and refreshes the workspace only while the same station remains usable.
function CRAFTING:SendResult(client, station, bSuccess, result, code, character)
    if ( !IsValid(client) ) then
        return
    end

    if ( character and client:GetCharacter() != character ) then
        return
    end

    local current = client:GetCharacter()

    local resultValue = {
        characterID = istable(current) and current:GetID() or 0,
        ok = bSuccess,
        code = code,
        message = code and string.Replace(code, "_", " ") or "Done",
    }

    net.Start("marauth.crafting.result")
        net.WriteTable(resultValue)
    net.Send(client)

    local bAllowed = self:CanUseStation(client, station)
    if ( bAllowed ) then
        local packed = sfs.encode(self:Snapshot(client:GetCharacter(), station))
        local bCompressed = #packed > 60000

        if ( bCompressed ) then
            packed = util.Compress(packed)
        end

        net.Start("marauth.crafting.snapshot")
            net.WriteBool(bCompressed)
            net.WriteUInt(#packed, 16)
            net.WriteData(packed, #packed)
        net.Send(client)
    end
end

--- Opens a validated station, loading durable state before sending the owner snapshot.
function CRAFTING:Open(client, station)
    local bAllowed, _, code = self:CanUseStation(client, station)
    if ( !bAllowed ) then
        self:SendResult(client, station, false, nil, code)
        return
    end

    local character = client:GetCharacter()
    if ( self.pending[character:GetID()] ) then
        self:SendResult(client, station, false, nil, "LOADING")
        return
    end

    self:LoadCharacter(character, function(bSuccess, failure)
        if ( !IsValid(client) or client:GetCharacter() != character ) then
            return
        end

        if ( !CRAFTING:CanUseStation(client, station) ) then
            return
        end

        if ( !bSuccess ) then
            CRAFTING:SendResult(client, station, false, nil, failure or "DATABASE_FAILED")
            return
        end

        CRAFTING:RefundMissing(character, function(bReconciled)
            if ( !IsValid(client) or client:GetCharacter() != character or !CRAFTING:CanUseStation(client, station) ) then
                return
            end

            if ( !bReconciled ) then
                CRAFTING:SendResult(client, station, false, nil, "BUSY")
                return
            end

            CRAFTING.sessions[character:GetID()] = station

            local packed = sfs.encode(CRAFTING:Snapshot(character, station))
            local bCompressed = #packed > 60000

            if ( bCompressed ) then
                packed = util.Compress(packed)
            end

            net.Start("marauth.crafting.snapshot")
                net.WriteBool(bCompressed)
                net.WriteUInt(#packed, 16)
                net.WriteData(packed, #packed)
            net.Send(client)
        end)
    end)
end

--- Sends the owner what their private storage holds, so recipes can point at materials kept elsewhere. One lookup runs per character at a time; a request arriving during it repeats the lookup once afterwards, so the last answer is never older than the last request.
---@param client Player
function CRAFTING:SendStored(client)
    local character = client:GetCharacter()
    if ( !istable(character) ) then
        return
    end

    local id = character:GetID()
    if ( self.storedLookups[id] != nil ) then
        self.storedLookups[id] = true
        return
    end

    self.storedLookups[id] = false

    marauth.storage:GetOwnedItemCounts(id, function(sources)
        local bRepeat = self.storedLookups[id]
        self.storedLookups[id] = nil

        if ( !IsValid(client) or client:GetCharacter() != character ) then
            return
        end

        local payload = {
            characterID = id,
            sources = sources,
        }

        net.Start("marauth.crafting.stored")
            net.WriteTable(payload)
        net.Send(client)

        if ( bRepeat ) then
            self:SendStored(client)
        end
    end)
end

net.Receive("marauth.crafting.open", function(len, client)
    local station = net.ReadEntity()

    CRAFTING:Open(client, station)
end)

net.Receive("marauth.crafting.requestStored", function(len, client)
    CRAFTING:SendStored(client)
end)

net.Receive("marauth.crafting.submit", function(len, client)
    local station = net.ReadEntity()
    local recipeID = net.ReadString()
    local count = net.ReadUInt(8)
    local token = net.ReadString()
    local requestID = net.ReadString()

    if ( !isstring(recipeID) or #recipeID > 128 ) then
        return
    end

    local bAllowed, code = CRAFTING:ValidateSubmission(client, station, token, requestID)
    if ( !bAllowed ) then
        CRAFTING:SendResult(client, station, false, nil, code)
        return
    end

    local character = client:GetCharacter()
    CRAFTING:Submit(client, station, recipeID, function(ok, result, failure)
        CRAFTING:SendResult(client, station, ok, result, failure, character)
    end, count)
end)

net.Receive("marauth.crafting.cancel", function(len, client)
    local station
    if ( net.ReadBool() ) then
        station = net.ReadEntity()
    end

    local jobID = net.ReadUInt(32)

    if ( !isnumber(jobID) or jobID < 1 or jobID != math.floor(jobID) ) then
        return
    end

    local character = client:GetCharacter()
    CRAFTING:Cancel(client, station, jobID, function(ok, result, code)
        CRAFTING:SendResult(client, station, ok, result, code, character)
    end)
end)

net.Receive("marauth.crafting.claim", function(len, client)
    local station = net.ReadEntity()

    local character = client:GetCharacter()
    CRAFTING:Claim(client, station, function(ok, result, code)
        CRAFTING:SendResult(client, station, ok, result, code, character)
    end)
end)

net.Receive("marauth.crafting.learnBlueprint", function(len, client)
    local rowID = net.ReadUInt(32)
    if ( !isnumber(rowID) ) then
        return
    end

    local character = client:GetCharacter()
    CRAFTING:LearnBlueprint(client, rowID, function(ok, result, code)
        CRAFTING:SendResult(client, nil, ok, result, code, character)
    end)
end)
