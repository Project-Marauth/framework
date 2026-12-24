DEFINE_BASECLASS("DModelPanel")

-- Where the previewed model looks when its head is centred. Kept as a fixed world position rather than an entity-relative one because that is what this panel has always fed `SetEyeTarget`, and the framing of every existing preview is tuned against it.
local EYE_TARGET_BASE = Vector(64, 0, 68)

-- Settle rate of the head turn, as a fraction of the remaining swing closed per second. `LayoutEntity` runs once per rendered frame, so easing on FrameTime keeps the turn the same length whatever the framerate.
local HEAD_TURN_RATE = 8

-- The eyes run their own, faster ease so they arrive before the head does and re-centre before it too, which is the order a real glance happens in.
local EYE_TURN_RATE = 20

-- How far past the head the eyes aim, as a multiple of the head yaw. At 1.0 the eye target rotates exactly with the head and the eyes sit dead centre in their sockets for the whole turn, which reads as a mannequin swivelling. The surplus is what actually deflects the eyeballs, so the character looks at the thing rather than merely toward it.
local EYE_LEAD = 1.75

--- Model preview panel (`marauth.model`) with a head and eye turn, camera fitting, proxy colour overrides and the previewed player's cosmetic parts.
---@class marauth.model : DModelPanel
local PANEL = {}

--- Initialises the preview with no mouse input and a centred head.
---@realm client
function PANEL:Init()
    self:SetMouseInputEnabled(false)

    self.entAng = nil
    self.headYaw = 0
    self.headYawTarget = 0
    self.eyeYaw = 0
end

--- Applies the locked angles and, unless static, advances the animation and the head turn each frame.
---@realm client
---@param ent Entity The panel's backing preview entity.
function PANEL:LayoutEntity(ent)
    if ( self.entAng ) then
        ent:SetAngles(self.entAng)
    elseif ( self.bTurntable ) then
        self:ApproachTurn(ent)
    end

    if ( self.bStatic ) then return end

    self:RunAnimation()
    self:ApproachHeadTurn(ent)
end

--- Sets the yaw the previewed model's head eases toward, in degrees, positive being the character's own left. Callers set a destination and let the panel walk to it: the interpolation happens in `LayoutEntity`, so a caller flipping the destination mid-swing gets a continuous turn rather than a snap.
---@realm client
---@param yaw number Destination head yaw in degrees; 0 re-centres.
function PANEL:SetHeadYaw(yaw)
    self.headYawTarget = tonumber(yaw) or 0
end

--- Eases the head and the eyes toward the yaw set by `SetHeadYaw`. The head rides the `head_yaw` pose parameter; the eyes ride the eye target, swung `EYE_LEAD` times as far on a faster ease so they lead the head into the glance and hold a real deflection once it lands. Models outside the standard player animation set simply keep a still head: `SetPoseParameter` is a no-op when the parameter is missing, and the eyes still move. Both are re-applied every frame rather than only on change because `SetModel` rebuilds the backing entity, which starts unposed.
---@realm client
---@param ent Entity The panel's backing preview entity.
function PANEL:ApproachHeadTurn(ent)
    local target = self.headYawTarget or 0

    if ( self.headYaw != target ) then
        self.headYaw = Lerp(math.Clamp(FrameTime() * HEAD_TURN_RATE, 0, 1), self.headYaw, target)

        if ( math.abs(target - self.headYaw) < 0.05 ) then
            self.headYaw = target
        end

        ent:InvalidateBoneCache()
    end

    local eyeTargetYaw = target * EYE_LEAD
    if ( self.eyeYaw != eyeTargetYaw ) then
        self.eyeYaw = Lerp(math.Clamp(FrameTime() * EYE_TURN_RATE, 0, 1), self.eyeYaw, eyeTargetYaw)

        if ( math.abs(eyeTargetYaw - self.eyeYaw) < 0.05 ) then
            self.eyeYaw = eyeTargetYaw
        end
    end

    ent:SetPoseParameter("head_yaw", self.headYaw)

    local eyeTarget = EYE_TARGET_BASE
    if ( self.eyeYaw != 0 ) then
        local origin = ent:GetPos()
        local offset = EYE_TARGET_BASE - origin
        offset:Rotate(Angle(0, self.eyeYaw, 0))
        eyeTarget = origin + offset
    end

    ent:SetEyeTarget(eyeTarget)
end

-- Camera FOV used when framing a model to fit the panel. Low enough to read as telephoto, which flattens depth and keeps small props legible at icon scale; higher values introduce perspective distortion.
local FIT_FOV = 5

-- Padding multiplier applied to the computed camera distance so the model never touches the panel edges. 1.0 frames the bounding sphere exactly.
local FIT_DISTANCE_PADDING = 1.25

-- A slight 3/4 view looking down on the model from front-and-right. Reads better than a pure side view for weapons, props and most apparel without needing per-model camera data.
local FIT_VIEW_DIR = Vector(1, 0.75, 0.75):GetNormalized()

--- Frames the previewed model so its whole bounding box fits the panel at a fixed FOV. Without this, `DModelPanel` keeps its default origin-aligned camera, which leaves most prop models off-centre or partly cropped. Pass an item definition's `iconCamData` to use the author's tuned shot verbatim instead, which beats the generic bounding-sphere fit for awkward silhouettes like weapons and apparel; its fields are read defensively, so a partial table still produces a usable shot. No-op until a model has been set.
---@realm client
---@param camData? table Author-tuned camera as `{ pos = Vector, ang = Angle, fov = number }`; omit for the generic fit.
function PANEL:FitCamera(camData)
    if ( istable(camData) ) then
        self:SetFOV(tonumber(camData.fov) or FIT_FOV)

        if ( isvector(camData.pos) ) then self:SetCamPos(camData.pos) end
        if ( isangle(camData.ang) ) then self:SetLookAng(camData.ang) end

        return
    end

    local ent = self:GetEntity()
    if ( !IsValid(ent) ) then return end

    local mins, maxs = ent:GetRenderBounds()
    if ( !mins or !maxs ) then return end

    local size = maxs - mins
    local center = ( mins + maxs ) * 0.5
    local extent = math.max(size.x, size.y, size.z)
    if ( extent <= 0 ) then return end

    local distance = ( extent * 0.5 ) / math.tan(math.rad(FIT_FOV * 0.5)) * FIT_DISTANCE_PADDING

    self:SetFOV(FIT_FOV)
    self:SetCamPos(center + FIT_VIEW_DIR * distance)
    self:SetLookAt(center)
end

--- Stops the panel animating its entity: no sequence playback, no head turn. Item previews are still props, and skipping the per-frame animation and bone work is most of what a still preview costs beyond the draw itself.
---@realm client
---@param bStatic boolean
function PANEL:SetStatic(bStatic)
    self.bStatic = bStatic == true
end

--- Locks the previewed entity's world angles to a fixed value, used by the inventory slot to apply each item definition's `iconCamData.entAng` so item icons render at the intended orientation. Pass nil to release.
---@realm client
---@param ang Angle|nil Fixed world angles to lock onto, or nil to release the lock.
function PANEL:SetEntAng(ang)
    self.entAng = isangle(ang) and ang or nil
    if ( IsValid(self.Entity) and self.entAng ) then
        self.Entity:SetAngles(self.entAng)
    end
end

-- Degrees the turntable turns per pixel the cursor is dragged.
local TURN_PER_PIXEL = 0.45

-- World units the model rises or sinks per pixel of vertical drag, and the furthest it may travel either way, so a player can look at the feet or the face without losing the figure.
local LIFT_PER_PIXEL = 0.08
local LIFT_RANGE = 14

-- Damping rate the turntable eases toward the dragged yaw with, so a flick settles rather than stopping dead.
local TURN_DAMP = 10

--- Lets the player turn the previewed model by dragging across the panel, and raise or lower it a little by dragging up and down, which also enables mouse input on it. A turned model keeps its yaw and height until it is moved again or `ResetTurn` is called; a locked angle from `SetEntAng` takes precedence.
---@realm client
---@param bEnabled boolean
function PANEL:SetTurntable(bEnabled)
    self.bTurntable = bEnabled == true
    self.turnYaw = self.turnYaw or 0
    self.turnTarget = self.turnTarget or 0
    self.lift = self.lift or 0
    self.liftTarget = self.liftTarget or 0

    self:SetMouseInputEnabled(self.bTurntable)
    self:SetCursor(self.bTurntable and "sizeall" or "arrow")
end

--- Eases the turntable back to facing the camera at its natural height.
---@realm client
---@param bInstant? boolean Snap instead of easing.
function PANEL:ResetTurn(bInstant)
    self.turnTarget = 0
    self.liftTarget = 0

    if ( bInstant ) then
        self.turnYaw = 0
        self.lift = 0
    end
end

--- Shifts the previewed model sideways in world units, along the axis the camera sees as left and right, so a caller can slide a figure in and out of frame without touching its opacity. Only applies while the turntable drives the entity.
---@realm client
---@param offset number World units; positive moves the model away from the origin along +Y.
function PANEL:SetSlideOffset(offset)
    self.slideOffset = tonumber(offset) or 0
end

--- Starts a turntable drag.
---@realm client
---@param code number The mouse button pressed.
function PANEL:OnMousePressed(code)
    if ( !self.bTurntable or code != MOUSE_LEFT ) then return end

    self.dragX = gui.MouseX()
    self.dragY = gui.MouseY()
    self.dragYaw = self.turnTarget or 0
    self.dragLift = self.liftTarget or 0
    self:MouseCapture(true)
end

--- Ends a turntable drag.
---@realm client
function PANEL:OnMouseReleased()
    if ( !self.dragX ) then return end

    self.dragX = nil
    self:MouseCapture(false)
end

--- Follows a turntable drag and eases the entity's yaw and height toward it.
---@realm client
---@param ent Entity The panel's backing preview entity.
function PANEL:ApproachTurn(ent)
    if ( self.dragX ) then
        if ( !input.IsMouseDown(MOUSE_LEFT) ) then
            self:OnMouseReleased()
        else
            self.turnTarget = self.dragYaw + ( gui.MouseX() - self.dragX ) * TURN_PER_PIXEL
            self.liftTarget = math.Clamp(self.dragLift + ( self.dragY - gui.MouseY() ) * LIFT_PER_PIXEL, -LIFT_RANGE, LIFT_RANGE)
        end
    end

    self.turnYaw = marauth.kit.Damp(self.turnYaw or 0, self.turnTarget or 0, TURN_DAMP)
    self.lift = marauth.kit.Damp(self.lift or 0, self.liftTarget or 0, TURN_DAMP)

    ent:SetAngles(Angle(0, self.turnYaw, 0))
    ent:SetPos(Vector(0, self.slideOffset or 0, self.lift))
end

--- Sets the previewed model. The optional `sequence` argument selects a specific animation by name (e.g. `"Idle_Unarmed"`); when omitted the panel falls back to ACT_IDLE / `idle_all_01`.
---@realm client
---@param model string Model path to preview.
---@param skin? number Skin index to apply.
---@param bodygroups? table|string Bodygroup map keyed by index, or a packed bodygroups string.
---@param sequence? string Animation sequence name to play, falling back to ACT_IDLE / `idle_all_01`.
function PANEL:SetModel(model, skin, bodygroups, sequence)
    self:ClearPreviewParts()
    self.previewPlayer = nil

    if ( IsValid(self.Entity) ) then
        self.Entity:Remove()
        self.Entity = nil
    end

    if ( !ClientsideModel ) then return end

    self.Entity = ClientsideModel(model, RENDERGROUP_OTHER)
    if ( !IsValid(self.Entity) ) then return end

    if ( skin ) then
        self.Entity:SetSkin(skin)
    end

    if ( bodygroups ) then
        if ( istable(bodygroups) ) then
            for i, v in pairs(bodygroups) do
                self.Entity:SetBodygroup(i, v)
            end
        else
            self.Entity:SetBodyGroups(bodygroups)
        end
    end

    self.Entity:SetNoDraw(true)
    self.Entity:SetIK(false)

    local iSeq = -1
    if ( isstring(sequence) and sequence != "" ) then
        iSeq = self.Entity:LookupSequence(sequence)
    end

    if ( iSeq <= 0 ) then
        iSeq = self.Entity:SelectWeightedSequence(ACT_IDLE)
    end

    if ( iSeq <= 0 ) then
        iSeq = self.Entity:LookupSequence("idle_all_01")
    end

    if ( iSeq > 0 ) then
        self.Entity:SetSequence(iSeq)
    else
        marauth.util:PrintDebug(string.format("[MODEL] No valid sequence found for model '%s' (tried '%s', ACT_IDLE, 'idle_all_01')", model, sequence or "<none>"))
    end

    self:SetProxyColors(self.proxyColors)
end

--- Overrides the material-proxy colours used while rendering the preview, as `proxyName -> Color|Vector`. This is how a picker shows an unsaved hair or clothing colour: the live player's colours arrive as a replicated SyncVar, which a preview has no business writing to. Pass nil to drop the override and fall back to whatever the previewed entity resolves on its own. Survives `SetModel`, which replaces the backing entity.
---@realm client
---@param colors table|nil Map of proxy name to colour, or nil to clear.
function PANEL:SetProxyColors(colors)
    self.proxyColors = colors

    if ( !IsValid(self.Entity) ) then return end

    if ( !istable(colors) ) then
        self.Entity.marauthProxyColors = nil
        return
    end

    local resolved = {}
    for proxy, value in pairs(colors) do
        local vector = marauth.appearance:ToProxyVector(value)
        if ( vector ) then
            resolved[proxy] = vector
        end
    end

    self.Entity.marauthProxyColors = resolved
end

--- Copies every bone manipulation from a source entity onto the previewed model. Called by `SetPlayer` because the preview is a fresh `ClientsideModel` and starts unposed: manipulations set on the player entity (server-side ones network on their own) would otherwise show in the world but not on the paper doll. Bone ids line up because `SetPlayer` previews the same model; the count is clamped anyway so a mismatch can't index past either skeleton. Runs `PostModelPanelCopyBones(panel, preview, source)` afterwards, so a system that shapes the source for its own view (a hidden first-person head) can undo that on the preview.
---@realm client
---@param source Entity Entity whose bone manipulations should be mirrored.
function PANEL:CopyBoneManipulations(source)
    if ( !IsValid(self.Entity) or !IsValid(source) ) then return end
    if ( !source:HasBoneManipulations() ) then return end

    local count = math.min(self.Entity:GetBoneCount() or 0, source:GetBoneCount() or 0)
    for i = 0, count - 1 do
        self.Entity:ManipulateBoneScale(i, source:GetManipulateBoneScale(i))
        self.Entity:ManipulateBoneAngles(i, source:GetManipulateBoneAngles(i))
        self.Entity:ManipulateBonePosition(i, source:GetManipulateBonePosition(i))
    end

    hook.Run("PostModelPanelCopyBones", self, self.Entity, source)
end

--- Previews any entity's look by copying its model, skin, bodygroups, flexes, hair / clothing tints and bone manipulations. The preview is not bound to a live player, so cosmetic parts a player wears are not drawn; a corpse or a downed body is previewed through this, exactly as it lies in the world.
---@realm client
---@param entity Entity Entity whose appearance should be mirrored into the preview.
---@param sequence? string Animation sequence to play, see `SetModel`.
function PANEL:MirrorEntity(entity, sequence)
    local bodygroups = {}
    for i = 0, entity:GetNumBodyGroups() - 1 do
        bodygroups[i] = entity:GetBodygroup(i)
    end

    self:SetProxyColors(marauth.appearance:GetProxyColors(entity))

    self:SetModel(entity:GetModel(), entity:GetSkin(), bodygroups, sequence)

    if ( IsValid(self.Entity) ) then
        self.Entity:SetFlexScale(entity:GetFlexScale())

        for i = 0, math.min(entity:GetFlexNum(), self.Entity:GetFlexNum()) - 1 do
            self.Entity:SetFlexWeight(i, entity:GetFlexWeight(i))
        end
    end

    self:CopyBoneManipulations(entity)
end

--- Previews a player through `MirrorEntity`, using the player's class preview animation when one is defined, and binds the preview to them so their cosmetic parts are drawn too.
---@realm client
---@param client Player Player whose appearance should be mirrored into the preview.
function PANEL:SetPlayer(client)
    local character = client:GetCharacter()
    local classIndex = character and character:GetClass() or 0
    local class = marauth.class:GetByIndex(classIndex)

    self:MirrorEntity(client, class and class.previewAnim)
    self.previewPlayer = client
end

--- Removes cosmetic models owned by this preview.
---@realm client
function PANEL:ClearPreviewParts()
    for _, entry in pairs(self.previewParts or {}) do
        if ( IsValid(entry.entity) ) then
            entry.entity:Remove()
        end
    end

    self.previewParts = nil
end

--- Creates a cosmetic model owned and drawn exclusively by this preview.
---@realm client
---@param ent Entity Preview carrying the attachment target.
---@param part table Registered cosmetic declaration.
---@return table|nil entry Preview model and resolved target.
function PANEL:CreatePreviewPart(ent, part)
    local target = marauth.pac:ResolveTarget(ent, part.bone)
    if ( !target ) then return nil end

    local entity = ClientsideModel(part.model, RENDERGROUP_OTHER)
    if ( !IsValid(entity) ) then return nil end

    entity:SetNoDraw(true)
    marauth.pac:SizePart(entity, part, ent:GetModel())
    entity:SetSkin(part.skin)

    return {
        entity = entity,
        target = target,
        part = part,
    }
end

--- Draws the player's current cosmetic parts against the preview's animated bones within the panel's camera and clipping rectangle.
---@realm client
---@param ent Entity Preview entity whose model has just been drawn.
function PANEL:PostDrawModel(ent)
    if ( self.materialOverride ) then render.MaterialOverride() end

    self:DrawPreviewParts(ent)
    render.SetLocalModelLights()
end

--- Draws the player's current cosmetic parts against the preview's animated bones.
---@realm client
---@param ent Entity Preview entity whose model has just been drawn.
function PANEL:DrawPreviewParts(ent)
    local client = self.previewPlayer
    local cosmetics = marauth.pac
    if ( !IsValid(client) or !cosmetics or !cosmetics:IsEnabled() or !marauth.option:Get("pac.enabled", true) ) then
        self:ClearPreviewParts()
        return
    end

    local desired = client:GetPacParts() or {}
    self.previewParts = self.previewParts or {}

    for partID, entry in pairs(self.previewParts) do
        if ( !desired[partID] or cosmetics:Get(partID) != entry.part or !IsValid(entry.entity) ) then
            if ( IsValid(entry.entity) ) then
                entry.entity:Remove()
            end

            self.previewParts[partID] = nil
        end
    end

    for partID in pairs(desired) do
        local part = cosmetics:Get(partID)
        if ( !part ) then continue end

        local entry = self.previewParts[partID]
        if ( !entry ) then
            entry = self:CreatePreviewPart(ent, part)
            self.previewParts[partID] = entry
        end

        if ( entry and cosmetics:PlaceFallback(ent, entry, part) ) then
            local red, green, blue = render.GetColorModulation()
            local blend = render.GetBlend()
            local color = part.color or color_white

            render.SetColorModulation(red * color.r / 255, green * color.g / 255, blue * color.b / 255)
            render.SetBlend(blend * part.alpha)
            entry.entity:SetupBones()
            entry.entity:DrawModel()
            render.SetColorModulation(red, green, blue)
            render.SetBlend(blend)
        end
    end
end

-- Point lights every preview is lit by, taken from the sandbox icon editor's character lighting: a cool key from the left, a faint warm rim from the right and a white fill from the front. Point lights drive phong highlights, so the front fill runs at under a third of the editor's strength and `PREVIEW_LIGHT_BOX` makes up the brightness without adding shine. The panel's own light box is replaced while they are bound, so `SetDirectionalLight` has no effect; `SetAmbientLight` still applies.
local PREVIEW_LIGHTS = {
    {
        type = MATERIAL_LIGHT_POINT,
        pos = Vector(-100, -50, 72),
        color = Vector(0.3, 0.6, 1) * 0.3
    },
    {
        type = MATERIAL_LIGHT_POINT,
        pos = Vector(0, 100, 72),
        color = Vector(1, 0.6, 0.3) * 0.1
    },
    {
        type = MATERIAL_LIGHT_POINT,
        pos = Vector(100, 24, 72),
        color = Vector(1, 1, 1) * 0.3
    }
}

-- Diffuse-only light box under the point lights, as red, green and blue from 0 to 1 per side. It carries the brightness taken off the front fill, since the light box lights the model without a specular highlight.
local PREVIEW_LIGHT_BOX = {
    [BOX_FRONT] = {0.65, 0.65, 0.65},
    [BOX_TOP] = {0.15, 0.15, 0.15},
}

--- Replaces the panel's light box with the soft preview box, binds the preview point lights and binds the editor cubemap, so the preview reads the same wherever the player stands.
---@realm client
---@return boolean bDraw Always true, so the model is drawn.
function PANEL:PreDrawModel()
    for i = 0, 5 do
        local side = PREVIEW_LIGHT_BOX[i]
        if ( side ) then
            render.SetModelLighting(i, side[1], side[2], side[3])
        else
            render.SetModelLighting(i, 0, 0, 0)
        end
    end

    render.SetLocalModelLights(PREVIEW_LIGHTS)
    render.BindLocalCubemap("editor/cubemap")

    if ( self.materialOverride ) then render.MaterialOverride(self.materialOverride) end

    return true
end

--- Draws the previewed model in another material, such as an item whose look depends on its row. Pass nil to draw the model's own materials again. Survives `SetModel`.
---@realm client
---@param material? IMaterial
function PANEL:SetMaterialOverride(material)
    self.materialOverride = material
end

--- Releases the preview's cosmetic models and its base model.
---@realm client
function PANEL:OnRemove()
    self:ClearPreviewParts()
    BaseClass.OnRemove(self)
end

vgui.Register("marauth.model", PANEL, "DModelPanel")
