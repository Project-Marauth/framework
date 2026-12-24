--- Client wheel: opened while the action key is held, steered by mouse movement rather than a cursor, cycled with the scroll wheel, played on release. Laid out as a ring of slices around a readout disc and drawn in the framework's cinematic-mono treatment: black glass slices, a boxed-invert highlight, letterspaced captions, a hairline ring and a ghost slice numeral.
---@realm client

local WHEEL = marauth.actionwheel

local OUTER_RADIUS = 92
local INNER_RADIUS = 40
local CENTER_RADIUS = 35
local RING_OFFSET = 4
local HOVER_PUSH = 3
local SEGMENT_GAP = 1.6
local DEADZONE = 10
local CURSOR_DOT = 2.2

local FADE_SPEED = 10
local HOVER_SPEED = 14
local REVEAL_STAGGER = 0.025
local REVEAL_LENGTH = 0.15

local IDLE_FILL_ALPHA = 150
local HOVER_FILL_ALPHA = 235
local DIM_ALPHA = 110

local HINT_TEXT = "actionwheel.hint"
local HINT_HEIGHT_FRACTION = 0.9

local KIND_LABELS = {
    [MARAUTH_ACTIONWHEEL_KIND_GESTURE] = "actionwheel.kind.gesture",
    [MARAUTH_ACTIONWHEEL_KIND_EMOTE] = "actionwheel.kind.emote",
    [MARAUTH_ACTIONWHEEL_KIND_POSE] = "actionwheel.kind.pose",
    [MARAUTH_ACTIONWHEEL_KIND_STANCE] = "actionwheel.kind.stance",
}

WHEEL.bOpen = false
WHEEL.alpha = WHEEL.alpha or 0
WHEEL.choice = WHEEL.choice or {}
WHEEL.hover = {}
WHEEL.cursor = { x = 0, y = 0 }

local spaced = {}

--- Letterspaces a caption once and caches it.
---@param text string
---@return string
local function letterSpace(text)
    local cached = spaced[text]
    if ( !cached ) then
        cached = marauth.typography.LetterSpace(text)
        spaced[text] = cached
    end

    return cached
end

--- Whether the local player is somewhere the wheel must not open: typing, in a menu, or unable to act.
---@param client Player
---@return boolean
local function isBlocked(client)
    if ( !IsValid(client) or !client:Alive() or client:IsRagdolled() ) then return true end
    if ( gui.IsGameUIVisible() or IsValid(vgui.GetKeyboardFocus()) or client:IsTyping() ) then return true end

    return hook.Run("ShouldBlockKeybinds", client) == true
end

--- Whether the wheel is open.
---@realm client
---@return boolean
function WHEEL:IsOpen()
    return self.bOpen
end

--- Opens the wheel with the slices the local player's model supports, restoring the slice highlighted last time.
---@realm client
function WHEEL:Open()
    local client = marauth.client
    local segments = self:GetSegments(client)
    if ( #segments == 0 ) then return end

    self.view = segments
    self.bOpen = true
    self.openedAt = RealTime()
    self.cursor.x = 0
    self.cursor.y = 0
    self.hover = {}
    self.hovered = 1

    for i = 1, #segments do
        if ( segments[i].id == self.lastSegment ) then
            self.hovered = i
        end
    end

    for i = 1, #segments do
        local segment = segments[i]

        for j = 1, #segment.items do
            if ( segment.items[j].bActive ) then
                self.choice[segment.id] = j
            end
        end
    end

    hook.Run("OnActionWheelOpened")
end

--- Returns the highlighted slice and its currently chosen action.
---@realm client
---@return table|nil segment
---@return table|nil item
---@return number index 1-based position of the action within the slice.
function WHEEL:GetSelection()
    local segment = self.view and self.view[self.hovered]
    if ( !segment ) then return nil, nil, 0 end

    local index = math.Clamp(self.choice[segment.id] or 1, 1, #segment.items)

    return segment, segment.items[index], index
end

--- Closes the wheel, sending the highlighted action to the server when `bPlay` is set.
---@realm client
---@param bPlay boolean
function WHEEL:Close(bPlay)
    if ( !self.bOpen ) then return end

    self.bOpen = false

    local segment, item = self:GetSelection()
    if ( segment ) then
        self.lastSegment = segment.id
    end

    if ( bPlay and item and item.kind == MARAUTH_ACTIONWHEEL_KIND_STANCE ) then
        self:ChooseStance(item)
    elseif ( bPlay and item ) then
        net.Start("marauth.actionwheel.play")
            net.WriteString(item.id)
        net.SendToServer()
    end

    hook.Run("OnActionWheelClosed", bPlay and item or nil)
end

--- Moves the highlighted slice's choice forward or back, wrapping at either end.
---@realm client
---@param direction number 1 or -1.
function WHEEL:Cycle(direction)
    local segment, _, index = self:GetSelection()
    if ( !segment or #segment.items < 2 ) then return end

    self.choice[segment.id] = ( index - 1 + direction ) % #segment.items + 1
    surface.PlaySound("ui/buttonrollover.wav")
end

--- Opens on the key's press edge and plays on its release.
---@realm client
function WHEEL:ThinkInput()
    local client = marauth.client
    local key = tonumber(marauth.option:Get("actionwheel.key", KEY_G)) or KEY_G
    local bDown = key > 0 and input.IsButtonDown(key)
    local bWasDown = self.bKeyDown
    self.bKeyDown = bDown

    if ( self.bOpen ) then
        if ( isBlocked(client) ) then
            self:Close(false)
        elseif ( !bDown ) then
            self:Close(true)
        end

        return
    end

    if ( bDown and !bWasDown and !isBlocked(client) ) then
        self:Open()
    end
end

--- Steers the highlight with mouse movement scaled by the `actionwheel.sensitivity` option. The virtual cursor is clamped to the ring, and the highlight only moves once the cursor leaves the centre's dead zone, so a still mouse keeps the last slice.
---@realm client
---@param x number
---@param y number
function WHEEL:MoveCursor(x, y)
    local cursor = self.cursor
    local limit = ScreenScale(OUTER_RADIUS)
    local sensitivity = math.Clamp(tonumber(marauth.option:Get("actionwheel.sensitivity", 0.35)) or 0.35, 0.05, 1.5)

    cursor.x = cursor.x + x * sensitivity
    cursor.y = cursor.y + y * sensitivity

    local length = math.sqrt(cursor.x * cursor.x + cursor.y * cursor.y)
    if ( length > limit ) then
        cursor.x = cursor.x / length * limit
        cursor.y = cursor.y / length * limit
        length = limit
    end

    if ( length < ScreenScale(DEADZONE) or !self.view ) then return end

    local count = #self.view
    local step = 360 / count
    local angle = math.deg(math.atan2(cursor.y, cursor.x))
    local hovered = math.floor(( ( angle + 90 + step * 0.5 ) % 360 ) / step) + 1

    if ( hovered != self.hovered ) then
        self.hovered = hovered
        surface.PlaySound("ui/buttonrollover.wav")
    end
end

--- Draws one ring arc. The arc shader measures angles clockwise from +X after adding the rotation, and never wraps across 0, so `rotation` is chosen by the caller to keep every arc it draws inside one turn.
---@param cx number
---@param cy number
---@param radius number Outer radius in pixels.
---@param thickness number Ring thickness in pixels, drawn inward.
---@param startAngle number Shader-space start, 0 to 360.
---@param endAngle number Shader-space end, 0 to 360.
---@param rotation number Degrees added to the screen angle before the range test.
---@param color Color
local function drawArc(cx, cy, radius, thickness, startAngle, endAngle, rotation, color)
    marauth.render().Circle(cx, cy, radius * 2):Outline(thickness):Rotation(rotation):StartAngle(startAngle):EndAngle(endAngle):Color(color):Draw()
end

--- Returns the reveal fraction of a slice, staggered by its index after the wheel opens.
---@param index number
---@return number
function WHEEL:GetReveal(index)
    if ( !self.openedAt ) then return 1 end

    local frac = math.Clamp(( RealTime() - self.openedAt - ( index - 1 ) * REVEAL_STAGGER ) / REVEAL_LENGTH, 0, 1)

    return frac * frac * ( 3 - 2 * frac )
end

--- Draws the blurred, dimmed screen behind the wheel.
---@param alpha number 0 to 1.
local function drawBackdrop(alpha)
    local width, height = ScrW(), ScrH()

    marauth.render().Rect(0, 0, width, height):Color(ColorAlpha(MARAUTH_COLOR_BLACK, 0)):Blur(alpha * 0.8):Draw()
    marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_BLACK, DIM_ALPHA * alpha))
end

--- Draws one slice: glass fill that inverts to white as it is highlighted, its letterspaced caption, and the name of the action currently chosen in it. Slices are laid out in a frame rotated so the first slice's leading edge sits on the shader's 0 degree seam, which keeps every slice inside one turn.
---@param cx number
---@param cy number
---@param index number
---@param segment table
---@param alpha number
function WHEEL:DrawSegment(cx, cy, index, segment, alpha)
    local count = #self.view
    local step = 360 / count
    local center = -90 + ( index - 1 ) * step
    local hover = self.hover[index] or 0
    local reveal = self:GetReveal(index)
    local fade = alpha * reveal

    local outer = ScreenScale(OUTER_RADIUS) + ScreenScale(HOVER_PUSH) * hover
    local inner = ScreenScale(INNER_RADIUS)
    local shade = 255 * hover
    local fill = Color(shade, shade, shade, Lerp(hover, IDLE_FILL_ALPHA, HOVER_FILL_ALPHA) * fade)

    drawArc(cx, cy, outer, outer - inner, ( index - 1 ) * step + SEGMENT_GAP * 0.5, index * step - SEGMENT_GAP * 0.5, 90 + step * 0.5, fill)

    local ink = 255 * ( 1 - hover )
    local radians = math.rad(center)
    local middle = ( outer + inner ) * 0.5
    local x = cx + math.cos(radians) * middle
    local y = cy + math.sin(radians) * middle
    local choice = segment.items[math.Clamp(self.choice[segment.id] or 1, 1, #segment.items)]

    draw.SimpleText(letterSpace(marauth.language:Translate(segment.name)), "marauth.actionwheel.segment", x, y - ScreenScale(3), Color(ink, ink, ink, Lerp(hover, 230, 255) * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    draw.SimpleText(marauth.language:Translate(choice.name), "marauth.actionwheel.item", x, y + ScreenScale(4), Color(ink, ink, ink, Lerp(hover, 140, 255) * fade), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end

--- Draws the readout disc: ghost slice numeral, letterspaced slice caption over a hairline, the chosen action's name, a boxed-invert kind tag, and the scroll position within the slice.
---@param cx number
---@param cy number
---@param alpha number
function WHEEL:DrawCenter(cx, cy, alpha)
    local diameter = ScreenScale(CENTER_RADIUS) * 2

    marauth.render().Circle(cx, cy, diameter):Color(ColorAlpha(MARAUTH_COLOR_BLACK, 200 * alpha)):Draw()

    local segment, item, index = self:GetSelection()
    if ( !segment ) then return end

    draw.SimpleText(string.format("%02d", self.hovered), "marauth.actionwheel.ghost", cx, cy - ScreenScale(6), ColorAlpha(MARAUTH_COLOR_WHITE, 4 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    draw.SimpleText(letterSpace(marauth.language:Translate(segment.name)), "marauth.actionwheel.header", cx, cy - ScreenScale(15), ColorAlpha(MARAUTH_COLOR_WHITE, 150 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local ruleWidth = ScreenScale(22)
    marauth.render.Draw(0, cx - ruleWidth * 0.5, cy - ScreenScale(10), ruleWidth, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 60 * alpha))

    draw.SimpleText(marauth.language:Translate(item.name), "marauth.actionwheel.name", cx, cy - ScreenScale(2), ColorAlpha(MARAUTH_COLOR_WHITE, 255 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local kindLabel = KIND_LABELS[item.kind] and marauth.language:Get(KIND_LABELS[item.kind]) or item.kind
    if ( item.bActive ) then
        kindLabel = marauth.language:Get("actionwheel.kind.active", kindLabel)
    end

    local tag = letterSpace(kindLabel)
    surface.SetFont("marauth.actionwheel.tag")
    local tagWidth, tagHeight = surface.GetTextSize(tag)
    local padding = ScreenScale(2)
    local tagX = cx - tagWidth * 0.5 - padding
    local tagY = cy + ScreenScale(7)

    marauth.render.Draw(0, tagX, tagY, tagWidth + padding * 2, tagHeight + padding, ColorAlpha(MARAUTH_COLOR_WHITE, 220 * alpha))
    draw.SimpleText(tag, "marauth.actionwheel.tag", cx, tagY + ( tagHeight + padding ) * 0.5, ColorAlpha(MARAUTH_COLOR_BLACK, 255 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    if ( #segment.items > 1 ) then
        draw.SimpleText(marauth.language:Get("actionwheel.pager", index, #segment.items), "marauth.actionwheel.pager", cx, cy + ScreenScale(20), ColorAlpha(MARAUTH_COLOR_WHITE, 110 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

--- Draws the hairline ring around the slices and the dot marking where the virtual cursor points.
---@param cx number
---@param cy number
---@param alpha number
function WHEEL:DrawRing(cx, cy, alpha)
    local radius = ScreenScale(OUTER_RADIUS + RING_OFFSET + HOVER_PUSH)
    drawArc(cx, cy, radius, 1, 0, 359.99, 0, ColorAlpha(MARAUTH_COLOR_WHITE, 45 * alpha))

    local cursor = self.cursor
    local length = math.sqrt(cursor.x * cursor.x + cursor.y * cursor.y)
    if ( length < ScreenScale(DEADZONE) ) then return end

    local x = cx + cursor.x / length * radius
    local y = cy + cursor.y / length * radius
    marauth.render().Circle(x, y, ScreenScale(CURSOR_DOT)):Color(ColorAlpha(MARAUTH_COLOR_WHITE, 220 * alpha)):Draw()
end

--- Advances the fade and per-slice highlight, then draws the wheel. Drawn on `HUDPaint` rather than a shaded HUD layer because the backdrop blurs the screen behind it. The backdrop is the only blur pass; the slices and disc sit on it as flat glass.
---@realm client
function WHEEL:Paint()
    local frameTime = RealFrameTime()
    self.alpha = math.Approach(self.alpha, self.bOpen and 1 or 0, frameTime * FADE_SPEED)
    if ( self.alpha <= 0 or !self.view ) then return end

    local alpha = self.alpha
    local cx, cy = ScrW() * 0.5, ScrH() * 0.5

    drawBackdrop(alpha)

    for i = 1, #self.view do
        self.hover[i] = math.Approach(self.hover[i] or 0, i == self.hovered and 1 or 0, frameTime * HOVER_SPEED)
        self:DrawSegment(cx, cy, i, self.view[i], alpha)
    end

    self:DrawRing(cx, cy, alpha)
    self:DrawCenter(cx, cy, alpha)

    draw.SimpleText(letterSpace(marauth.language:Get(HINT_TEXT)), "marauth.actionwheel.hint", cx, ScrH() * HINT_HEIGHT_FRACTION, ColorAlpha(MARAUTH_COLOR_GRAY_LIGHT, 200 * alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end
