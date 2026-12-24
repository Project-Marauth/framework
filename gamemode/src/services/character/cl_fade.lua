--- Full-screen black fade layer. Painted straight to the screen from `GM:PostRenderVGUI` rather than living in the VGUI tree, so nothing can ever land on top of it: there is no z-order to lose, no `MoveToFront` to run every frame, no popup fighting it for the front, and no panel input to release. One layer is shared by everything that blacks the screen out (the main menu's `FadeOut`, the spawn picker's raise and lift), so a raise issued while a lift is running supersedes it outright instead of stacking a second sheet of black on the first.
---@class marauth.fade
---@field alpha number Current alpha of the black, 0-255.
---@field tween table|nil The tween in flight, or nil when the layer is idle.
marauth.fade = marauth.fade or {}
marauth.fade.alpha = marauth.fade.alpha or 0

--- Drops the tween in flight, leaving the black wherever it had reached. The dropped tween's callback never runs.
---@realm client
function marauth.fade:Stop()
    self.tween = nil
end

--- Snaps the black to an alpha outright, dropping any tween in flight.
---@realm client
---@param alpha number Target alpha, 0-255.
function marauth.fade:Set(alpha)
    self.tween = nil
    self.alpha = math.Clamp(alpha, 0, 255)
end

--- Tweens the black to an alpha, superseding whatever was in flight. Safe to call from inside another tween's callback: the layer owns a single tween slot and the finished tween is cleared before its callback runs, so chained steps never delete each other the way `Panel:AlphaTo` from inside `OnEnd` does.
---@realm client
---@param alpha number Target alpha, 0-255.
---@param duration number Seconds the tween takes.
---@param delay? number Seconds held at the current alpha before the tween starts.
---@param callback? fun() Called once the tween lands, or immediately when it is instant.
function marauth.fade:To(alpha, duration, delay, callback)
    alpha = math.Clamp(alpha, 0, 255)
    duration = math.max(duration or 0, 0)
    delay = math.max(delay or 0, 0)

    if ( duration <= 0 and delay <= 0 ) then
        self:Set(alpha)

        if ( isfunction(callback) ) then
            callback()
        end

        return
    end

    self.tween = {
        from = self.alpha,
        to = alpha,
        startTime = RealTime() + delay,
        duration = duration,
        callback = callback,
    }
end

--- The alpha the black currently sits at.
---@realm client
---@return number alpha Current alpha, 0-255.
function marauth.fade:GetAlpha()
    return self.alpha
end

--- The alpha the layer is heading for: the tween's target while one is in flight, otherwise where it already sits.
---@realm client
---@return number alpha Target alpha, 0-255.
function marauth.fade:GetTarget()
    return self.tween and self.tween.to or self.alpha
end

--- True while a tween is in flight, including during its delay.
---@realm client
---@return boolean bTweening
function marauth.fade:IsTweening()
    return self.tween != nil
end

--- True when the black is up or on its way up, false the moment something asks for it to lift. A lifting layer reads as no cover at all, because anything built behind one would be revealed mid-fade.
---@realm client
---@return boolean bCovered
function marauth.fade:IsCovering()
    return self:GetTarget() > 0
end

--- Advances the tween in flight and fires its callback once it lands. Driven from `Think` rather than from the render pass so callbacks that build UI are not running mid-frame.
---@realm client
function marauth.fade:Update()
    local tween = self.tween
    if ( !tween ) then return end

    local now = RealTime()
    if ( now < tween.startTime ) then return end

    local fraction = tween.duration > 0 and math.Clamp(( now - tween.startTime ) / tween.duration, 0, 1) or 1
    self.alpha = Lerp(fraction, tween.from, tween.to)

    if ( fraction < 1 ) then return end

    self.alpha = tween.to
    self.tween = nil

    if ( isfunction(tween.callback) ) then
        tween.callback()
    end
end

--- Paints the black over the whole screen. Called last in `GM:PostRenderVGUI` so it covers Derma and everything the framework itself draws in that pass.
---@realm client
function marauth.fade:Render()
    local alpha = math.Round(self.alpha)
    if ( alpha <= 0 ) then return end

    marauth.render().Rect(-1, -1, ScrW() + 2, ScrH() + 2):Color(0, 0, 0, math.min(alpha, 255)):Draw()
end

hook.Add("Think", "marauth.fade.Think", function()
    marauth.fade:Update()
end)
