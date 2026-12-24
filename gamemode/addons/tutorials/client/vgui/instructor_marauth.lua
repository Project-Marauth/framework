local INSTRUCTOR = marauth.tutorial.instructor

marauth.fonts:Create("marauth.instructor.eyebrow", "DIN Pro Bold", 7)
marauth.fonts:Create("marauth.instructor.title", "DIN Pro Light", 14)
marauth.fonts:Create("marauth.instructor.detail", "DIN Pro Regular", 9)

--- Returns the progression cinematic's cubic reveal at instructor-sized timings.
local function Reveal(age, delay, duration)
    local fraction = math.Clamp((age - delay) / duration, 0, 1)

    return 1 - (1 - fraction) ^ 3
end

--- Draws the same soft text shadow used by the crafting skill advancement cinematic.
local function PaintTextShadow(text, font, x, y, alpha)
    surface.SetFont(font)

    local width, height = surface.GetTextSize(text)

    marauth.render.Rect(x - width * 0.5, y - height * 0.5 + ScreenScale(0.5), width, height):Rad(height):Color(ColorAlpha(MARAUTH_COLOR_BLACK, alpha * 0.45)):Shadow(ScreenScale(3.4), ScreenScale(0.5), 0, 0, true):Draw()
end

--- Caches wrapped copy and title glyphs independently of animated paint state.
function INSTRUCTOR:GetMarauthLayout(locator, caption)
    local data = locator.data
    local title = isstring(data.title) and marauth.language:Translate(data.title) or ""
    local detail = caption
    local width = math.min(ScreenScale(145), ScrW() * 0.34)
    local eyebrow = data.bGuide and marauth.language:Get("tutorials.eyebrow.guide") or marauth.language:Get("tutorials.eyebrow.guidance")

    local captionLength = utf8.len(caption)

    if ( !utf8.len(title) ) then
        title = ""
    end

    if ( title == "" and captionLength and captionLength <= 72 and !caption:find("\n", 1, true) ) then
        title = caption
        detail = ""
    end

    local key = title .. "\0" .. detail .. "\0" .. eyebrow .. width .. ":" .. ScrH()

    if ( locator.marauthLayout and locator.marauthLayout.key == key ) then
        return locator.marauthLayout
    end

    local titleLines = title != "" and marauth.tooltip:Wrap(title, "marauth.instructor.title", width) or {}
    local detailLines = detail != "" and marauth.tooltip:Wrap(detail, "marauth.instructor.detail", width) or {}
    local titleHeight = draw.GetFontHeight("marauth.instructor.title")
    local detailHeight = draw.GetFontHeight("marauth.instructor.detail")
    local glyphLines, contentWidth = {}, ScreenScale(75)

    surface.SetFont("marauth.instructor.title")

    for _, line in ipairs(titleLines) do
        local entry = {glyphs = {}, width = 0}

        for _, codepoint in utf8.codes(line) do
            local text = utf8.char(codepoint)
            local glyphWidth = surface.GetTextSize(text)

            entry.glyphs[#entry.glyphs + 1] = {text = text, width = glyphWidth}
            entry.width = entry.width + glyphWidth
        end

        entry.text = line
        glyphLines[#glyphLines + 1] = entry
        contentWidth = math.max(contentWidth, entry.width)
    end

    surface.SetFont("marauth.instructor.detail")

    for _, line in ipairs(detailLines) do
        contentWidth = math.max(contentWidth, surface.GetTextSize(line))
    end

    local contentHeight = #titleLines * titleHeight + #detailLines * detailHeight

    if ( #titleLines > 0 and #detailLines > 0 ) then
        contentHeight = contentHeight + ScreenScale(3)
    end

    local controlHeight = data.onscreen_icon == "use_binding" and draw.GetFontHeight("marauth.instructor.binding") + ScreenScale(3) or ScreenScale(12)

    locator.marauthLayout = {
        key = key,
        eyebrow = marauth.typography.LetterSpace(eyebrow),
        titles = glyphLines,
        details = detailLines,
        titleHeight = titleHeight,
        detailHeight = detailHeight,
        contentHeight = contentHeight,
        width = math.min(contentWidth, width),
        controlHeight = controlHeight,
        height = contentHeight + ScreenScale(22) + controlHeight,
    }

    return locator.marauthLayout
end

--- Reveals an instructor heading between fine rules that grow outward like the skill advancement modal.
function INSTRUCTOR:PaintMarauthRules(layout, age, x, y, color)
    surface.SetFont("marauth.instructor.eyebrow")

    local gap = surface.GetTextSize(layout.eyebrow) * 0.5 + ScreenScale(5)
    local width = math.max(ScreenScale(12), layout.width * 0.5 - gap)
    local reveal = Reveal(age, 0, 0.55)
    local sweep = Reveal(age, 0.15, 1.1)
    local glintWidth = ScreenScale(4) * (1 - sweep)
    local ruleColor = ColorAlpha(color, color.a * 0.3)
    local glintColor = ColorAlpha(MARAUTH_COLOR_WHITE, color.a * (1 - sweep) * 0.65)

    marauth.render.Draw(0, x - gap - width * reveal, y, width * reveal, 1, ruleColor)
    marauth.render.Draw(0, x + gap, y, width * reveal, 1, ruleColor)
    marauth.render.Draw(0, x - gap - width * reveal * sweep - glintWidth, y, glintWidth, 1, glintColor)
    marauth.render.Draw(0, x + gap + width * reveal * sweep, y, glintWidth, 1, glintColor)

    PaintTextShadow(layout.eyebrow, "marauth.instructor.eyebrow", x, y, color.a * reveal)
    draw.SimpleText(layout.eyebrow, "marauth.instructor.eyebrow", x, y, ColorAlpha(color, color.a * 0.65 * reveal), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Reveals title glyphs with the modal's staggered upward motion and settling tracking.
function INSTRUCTOR:PaintMarauthTitle(layout, age, x, y, alpha)
    local tracking = ScreenScale(0.6) * (1 - Reveal(age, 0.08, 0.65))
    local index = 0

    for _, line in ipairs(layout.titles) do
        local left = x - (line.width + tracking * (#line.glyphs - 1)) * 0.5

        PaintTextShadow(line.text, "marauth.instructor.title", x, y, alpha * Reveal(age, 0.08, 0.55))

        for _, glyph in ipairs(line.glyphs) do
            local reveal = Reveal(age, 0.08 + index * 0.012, 0.35)

            draw.SimpleText(glyph.text, "marauth.instructor.title", left, y + ScreenScale(3) * (1 - reveal), ColorAlpha(MARAUTH_COLOR_WHITE, alpha * reveal), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

            left = left + glyph.width + tracking
            index = index + 1
        end

        y = y + layout.titleHeight
    end
end

--- Draws compact centered guidance using the crafting cinematic's typography and motion without an opaque card.
function INSTRUCTOR:DrawMarauthLocator(locator, x, y, size, color, bOffscreen, bOccluded)
    local data = locator.data
    local layout = self:GetMarauthLayout(locator, self:GetCaption(data))
    local age = CurTime() - locator.startedAt
    local top = y - layout.height * 0.5
    local titleY = top + ScreenScale(11) + layout.titleHeight * 0.5
    local detailY = top + ScreenScale(11) + #layout.titles * layout.titleHeight + layout.detailHeight * 0.5
    local bCaption = !bOccluded or data.force_caption or data.show_when_occluded or bit.band(data.flags, 1024) != 0

    if ( #layout.titles > 0 and #layout.details > 0 ) then
        detailY = detailY + ScreenScale(3)
    end

    if ( bCaption ) then
        self:PaintMarauthRules(layout, age, x, top + ScreenScale(3), color)
        self:PaintMarauthTitle(layout, age, x, titleY, color.a)

        for index, line in ipairs(layout.details) do
            local reveal = Reveal(age, 0.25 + (index - 1) * 0.04, 0.35)
            local lineY = detailY + (index - 1) * layout.detailHeight + ScreenScale(2) * (1 - reveal)

            PaintTextShadow(line, "marauth.instructor.detail", x, lineY, color.a * reveal)
            draw.SimpleText(line, "marauth.instructor.detail", x, lineY, ColorAlpha(color, color.a * 0.8 * reveal), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        end
    end

    local icon = bOffscreen and data.offscreen_icon or data.onscreen_icon
    local controlY = top + ScreenScale(17) + layout.contentHeight + layout.controlHeight * 0.5
    local controlAlpha = color.a * Reveal(age, 0.45, 0.35)

    if ( icon == "use_binding" ) then
        local binding = self:GetBinding(data)

        surface.SetFont("marauth.instructor.binding")

        local width = math.max(ScreenScale(12), surface.GetTextSize(binding) + ScreenScale(8))
        local height = draw.GetFontHeight("marauth.instructor.binding") + ScreenScale(3)

        marauth.render.Rect(x - width * 0.5, controlY - height * 0.5, width, height):Rad(1):Color(Color(0, 0, 0, controlAlpha * 0.3)):Shadow(ScreenScale(2.4), ScreenScale(0.5), 0, 0, true):Draw()
        marauth.render.DrawOutlined(1, x - width * 0.5, controlY - height * 0.5, width, height, ColorAlpha(color, controlAlpha * 0.45), 1)
        draw.SimpleText(binding, "marauth.instructor.binding", x, controlY, ColorAlpha(MARAUTH_COLOR_WHITE, controlAlpha * 0.9), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    elseif ( icon != "icon_none" ) then
        self:DrawIcon(icon, x, controlY, math.min(size * 0.45, ScreenScale(12)), ColorAlpha(color, controlAlpha * 0.75))
    end
end
