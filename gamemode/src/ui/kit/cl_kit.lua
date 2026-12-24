---@class marauth.kit
--- The menu kit: one shared vocabulary for every F1 page that hosts sub-pages, lists and forms. Pages are boxless and mono: letterspaced captions, hairlines that fade out at both ends, ghost numerals, boxed-invert actions, and motion that is damped per frame rather than tweened. Anything built from these pieces looks and moves the same as everything else built from them, so a tab never needs its own fonts, buttons or scrollbars.
---@field memory table<string, string> Last selected page per shell memory key, kept for the session.
marauth.kit = marauth.kit or {}
marauth.kit.memory = marauth.kit.memory or {}

local kit = marauth.kit

--- Width, in `ScreenScale` units, below which a page should fold side-by-side layouts into a single column.
MARAUTH_KIT_COMPACT_WIDTH = 300

--- Widest a shell's column grows, in `ScreenScale` units, before it adds even gutters instead. The sub-tab strip and every page share this column, so labels and content line up.
MARAUTH_KIT_COLUMN_WIDTH = 400

--- Highest reveal index a builder stamps, so a long list finishes its cascade in about half a second instead of trickling in row by row.
MARAUTH_KIT_REVEAL_CAP = 12

--- Damping rate used by hover states and indicators. Higher is snappier.
MARAUTH_KIT_DAMP_FAST = 18

--- Damping rate used by page transitions and scrolling.
MARAUTH_KIT_DAMP_SMOOTH = 12

--- Frame-rate independent exponential approach. Converges the same distance per second at 30 and at 300 frames per second, which `Lerp(FrameTime() * k, ...)` does not.
---@realm client
---@param current number
---@param target number
---@param rate? number Convergence rate; defaults to `MARAUTH_KIT_DAMP_FAST`.
---@return number value
function kit.Damp(current, target, rate)
    local step = 1 - math.exp(-( rate or MARAUTH_KIT_DAMP_FAST ) * RealFrameTime())
    local value = current + ( target - current ) * step

    if ( math.abs(target - value) < 0.001 ) then
        return target
    end

    return value
end

--- Smoothstep over [0, 1], the easing every kit animation shares.
---@realm client
---@param frac number
---@return number eased
function kit.Ease(frac)
    frac = math.Clamp(frac, 0, 1)
    return frac * frac * ( 3 - 2 * frac )
end

--- Uppercases and letterspaces text. Call once at assignment and keep the result; never letterspace inside `Paint`.
---@realm client
---@param text string
---@return string spaced
function kit.Spaced(text)
    return marauth.typography.LetterSpace(tostring(text or ""))
end

--- Measures rendered text.
---@realm client
---@param text string
---@param font string
---@return number wide
---@return number tall
function kit.TextSize(text, font)
    surface.SetFont(font)
    return surface.GetTextSize(text or "")
end

--- The width a label needs to render whole, plus horizontal padding.
---@realm client
---@param text string Text as it will be painted.
---@param font string Font it will be painted in.
---@param padding? number Total horizontal padding; defaults to `ScreenScale(10)`.
---@return number wide
function kit.LabelWidth(text, font, padding)
    if ( !isstring(text) or text == "" ) then return 0 end

    return kit.TextSize(text, font) + ( padding or ScreenScale(10) )
end

--- Grows a panel to a width, never shrinking it, so a caller's width stays a minimum and the label decides the rest.
---@realm client
---@param panel Panel
---@param wide number
function kit.GrowToFit(panel, wide)
    if ( panel:GetWide() >= wide ) then return end

    panel:SetWide(wide)
end

--- Greedily breaks prose into lines that fit a width, honouring explicit newlines.
---@realm client
---@param text string
---@param font string
---@param maxWide number
---@return table lines Array of strings.
function kit.WrapText(text, font, maxWide)
    local lines = {}
    if ( !isstring(text) or text == "" ) then return lines end

    surface.SetFont(font)

    local paragraphs = string.Explode("\n", text)
    for p = 1, #paragraphs do
        local words = string.Explode(" ", paragraphs[p])
        local current = ""

        for i = 1, #words do
            local candidate = current == "" and words[i] or ( current .. " " .. words[i] )

            if ( surface.GetTextSize(candidate) <= maxWide ) then
                current = candidate
                continue
            end

            if ( current != "" ) then
                lines[#lines + 1] = current
            end

            current = kit.BreakWord(words[i], maxWide, lines)
        end

        lines[#lines + 1] = current
    end

    return lines
end

--- Splits a word too wide for a line across as many lines as it needs, appending every full piece to `lines` and returning the remainder to continue the line with. Expects the font already set.
---@realm client
---@param word string
---@param maxWide number
---@param lines table Lines to append full pieces to.
---@return string remainder
function kit.BreakWord(word, maxWide, lines)
    if ( surface.GetTextSize(word) <= maxWide ) then return word end

    local chars = {}
    if ( utf8.len(word) ) then
        for _, code in utf8.codes(word) do
            chars[#chars + 1] = utf8.char(code)
        end
    else
        for i = 1, #word do
            chars[#chars + 1] = string.sub(word, i, i)
        end
    end

    local piece = ""
    for i = 1, #chars do
        local char = chars[i]

        if ( piece != "" and surface.GetTextSize(piece .. char) > maxWide ) then
            lines[#lines + 1] = piece
            piece = char
        else
            piece = piece .. char
        end
    end

    return piece
end

--- Cuts text to fit a width, ending it with an ellipsis when it had to be cut.
---@realm client
---@param text string
---@param font string
---@param maxWide number
---@return string fitted
function kit.Ellipsize(text, font, maxWide)
    text = tostring(text or "")
    surface.SetFont(font)

    if ( surface.GetTextSize(text) <= maxWide ) then return text end
    if ( maxWide <= 0 ) then return "" end

    local low, high = 0, utf8.len(text) or #text
    while ( low < high ) do
        local mid = math.ceil(( low + high ) / 2)
        local candidate = kit.Substring(text, mid) .. "..."

        if ( surface.GetTextSize(candidate) <= maxWide ) then
            low = mid
        else
            high = mid - 1
        end
    end

    return kit.Substring(text, low) .. "..."
end

--- The first `count` characters of a UTF-8 string, falling back to bytes for strings that are not valid UTF-8.
---@realm client
---@param text string
---@param count number
---@return string
function kit.Substring(text, count)
    if ( count <= 0 ) then return "" end

    local offset = utf8.offset(text, count + 1)
    if ( !offset ) then return text end

    return string.sub(text, 1, offset - 1)
end

--- Whether a width, in pixels, is narrow enough that side-by-side layouts should fold into one column.
---@realm client
---@param wide number
---@return boolean bCompact
function kit.IsCompact(wide)
    return wide < ScreenScale(MARAUTH_KIT_COMPACT_WIDTH)
end

--- Stamps a panel into its parent's reveal cascade. Builders call this for you; call it yourself only for panels you add by hand.
---@realm client
---@param parent Panel The panel the cascade is counted on.
---@param panel Panel The panel to stamp.
function kit.Stamp(parent, panel)
    local index = parent.kitRevealCount or 0
    parent.kitRevealCount = index + 1

    if ( kit.IsSettled(parent) ) then
        panel.bKitRevealed = true
        return
    end

    marauth.typography.SetRevealIndex(panel, math.min(index, MARAUTH_KIT_REVEAL_CAP))
end

--- Whether a panel or one of its ancestors is being rebuilt in place, in which case new content appears at once instead of cascading in.
---@realm client
---@param panel Panel
---@return boolean
function kit.IsSettled(panel)
    while ( IsValid(panel) ) do
        if ( panel.kitSettled ) then return true end

        panel = panel:GetParent()
    end

    return false
end

--- Restarts a parent's reveal cascade and section numbering, for a page that is rebuilt in place.
---@realm client
---@param parent Panel
function kit.ResetCounters(parent)
    parent.kitRevealCount = 0
    parent.kitSectionCount = 0
end

--- Reveal fraction of a stamped panel, eased; unstamped panels read as fully revealed.
---@realm client
---@param panel Panel
---@return number frac
function kit.Reveal(panel)
    return marauth.typography.GetRevealFrac(panel)
end

--- Fades a stamped panel, children included, in with its reveal cascade. Call from `Think`; returns the eased fraction so `Paint` can add the upward slide.
---@realm client
---@param panel Panel
---@return number frac
function kit.ApplyReveal(panel)
    if ( !panel.fRevealStart or panel.bKitRevealed ) then return 1 end

    local frac = kit.Reveal(panel)
    panel:SetAlpha(255 * frac)

    if ( frac >= 1 ) then
        panel.bKitRevealed = true
    end

    return frac
end

--- Advances and returns a panel's damped hover fraction. Every kit control eases its hover through this, so they all respond at one speed.
---@realm client
---@param panel Panel
---@param bActive boolean Whether the hover state should be on.
---@param rate? number Damping rate; defaults to `MARAUTH_KIT_DAMP_FAST`.
---@return number frac
function kit.Hover(panel, bActive, rate)
    panel.kitHover = kit.Damp(panel.kitHover or 0, bActive and 1 or 0, rate)
    return panel.kitHover
end

--- Draws a horizontal hairline that fades out at both ends, so a rule never reads as the edge of a box.
---@realm client
---@param x number
---@param y number
---@param wide number
---@param color? Color Defaults to a faint white.
function kit.Rule(x, y, wide, color)
    if ( wide <= 0 ) then return end

    marauth.render.DrawMaterial(0, x, y, wide, 1, color or MARAUTH_COLOR_WHITE_10, MARAUTH_MATERIAL_GRADIENT_HORIZONTAL)
end

--- Draws a vertical hairline that fades out at both ends.
---@realm client
---@param x number
---@param y number
---@param tall number
---@param color? Color Defaults to a faint white.
function kit.RuleVertical(x, y, tall, color)
    if ( tall <= 0 ) then return end

    marauth.render.DrawMaterial(0, x, y, 1, tall, color or MARAUTH_COLOR_WHITE_10, MARAUTH_MATERIAL_GRADIENT_VERTICAL)
end

--- Strokes a whole circle, drawn inward from its outer radius.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param radius number Outer radius in pixels.
---@param thickness number Stroke width in pixels.
---@param color Color
function kit.Ring(cx, cy, radius, thickness, color)
    if ( radius <= 0 or color.a <= 0 ) then return end

    marauth.render().Circle(cx, cy, radius * 2):Outline(thickness):Color(color):Draw()
end

--- Strokes part of a circle, starting at a screen angle measured clockwise from +X (so 270 is the top) and sweeping clockwise. The arc shader cannot wrap across its zero angle, so the arc is rotated to start exactly there.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param radius number Outer radius in pixels.
---@param thickness number Stroke width in pixels.
---@param from number Start angle in degrees.
---@param span number Sweep in degrees.
---@param color Color
function kit.Arc(cx, cy, radius, thickness, from, span, color)
    if ( span <= 0 or radius <= 0 or color.a <= 0 ) then return end

    if ( span >= 359.9 ) then
        kit.Ring(cx, cy, radius, thickness, color)
        return
    end

    marauth.render().Circle(cx, cy, radius * 2):Outline(thickness):Rotation(( 360 - from % 360 ) % 360):StartAngle(0):EndAngle(span):Color(color):Draw()
end

--- Lifts a muted palette colour toward full brightness, for a stroke that has to read as a colour on the dark menu rather than as a shade of grey.
---@realm client
---@param color Color
---@param amount? number Brightness multiplier, default 1.5.
---@return Color
function kit.Lift(color, amount)
    amount = amount or 1.5

    return Color(math.min(255, color.r * amount), math.min(255, color.g * amount), math.min(255, color.b * amount), color.a)
end

--- Draws a plain one-pixel line along a panel's bottom edge.
---@realm client
---@param wide number
---@param tall number
---@param color? Color Defaults to a faint white.
function kit.HairlineBottom(wide, tall, color)
    marauth.render.Draw(0, 0, tall - 1, wide, 1, color or MARAUTH_COLOR_WHITE_05)
end

--- Draws a one-pixel frame around a region.
---@realm client
---@param wide number
---@param tall number
---@param color? Color Defaults to a faint white.
function kit.Frame(wide, tall, color)
    marauth.render.DrawOutlined(0, 0, 0, wide, tall, color or MARAUTH_COLOR_WHITE_10, 1)
end

--- Draws a hover wash that sweeps in from the left edge as `frac` rises, the shared highlight for rows and list items. It is a flat fill rather than a gradient because a gradient this faint bands visibly.
---@realm client
---@param wide number
---@param tall number
---@param frac number Hover fraction in [0, 1].
---@param alpha? number Peak alpha of the wash; defaults to 10.
function kit.Wash(wide, tall, frac, alpha)
    if ( frac <= 0.001 ) then return end

    marauth.render.Draw(0, 0, 0, math.floor(wide * kit.Ease(frac)), tall, Color(255, 255, 255, ( alpha or 10 ) * frac))
end

--- Highest dock-order slot handed out before a container's children are renumbered from 1.
MARAUTH_KIT_ORDER_LIMIT = 10000

--- Pins a container's children to the order they were added in. Docking follows z-order, and the engine moves a panel to the front when it takes focus, so a focused text field would otherwise drop to the bottom of its column on the next layout. Each child gets a rising z-position as it is added; the numbers are compacted once they grow large.
---@realm client
---@param container Panel
function kit.KeepDockOrder(container)
    container.kitOrder = 0
    container.OnChildAdded = kit.AssignDockOrder
end

--- Gives a newly added child the next dock-order slot in its container.
---@realm client
---@param container Panel
---@param child Panel
function kit.AssignDockOrder(container, child)
    container.kitOrder = ( container.kitOrder or 0 ) + 1

    if ( container.kitOrder > MARAUTH_KIT_ORDER_LIMIT ) then
        kit.CompactDockOrder(container)
        container.kitOrder = container.kitOrder + 1
    end

    child:SetZPos(container.kitOrder)
end

--- Renumbers a container's children from 1 in their current order.
---@realm client
---@param container Panel
function kit.CompactDockOrder(container)
    local children = container:GetChildren()

    table.sort(children, function(a, b)
        return a:GetZPos() < b:GetZPos()
    end)

    for i = 1, #children do
        children[i]:SetZPos(i)
    end

    container.kitOrder = #children
end

--- Attaches the shared tooltip to a panel. Anything that is not self-evident from its own label should carry one.
---@realm client
---@param panel Panel
---@param title string Heading displayed in bold.
---@param body? string Explanatory copy, wrapped on display.
---@return Panel panel The same panel, for chaining.
function kit.Tip(panel, title, body)
    if ( !IsValid(panel) ) then return panel end

    title = marauth.language:Translate(title)
    body = marauth.language:Translate(body)

    local text = isstring(body) and body != "" and ( title .. "\n" .. body ) or title

    panel:SetTooltip(text)
    panel:SetTooltipDelay(0.2)

    return panel
end

--- Formats a unix timestamp as a coarse relative age ("just now", "12m ago", "3h ago", "2d ago").
---@realm client
---@param time number Unix timestamp.
---@return string
function kit.RelativeTime(time)
    local elapsed = os.time() - ( tonumber(time) or 0 )
    if ( elapsed < 60 ) then return marauth.language:Get("kit.age.now") end
    if ( elapsed < 3600 ) then return marauth.language:Get("kit.age.minutes", math.floor(elapsed / 60)) end
    if ( elapsed < 86400 ) then return marauth.language:Get("kit.age.hours", math.floor(elapsed / 3600)) end

    return marauth.language:Get("kit.age.days", math.floor(elapsed / 86400))
end

--- Plays an interface sound through the local player.
---@realm client
---@param sound string|nil
---@param volume? number
function kit.PlaySound(sound, volume)
    if ( !isstring(sound) or sound == "" ) then return end
    if ( !IsValid(marauth.client) ) then return end

    marauth.client:EmitSound(sound, 75, 100, volume or 1, CHAN_STATIC)
end
