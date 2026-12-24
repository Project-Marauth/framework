--- Exchanges a backpack item for all its salvage outputs atomically.
---@param client Player
---@param rowID number
---@return boolean
function marauth.breakdown:BreakDown(client, rowID)
    local ecosystem = marauth.crafting.ecosystem
    local character, inventory = ecosystem:GetInventory(client)
    if ( !character ) then
        return false
    end

    local definition = ecosystem:GetRow(inventory, rowID)
    if ( !definition ) then
        return false
    end

    local give = ecosystem:BuildOutputs(definition.breakdownResult)
    if ( !give ) then
        return false
    end

    local spec = { remove = {rowID}, give = give }
    ecosystem:StageAward(spec, character, definition.scavengeSkill or MARAUTH_CONFIG_SKILL_SCAVENGING, definition.scavengeXP, function()
        if ( IsValid(client) and isstring(definition.breakdownSound) and definition.breakdownSound != "" ) then
            client:EmitSound(definition.breakdownSound)
        end
    end)

    return marauth.production:Exchange(client, spec, function(actor, activeCharacter, activeInventory)
        return activeCharacter == character and activeInventory == inventory and ecosystem:GetRow(activeInventory, rowID) == definition
    end, function(bSuccess, result, code)
        if ( bSuccess and IsValid(client) and client:GetCharacter() == character ) then
            hook.Run("OnItemBrokenDown", client, definition, rowID)
        end

        local reason = code == "NO_SPACE" and "@crafting.breakdown.noroom" or code
        ecosystem:Reply(client, bSuccess, bSuccess and "@crafting.breakdown.recovered" or reason)
    end)
end
