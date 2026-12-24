--- Client half of the staff player physgun: the beam to the held player, the outline around them, and the guard that stops the scroll wheel switching weapons mid-hold.
---
--- The engine physgun is still firing while a player is held, only at nothing, so its own beam is hidden and this one drawn in its place.
---@realm client

local physgun = marauth.admin.physgun

local BEAM_MATERIAL = Material("sprites/physbeama")
local BEAM_SEGMENTS = 16
local BEAM_WIDTH    = 4
local BEAM_SCROLL   = 2

-- Outline blur and strength handed to `halo.Add`.
local OUTLINE_BLUR   = 2
local OUTLINE_PASSES = 2

--- Whether the local player should see a hold. The holder always does; anyone else needs the holder in view and, for an observer, the right to see observers at all.
---@realm client
---@param client Player The holder.
---@return boolean bVisible
function physgun:IsHoldVisible(client)
    if ( client == marauth.client ) then return true end
    if ( client:IsDormant() ) then return false end

    local observer = marauth.admin.observer
    if ( istable(observer) and observer:IsObserving(client) and !observer:CanSeeObservers(marauth.client) ) then return false end

    return true
end

--- The holder's physgun colour, as the engine physgun would draw it.
---@realm client
---@param client Player
---@return Color color
function physgun:GetHoldColor(client)
    local color = client:GetWeaponColor()

    return Color(math.Clamp(color.x * 255, 0, 255), math.Clamp(color.y * 255, 0, 255), math.Clamp(color.z * 255, 0, 255))
end

--- Where the beam leaves the gun: the view model muzzle in first person, the world model muzzle otherwise, the eyes as a last resort.
---@realm client
---@param client Player
---@return Vector position
function physgun:GetMuzzle(client)
    if ( client == marauth.client and !client:ShouldDrawLocalPlayer() ) then
        local viewModel = client:GetViewModel()
        local attachment = IsValid(viewModel) and viewModel:GetAttachment(viewModel:LookupAttachment("muzzle"))

        if ( attachment ) then return attachment.Pos end
    end

    local weapon = client:GetActiveWeapon()
    if ( IsValid(weapon) ) then
        local index = weapon:LookupAttachment("muzzle")
        local attachment = index > 0 and weapon:GetAttachment(index)

        if ( attachment ) then return attachment.Pos end
    end

    return client:GetShootPos()
end

--- Draws one curved beam from a holder to the spot they grabbed, bowing along their aim the way the physgun's own beam does.
---@realm client
---@param client Player The holder.
---@param target Player The held player.
---@param point Vector Grabbed spot relative to the target's origin.
function physgun:DrawBeam(client, target, point)
    local start = self:GetMuzzle(client)
    local finish = target:GetPos() + point
    local control = start + client:GetAimVector() * (start:Distance(finish) * 0.5)
    local color = self:GetHoldColor(client)
    local scroll = CurTime() * BEAM_SCROLL

    render.SetMaterial(BEAM_MATERIAL)
    render.StartBeam(BEAM_SEGMENTS + 1)

    for i = 0, BEAM_SEGMENTS do
        local fraction = i / BEAM_SEGMENTS

        render.AddBeam(math.QuadraticBezier(fraction, start, control, finish), BEAM_WIDTH, fraction - scroll, color)
    end

    render.EndBeam()
end

--- Draws every visible hold's beam.
---@realm client
function physgun:DrawBeams()
    for _, client in player.Iterator() do
        local target, point = self:GetHeld(client)
        if ( !target or !self:IsHoldVisible(client) ) then continue end

        self:DrawBeam(client, target, point)
    end
end

--- Outlines every visible held player in the holder's physgun colour. The holder's own target is outlined through walls, since it may be behind one.
---@realm client
function physgun:DrawOutlines()
    for _, client in player.Iterator() do
        local target = self:GetHeld(client)
        if ( !target or target:IsDormant() or !self:IsHoldVisible(client) ) then continue end

        halo.Add({ target }, self:GetHoldColor(client), OUTLINE_BLUR, OUTLINE_BLUR, OUTLINE_PASSES, true, client == marauth.client)
    end
end

hook.Add("DrawPhysgunBeam", "marauth.admin.physgun.beam", function(client)
    if ( physgun:GetHeld(client) ) then return false end
end)

hook.Add("PostDrawTranslucentRenderables", "marauth.admin.physgun.beam", function(bDepth, bSkybox)
    if ( bSkybox ) then return end

    physgun:DrawBeams()
end)

hook.Add("PreDrawHalos", "marauth.admin.physgun.outline", function()
    physgun:DrawOutlines()
end)

-- The scroll wheel reels the held player in and out on the server, so its weapon-switch binds are swallowed for as long as the hold lasts.
hook.Add("PlayerBindPress", "marauth.admin.physgun.wheel", function(client, bind)
    if ( !physgun:GetHeld(client) ) then return end

    if ( string.find(bind, "invnext", 1, true) or string.find(bind, "invprev", 1, true) ) then return true end
end)
