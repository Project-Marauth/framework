--- Build Mode overlays and local placement previews.
---@realm client

local BUILDER = marauth.builder
local ui = BUILDER.creativeUI

--- Returns whether the four-view editor owns builder rendering.
---@return boolean
local function IsWorldEditorActive()
    local editor = BUILDER.editor
    return editor and isfunction(editor.IsActive) and editor:IsActive()
end

local outlineNormal, outlineSelected, outlineProtected = {}, {}, {}

--- Fits one HUD line to its card while retaining readable text.
---@param text string Full text.
---@param width number Maximum width in pixels.
---@return string fitted
local function FitHUDText(text, width)
    surface.SetFont("marauth.builder.body")

    if ( surface.GetTextSize(text) <= width ) then
        return text
    end

    while ( #text > 0 and surface.GetTextSize(text .. "...") > width ) do
        text = string.sub(text, 1, #text - 1)
    end

    return text .. "..."
end

marauth.option:Add("builder.outlines", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.panel.menu.build_mode",
    name = "@builder.panel.option.outlines",
})

marauth.option:Add("builder.zones", "boolean", true, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.panel.menu.build_mode",
    name = "@builder.panel.option.zones",
})

marauth.option:Add("builder.distance", "number", 2048, {
    networked = false,
    privilege = MARAUTH_PRIV_EDIT_BUILDER,
    category = "@builder.panel.menu.build_mode",
    name = "@builder.panel.option.distance",
    min = 256,
    max = 8192,
    step = 128,
})

--- Removes every local preview model and cancels the pending placement.
function BUILDER:ClearPreview()
    for i = 1, #( self.previewModels or {} ) do
        local entity = self.previewModels[i].entity
        if ( IsValid(entity) ) then
            entity:Remove()
        end
    end

    self.previewModels = {}
    self.previewRecords = {}
    self.preview = nil
    hook.Run("OnBuilderPreviewUpdated")
end

--- Creates translucent local models for authored placement previews.
---@param records table Relative or absolute placement records.
function BUILDER:CreateGhosts(records)
    self.previewModels = {}
    self.previewRecords = records

    for i = 1, math.min(#records, 128) do
        local record = records[i]
        if ( !isstring(record.model) or record.model == "" or !util.IsValidModel(record.model) ) then
            continue
        end

        local entity = ClientsideModel(record.model, RENDERGROUP_TRANSLUCENT)
        if ( !IsValid(entity) ) then
            continue
        end

        entity:SetNoDraw(true)
        entity:SetRenderMode(RENDERMODE_TRANSALPHA)
        entity:SetColor(ColorAlpha(MARAUTH_COLOR_WHITE, 125))

        local appearance = istable(record.appearance) and record.appearance or {}
        entity:SetSkin(tonumber(appearance.skin) or 0)

        if ( isnumber(appearance.scale) and appearance.scale > 0 ) then
            entity:SetModelScale(appearance.scale, 0)
        end

        if ( isstring(appearance.material) ) then
            entity:SetMaterial(appearance.material)
        end

        for key, value in pairs(appearance.bodygroups or {}) do
            entity:SetBodygroup(tonumber(key) or 0, tonumber(value) or 0)
        end

        self.previewModels[#self.previewModels + 1] = {
            entity = entity,
            pos = isvector(record.pos) and record.pos or vector_origin,
            ang = isangle(record.ang) and record.ang or angle_zero,
            id = record.id,
        }
    end
end

--- Starts a prefab placement preview at the crosshair.
---@param prefab table Library entry with safe preview records.
function BUILDER:PreviewPrefab(prefab)
    if ( !self:IsBuilding(LocalPlayer()) ) then
        return false
    end

    if ( !istable(prefab.records) or #prefab.records < 1 ) then
        marauth.notifications:Add(marauth.language:Get("builder.panel.prefab.loading"), 5, MARAUTH_TYPE_NOTICE)
        return false
    end

    self:ClearPreview()

    local records = prefab.records or {}

    self.preview = {
        action = "prefab_place",
        data = { id = prefab.id },
        name = prefab.name or marauth.language:Get("builder.panel.prefab.default"),
        follow = true,
        relative = true,
        yaw = LocalPlayer():EyeAngles().y,
    }

    self:CreateGhosts(records)
    self:UpdatePreview()
    hook.Run("OnBuilderPreviewUpdated", self.preview)

    return true
end

--- Starts a move, duplicate, alignment or grid preview using the first selected object as the reference.
---@param action string Server action identifier.
---@param preset? string Transform preset.
---@param grid? number Grid spacing.
function BUILDER:PreviewSelection(action, preset, grid)
    if ( !self:IsBuilding(LocalPlayer()) ) then
        return
    end

    local ids = self:GetSelected()
    local reference = self:GetRecord(ids[1])
    if ( !reference or !isvector(reference.pos) ) then
        return
    end

    self:ClearPreview()

    local records = {}
    local bFollow = action == "duplicate" or preset == "move"

    for i = 1, #ids do
        local record = self:GetRecord(ids[i])
        if ( !record or !isvector(record.pos) ) then
            continue
        end

        local position = Vector(record.pos.x, record.pos.y, record.pos.z)
        local angles = record.ang or angle_zero

        if ( bFollow ) then
            position, angles = WorldToLocal(position, angles, reference.pos, reference.ang or angle_zero)
        elseif ( preset == "align_x" ) then
            position.x = reference.pos.x
        elseif ( preset == "align_y" ) then
            position.y = reference.pos.y
        elseif ( preset == "align_z" ) then
            position.z = reference.pos.z
        elseif ( preset == "align_angles" ) then
            angles = reference.ang or angle_zero
        elseif ( preset == "snap" ) then
            local step = math.max(1, tonumber(grid) or 16)
            position = Vector(math.Round(position.x / step) * step, math.Round(position.y / step) * step, math.Round(position.z / step) * step)
        end

        records[#records + 1] = {
            id = record.id,
            model = record.model,
            pos = position,
            ang = angles,
            appearance = record.appearance,
        }
    end

    self.preview = {
        action = action,
        data = {
            ids = ids,
            reference = ids[1],
            preset = preset,
            grid = grid,
        },
        follow = bFollow,
        relative = bFollow,
        yaw = ( reference.ang or angle_zero ).y,
        name = action == "duplicate" and marauth.language:Get("builder.panel.preview.duplicate") or marauth.language:Get("builder.panel.preview.transform"),
    }

    self:CreateGhosts(records)
    self:UpdatePreview()
    hook.Run("OnBuilderPreviewUpdated", self.preview)
end

--- Places local ghosts at the current preview transform without editing live entities.
function BUILDER:UpdatePreview()
    local preview = self.preview
    if ( !preview ) then
        return
    end

    if ( preview.follow ) then
        preview.data.pos = LocalPlayer():GetEyeTrace().HitPos
        preview.data.ang = Angle(0, preview.yaw or 0, 0)
    end

    for i = 1, #( self.previewModels or {} ) do
        local ghost = self.previewModels[i]
        if ( !IsValid(ghost.entity) ) then
            continue
        end

        local position = ghost.pos
        local angles = ghost.ang

        if ( preview.relative ) then
            position, angles = LocalToWorld(position, angles, preview.data.pos or vector_origin, preview.data.ang or angle_zero)
        end

        ghost.entity:SetPos(position)
        ghost.entity:SetAngles(angles)
    end
end

--- Sends a previewed operation for authoritative validation.
function BUILDER:CommitPreview()
    if ( !self.preview or !self:IsBuilding(LocalPlayer()) ) then
        return
    end

    local preview = self.preview
    self:SendAction(preview.action, preview.data)
    self:ClearPreview()
end

--- Draws placement ghosts and selection markers in the world render pass.
function BUILDER:DrawPreview(bDepth, bSky)
    if ( IsWorldEditorActive() or bDepth or bSky or !self:IsBuilding(LocalPlayer()) ) then
        return
    end

    for i = 1, #( self.previewModels or {} ) do
        local entity = self.previewModels[i].entity
        if ( IsValid(entity) ) then
            entity:DrawModel()
        end
    end

    for i = 1, #( self.previewRecords or {} ) do
        local record = self.previewRecords[i]
        local position = record.pos or vector_origin
        local angles = record.ang or angle_zero

        if ( self.preview and self.preview.relative ) then
            position, angles = LocalToWorld(position, angles, self.preview.data.pos or vector_origin, self.preview.data.ang or angle_zero)
        end

        render.DrawWireframeBox(position, angles, Vector(-4, -4, -4), Vector(4, 4, 4), MARAUTH_COLOR_WHITE, true)
    end

    local distance = tonumber(marauth.option:Get("builder.distance", 2048)) or 2048
    local origin = LocalPlayer():EyePos()

    for i = 1, #self.mirror do
        local record = self.mirror[i]
        if ( record.kind != "spawn" or !isvector(record.pos) ) then
            continue
        end

        if ( record.pos:DistToSqr(origin) > distance * distance ) then
            continue
        end

        local color = self.selection[record.id] and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_SUCCESS
        render.DrawWireframeBox(record.pos, record.ang or angle_zero, Vector(-8, -8, 0), Vector(8, 8, 16), color, true)
        render.DrawLine(record.pos, record.pos + ( record.ang or angle_zero ):Forward() * 32, color, true)
    end

    if ( self.preview and isvector(self.preview.data.pos) ) then
        render.SetColorMaterial()
        render.DrawWireframeBox(self.preview.data.pos, self.preview.data.ang or angle_zero, Vector(-4, -4, -4), Vector(4, 4, 4), MARAUTH_COLOR_WHITE, false)
    end

    if ( self.highlightUntil and self.highlightUntil > CurTime() ) then
        local record = self:GetRecord(self.highlightID)
        if ( record and isvector(record.pos) ) then
            local zone = record.kind == "zone" and marauth.zone and marauth.zone:Get(record.id)

            if ( zone and marauth.zone.editor ) then
                local mins, maxs = marauth.zone.editor:GetZoneBounds(zone)
                if ( isvector(mins) and isvector(maxs) ) then
                    render.DrawWireframeBox(vector_origin, angle_zero, mins, maxs, MARAUTH_COLOR_WHITE, true)
                end
            else
                render.DrawWireframeBox(record.pos, record.ang or angle_zero, Vector(-12, -12, -12), Vector(12, 12, 12), MARAUTH_COLOR_WHITE, true)
            end
        end
    end
end

--- Adds distance-limited outlines to permanent, selected and protected objects.
---@param renderType number Outline render pass.
function BUILDER:DrawOutlines(renderType)
    if ( renderType != OUTLINE_RENDERTYPE_AFTER_EF or IsWorldEditorActive() ) then
        return
    end

    local client = LocalPlayer()
    if ( !self:IsBuilding(client) or !marauth.option:Get("builder.outlines", true) ) then
        return
    end

    local normal, selected, protected = outlineNormal, outlineSelected, outlineProtected

    normal = {}
    selected = {}
    protected = {}

    local target
    local bTraced = false
    local distance = tonumber(marauth.option:Get("builder.distance", 2048)) or 2048
    local origin = client:EyePos()

    for i = 1, #self.mirror do
        local record = self.mirror[i]
        local entity = Entity(tonumber(record.entity) or -1)
        if ( !IsValid(entity) or entity:IsDormant() ) then
            continue
        end

        if ( entity:IsWorld() or entity:GetNW2String("builder.id", "") != record.id ) then
            continue
        end

        if ( entity:GetPos():DistToSqr(origin) > distance * distance ) then
            continue
        end

        local bSelected = self.selection[record.id]
        if ( !bSelected and !bTraced ) then
            target = client:GetEyeTrace().Entity
            bTraced = true
        end

        if ( bSelected or entity == target ) then
            selected[#selected + 1] = entity
        elseif ( record.protected ) then
            protected[#protected + 1] = entity
        else
            normal[#normal + 1] = entity
        end
    end

    if ( #normal > 0 ) then
        outline.Add(normal, MARAUTH_COLOR_WHITE_40, OUTLINE_MODE_VISIBLE, OUTLINE_RENDERTYPE_AFTER_EF, 1)
    end

    if ( #protected > 0 ) then
        outline.Add(protected, MARAUTH_COLOR_WHITE_80, OUTLINE_MODE_VISIBLE, OUTLINE_RENDERTYPE_AFTER_EF, 1)
    end

    if ( #selected > 0 ) then
        outline.Add(selected, MARAUTH_COLOR_WHITE, OUTLINE_MODE_VISIBLE, OUTLINE_RENDERTYPE_AFTER_EF, 2)
    end
end

--- Highlights a saved object for a short interval without moving the camera.
---@param id string Stable placement identifier.
function BUILDER:Highlight(id)
    self.highlightID = id
    self.highlightUntil = CurTime() + 8
    self:Select(id, true)
end

--- Draws mode status and the aimed entity's permanence with contextual controls.
function BUILDER:PaintHUD()
    if ( IsWorldEditorActive() ) then
        return
    end

    local client = LocalPlayer()
    if ( !self:IsBuilding(client) ) then
        return
    end

    local state = self:GetState(client)
    local metadata = self.metadata or {}
    local x = ScreenScale(44)
    local width = ScreenScale(215)
    surface.SetFont("marauth.builder.body")
    local _, textHeight = surface.GetTextSize("A")
    local lineHeight = math.max(ScreenScale(8), textHeight + ScreenScale(2))
    local y = ScrH() - ScreenScale(25) - lineHeight * 6
    local status = isstring(metadata.saveStatus) and marauth.language:Translate(metadata.saveStatus) or marauth.language:Get("builder.panel.hud.saved")

    ui.DrawTextShadow("01", "marauth.builder.ghost", x - ScreenScale(6), y + lineHeight / 2, MARAUTH_COLOR_WHITE_20, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    ui.DrawTextShadow(marauth.typography.LetterSpace(marauth.language:Get("builder.panel.menu.build_mode")), "marauth.builder.action", x, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    marauth.render.Draw(0, x, y + lineHeight - ScreenScale(2), ScreenScale(75), 1, MARAUTH_COLOR_WHITE_30)
    marauth.render.Draw(0, x - ScreenScale(4), y + lineHeight, 1, lineHeight * 5, MARAUTH_COLOR_WHITE_20)
    ui.DrawTextShadow(marauth.language:Get("builder.panel.hud.autosave"), "marauth.builder.body", x, y + lineHeight, MARAUTH_COLOR_WHITE_70, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    ui.DrawTextShadow(FitHUDText(marauth.language:Get(state.safety and "builder.panel.hud.safety_on" or "builder.panel.hud.safety_off", self:GetLibraryName("layers", state.layer)), width), "marauth.builder.body", x, y + lineHeight * 2, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    ui.DrawTextShadow(FitHUDText(marauth.language:Get("builder.panel.hud.selected", #self:GetSelected(), status), width), "marauth.builder.body", x, y + lineHeight * 3, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    local target = client:GetEyeTrace().Entity
    local record = self:GetEntityRecord(target)
    local label = marauth.language:Get("builder.panel.hud.aim")
    local color = MARAUTH_COLOR_WHITE_60

    if ( IsValid(target) ) then
        if ( target:IsWorld() or target:CreatedByMap() ) then
            label = marauth.language:Get("builder.panel.hud.map_entity")
        elseif ( !self:CanOfferAdoption(target) ) then
            label = marauth.language:Get("builder.panel.hud.ignored", target:GetClass())
        elseif ( record ) then
            local name = record.name or record.class or target:GetClass()
            if ( record.protected ) then
                label = marauth.language:Get("builder.panel.hud.protected", name, tostring(record.protectorName or record.creatorName or marauth.language:Get("builder.panel.hud.owner")))
                color = MARAUTH_COLOR_WHITE
            else
                label = marauth.language:Get("builder.panel.hud.permanent", name)
            end
        else
            label = marauth.language:Get("builder.panel.hud.temporary", target:GetClass())
        end
    end

    ui.DrawTextShadow(FitHUDText(label, width), "marauth.builder.body", x, y + lineHeight * 4, color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    if ( self.preview ) then
        ui.DrawTextShadow(FitHUDText(marauth.language:Get("builder.panel.hud.preview"), width), "marauth.builder.body", x, y + lineHeight * 5, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    else
        ui.DrawTextShadow(FitHUDText(marauth.language:Get("builder.panel.hud.context"), width), "marauth.builder.body", x, y + lineHeight * 5, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end
end

hook.Add("PostDrawTranslucentRenderables", "marauth.builder.preview", function(bDepth, bSky)
    BUILDER:DrawPreview(bDepth, bSky)
end)

hook.Remove("PreDrawHalos", "marauth.builder.outlines")

hook.Add("PreDrawOutlines", "marauth.builder.outlines", function(renderType)
    BUILDER:DrawOutlines(renderType)
end)

hook.Add("HUDPaint", "marauth.builder.hud", function()
    BUILDER:PaintHUD()
end)
