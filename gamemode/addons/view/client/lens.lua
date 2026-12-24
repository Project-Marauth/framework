marauth.addon:Require("motion")

local motion = marauth.view.motion

marauth.view.lens = { sprint = 0, offset = 0 }

--- Advances the sprint push. The kick lives in a spring advanced with the rest of the impulses, so this only owns the half that is a state rather than an event.
---@realm client
---@param delta number Seconds since the last advance.
function marauth.view:AdvanceLens(delta)
    local body = self.body
    local lens = self.lens
    local target = 0

    if ( body.bSprinting and body.bMoving and body.bOnGround ) then
        target = MARAUTH_CONFIG_VIEW_FOV_SPRINT * body.sprintFraction * ( 1 - body.sights )
    end

    lens.sprint = motion.Approach(lens.sprint, target, MARAUTH_CONFIG_VIEW_FOV_SPRINT_RATE, delta)
end

--- Returns the degrees the whole layer wants added to the frame's field of view, clamped on the sum and scaled by the viewer's camera-motion preference so switching motion off switches this off with it.
---@realm client
---@return number offset
function marauth.view:GetFovOffset()
    if ( !marauth.option:Get("view.lens", true) ) then return 0 end

    local lens = self.lens
    local total = ( lens.sprint + self:SpringValue("fov") ) * ( 1 - self.body.sights )

    lens.offset = math.Clamp(total * self:GetStrength(), -MARAUTH_CONFIG_VIEW_FOV_LIMIT, MARAUTH_CONFIG_VIEW_FOV_LIMIT)

    return lens.offset
end

--- Returns the lens layer's state as one readable line, for the console report.
---@realm client
---@return string lens
function marauth.view:DescribeLens()
    if ( !marauth.option:Get("view.lens", true) ) then return "off by preference" end

    return string.format("sprint %+.2f  kick %+.2f  applied %+.2f", self.lens.sprint, self:SpringValue("fov"), self.lens.offset)
end
