--- The creator's navigation (`marauth.create.footer`): BACK as a plain text link at the left of the column, hidden on the first tab, and CONTINUE, or BEGIN on the last tab, at the right, with the line that says why it is unavailable beside it. Steps report their own readiness through `Validate`; the footer is the only thing that presents it, so no step builds buttons of its own.
---@class marauth.create.footer : Panel
---@realm client

local PANEL = {}

AccessorFunc(PANEL, "fnBack", "OnBack")
AccessorFunc(PANEL, "fnNext", "OnNext")

--- Builds the back link and the forward button.
---@realm client
function PANEL:Init()
    self.back = vgui.Create("marauth.select.link", self)
    self.back:SetLink(marauth.language:Get("character.action.back"), "chevron-left")
    self.back:SetClickSound(MARAUTH_SOUNDS_UI_BACK)
    self.back:SetCallback(function() self:Dispatch(self:GetOnBack()) end)

    self.next = vgui.Create("marauth.kit.action", self)
    self.next:SetAction(marauth.language:Get("character.action.continue"))
    self.next:SetPrimary(true)
    self.next:SetCallback(function() self:Dispatch(self:GetOnNext()) end)

    self.reasonAlpha = 0
end

--- Calls a navigation callback if one was set.
---@realm client
---@param callback fun()|nil The callback to run.
function PANEL:Dispatch(callback)
    if ( !isfunction(callback) ) then return end

    callback()
end

--- Shows or hides the back link.
---@realm client
---@param bVisible boolean
function PANEL:SetBackVisible(bVisible)
    self.back:SetVisible(bVisible == true)
end

--- Sets the label on the button, so the last tab can read BEGIN rather than CONTINUE.
---@realm client
---@param text string Button label.
function PANEL:SetNextLabel(text)
    self.next:SetAction(text)
    self:InvalidateLayout()
end

--- Sets whether the button is available and, when it is not, the sentence (or `@key` phrase reference) explaining why. The reason is shown rather than withheld until a click, so the player is never left guessing which field is holding them up. The button stays clickable while locked-looking, so a click still answers with the reason and the refusal cue.
---@realm client
---@param bEnabled boolean Whether the step may be left.
---@param reason? string Sentence, or `@key` phrase reference, shown beside the button while disabled.
function PANEL:SetState(bEnabled, reason)
    self.bBlocked = !bEnabled
    self.next:SetPrimary(bEnabled)

    if ( !bEnabled and isstring(reason) ) then
        self.reason = reason
    end
end

--- Places the back link at the left end and the button at the right, the button at least a fixed width so it does not jump as its label changes.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    local buttonHeight = math.min(ScreenScale(12), height)

    self.next:SetTall(buttonHeight)
    self.next:SetWide(ScreenScale(56))
    self.next:FitToLabel()
    self.next:SetPos(width - self.next:GetWide(), math.floor(( height - buttonHeight ) / 2))

    self.back:SetPos(0, math.floor(( height - self.back:GetTall() ) / 2))
end

--- Fades the reason line in while the step is blocked and out once it is not.
---@realm client
function PANEL:Think()
    self.reasonAlpha = marauth.kit.Damp(self.reasonAlpha, self.bBlocked and 1 or 0)
end

--- Draws the reason line to the left of the button.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    if ( self.reasonAlpha <= 0.01 or !isstring(self.reason) ) then return end

    local kit = marauth.kit
    local right = self.next:GetX() - ScreenScale(6)
    local left = self.back:IsVisible() and self.back:GetX() + self.back:GetWide() + ScreenScale(6) or 0
    local text = kit.Ellipsize(marauth.language:Translate(self.reason), "marauth.kit.small", right - left)

    draw.SimpleText(text, "marauth.kit.small", right, self.next:GetY() + self.next:GetTall() / 2, ColorAlpha(MARAUTH_COLOR_WHITE, 140 * self.reasonAlpha), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.create.footer", PANEL, "Panel")
