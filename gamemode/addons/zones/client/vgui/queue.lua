---@class marauth.zone.ui
---@field active Panel|nil The currently displayed zone label panel, if any.
--- Manages the single active zone label panel on the client HUD.
marauth.zone.ui = marauth.zone.ui or { active = nil }

--- Show a zone label immediately, replacing any active one.
---@realm client
---@param zone table Zone data.
---@param opts? table Display options forwarded to the panel.
function marauth.zone.ui:Show(zone, opts)
    if ( !zone ) then return end

    if ( IsValid(self.active) ) then
        local old = self.active
        self.active = nil

        for i = 1, #old.activeTimers do
            timer.Remove(old.activeTimers[i])
        end

        old.activeTimers = {}
        old.onFinished   = nil
        old:Remove()
    end

    local panel = vgui.Create("marauth.zone.label")
    panel:SetZoneData(zone, opts)

    panel:SetOnFinished(function()
        if ( marauth.zone.ui.active == panel ) then
            marauth.zone.ui.active = nil
        end
    end)

    self.active = panel
end

--- Remove the active zone label panel, if one is shown.
---@realm client
function marauth.zone.ui:Clear()
    if ( IsValid(self.active) ) then
        local panel = self.active
        self.active = nil
        panel:Remove()
    end
end
