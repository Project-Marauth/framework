marauth.view.rhythm = marauth.view.rhythm or { breath = 0, sway = 0 }

local NOISE_OCTAVES = 3
local NOISE_LACUNARITY = 2
local NOISE_GAIN = 0.5

local NOISE_NORMALISE = 1 / ( 1 + 0.5 + 0.25 )

local NOISE_OCTAVE_SEED = 7919

local HASH_MULTIPLIER = 374761393

local SEED_FORWARD = 0
local SEED_RIGHT = 9973
local SEED_PITCH = 21001
local SEED_YAW = 33391
local SEED_ROLL = 47317

--- The hash the value noise is built on. Xorshift rather than a multiplicative mix, because `bit` in GLua is thirty-two bit and a multiplier good enough to mix on its own loses its low bits through the Lua double that carries it, while shifts and exclusive-ors are exact at every width.
local function Hash(index, seed)
    local x = bit.bxor(index * HASH_MULTIPLIER, seed)

    x = bit.bxor(x, bit.lshift(x, 13))
    x = bit.bxor(x, bit.rshift(x, 17))
    x = bit.bxor(x, bit.lshift(x, 5))

    return bit.band(x, 0xFFFF) / 0xFFFF
end

--- Returns smooth noise at a point on a one-dimensional lattice, 0-1. Deterministic and seekable: the same position and seed give the same value on every client and across a reload, which is what lets a drift be resumed rather than restarted.
---@realm client
---@param position number Position along the lattice.
---@param seed? number Which lattice to sample; a different seed is an independent signal.
---@return number value
function marauth.view.Noise(position, seed)
    seed = seed or 0

    local index = math.floor(position)
    local fraction = position - index

    return Lerp(fraction * fraction * ( 3 - 2 * fraction ), Hash(index, seed), Hash(index + 1, seed))
end

--- Returns summed octaves of value noise at a point, 0-1. The difference between one octave and three is the difference between a wobble and a wander.
---@realm client
---@param position number Position along the lattice.
---@param seed? number Which lattice to sample.
---@return number value
function marauth.view.Fbm(position, seed)
    seed = seed or 0

    local total = 0
    local amplitude = 1
    local frequency = 1

    for i = 1, NOISE_OCTAVES do
        total = total + marauth.view.Noise(position * frequency, seed + i * NOISE_OCTAVE_SEED) * amplitude
        amplitude = amplitude * NOISE_GAIN
        frequency = frequency * NOISE_LACUNARITY
    end

    return total * NOISE_NORMALISE
end

--- Returns summed octaves centred on zero, -1 to 1. The form every caller in this addon actually wants, because a drift is a deviation rather than a quantity.
---@realm client
---@param position number Position along the lattice.
---@param seed? number Which lattice to sample.
---@return number drift
function marauth.view.Drift(position, seed)
    return marauth.view.Fbm(position, seed) * 2 - 1
end

--- Advances the two idle clocks. The breath is integrated as a phase rather than read off `CurTime`, because its rate changes with exertion and a rate applied to an absolute clock jumps the phase every time the rate moves.
---@realm client
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceNoise(delta)
    local body = self.body
    local rhythm = self.rhythm
    local rate = MARAUTH_CONFIG_VIEW_BREATH_RATE * ( 1 + body.exertion * MARAUTH_CONFIG_VIEW_EXERTION_RATE_SCALE )

    rhythm.breath = ( rhythm.breath + rate * delta * Lerp(body.hold, 1, MARAUTH_CONFIG_VIEW_HOLD_BREATH_SCALE) ) % 1
    rhythm.sway = rhythm.sway + MARAUTH_CONFIG_VIEW_SWAY_RATE * delta
end

--- Lays breathing over the frame. Deliberately the last thing left moving when a player is stood perfectly still, because a camera that goes completely rigid the instant the keys are released stops reading as a person the moment it matters most. Depth answers three separate things and multiplies them together: how hard the player is working right now, how little they have left in reserve, and how much of the frame the stride has already taken. A held breath then scales the whole product down rather than switching the layer off, so steadying a shot quietens the frame instead of freezing it.
---@realm client
function marauth.view:ApplyBreath()
    local body = self.body
    local wave = math.sin(self.rhythm.breath * 2 * math.pi)
    local depth = ( 1 + body.exertion * MARAUTH_CONFIG_VIEW_EXERTION_DEPTH_SCALE + ( 1 - body.stamina ) * MARAUTH_CONFIG_VIEW_SPENT_DEPTH_SCALE ) *
        Lerp(body.gaitWeight, 1, MARAUTH_CONFIG_VIEW_BREATH_MOVING_SCALE) *
        Lerp(body.hold, 1, MARAUTH_CONFIG_VIEW_HOLD_BREATH_SCALE) *
        ( self.style.breathScale or 1 )

    self:Add(
        wave * MARAUTH_CONFIG_VIEW_BREATH_FORWARD * depth,
        0,
        wave * MARAUTH_CONFIG_VIEW_BREATH_UP * depth,
        wave * MARAUTH_CONFIG_VIEW_BREATH_PITCH * depth,
        0,
        0
    )
end

--- Lays postural sway over the frame: a slow, non-periodic wander on five channels, fading out as the stride takes over. Five independent lattices rather than one scaled five ways, because one signal spread across five channels is a wobble and five signals is a body.
---@realm client
function marauth.view:ApplySway()
    local body = self.body
    local weight = ( 1 - body.gaitWeight ) * Lerp(body.hold, 1, MARAUTH_CONFIG_VIEW_HOLD_SWAY_SCALE) * ( self.style.swayScale or 1 )

    if ( body.bNoclip ) then
        weight = MARAUTH_CONFIG_VIEW_NOCLIP_SWAY
    end

    if ( weight <= 0 ) then return end

    local position = self.rhythm.sway

    self:Add(
        self.Drift(position, SEED_FORWARD) * MARAUTH_CONFIG_VIEW_SWAY_FORWARD * weight,
        self.Drift(position, SEED_RIGHT) * MARAUTH_CONFIG_VIEW_SWAY_RIGHT * weight,
        0,
        self.Drift(position, SEED_PITCH) * MARAUTH_CONFIG_VIEW_SWAY_PITCH * weight,
        self.Drift(position, SEED_YAW) * MARAUTH_CONFIG_VIEW_SWAY_YAW * weight,
        self.Drift(position, SEED_ROLL) * MARAUTH_CONFIG_VIEW_SWAY_ROLL * weight
    )
end
