--- Permission setting cards with a full-card click target and an animated on/off switch.
---@class marauth.groups.permission : marauth.button.base
local PANEL = {}

function PANEL:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetHoverSound(MARAUTH_SOUNDS_BUTTON_HOVER)
    self:SetClickSound(MARAUTH_SOUNDS_BUTTON_CLICK)
    self.toggleFrac = 0

    self.title = self:Add("DLabel")
    self.title:SetFont("marauth.groups.body")
    self.title:SetTextColor(MARAUTH_COLOR_WHITE)
    self.title:SetWrap(true)
    self.title:SetContentAlignment(7)
    self.title:SetMouseInputEnabled(false)

    self.description = self:Add("DLabel")
    self.description:SetFont("marauth.groups.small")
    self.description:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.description:SetWrap(true)
    self.description:SetContentAlignment(7)
    self.description:SetMouseInputEnabled(false)
end

--- Binds the card to its permission and the editor's draft permission map.
---@realm client
---@param permission table
---@param permissions table
function PANEL:SetPermission(permission, permissions)
    self.permissionID = permission.id
    self.permissions = permissions
    self.title:SetText(marauth.language:Translate(permission.name))
    self.description:SetText(marauth.language:Translate(permission.description or ""))
    self.toggleFrac = permissions[permission.id] == true and 1 or 0
end

function PANEL:DoClick()
    if ( !istable(self.permissions) ) then return end

    self.permissions[self.permissionID] = !self.permissions[self.permissionID]
end

function PANEL:PerformLayout(w, h)
    local inset = ScreenScale(4)
    self.title:SetPos(inset, inset)
    self.title:SetSize(math.max(1, w - inset * 3 - ScreenScale(18)), ScreenScale(9))
    self.description:SetPos(inset, ScreenScale(15))
    self.description:SetSize(math.max(1, w - inset * 2), h - ScreenScale(18))
end

function PANEL:Paint(w, h)
    local bEnabled = istable(self.permissions) and self.permissions[self.permissionID] == true
    self.toggleFrac = math.Approach(self.toggleFrac, bEnabled and 1 or 0, FrameTime() * 8)
    local hover = self:UpdateHoverFrac()
    local radius = ScreenScale(2)
    marauth.render.Draw(radius, 0, 0, w, h, MARAUTH_COLOR_BLACK_40)
    marauth.render.Draw(radius, 0, 0, w, h, ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(hover, 5, 12)))

    local wide = ScreenScale(18)
    local tall = ScreenScale(9)
    local x = w - ScreenScale(4) - wide
    local y = ScreenScale(4)
    marauth.render.Draw(tall / 2, x, y, wide, tall, MARAUTH_COLOR_WHITE_20)
    marauth.render.Draw(tall / 2, x, y, wide, tall, ColorAlpha(MARAUTH_COLOR_SUCCESS, 255 * self.toggleFrac))

    local inset = ScreenScale(1.5)
    local size = tall - inset * 2
    local knobX = x + inset + (wide - tall) * self.toggleFrac
    marauth.render.Draw(size / 2, knobX, y + inset, size, size, MARAUTH_COLOR_WHITE)
end

vgui.Register("marauth.groups.permission", PANEL, "marauth.button.base")

--- Responsive permission grid that collapses to one column in narrow management pages.
---@class marauth.groups.permission_grid : EditablePanel
local GRID = {}

function GRID:PerformLayout(w)
    local gap = ScreenScale(2)
    local columns = math.Clamp(math.floor((w + gap) / (ScreenScale(120) + gap)), 1, 2)
    local wide = math.max(1, (w - gap * (columns - 1)) / columns)
    local tall = ScreenScale(27)
    local children = self:GetChildren()

    for i, child in ipairs(children) do
        local index = i - 1
        child:SetPos((index % columns) * (wide + gap), math.floor(index / columns) * (tall + gap))
        child:SetSize(wide, tall)
    end

    local rows = math.ceil(#children / columns)
    local height = math.max(0, rows * (tall + gap) - gap)
    if ( self:GetTall() != height ) then self:SetTall(height) end
end

vgui.Register("marauth.groups.permission_grid", GRID, "EditablePanel")
