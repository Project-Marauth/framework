--- Client side of beds: the invisible citizen builders position a bed against. One clientside body per preview model is posed and drawn once for each bed, so the cost does not grow with the number of beds and nothing exists until someone builds.
---@realm client

local BEDS = marauth.beds

--- Returns the reusable body for a preview body id, created the first time it is needed from the first candidate model that is installed. Checked with `file.Exists` because `util.IsValidModel` is false on a client for any model nothing has precached yet.
---@realm client
---@param body string Key in `BEDS.bodies`.
---@return Entity|nil ghost
function BEDS:GetGhost(body)
    local ghost = self.ghosts[body]
    if ( IsValid(ghost) ) then return ghost end

    for _, model in ipairs(self.bodies[body] or {}) do
        if ( !file.Exists(model, "GAME") ) then continue end

        ghost = ClientsideModel(model, RENDERGROUP_TRANSLUCENT)
        if ( !IsValid(ghost) ) then return end

        ghost:SetNoDraw(true)
        ghost:DrawShadow(false)
        self.ghosts[body] = ghost

        return ghost
    end
end

--- Draws the World Editor's placement ghost the same way as a placed bed's body, which would otherwise vanish into a dark room as soon as it is dragged.
---@param ghost Entity
local function drawDraftGhost(ghost)
    marauth.posing:DrawGhost(ghost, true)
end

--- Resolves a preview choice to the body and sequence it shows. A pose the body has no sequence for falls back to the first pose.
---@realm client
---@param index? number Index into `BEDS.previews`.
---@return table|nil part Preview geometry part: `model`, `sequence`, `Draw` and `ghost`.
function BEDS:GetPreviewPart(index)
    local preview = self.previews[index] or self.previews[1]
    local ghost = self:GetGhost(preview.body)
    if ( !ghost ) then return end

    local POSING = marauth.posing
    local _, candidate = POSING:Resolve(ghost, MARAUTH_BED_POSE_CATEGORY, preview.pose)
    if ( !candidate ) then
        _, candidate = POSING:Resolve(ghost, MARAUTH_BED_POSE_CATEGORY, 1)
    end

    if ( !candidate ) then return end

    return { model = ghost:GetModel(), sequence = candidate.sequence, Draw = drawDraftGhost, ghost = ghost }
end

--- Draws a bed's preview body for builders. Everyone else sees nothing at all.
---@realm client
---@param bed Entity
function BEDS:DrawGhost(bed)
    local builder = marauth.builder
    if ( !builder or !builder:IsBuilding(marauth.client) ) then return end

    local part = self:GetPreviewPart(bed:GetPreview())
    if ( !part ) then return end

    local ghost = part.ghost
    ghost:SetPos(bed:GetPos())
    ghost:SetAngles(Angle(0, bed:GetAngles().y, 0))
    ghost:ResetSequence(part.sequence)
    ghost:SetCycle(0)
    ghost:InvalidateBoneCache()
    ghost:SetupBones()

    marauth.posing:DrawGhost(ghost, true)
end
