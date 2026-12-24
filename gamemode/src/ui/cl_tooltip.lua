---@class marauth.tooltip
--- Shared text layout and painting for Derma and world tooltips; a blank line starts a divided detail section.
marauth.tooltip = marauth.tooltip or {}

-- Seconds the entrance and exit transitions take.
local REVEAL_TIME = 0.16
local FADE_TIME = 0.1

-- Rate at which the card chases the cursor; higher follows more tightly.
local FOLLOW_RATE = 28

--- Wraps a paragraph, including long unbroken UTF-8 words, to the available width.
---@realm client
---@param text string Paragraph to wrap.
---@param font string Font to measure with.
---@param width number Maximum line width in pixels.
---@return string[] lines The wrapped lines.
function marauth.tooltip:Wrap(text, font, width)
    surface.SetFont(font)

    local lines = {}
    local line = ""

    for word in string.gmatch(text, "%S+") do
        local candidate = line == "" and word or line .. " " .. word

        if ( surface.GetTextSize(candidate) <= width ) then
            line = candidate
        else
            if ( line != "" ) then
                lines[#lines + 1] = line
            end

            line = ""

            for _, code in utf8.codes(word) do
                local character = utf8.char(code)

                if ( line != "" and surface.GetTextSize(line .. character) > width ) then
                    lines[#lines + 1] = line
                    line = ""
                end

                line = line .. character
            end
        end
    end

    if ( line != "" ) then
        lines[#lines + 1] = line
    end

    return lines
end

--- Measures plain text without interpreting markup; the first line is the title.
---@realm client
---@param text string Tooltip text; a blank line starts the detail section.
---@return table layout Rows, size and padding consumed by `Draw`.
function marauth.tooltip:Build(text)
    local pad = math.max(3, ScreenScale(2))
    local width = math.max(1, math.min(ScreenScale(94), ScrW() - pad * 4))
    local layout = { rows = {}, width = 0, height = pad, pad = pad }
    local bDetails = false

    for index, paragraph in ipairs(string.Explode("\n", text or "")) do
        if ( paragraph == "" and index > 1 ) then
            bDetails = true
            layout.rows[#layout.rows + 1] = { y = layout.height + pad * 0.5, bDivider = true }
            layout.height = layout.height + pad + 1
        else
            local font = index == 1 and "marauth.tooltip.title" or ( bDetails and "marauth.tooltip.detail" or "marauth.tooltip.body" )

            for _, line in ipairs(self:Wrap(language.GetPhrase(string.gsub(paragraph, "^#", "")), font, width)) do
                local lineWidth, lineHeight = surface.GetTextSize(line)

                layout.rows[#layout.rows + 1] = { text = line, font = font, y = layout.height }
                layout.width = math.max(layout.width, lineWidth)
                layout.height = layout.height + lineHeight
            end
        end
    end

    layout.width = math.ceil(layout.width + pad * 2)
    layout.height = math.ceil(layout.height + pad)

    return layout
end

--- Paints the compact translucent card at a panel-local or screen position.
---@realm client
---@param layout table Layout returned by `Build`.
---@param x number Left edge.
---@param y number Top edge.
function marauth.tooltip:Draw(layout, x, y)
    marauth.render.Draw(2, x, y, layout.width, layout.height, MARAUTH_COLOR_TOOLTIP_BACKGROUND)

    for _, row in ipairs(layout.rows) do
        if ( row.bDivider ) then
            marauth.render.Draw(0, x + layout.pad, y + row.y, layout.width - layout.pad * 2, math.max(1, ScreenScale(0.5)), MARAUTH_COLOR_WHITE_40)
        else
            draw.SimpleText(row.text, row.font, x + layout.pad, y + row.y, row.font == "marauth.tooltip.body" and MARAUTH_COLOR_TOOLTIP_BODY or MARAUTH_COLOR_WHITE)
        end
    end
end

--- Returns the eased entrance opacity and movement fraction after the hover delay.
---@realm client
---@param elapsed number Seconds since the reveal began.
---@return number fraction Eased fraction in [0, 1].
function marauth.tooltip:GetReveal(elapsed)
    local fraction = math.Clamp(elapsed / REVEAL_TIME, 0, 1)

    return 1 - ( 1 - fraction ) ^ 3
end

--- Returns the remaining opacity during the short exit transition.
---@realm client
---@param elapsed number Seconds since closing began.
---@return number fraction Remaining opacity in [0, 1].
function marauth.tooltip:GetFade(elapsed)
    return 1 - math.Clamp(elapsed / FADE_TIME, 0, 1)
end

-- The stock `DTooltip` is patched in place, so every Derma tooltip in the game uses the framework card.
local PANEL = vgui.GetControlTable("DTooltip")

--- Stores text separately from DLabel so its stock text painter cannot draw over the card.
---@realm client
---@param text string Tooltip text.
function PANEL:SetText(text)
    self.tooltipText = isstring(text) and text or ""
    self.tooltipLayout = nil

    self:InvalidateLayout()
end

--- Preserves embedded tooltip panels and caches text measurement until text or resolution changes.
---@realm client
function PANEL:PerformLayout()
    if ( IsValid(self.Contents) ) then
        local pad = ScreenScale(2)

        self:SetSize(self.Contents:GetWide() + pad * 2, self.Contents:GetTall() + pad * 2)
        self.Contents:SetPos(pad, pad)
        self.Contents:SetVisible(true)

        return
    end

    if ( !self.tooltipLayout or self.tooltipScreenW != ScrW() or self.tooltipScreenH != ScrH() ) then
        self.tooltipLayout = marauth.tooltip:Build(self.tooltipText)
        self.tooltipScreenW = ScrW()
        self.tooltipScreenH = ScrH()
    end

    self:SetSize(self.tooltipLayout.width, self.tooltipLayout.height)
end

--- Starts a tooltip after the target's configured hover delay without delayed callbacks that can revive a closed card.
---@realm client
---@param panel Panel The panel the tooltip belongs to.
function PANEL:OpenForPanel(panel)
    self.TargetPanel = panel
    self.OpenDelay = isnumber(panel.numTooltipDelay) and panel.numTooltipDelay or GetConVar("tooltip_delay"):GetFloat()
    self.tooltipRevealAt = SysTime() + math.max(0, self.OpenDelay)
    self.tooltipCloseAt = nil
    self.tooltipFraction = 0
    self.tooltipX = nil
    self.tooltipY = nil

    self:SetSkin(panel:GetSkin().Name)
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
    self:SetAlpha(0)
    self:SetVisible(true)
    self:PositionTooltip()
end

--- Releases reusable custom contents before removing their tooltip wrapper.
---@realm client
function PANEL:FinishClose()
    if ( !self.DeleteContentsOnClose and IsValid(self.Contents) ) then
        self.Contents:SetVisible(false)
        self.Contents:SetParent(nil)
    end

    self:Remove()
end

--- Fades text cards out in place; embedded panels are released immediately for safe reuse.
---@realm client
function PANEL:Close()
    if ( self.tooltipCloseAt ) then return end

    if ( IsValid(self.Contents) or !self.tooltipRevealAt or SysTime() <= self.tooltipRevealAt ) then
        self:FinishClose()

        return
    end

    self.tooltipCloseAt = SysTime()
    self.tooltipCloseAlpha = self:GetAlpha()
end

--- Updates entrance, exit and cursor motion without creating panel timers.
---@realm client
function PANEL:Think()
    if ( self.tooltipCloseAt ) then
        local fraction = marauth.tooltip:GetFade(SysTime() - self.tooltipCloseAt)
        self:SetAlpha(self.tooltipCloseAlpha * fraction)

        if ( fraction <= 0 ) then
            self:FinishClose()
        end

        return
    end

    if ( !self.tooltipRevealAt ) then return end

    if ( !IsValid(self.TargetPanel) or !self.TargetPanel:IsVisible() ) then
        self:Close()

        return
    end

    local text = self.TargetPanel:GetTooltip()
    if ( !IsValid(self.Contents) and isstring(text) and text != self.tooltipText ) then
        self:SetText(text)
    end

    self.tooltipFraction = marauth.tooltip:GetReveal(SysTime() - self.tooltipRevealAt)

    self:SetAlpha(255 * self.tooltipFraction)
    self:PositionTooltip()
end

--- Follows the cursor smoothly, settles upward on reveal, and flips against the screen edges.
---@realm client
function PANEL:PositionTooltip()
    if ( self.tooltipCloseAt ) then return end

    if ( !IsValid(self.TargetPanel) ) then
        self:Close()

        return
    end

    self:PerformLayout()

    local x, y = input.GetCursorPos()
    local gap = ScreenScale(3)
    local width, height = self:GetSize()

    if ( x + gap + width > ScrW() ) then
        x = x - width - gap
    else
        x = x + gap
    end

    if ( y + gap + height > ScrH() ) then
        y = y - height - gap
    else
        y = y + gap
    end

    local fraction = 1 - math.exp(-RealFrameTime() * FOLLOW_RATE)
    self.tooltipX = Lerp(fraction, self.tooltipX or x, x)
    self.tooltipY = Lerp(fraction, self.tooltipY or y, y)

    local settle = ScreenScale(2) * ( 1 - ( self.tooltipFraction or 0 ) )
    self:SetPos(math.Clamp(self.tooltipX, 0, math.max(0, ScrW() - width)), math.Clamp(self.tooltipY + settle, 0, math.max(0, ScrH() - height)))
end

--- Draws the shared card; panel alpha also animates embedded content.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
---@return boolean bHandled Always true, so the stock skin painter is skipped.
function PANEL:Paint(width, height)
    if ( IsValid(self.Contents) ) then
        marauth.render.Draw(2, 0, 0, width, height, MARAUTH_COLOR_TOOLTIP_BACKGROUND)
    elseif ( self.tooltipLayout ) then
        marauth.tooltip:Draw(self.tooltipLayout, 0, 0)
    end

    return true
end
