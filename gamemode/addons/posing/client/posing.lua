--- Client placement session: a translucent, wireframed ghost of the player's own model follows the camera's aim, turns with the mouse wheel, reddens when the pose cannot fit, and is confirmed or cancelled with the mouse buttons. Also the client half of borrowed poses: a body whose model has none of a pose's sequences is held on its idle while a hidden puppet of the source model plays the pose, and every frame the puppet's bones are read back as rotations relative to their parents and laid onto the body from a `BuildBonePositions` callback. Only rotations carry over, plus the root's place in the pose, so the body keeps its own proportions and everything parented to it follows.
---@realm client

local POSING = marauth.posing

local GHOST_ALPHA = 0.45
local WIRE_ALPHA = 0.3
local VALID_TINT = { 1, 1, 1 }
local INVALID_TINT = { 1, 0.2, 0.2 }
local WIRE_VALID_TINT = { 0.8, 0.85, 0.9 }
local WIRE_INVALID_TINT = { 1, 0.3, 0.3 }
local HINT_TEXT = "posing.hint"
local HINT_HEIGHT_FRACTION = 0.9
local HEAD_BONE = "ValveBiped.Bip01_Head1"
local HIDDEN_SCALE = Vector(0, 0, 0)
local NORMAL_SCALE = Vector(1, 1, 1)

--- Returns the wireframe material, created on first use so it never binds before the material system is ready.
---@return IMaterial
function POSING:GetWireframeMaterial()
    if ( !self.wireframe ) then
        self.wireframe = Material("models/wireframe")
    end

    return self.wireframe
end

--- Builds a clientside copy of the local player's model in the candidate's held sequence, carrying over skin, bodygroups, submaterials and colour so the ghost reads as the player's own character. A borrowed pose holds the ghost on its idle and lays the source's bones over it, the same way as the posed body.
---@param client Player
---@param candidate table
---@param source? string Source model the pose is borrowed from.
---@return Entity|nil ghost
function POSING:CreateGhost(client, candidate, source)
    local ghost = ClientsideModel(client:GetModel(), RENDERGROUP_TRANSLUCENT)
    if ( !IsValid(ghost) ) then return end

    ghost:SetNoDraw(true)
    ghost:SetSkin(client:GetSkin())
    ghost:SetColor(client:GetColor())
    ghost:SetMaterial(client:GetMaterial())

    for _, bodygroup in ipairs(client:GetBodyGroups()) do
        ghost:SetBodygroup(bodygroup.id, client:GetBodygroup(bodygroup.id))
    end

    for i = 0, #client:GetMaterials() - 1 do
        local subMaterial = client:GetSubMaterial(i)
        if ( subMaterial != "" ) then
            ghost:SetSubMaterial(i, subMaterial)
        end
    end

    local sequence = self:LookupPoseSequence(ghost, source, candidate.sequence)
    ghost:ResetSequence(source and self:GetHostSequence(ghost) or sequence)
    ghost:SetPlaybackRate(0)
    ghost:SetCycle(0)
    ghost.posingSequence = sequence
    ghost.posingSource = source

    return ghost
end

--- Opens, or replaces, the placement session for a category variant.
---@realm client
---@param categoryID string
---@param index number
function POSING:StartPreview(categoryID, index)
    local client = marauth.client
    if ( !IsValid(client) ) then return end

    local variant, candidate, err, source = self:Resolve(client, categoryID, index)
    if ( !variant ) then
        client:Notify(err, MARAUTH_TYPE_ALERT)
        return
    end

    local previous = self.preview
    self:ClearPreview()

    local ghost = self:CreateGhost(client, candidate, source)
    if ( !IsValid(ghost) ) then return end

    self.preview = {
        category = categoryID,
        index = variant.index,
        candidate = candidate,
        ghost = ghost,
        model = client:GetModel(),
        yaw = previous and previous.yaw or math.NormalizeAngle(client:EyeAngles().y + 180),
        startedAt = CurTime(),
        bValid = false,
    }
end

--- Closes the placement session and removes the ghost.
---@realm client
function POSING:ClearPreview()
    local preview = self.preview
    self.preview = nil

    if ( preview and IsValid(preview.ghost) ) then
        preview.ghost:Remove()
    end
end

--- Whether a placement session is open.
---@realm client
---@return boolean
function POSING:IsPreviewing()
    return self.preview != nil
end

--- Whether the preview has to end because the player can no longer pose.
---@param client Player
---@param preview table
---@return boolean
local function shouldAbandon(client, preview)
    return !IsValid(client) or !client:Alive() or client:IsRagdolled() or client:InVehicle() or client:GetModel() != preview.model
end

--- Moves the ghost to wherever the camera is aiming and re-checks whether the pose fits there. Called from a render hook so the camera position is this frame's.
---@realm client
function POSING:UpdatePreview()
    local preview = self.preview
    if ( !preview ) then return end

    local client = marauth.client
    if ( shouldAbandon(client, preview) or !IsValid(preview.ghost) ) then
        self:ClearPreview()
        return
    end

    local viewOrigin = EyePos()
    local trace = util.TraceLine({
        start = viewOrigin,
        endpos = viewOrigin + EyeVector() * MARAUTH_POSING_TRACE_LENGTH,
        filter = { client, preview.ghost },
        mask = MASK_PLAYERSOLID,
    })

    local contact = trace.HitPos
    local bValid, reason = self:Validate(preview.candidate, contact, preview.yaw, { client, preview.ghost })

    preview.contact = contact
    preview.bValid = bValid
    preview.reason = reason

    local ghost = preview.ghost
    local sequence = ghost.posingSequence
    local source = ghost.posingSource
    local duration = self:GetPoseDuration(ghost, source, sequence)
    local elapsed = CurTime() - preview.startedAt
    local cycle = duration > 0 and ( self:IsPoseLooping(ghost, source, sequence) and ( elapsed / duration ) % 1 or math.Clamp(elapsed / duration, 0, 1) ) or 0

    ghost:SetPos(self:GetOrigin(preview.candidate, contact, preview.yaw))
    ghost:SetAngles(Angle(0, preview.yaw, 0))

    if ( source ) then
        self:SetBorrowedPose(ghost, self:SamplePuppet(source, sequence, cycle), preview.yaw)
        ghost:InvalidateBoneCache()
    else
        ghost:SetCycle(cycle)
    end
end

--- Applies a colour tint and blend, draws the ghost once, and restores both.
---@param ghost Entity
---@param tint table
---@param alpha number
local function drawTinted(ghost, tint, alpha)
    render.SetColorModulation(tint[1], tint[2], tint[3])
    render.SetBlend(alpha)
    ghost:DrawModel()
end

--- Draws a ghost body: a depth-only pass so the translucent body hides its own far side, the tinted translucent body, then a faint wireframe over it.
---@realm client
---@param ghost Entity Clientside model, already posed.
---@param bValid boolean False tints the ghost red.
function POSING:DrawGhost(ghost, bValid)
    render.OverrideColorWriteEnable(true, false)
    ghost:DrawModel()
    render.OverrideColorWriteEnable(false)

    drawTinted(ghost, bValid and VALID_TINT or INVALID_TINT, GHOST_ALPHA)

    render.MaterialOverride(self:GetWireframeMaterial())
    drawTinted(ghost, bValid and WIRE_VALID_TINT or WIRE_INVALID_TINT, WIRE_ALPHA)
    render.MaterialOverride()

    render.SetBlend(1)
    render.SetColorModulation(1, 1, 1)
end

--- Draws the placement preview's ghost.
---@realm client
function POSING:DrawPreview()
    local preview = self.preview
    if ( !preview or !IsValid(preview.ghost) or !preview.contact ) then return end

    self:DrawGhost(preview.ghost, preview.bValid)
end

--- Draws the control hint along the bottom of the screen.
---@realm client
function POSING:DrawHint()
    if ( !self.preview ) then return end

    local x = ScrW() * 0.5
    local y = ScrH() * HINT_HEIGHT_FRACTION

    draw.SimpleText(marauth.language:Get(HINT_TEXT), "marauth.posing.hint", x + 1, y + 1, ColorAlpha(MARAUTH_COLOR_BLACK, 200), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(marauth.language:Get(HINT_TEXT), "marauth.posing.hint", x, y, MARAUTH_COLOR_GRAY_LIGHT, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Turns the preview by one wheel notch.
---@realm client
---@param direction number 1 or -1.
function POSING:Rotate(direction)
    local preview = self.preview
    if ( !preview ) then return end

    preview.yaw = math.NormalizeAngle(preview.yaw + direction * MARAUTH_POSING_ROTATE_STEP)
end

--- Sends the current placement to the server. Placements that cannot fit or are out of reach are refused locally with the same reason the server would give, and the preview stays open either way until the server accepts.
---@realm client
function POSING:Confirm()
    local preview = self.preview
    if ( !preview or !preview.contact or preview.bPending ) then return end

    local client = marauth.client
    if ( !preview.bValid ) then
        client:Notify(preview.reason or "@posing.reason.fit", MARAUTH_TYPE_ALERT)
        return
    end

    local bReachable, reason = self:CanReach(client, preview.contact)
    if ( !bReachable ) then
        client:Notify(reason, MARAUTH_TYPE_ALERT)
        return
    end

    preview.bPending = true

    net.Start("marauth.posing.confirm")
        net.WriteString(preview.category)
        net.WriteUInt(preview.index, 16)
        net.WriteVector(preview.contact)
        net.WriteFloat(preview.yaw)
    net.SendToServer()
end

--- Handles the server's answer to a confirmation.
---@realm client
---@param bPlaced boolean
---@param reason? string
function POSING:OnConfirmResult(bPlaced, reason)
    local preview = self.preview
    if ( !preview ) then return end

    if ( bPlaced ) then
        self:ClearPreview()
        return
    end

    preview.bPending = false

    if ( isstring(reason) and reason != "" ) then
        marauth.client:Notify(reason, MARAUTH_TYPE_ALERT)
    end
end

--- Whether the local player's own body should be drawn from first person: while holding a pose, so looking down shows the seated legs and hands.
---@realm client
---@param client Player
---@return boolean
function POSING:ShouldShowFirstPersonBody(client)
    local bThirdPerson = marauth.thirdperson != nil and marauth.thirdperson:IsActive()
    return self:IsPosing(client) and !bThirdPerson
end

--- Hides the head while the body is drawn from inside it, and restores it once when that ends. While hidden the bone itself is checked, since the third-person head camera writes to it too.
---@realm client
---@param client Player
function POSING:UpdateFirstPersonHead(client)
    local bHide = self:ShouldShowFirstPersonBody(client)
    if ( !bHide and !self.bHeadHidden ) then return end

    local target = bHide and HIDDEN_SCALE or NORMAL_SCALE
    local bone = client:LookupBone(HEAD_BONE)
    if ( bone and client:GetManipulateBoneScale(bone) != target ) then
        client:ManipulateBoneScale(bone, target)
    end

    self.bHeadHidden = bHide
end

--- Whether the camera sits in the local player's head while they hold a pose: in first person, or through the third-person head camera.
---@realm client
---@param client Player
---@return boolean
function POSING:IsViewedFromHead(client)
    if ( !self:IsPosing(client) ) then return false end
    if ( marauth.thirdperson == nil or !marauth.thirdperson:IsActive() ) then return true end

    return marauth.thirdperson:GetMode() == "head"
end

--- Holds view angles inside what a neck allows in a pose, since the body does not turn with the view. Looking down is cut further the more the head is turned. While another pose is being placed the view can always drop to the default limit, so a player lying down can still aim at the floor.
---@realm client
---@param state table Pose state from `POSING:GetState`.
---@param angles Angle View angles to limit.
---@return Angle limited
function POSING:LimitLook(state, angles)
    local look = istable(state.look) and state.look or {}
    local side = look.side or MARAUTH_POSING_LOOK_SIDE
    local down = look.down or MARAUTH_POSING_LOOK_DOWN

    if ( self.preview ) then
        down = math.max(down, MARAUTH_POSING_LOOK_DOWN)
    end

    local center = state.yaw + ( look.yaw or 0 )
    local turn = math.Clamp(math.AngleDifference(angles.y, center), -side, side)
    local turned = side > 0 and math.abs(turn) / side or 0
    local lowest = Lerp(turned, down, math.min(down, MARAUTH_POSING_LOOK_DOWN_SIDE))
    local pitch = math.Clamp(math.NormalizeAngle(angles.p), -( look.up or MARAUTH_POSING_LOOK_UP ), lowest)

    return Angle(pitch, math.NormalizeAngle(center + turn), angles.r)
end

--- Gives a model preview copied from the local player its head back while the first-person head is hidden.
---@realm client
---@param preview Entity
---@param source Entity
function POSING:RestorePreviewHead(preview, source)
    if ( !self.bHeadHidden or source != marauth.client ) then return end

    local bone = preview:LookupBone(HEAD_BONE)
    if ( bone ) then
        preview:ManipulateBoneScale(bone, NORMAL_SCALE)
    end
end

--- Prints the active ghost's key bone positions in pose-local space, for authoring the `seat`, `eye` and `probes` of a new candidate.
---@realm client
function POSING:PrintGhostBones()
    local preview = self.preview
    if ( !preview or !IsValid(preview.ghost) ) then
        marauth.util:PrintWarning("Open a pose preview first.")
        return
    end

    local ghost = preview.ghost
    ghost:SetupBones()

    local bones = { "Pelvis", "Spine2", "Head1", "L_Calf", "R_Calf", "L_Foot", "R_Foot", "L_Hand", "R_Hand" }
    local origin = ghost:GetPos()
    local angles = ghost:GetAngles()

    marauth.util:Print(preview.candidate.sequence .. " on " .. ghost:GetModel())

    for i = 1, #bones do
        local bone = ghost:LookupBone("ValveBiped.Bip01_" .. bones[i])
        local matrix = bone and ghost:GetBoneMatrix(bone)
        if ( matrix ) then
            local localPosition = WorldToLocal(matrix:GetTranslation(), angle_zero, origin, angles)
            marauth.util:Print(string.format("    %s = Vector(%.0f, %.0f, %.0f)", bones[i], localPosition.x, localPosition.y, localPosition.z))
        end
    end
end

POSING.puppets = POSING.puppets or {}

-- Posing players further than this (units) from the camera keep their idle; the pose is not worth sampling at that range.
local MAX_RETARGET_DISTANCE = 3000

-- Bone name the engine gives a bone slot it could not resolve. Setting a matrix on one is an uncatchable error.
local INVALID_BONE = "__INVALIDBONE__"

--- Splits a bone matrix into a unit quaternion, a per-axis scale and a translation.
---@param matrix VMatrix
---@return table quaternion `{ x, y, z, w }`
---@return Vector scale
---@return Vector position
local function decompose(matrix)
    local ax, ay, az = matrix:GetField(1, 1), matrix:GetField(2, 1), matrix:GetField(3, 1)
    local bx, by, bz = matrix:GetField(1, 2), matrix:GetField(2, 2), matrix:GetField(3, 2)
    local cx, cy, cz = matrix:GetField(1, 3), matrix:GetField(2, 3), matrix:GetField(3, 3)

    local sx = math.sqrt(ax * ax + ay * ay + az * az)
    local sy = math.sqrt(bx * bx + by * by + bz * bz)
    local sz = math.sqrt(cx * cx + cy * cy + cz * cz)
    if ( sx < 1e-6 ) then sx = 1 end
    if ( sy < 1e-6 ) then sy = 1 end
    if ( sz < 1e-6 ) then sz = 1 end

    local r11, r21, r31 = ax / sx, ay / sx, az / sx
    local r12, r22, r32 = bx / sy, by / sy, bz / sy
    local r13, r23, r33 = cx / sz, cy / sz, cz / sz

    local trace = r11 + r22 + r33
    local x, y, z, w

    if ( trace > 0 ) then
        local s = math.sqrt(trace + 1) * 2
        w, x, y, z = 0.25 * s, ( r32 - r23 ) / s, ( r13 - r31 ) / s, ( r21 - r12 ) / s
    elseif ( r11 > r22 and r11 > r33 ) then
        local s = math.sqrt(1 + r11 - r22 - r33) * 2
        w, x, y, z = ( r32 - r23 ) / s, 0.25 * s, ( r12 + r21 ) / s, ( r13 + r31 ) / s
    elseif ( r22 > r33 ) then
        local s = math.sqrt(1 + r22 - r11 - r33) * 2
        w, x, y, z = ( r13 - r31 ) / s, ( r12 + r21 ) / s, 0.25 * s, ( r23 + r32 ) / s
    else
        local s = math.sqrt(1 + r33 - r11 - r22) * 2
        w, x, y, z = ( r21 - r12 ) / s, ( r13 + r31 ) / s, ( r23 + r32 ) / s, 0.25 * s
    end

    return { x, y, z, w }, Vector(sx, sy, sz), matrix:GetTranslation()
end

--- Builds a bone matrix from a unit quaternion, a per-axis scale and a translation.
---@param quaternion table `{ x, y, z, w }`
---@param scale Vector
---@param position Vector
---@return VMatrix matrix
local function compose(quaternion, scale, position)
    local x, y, z, w = quaternion[1], quaternion[2], quaternion[3], quaternion[4]
    local xx, yy, zz = x * x, y * y, z * z
    local xy, xz, yz = x * y, x * z, y * z
    local wx, wy, wz = w * x, w * y, w * z

    return Matrix({
        { ( 1 - 2 * ( yy + zz ) ) * scale.x, 2 * ( xy - wz ) * scale.y, 2 * ( xz + wy ) * scale.z, position.x },
        { 2 * ( xy + wz ) * scale.x, ( 1 - 2 * ( xx + zz ) ) * scale.y, 2 * ( yz - wx ) * scale.z, position.y },
        { 2 * ( xz - wy ) * scale.x, 2 * ( yz + wx ) * scale.y, ( 1 - 2 * ( xx + yy ) ) * scale.z, position.z },
        { 0, 0, 0, 1 },
    })
end

--- Returns the hidden puppet of a source model, created on first use at the world origin, facing along +X. Nil when the model cannot be loaded.
---@realm client
---@param model string
---@return Entity|nil puppet
function POSING:GetPuppet(model)
    local puppet = self.puppets[model]
    if ( IsValid(puppet) ) then return puppet end

    puppet = ClientsideModel(model, RENDERGROUP_OTHER)
    if ( !IsValid(puppet) ) then return nil end

    puppet:SetNoDraw(true)
    puppet:DrawShadow(false)
    puppet:SetPos(vector_origin)
    puppet:SetAngles(angle_zero)
    puppet:SetPlaybackRate(0)

    self.puppets[model] = puppet

    return puppet
end

--- Poses a source model's puppet at `cycle` of a sequence and reads every bone back relative to its parent, the root relative to the model's origin.
---@realm client
---@param model string Source model.
---@param sequence number Sequence index on the source model.
---@param cycle number 0 to 1.
---@return table|nil pose Bone name -> `{ rotation, position, bRoot }`, or nil when the puppet could not set up its bones.
function POSING:SamplePuppet(model, sequence, cycle)
    local puppet = self:GetPuppet(model)
    if ( !puppet ) then return nil end

    if ( puppet:GetSequence() != sequence ) then
        puppet:ResetSequence(sequence)
        puppet:SetPlaybackRate(0)
    end

    puppet:SetCycle(math.Clamp(cycle, 0, 1))
    puppet:InvalidateBoneCache()
    puppet:SetupBones()

    local pose = {}
    local worlds = {}

    for index = 0, puppet:GetBoneCount() - 1 do
        local world = puppet:GetBoneMatrix(index)
        if ( !world ) then continue end

        worlds[index] = world

        local parent = puppet:GetBoneParent(index)
        local parentWorld = parent and parent >= 0 and worlds[parent]
        local localMatrix = parentWorld and ( parentWorld:GetInverseTR() * world ) or world
        local rotation, _, position = decompose(localMatrix)

        pose[puppet:GetBoneName(index)] = {
            rotation = rotation,
            position = position,
            bRoot = !parentWorld,
        }
    end

    if ( next(pose) == nil ) then return nil end

    return pose
end

--- Gives an entity the bone callback that lays a borrowed pose onto it. Added once for the life of the entity; it returns at once while the entity has no borrowed pose.
---@realm client
---@param entity Entity
function POSING:EnsureRetargetCallback(entity)
    local entityTable = entity:GetTable()
    if ( entityTable.posingRetargetCallback ) then return end

    entityTable.posingRetargetCallback = entity:AddCallback("BuildBonePositions", function(target)
        POSING:ApplyBorrowedPose(target)
    end)
end

--- Stores the borrowed pose an entity shows on its next bone setup, or clears it.
---@realm client
---@param entity Entity
---@param pose table|nil Sampled pose from `:SamplePuppet`.
---@param yaw number|nil World yaw the pose faces.
function POSING:SetBorrowedPose(entity, pose, yaw)
    local entityTable = entity:GetTable()

    if ( !pose ) then
        entityTable.posingBorrowed = nil
        return
    end

    self:EnsureRetargetCallback(entity)
    entityTable.posingBorrowed = { pose = pose, yaw = yaw or 0 }
end

--- Lays a sampled pose onto an entity's freshly built bones. Bones are visited parents first: each one keeps its own offset and scale relative to its parent but takes the pose's rotation, then is rebuilt on its parent's new matrix, so the body keeps its proportions and bones the source does not have follow their parents. The root is put where the pose puts it, turned to the pose's yaw about the entity's origin.
---@realm client
---@param entity Entity
function POSING:ApplyBorrowedPose(entity)
    local borrowed = entity:GetTable().posingBorrowed
    if ( !borrowed ) then return end

    local pose = borrowed.pose
    local placement = Matrix()
    placement:SetTranslation(entity:GetPos())
    placement:SetAngles(Angle(0, borrowed.yaw, 0))

    local originals = {}
    local rebuilt = {}

    for index = 0, entity:GetBoneCount() - 1 do
        local name = entity:GetBoneName(index)
        local world = entity:GetBoneMatrix(index)
        if ( !world or name == INVALID_BONE ) then continue end

        originals[index] = world

        local target = pose[name]
        local parent = entity:GetBoneParent(index)
        local parentOld = parent and parent >= 0 and originals[parent]
        local parentNew = parentOld and rebuilt[parent]
        local result

        if ( target and target.bRoot ) then
            local _, scale = decompose(world)
            result = placement * compose(target.rotation, scale, target.position)
        elseif ( parentOld and parentNew ) then
            local parentInverse = parentOld:GetInverse() or parentOld:GetInverseTR()
            local localMatrix = parentInverse * world

            if ( target ) then
                local _, scale, position = decompose(localMatrix)
                localMatrix = compose(target.rotation, scale, position)
            end

            result = parentNew * localMatrix
        else
            result = world
        end

        rebuilt[index] = result

        if ( result != world ) then
            entity:SetBoneMatrix(index, result)
        end
    end
end

--- Samples the borrowed pose of every nearby player holding one, ahead of this frame's bone setup, and clears it from everyone else.
---@realm client
function POSING:SampleBorrowedPoses()
    local viewOrigin = EyePos()
    local maxDistance = MAX_RETARGET_DISTANCE * MAX_RETARGET_DISTANCE

    for _, client in player.Iterator() do
        local entityTable = client:GetTable()
        local sequence, cycle, yaw, source = self:ResolvePoseFrame(client)

        if ( !source or client:IsDormant() or client:GetPos():DistToSqr(viewOrigin) > maxDistance ) then
            if ( entityTable.posingBorrowed ) then
                self:SetBorrowedPose(client, nil)
            end

            continue
        end

        self:SetBorrowedPose(client, self:SamplePuppet(source, sequence, cycle), yaw)
    end
end

--- Removes every puppet, so a reload or shutdown never leaves one behind. The next borrowed pose builds a fresh one.
---@realm client
function POSING:RemovePuppets()
    for _, puppet in pairs(self.puppets) do
        if ( IsValid(puppet) ) then
            puppet:Remove()
        end
    end

    self.puppets = {}
    self.sourceSequences = {}
end

POSING:RemovePuppets()
