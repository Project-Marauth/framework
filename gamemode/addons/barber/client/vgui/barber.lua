--- The styling panel (`marauth.barber.panel`): the creator's grooming block aimed at a character that already exists. Hosting `marauth.create.grooming` rather than re-implementing it is what keeps a restyle offering exactly the styles creation offered, on the same head crop, tinted by the same palette.
---@class marauth.barber.panel : EditablePanel
---@realm client

local PANEL = {}

--- Builds the frame, the live preview and the body that hosts the grooming block.
---@realm client
function PANEL:Init()
    self:SetSize(ScrW(), ScrH())
    self:MakePopup()

    self.frame = vgui.Create("Panel", self)
    self.frame.Paint = function(_, width, height)
        marauth.render.DrawBlur(0, 0, width, height)
        marauth.render.Draw(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_80)
    end

    self.preview = vgui.Create("marauth.model", self.frame)
    self.preview:SetFOV(14)

    self.body = vgui.Create("Panel", self.frame)

    self:BuildBody()
end

--- Builds the title, the action row and the grooming block.
---@realm client
function PANEL:BuildBody()
    self.title = vgui.Create("marauth.text", self.body)
    self.title:Dock(TOP)
    self.title:DockMargin(0, 0, 0, ScreenScale(6))
    self.title:SetFont("marauth.ui.header")
    self.title:SetTextColor(MARAUTH_COLOR_WHITE)
    self.title:SetText(marauth.typography.LetterSpace(marauth.language:Get("barber.title")))
    self.title:SetAutoStretchVertical(true)

    self.actions = vgui.Create("Panel", self.body)
    self.actions:Dock(BOTTOM)
    self.actions:DockMargin(0, ScreenScale(6), 0, 0)
    self.actions:SetTall(ScreenScale(12))

    self.confirm = vgui.Create("marauth.button.action", self.actions)
    self.confirm:Dock(LEFT)
    self.confirm:SetWide(ScreenScale(38))
    self.confirm:SetLabel(marauth.language:Get("barber.button.apply"))
    self.confirm.DoClick = function() self:OnConfirm() end

    self.cancel = vgui.Create("marauth.button.action", self.actions)
    self.cancel:Dock(LEFT)
    self.cancel:DockMargin(ScreenScale(2), 0, 0, 0)
    self.cancel:SetWide(ScreenScale(38))
    self.cancel:SetLabel(marauth.language:Get("barber.button.cancel"))
    self.cancel.DoClick = function() self:Remove() end

    self.grooming = vgui.Create("marauth.create.grooming", self.body)
    self.grooming:Dock(TOP)
    self.grooming:SetOnChange(function() self:ApplyPreview() end)
end

--- Points the panel at a player and builds the choices their model actually offers.
---@realm client
---@param target Player The player being styled.
---@param bAdmin boolean Whether this was opened through the staff editor.
function PANEL:SetTarget(target, bAdmin)
    self.target = target
    self.bAdmin = bAdmin == true

    local character = IsValid(target) and target:GetCharacter() or nil
    if ( !istable(character) ) then self:Remove() return end

    self.title:SetText(marauth.typography.LetterSpace(self.bAdmin and marauth.language:Get("barber.title.admin", target:SteamName()) or marauth.language:Get("barber.title")))
    self.title:SizeToContents()

    self.grooming:SetContext(marauth.create:LookFromCharacter(character), {
        hair = character:GetHairStyle(),
        beard = character:GetBeardStyle(),
        hairColor = character:GetHairColor(),
    })

    self:ApplyPreview()
end

--- Returns the style currently picked, in the shape `barber.style` expects.
---@realm client
---@return table style `{ hair, beard, hairColor }`.
function PANEL:GetStyle()
    return self.grooming:GetStyle()
end

--- Mirrors the live player into the preview, then stamps the pending style over it. Mirroring rather than dressing from a look is deliberate: the subject is standing there wearing their actual clothes, and a restyle should be judged against them.
---@realm client
function PANEL:ApplyPreview()
    if ( !IsValid(self.preview) or !IsValid(self.target) ) then return end

    self.preview:SetPlayer(self.target)

    local style = self:GetStyle()
    marauth.appearance:ApplyHair(self.preview.Entity, {
        GetHairStyle = function() return style.hair or 0 end,
        GetBeardStyle = function() return style.beard or 0 end,
    })

    local colors = table.Copy(marauth.appearance:GetProxyColors(self.target) or {})
    if ( style.hairColor ) then
        colors[MARAUTH_APPEARANCE_PROXY_HAIR] = style.hairColor
    end

    self.preview:SetProxyColors(colors)
end

--- Submits the pending style. The server re-validates it against the target's own model, so this is a request rather than a change.
---@realm client
function PANEL:OnConfirm()
    if ( !IsValid(self.target) ) then self:Remove() return end

    local styleValue = self:GetStyle()

    net.Start("marauth.barber.style")
        net.WritePlayer(self.target)
        net.WriteTable(styleValue)
    net.SendToServer()

    self:Remove()
end

--- Splits the frame between the preview and the body, and frames the preview on the subject's head and shoulders.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    if ( !IsValid(self.frame) ) then return end

    local frameWidth = math.min(width - ScreenScale(64), ScreenScale(340))
    local frameHeight = math.min(height - ScreenScale(64), ScreenScale(240))
    local previewWidth = math.floor(frameWidth * 0.4)

    self.frame:SetSize(frameWidth, frameHeight)
    self.frame:Center()

    self.preview:SetPos(0, 0)
    self.preview:SetSize(previewWidth, frameHeight)
    self.preview:SetCamPos(Vector(46, 0, 66))
    self.preview:SetLookAt(Vector(0, 0, 64))

    self.body:SetPos(previewWidth, 0)
    self.body:SetSize(frameWidth - previewWidth, frameHeight)
    self.body:DockPadding(ScreenScale(8), ScreenScale(8), ScreenScale(8), ScreenScale(8))
end

--- Dims the world behind the panel.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    marauth.render.Draw(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_40)
end

vgui.Register("marauth.barber.panel", PANEL, "EditablePanel")
