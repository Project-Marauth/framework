--- Developer overlay for `marauth.sound`. Registers a HUD section that summarizes active spots plus a world overlay that draws each spot's radii, the listener trace, and the live volume. Gated on `developer 1` (via `marauth.util:GetDeveloperMode`) so it never shows up in production play.

if ( !CLIENT ) then return end

local INNER_COLOR  = Color(80,  220, 120, 200)
local OUTER_COLOR  = Color(255, 200,  80, 180)
local TRACE_OPEN   = Color(80,  220, 120, 220)
local TRACE_BLOCK  = Color(255,  90,  90, 220)
local LABEL_COLOR  = Color(255, 255, 255, 230)
local LABEL_OFFSET = Vector(0, 0, 16)

local function isOverlayVisible()
    if ( !marauth.util:GetDeveloperMode() ) then return false end

    return marauth.option:Get("debug.sound", true) and true or false
end

-- ---------------------------------------------------------------------------
-- HUD section
-- ---------------------------------------------------------------------------

local function findClosestState()
    local listener = marauth.client
    if ( !IsValid(listener) ) then return nil, nil end

    local origin = listener:EyePos()
    local closest, closestDist

    for _, state in pairs(marauth.sound.states or {}) do
        local dist = origin:Distance(marauth.sound:GetSpotPos(state.spec))
        if ( !closestDist or dist < closestDist ) then
            closest     = state
            closestDist = dist
        end
    end

    return closest, closestDist
end

marauth.debug:RegisterSection("sound", {
    title  = "Sound",
    order  = 30,
    anchor = "top",
    rows   = function()
        local rows = {}

        local total          = 0
        local active         = 0
        local triggeredTotal = 0
        local triggeredOn    = 0
        for _, state in pairs(marauth.sound.states or {}) do
            total = total + 1

            if ( state.bReady and IsValid(state.channel) ) then
                active = active + 1
            end

            if ( state.spec.bTriggered ) then
                triggeredTotal = triggeredTotal + 1

                if ( state.bActive ) then
                    triggeredOn = triggeredOn + 1
                end
            end
        end

        local scripts = 0
        for _ in pairs(marauth.sound.scripts or {}) do
            scripts = scripts + 1
        end

        rows[#rows + 1] = { "enabled",   marauth.option:Get("sound.enabled", true) and "yes" or "no" }
        rows[#rows + 1] = { "volume",    string.format("%.2f", tonumber(marauth.option:Get("sound.volume", 1)) or 1) }
        rows[#rows + 1] = { "spots",     tostring(total) }
        rows[#rows + 1] = { "channels",  tostring(active) }
        rows[#rows + 1] = { "triggered", triggeredOn .. " / " .. triggeredTotal }
        rows[#rows + 1] = { "scripts",   tostring(scripts) }

        local closest, dist = findClosestState()
        if ( closest ) then
            local spec = closest.spec
            rows[#rows + 1] = { "closest",  spec.id }
            rows[#rows + 1] = { "  source", spec.source }
            rows[#rows + 1] = { "  path",   spec.path }
            rows[#rows + 1] = { "  dist",   string.format("%.0f / %.0f", dist or 0, spec.radius) }
            rows[#rows + 1] = { "  volume", string.format("%.2f -> %.2f", closest.current or 0, closest.target or 0) }
        end

        return rows
    end,
})

-- ---------------------------------------------------------------------------
-- World overlay
-- ---------------------------------------------------------------------------

local traceProbe = { mask = MASK_SOLID_BRUSHONLY }

local function isOccluded(listenerPos, pos)
    traceProbe.start  = listenerPos
    traceProbe.endpos = pos
    local fwd = util.TraceLine(traceProbe)

    return fwd.Hit and fwd.Fraction < 1 and fwd.HitPos != pos
end

local function paintWorld()
    if ( !isOverlayVisible() ) then return end

    local listener = marauth.client
    if ( !IsValid(listener) ) then return end

    local origin = listener:EyePos()

    render.SetColorMaterial()

    for _, state in pairs(marauth.sound.states or {}) do
        local spec = state.spec
        local pos  = marauth.sound:GetSpotPos(spec)

        render.DrawWireframeSphere(pos, spec.innerRadius, 12, 12, INNER_COLOR, true)
        render.DrawWireframeSphere(pos, spec.radius,      16, 16, OUTER_COLOR, true)

        local color = isOccluded(origin, pos) and TRACE_BLOCK or TRACE_OPEN
        render.DrawLine(origin, pos, color, true)
    end
end

local function paintLabels()
    if ( !isOverlayVisible() ) then return end

    local listener = marauth.client
    if ( !IsValid(listener) ) then return end

    cam.Start2D()

    for _, state in pairs(marauth.sound.states or {}) do
        local spec = state.spec
        local screen = (marauth.sound:GetSpotPos(spec) + LABEL_OFFSET):ToScreen()
        if ( screen.visible ) then
            local label = string.format("%s\nvol %.2f / %.2f", spec.id, state.current or 0, state.target or 0)
            draw.DrawText(label, "DermaDefault", screen.x, screen.y, LABEL_COLOR, TEXT_ALIGN_CENTER)
        end
    end

    cam.End2D()
end

hook.Add("PostDrawTranslucentRenderables", "marauth.sound.DebugWorld", paintWorld)
hook.Add("HUDPaint", "marauth.sound.DebugLabels", paintLabels)
