--[[
    marauth.nameplate
    Global look-at nameplate. Resolves draw data per-entity via the
    `GM:GetEntityNameplate` hook chain (with an `ENTITY:GetNameplate`
    method / `ENTITY.Nameplate` static-table fallback on the entity), caches a single active target, and
    lerps alpha + color so the plate fades and recolors smoothly when
    the local player switches between entities.
]]

---@class marauth.nameplate
--- Global look-at nameplate. Resolves draw data per-entity, caches a single active target, and lerps alpha and color so the plate fades and recolors smoothly when the local player switches between entities.
marauth.nameplate = marauth.nameplate or {}

MARAUTH_NAMEPLATE_FADE_SPEED = 6
MARAUTH_NAMEPLATE_TRACE_DISTANCE = 192

-- Cached nameplate state. Survives autorefresh via the `or` guard so live tweaks don't reset the active fade.
MARAUTH_NAMEPLATE_CACHE = {
    entity = NULL,
    name = nil,
    subtitle = nil,
    icon = nil,
    color = Color(255, 255, 255, 255),
    targetColor = Color(255, 255, 255, 255),
    subtitleColor = Color(255, 255, 255, 255),
    targetSubtitleColor = Color(255, 255, 255, 255),
    offset = vector_origin,
    position = nil,
    alpha = 0,
}

--- Returns the dataset of an aim candidate's nameplate, or nil when it has none to draw.
---@realm client
---@param entity Entity
---@return table|nil
local function resolveNameplate(entity)
    local data = marauth.nameplate:Resolve(entity)
    if ( istable(data) and isstring(data.name) ) then return data end
end

--- Returns the entity with a nameplate the local player is looking at, if any, and its dataset. Small entities are caught inside their padded aim bounds through `marauth.util:GetAimedEntity`, so the plate names the item the entity menu would open. Nothing is returned while the player has the camera tool out, so a photograph carries no plate, or while a `ShouldDrawNameplates` listener answers false, as one does for a player whose screen shows something other than their own eyes: the trace runs from their body, and a plate for whatever that happens to face would hang in a picture taken from somewhere else.
---@realm client
---@return Entity # The aimed entity (may be invalid).
---@return table|nil # Its nameplate dataset.
function marauth.nameplate:GetTargetEntity()
    local client = marauth.client
    if ( !IsValid(client) ) then return NULL end
    if ( marauth.spawn:IsOpen() or client:IsUsingCamera() ) then return NULL end
    if ( hook.Run("ShouldDrawNameplates") == false ) then return NULL end
    if ( marauth.nearDeath:IsDown(client) or marauth.nearDeath:IsDeceased(client) ) then return NULL end

    local entity, data = marauth.util:GetAimedEntity(client, MARAUTH_NAMEPLATE_TRACE_DISTANCE, resolveNameplate)

    return entity or NULL, data
end

--- Resolves the nameplate dataset for an entity. Walks the `GetEntityNameplate` hook chain first so the framework / addons can override behavior, then falls back to a dynamic `ENT:GetNameplate` method, and finally to a declarative `ENT.Nameplate` table so a SENT can self-describe with either a method (per-look logic) or a plain static field, without touching the hook. Field reads are used instead of `entity:GetNameplate(...)` so a missing override returns nil instead of crashing.
---@realm client
---@param entity Entity Target entity.
---@return table|nil # Dataset table or nil to suppress drawing.
function marauth.nameplate:Resolve(entity)
    if ( !IsValid(entity) ) then return nil end

    local menu = marauth.entityMenu and marauth.entityMenu.panel
    if ( IsValid(menu) and menu.target == entity ) then return nil end

    local data = hook.Run("GetEntityNameplate", entity)
    if ( istable(data) ) then return data end

    local override = entity.GetNameplate
    if ( isfunction(override) ) then
        return override(entity, marauth.client)
    end

    local static = entity.Nameplate
    if ( istable(static) ) then
        return static
    end

    return nil
end

--- Anchors non-character labels above visible model bounds, including pitched and rolled entities.
---@realm client
---@param entity Entity
---@param clearance? number
---@return Vector position
function marauth.nameplate:GetBoundsPosition(entity, clearance)
    local minimum, maximum = entity:GetRenderBounds()
    local halfSize = (maximum - minimum) * 0.5
    local position = entity:LocalToWorld((minimum + maximum) * 0.5)
    local angles = entity:GetAngles()

    position.z = position.z + math.abs(angles:Forward().z) * halfSize.x
        + math.abs(angles:Right().z) * halfSize.y
        + math.abs(angles:Up().z) * halfSize.z + (clearance or 8)

    return position
end

local function copyColor(dst, src)
    dst.r, dst.g, dst.b, dst.a = src.r, src.g, src.b, src.a or 255
end

local function lerpColor(dst, tgt, t)
    dst.r = Lerp(t, dst.r, tgt.r)
    dst.g = Lerp(t, dst.g, tgt.g)
    dst.b = Lerp(t, dst.b, tgt.b)
    dst.a = Lerp(t, dst.a, tgt.a or 255)
end

local function applyDataset(cache, entity, data)
    cache.entity = entity
    cache.name = marauth.language:Translate(data.name)
    cache.subtitle = marauth.language:Translate(data.subtitle)
    cache.icon = marauth.ui:GetMaterial(data.icon)
    cache.offset = data.offset or vector_origin
    cache.position = data.position
    cache.targetColor = data.color or MARAUTH_COLOR_WHITE
    cache.targetSubtitleColor = data.subtitleColor or MARAUTH_COLOR_WHITE
end

--- Seconds between aim lookups. The lookup traces and asks every nameplate hook, while the fade and colour still ease every frame, so a slow machine no longer pays for a fresh trace on each frame.
local AIM_INTERVAL = 0.1

local aimEntity, aimData = NULL, nil
local nextAim = 0

--- Returns the aimed entity and its dataset, looked up again at most every `AIM_INTERVAL` seconds, or at once when the remembered entity is gone.
---@realm client
---@return Entity # The aimed entity (may be invalid).
---@return table|nil # Its nameplate dataset.
local function getAimTarget()
    local now = RealTime()
    if ( now >= nextAim or ( aimData != nil and !IsValid(aimEntity) ) ) then
        nextAim = now + AIM_INTERVAL
        aimEntity, aimData = marauth.nameplate:GetTargetEntity()
    end

    return aimEntity, aimData
end

--- Updates the cached nameplate state. Called every Think tick.
---@realm client
function marauth.nameplate:Update()
    local cache = MARAUTH_NAMEPLATE_CACHE
    local frameSpeed = FrameTime() * MARAUTH_NAMEPLATE_FADE_SPEED

    local target, data = getAimTarget()
    local bHas = istable(data) and isstring(data.name)
    local bSame = bHas and target == cache.entity

    if ( bSame ) then
        applyDataset(cache, target, data)
        cache.alpha = math.Approach(cache.alpha, 1, frameSpeed)
    elseif ( bHas and cache.alpha <= 0.01 ) then
        applyDataset(cache, target, data)
        copyColor(cache.color, cache.targetColor)
        copyColor(cache.subtitleColor, cache.targetSubtitleColor)
        cache.alpha = math.Approach(cache.alpha, 1, frameSpeed)
    else
        cache.alpha = math.Approach(cache.alpha, 0, frameSpeed)
    end

    local t = math.min(frameSpeed, 1)
    lerpColor(cache.color, cache.targetColor, t)
    lerpColor(cache.subtitleColor, cache.targetSubtitleColor, t)
end

--- Projects an entity-local offset (`x` = forward, `y` = right, `z` = up) onto a world-space anchor using the supplied angles, so dataset offsets rotate with the entity instead of being interpreted as world axes.
---@realm client
---@param anchor Vector World-space base position.
---@param angles Angle Reference orientation (entity or bone angles).
---@param offset Vector|nil Local-space offset.
---@return Vector # World-space position with the offset applied.
local function applyLocalOffset(anchor, angles, offset)
    if ( !offset or ( offset.x == 0 and offset.y == 0 and offset.z == 0 ) ) then
        return anchor
    end

    return anchor
        + angles:Forward() * offset.x
        + angles:Right() * offset.y
        + angles:Up() * offset.z
end

--- Resolves the world-space draw position for the cached entity. Prefers an explicit `position` from the dataset; otherwise stacks the entity's head bone (or OBB top) with the configured offset projected through the entity's local axes so the plate tracks orientation.
---@realm client
---@param entity Entity Target entity (assumed valid).
---@return Vector # World-space draw position.
function marauth.nameplate:GetDrawPosition(entity)
    local cache = MARAUTH_NAMEPLATE_CACHE
    if ( cache.position ) then return cache.position end

    local offset = cache.offset
    local angles = entity:GetAngles()

    local head = entity:LookupBone("ValveBiped.Bip01_Head1")
    if ( head ) then
        local matrix = entity:GetBoneMatrix(head)
        if ( matrix ) then
            return applyLocalOffset(matrix:GetTranslation(), angles, offset)
        end
    end

    local mins, maxs = entity:OBBMins(), entity:OBBMaxs()
    local top = entity:LocalToWorld(Vector((mins.x + maxs.x) / 2, (mins.y + maxs.y) / 2, maxs.z))

    return applyLocalOffset(top, angles, offset)
end

--- Renders the cached nameplate in 3D2D. Called from the world-render hook.
---@realm client
function marauth.nameplate:Draw()
    local cache = MARAUTH_NAMEPLATE_CACHE
    if ( cache.alpha <= 0 ) then return end
    if ( !IsValid(cache.entity) ) then return end
    if ( !cache.name ) then return end

    local entity = cache.entity
    local position = self:GetDrawPosition(entity)
    local angle = Angle(0, EyeAngles().y, 0)

    angle:RotateAroundAxis(angle:Forward(), 90)
    angle:RotateAroundAxis(angle:Right(), 90)

    local fade = cache.alpha
    local fadeAlpha = 255 * fade
    local iconSize = ScreenScale(24)
    local pad = ScreenScale(8)
    local cur, sub = cache.color, cache.subtitleColor

    cam.IgnoreZ(true)
    cam.Start3D2D(position, angle, 0.0625)
        local x, y = ScreenScale(32), 0

        if ( cache.icon ) then
            marauth.render.Draw(0, x, y, iconSize, iconSize, ColorAlpha(MARAUTH_COLOR_BLACK, fadeAlpha * 0.4))
            marauth.render.DrawMaterial(0, x + pad / 2, y + pad / 2, iconSize - pad, iconSize - pad, ColorAlpha(MARAUTH_COLOR_WHITE, fadeAlpha), cache.icon)
            marauth.render.DrawOutlined(0, x, y, iconSize, iconSize, ColorAlpha(MARAUTH_COLOR_WHITE, fadeAlpha * 0.6), 2)
            marauth.render.DrawOutlined(0, x, y, iconSize, iconSize, ColorAlpha(MARAUTH_COLOR_BLACK, fadeAlpha * 0.4), 2)

            x = x + iconSize + ScreenScale(4)
        end

        y = y + iconSize / 2

        draw.SimpleText(cache.name, "marauth.nameplate.name", x, y, Color(cur.r, cur.g, cur.b, fadeAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)

        if ( cache.subtitle ) then
            draw.SimpleText(cache.subtitle, "marauth.nameplate.faction", x, y, Color(sub.r, sub.g, sub.b, fadeAlpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        end

    cam.End3D2D()
    cam.IgnoreZ(false)
end

hook.Add("Think", "marauth.nameplate.Update", function()
    if ( !IsValid(marauth.client) ) then return end

    marauth.nameplate:Update()
end)

hook.Add("PostDrawTranslucentRenderables", "marauth.nameplate.Draw", function(bDepth, bSky, bSky3D)
    if ( bSky or bSky3D ) then return end
    if ( !IsValid(marauth.client) ) then return end

    marauth.nameplate:Draw()
end)
