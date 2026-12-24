local CRAFTING = marauth.crafting

--- Resolves an owned blueprint item against the registry.
local function resolveBlueprint(client, rowID)
    if ( !marauth.util:IsValidPlayer(client) or !client:Alive() or !marauth.inventory:CanInteract(client) ) then
        return nil, nil, nil, "INVALID_PLAYER"
    end

    local character = client:GetCharacter()
    if ( !istable(character) or !istable(character.inventory) ) then
        return nil, nil, nil, "NO_CHARACTER"
    end

    local entry, definition = character.inventory:GetItem(rowID)
    if ( !entry or !definition ) then
        return nil, nil, nil, "NO_SUCH_ITEM"
    end

    local id = marauth.item.row:GetData(rowID).blueprintID or definition.blueprintID or definition.blueprint
    local blueprint = isstring(id) and CRAFTING.blueprints[id] or nil
    if ( !blueprint ) then
        return nil, nil, nil, "UNKNOWN_BLUEPRINT"
    end

    if ( !CRAFTING.states[character:GetID()] ) then
        CRAFTING:LoadCharacter(character)
        return nil, nil, nil, "LOADING"
    end

    if ( CRAFTING:KnowsBlueprint(character, id) ) then
        return nil, nil, nil, "ALREADY_KNOWN"
    end

    return character, id, blueprint
end

--- Studies an owned blueprint and consumes it only when learning and inventory removal commit together, firing `OnBlueprintLearned(client, id, blueprint)` once they have.
---@param client Player
---@param rowID number
---@param callback? function
function CRAFTING:LearnBlueprint(client, rowID, callback)
    rowID = tonumber(rowID)
    if ( !rowID or rowID != math.floor(rowID) ) then
        if ( callback ) then
            callback(false, nil, "NO_SUCH_ITEM")
        end

        return
    end

    local character, id, blueprint, code = resolveBlueprint(client, rowID)
    if ( !character ) then
        if ( callback ) then
            callback(false, nil, code)
        end

        return
    end

    marauth.interaction:Begin(client, {
        duration = tonumber(blueprint.studyTime) or 60,
        label = marauth.language:Pack("crafting.study.progress", blueprint.name or "@crafting.blueprint.generic"),
        cancelOnMovement = true,
        onCheck = function(player)
            local current, blueprintID = resolveBlueprint(player, rowID)
            return current == character and blueprintID == id
        end,
        onComplete = function(player)
            local current, blueprintID, _, failure = resolveBlueprint(player, rowID)
            if ( current != character or blueprintID != id ) then
                if ( callback ) then
                    callback(false, nil, failure or "CHARACTER_CHANGED")
                end

                return
            end

            local charID = character:GetID()
            if ( CRAFTING.pending[charID] ) then
                if ( callback ) then
                    callback(false, nil, "BUSY")
                end

                return
            end

            CRAFTING.pending[charID] = true
            local state = table.Copy(CRAFTING.states[charID])
            state.blueprints[id] = true
            local name = marauth.database:Table("crafting")
            character.inventory:Exchange({
                remove = blueprint.consume == false and {} or {rowID},
                statements = {
                    {sql = "DELETE FROM " .. name .. " WHERE charID = ?", parameters = {charID}},
                    {sql = "INSERT INTO " .. name .. " (charID, state) VALUES (?, ?)", parameters = {charID, util.TableToJSON(state)}},
                },
                publish = function()
                    CRAFTING:PublishState(charID, state)
                end,
            }, function(bSuccess, result, reason)
                CRAFTING.pending[charID] = nil

                if ( bSuccess ) then
                    hook.Run("OnBlueprintLearned", player, id, blueprint)
                end

                if ( callback ) then
                    callback(bSuccess, result, reason)
                end
            end)
        end,
        onCancel = function()
            if ( callback ) then
                callback(false, nil, "STUDY_CANCELLED")
            end
        end,
    })
end
