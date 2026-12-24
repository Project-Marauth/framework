local EDITOR = marauth.zone.editor

--- Returns whether the four-view editor owns zone rendering.
---@return boolean
local function IsWorldEditorActive()
    local editor = marauth.builder and marauth.builder.editor
    return editor and isfunction(editor.IsActive) and editor:IsActive()
end

--- Feathers a screen-height shade into the world behind the right-side controls.
function EDITOR:DrawBackdrop()
    if ( IsWorldEditorActive() or !self.active or !IsValid(self.panel) or !marauth.builder:IsBuilding(LocalPlayer()) ) then
        return
    end

    local width = math.max(self.panel:GetWide() * 2.2, ScrW() * 0.48)
    local alpha = self.contextOpen and 240 or 145
    marauth.render.DrawMaterial(0, ScrW() - width, 0, width, ScrH(), ColorAlpha(MARAUTH_COLOR_BLACK, alpha), MARAUTH_MATERIAL_GRADIENT_RIGHT)
end

--- Draws Parallax geometry in ordinary world rendering coordinates.
---@param zone table
---@param color Color
function EDITOR:DrawGeometry(zone, color)
    if ( zone.type == "box" and isvector(zone.mins) and isvector(zone.maxs) ) then
        local center = (zone.mins + zone.maxs) / 2
        render.DrawWireframeBox(center, angle_zero, zone.mins - center, zone.maxs - center, color, true)
    elseif ( zone.type == "sphere" and isvector(zone.center) and isnumber(zone.radius) ) then
        render.DrawWireframeSphere(zone.center, zone.radius, 18, 18, color, true)
    elseif ( isvector(zone.origin) ) then
        render.DrawWireframeSphere(zone.origin, 16, 8, 8, color, true)

        if ( zone.radius and zone.radius > 0 ) then
            render.DrawWireframeSphere(zone.origin, zone.radius, 16, 16, ColorAlpha(color, 48), true)
        end
    end
end

--- Draws saved nearby zones and unsaved drafts only during authorized Build Mode.
function EDITOR:DrawWorld(bDepth, bSky)
    if ( IsWorldEditorActive() or bDepth or bSky or !marauth.builder:IsBuilding(LocalPlayer()) or !marauth.option:Get("builder.zones", true) ) then
        return
    end

    local origin = LocalPlayer():EyePos()
    local distance = marauth.option:Get("builder.distance", 3500)

    for _, zone in pairs(marauth.zone.stored) do
        local anchor = self:GetZoneAnchor(zone)
        if ( !isvector(anchor) or self:DistanceToZone(zone, origin) > distance ) then
            continue
        end

        local color = marauth.zone:IsActive(zone) and MARAUTH_COLOR_WHITE_30 or MARAUTH_COLOR_WHITE_10
        if ( zone.id == self.selectedId ) then
            color = MARAUTH_COLOR_WHITE
        end

        if ( zone.id == self.lookTargetId ) then
            color = MARAUTH_COLOR_WHITE
        end

        self:DrawGeometry(zone, color)
    end

    if ( self.active ) then
        local preview = self:BuildPreviewZone()
        if ( preview ) then
            self:DrawGeometry(preview, MARAUTH_COLOR_WHITE)
        end
    end
end

--- Places labels at zone anchors without applying HUD distortion.
function EDITOR:DrawLabels()
    if ( IsWorldEditorActive() or !marauth.builder:IsBuilding(LocalPlayer()) or !marauth.option:Get("builder.zones", true) ) then
        return
    end

    local origin = LocalPlayer():EyePos()
    local distance = marauth.option:Get("builder.distance", 3500)

    for _, zone in pairs(marauth.zone.stored) do
        local anchor = self:GetZoneAnchor(zone)
        if ( !isvector(anchor) or self:DistanceToZone(zone, origin) > distance ) then
            continue
        end

        local position = anchor:ToScreen()
        if ( !position.visible ) then
            continue
        end

        local color = zone.id == self.selectedId and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_60
        self:DrawTextShadow(zone.name, "marauth.zone.editor.heading", position.x, position.y, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        self:DrawTextShadow(zone.type .. " / priority " .. zone.priority, "marauth.zone.editor.body", position.x, position.y + ScreenScale(8), MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if ( self.active ) then
        local preview = self:BuildPreviewZone()
        local points = preview and preview.type == "box" and { preview.cornerA, preview.cornerB } or {}

        for i = 1, #points do
            if ( !isvector(points[i]) ) then
                continue
            end

            local position = points[i]:ToScreen()
            self:DrawTextShadow(i == 1 and "Corner A" or "Corner B", "marauth.zone.editor.body", position.x, position.y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end
end

--- Opens and selects geometry from the searchable build library.
---@param id string
function EDITOR:Select(id)
    self:Open()

    if ( self.active ) then
        self:LoadZone(id)
    end
end

--- Edits live Parallax tracking and draft defaults through server-validated settings transactions.
function EDITOR:ConfigureSettings()
    local menu = self:CreateMenu()
    local definitions = {
        { "zones.config.tracking.server_interval", "server_interval" },
        { "zones.config.tracking.client_interval", "client_interval" },
        { "zones.config.tracking.hysteresis_time", "hysteresis_time" },
        { "zones.config.tracking.hysteresis_margin", "hysteresis_margin" },
        { "zones.config.tracking.use_last_dominant", "use_last_dominant" },
        { "zones.config.editor.default_priority", "default_priority" },
        { "zones.config.editor.default_box_extent", "default_box_extent" },
        { "zones.config.editor.default_radius", "default_radius" },
        { "zones.config.editor.max_radius", "max_radius" },
    }

    for i = 1, #definitions do
        local label = marauth.language:Get(definitions[i][1])
        local key = definitions[i][2]
        local value = marauth.zone:GetTrackingSetting(key)
        menu:AddOption(marauth.language:Get("zones.editor.settings.option", label, tostring(value)), function()
            if ( key == "use_last_dominant" ) then
                self:Query(label, marauth.language:Get("zones.editor.settings.title"), marauth.language:Get("zones.common.enabled"), function()
                    net.Start("marauth.zones.editor.setting")
                        net.WriteString(key)
                        net.WriteType(true)
                    net.SendToServer()
                end, marauth.language:Get("zones.common.disabled"), function()
                    net.Start("marauth.zones.editor.setting")
                        net.WriteString(key)
                        net.WriteType(false)
                    net.SendToServer()
                end, marauth.language:Get("zones.common.cancel"))

                return
            end

            self:PromptForText(label, marauth.language:Get("zones.editor.settings.prompt"), tostring(value), function(text)
                local number = tonumber(text)
                if ( !number ) then
                    return
                end

                net.Start("marauth.zones.editor.setting")
                    net.WriteString(key)
                    net.WriteType(number)
                net.SendToServer()
            end)
        end)
    end

    menu:Open()
end

--- Releases the editor immediately when Build Mode or zone permission ends.
function EDITOR:ThinkEditor()
    if ( IsWorldEditorActive() or !self.active ) then
        return
    end

    if ( !self:CanUse(LocalPlayer()) ) then
        self:Close() return
    end

    self:ComputeLookTarget()
end

hook.Add("Think", "marauth.zone.editor", function()
    EDITOR:ThinkEditor()
end)

hook.Add("PostDrawTranslucentRenderables", "marauth.zone.editor.geometry", function(bDepth, bSky)
    EDITOR:DrawWorld(bDepth, bSky)
end)

hook.Add("HUDPaint", "marauth.zone.editor.labels", function()
    EDITOR:DrawBackdrop()
    EDITOR:DrawLabels()
end)

hook.Add("PlayerBindPress", "marauth.zone.editor.context", function(client, bind, bPressed)
    if ( !EDITOR.active or bind != "+menu_context" ) then
        return
    end

    EDITOR:HandleContextBind(bPressed)

    return true
end)

concommand.Add("marauth_zone_editor", function()
    EDITOR:Open()
end)

concommand.Add("marauth_zone_debug", function()
    if ( !marauth.builder:IsBuilding(LocalPlayer()) ) then
        return
    end

    marauth.option:Set("builder.zones", !marauth.option:Get("builder.zones", true))
end)
