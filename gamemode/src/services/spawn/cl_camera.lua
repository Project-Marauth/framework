--- Selection camera. Frames the spawn point the player is currently considering, with a stand-in of their own character standing on it, and stands the other camera owners down for the duration through the veto hooks they already expose.
---@realm client

-- Framing offsets for the selection shot. The sway is a slow sine rather than a full orbit because an orbit sweeps the lens through walls in the tight interiors these zones sit in.
local CAMERA_DISTANCE = 96
local CAMERA_HEIGHT = 62
local CAMERA_PITCH = 6
local CAMERA_SWAY_ARC = 7
local CAMERA_SWAY_RATE = 0.04
local CAMERA_FOV = 48
local CAMERA_CLEARANCE = 8

-- How many yaws are sampled when framing a spawn point. Sampling beats a fixed angle because an authored spawn point is as likely to have its back to open ground as to a wall, and a shot into a wall tells the player nothing about where they are going.
local FRAMING_SAMPLES = 12

local TRACE_MINS = Vector(-6, -6, -6)
local TRACE_MAXS = Vector(6, 6, 6)

--- True while the spawn picker owns the camera. Derived from the live overlay rather than the armed flag alone: `Panel:Remove` defers the actual deletion, so the `OnRemove` that clears the flag can land a frame late, land on an overlay that has already been replaced, or not land at all. A camera that outlives its menu leaves the player stuck in a third-person shot with no way out, so the overlay's existence is the authority and the flag only says whether it was ever armed.
---@realm client
---@return boolean bOpen
function marauth.spawn:IsOpen()
    return self.bOpen == true and IsValid(marauth.ui.spawn)
end

--- Traces out from a spawn point in a ring and returns the yaw with the most room behind it, so the shot looks into the space rather than into the nearest wall. Deterministic for a given point and cached per zone by `SetPreview`, so a zone is framed identically every time it is looked at.
---@realm client
---@param target Vector Eye-height position above the spawn point.
---@return number yaw Camera yaw with the greatest clearance.
local function resolveFramingYaw(target)
    local bestYaw = 0
    local bestClearance = -1

    for i = 0, FRAMING_SAMPLES - 1 do
        local yaw = i * ( 360 / FRAMING_SAMPLES )
        local wanted = target - Angle(CAMERA_PITCH, yaw, 0):Forward() * CAMERA_DISTANCE

        local trace = util.TraceHull({
            start = target,
            endpos = wanted,
            mins = TRACE_MINS,
            maxs = TRACE_MAXS,
            mask = MASK_SOLID_BRUSHONLY
        })

        if ( trace.Fraction > bestClearance ) then
            bestClearance = trace.Fraction
            bestYaw = yaw
        end

        if ( trace.Fraction >= 1 ) then break end
    end

    return bestYaw
end

--- Builds the stand-in shown standing on the previewed spawn point: a clientside copy of the player's own character, because the whole point is that nobody is moved until they commit.
---@realm client
---@return Entity|nil model The stand-in, or nil when the local player has no model to copy.
function marauth.spawn:EnsurePreviewModel()
    if ( IsValid(self.previewModel) ) then return self.previewModel end

    local client = marauth.client
    if ( !IsValid(client) ) then return nil end

    local model = ClientsideModel(client:GetModel(), RENDERGROUP_OPAQUE)
    if ( !IsValid(model) ) then return nil end

    model:SetSkin(client:GetSkin())

    for i = 0, model:GetNumBodyGroups() - 1 do
        model:SetBodygroup(i, client:GetBodygroup(i))
    end

    model.marauthProxyColors = marauth.appearance:GetProxyColors(client)

    local sequence = model:LookupSequence("idle_all_01")
    if ( sequence <= 0 ) then sequence = model:LookupSequence("idle_subtle") end
    if ( sequence <= 0 ) then sequence = model:SelectWeightedSequence(ACT_IDLE) end

    if ( sequence > 0 ) then
        model:ResetSequence(sequence)
        model:SetCycle(0)
        model:SetPlaybackRate(1)
    end

    model:SetIK(false)

    self.previewModel = model

    return model
end

--- Frames a spawn point and stands the character on it. Sticky by design: moving the cursor off a row leaves its preview up rather than snapping back, so sweeping down the column reads as a tour of the postings instead of a flicker.
---@realm client
---@param position Vector The exact point the server will place the player at if this zone is picked.
---@param label string Zone label, used to key the cached framing.
function marauth.spawn:SetPreview(position, label)
    if ( !isvector(position) ) then return end

    self.previewPos = position
    self.framing = self.framing or {}

    local yaw = self.framing[label]
    if ( !yaw ) then
        yaw = resolveFramingYaw(position + Vector(0, 0, CAMERA_HEIGHT))
        self.framing[label] = yaw
    end

    self.baseYaw = yaw
    self.cameraStart = RealTime()

    local model = self:EnsurePreviewModel()
    if ( !IsValid(model) ) then return end

    model:SetPos(position)
    model:SetAngles(Angle(0, yaw + 180, 0))
end

--- Takes the camera. Called from the overlay's `SetPayload`, before the black lifts, so the reveal lands on the framed shot rather than a frame of first person.
---@realm client
function marauth.spawn:ArmCamera()
    self.bOpen = true
    self.cameraStart = RealTime()
    self.framing = {}
    self.previewPos = nil
    self.baseYaw = marauth.client:EyeAngles().y + 180
end

--- Hands the camera back and drops the stand-in. Called from the overlay's `OnRemove`, so it runs however the overlay went away.
---@realm client
function marauth.spawn:ReleaseCamera()
    self.bOpen = false
    self.previewPos = nil
    self.framing = nil

    if ( IsValid(self.previewModel) ) then
        self.previewModel:Remove()
    end

    self.previewModel = nil
end

--- Builds the framed view: a fixed offset behind and above whatever is being previewed, swaying slowly, pulled in by a hull trace so a tight room shortens the shot instead of putting the lens through a wall.
---@realm client
---@param client Player The local player.
---@param origin Vector The default view origin.
---@param angles Angle The default view angles.
---@param fov number The default field of view.
---@return table|nil view The overridden view, or nil when no picker is open.
function marauth.spawn:CalcView(client, origin, angles, fov)
    if ( !self:IsOpen() ) then return end
    if ( !IsValid(client) ) then return end

    local bPreviewing = isvector(self.previewPos)
    local base = bPreviewing and self.previewPos or client:GetPos()

    local yaw = ( self.baseYaw or angles.y ) + math.sin(( RealTime() - ( self.cameraStart or 0 ) ) * CAMERA_SWAY_RATE * math.pi * 2) * CAMERA_SWAY_ARC
    local viewAngles = Angle(CAMERA_PITCH, yaw, 0)

    local target = base + Vector(0, 0, CAMERA_HEIGHT)
    local wanted = target - viewAngles:Forward() * CAMERA_DISTANCE

    local trace = util.TraceHull({
        start = target,
        endpos = wanted,
        mins = TRACE_MINS,
        maxs = TRACE_MAXS,
        filter = client,
        mask = MASK_SOLID_BRUSHONLY
    })

    return {
        origin = trace.Hit and ( trace.HitPos + trace.HitNormal * CAMERA_CLEARANCE ) or wanted,
        angles = viewAngles,
        fov = CAMERA_FOV,
        drawviewer = !bPreviewing
    }
end

hook.Add("CalcView", "marauth.spawn.camera", function(client, origin, angles, fov)
    return marauth.spawn:CalcView(client, origin, angles, fov)
end)

-- Idles the stand-in. Held on a single frame it reads as a mannequin dropped on the spot rather than somebody standing there waiting to be posted.
hook.Add("Think", "marauth.spawn.previewAnim", function()
    if ( !marauth.spawn:IsOpen() ) then return end

    local model = marauth.spawn.previewModel
    if ( !IsValid(model) ) then return end

    model:FrameAdvance(FrameTime())
end)

hook.Add("ShouldDrawLocalPlayer", "marauth.spawn.drawPlayer", function()
    if ( marauth.spawn:IsOpen() and !isvector(marauth.spawn.previewPos) ) then return true end
end)

-- The view and third-person addons each own the first-person camera through their own gates. Vetoing through the hooks they already publish keeps this service from reaching into either addon.
hook.Add("ShouldHeadbob", "marauth.spawn.releaseHeadbob", function()
    if ( marauth.spawn:IsOpen() ) then return false end
end)

hook.Add("ShouldDrawThirdPerson", "marauth.spawn.releaseThirdperson", function()
    if ( marauth.spawn:IsOpen() ) then return false end
end)
