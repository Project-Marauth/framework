--- Cutscene serialisation helpers. GLua's `util.TableToJSON` strips Vector/Angle/Color metatables, so this layer converts them to plain tagged tables on write and rehydrates them on read. Also provides a one-shot importer for the legacy per-keyframe scene format that the old director used.
marauth.director = marauth.director or {}

-- Encoding -------------------------------------------------------------------

local function encodeVector(v)
    return { __t = "vector", x = v.x, y = v.y, z = v.z }
end

local function encodeAngle(a)
    return { __t = "angle", p = a.p, y = a.y, r = a.r }
end

local function encodeColor(c)
    return { __t = "color", r = c.r, g = c.g, b = c.b, a = c.a or 255 }
end

local encodeAny

local function encodeTable(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = encodeAny(v)
    end

    return out
end

encodeAny = function(value)
    if ( isvector(value) ) then return encodeVector(value) end
    if ( isangle(value) )  then return encodeAngle(value)  end
    if ( IsColor(value) )  then return encodeColor(value)  end
    if ( istable(value) )  then return encodeTable(value)  end

    return value
end

-- Decoding -------------------------------------------------------------------

local decodeAny

local function decodeTable(t)
    local tag = t.__t
    if ( tag == "vector" ) then
        return Vector(tonumber(t.x) or 0, tonumber(t.y) or 0, tonumber(t.z) or 0)
    end

    if ( tag == "angle" ) then
        return Angle(tonumber(t.p) or 0, tonumber(t.y) or 0, tonumber(t.r) or 0)
    end

    if ( tag == "color" ) then
        return Color(
            tonumber(t.r) or 255,
            tonumber(t.g) or 255,
            tonumber(t.b) or 255,
            tonumber(t.a) or 255
        )
    end

    local out = {}
    for k, v in pairs(t) do
        out[k] = decodeAny(v)
    end

    return out
end

decodeAny = function(value)
    if ( !istable(value) ) then return value end

    return decodeTable(value)
end

-- Public API -----------------------------------------------------------------

--- Serialises a cutscene to a JSON-safe table (Vectors/Angles/Colors tagged).
---@realm shared
---@param cutscene table Live cutscene table.
---@return table copy A new table with identical structure but no metatables.
function marauth.director:SerializeCutscene(cutscene)
    if ( !istable(cutscene) ) then return {} end

    local copy = encodeTable(cutscene)
    copy.version = MARAUTH_DIRECTOR_VERSION

    return copy
end

--- Decodes a cutscene table previously produced by `SerializeCutscene`. Tolerant of slightly malformed input: missing fields fall back to safe defaults so an editor session can keep going.
---@realm shared
---@param raw table Decoded JSON table.
---@return table|nil cutscene Live cutscene with proper Vector/Angle/Color metatables, or nil on bad input.
function marauth.director:DeserializeCutscene(raw)
    if ( !istable(raw) ) then return nil end

    local cutscene = decodeTable(raw)
    cutscene.tracks = cutscene.tracks or {}
    cutscene.tracks.camera   = cutscene.tracks.camera   or {}
    cutscene.tracks.overlays = cutscene.tracks.overlays or {}
    cutscene.tracks.fades    = cutscene.tracks.fades    or {}
    cutscene.tracks.sounds   = cutscene.tracks.sounds   or {}

    self:SortTracks(cutscene)
    self:ComputeDuration(cutscene)

    return cutscene
end

--- Builds a fresh empty cutscene with sensible defaults.
---@realm shared
---@param id string Unique cutscene id.
---@return table cutscene A new empty cutscene table.
function marauth.director:NewCutscene(id)
    return {
        id          = id,
        name        = id,
        description = "",
        map         = nil,
        duration    = 0,
        skippable   = true,
        bHideHUD    = true,
        bFreeze     = true,
        tracks = {
            camera   = {},
            overlays = {},
            fades    = {},
            sounds   = {},
        },
    }
end

-- Legacy importer ------------------------------------------------------------
--
-- The old Minerva director used relative-time keyframes that each carried a `from`/`to` camera and an `overlays` array. Convert that into the new track-based absolute-time model so a user can paste their old data into the editor's import field without re-authoring.

--- Imports a legacy `path`-based scene table.
---@realm shared
---@param legacy table The old shape (with `id`, `path = { { time, camera, overlays }, ... }`).
---@return table|nil cutscene A new cutscene in the current format, or nil on failure.
function marauth.director:ImportLegacy(legacy)
    if ( !istable(legacy) ) then return nil end

    local id = isstring(legacy.id) and legacy.id or "imported"
    local cutscene = self:NewCutscene(id)
    cutscene.name = legacy.name or id

    local camera = cutscene.tracks.camera
    local overlays = cutscene.tracks.overlays

    local cursor = 0

    if ( istable(legacy.path) ) then
        for i = 1, #legacy.path do
            local frame = legacy.path[i]
            if ( !istable(frame) ) then continue end

            local duration = frame.time or 0

            local cam = frame.camera
            if ( istable(cam) ) then
                if ( cam.from ) then
                    camera[#camera + 1] = {
                        time = cursor,
                        pos  = cam.from.pos,
                        ang  = cam.from.ang,
                        fov  = cam.from.fov or MARAUTH_DIRECTOR_DEFAULT_FOV,
                        easeOut = ( cam.ease and cam.ease.pos ) or MARAUTH_DIRECTOR_DEFAULT_EASE,
                        easePos = cam.ease and cam.ease.pos or nil,
                        easeAng = cam.ease and cam.ease.ang or nil,
                        easeFov = cam.ease and cam.ease.fov or nil,
                    }
                end

                if ( cam.to ) then
                    camera[#camera + 1] = {
                        time = cursor + duration,
                        pos  = cam.to.pos,
                        ang  = cam.to.ang,
                        fov  = cam.to.fov or MARAUTH_DIRECTOR_DEFAULT_FOV,
                    }
                end
            end

            if ( istable(frame.overlays) ) then
                for j = 1, #frame.overlays do
                    local overlay = frame.overlays[j]
                    if ( istable(overlay) ) then
                        local copy = table.Copy(overlay)
                        copy.time = cursor
                        copy.duration = duration
                        copy.fadeIn = copy.fadeIn or math.min(0.5, duration * 0.25)
                        copy.fadeOut = copy.fadeOut or math.min(0.5, duration * 0.25)
                        overlays[#overlays + 1] = copy
                    end
                end
            end

            cursor = cursor + duration
        end
    end

    local i = 1
    while ( i < #camera ) do
        local a = camera[i]
        local b = camera[i + 1]
        if ( a and b and a.time == b.time
             and a.pos == b.pos and a.ang == b.ang and a.fov == b.fov ) then
            table.remove(camera, i + 1)
        else
            i = i + 1
        end
    end

    self:SortTracks(cutscene)
    self:ComputeDuration(cutscene)

    return cutscene
end
