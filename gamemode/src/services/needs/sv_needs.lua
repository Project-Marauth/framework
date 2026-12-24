--- Server-side needs: the shared drain tick, the mutators, and the depletion effects. Read-only access is realm-agnostic and lives in `sh_needs.lua`.
---@realm server

-- Precise levels live in `character.tempData` under this prefix and are never networked or saved. Decay arrives in fractions of a point per tick, so writing the rounded value straight back each time would either round-trip to nothing (and the meter would never move at all) or round away from zero (and it would empty many times too fast). Holding the float locally and publishing only when the whole number changes fixes both, and collapses on the order of a hundred ticks into a single net message.
local PRECISE_PREFIX = "needs.precise."

-- Damage dealt per tick to a character whose need has bottomed out. Rest is deliberately absent: being sleep-deprived should be miserable, not lethal. Schemas wanting a different effect (or one for rest) supply `OnDepleted` at registration rather than editing this table.
local DEPLETION_DAMAGE = {
    [MARAUTH_NEED_HUNGER] = 1,
    [MARAUTH_NEED_THIRST] = 2,
}

-- Written directly rather than through `CHARACTER:SetStoredSyncVar`, which finishes by calling `CHARACTER:Sync` and therefore broadcasts the entire character projection to every player on the server. That is the correct cost for a faction change and an absurd one for a hunger tick, so needs own their persistence (`character.data`, picked up by the normal character save) and their replication (`needs.set`, owner only) separately.
local function writeStored(character, key, value)
    character.data = character.data or {}
    character.data[key] = value
end

--- Sends the given levels to the character's owning player. Needs are private, so this is always a targeted send and never a broadcast.
---@realm server
---@param character CHARACTER
---@param levels table `{ needID = level }` map of the levels that changed.
function marauth.needs:Push(character, levels)
    if ( !istable(character) or !istable(levels) ) then return end

    local client = character:GetPlayer()
    if ( !IsValid(client) ) then return end

    net.Start("marauth.needs.set")
        net.WriteTable(levels)
    net.Send(client)
end

--- Pushes every registered need's current level to the owner in one message. Used on character load, where the client has no prior state to patch.
---@realm server
---@param character CHARACTER
function marauth.needs:Sync(character)
    if ( !istable(character) ) then return end

    local levels = {}
    for i = 1, #self.sorted do
        local need = self.sorted[i]
        levels[need.id] = self:GetLevel(character, need.id)
    end

    self:Push(character, levels)
end

--- Returns the unrounded level the drain tick works against, falling back to the persisted whole number when the float has not been primed yet.
---@realm server
---@param character CHARACTER
---@param id string
---@return number level
function marauth.needs:GetPreciseLevel(character, id)
    if ( !istable(character) ) then return 0 end

    local precise = tonumber(character.tempData and character.tempData[PRECISE_PREFIX .. id])
    if ( precise ) then return precise end

    return self:GetLevel(character, id)
end

--- Sets a character's level for `id`, clamped into the need's range. The float is always stored; the persisted whole number, the net push and the change hooks only fire when the rounded value actually moves.
---@realm server
---@param character CHARACTER
---@param id string
---@param value number
---@return boolean success
function marauth.needs:SetLevel(character, id, value)
    local need = self:Get(id)
    if ( !need or !istable(character) ) then return false end

    value = math.Clamp(tonumber(value) or 0, 0, need.max)

    character.tempData = character.tempData or {}
    character.tempData[PRECISE_PREFIX .. id] = value

    local key = MARAUTH_DATA_NEED_PREFIX .. id
    local previous = self:GetLevel(character, id)
    local rounded = math.Round(value)
    if ( rounded == previous ) then return true end

    writeStored(character, key, rounded)
    self:Push(character, { [id] = rounded })

    hook.Run("OnNeedChanged", character, id, rounded, previous)

    local tier = self:GetTierForFraction(rounded / need.max)
    local previousTier = self:GetTierForFraction(previous / need.max)
    if ( tier != previousTier ) then
        hook.Run("OnNeedTierChanged", character, id, tier, previousTier)

        if ( marauth.character and isfunction(marauth.character.Save) ) then
            marauth.character:Save(character)
        end
    end

    return true
end

--- Adds `delta` to a character's level for `id`. Negative drains, positive restores. This is the entry point food, drink and rest use. Characters whose faction opts out of needs are inert here, so a consumable used by one neither helps nor hurts. Fires `ModifyCharacterNeedDelta(character, id, delta)` first, a numeric return replaces `delta`, and `CanChangeCharacterNeed(character, id, delta)` before the level moves, return false to refuse. Each actual change still fires `OnNeedChanged`.
---@realm server
---@param character CHARACTER
---@param id string
---@param delta number
---@return boolean success
function marauth.needs:Modify(character, id, delta)
    delta = tonumber(delta) or 0
    if ( delta == 0 ) then return false end
    if ( self:IsIgnored(character) ) then return false end

    local override = hook.Run("ModifyCharacterNeedDelta", character, id, delta)
    if ( isnumber(override) and override == override ) then delta = override end
    if ( delta == 0 ) then return false end
    if ( hook.Run("CanChangeCharacterNeed", character, id, delta) == false ) then return false end

    return self:SetLevel(character, id, self:GetPreciseLevel(character, id) + delta)
end

--- Seeds every registered need on a character, filling in any that have never been set, priming the float the tick works against, and pushing the full set to the owner. Safe to call more than once: existing levels are preserved.
---@realm server
---@param character CHARACTER
function marauth.needs:Initialize(character)
    if ( !istable(character) ) then return end

    character.data = character.data or {}
    character.tempData = character.tempData or {}

    for i = 1, #self.sorted do
        local need = self.sorted[i]
        local key = MARAUTH_DATA_NEED_PREFIX .. need.id

        local stored = tonumber(character.data[key])
        if ( !stored ) then
            stored = need.max
            writeStored(character, key, stored)
        end

        character.tempData[PRECISE_PREFIX .. need.id] = math.Clamp(stored, 0, need.max)
    end

    self:Sync(character)
end

--- Applies the consequences of a need sitting at zero for one tick.
---@realm server
---@param client Player
---@param character CHARACTER
---@param need table The need definition.
function marauth.needs:ApplyDepletion(client, character, need)
    local damage = DEPLETION_DAMAGE[need.id]
    if ( damage ) then
        local info = DamageInfo()
        info:SetDamage(damage)
        info:SetDamageType(DMG_GENERIC)
        info:SetAttacker(client)
        info:SetInflictor(client)

        client:TakeDamageInfo(info)
    end

    if ( isfunction(need.OnDepleted) ) then
        need.OnDepleted(client, character, need)
    end
end

--- One pass over every living player, draining each registered need and applying depletion effects. Runs on a single shared timer rather than one per player so the cost stays flat with population. Characters whose faction opts out of needs are skipped whole: nothing drains, so nothing ever bottoms out and no depletion effect can fire.
---@realm server
function marauth.needs:Tick()
    local interval = tonumber(MARAUTH_NEED_TICK_INTERVAL) or 5

    for _, client in player.Iterator() do
        if ( !marauth.util:IsValidPlayer(client) or !client:Alive() ) then continue end

        local character = client:GetCharacter()
        if ( !istable(character) ) then continue end
        if ( self:IsIgnored(character) ) then continue end

        for i = 1, #self.sorted do
            local need = self.sorted[i]

            if ( need.decay > 0 ) then
                self:Modify(character, need.id, -( need.decay / 60 ) * interval)
            end

            if ( self:GetLevel(character, need.id) <= 0 ) then
                self:ApplyDepletion(client, character, need)
            end
        end
    end
end

timer.Create("marauth.needs.tick", MARAUTH_NEED_TICK_INTERVAL, 0, function()
    marauth.needs:Tick()
end)

hook.Add("OnCharacterCreated", "marauth.needs.initialize", function(client, character)
    marauth.needs:Initialize(character)
end)

hook.Add("OnCharacterInventoryLoaded", "marauth.needs.initialize", function(client, character)
    marauth.needs:Initialize(character)
end)

-- Death sets every need to its own random level between these fractions of the need's range. The respawn neither keeps the meters of the life that ended nor dies again straight away from an empty one, and a well-fed character comes back hungrier, so dying is never a cheap way to refill needs.
local DEATH_LEVEL_MIN_FRACTION = 0.25
local DEATH_LEVEL_MAX_FRACTION = 0.5

hook.Add("PlayerDeath", "marauth.needs.restoreOnDeath", function(client)
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    for i = 1, #marauth.needs.sorted do
        local need = marauth.needs.sorted[i]
        local fraction = math.Rand(DEATH_LEVEL_MIN_FRACTION, DEATH_LEVEL_MAX_FRACTION)

        marauth.needs:SetLevel(character, need.id, need.max * fraction)
    end

    if ( marauth.character and isfunction(marauth.character.Save) ) then
        marauth.character:Save(character)
    end
end)

-- The tier-change save covers the interesting transitions, but a player who logs off mid-tier would otherwise hand back whatever was last persisted. Flushing on disconnect makes the drift they accumulated stick.
hook.Add("PlayerDisconnected", "marauth.needs.save", function(client)
    if ( !IsValid(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    if ( marauth.character and isfunction(marauth.character.Save) ) then
        marauth.character:Save(character)
    end
end)
