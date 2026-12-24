--- A titled block in a form (`marauth.form.section`): a letterspaced header with a hairline rule running out to the right edge, optional body copy, and one content panel underneath. Sections size themselves to their children, so a content panel that changes height (a `marauth.tile.row` that has just wrapped onto another line) propagates upward without the owning page measuring anything by hand. `SetShown(false)` hides the header, the copy and the content together, which is how a step drops a choice its model cannot offer.
---@class marauth.form.section : Panel
---@field content Panel|nil The panel added through `SetContent` or `Add`.
local PANEL = {}

AccessorFunc(PANEL, "sTitle", "Title", FORCE_STRING)

--- Initialises an empty, shown section with no title, copy or content.
---@realm client
function PANEL:Init()
    self.bShown = true
    self.layoutHeight = -1

    self:SetTitle("")
end

--- Sets the header text, applying the letterspacing treatment once rather than on every frame.
---@realm client
---@param text string Header text.
function PANEL:SetTitle(text)
    self.sTitle = text or ""
    self.spacedTitle = marauth.typography.LetterSpace(marauth.language:Translate(self.sTitle))
end

--- Sets the wrapped body copy shown between the header and the content. Passing nil removes it.
---@realm client
---@param text string|nil Body copy, or nil to clear.
function PANEL:SetBody(text)
    if ( !isstring(text) or text == "" ) then
        if ( IsValid(self.body) ) then
            self.body:Remove()
            self.body = nil
        end

        return
    end

    if ( !IsValid(self.body) ) then
        self.body = vgui.Create("marauth.text", self)
        self.body:SetFont("marauth.ui.body")
        self.body:SetTextColor(MARAUTH_COLOR_WHITE_60)
        self.body:SetWrap(true)
        self.body:SetAutoStretchVertical(true)
    end

    self.body:SetText(text)
end

--- Adopts `panel` as the section's content. The content is positioned by the section's own layout rather than docked, so a content panel that measures itself (a tile row that has just wrapped onto another line) reports its height upward instead of being forced to one.
---@realm client
---@param panel Panel The content panel.
---@return Panel panel The same panel, for chaining.
function PANEL:SetContent(panel)
    if ( !IsValid(panel) ) then return panel end

    panel:SetParent(self)

    self.content = panel

    return panel
end

--- Creates a panel of `class` as the section's content and returns it.
---@realm client
---@param class string VGUI class name.
---@return Panel content The created content panel.
function PANEL:Add(class)
    return self:SetContent(vgui.Create(class, self))
end

--- Shows or hides the whole section, header and copy included. A hidden section reports zero height, so the sections under it close the gap.
---@realm client
---@param bShown boolean Whether the section is shown.
function PANEL:SetShown(bShown)
    self.bShown = bShown != false

    self:SetVisible(self.bShown)

    if ( IsValid(self.content) ) then
        self.content:SetVisible(self.bShown)
    end

    if ( IsValid(self.body) ) then
        self.body:SetVisible(self.bShown)
    end

    self.layoutHeight = -1
    self:InvalidateLayout()
end

--- True when the section is currently shown.
---@realm client
---@return boolean
function PANEL:IsShown()
    return self.bShown != false
end

--- The height the header band occupies, header text plus the gap under it.
---@realm client
---@return number height
function PANEL:GetHeaderHeight()
    return self.spacedTitle != "" and ScreenScale(9) or 0
end

--- Stacks the copy and the content under the header band and sizes the section to fit them, telling the parent to re-measure only when the total actually moved.
---@realm client
---@param width number Panel width in pixels.
function PANEL:PerformLayout(width)
    if ( !self:IsShown() ) then
        self:ApplyHeight(0)
        return
    end

    local y = self:GetHeaderHeight()

    if ( IsValid(self.body) ) then
        self.body:SetPos(0, y)
        self.body:SetWide(width)
        self.body:SizeToContentsY()

        y = y + self.body:GetTall() + ScreenScale(2)
    end

    if ( IsValid(self.content) ) then
        self.content:SetPos(0, y)
        self.content:SetWide(width)

        y = y + self.content:GetTall()
    end

    self:ApplyHeight(y)
end

--- Applies a computed height, telling the parent to re-measure only when the value moved.
---@realm client
---@param height number The height the section needs.
function PANEL:ApplyHeight(height)
    if ( self.layoutHeight == height ) then return end

    self.layoutHeight = height
    self:SetTall(height)

    local parent = self:GetParent()
    if ( IsValid(parent) ) then
        parent:InvalidateLayout()
    end
end

--- Draws the letterspaced header in the menu kit's section face and the hairline that runs from the end of the text toward the right edge, fading out before it gets there so it never reads as the top of a box.
---@realm client
---@param width number Panel width in pixels.
function PANEL:Paint(width)
    if ( self.spacedTitle == "" ) then return end

    local alpha = marauth.typography.GetRevealFrac(self)
    local baseline = self:GetHeaderHeight() - ScreenScale(4)

    surface.SetFont("marauth.kit.section")
    local textWidth = surface.GetTextSize(self.spacedTitle)

    draw.SimpleText(self.spacedTitle, "marauth.kit.section", 0, baseline, ColorAlpha(MARAUTH_COLOR_WHITE, 160 * alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local ruleX = textWidth + ScreenScale(4)
    if ( ruleX < width ) then
        marauth.render.DrawMaterial(0, ruleX, baseline, width - ruleX, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 40 * alpha), MARAUTH_MATERIAL_GRADIENT_LEFT)
    end
end

vgui.Register("marauth.form.section", PANEL, "Panel")
