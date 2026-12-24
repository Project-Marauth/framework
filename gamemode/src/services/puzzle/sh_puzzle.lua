---@class marauth.puzzle
---@field types table<string, table> Puzzle types keyed by id, each registered from one file under `types/`.
--- Hands-on puzzles played on a device: a scanner fixing a fault, a multitool hacking a lock. The framework owns the types, the seeded generation, the sessions and the checks of every move on the server; a schema decides which devices carry a puzzle and what solving one does. Devices opt in with `ENT:GetPuzzle(client)` or the `GetEntityPuzzle` hook and react in `ENT:OnPuzzleSolved` / `ENT:OnPuzzleFailed`.
marauth.puzzle = marauth.puzzle or {}
marauth.puzzle.types = marauth.puzzle.types or {}

--- A puzzle played to repair a faulted device: no timer, no alarm.
MARAUTH_PUZZLE_MODE_FIX = "fix"

--- A puzzle played to break into a working device: timed, and every mistake fills the device's alarm.
MARAUTH_PUZZLE_MODE_HACK = "hack"

--- What a move did to a session, as a type's `ApplyMove` reports it.
MARAUTH_PUZZLE_MOVE_OK = "ok"
MARAUTH_PUZZLE_MOVE_MISTAKE = "mistake"
MARAUTH_PUZZLE_MOVE_SOLVED = "solved"

--- Why a session ended or never opened. Only the code crosses the wire.
MARAUTH_PUZZLE_REASON_SOLVED = "solved"
MARAUTH_PUZZLE_REASON_ALARM = "alarm"
MARAUTH_PUZZLE_REASON_TIMEOUT = "timeout"
MARAUTH_PUZZLE_REASON_PAUSED = "paused"
MARAUTH_PUZZLE_REASON_CANCELLED = "cancelled"
MARAUTH_PUZZLE_REASON_LOCKED_OUT = "locked_out"
MARAUTH_PUZZLE_REASON_NO_PUZZLE = "no_puzzle"
MARAUTH_PUZZLE_REASON_REFUSED = "refused"
MARAUTH_PUZZLE_REASON_TOO_FAR = "too_far"
MARAUTH_PUZZLE_REASON_BUSY = "busy"

--- Difficulty tiers a device can carry. Every knob of a type is set per tier.
MARAUTH_PUZZLE_TIER_MIN = 1
MARAUTH_PUZZLE_TIER_MAX = 4

--- Units the player may stand from the device before the puzzle closes.
MARAUTH_PUZZLE_REACH = 128

--- Seconds a closed puzzle keeps its progress, so stepping back in carries on from where it stopped.
MARAUTH_PUZZLE_KEEP_PROGRESS = 20

--- Seconds a player is kept off a device after setting its alarm off.
MARAUTH_PUZZLE_LOCKOUT = 60

--- Seconds a hack runs at each tier before it fails, unless the type's knobs set `hackTime`.
MARAUTH_PUZZLE_HACK_TIME = { 120, 100, 80, 60 }

--- Share of a device's alarm each hacking mistake fills at each tier, unless the type's knobs set `alarmStep`.
MARAUTH_PUZZLE_ALARM_STEP = { 0.2, 0.25, 0.34, 0.5 }

--- Share of a full alarm a device sheds each second while nobody is tripping it.
MARAUTH_PUZZLE_ALARM_DECAY = 1 / 240

local REASON_MESSAGES = {
    [MARAUTH_PUZZLE_REASON_SOLVED] = "puzzle.reason.solved",
    [MARAUTH_PUZZLE_REASON_ALARM] = "puzzle.reason.alarm",
    [MARAUTH_PUZZLE_REASON_TIMEOUT] = "puzzle.reason.timeout",
    [MARAUTH_PUZZLE_REASON_PAUSED] = "puzzle.reason.paused",
    [MARAUTH_PUZZLE_REASON_CANCELLED] = "puzzle.reason.cancelled",
    [MARAUTH_PUZZLE_REASON_LOCKED_OUT] = "puzzle.reason.lockedOut",
    [MARAUTH_PUZZLE_REASON_NO_PUZZLE] = "puzzle.reason.noPuzzle",
    [MARAUTH_PUZZLE_REASON_REFUSED] = "puzzle.reason.refused",
    [MARAUTH_PUZZLE_REASON_TOO_FAR] = "puzzle.reason.tooFar",
    [MARAUTH_PUZZLE_REASON_BUSY] = "puzzle.reason.busy",
}

--- Returns the text a player is shown for a reason code, as a phrase reference that `Notify` and `Translate` resolve in the player's language.
---@realm shared
---@param reason string A MARAUTH_PUZZLE_REASON_* code.
---@return string message
function marauth.puzzle:GetReasonMessage(reason)
    return marauth.language:Pack(REASON_MESSAGES[reason] or "puzzle.reason.unknown")
end

--- Registers a puzzle type. A later call with the same id replaces it, so a type file can be refreshed. Required: `name`, `tiers` (one knob table per tier, 1 to 4), `Generate(self, random, knobs)` returning the full state, `GetView(self, state)` returning what the client may see, and `ApplyMove(self, state, move, elapsed)` returning a MARAUTH_PUZZLE_MOVE_* code and an optional update for the client. Optional: `bSphere` (false for a type played on something else than the sphere), `hint`, `OnResume(self, state, elapsed)` when a stepped-away session is taken back up, `ease` (`{ knob = { step, limit } }` applied once per skill level) and the client half, `Draw(self, view, frame)` and `Input(self, view, frame)`.
---@realm shared
---@param id string Type id in lower_snake_case.
---@param definition table The type.
function marauth.puzzle:RegisterType(id, definition)
    if ( !isstring(id) or id == "" or !istable(definition) ) then
        marauth.util:PrintError("marauth.puzzle:RegisterType called with an invalid id or definition.")
        return
    end

    if ( !istable(definition.tiers) or !isfunction(definition.Generate) or !isfunction(definition.GetView) or !isfunction(definition.ApplyMove) ) then
        marauth.util:PrintError("Puzzle type \"" .. id .. "\" needs tiers, Generate, GetView and ApplyMove.")
        return
    end

    definition.id = id
    definition.bSphere = definition.bSphere != false

    self.types[id] = definition
end

--- Returns a registered puzzle type.
---@realm shared
---@param id string Type id.
---@return table|nil definition
function marauth.puzzle:GetType(id)
    if ( !isstring(id) ) then return nil end

    return self.types[id]
end

--- Clamps anything to a whole tier between the lowest and the highest.
---@realm shared
---@param tier any
---@return number tier
function marauth.puzzle:ClampTier(tier)
    return math.Clamp(math.floor(tonumber(tier) or MARAUTH_PUZZLE_TIER_MIN), MARAUTH_PUZZLE_TIER_MIN, MARAUTH_PUZZLE_TIER_MAX)
end

--- Builds the knobs one attempt is generated and checked with: the type's knobs for the tier, eased once per skill level by its `ease` steps up to their limits. Easing changes how hard each step is, never how many steps there are.
---@realm shared
---@param definition table The puzzle type.
---@param tier number Difficulty tier.
---@param skill? number The player's skill level for this kind of work.
---@return table knobs
function marauth.puzzle:ResolveKnobs(definition, tier, skill)
    local base = definition.tiers[self:ClampTier(tier)] or definition.tiers[MARAUTH_PUZZLE_TIER_MIN] or {}
    local knobs = table.Copy(base)
    local levels = math.max(0, math.floor(tonumber(skill) or 0))
    if ( levels == 0 or !istable(definition.ease) ) then return knobs end

    for knob, rule in pairs(definition.ease) do
        local value = knobs[knob]
        local step = tonumber(rule[1])
        local limit = tonumber(rule[2])
        if ( isnumber(value) and step and limit ) then
            local eased = value + step * levels
            knobs[knob] = ( step < 0 ) and math.max(eased, limit) or math.min(eased, limit)
        end
    end

    return knobs
end

local RANDOM = {}
RANDOM.__index = RANDOM

local MODULUS = 2147483647
local MULTIPLIER = 16807

--- Returns the next number in [0, 1).
---@return number value
function RANDOM:Next()
    self.state = ( self.state * MULTIPLIER ) % MODULUS

    return ( self.state - 1 ) / ( MODULUS - 1 )
end

--- Returns a number in [low, high).
---@param low number
---@param high number
---@return number value
function RANDOM:Range(low, high)
    return low + ( high - low ) * self:Next()
end

--- Returns a whole number in [low, high].
---@param low number
---@param high number
---@return number value
function RANDOM:Int(low, high)
    return math.min(high, low + math.floor(( high - low + 1 ) * self:Next()))
end

--- Returns a direction spread evenly over the unit sphere.
---@return table direction
function RANDOM:Direction()
    local z = self:Range(-1, 1)
    local angle = self:Range(0, math.pi * 2)
    local radius = math.sqrt(math.max(0, 1 - z * z))

    return { radius * math.cos(angle), radius * math.sin(angle), z }
end

--- Shuffles a list in place.
---@param list table
---@return table list
function RANDOM:Shuffle(list)
    for i = #list, 2, -1 do
        local j = self:Int(1, i)
        list[i], list[j] = list[j], list[i]
    end

    return list
end

--- Creates a generator of its own for one attempt, so a puzzle is the same every time its seed is, and the shared `math.random` is never reseeded. The first few draws are thrown away, because a small seed starts the sequence close to zero.
---@realm shared
---@param seed number Any whole number.
---@return table random A generator with `Next`, `Range`, `Int`, `Direction` and `Shuffle`.
function marauth.puzzle:NewRandom(seed)
    local state = math.floor(math.abs(tonumber(seed) or 1)) % ( MODULUS - 1 ) + 1
    local random = setmetatable({ state = state }, RANDOM)

    for _ = 1, 4 do
        random:Next()
    end

    return random
end

---@class marauth.puzzle.vector
--- Plain-table vector maths in sphere space, `{ x, y, z }`. Types use it instead of the engine's `Vector` so their generation and checks are plain Lua that runs the same in both realms and outside the game.
marauth.puzzle.vector = marauth.puzzle.vector or {}

local vector = marauth.puzzle.vector

--- Returns the dot product.
function vector.Dot(a, b)
    return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

--- Returns the cross product.
function vector.Cross(a, b)
    return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end

--- Returns the length.
function vector.Length(a)
    return math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3])
end

--- Returns the direction of `a`, or nil when it has no length.
function vector.Normalize(a)
    local length = vector.Length(a)
    if ( length < 1e-6 ) then return nil end

    return { a[1] / length, a[2] / length, a[3] / length }
end

--- Returns the angle in radians between two directions.
function vector.Angle(a, b)
    return math.acos(math.Clamp(vector.Dot(a, b), -1, 1))
end

--- Rotates `v` about the unit `axis` by `angle` radians.
function vector.Rotate(v, axis, angle)
    local cosine = math.cos(angle)
    local sine = math.sin(angle)
    local cross = vector.Cross(axis, v)
    local along = vector.Dot(axis, v) * ( 1 - cosine )

    return {
        v[1] * cosine + cross[1] * sine + axis[1] * along,
        v[2] * cosine + cross[2] * sine + axis[2] * along,
        v[3] * cosine + cross[3] * sine + axis[3] * along,
    }
end

--- Moves from direction `a` towards `b` along the sphere by the share `t`.
function vector.Slerp(a, b, t)
    local angle = vector.Angle(a, b)
    if ( angle < 1e-5 ) then return { b[1], b[2], b[3] } end

    local axis = vector.Normalize(vector.Cross(a, b))
    if ( !axis ) then return { b[1], b[2], b[3] } end

    return vector.Rotate(a, axis, angle * t)
end

--- Reads a direction from a client payload: three finite numbers of roughly unit length, returned normalised, or nil.
function vector.Read(value)
    if ( !istable(value) ) then return nil end

    local x, y, z = tonumber(value[1]), tonumber(value[2]), tonumber(value[3])
    if ( !x or !y or !z or x != x or y != y or z != z ) then return nil end

    local direction = { x, y, z }
    local length = vector.Length(direction)
    if ( length < 0.8 or length > 1.2 ) then return nil end

    return vector.Normalize(direction)
end
