---@class marauth.director
--- Shared director helpers. Owns the cutscene registry on both realms, knows the on-disk path layout, and provides time-based samplers used by both the editor preview and the live client playback path.
---@field cutscenes table In-memory registry of cutscenes keyed by id.
marauth.director = marauth.director or {}
marauth.director.cutscenes = marauth.director.cutscenes or {}

MARAUTH_DIRECTOR_VERSION = 1
MARAUTH_DIRECTOR_DEFAULT_FOV = 75
MARAUTH_DIRECTOR_DEFAULT_EASE = "inoutquad"
MARAUTH_DIRECTOR_SKIP_KEY = KEY_SPACE
MARAUTH_DIRECTOR_TIME_SNAP = 0.05

local TRACK_KEYS = {
    camera   = true,
    overlays = true,
    fades    = true,
    sounds   = true,
}

--- Returns the DATA-relative directory cutscene JSON files live in.
---@realm shared
---@return string directory e.g. `"marauth/marauth/director/"`.
function marauth.director:GetDirectory()
    return "marauth/" .. marauth.util:GetProjectName() .. "/director/"
end

--- Returns the DATA-relative path for a single cutscene.
---@realm shared
---@param id string Cutscene id (will be sanitised).
---@return string path Full DATA-relative path.
function marauth.director:GetCutscenePath(id)
    return self:GetDirectory() .. marauth.util:SanitizeKey(id) .. ".json"
end

--- Looks up a cached cutscene by id.
---@realm shared
---@param id string Cutscene id.
---@return table|nil cutscene The cutscene table, or nil if not found.
function marauth.director:Get(id)
    if ( !isstring(id) ) then return nil end

    return self.cutscenes[id]
end

--- Returns the registry. Don't mutate this directly.
---@realm shared
---@return table cutscenes The registry keyed by cutscene id.
function marauth.director:GetAll()
    return self.cutscenes
end

--- Stores a cutscene in the in-memory registry. Does not write to disk.
---@realm shared
---@param cutscene table Cutscene table with a string `id` field.
function marauth.director:Register(cutscene)
    if ( !istable(cutscene) or !isstring(cutscene.id) ) then return end

    self.cutscenes[cutscene.id] = cutscene
end

--- Clears the in-memory registry.
---@realm shared
function marauth.director:Clear()
    self.cutscenes = {}
end

-- Helpers --------------------------------------------------------------------

local function sortByTime(a, b)
    return ( a.time or 0 ) < ( b.time or 0 )
end

--- Sorts every track's keyframes/clips by time. Mutates the cutscene in place. Called after edits and after deserialisation so samplers can rely on order.
---@realm shared
---@param cutscene table Cutscene to sort in place.
function marauth.director:SortTracks(cutscene)
    if ( !istable(cutscene) or !istable(cutscene.tracks) ) then return end

    for key in pairs(TRACK_KEYS) do
        local track = cutscene.tracks[key]
        if ( istable(track) ) then
            table.sort(track, sortByTime)
        end
    end
end

--- Recomputes the cutscene's `duration` field from its longest-running entry.
---@realm shared
---@param cutscene table Cutscene to measure (its `duration` field is updated in place).
---@return number duration The new duration in seconds.
function marauth.director:ComputeDuration(cutscene)
    if ( !istable(cutscene) or !istable(cutscene.tracks) ) then
        cutscene.duration = 0
        return 0
    end

    local longest = 0

    local cam = cutscene.tracks.camera
    if ( istable(cam) ) then
        for i = 1, #cam do
            local t = cam[i].time or 0
            if ( t > longest ) then longest = t end
        end
    end

    local fades = cutscene.tracks.fades
    if ( istable(fades) ) then
        for i = 1, #fades do
            local t = fades[i].time or 0
            if ( t > longest ) then longest = t end
        end
    end

    local overlays = cutscene.tracks.overlays
    if ( istable(overlays) ) then
        for i = 1, #overlays do
            local entry = overlays[i]
            local end_ = ( entry.time or 0 ) + ( entry.duration or 0 )
            if ( end_ > longest ) then longest = end_ end
        end
    end

    local sounds = cutscene.tracks.sounds
    if ( istable(sounds) ) then
        for i = 1, #sounds do
            local t = sounds[i].time or 0
            if ( t > longest ) then longest = t end
        end
    end

    cutscene.duration = longest

    return longest
end

-- Sampling -------------------------------------------------------------------

-- Locates the bracket [k_i, k_{i+1}] that contains absolute time `t`. Track must be time-sorted. Returns nil if the track is empty.
local function bracket(track, t)
    local count = #track
    if ( count == 0 ) then return nil, nil, 0 end

    local first = track[1]
    if ( t <= ( first.time or 0 ) ) then
        return first, first, 0
    end

    local last = track[count]
    if ( t >= ( last.time or 0 ) ) then
        return last, last, 1
    end

    for i = 1, count - 1 do
        local a = track[i]
        local b = track[i + 1]
        local at = a.time or 0
        local bt = b.time or 0
        if ( t >= at and t <= bt ) then
            local span = bt - at
            local p = span > 0 and ( ( t - at ) / span ) or 0
            return a, b, p
        end
    end

    return last, last, 1
end

-- Resolves the easing function for a property: per-property override wins, otherwise the keyframe's track-level `easeOut`, otherwise the default.
local function resolveEase(keyframe, propertyKey)
    local name = keyframe[propertyKey] or keyframe.easeOut or MARAUTH_DIRECTOR_DEFAULT_EASE
    return marauth.director:GetEasing(name)
end

--- Samples the camera track at absolute time `t`. Returns the interpolated position, angles, and FOV. Falls back to the caller-supplied defaults when the camera track is empty so the caller can pass through the player's current view unchanged.
---@realm shared
---@param cutscene table Cutscene to sample.
---@param t number Absolute time in seconds (0 = start of cutscene).
---@param defaultPos Vector Fallback position when the camera track is empty.
---@param defaultAng Angle Fallback angles when the camera track is empty.
---@param defaultFov number Fallback FOV when the camera track is empty.
---@return Vector pos Interpolated camera position.
---@return Angle ang Interpolated camera angles.
---@return number fov Interpolated field of view.
function marauth.director:SampleCamera(cutscene, t, defaultPos, defaultAng, defaultFov)
    if ( !istable(cutscene) or !istable(cutscene.tracks) ) then
        return defaultPos, defaultAng, defaultFov
    end

    local track = cutscene.tracks.camera
    if ( !istable(track) or #track == 0 ) then
        return defaultPos, defaultAng, defaultFov
    end

    local a, b, p = bracket(track, t)
    if ( !a or !b ) then return defaultPos, defaultAng, defaultFov end

    if ( a == b ) then
        return a.pos or defaultPos, a.ang or defaultAng, a.fov or defaultFov
    end

    local easePos = resolveEase(a, "easePos")(p)
    local easeAng = resolveEase(a, "easeAng")(p)
    local easeFov = resolveEase(a, "easeFov")(p)

    local pos = LerpVector(easePos, a.pos or defaultPos, b.pos or a.pos or defaultPos)
    local ang = LerpAngle(easeAng,  a.ang or defaultAng, b.ang or a.ang or defaultAng)
    local fov = Lerp(easeFov,        a.fov or defaultFov, b.fov or a.fov or defaultFov)

    return pos, ang, fov
end

--- Samples the fade track at absolute time `t`. Returns nil when the track has no entries (no fade should be drawn).
---@realm shared
---@param cutscene table Cutscene to sample.
---@param t number Absolute time in seconds.
---@return Color|nil color Interpolated fade color, or nil if no fade should be drawn.
function marauth.director:SampleFade(cutscene, t)
    if ( !istable(cutscene) or !istable(cutscene.tracks) ) then return nil end

    local track = cutscene.tracks.fades
    if ( !istable(track) or #track == 0 ) then return nil end

    local a, b, p = bracket(track, t)
    if ( !a or !b ) then return nil end

    if ( a == b ) then return a.color end

    local ease = resolveEase(a, "ease")(p)
    local ca = a.color or color_white
    local cb = b.color or ca

    return Color(
        Lerp(ease, ca.r, cb.r),
        Lerp(ease, ca.g, cb.g),
        Lerp(ease, ca.b, cb.b),
        Lerp(ease, ca.a, cb.a)
    )
end

--- Iterates active overlay clips at absolute time `t`. Each callback receives the overlay table plus its local progress (`(t - overlay.time) / overlay.duration`) clamped to [0, 1].
---@realm shared
---@param cutscene table Cutscene to sample.
---@param t number Absolute time in seconds.
---@param callback fun(overlay: table, progress: number, elapsed: number) Invoked once per active overlay.
function marauth.director:ForEachActiveOverlay(cutscene, t, callback)
    if ( !istable(cutscene) or !istable(cutscene.tracks) ) then return end
    if ( !isfunction(callback) ) then return end

    local track = cutscene.tracks.overlays
    if ( !istable(track) ) then return end

    for i = 1, #track do
        local entry = track[i]
        local start = entry.time or 0
        local duration = entry.duration or 0
        local end_ = start + duration

        if ( t >= start and t <= end_ ) then
            local elapsed = t - start
            local progress = duration > 0 and ( elapsed / duration ) or 0
            if ( progress < 0 ) then progress = 0 end
            if ( progress > 1 ) then progress = 1 end

            callback(entry, progress, elapsed)
        end
    end
end

--- Returns sound triggers that fired between two absolute times. Used to play one-shot sound entries exactly once per advance.
---@realm shared
---@param cutscene table Cutscene to sample.
---@param prevT number Previous frame time (exclusive lower bound).
---@param currT number Current frame time (inclusive upper bound).
---@return table sounds Array of triggered sound entries.
function marauth.director:CollectSoundsBetween(cutscene, prevT, currT)
    local result = {}
    if ( !istable(cutscene) or !istable(cutscene.tracks) ) then return result end

    local track = cutscene.tracks.sounds
    if ( !istable(track) ) then return result end

    for i = 1, #track do
        local entry = track[i]
        local at = entry.time or 0
        if ( at > prevT and at <= currT ) then
            result[#result + 1] = entry
        end
    end

    return result
end

-- Validation -----------------------------------------------------------------

local function isVectorTable(value)
    return isvector(value)
end

local function isAngleTable(value)
    return isangle(value)
end

--- Lightweight structural check. Returns (true) on pass, (false, reason) on fail.
---@realm shared
---@param cutscene table Cutscene to validate.
---@return boolean ok True when the cutscene passes validation.
---@return string|nil reason Failure reason when `ok` is false.
function marauth.director:Validate(cutscene)
    if ( !istable(cutscene) ) then return false, "not a table" end
    if ( !isstring(cutscene.id) or cutscene.id == "" ) then return false, "missing id" end
    if ( !istable(cutscene.tracks) ) then return false, "missing tracks table" end

    local cam = cutscene.tracks.camera
    if ( istable(cam) ) then
        for i = 1, #cam do
            local k = cam[i]
            if ( !istable(k) ) then return false, "camera keyframe " .. i .. " is not a table" end
            if ( !isnumber(k.time) ) then return false, "camera keyframe " .. i .. " missing time" end
            if ( k.pos != nil and !isVectorTable(k.pos) ) then return false, "camera keyframe " .. i .. " pos not a Vector" end
            if ( k.ang != nil and !isAngleTable(k.ang) ) then return false, "camera keyframe " .. i .. " ang not an Angle" end
        end
    end

    local fades = cutscene.tracks.fades
    if ( istable(fades) ) then
        for i = 1, #fades do
            local f = fades[i]
            if ( !istable(f) ) then return false, "fade keyframe " .. i .. " is not a table" end
            if ( !isnumber(f.time) ) then return false, "fade keyframe " .. i .. " missing time" end
            if ( f.color != nil and !IsColor(f.color) ) then return false, "fade keyframe " .. i .. " color not a Color" end
        end
    end

    local overlays = cutscene.tracks.overlays
    if ( istable(overlays) ) then
        for i = 1, #overlays do
            local o = overlays[i]
            if ( !istable(o) ) then return false, "overlay " .. i .. " is not a table" end
            if ( !isnumber(o.time) ) then return false, "overlay " .. i .. " missing time" end
            if ( !isstring(o.type) ) then return false, "overlay " .. i .. " missing type" end
        end
    end

    return true
end
