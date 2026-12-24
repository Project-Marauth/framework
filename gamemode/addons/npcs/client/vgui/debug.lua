--- Developer HUD and in-world overlays for the generic NPC system. Registers a debug HUD section listing the registered count, the local player's crosshair NPC, and the closest live entity. The 3D pass draws a wireframe marker at every registered spawn position; the 2D pass labels each one with its id, type, and resolved name.

if ( !CLIENT ) then return end

---@class marauth.npc.debug
--- Client-side developer overlays and debug HUD section for the NPC system.
marauth.npc.debug = marauth.npc.debug or {}

local DEBUG = marauth.npc.debug

DEBUG.MARKER_RADIUS       = 12
DEBUG.MARKER_HEIGHT       = 72
DEBUG.LABEL_OFFSET        = Vector(0, 0, 80)
DEBUG.PROXIMITY_RANGE     = 1024
DEBUG.PROXIMITY_RANGE_SQR = DEBUG.PROXIMITY_RANGE * DEBUG.PROXIMITY_RANGE

--- Returns the `marauth_npc` entity the player is currently looking at, or nil.
---@realm client
---@param client Player The local player whose eye trace to use.
---@return Entity|nil npc The NPC entity under the crosshair, or nil if none.
local function getCrosshairNpc(client)
    local trace = client:GetEyeTrace()
    local ent = trace.Entity
    if ( !IsValid(ent) ) then return nil end
    if ( ent:GetClass() != "marauth_npc" ) then return nil end

    return ent
end

--- Finds the registered NPC record closest to the player and its squared distance.
---@realm client
---@param client Player The local player to measure distances from.
---@return table|nil nearest The closest NPC record, or nil if none are registered.
---@return number|nil distSqr The squared distance to that record, or nil if none.
local function getNearestRecord(client)
    local origin = client:GetPos()
    local nearest, nearestDist

    local records = marauth.npc:GetAll()
    for i = 1, #records do
        local record = records[i]
        if ( !record or !isvector(record.pos) ) then continue end

        local dist = origin:DistToSqr(record.pos)
        if ( !nearestDist or dist < nearestDist ) then
            nearest, nearestDist = record, dist
        end
    end

    return nearest, nearestDist
end

--- Formats a vector as a rounded "x  y  z" string, or "<none>" if not a vector.
---@realm client
---@param vec Vector The position to format.
---@return string text The formatted coordinate string.
local function formatPoint(vec)
    if ( !isvector(vec) ) then return "<none>" end

    return string.format("%.0f  %.0f  %.0f", vec.x, vec.y, vec.z)
end

--- Draws a wireframe box, sphere, and forward line marker at a record's spawn position.
---@realm client
---@param record table The NPC record whose `pos`/`ang` to render.
---@param color Color The color to draw the marker with.
local function drawMarker(record, color)
    local pos = record.pos
    if ( !isvector(pos) ) then return end

    local mins = Vector(-DEBUG.MARKER_RADIUS, -DEBUG.MARKER_RADIUS, 0)
    local maxs = Vector(DEBUG.MARKER_RADIUS, DEBUG.MARKER_RADIUS, DEBUG.MARKER_HEIGHT)
    render.DrawWireframeBox(pos, record.ang or angle_zero, mins, maxs, color, true)

    render.SetColorMaterial()
    render.DrawSphere(pos, 3, 12, 12, color)

    local forward = ( record.ang or angle_zero ):Forward()
    render.DrawLine(pos, pos + forward * 32, color, true)
end

--- Draws the id, type/name, and coordinate labels above a record's spawn position.
---@realm client
---@param record table The NPC record to label.
---@param color Color The color used for the id line.
local function drawLabel(record, color)
    local pos = record.pos
    if ( !isvector(pos) ) then return end

    local screen = (pos + DEBUG.LABEL_OFFSET):ToScreen()
    if ( !screen.visible ) then return end

    local typeId = record.type or "?"
    local displayName = marauth.language:Translate(marauth.npc:GetDisplayName(record))

    draw.SimpleText(tostring(record.id or "?"), "DermaDefaultBold", screen.x, screen.y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText("[" .. typeId .. "]  " .. displayName, "DermaDefault", screen.x, screen.y + 14, MARAUTH_COLOR_WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(formatPoint(pos), "DermaDefault", screen.x, screen.y + 28, MARAUTH_COLOR_WHITE_60 or MARAUTH_COLOR_WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

marauth.debug:RegisterSection("npc", {
    title  = "NPC",
    order  = 40,
    anchor = "bottom",
    rows   = function(section)
        local client = marauth.client
        if ( !IsValid(client) ) then return {} end

        local crosshair = getCrosshairNpc(client)
        local crosshairRecord = IsValid(crosshair) and crosshair:GetRecord() or nil
        local nearest, nearestDist = getNearestRecord(client)

        return {
            { marauth.language:Get("npcs.debug.registered"), tostring(#marauth.npc.order) },
            { marauth.language:Get("npcs.debug.types"),      tostring(#marauth.npc.typeOrder) },
            { marauth.language:Get("npcs.debug.crosshair"),  crosshairRecord and ( tostring(crosshairRecord.id or "?") .. " [" .. ( crosshairRecord.type or "?" ) .. "]" ) or "<none>" },
            { marauth.language:Get("npcs.debug.nearest"),    nearest and ( tostring(nearest.id or "?") .. "  d=" .. string.format("%.0f", math.sqrt(nearestDist or 0)) ) or "<none>" },
            { marauth.language:Get("npcs.debug.userange"),   tostring(math.sqrt(marauth.npc.USE_RANGE_SQR)) .. "u" },
        }
    end,
})

hook.Add("PostDrawTranslucentRenderables", "marauth.npc.debug", function(_, skybox)
    if ( skybox or !marauth.util:GetDeveloperMode() ) then return end

    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local origin = client:GetPos()

    cam.IgnoreZ(true)

    local records = marauth.npc:GetAll()
    for i = 1, #records do
        local record = records[i]
        if ( !record or !isvector(record.pos) ) then continue end

        local color = marauth.npc:GetDisplayColor(record)
        drawMarker(record, color)
    end

    cam.IgnoreZ(false)

    cam.Start2D()

        for i = 1, #records do
            local record = records[i]
            if ( !record or !isvector(record.pos) ) then continue end
            if ( origin:DistToSqr(record.pos) > DEBUG.PROXIMITY_RANGE_SQR ) then continue end

            local color = marauth.npc:GetDisplayColor(record)
            drawLabel(record, color)
        end

    cam.End2D()
end)
