--- The creator's live mannequin (`marauth.create.preview`). One `marauth.model` owned by the creator root and never rebuilt between steps: stepping forward moves the camera and the panel's own rect rather than tearing the model down, which is both cheaper and reads as a camera move instead of a page swap.
---@class marauth.create.preview : Panel
---@field model Panel The backing `marauth.model`.
---@realm client

-- Named camera setups a step may ask for. `rect` is the fraction of the preview's own area the model occupies, so a step that wants the mannequin in the left column and one that wants it centred are the same mechanism.
local FRAMINGS = {
    body     = { rect = { 0, 0, 0.34, 1 }, pos = Vector(62, -22, 60), look = Vector(0, 0, 58), fov = 20, yaw = 0 },
    head     = { rect = { 0, 0, 0.34, 1 }, pos = Vector(34, -12, 68), look = Vector(0, 0, 67), fov = 15, yaw = 0 },
    portrait = { rect = { 0, 0, 0.34, 1 }, pos = Vector(46, -14, 64), look = Vector(0, 0, 60), fov = 22, yaw = -8 },
    hero     = { rect = { 0, 0, 1, 1 },    pos = Vector(150, -24, 56), look = Vector(0, 0, 44), fov = 30, yaw = 0 },
}

-- Seconds a framing change takes to settle.
local FRAMING_TIME = 0.5

-- World units the mannequin starts off to the side when the creator opens, and the seconds it takes to slide into place. It slides rather than fades, so it is never see-through.
local INTRO_DISTANCE = 40
local INTRO_TIME = 0.7

--- Dresses a model preview panel from a look: the model and skin, then the faction's bodygroups, the glasses opt-in, every garment's bodygroups and proxy colours, and finally the hair. Hair goes last because the hat rule reads the final headwear state, which is exactly the order `CHARACTER:ApplyApparel` uses on a live player. Pass `overrides` to vary one field against the rest of the look, which is how a tile shows its own candidate without the caller assembling a whole second look. The backing entity is only rebuilt when the model path actually changes, so re-dressing a row of tiles after a click costs bodygroup writes rather than a `ClientsideModel` per tile.
---@realm client
---@param modelPanel Panel Preview panel whose `Entity` is dressed.
---@param look table A creation session, or any table carrying the same fields.
---@param overrides? table Fields to apply on top of `look` for this one call.
function marauth.create:Dress(modelPanel, look, overrides)
    if ( !IsValid(modelPanel) or !istable(look) ) then return end

    local resolved = istable(overrides) and self:Merge(look, overrides) or look
    local model = resolved.model
    if ( !isstring(model) or model == "" ) then model = MARAUTH_CREATE_FALLBACK_MODEL end

    local skin = tonumber(resolved.skin) or 0
    local entity = modelPanel.Entity

    if ( !IsValid(entity) or entity:GetModel() != model ) then
        modelPanel:SetModel(model, skin)
        entity = modelPanel.Entity
    else
        entity:SetSkin(skin)
    end

    if ( !IsValid(entity) ) then return end

    self:ResetBodygroups(entity)

    local standIn = self:MakeStandIn(resolved)
    local faction = istable(resolved.faction) and resolved.faction or marauth.faction:GetByIndex(resolved.faction)

    if ( istable(faction) and istable(faction.bodygroups) ) then
        marauth.util:ApplyBodygroups(entity, faction.bodygroups, standIn)
    end

    self:DressGlasses(entity, standIn, resolved.bWearsGlasses == true)

    local colors = self:DressOutfit(entity, standIn, resolved.outfit)

    local hairColor = marauth.appearance:ToColor(resolved.hairColor)
    if ( hairColor ) then
        colors[MARAUTH_APPEARANCE_PROXY_HAIR] = hairColor
    end

    marauth.appearance:ApplyHair(entity, standIn)
    marauth.appearance:ApplyBust(entity, standIn)
    modelPanel:SetProxyColors(next(colors) and colors or nil)
end

--- Zeroes every bodygroup on a preview entity so the layers applied after it are the only ones showing. Re-dressing an entity that was kept rather than rebuilt would otherwise carry the previous look's garments and hair, and `ClearBodygroups` only knows about the keys a definition names.
---@realm client
---@param entity Entity The preview entity.
function marauth.create:ResetBodygroups(entity)
    if ( !IsValid(entity) ) then return end

    for i = 0, entity:GetNumBodyGroups() - 1 do
        entity:SetBodygroup(i, 0)
    end
end

--- Shallow-merges `overrides` over `look`, leaving both untouched.
---@realm client
---@param look table The base look.
---@param overrides table Fields to apply on top.
---@return table merged
function marauth.create:Merge(look, overrides)
    local merged = {}

    for key, value in pairs(look) do
        merged[key] = value
    end

    for key, value in pairs(overrides) do
        merged[key] = value
    end

    return merged
end

--- Toggles the glasses bodygroups on a preview entity, resetting exactly the bodygroups the item names when it is not worn so the preview matches what wearing it does.
---@realm client
---@param entity Entity The preview entity.
---@param standIn table Character stand-in used to resolve the bodygroup cascade.
---@param bWears boolean Whether the character wears glasses.
function marauth.create:DressGlasses(entity, standIn, bWears)
    local bodygroups = self:ResolveGlassesBodygroups()
    if ( !bodygroups ) then return end

    if ( bWears ) then
        marauth.util:ApplyBodygroups(entity, bodygroups, standIn)
    else
        marauth.util:ClearBodygroups(entity, bodygroups, standIn)
    end
end

--- Applies every garment in an outfit to a preview entity and returns their merged proxy colours, so a tinted shirt and tinted trousers both take. Mirrors what `CHARACTER:ApplyApparel` does on a live player, minus the layering an actual inventory brings.
---@realm client
---@param entity Entity The preview entity.
---@param standIn table Character stand-in used to resolve the bodygroup cascade.
---@param outfit table|nil Map of apparel slot key to item id.
---@return table colors Map of proxy name to Color.
function marauth.create:DressOutfit(entity, standIn, outfit)
    local colors = {}
    if ( !istable(outfit) ) then return colors end

    for _, id in pairs(outfit) do
        local definition = marauth.item:Get(id)
        if ( !istable(definition) ) then continue end

        if ( istable(definition.playerBodygroups) ) then
            marauth.util:ApplyBodygroups(entity, definition.playerBodygroups, standIn)
        end

        if ( istable(definition.proxyColors) ) then
            for name, color in pairs(definition.proxyColors) do
                colors[name] = color
            end
        end
    end

    return colors
end

local PANEL = {}

--- Builds the mannequin, lets the player turn it by dragging, and parks it on the default framing.
---@realm client
function PANEL:Init()
    self.model = vgui.Create("marauth.model", self)
    self.model:SetTurntable(true)

    self.current = table.Copy(FRAMINGS.body)
    self.framing = "body"
    self.introStart = RealTime()

    self:ApplyFraming(self.current)
end

--- Returns the backing model panel, for callers that need to reach the entity directly.
---@realm client
---@return Panel model
function PANEL:GetModelPanel()
    return self.model
end

--- Dresses the mannequin from a look.
---@realm client
---@param look table A creation session, or any table carrying the same fields.
function PANEL:SetLook(look)
    marauth.create:Dress(self.model, look)
end

--- Moves the camera and the mannequin's rect toward a named framing, turning a dragged mannequin back to face the camera. Re-asking for the framing already active is a no-op, so a step refreshing itself does not restart the move.
---@realm client
---@param id string Framing name: `body`, `head`, `portrait` or `hero`.
---@param bInstant? boolean Skip the tween and land on the framing immediately.
function PANEL:SetFraming(id, bInstant)
    local target = FRAMINGS[id]
    if ( !target or self.framing == id ) then return end

    self.framing = id
    self.model:ResetTurn(bInstant)

    if ( bInstant ) then
        self.from = nil
        self.current = table.Copy(target)
        self:ApplyFraming(self.current)
        return
    end

    self.from = table.Copy(self.current)
    self.to = target
    self.startTime = SysTime()
end

--- Drives the opening slide that brings the mannequin in from the side, and the framing tween, easing the rect, the camera and the head turn together.
---@realm client
function PANEL:Think()
    if ( self.introStart ) then
        local enter = math.Clamp(( RealTime() - self.introStart ) / INTRO_TIME, 0, 1)

        self.model:SetSlideOffset(-INTRO_DISTANCE * ( 1 - enter ) ^ 3)

        if ( enter >= 1 ) then
            self.introStart = nil
        end
    end

    if ( !self.from ) then return end

    local frac = math.Clamp(( SysTime() - self.startTime ) / FRAMING_TIME, 0, 1)
    frac = frac * frac * ( 3 - 2 * frac )

    self.current = self:Interpolate(self.from, self.to, frac)
    self:ApplyFraming(self.current)

    if ( frac < 1 ) then return end

    self.from = nil
    self.current = table.Copy(self.to)
end

--- Blends two framings into a third at `frac`.
---@realm client
---@param from table Starting framing.
---@param to table Destination framing.
---@param frac number Blend fraction in [0, 1].
---@return table framing
function PANEL:Interpolate(from, to, frac)
    local rect = {}
    for i = 1, 4 do
        rect[i] = Lerp(frac, from.rect[i], to.rect[i])
    end

    return {
        rect = rect,
        pos = LerpVector(frac, from.pos, to.pos),
        look = LerpVector(frac, from.look, to.look),
        fov = Lerp(frac, from.fov, to.fov),
        yaw = Lerp(frac, from.yaw, to.yaw),
    }
end

--- Applies a framing to the mannequin: its rect within the preview area, then the camera fields and the head turn.
---@realm client
---@param framing table The framing to apply.
function PANEL:ApplyFraming(framing)
    if ( !IsValid(self.model) ) then return end

    local width, height = self:GetSize()

    self.model:SetPos(math.floor(framing.rect[1] * width), math.floor(framing.rect[2] * height))
    self.model:SetSize(math.floor(framing.rect[3] * width), math.floor(framing.rect[4] * height))

    self.model:SetFOV(framing.fov)
    self.model:SetCamPos(framing.pos)
    self.model:SetLookAt(framing.look)
    self.model:SetHeadYaw(framing.yaw)
end

--- Re-applies the current framing after the preview itself is resized.
---@realm client
function PANEL:PerformLayout()
    self:ApplyFraming(self.current)
end

vgui.Register("marauth.create.preview", PANEL, "Panel")
