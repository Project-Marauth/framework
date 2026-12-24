--- Server side of water sources: drinking straight from the tap and filling a carried container.
---@realm server

local SOURCES = marauth.waterSources

--- Returns why a player cannot use a source right now, or nil when they can. Fires `CanPlayerUseWaterSource(client, source)` before a drink or fill; return a string or false to refuse.
---@realm server
---@param client Player
---@param source Entity
---@return string|nil reason
function SOURCES:GetBlockReason(client, source)
    if ( !IsValid(source) ) then return "@watersources.refuse.none" end
    if ( !marauth.util:IsValidPlayer(client) or !client:Alive() ) then return "@watersources.refuse.now" end
    if ( !istable(client:GetCharacter()) ) then return "@watersources.refuse.now" end
    if ( marauth.interaction.active[client:SteamID64()] ) then return "@watersources.refuse.busy" end

    local reason = hook.Run("CanPlayerUseWaterSource", client, source)
    if ( reason == false ) then return "@watersources.refuse.now" end
    if ( isstring(reason) ) then return reason end
end

--- Drinks from a source over a few seconds, restoring a little thirst. Dirty sources restore less and fire the same hook with `bDirty` true, which is where a schema would hang any consequence of drinking from a gutter.
---@realm server
---@param client Player
---@param source Entity
---@return boolean bStarted
function SOURCES:Drink(client, source)
    local reason = self:GetBlockReason(client, source)
    if ( reason ) then
        client:Notify(reason, MARAUTH_TYPE_ALERT)
        return false
    end

    marauth.interaction:Begin(client, {
        duration = MARAUTH_WATER_DRINK_DURATION,
        label = "@watersources.interaction.drinking",
        color = MARAUTH_COLOR_GRAY,
        cancelOnMovement = true,
        ctx = { source = source },
        onCheck = function(drinker, ctx)
            return IsValid(ctx.source) and SOURCES:GetAimedSource(drinker) == ctx.source
        end,
        onComplete = function(drinker, ctx)
            SOURCES:CompleteDrink(drinker, ctx.source)
        end,
    })

    return true
end

--- Applies a finished drink. A dirty source counts as clean for this drink when `FilterDirtyWater(client, source)` returns true, which is how a schema lets something the player carries, such as a filter, clean the water as it is drunk.
---@realm server
---@param client Player
---@param source Entity
function SOURCES:CompleteDrink(client, source)
    local character = IsValid(client) and client:GetCharacter() or nil
    if ( !istable(character) or !IsValid(source) ) then return end

    local bClean = source:GetClean()
    if ( !bClean and hook.Run("FilterDirtyWater", client, source) == true ) then bClean = true end
    character:ModifyNeed(MARAUTH_NEED_THIRST, bClean and MARAUTH_WATER_CLEAN_THIRST or MARAUTH_WATER_DIRTY_THIRST)
    client:EmitSound(MARAUTH_WATER_SOUND_DRINK, 60, math.random(96, 104), 0.5)

    hook.Run("OnPlayerDrankWater", client, source, !bClean)
end

--- Fills the first empty container the player carries, swapping the row for the filled item in one atomic exchange.
---@realm server
---@param client Player
---@param source Entity
---@return boolean bStarted
function SOURCES:Fill(client, source)
    local reason = self:GetBlockReason(client, source)
    if ( reason ) then
        client:Notify(reason, MARAUTH_TYPE_ALERT)
        return false
    end

    local rowID, filledClass = self:GetFillTarget(client, source)
    if ( !rowID ) then
        client:Notify("@watersources.refuse.nothing", MARAUTH_TYPE_NOTICE)
        return false
    end

    marauth.interaction:Begin(client, {
        duration = MARAUTH_WATER_FILL_DURATION,
        label = "@watersources.interaction.filling",
        color = MARAUTH_COLOR_GRAY,
        cancelOnMovement = true,
        ctx = { source = source, rowID = rowID, filledClass = filledClass },
        onCheck = function(filler, ctx)
            if ( !IsValid(ctx.source) or SOURCES:GetAimedSource(filler) != ctx.source ) then return false end

            local inventory = filler:GetInventory()

            return istable(inventory) and istable(inventory.items[ctx.rowID])
        end,
        onComplete = function(filler, ctx)
            SOURCES:CompleteFill(filler, ctx.source, ctx.rowID, ctx.filledClass)
        end,
    })

    return true
end

--- Swaps the empty row for the filled item.
---@realm server
---@param client Player
---@param source Entity
---@param rowID number
---@param filledClass string
function SOURCES:CompleteFill(client, source, rowID, filledClass)
    local inventory = IsValid(client) and client:GetInventory() or nil
    if ( !istable(inventory) or !IsValid(source) ) then return end

    inventory:Exchange({
        remove = { rowID },
        give = { { class = filledClass, count = 1 } },
    }, function(bSuccess, _, code)
        if ( !IsValid(client) ) then return end

        if ( !bSuccess ) then
            client:Notify(code == "NO_SPACE" and "@watersources.refuse.room" or "@watersources.refuse.fill", MARAUTH_TYPE_ALERT)
            return
        end

        client:EmitSound(MARAUTH_WATER_SOUND_FILL, 60, math.random(96, 104), 0.4)
        hook.Run("OnPlayerFilledContainer", client, source, filledClass)
    end)
end
