---@class marauth.sound
--- Sound spot framework. Generic registry of positional ambient sounds played client-side via `sound.PlayFile`. The server is the source of truth for the registry; the client owns playback, distance attenuation, and trace-based occlusion. Schemas and addons register spots through `marauth.sound:Register(spec)`: the loader (BMRP `ambient_capture`, HL2RP equivalents, etc.) decides what gets registered. The framework itself is map-agnostic.
marauth.sound         = marauth.sound         or {}
marauth.sound.spots   = marauth.sound.spots   or {}
marauth.sound.scripts = marauth.sound.scripts or {}

MARAUTH_SOUND_OP_ADD     = 1
MARAUTH_SOUND_OP_REMOVE  = 2
MARAUTH_SOUND_OP_CLEAR   = 3
MARAUTH_SOUND_OP_SCRIPT  = 4
MARAUTH_SOUND_OP_TRIGGER = 5

local DEFAULT_VOLUME      = 1
local DEFAULT_PITCH       = 100
local DEFAULT_INNER_RATIO = 0.25

--- Validates and normalizes a spec table into the canonical shape. Mutates a copy so the caller's table is left untouched.
---@realm shared
---@param spec table Raw input as documented on `marauth.sound:Register`.
---@return table|nil Canonical spec, or nil if the spec is unusable.
function marauth.sound:Normalize(spec)
    if ( !istable(spec) ) then return nil end
    if ( !isstring(spec.path) or spec.path == "" ) then return nil end
    if ( !isvector(spec.pos) ) then return nil end
    if ( !isnumber(spec.radius) or spec.radius <= 0 ) then return nil end

    local volume = isnumber(spec.volume) and spec.volume or DEFAULT_VOLUME
    volume = math.Clamp(volume, 0, 1)

    local pitch = isnumber(spec.pitch) and spec.pitch or DEFAULT_PITCH
    pitch = math.Clamp(pitch, 1, 255)

    local innerRadius = isnumber(spec.innerRadius) and spec.innerRadius or (spec.radius * DEFAULT_INNER_RATIO)
    innerRadius = math.Clamp(innerRadius, 0, spec.radius)

    return {
        id          = isstring(spec.id) and spec.id != "" and spec.id or ("sound/" .. util.CRC(spec.path .. tostring(spec.pos))),
        path        = spec.path,
        pos         = Vector(spec.pos.x, spec.pos.y, spec.pos.z),
        volume      = volume,
        radius      = spec.radius,
        innerRadius = innerRadius,
        pitch       = pitch,
        looping     = spec.looping != false,
        fadeIn      = isnumber(spec.fadeIn) and math.max(0, spec.fadeIn) or 0,
        fadeOut     = isnumber(spec.fadeOut) and math.max(0, spec.fadeOut) or 0,
        occlusion   = spec.occlusion != false,
        entIndex    = isnumber(spec.entIndex) and spec.entIndex > 0 and math.floor(spec.entIndex) or nil,
        bTriggered  = spec.bTriggered == true,
        source      = isstring(spec.source) and spec.source or "default",
    }
end

--- Returns a shallow copy of every registered spot.
---@realm shared
---@return table Array of canonical specs.
function marauth.sound:GetAll()
    local out = {}
    for _, spec in pairs(self.spots) do
        out[#out + 1] = spec
    end

    return out
end

--- Returns the spec registered under `id`, or nil.
---@realm shared
---@param id string
---@return table|nil
function marauth.sound:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.spots[id]
end

-- ---------------------------------------------------------------------------
-- Sound scripts
-- ---------------------------------------------------------------------------

--- Validates and shallow-copies a SoundData table for `sound.Add`. Returns nil if the required fields (`name`, `sound`) are missing.
---@realm shared
---@param data table SoundData per the Garry's Mod wiki.
---@return table|nil
function marauth.sound:NormalizeScript(data)
    if ( !istable(data) ) then return nil end
    if ( !isstring(data.name) or data.name == "" ) then return nil end

    local soundField = data.sound
    if ( !isstring(soundField) and !istable(soundField) ) then return nil end
    if ( isstring(soundField) and soundField == "" ) then return nil end

    local copy = {}
    for k, v in pairs(data) do
        copy[k] = v
    end

    return copy
end

--- Stores a sound script in the local registry and registers it with the engine via `sound.Add`. Server callers should use `:RegisterScript` instead so connected clients also receive the definition; this method is the shared entry point used internally by the net handler and by callers that already know they are running on both realms.
---@realm shared
---@param data table
---@return string|nil The script name on success.
function marauth.sound:StoreScript(data)
    local normalized = self:NormalizeScript(data)
    if ( !normalized ) then return nil end

    self.scripts[normalized.name] = normalized
    sound.Add(normalized)

    return normalized.name
end

--- Returns the script registered under `name`, or nil.
---@realm shared
---@param name string
---@return table|nil
function marauth.sound:GetScript(name)
    if ( !isstring(name) ) then return nil end

    return self.scripts[name]
end

--- Returns a shallow copy of every registered script.
---@realm shared
---@return table
function marauth.sound:GetAllScripts()
    local out = {}
    for _, data in pairs(self.scripts) do
        out[#out + 1] = data
    end

    return out
end

-- ---------------------------------------------------------------------------
-- Spot math
-- ---------------------------------------------------------------------------

--- Returns where a spot sounds from right now: the centre of the entity it follows when that entity is known in this realm, otherwise its fixed `pos`.
---@realm shared
---@param spec table Canonical spec.
---@return Vector
function marauth.sound:GetSpotPos(spec)
    if ( spec.entIndex ) then
        local ent = Entity(spec.entIndex)
        if ( IsValid(ent) ) then
            return ent:WorldSpaceCenter()
        end
    end

    return spec.pos
end

--- Computes the distance gain for a listener at `listenerPos`. Linear falloff from `innerRadius` (full volume) to `radius` (silent).
---@realm shared
---@param spec table Canonical spec.
---@param listenerPos Vector
---@param pos Vector|nil Where the spot sounds from; defaults to `:GetSpotPos(spec)`.
---@return number Gain in [0, 1].
function marauth.sound:DistanceGain(spec, listenerPos, pos)
    local dist = listenerPos:Distance(pos or self:GetSpotPos(spec))
    if ( dist <= spec.innerRadius ) then return 1 end
    if ( dist >= spec.radius ) then return 0 end

    return 1 - ( ( dist - spec.innerRadius ) / ( spec.radius - spec.innerRadius ) )
end
