---@class marauth.sound
--- Player vocal sounds: the pain grunts, death cries and yawns emitted on the player themselves. The engine builds these from whatever sound prefix the player model carries (`NPC_Citizen.pain`, `NPC_MetroPolice.die`, ...), which ties a character's voice to the body they happen to be wearing rather than to who they are. This layer takes ownership instead: the list is resolved per character as class, then faction, then the framework default, so a masked soldier and the citizen sharing their model can sound different, and `sv_vocals.lua` suppresses the engine's own vocals so only the resolved one is heard.
marauth.sound = marauth.sound or {}

-- Vocal kinds. The value is only ever used as a registry key; callers should pass the constant rather than the literal.
MARAUTH_SOUND_VOCAL_PAIN = "pain"
MARAUTH_SOUND_VOCAL_DEATH = "death"
MARAUTH_SOUND_VOCAL_YAWN = "yawn"
MARAUTH_SOUND_VOCAL_IDLE = "idle"

-- Per-kind field map. `sounds` / `level` / `pitch` are the faction + class definition fields; `cfg*` are the names of the `MARAUTH_CONFIG_*` globals holding the framework default, looked up through `_G` at call time so a schema can reassign them in its boot phase and have it take effect.
local VOCAL_FIELDS = {
    [MARAUTH_SOUND_VOCAL_PAIN] = {
        sounds    = "painSounds",
        level     = "painSoundLevel",
        pitch     = "painSoundPitch",
        cfgSounds = "MARAUTH_CONFIG_VOCAL_PAIN",
        cfgLevel  = "MARAUTH_CONFIG_VOCAL_PAIN_LEVEL",
        cfgPitch  = "MARAUTH_CONFIG_VOCAL_PAIN_PITCH",
    },
    [MARAUTH_SOUND_VOCAL_DEATH] = {
        sounds    = "deathSounds",
        level     = "deathSoundLevel",
        pitch     = "deathSoundPitch",
        cfgSounds = "MARAUTH_CONFIG_VOCAL_DEATH",
        cfgLevel  = "MARAUTH_CONFIG_VOCAL_DEATH_LEVEL",
        cfgPitch  = "MARAUTH_CONFIG_VOCAL_DEATH_PITCH",
    },
    [MARAUTH_SOUND_VOCAL_YAWN] = {
        sounds    = "yawnSounds",
        level     = "yawnSoundLevel",
        pitch     = "yawnSoundPitch",
        cfgSounds = "MARAUTH_CONFIG_VOCAL_YAWN",
        cfgLevel  = "MARAUTH_CONFIG_VOCAL_YAWN_LEVEL",
        cfgPitch  = "MARAUTH_CONFIG_VOCAL_YAWN_PITCH",
    },
    [MARAUTH_SOUND_VOCAL_IDLE] = {
        sounds    = "idleSounds",
        level     = "idleSoundLevel",
        pitch     = "idleSoundPitch",
        cfgSounds = "MARAUTH_CONFIG_VOCAL_IDLE",
        cfgLevel  = "MARAUTH_CONFIG_VOCAL_IDLE_LEVEL",
        cfgPitch  = "MARAUTH_CONFIG_VOCAL_IDLE_PITCH",
    },
}

--- Returns the character of a player, or nil when the player is invalid or characterless. Vocals are resolved for characterless players too (they fall through to the framework defaults), so every consumer has to tolerate the nil.
---@realm shared
---@param client Player
---@return table|nil
local function getCharacter(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return nil end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return nil end

    return character
end

--- Collapses a resolved sound declaration into a flat array of paths. Accepts a single path, an array of paths, or a gendered `{ male = {...}, female = {...} }` table indexed by `CHARACTER:GetGender` (falling back to whichever list exists when the character's gender is missing from it). The returned table may be the definition's own, so treat it as read-only.
---@realm shared
---@param value any The declared value.
---@param character table|nil The owning character, used for the gender split.
---@return table paths Flat array of sound paths; empty when the declaration is unusable.
local function flattenSounds(value, character)
    if ( isstring(value) ) then return { value } end
    if ( !istable(value) ) then return {} end

    if ( istable(value.male) or istable(value.female) ) then
        local gender = ( istable(character) and isfunction(character.GetGender) ) and character:GetGender() or "male"
        local list = value[gender] or value.male or value.female

        return istable(list) and list or {}
    end

    return value
end

--- Resolves one vocal definition field for a player: the character's class wins over their faction, which wins over the supplied framework default. A definition may declare the value as a function, which is called with `(client, character)` and whose return value is used as-is, so a role can vary its voice with state (injury, disguise, ...).
---@realm shared
---@param client Player The player being resolved for.
---@param field string Definition field name, e.g. `"painSounds"`.
---@param fallback any Value used when neither the class nor the faction declares the field.
---@return any value The resolved value, already unwrapped if it was a function.
function marauth.sound:ResolveVocalField(client, field, fallback)
    local character = getCharacter(client)
    local value

    if ( character ) then
        local class = character:GetClassTable()
        if ( istable(class) and class[field] != nil ) then
            value = class[field]
        else
            local faction = character:GetFactionTable()
            if ( istable(faction) and faction[field] != nil ) then
                value = faction[field]
            end
        end
    end

    if ( value == nil ) then
        value = fallback
    end

    if ( isfunction(value) ) then
        value = value(client, character)
    end

    return value
end

--- Returns the flat list of sound paths a player would vocalise for `kind`. Declaring the field as `false` silences the kind outright and yields an empty list, which is how a role is made mute without also letting the engine's default vocal back in. Addons get the last word through the `GetPlayerVocalSounds` hook, whose non-nil return replaces the resolved declaration before it is flattened.
---@realm shared
---@param client Player
---@param kind string `MARAUTH_SOUND_VOCAL_PAIN` or `MARAUTH_SOUND_VOCAL_DEATH`.
---@return table paths Flat array of sound paths; empty when the kind is silenced or unknown.
function marauth.sound:GetVocalSounds(client, kind)
    local fields = VOCAL_FIELDS[kind]
    if ( !istable(fields) ) then return {} end

    local value = self:ResolveVocalField(client, fields.sounds, _G[fields.cfgSounds])

    local override = hook.Run("GetPlayerVocalSounds", client, kind, value)
    if ( override != nil ) then
        value = override
    end

    if ( value == false ) then return {} end

    return flattenSounds(value, getCharacter(client))
end

--- Returns the sound level (dB falloff distance) a player's vocals of `kind` carry at.
---@realm shared
---@param client Player
---@param kind string
---@return number level
function marauth.sound:GetVocalLevel(client, kind)
    local fields = VOCAL_FIELDS[kind]
    if ( !istable(fields) ) then return 75 end

    return tonumber(self:ResolveVocalField(client, fields.level, _G[fields.cfgLevel])) or 75
end

--- Rolls the pitch for a player's vocal of `kind`. A definition may declare a fixed number or a `{ min, max }` range; the range is rolled here so every caller receives a concrete value.
---@realm shared
---@param client Player
---@param kind string
---@return number pitch Clamped to the engine's 1-255 range.
function marauth.sound:GetVocalPitch(client, kind)
    local fields = VOCAL_FIELDS[kind]
    if ( !istable(fields) ) then return 100 end

    local value = self:ResolveVocalField(client, fields.pitch, _G[fields.cfgPitch])

    if ( istable(value) ) then
        local min = tonumber(value[1]) or tonumber(value.min) or 100
        local max = tonumber(value[2]) or tonumber(value.max) or min

        return math.Clamp(math.random(math.min(min, max), math.max(min, max)), 1, 255)
    end

    return math.Clamp(tonumber(value) or 100, 1, 255)
end

--- Picks one vocal of `kind` for a player, complete with the playback settings its role declared. The path is nil when the kind is silenced or resolves to nothing, which callers treat as "play nothing" rather than falling back to the engine vocal.
---@realm shared
---@param client Player
---@param kind string
---@return string|nil path
---@return number level
---@return number pitch
function marauth.sound:PickVocal(client, kind)
    local sounds = self:GetVocalSounds(client, kind)
    local count = #sounds
    if ( count < 1 ) then return nil, 75, 100 end

    return sounds[math.random(count)], self:GetVocalLevel(client, kind), self:GetVocalPitch(client, kind)
end
