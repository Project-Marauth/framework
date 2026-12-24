ADDON.OnCharacterLoaded = nil
hook.Remove("OnCharacterLoaded", "marauth_addon_hook_crafting_OnCharacterLoaded")

--- Loads private crafting persistence after the active character's backpack and equipment cache finish hydrating.
function ADDON:OnCharacterInventoryLoaded(client, character)
    if ( !IsValid(client) or client:GetCharacter() != character ) then
        return
    end

    marauth.crafting:LoadCharacter(character)
end

--- Releases the crafting load barrier once the schema-prefixed SQL table is prepared.
function ADDON:OnDatabaseTablesReady()
    marauth.crafting.bPersistenceReady = true
    marauth.crafting.persistenceTable = marauth.database:Table("crafting")
    marauth.crafting:RecoverPersistentDrops()
end

--- Stops the character's attendance without dropping its queue when switching characters.
function ADDON:PreCharacterUnloaded(client, character)
    marauth.crafting.attendance[character:GetID()] = nil
end

--- Releases unfinished original reservations at the accepted bench after a disconnect.
function ADDON:PlayerDisconnected(client)
    marauth.crafting:DisconnectPlayer(client)
end

--- Checkpoints nearby owners and retries durable bench drops at a bounded cadence.
function ADDON:Think()
    if ( (self.nextCraftingTick or 0) > CurTime() ) then return end

    self.nextCraftingTick = CurTime() + 0.25
    marauth.crafting:Tick()
end

--- Reconciles the durable journal only after the ordinary world item pickup commits.
function ADDON:OnItemPickedUp(client, definition, count, extras, entity)
    local token = extras and extras["transaction.worldDrop"]
    if ( isstring(token) ) then
        local rowID = tonumber(string.match(token, "^%d+:(%d+):"))
        marauth.crafting:OnWorldItemPickedUp(rowID, token)
    end
end

--- Reconciles loaded queues after schema content registries finish refreshing.
function ADDON:OnSchemaLoaded()
    for charID in pairs(marauth.crafting.states) do
        local character = marauth.character.stored[charID]
        if ( character and character.inventory ) then
            marauth.crafting:RefundMissing(character)
        end
    end
end

--- Deletes the departed character's private state and all its surviving escrow rows.
function ADDON:OnCharacterDeleted(client, charID, character)
    local CRAFTING = marauth.crafting
    CRAFTING.deletedCharacters[charID] = true
    CRAFTING.dropStates[charID] = nil
    CRAFTING.attendance[charID] = nil
    CRAFTING.disconnectRequested[charID] = nil
    CRAFTING.sessions[charID] = nil

    for token, consumed in pairs(CRAFTING.consumedDrops) do
        if ( consumed.charID == charID ) then CRAFTING.consumedDrops[token] = nil end
    end

    local function destroy(bSuccess)
        local state = CRAFTING.states[charID]
        if ( !bSuccess or !state ) then
            return
        end

        local statements = {{sql = "DELETE FROM " .. marauth.database:Table("crafting") .. " WHERE charID = ?", parameters = {charID}}}
        local itemTable = marauth.database:Table("items")
        local ids = {}
        for _, tool in ipairs(state.tools) do
            ids[#ids + 1] = tool.id
        end

        for _, job in ipairs(state.jobs) do
            for _, input in ipairs(job.inputs) do
                ids[#ids + 1] = input.id
            end
        end

        for _, id in ipairs(ids) do
            statements[#statements + 1] = {sql = "DELETE FROM " .. itemTable .. " WHERE id = ? AND invID = 0", parameters = {id}}
        end

        marauth.database:Batch(statements, function(_, ok)
            if ( !ok ) then
                return
            end

            for _, id in ipairs(ids) do
                marauth.item.row.cache[id] = nil
            end

            CRAFTING.states[charID] = nil
            CRAFTING.knownBlueprints[charID] = nil
            CRAFTING.researchMirrors[charID] = nil
            CRAFTING.escrowToolCounts[charID] = nil
            CRAFTING.quotes[charID] = nil
            CRAFTING.requests[charID] = nil
        end)
    end

    if ( CRAFTING.states[charID] ) then
        destroy(true)
    elseif ( character ) then
        CRAFTING:LoadCharacter(character, destroy)
    end
end
