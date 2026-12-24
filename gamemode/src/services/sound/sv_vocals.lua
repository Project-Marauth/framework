---@class marauth.sound
--- Server-side emission of the player vocals resolved by `sh_vocals.lua`, plus suppression of the engine's own model-prefix pain / death sounds so a hit never produces both. Pain is rate limited per player: a shotgun spread, a burst of fall damage, or a fire tick all arrive as several damage events, and without the gate each one would stack another grunt on top of the last.
marauth.sound = marauth.sound or {}

-- Soundscript suffixes the engine builds its player vocals with. `CBasePlayer` prefixes these with the sound prefix declared by the player model (`NPC_Citizen`, `NPC_MetroPolice`, `NPC_CombineS`, ...), so matching the suffix catches every model without having to enumerate them.
local ENGINE_VOCAL_SUFFIXES = {
    [".pain"]  = true,
    [".die"]   = true,
    [".death"] = true,
}

-- Per-player scratch bucket, created on first use. Holds the pain cooldown deadline; it lives on the player's entity table so it disappears with them.
local function getBucket(client)
    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    return clientTable.marauth
end

--- Emits one vocal of `kind` resolved for `client`, on `CHAN_VOICE` so a second vocal cuts the first off rather than layering over it. `emitter` lets the sound come out of something other than the player it was resolved for (the death cry is emitted on the corpse); it defaults to the player.
---@realm server
---@param client Player The player the vocal is resolved for.
---@param kind string `MARAUTH_SOUND_VOCAL_PAIN` or `MARAUTH_SOUND_VOCAL_DEATH`.
---@param emitter? Entity Entity to play the sound on. Defaults to `client`.
---@return boolean bPlayed False when the role resolved to silence.
function marauth.sound:EmitVocal(client, kind, emitter)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    if ( !IsValid(emitter) ) then
        emitter = client
    end

    local path, level, pitch = self:PickVocal(client, kind)
    if ( !path ) then return false end

    hook.Run("PlayerVocalEmitting", client, kind, emitter)

    self.bEmittingVocal = true
    emitter:EmitSound(path, level, pitch, 1, CHAN_VOICE)
    self.bEmittingVocal = false

    return true
end

--- Plays the pain vocal for `client` unless their cooldown is still running.
---@realm server
---@param client Player
---@return boolean bPlayed
function marauth.sound:PlayPainVocal(client)
    if ( !marauth.util:IsValidPlayer(client) or !client:Alive() ) then return false end

    local bucket = getBucket(client)
    local now = CurTime()
    if ( ( bucket.vocalPainNext or 0 ) > now ) then return false end

    bucket.vocalPainNext = now + MARAUTH_CONFIG_VOCAL_PAIN_COOLDOWN

    return self:EmitVocal(client, MARAUTH_SOUND_VOCAL_PAIN, client:GetRagdollBody())
end

--- Plays the death vocal for `client`, out of their corpse when they left one. The player entity is about to become a spectator and can be teleported away or hidden the moment they respawn, while the corpse stays where the body fell, so the cry keeps sounding from the place a listener saw them die. Falls back to the player when there is no corpse: a model that is not ragdoll-capable leaves no body. Also arms the pain cooldown, since damage landing in the same tick as the killing blow (a second shotgun pellet, a lingering burn) would otherwise talk over the cry.
---@realm server
---@param client Player
---@return boolean bPlayed
function marauth.sound:PlayDeathVocal(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    getBucket(client).vocalPainNext = CurTime() + MARAUTH_CONFIG_VOCAL_PAIN_COOLDOWN

    local corpse = isfunction(client.GetCorpse) and client:GetCorpse() or nil

    return self:EmitVocal(client, MARAUTH_SOUND_VOCAL_DEATH, corpse)
end

--- True when a sound about to play is the engine's own player pain / death vocal, which this system replaces. Matches the model-prefixed soundscript name (`NPC_Citizen.pain`, `NPC_MetroPolice.die`, ...) and the raw `player/pl_pain*` files, and never matches our own emission.
---@realm server
---@param data table The `EntityEmitSound` payload.
---@return boolean
function marauth.sound:IsEngineVocal(data)
    if ( !istable(data) ) then return false end

    local entity = data.Entity
    if ( !IsValid(entity) or !entity:IsPlayer() ) then return false end
    if ( self.bEmittingVocal ) then return false end

    local name = data.OriginalSoundName
    if ( isstring(name) ) then
        local suffix = string.match(string.lower(name), "%.%a+$")
        if ( suffix and ENGINE_VOCAL_SUFFIXES[suffix] ) then return true end
    end

    local path = data.SoundName
    if ( isstring(path) and string.find(string.lower(path), "player/pl_pain", 1, true) ) then return true end

    return false
end

--- Seconds between the passes that look for idle vocals that are due.
local IDLE_VOCAL_TICK = 1

--- Plays the idle vocal of every living player whose role declares one and whose turn has come, then rolls their next turn from the role's `idleSoundInterval` (else `MARAUTH_CONFIG_VOCAL_IDLE_INTERVAL`). A player's first turn is rolled rather than immediate, so a room of them does not breathe in unison.
---@realm server
function marauth.sound:TickIdleVocals()
    local now = CurTime()

    for _, client in player.Iterator() do
        if ( !client:Alive() or !client:GetCharacter() ) then continue end
        if ( #self:GetVocalSounds(client, MARAUTH_SOUND_VOCAL_IDLE) < 1 ) then continue end

        local bucket = getBucket(client)
        local due = bucket.vocalIdleNext

        if ( due and due <= now ) then
            self:EmitVocal(client, MARAUTH_SOUND_VOCAL_IDLE)
        end

        if ( !due or due <= now ) then
            local interval = self:ResolveVocalField(client, "idleSoundInterval", MARAUTH_CONFIG_VOCAL_IDLE_INTERVAL)
            local low = istable(interval) and ( tonumber(interval[1]) or 12 ) or ( tonumber(interval) or 12 )
            local high = istable(interval) and ( tonumber(interval[2]) or low ) or low

            bucket.vocalIdleNext = now + math.Rand(math.min(low, high), math.max(low, high))
        end
    end
end

timer.Create("marauth.sound.idleVocals", IDLE_VOCAL_TICK, 0, function()
    marauth.sound:TickIdleVocals()
end)
