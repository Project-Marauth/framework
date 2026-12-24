---@class marauth.admin.esp
--- Admin ESP: the world overlay drawn while observing. Built as a provider registry rather than one draw function, so a schema can add its own layer without touching the renderer, and so each layer gets its own settings toggle for free.
---@field providers table<string, table> Registered providers keyed by id.
---@realm shared
marauth.admin = marauth.admin or {}
marauth.admin.esp = marauth.admin.esp or {}
marauth.admin.esp.providers = marauth.admin.esp.providers or {}

-- Beyond this an entry is not drawn at all. Beyond the label distance it draws as a marker with no text, because text is what actually costs: the same split the NPC debug overlay already uses.
MARAUTH_ESP_MAX_DISTANCE   = 8192
MARAUTH_ESP_LABEL_DISTANCE = 1024

-- Fraction of the range at which fading begins. Below this an entry is fully opaque; the curve is the one the voice indicator uses, which reads better than fading linearly from zero.
MARAUTH_ESP_FADE_START = 0.6

--- Registers an ESP layer, and its settings toggle with it.
---@realm shared
---@param id string Unique layer id, e.g. `"players"`.
---@param def table Fields: `name` (display), `description`, `order` (draw order), `color` (default accent), `bDefaultOff` (start disabled), `Collect(self, out, origin)` (required; push `{ pos, label, sublabel, color, entity }` entries into `out`; called four times a second, not every frame), `bLivePositions` (entries follow their `entity` every frame instead of staying where they were collected), `GetPosition(self, entry, entity)` (optional with `bLivePositions`; where a live entry is drawn, `WorldSpaceCenter` otherwise), `Draw(self, entry, screen, fade, bLabel)` (optional; overrides the shared renderer and takes the same arguments it does).
---@return boolean bSuccess
function marauth.admin.esp:RegisterProvider(id, def)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("marauth.admin.esp:RegisterProvider - provider id must be a non-empty string")
        return false
    end

    if ( !istable(def) or !isfunction(def.Collect) ) then
        marauth.util:PrintError("marauth.admin.esp:RegisterProvider - provider \"" .. id .. "\" needs a Collect function")
        return false
    end

    def.id = id
    def.name = isstring(def.name) and def.name or id
    def.description = isstring(def.description) and def.description or ""
    def.order = tonumber(def.order) or 100
    def.option = "esp." .. id
    def.color = IsColor(def.color) and def.color or MARAUTH_COLOR_WHITE

    self.providers[id] = def
    self.sortedProviders = nil

    if ( CLIENT ) then
        marauth.option:Add(def.option, "boolean", def.bDefaultOff != true, {
            networked = false,
            privilege = MARAUTH_PRIV_ESP,
            category = "@admin.shared.category.observer",
            name = marauth.language:Pack("admin.shared.esp.option", def.name),
        })
    end

    return true
end

--- Every registered provider as an array in draw order.
---@realm shared
---@return table providers
function marauth.admin.esp:GetProviders()
    if ( self.sortedProviders ) then return self.sortedProviders end

    local providers = {}

    for _, def in pairs(self.providers) do
        providers[#providers + 1] = def
    end

    table.sort(providers, function(a, b)
        if ( a.order != b.order ) then return a.order < b.order end

        return a.id < b.id
    end)

    self.sortedProviders = providers

    return providers
end

if ( !CLIENT ) then return end

-- Written over on every projection, so testing which side of the camera a point is on allocates nothing.
local projectDelta = Vector()

--- Projects a world position to the screen, rejecting anything behind the camera. `Vector:ToScreen` does not merely report `visible = false` for points behind the viewer - it returns coordinates that are numerically valid and completely wrong, which is how ESP overlays end up mirrored across the screen.
---@realm client
---@param position Vector
---@param origin Vector Camera position.
---@param forward Vector Camera forward vector.
---@return table|nil screen `{ x, y }`, or nil when the point is behind the camera or off screen.
function marauth.admin.esp:Project(position, origin, forward)
    projectDelta:Set(position)
    projectDelta:Sub(origin)
    if ( forward:Dot(projectDelta) <= 0 ) then return nil end

    local screen = position:ToScreen()
    if ( !screen.visible ) then return nil end

    return screen
end

--- Distance fade over the last stretch of a range, returning nil past it so callers can `continue` on one test. Extracted here because three separate places in the framework had already rolled their own falloff and this is the best of them.
---@realm client
---@param distance number Distance to the entry.
---@param range number Range at which it disappears entirely.
---@return number|nil fade `0..1`, or nil when out of range.
function marauth.admin.esp:GetFade(distance, range)
    if ( range <= 0 or distance > range ) then return nil end

    local fadeStart = range * MARAUTH_ESP_FADE_START
    if ( distance <= fadeStart ) then return 1 end

    local fade = 1 - ( ( distance - fadeStart ) / ( range - fadeStart ) )

    return fade > 0.01 and fade or nil
end

--- Whether the local player should be seeing the overlay at all: observing, and holding the ESP privilege.
---@realm client
---@return boolean bActive
function marauth.admin.esp:IsActive()
    local client = marauth.client
    if ( !IsValid(client) ) then return false end
    if ( !client:HasPrivilege(MARAUTH_PRIV_ESP) ) then return false end

    local observer = marauth.admin.observer
    if ( !istable(observer) or !isfunction(observer.IsObserving) ) then return false end

    return observer:IsObserving(client)
end
