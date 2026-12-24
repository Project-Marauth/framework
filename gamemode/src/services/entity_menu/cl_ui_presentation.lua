local menu = marauth.entityMenu

local OPTION_ICON = Material("marauth/entity_menu/option.png", "smooth")
local SELECTION_GLOW = Material("marauth/entity_menu/selection.png", "smooth")

--- Matches the original selector's 22-pixel icon, DIN 24 caption, and clipped selection glow, all multiplied by the player's menu scale.
function menu:PaintCommand(button, width, height, reveal)
    local scale = button.menu.preferences.scale
    local hover = button.hover
    local selected = button.menu.selectedAction
    local index = IsValid(selected) and selected.actionIndex or 0
    local falloff = math.cos(math.Clamp((button.actionIndex - index - 0.015) / 4, -1.5, 1.5))
    local channel = Lerp(hover, MARAUTH_COLOR_GRAY.r, MARAUTH_COLOR_WHITE.r)
    local color = button.paintColor
    if ( !istable(color) ) then
        color = Color(0, 0, 0)
        button.paintColor = color
    end

    color.r, color.g, color.b, color.a = channel, channel, channel, 255 * falloff * reveal
    local offset = 8 * scale * (1 - reveal)
    if ( hover > 0.001 ) then
        marauth.render().Rect(offset, -32 * scale, 256 * scale, 128 * scale):Material(SELECTION_GLOW):Color(ColorAlpha(MARAUTH_COLOR_GRAY_DARKER, 255 * hover * falloff * reveal)):Draw()
    end

    marauth.render().Rect(12 * scale + offset, height / 2 - 9 * scale, 22 * scale, 22 * scale):Material(OPTION_ICON):Color(color):Draw()
    local lines = button.labelLines or {button.label}
    local lineHeight = draw.GetFontHeight("marauth.entity_menu.command")
    local top = 12 * scale
    for lineIndex, line in ipairs(lines) do
        draw.SimpleText(line, "marauth.entity_menu.command", 48 * scale + offset, top + (lineIndex - 1) * lineHeight, color)
    end
end

--- Opens a local action list preview that cannot execute gameplay actions.
---@param bPlayer boolean Prefer a reachable player over the crosshair entity.
function menu:Preview(bPlayer)
    local client = LocalPlayer()
    local target = client:GetEyeTrace().Entity
    if ( bPlayer ) then
        for _, other in player.Iterator() do
            if ( other != client and self:CanReach(client, other) ) then target = other break end
        end
    end

    if ( !self:CanReach(client, target) ) then return end

    if ( IsValid(self.panel) ) then self.panel:Remove() end

    local choices = {
        {id = "introduce", label = "@entitymenu.action.introduce", description = "@entitymenu.action.introduce.description"},
        {id = "invite", label = "@entitymenu.action.invite", description = "@entitymenu.action.invite.description", data = {{id = 0, label = "@entitymenu.preview.group"}}},
        {id = "transfer", label = "@entitymenu.action.transfer", description = "@entitymenu.action.transfer.description"},
        {id = "condition", label = "@entitymenu.action.condition", description = "@entitymenu.action.condition.description"},
    }

    if ( !target:IsPlayer() ) then
        choices = {{id = "pickup", label = "@entitymenu.action.pickup", description = "@entitymenu.action.pickup.description"}, {id = "condition", label = "@entitymenu.action.condition", description = "@entitymenu.action.condition.description"}}
    end

    local panel = vgui.Create("marauth.entity_menu")
    panel.bPreview = true
    self.panel = panel
    panel:SetSession(target, 0, client:GetCharacter():GetID(), target:IsPlayer() and target:GetCharacter():GetID() or 0, choices)
end

if ( IsValid(menu.panel) ) then menu.panel:Remove() end
menu.looks = nil
menu.lookID = nil
menu.SetLook = nil
concommand.Remove("marauth_entity_menu_design")

concommand.Add("marauth_entity_menu_preview", function(_, _, arguments)
    menu:Preview(arguments[1] == "player")
end)
