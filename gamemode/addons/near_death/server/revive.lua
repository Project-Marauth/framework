--- Revive plumbing: resolving which piece of medical equipment a medic can bring to bear on a casualty, and running the treatment as a timed interaction against them. Deliberately not routed through `ITEM:OnUse`, which has no target parameter and only fires once the dial has already finished: a revive has to re-validate the casualty, the distance and the item on every tick, and must never consume the kit when it fails.
---@class marauth.nearDeath.revive
marauth.nearDeath.revive = marauth.nearDeath.revive or {}

--- Sends a refusal to the medic. The notifications addon is optional, so this degrades to silence rather than erroring when a schema drops it.
---@realm server
---@param client Player Player to tell.
---@param text string Message.
local function notify(client, text)
    if ( !isfunction(client.Notify) ) then return end

    client:Notify(text, MARAUTH_TYPE_ALERT)
end

--- True when `definition` can do something for a casualty in `state`, and whether doing it raises them. An item may both stabilise and raise; which of the two it performs depends on the casualty, not on the item.
---@realm server
---@param definition table|nil Item definition.
---@param state number The casualty's `MARAUTH_NEARDEATH_STATE_*`.
---@return boolean bUseful
---@return boolean bRaise True when completing the treatment brings them back up rather than stabilising them.
function marauth.nearDeath.revive:Evaluate(definition, state)
    if ( !istable(definition) ) then return false, false end

    if ( state == MARAUTH_NEARDEATH_STATE_STABILISED ) then
        return definition.bNearDeathRaise == true, true
    end

    if ( definition.bNearDeathRaise and definition.bNearDeathRaiseUnstable ) then return true, true end

    return definition.bNearDeathStabilise == true, false
end

--- Seconds the dial should run for. Mirrors `ITEM.actionLength`: a number, or a function of the medic so a schema can stretch treatment under fire. An item that both stabilises and raises may price the two separately with `nearDeathRaiseLength`, since a full field treatment is not a chest compression.
---@realm server
---@param definition table Item definition.
---@param medic Player Player performing the treatment.
---@param bRaise boolean Whether this treatment raises rather than stabilises.
---@return number seconds
function marauth.nearDeath.revive:ResolveLength(definition, medic, bRaise)
    local length = bRaise and definition.nearDeathRaiseLength or nil
    if ( length == nil ) then length = definition.nearDeathLength end
    if ( isfunction(length) ) then length = length(medic) end

    length = tonumber(length)
    if ( length ) then return math.max(0, length) end

    if ( bRaise ) then return tonumber(MARAUTH_CONFIG_NEARDEATH_RAISE_TIME) or 6 end

    return tonumber(MARAUTH_CONFIG_NEARDEATH_STABILISE_TIME) or 10
end

--- Returns the treatment a medic can give with bare hands, when a schema grants one through `GetNearDeathHandTreatment(medic, target)`. The hook returns a definition shaped like a medical item (`bNearDeathStabilise`, `bNearDeathRaise`, `nearDeathLength`, `nearDeathLabel`, `nearDeathColor`, plus an `id` and `name` for the logs); nothing is ever consumed for it.
---@realm server
---@param medic Player Player doing the treating.
---@param target Player The casualty.
---@return table|nil definition The hand treatment, when it can do something for the casualty now.
---@return boolean bRaise Whether completing it raises the casualty.
function marauth.nearDeath.revive:ResolveHands(medic, target)
    local definition = hook.Run("GetNearDeathHandTreatment", medic, target)
    if ( !istable(definition) ) then return nil, false end

    local bUseful, bRaise = self:Evaluate(definition, marauth.nearDeath:GetState(target))
    if ( !bUseful ) then return nil, false end

    return definition, bRaise
end

--- Picks the item in the medic's possession best suited to what the casualty currently needs. Equipment is searched ahead of the backpack (a kit already on your belt beats one buried in a bag), and among equal candidates the shortest treatment wins. With nothing useful carried, a hand treatment from `ResolveHands` is the fallback, returned with no row.
---@realm server
---@param medic Player Player doing the treating.
---@param target Player The casualty.
---@return table|nil definition The chosen item definition.
---@return number|nil rowID Row the definition came from, nil for a hand treatment.
---@return boolean bRaise Whether completing it raises the casualty.
function marauth.nearDeath.revive:ResolveItem(medic, target)
    local character = medic:GetCharacter()
    if ( !istable(character) ) then return nil, nil, false end

    local state = marauth.nearDeath:GetState(target)
    local best, bestRow, bestRaise, bestScore

    local function consider(definition, rowID, rank)
        local bUseful, bRaise = self:Evaluate(definition, state)
        if ( !bUseful ) then return end

        local score = ( rank * 10000 ) + self:ResolveLength(definition, medic, bRaise)
        if ( bestScore != nil and score >= bestScore ) then return end

        best, bestRow, bestRaise, bestScore = definition, rowID, bRaise, score
    end

    for _, _, definition, rowID in character:IterEquipment() do
        consider(definition, rowID, 0)
    end

    local inventory = character:GetInventory()
    if ( istable(inventory) ) then
        for rowID, _, definition in inventory:Items_Iter() do
            consider(definition, rowID, 1)
        end
    end

    if ( best == nil ) then
        local hands, bHandsRaise = self:ResolveHands(medic, target)
        if ( istable(hands) ) then return hands, nil, bHandsRaise end
    end

    return best, bestRow, bestRaise == true
end

--- True when `medic` is in a position to treat `target` at all, with the refusal already sent when not. Covers the state, the claim held by another medic, the distance, and the schema veto.
---@realm server
---@param medic Player Player doing the treating.
---@param target Player The casualty.
---@return boolean bCan
function marauth.nearDeath.revive:CanTreat(medic, target)
    if ( !marauth.util:IsValidPlayer(target) or !marauth.nearDeath:IsDown(target) ) then return false end

    if ( !medic:Alive() or marauth.ragdoll:IsRagdolled(medic) ) then return false end

    local entry = marauth.nearDeath:GetEntry(target)
    if ( IsValid(entry.medic) and entry.medic != medic ) then
        notify(medic, "@neardeath.reason.treating")
        return false
    end

    return true
end

--- Quiet counterpart to `CanTreat` for offering treatment in the entity action menu: true when `medic` could start treating `target` right now with something they carry. Sends nothing, since it runs every time a menu is listed. A schema hides the offer with `ShouldOfferNearDeathTreatment(medic, target, definition, bRaise)` returning false, for a treatment its own `CanPlayerReviveTarget` would refuse.
---@realm server
---@param medic Player Player who would treat.
---@param target Player|nil The casualty.
---@return boolean bCan
function marauth.nearDeath.revive:CanOffer(medic, target)
    if ( !marauth.util:IsValidPlayer(target) or !marauth.nearDeath:IsDown(target) ) then return false end
    if ( !medic:Alive() or marauth.ragdoll:IsRagdolled(medic) ) then return false end

    local entry = marauth.nearDeath.downed[target:SteamID64()]
    if ( istable(entry) and IsValid(entry.medic) and entry.medic != medic ) then return false end

    local definition, _, bRaise = self:ResolveItem(medic, target)
    if ( !istable(definition) ) then return false end

    return hook.Run("ShouldOfferNearDeathTreatment", medic, target, definition, bRaise) != false
end

--- Starts a treatment on `target`. Resolves the item first so a medic with nothing useful is told why before any dial appears, and claims the casualty so a second medic cannot double up on them.
---@realm server
---@param medic Player Player doing the treating.
---@param target Player The casualty.
---@return boolean bStarted
function marauth.nearDeath.revive:Begin(medic, target)
    if ( !self:CanTreat(medic, target) ) then return false end

    local definition, rowID, bRaise = self:ResolveItem(medic, target)
    if ( !istable(definition) ) then
        if ( marauth.nearDeath:IsUnstable(target) ) then
            notify(medic, "@neardeath.reason.nothing.stabilise")
        else
            notify(medic, "@neardeath.reason.nothing.revive")
        end

        return false
    end

    if ( hook.Run("CanPlayerReviveTarget", medic, target, definition, bRaise) == false ) then return false end

    local duration = self:ResolveLength(definition, medic, bRaise)

    marauth.nearDeath:GetEntry(target).medic = medic

    marauth.interaction:Begin(medic, {
        duration = duration,
        label = marauth.interaction:ResolveLabel(definition.nearDeathLabel) or ( bRaise and "@neardeath.action.reviving" or "@neardeath.action.cpr" ),
        color = IsColor(definition.nearDeathColor) and definition.nearDeathColor or MARAUTH_COLOR_BLOOD,
        cancelOnMovement = true,
        movementDistance = MARAUTH_CONFIG_NEARDEATH_REVIVE_MOVE_DIST,
        ctx = {
            targetID = target:SteamID64(),
            rowID = rowID,
            bHands = rowID == nil,
            bRaise = bRaise,
            expiresAt = CurTime() + duration,
        },
        onCheck = function(player, ctx)
            return marauth.nearDeath.revive:Validate(player, ctx)
        end,
        onComplete = function(player, ctx)
            marauth.nearDeath.revive:Finish(player, ctx)
        end,
        onCancel = function(player, reason, ctx)
            marauth.nearDeath.revive:Release(player, reason, ctx)
        end,
    })

    hook.Run("OnNearDeathReviveStarted", medic, target, definition, bRaise)

    return true
end

--- Starts a treatment on whatever downed body the medic is looking at. This is the entry point for an item's own inspect-panel action, where the target is implied by the crosshair rather than by a use trace.
---@realm server
---@param medic Player Player doing the treating.
---@return boolean bStarted
function marauth.nearDeath.revive:BeginTraced(medic)
    local trace = medic:GetEyeTrace()
    local target = marauth.nearDeath:GetBodyOwner(trace.Entity)

    if ( !IsValid(target) ) then
        notify(medic, "@neardeath.reason.nobody")
        return false
    end

    if ( medic:GetPos():DistToSqr(trace.Entity:GetPos()) > MARAUTH_CONFIG_NEARDEATH_REVIVE_DISTANCE ^ 2 ) then
        notify(medic, "@neardeath.reason.far")
        return false
    end

    return self:Begin(medic, target)
end

--- Per-tick validity gate for a running treatment. Everything is re-resolved from the context, never from a closured upvalue, so a casualty who dies, is revived by somebody else, or is dragged out of reach ends the dial rather than completing against stale state. Distance is measured against the body, which is the thing the medic can actually see; the downed player entity trails it by up to a quarter second.
---@realm server
---@param medic Player Player doing the treating.
---@param ctx table Interaction context.
---@return boolean bValid
function marauth.nearDeath.revive:Validate(medic, ctx)
    local target = marauth.util:GetPlayerBySteamID64(ctx.targetID)
    if ( !IsValid(target) or !marauth.nearDeath:IsDown(target) ) then return false end
    if ( !medic:Alive() or marauth.ragdoll:IsRagdolled(medic) ) then return false end

    local definition = self:GetContextDefinition(medic, target, ctx)
    if ( !istable(definition) ) then return false end

    local bUseful, bRaise = self:Evaluate(definition, marauth.nearDeath:GetState(target))
    if ( !bUseful or bRaise != ctx.bRaise ) then return false end

    local body = marauth.nearDeath:GetBody(target)
    if ( !IsValid(body) ) then return false end

    return medic:GetPos():DistToSqr(body:GetPos()) < MARAUTH_CONFIG_NEARDEATH_REVIVE_DISTANCE ^ 2
end

--- Resolves the live definition behind a row the medic still holds, or nil when the row has left their inventory.
---@realm server
---@param medic Player Player holding the row.
---@param rowID number Row id.
---@return table|nil definition
function marauth.nearDeath.revive:GetRowDefinition(medic, rowID)
    local character = medic:GetCharacter()
    if ( !istable(character) ) then return nil end

    local inventory = character:GetInventory()
    if ( !istable(inventory) ) then return nil end

    local _, definition = inventory:GetItem(rowID)

    return definition
end

--- Resolves the live definition behind a running treatment: the hand treatment asked for again, or the item in the row the medic still holds.
---@realm server
---@param medic Player Player doing the treating.
---@param target Player|nil The casualty.
---@param ctx table Interaction context.
---@return table|nil definition
function marauth.nearDeath.revive:GetContextDefinition(medic, target, ctx)
    if ( ctx.bHands ) then
        if ( !IsValid(target) ) then return nil end

        return ( self:ResolveHands(medic, target) )
    end

    return self:GetRowDefinition(medic, ctx.rowID)
end

--- Applies a finished hand treatment. Nothing is consumed and no item use is reported.
---@realm server
---@param medic Player Player who did the treating.
---@param target Player The casualty.
---@param ctx table Interaction context.
function marauth.nearDeath.revive:FinishHands(medic, target, ctx)
    local definition = self:ResolveHands(medic, target)
    if ( !istable(definition) ) then return end

    if ( ctx.bRaise ) then
        marauth.nearDeath:Raise(target, medic, definition, definition.nearDeathReviveHealth)
    else
        marauth.nearDeath:Stabilise(target, medic, definition)
    end
end

--- Applies a completed treatment and consumes the item behind it. Does nothing while a consumable item is tied up in an inventory exchange, since the row could not be removed and would be used again.
---@realm server
---@param medic Player Player who did the treating.
---@param ctx table Interaction context.
function marauth.nearDeath.revive:Finish(medic, ctx)
    local target = marauth.util:GetPlayerBySteamID64(ctx.targetID)

    self:ReleaseClaim(target, medic)

    if ( !IsValid(target) or !marauth.nearDeath:IsDown(target) ) then return end
    if ( ctx.bHands ) then return self:FinishHands(medic, target, ctx) end

    local character = medic:GetCharacter()
    local inventory = istable(character) and character:GetInventory() or nil
    local entry, definition = nil, nil

    if ( istable(inventory) ) then
        entry, definition = inventory:GetItem(ctx.rowID)
    end

    if ( !istable(definition) ) then return end
    if ( definition.bNearDeathConsume != false and ( inventory.bAtomicExchange or ( marauth.inventory.rowLocks and marauth.inventory.rowLocks[ctx.rowID] ) ) ) then return end

    local bApplied = false
    if ( ctx.bRaise ) then
        bApplied = marauth.nearDeath:Raise(target, medic, definition, definition.nearDeathReviveHealth)
    else
        bApplied = marauth.nearDeath:Stabilise(target, medic, definition)
    end

    if ( !bApplied ) then return end

    if ( definition.bNearDeathConsume != false ) then
        inventory:RemoveRow(ctx.rowID)
    end

    hook.Run("OnItemUsed", medic, definition, entry, ctx.rowID, true)
end

--- Handles a cancelled treatment. The item is never consumed here. When a schema has turned off `MARAUTH_CONFIG_NEARDEATH_CANCEL_ON_HURT`, a cancel caused by the framework's global damage listener is re-issued with the time it had left and the same interaction id, so treatment survives being shot at and the client dial never blinks.
---@realm server
---@param medic Player Player who was treating.
---@param reason string A `MARAUTH_USE_CANCEL_REASON_*` value.
---@param ctx table Interaction context.
function marauth.nearDeath.revive:Release(medic, reason, ctx)
    local target = marauth.util:GetPlayerBySteamID64(ctx.targetID)

    if ( reason == MARAUTH_USE_CANCEL_REASON_DAMAGED and !MARAUTH_CONFIG_NEARDEATH_CANCEL_ON_HURT ) then
        local remaining = ( tonumber(ctx.expiresAt) or 0 ) - CurTime()
        if ( remaining > 0 and self:Validate(medic, ctx) ) then
            local definition = self:GetContextDefinition(medic, target, ctx)

            marauth.interaction:Begin(medic, {
                duration = remaining,
                label = marauth.interaction:ResolveLabel(istable(definition) and definition.nearDeathLabel) or ( ctx.bRaise and "@neardeath.action.reviving" or "@neardeath.action.cpr" ),
                color = ( istable(definition) and IsColor(definition.nearDeathColor) ) and definition.nearDeathColor or MARAUTH_COLOR_BLOOD,
                cancelOnMovement = true,
                movementDistance = MARAUTH_CONFIG_NEARDEATH_REVIVE_MOVE_DIST,
                ctx = ctx,
                onCheck = function(player, context)
                    return marauth.nearDeath.revive:Validate(player, context)
                end,
                onComplete = function(player, context)
                    marauth.nearDeath.revive:Finish(player, context)
                end,
                onCancel = function(player, cancelReason, context)
                    marauth.nearDeath.revive:Release(player, cancelReason, context)
                end,
            })

            return
        end
    end

    self:ReleaseClaim(target, medic)

    hook.Run("OnNearDeathReviveCancelled", medic, target, reason)
end

--- Drops the medic's claim on a casualty, leaving anybody else's claim alone.
---@realm server
---@param target Player|nil The casualty.
---@param medic Player The medic releasing them.
function marauth.nearDeath.revive:ReleaseClaim(target, medic)
    if ( !marauth.util:IsValidPlayer(target) ) then return end

    local entry = marauth.nearDeath.downed[target:SteamID64()]
    if ( !istable(entry) or entry.medic != medic ) then return end

    entry.medic = nil
end
