---@class marauth.view.motion
--- Frame-rate independent easing and spring primitives every layer of the view addon advances its state through.
marauth.view.motion = marauth.view.motion or {}

local MAX_STEP = 1 / 10
local SUBSTEP = 1 / 120

--- Moves a value toward a target at an exponential rate, covering the same fraction of the remaining gap per second however long the frame was. Roughly 63% of the gap closes in `1 / rate` seconds, and 95% in `3 / rate`.
---@realm client
---@param current number Where the value sits now.
---@param target number Where it is heading.
---@param rate number How hard it is pulled, in inverse seconds.
---@param delta number Seconds since the last advance.
---@return number value
function marauth.view.motion.Approach(current, target, rate, delta)
    if ( delta <= 0 or rate <= 0 ) then return current end

    return current + ( target - current ) * ( 1 - math.exp(-rate * delta) )
end

--- Advances a damped spring over one frame and hands back its new value and velocity. `stiffness` is an angular frequency squared, so the spring is critically damped at `2 * math.sqrt(stiffness)`, ringing below that and sluggish above it. The frame is integrated in fixed substeps no longer than `SUBSTEP`, because one long step on a stiff spring overshoots its rest every frame and flips sign frame to frame, which reads as the whole view shaking for anyone below about thirty frames a second. A frame longer than a tenth of a second is integrated as a tenth, so a hitch cannot spend unbounded work catching up.
---@realm client
---@param value number Where the spring sits now.
---@param velocity number How fast it is moving, in units a second.
---@param target number Its rest position.
---@param stiffness number Pull toward rest, in angular frequency squared.
---@param damping number Resistance to velocity.
---@param delta number Seconds since the last advance.
---@return number value
---@return number velocity
function marauth.view.motion.Spring(value, velocity, target, stiffness, damping, delta)
    if ( delta <= 0 ) then return value, velocity end

    local span = delta > MAX_STEP and MAX_STEP or delta
    local count = math.ceil(span / SUBSTEP)
    local step = span / count

    for _ = 1, count do
        velocity = velocity + ( ( target - value ) * stiffness - velocity * damping ) * step
        value = value + velocity * step
    end

    return value, velocity
end
