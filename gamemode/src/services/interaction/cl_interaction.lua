--- Pie-chart dial HUD shown while a server-side interaction timer runs. Listens for the `interaction.start` / `interaction.end` net pair (re-broadcast as the OnInteractionStart / OnInteractionEnd hooks) and animates a filled wedge above the crosshair. Replaces the legacy use-progress bar; any system that calls `marauth.interaction:Begin` server-side gets this dial for free. ESC-cancel lives in cl_hooks.lua's GM:OnPauseMenuShow, which sends `interaction.cancel` while this HUD :IsActive().
---@class marauth.interactionHUD
---@field id number|nil Id of the interaction being drawn, or nil while idle.
---@field duration number Total length of the active interaction in seconds; 0 for instant actions.
---@field startedAt number CurTime() the dial started drawing.
---@field fadeOutAt number|nil CurTime() the dial clears itself, set once the interaction ends.
---@field endReason string|nil MARAUTH_USE_CANCEL_REASON_* the interaction ended with, or nil while it runs.
---@field label string|nil Display text drawn beneath the dial.
---@field color Color Base dial colour supplied by the interaction.
marauth.interactionHUD = marauth.interactionHUD or {}

-- The dial lingers this long after the interaction ends so the final drain state holds for a beat (recoloured green on success, red on a cancel) rather than blinking out.
local FADE_DURATION = 0.25

-- The dial starts full and drains: an empty wedge opens at the top and widens clockwise as the action runs, so the remaining fill is the arc [drain front, top seam]. RNDX's arc shader fills [StartAngle, EndAngle] measured CCW from the +X axis and does NOT wrap past 360 (its range test is a plain start <= angle <= end after both are normalised into [0,360)). To keep the range non-wrapping we ride StartAngle along the drain front (0 -> SWEEP_MAX as frac grows) and pin EndAngle at the seam. rotate_point adds ROTATION to the pixel angle, so SWEEP_ROTATION shifts where the drain begins; +90 maps the seam onto the top of the dial (270 normalised).
local SWEEP_ROTATION = 90

-- The pinned top edge of the remaining fill, held just under a full turn so a brimming dial never hits StartAngle == EndAngle, which RNDX treats as "nothing to draw" and would blank the disc.
local SWEEP_MAX = 359.9

-- Opacity the dial holds at while the interaction runs; the fade-out eases from here to zero.
local DIAL_ALPHA = 100

--- Clears all dial state, returning the HUD to idle so nothing is drawn until the next interaction starts.
---@realm client
function marauth.interactionHUD:Reset()
    self.id = nil
    self.duration = 0
    self.startedAt = 0
    self.fadeOutAt = nil
    self.endReason = nil
    self.label = nil
    self.color = MARAUTH_COLOR_WHITE
end

marauth.interactionHUD:Reset()

--- Begins drawing the dial for a freshly started interaction, replacing whatever was on screen.
---@realm client
---@param data table The `interaction.start` payload (id, duration, label, r, g, b).
function marauth.interactionHUD:HandleStart(data)
    if ( !istable(data) ) then return end

    self.id = tonumber(data.id)
    self.duration = math.max(0, tonumber(data.duration) or 0)
    self.startedAt = CurTime()
    self.fadeOutAt = nil
    self.endReason = nil
    self.label = isstring(data.label) and data.label or nil
    self.color = Color(tonumber(data.r) or 255, tonumber(data.g) or 255, tonumber(data.b) or 255)
end

--- Starts the fade-out for the interaction that just ended, recolouring the dial by `reason`. Ignores the end of an interaction we're no longer showing (e.g. a stale "preempted" arriving after the next one already started).
---@realm client
---@param id number Id of the interaction that ended.
---@param reason string A MARAUTH_USE_CANCEL_REASON_* value.
function marauth.interactionHUD:HandleEnd(id, reason)
    if ( self.id == nil or tonumber(id) != self.id ) then return end

    self.endReason = reason
    self.fadeOutAt = CurTime() + FADE_DURATION
end

--- True while a dial is visible (in-progress or fading). cl_hooks.lua reads this to decide whether ESC should cancel the interaction instead of opening the pause menu.
---@realm client
---@return boolean bActive
function marauth.interactionHUD:IsActive()
    if ( self.fadeOutAt ) then return CurTime() < self.fadeOutAt end

    return self.id != nil
end

-- Draws the draining fill wedge plus its faint full-circle track, centred at (cx, cy). `frac` is the elapsed progress (0 = full, 1 = drained). `radius` is a pixel radius; RNDX's Circle() wants a diameter, hence radius * 2. A frac of 1 skips the wedge because the dial is fully drained.
local function DrawDial(cx, cy, radius, frac, col, alpha)
    local diameter = radius * 2

    marauth.render().Circle(cx, cy, diameter)
        :Color(ColorAlpha(MARAUTH_COLOR_BLACK, alpha))
        :Blur(alpha / 255)
        :Draw()

    marauth.render().Circle(cx, cy, diameter)
        :Color(ColorAlpha(MARAUTH_COLOR_BLACK, alpha))
        :Draw()

    if ( frac >= 1 ) then return end

    marauth.render().Circle(cx, cy, diameter)
        :Color(col)
        :Rotation(SWEEP_ROTATION)
        :StartAngle(math.min(360 * frac, SWEEP_MAX))
        :EndAngle(SWEEP_MAX)
        :Draw()
end

--- Draws the dial, countdown and label unless ShouldDrawInteractionHUD(id, label) returns false; expiry cleanup and cancellation remain active either way.
---@realm client
function marauth.interactionHUD:Paint()
    if ( !self.id ) then return end

    local now = CurTime()
    if ( self.fadeOutAt and now >= self.fadeOutAt ) then
        self:Reset()
        return
    end

    if ( hook.Run("ShouldDrawInteractionHUD", self.id, self.label) == false ) then return end

    local frac = 0
    if ( self.duration > 0 ) then
        frac = math.Clamp((now - self.startedAt) / self.duration, 0, 1)
    end

    local alpha = DIAL_ALPHA
    if ( self.fadeOutAt ) then
        alpha = math.floor(DIAL_ALPHA * math.Clamp((self.fadeOutAt - now) / FADE_DURATION, 0, 1))
    end

    local dialColor = self.color or MARAUTH_COLOR_WHITE
    local reason = self.endReason
    if ( reason == MARAUTH_USE_CANCEL_REASON_COMPLETE ) then
        dialColor = MARAUTH_COLOR_SUCCESS
    elseif ( reason == MARAUTH_USE_CANCEL_REASON_DAMAGED or reason == MARAUTH_USE_CANCEL_REASON_MOVED or reason == MARAUTH_USE_CANCEL_REASON_DIED ) then
        dialColor = MARAUTH_COLOR_ERROR
    end

    local radius = ScreenScale(16)
    local cx = ScrW() * 0.5
    local cy = ScrH() * 0.75

    DrawDial(cx, cy, radius, frac, dialColor, alpha)

    if ( self.duration > 0 ) then
        local remaining = math.max(0, self.duration * (1 - frac))
        local text = string.FormattedTime(remaining, "%02i:%02i:%02i")

        surface.SetFont("marauth.hud.interaction.timer")
        local textW, textH = surface.GetTextSize(text)
        marauth.render.Rect(cx - textW / 2, cy - textH / 2, textW, textH):Rad(textH):Color(ColorAlpha(MARAUTH_COLOR_BLACK, alpha / 2)):Flags(marauth.render.BLUR):Shadow(17, 12, 0, 0, true):Draw()

        draw.SimpleText(text, "marauth.hud.interaction.timer", cx, cy, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if ( self.label ) then
        draw.SimpleText(marauth.language:Translate(self.label), "marauth.hud.interaction", cx, cy + radius + ScreenScale(4), ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

-- Net receivers re-broadcast as hooks so other client code can observe interactions without re-parsing the payload.
net.Receive("marauth.interaction.start", function()
    local data = net.ReadTable()
    if ( !istable(data) ) then return end

    hook.Run("OnInteractionStart", data)
end)

net.Receive("marauth.interaction.end", function()
    local id = net.ReadDouble()
    local reason = net.ReadString()

    hook.Run("OnInteractionEnd", tonumber(id), isstring(reason) and reason or MARAUTH_USE_CANCEL_REASON_COMPLETE)
end)

hook.Add("OnInteractionStart", "marauth.interactionHUD.start", function(data)
    marauth.interactionHUD:HandleStart(data)
end)

hook.Add("OnInteractionEnd", "marauth.interactionHUD.end", function(id, reason)
    marauth.interactionHUD:HandleEnd(id, reason)
end)

-- Stays on the unshaded pass despite being screen-anchored HUD that would otherwise belong on `PostRenderShaded`. The dial's backdrop is an RNDX blur, and RNDX blurs by copying whatever render target is currently bound; inside the HUD surface target that copy returns the half-empty HUD rather than the world behind it, so the frosted disc comes back as a black one. Anything that reads the screen has to draw straight to the screen.
hook.Add("PostRenderVGUI", "marauth.interactionHUD.paint", function()
    marauth.interactionHUD:Paint()
end)
