--- Panel that renders a `marauth.markup` body wrapped to its width (`marauth.text.markup`) and sizes its height to the parsed result, telling its parent to re-layout when that height changes.
---@class marauth.text.markup : DPanel
local PANEL = {}

--- Initialises the panel with an empty body in the framework text font and colour.
---@realm client
function PANEL:Init()
    self.markupFont = "marauth.text"
    self.markupColor = MARAUTH_COLOR_WHITE
    self.markupText = ""
end

--- Sets the markup contents.
---@realm client
---@param text string Raw markup body (may contain `<font>`/`<color>` tags).
---@param font? string Default font name; falls back to `marauth.text`.
---@param color? Color Default text color; falls back to `MARAUTH_COLOR_WHITE`.
function PANEL:SetMarkupText(text, font, color)
    self.markupText = isstring(text) and text or ""
    self.markupFont = font or self.markupFont or "marauth.text"
    self.markupColor = color or self.markupColor or MARAUTH_COLOR_WHITE
    self.markup = nil

    self:InvalidateLayout()
end

--- Returns the raw markup body currently set on the panel.
---@realm client
---@return string text Raw markup text last passed to `SetMarkupText`.
function PANEL:GetMarkupText()
    return self.markupText
end

--- Sets the panel height, asking the parent to re-layout when it actually changed.
---@realm client
---@param height number The new height in pixels.
function PANEL:ApplyHeight(height)
    if ( self:GetTall() == height ) then return end

    self:SetTall(height)

    local parent = self:GetParent()
    if ( IsValid(parent) ) then
        parent:InvalidateLayout()
    end
end

--- Re-parses the body when the panel width changes.
---@realm client
---@param newWidth number The new panel width.
function PANEL:OnSizeChanged(newWidth)
    if ( self.markup and self.markup:GetMaxWidth() != newWidth ) then
        self:InvalidateLayout()
    end
end

--- Parses the body against the current width and fits the panel height to it. An empty body collapses the panel to zero height.
---@realm client
---@param width number The panel width in pixels.
function PANEL:PerformLayout(width)
    if ( !isstring(self.markupText) or self.markupText == "" ) then
        self.markup = nil
        self:ApplyHeight(0)

        return
    end

    if ( width < 16 ) then return end

    if ( !self.markup or self.markup:GetMaxWidth() != width ) then
        local color = self.markupColor or MARAUTH_COLOR_WHITE
        local body = string.format("<font=%s><color=%d,%d,%d>%s</color></font>", self.markupFont, color.r, color.g, color.b, self.markupText)

        self.markup = marauth.markup:Parse(body, width)
    end

    self:ApplyHeight(self.markup:GetHeight())
end

--- Draws the parsed markup at the panel origin.
---@realm client
function PANEL:Paint()
    if ( !self.markup ) then return end

    self.markup:draw(0, 0)
end

vgui.Register("marauth.text.markup", PANEL, "DPanel")
