---@class marauth.director.easing
--- Easing-curve library for the director's timeline interpolation. Each function maps t in [0, 1] -> eased value in (roughly) [0, 1]. Names are lowercase to match the user's existing data ("inoutquad", etc.).
marauth.director = marauth.director or {}
marauth.director.easing = marauth.director.easing or {}

local easing = marauth.director.easing

local PI = math.pi
local pow = math.pow or function(a, b) return a ^ b end
local sin = math.sin
local cos = math.cos
local sqrt = math.sqrt

local BACK_C1 = 1.70158
local BACK_C2 = BACK_C1 * 1.525
local BACK_C3 = BACK_C1 + 1
local ELASTIC_C4 = ( 2 * PI ) / 3
local ELASTIC_C5 = ( 2 * PI ) / 4.5

-- Linear ---------------------------------------------------------------------

function easing.linear(t)
    return t
end

-- Step (instant cut at t = 1) ------------------------------------------------

function easing.step(t)
    return t >= 1 and 1 or 0
end

-- Quadratic ------------------------------------------------------------------

function easing.inquad(t)
    return t * t
end

function easing.outquad(t)
    return t * ( 2 - t )
end

function easing.inoutquad(t)
    if ( t < 0.5 ) then return 2 * t * t end

    return -1 + ( 4 - 2 * t ) * t
end

-- Cubic ----------------------------------------------------------------------

function easing.incubic(t)
    return t * t * t
end

function easing.outcubic(t)
    local f = t - 1
    return f * f * f + 1
end

function easing.inoutcubic(t)
    if ( t < 0.5 ) then return 4 * t * t * t end

    local f = 2 * t - 2

    return 0.5 * f * f * f + 1
end

-- Quartic --------------------------------------------------------------------

function easing.inquart(t)
    return t * t * t * t
end

function easing.outquart(t)
    local f = t - 1
    return 1 - f * f * f * f
end

function easing.inoutquart(t)
    if ( t < 0.5 ) then return 8 * t * t * t * t end

    local f = t - 1

    return 1 - 8 * f * f * f * f
end

-- Quintic --------------------------------------------------------------------

function easing.inquint(t)
    return t * t * t * t * t
end

function easing.outquint(t)
    local f = t - 1
    return 1 + f * f * f * f * f
end

function easing.inoutquint(t)
    if ( t < 0.5 ) then return 16 * t * t * t * t * t end

    local f = 2 * t - 2

    return 0.5 * f * f * f * f * f + 1
end

-- Sine -----------------------------------------------------------------------

function easing.insine(t)
    return 1 - cos(( t * PI ) / 2)
end

function easing.outsine(t)
    return sin(( t * PI ) / 2)
end

function easing.inoutsine(t)
    return -( cos(PI * t) - 1 ) / 2
end

-- Exponential ----------------------------------------------------------------

function easing.inexpo(t)
    if ( t <= 0 ) then return 0 end

    return pow(2, 10 * t - 10)
end

function easing.outexpo(t)
    if ( t >= 1 ) then return 1 end

    return 1 - pow(2, -10 * t)
end

function easing.inoutexpo(t)
    if ( t <= 0 ) then return 0 end
    if ( t >= 1 ) then return 1 end
    if ( t < 0.5 ) then return pow(2, 20 * t - 10) / 2 end

    return ( 2 - pow(2, -20 * t + 10) ) / 2
end

-- Circular -------------------------------------------------------------------

function easing.incirc(t)
    return 1 - sqrt(1 - t * t)
end

function easing.outcirc(t)
    local f = t - 1
    return sqrt(1 - f * f)
end

function easing.inoutcirc(t)
    if ( t < 0.5 ) then return ( 1 - sqrt(1 - 4 * t * t) ) / 2 end

    local f = -2 * t + 2

    return ( sqrt(1 - f * f) + 1 ) / 2
end

-- Back -----------------------------------------------------------------------

function easing.inback(t)
    return BACK_C3 * t * t * t - BACK_C1 * t * t
end

function easing.outback(t)
    local f = t - 1
    return 1 + BACK_C3 * f * f * f + BACK_C1 * f * f
end

function easing.inoutback(t)
    if ( t < 0.5 ) then
        local f = 2 * t
        return ( f * f * ( ( BACK_C2 + 1 ) * f - BACK_C2 ) ) / 2
    end

    local f = 2 * t - 2

    return ( f * f * ( ( BACK_C2 + 1 ) * f + BACK_C2 ) + 2 ) / 2
end

-- Elastic --------------------------------------------------------------------

function easing.inelastic(t)
    if ( t <= 0 ) then return 0 end
    if ( t >= 1 ) then return 1 end

    return -pow(2, 10 * t - 10) * sin(( t * 10 - 10.75 ) * ELASTIC_C4)
end

function easing.outelastic(t)
    if ( t <= 0 ) then return 0 end
    if ( t >= 1 ) then return 1 end

    return pow(2, -10 * t) * sin(( t * 10 - 0.75 ) * ELASTIC_C4) + 1
end

function easing.inoutelastic(t)
    if ( t <= 0 ) then return 0 end
    if ( t >= 1 ) then return 1 end

    if ( t < 0.5 ) then
        return -( pow(2, 20 * t - 10) * sin(( 20 * t - 11.125 ) * ELASTIC_C5) ) / 2
    end

    return ( pow(2, -20 * t + 10) * sin(( 20 * t - 11.125 ) * ELASTIC_C5) ) / 2 + 1
end

-- Bounce ---------------------------------------------------------------------

local function outBounce(t)
    local n1 = 7.5625
    local d1 = 2.75

    if ( t < 1 / d1 ) then
        return n1 * t * t
    elseif ( t < 2 / d1 ) then
        t = t - 1.5 / d1
        return n1 * t * t + 0.75
    elseif ( t < 2.5 / d1 ) then
        t = t - 2.25 / d1
        return n1 * t * t + 0.9375
    end

    t = t - 2.625 / d1

    return n1 * t * t + 0.984375
end

function easing.outbounce(t)
    return outBounce(t)
end

function easing.inbounce(t)
    return 1 - outBounce(1 - t)
end

function easing.inoutbounce(t)
    if ( t < 0.5 ) then return ( 1 - outBounce(1 - 2 * t) ) / 2 end

    return ( 1 + outBounce(2 * t - 1) ) / 2
end

--- Resolves an easing function by name, with safe fallback to linear.
---@realm shared
---@param name string Lowercase name (matches keys in `marauth.director.easing`).
---@return fun(t: number): number easing The easing function, or `easing.linear` if unknown.
function marauth.director:GetEasing(name)
    if ( !isstring(name) ) then return easing.linear end

    local fn = easing[string.lower(name)]
    if ( !isfunction(fn) ) then return easing.linear end

    return fn
end

--- Returns a sorted list of every registered easing name. Useful for editor dropdowns.
---@realm shared
---@return table names Sorted array of easing name strings.
function marauth.director:GetEasingNames()
    local names = {}
    for k in pairs(easing) do
        names[#names + 1] = k
    end

    table.sort(names)

    return names
end
