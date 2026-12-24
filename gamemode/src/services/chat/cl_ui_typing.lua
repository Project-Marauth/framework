--- Overhead chat: what nearby people say and do is drawn above their heads as short-lived bubbles, with the typing dots underneath, so a line in the chatbox can be matched to a body at a glance. Speech (`ic`, `yell`, `whisper`) and actions (`me`) show; scene text (`it`), out-of-character chat and radio traffic do not, because none of them come out of the speaker's mouth. Everything is drawn on the plain `HUDPaint` hook rather than a shaded HUD layer, since a warping shader would pull the bubbles off the heads they belong to. The voice-mode badge lives in `src/services/voice/cl_mode.lua`.
---@realm client

---@class marauth.chat.overhead
--- Registry and painter for overhead chat. A chat class shows above heads when it has a style, either one registered here with `SetStyle` or one carried on its own definition as `overhead` (`true` for the default look, a style table for its own, `false` to opt out of a registered one).
---@field styles table<string, table> Overhead styles keyed by chat class uniqueID.
---@field speakers table<Player, table> Live per-speaker state: the bubble stack, the cached line of sight and the typing-dot fade.
marauth.chat.overhead = marauth.chat.overhead or {}
marauth.chat.overhead.styles = marauth.chat.overhead.styles or {}
marauth.chat.overhead.speakers = marauth.chat.overhead.speakers or {}

-- Bubbles kept per speaker. A newer line pushes the older ones up and the oldest off the top.
local MAX_BUBBLES = 3

-- Wrapped lines a single bubble may run to before it is cut short with an ellipsis.
local MAX_LINES = 4

-- Seconds a bubble stays up: a base, plus reading time per character, held between the two bounds.
local LIFETIME_BASE = 2.5
local LIFETIME_PER_CHARACTER = 0.06
local LIFETIME_MIN = 4
local LIFETIME_MAX = 12

-- Seconds a bubble takes to fade in and out.
local FADE_IN_TIME = 0.15
local FADE_OUT_TIME = 0.5

-- How much of its alpha a bubble keeps for each newer bubble stacked beneath it.
local OLDER_BUBBLE_ALPHA = 0.7

-- Fractions of a bubble's range at which it starts to dim and at which it is gone, so a line lingers a little past earshot instead of popping at the boundary.
local RANGE_FADE_START = 0.6
local RANGE_FADE_END = 1.25

-- Seconds between line-of-sight traces per speaker, and how fast the result fades in and out per second.
local TRACE_INTERVAL = 0.15
local VISIBILITY_FADE_RATE = 6

-- How fast a bubble slides to its place in the stack, and how fast the typing dots fade, per second.
local STACK_SLIDE_RATE = 14
local DOTS_FADE_RATE = 8

-- Units above the eyes the stack is anchored at, and how far the head bone may sit from the eyes before the bone is trusted instead (a posed or lying body, whose eye position still stands upright).
local HEAD_CLEARANCE = 12
local HEAD_BONE = "ValveBiped.Bip01_Head1"
local HEAD_BONE_TRUST_DISTANCE_SQR = 20 * 20
local HEAD_BONE_STALE_DISTANCE_SQR = 128 * 128

-- Opacity of the soft blurred shadow behind a line, 0-255, and how many times it is stacked to darken it.
local SHADOW_ALPHA = 220
local SHADOW_PASSES = 2

-- Colour of overhead text when the style does not set its own: a soft white, as in film subtitles.
local TEXT_COLOR = Color(235, 235, 235)

-- The look used by a class that opts in with `overhead = true` and has no style of its own.
local DEFAULT_STYLE = {}

-- Reused across frames so the paint path allocates nothing per speaker.
local frame = {}
local metrics = {}
local traceFilter = {}
local traceResult = {}
local traceData = {
    mask = MASK_OPAQUE,
    filter = traceFilter,
    output = traceResult,
}

--- Registers the look of a chat class above heads. Fields, all optional: `font` (defaults to `marauth.chat.overhead`; a font named the same with `.shadow` appended, when declared, is drawn blurred behind it), `color` (defaults to a soft white), `range` (units the bubble stays readable for, defaults to the class `hearDistance`), `bAction` (keep the first letter lowercase, as `/me` does), `bEmphasized` (end on `!` instead of `.`) and `bUppercase`.
---@realm client
---@param uniqueID string Chat class identifier.
---@param style table|nil The style, or nil to stop the class showing above heads.
function marauth.chat.overhead:SetStyle(uniqueID, style)
    if ( !isstring(uniqueID) or uniqueID == "" ) then return end

    self.styles[uniqueID] = istable(style) and style or nil
end

--- Resolves the overhead style of a chat class. The class definition's own `overhead` field wins over the registry, so a schema can restyle or silence a framework class without touching this file.
---@realm client
---@param uniqueID string Chat class identifier.
---@return table|nil style The style, or nil when the class does not show above heads.
function marauth.chat.overhead:GetStyle(uniqueID)
    local class = marauth.chat.classes[uniqueID]
    if ( !istable(class) ) then return nil end

    if ( class.overhead == false ) then return nil end
    if ( istable(class.overhead) ) then return class.overhead end
    if ( class.overhead == true ) then return self.styles[uniqueID] or DEFAULT_STYLE end

    return self.styles[uniqueID]
end

--- Reports whether the local player has overhead chat switched on.
---@realm client
---@return boolean bEnabled
function marauth.chat.overhead:IsEnabled()
    if ( !marauth.option ) then return true end

    return marauth.option:Get("chat.overhead", true) != false
end

--- Returns the live state of a speaker, creating it on first use. The first line-of-sight trace is staggered so a room of people who all spoke at once do not all trace on the same frame.
---@realm client
---@param speaker Player The speaker.
---@return table state
function marauth.chat.overhead:GetState(speaker)
    local state = self.speakers[speaker]
    if ( state ) then return state end

    state = {
        bubbles = {},
        visibility = 0,
        bVisible = false,
        nextTrace = CurTime() + math.Rand(0, TRACE_INTERVAL),
        dots = 0,
    }

    self.speakers[speaker] = state

    return state
end

--- Turns the raw message into what is shown above the head: the same shortcuts, spacing and grammar the chatbox applies, with markdown markers dropped since a bubble is drawn in one font.
---@realm client
---@param class table The chat class definition.
---@param style table The resolved overhead style.
---@param text string The raw message text.
---@return string shaped
local function ShapeText(class, style, text)
    local shaped = marauth.chat:Format(text, {
        markdown = false,
        bNoGrammarCheck = class.bNoGrammarCheck == true,
        bNoFirstCapital = style.bAction == true,
        bEmphasized = style.bEmphasized == true,
    })

    shaped = string.gsub(shaped, "%*+", "")

    if ( style.bUppercase ) then
        shaped = string.upper(shaped)
    end

    return string.Trim(shaped)
end

--- Adds a bubble above a speaker's head for one chat message. Does nothing for classes without an overhead style, for server-authored lines, and when a `ShouldDrawOverheadChat(speaker, uniqueID, text, data)` listener returns false.
---@realm client
---@param speaker Player The player who sent the message.
---@param uniqueID string Chat class identifier.
---@param text string The raw message text.
---@param data? table Extra per-message data sent with the message.
function marauth.chat.overhead:Push(speaker, uniqueID, text, data)
    if ( !IsValid(speaker) or !speaker:IsPlayer() ) then return end
    if ( !isstring(text) or text == "" ) then return end

    local style = self:GetStyle(uniqueID)
    if ( !style ) then return end

    if ( hook.Run("ShouldDrawOverheadChat", speaker, uniqueID, text, data) == false ) then return end

    local class = marauth.chat.classes[uniqueID]
    local shaped = ShapeText(class, style, text)
    if ( shaped == "" ) then return end

    local color = style.color or TEXT_COLOR
    local font = style.font or "marauth.chat.overhead"
    local shadowFont = font .. ".shadow"
    local now = CurTime()
    local bubbles = self:GetState(speaker).bubbles

    bubbles[#bubbles + 1] = {
        text = shaped,
        font = font,
        shadowFont = marauth.fonts.stored[shadowFont] and shadowFont or nil,
        r = color.r,
        g = color.g,
        b = color.b,
        range = tonumber(style.range) or tonumber(class.hearDistance) or tonumber(MARAUTH_CONFIG_CHAT_TYPING_DISTANCE) or 512,
        born = now,
        expires = now + math.Clamp(LIFETIME_BASE + #shaped * LIFETIME_PER_CHARACTER, LIFETIME_MIN, LIFETIME_MAX),
        offset = 0,
    }

    while ( #bubbles > MAX_BUBBLES ) do
        table.remove(bubbles, 1)
    end
end

--- Drops the state of speakers who have left, so the table cannot grow with every player who ever spoke.
---@realm client
function marauth.chat.overhead:Sweep()
    for speaker in pairs(self.speakers) do
        if ( !IsValid(speaker) ) then
            self.speakers[speaker] = nil
        end
    end
end

--- Breaks a single word that is wider than a bubble into pieces that fit, appending every full piece to `lines` and returning what is left over.
---@realm client
---@param lines table The line list being built.
---@param word string The overlong word.
---@param maxWidth number Widest a line may be, in pixels.
---@return string remainder The tail of the word that still fits on one line.
local function BreakLongWord(lines, word, maxWidth)
    local piece = ""

    for character in string.gmatch(word, "[%z\1-\127\194-\244][\128-\191]*") do
        local candidate = piece .. character

        if ( piece != "" and surface.GetTextSize(candidate) > maxWidth ) then
            lines[#lines + 1] = piece
            piece = character
        else
            piece = candidate
        end
    end

    return piece
end

--- Word-wraps text to a pixel width in the font currently set on the surface, cutting it short with an ellipsis past `MAX_LINES`.
---@realm client
---@param text string The text to wrap.
---@param maxWidth number Widest a line may be, in pixels.
---@return table lines The wrapped lines, in order.
local function WrapText(text, maxWidth)
    local lines = {}
    local current = ""

    for word in string.gmatch(text, "%S+") do
        local candidate = current == "" and word or ( current .. " " .. word )

        if ( surface.GetTextSize(candidate) <= maxWidth ) then
            current = candidate
        else
            if ( current != "" ) then
                lines[#lines + 1] = current
            end

            current = word

            if ( surface.GetTextSize(current) > maxWidth ) then
                current = BreakLongWord(lines, current, maxWidth)
            end
        end
    end

    if ( current != "" ) then
        lines[#lines + 1] = current
    end

    if ( #lines > MAX_LINES ) then
        for index = #lines, MAX_LINES + 1, -1 do
            lines[index] = nil
        end

        lines[MAX_LINES] = string.gsub(lines[MAX_LINES], "[%s%p]*$", "") .. "..."
    end

    return lines
end

--- Measures a bubble for the current screen: wraps its text and records each line's width and the bubble's overall size. Runs again only when the wrap width changes, which is what makes a resolution change re-flow the bubbles already on screen.
---@realm client
---@param bubble table The bubble to lay out.
local function EnsureLayout(bubble)
    if ( bubble.wrapWidth == metrics.maxWidth ) then return end

    surface.SetFont(bubble.font)

    local lines = WrapText(bubble.text, metrics.maxWidth)
    local widths = {}
    local widest = 0
    local lineHeight = 0

    for index = 1, #lines do
        local width, height = surface.GetTextSize(lines[index])

        widths[index] = width
        widest = math.max(widest, width)
        lineHeight = math.max(lineHeight, height)
    end

    bubble.wrapWidth = metrics.maxWidth
    bubble.lines = lines
    bubble.widths = widths
    bubble.lineHeight = lineHeight
    bubble.width = widest + metrics.padX * 2
    bubble.height = #lines * lineHeight + metrics.padY * 2
end

--- Refreshes the screen-scaled layout sizes shared by every bubble this frame.
---@realm client
local function UpdateMetrics()
    metrics.maxWidth = math.floor(ScreenScale(130))
    metrics.padX = math.floor(ScreenScale(2))
    metrics.padY = 0
    metrics.gap = math.floor(ScreenScale(1))
    metrics.margin = math.floor(ScreenScale(4))
    metrics.shadowOffset = math.max(1, math.floor(ScreenScaleH(0.5)))
    metrics.dotRadius = math.max(2, math.floor(ScreenScale(1)))
    metrics.dotSpacing = math.floor(ScreenScale(4))
    metrics.dotsHeight = metrics.dotRadius * 4
end

--- Reports whether a player can have anything drawn above them right now: alive, actually rendered on this client, and not the local player in first person.
---@realm client
---@param speaker Player The player to check.
---@return boolean bCanShow
local function CanShowSpeaker(speaker)
    if ( !speaker:Alive() ) then return false end
    if ( speaker:IsDormant() or speaker:GetNoDraw() ) then return false end
    if ( speaker == frame.localPly and !speaker:ShouldDrawLocalPlayer() ) then return false end

    return true
end

--- Finds the world position the stack hangs from: just above the eyes, or above the head bone when the body is posed far from where its eyes are reported (lying on a bed, sitting on the floor). The bone is ignored for ordinary standing bodies so the bubbles do not bob with every step.
---@realm client
---@param speaker Player The speaker.
---@param eyePos Vector The speaker's eye position.
---@return Vector anchor
local function GetHeadAnchor(speaker, eyePos)
    local bone = speaker:LookupBone(HEAD_BONE)
    local matrix = bone and speaker:GetBoneMatrix(bone)

    if ( matrix ) then
        local head = matrix:GetTranslation()
        local distanceSqr = head:DistToSqr(eyePos)

        if ( distanceSqr > HEAD_BONE_TRUST_DISTANCE_SQR and distanceSqr < HEAD_BONE_STALE_DISTANCE_SQR ) then
            head.z = head.z + HEAD_CLEARANCE

            return head
        end
    end

    return Vector(eyePos.x, eyePos.y, eyePos.z + HEAD_CLEARANCE)
end

--- Advances a speaker's line-of-sight fade. The trace runs at most once per `TRACE_INTERVAL` and looks through other players and glass, so a crowd never hides who is talking but a wall does.
---@realm client
---@param state table The speaker's state.
---@param speaker Player The speaker.
---@param target Vector The point on the speaker to look at.
---@return number visibility 0 when hidden, 1 when in plain sight.
local function UpdateVisibility(state, speaker, target)
    if ( frame.now >= state.nextTrace ) then
        local vehicle = speaker:GetVehicle()

        traceFilter[1] = frame.localPly
        traceFilter[2] = speaker
        traceFilter[3] = IsValid(vehicle) and vehicle or nil

        traceData.start = frame.viewPos
        traceData.endpos = target

        util.TraceLine(traceData)

        state.bVisible = !traceResult.Hit
        state.nextTrace = frame.now + TRACE_INTERVAL
    end

    state.visibility = math.Approach(state.visibility, state.bVisible and 1 or 0, frame.frameTime * VISIBILITY_FADE_RATE)

    return state.visibility
end

--- Fades something out with distance: fully lit up close, dimming from `RANGE_FADE_START` of its range and gone at `RANGE_FADE_END`.
---@realm client
---@param distance number Distance from the viewer, in units.
---@param range number The range the thing is meant to be readable for.
---@return number alpha 0-1.
local function GetDistanceAlpha(distance, range)
    if ( range <= 0 ) then return 0 end

    return math.Clamp(( range * RANGE_FADE_END - distance ) / ( range * ( RANGE_FADE_END - RANGE_FADE_START ) ), 0, 1)
end

--- Fades a bubble in after it appears and out before it expires.
---@realm client
---@param bubble table The bubble.
---@return number alpha 0-1.
local function GetLifeAlpha(bubble)
    local fadeIn = ( frame.now - bubble.born ) / FADE_IN_TIME
    local fadeOut = ( bubble.expires - frame.now ) / FADE_OUT_TIME

    return math.Clamp(math.min(fadeIn, fadeOut), 0, 1)
end

--- Draws the lines of a bubble once in the font currently set on the surface, at an offset from their resting place.
---@realm client
---@param bubble table The bubble, already laid out.
---@param x number Screen x of the bubble's left edge.
---@param y number Screen y of the bubble's top edge.
---@param offsetX number Horizontal offset, in pixels.
---@param offsetY number Vertical offset, in pixels.
local function DrawLines(bubble, x, y, offsetX, offsetY)
    for index = 1, #bubble.lines do
        surface.SetTextPos(x + math.floor(( bubble.width - bubble.widths[index] ) * 0.5) + offsetX, y + metrics.padY + ( index - 1 ) * bubble.lineHeight + offsetY)
        surface.DrawText(bubble.lines[index])
    end
end

--- Draws one bubble as boxless subtitle text: a soft blurred shadow, a tight drop shadow, then the centred text. The bubble is kept inside the screen edges so a speaker at the side of the view stays readable.
---@realm client
---@param bubble table The bubble, already laid out.
---@param centerX number Screen x of the speaker's head.
---@param bottomY number Screen y of the bubble's bottom edge.
---@param alpha number Overall opacity, 0-1.
local function DrawBubble(bubble, centerX, bottomY, alpha)
    local width, height = bubble.width, bubble.height
    local x = math.floor(math.Clamp(centerX - width * 0.5, metrics.margin, math.max(metrics.margin, ScrW() - width - metrics.margin)))
    local y = math.floor(bottomY - height)
    local shadowOffset = metrics.shadowOffset

    if ( bubble.shadowFont ) then
        surface.SetFont(bubble.shadowFont)
        surface.SetTextColor(0, 0, 0, SHADOW_ALPHA * alpha)

        for _ = 1, SHADOW_PASSES do
            DrawLines(bubble, x, y, 0, shadowOffset)
        end
    end

    surface.SetFont(bubble.font)
    surface.SetTextColor(0, 0, 0, 200 * alpha)
    DrawLines(bubble, x, y, shadowOffset, shadowOffset)

    surface.SetTextColor(bubble.r, bubble.g, bubble.b, 255 * alpha)
    DrawLines(bubble, x, y, 0, 0)
end

--- Draws the typing indicator: three dots that swell one after another.
---@realm client
---@param centerX number Screen x of the speaker's head.
---@param bottomY number Screen y the dots sit on.
---@param alpha number Overall opacity, 0-1.
local function DrawTypingDots(centerX, bottomY, alpha)
    local radius = metrics.dotRadius
    local y = bottomY - radius * 2

    for index = 1, 3 do
        local pulse = 0.5 + 0.5 * math.sin(frame.now * 6 - index * 0.9)
        local x = centerX + ( index - 2 ) * metrics.dotSpacing
        local dotY = y - pulse * radius
        local dotAlpha = alpha * ( 0.45 + 0.55 * pulse )

        marauth.render.Circle(x, dotY, radius + 1):Color(0, 0, 0, 160 * dotAlpha):Draw()
        marauth.render.Circle(x, dotY, radius):Color(255, 255, 255, 255 * dotAlpha):Draw()
    end
end

--- Removes the bubbles of a speaker that have run out of time. Bubbles are stored oldest first and a newer one never expires before an older one by enough to matter, so only the front is checked.
---@realm client
---@param bubbles table The speaker's bubble stack.
local function PruneExpired(bubbles)
    while ( bubbles[1] and bubbles[1].expires <= frame.now ) do
        table.remove(bubbles, 1)
    end
end

--- Draws everything above one speaker: the typing dots nearest the head, then the bubble stack with the newest line at the bottom and older ones sliding up and dimming above it.
---@realm client
---@param speaker Player The speaker.
---@param state table The speaker's state.
---@param bTyping boolean Whether the speaker has their chatbox open.
function marauth.chat.overhead:DrawSpeaker(speaker, state, bTyping)
    local bubbles = state.bubbles
    PruneExpired(bubbles)

    if ( !bubbles[1] and !bTyping and state.dots <= 0 ) then
        self.speakers[speaker] = nil

        return
    end

    if ( !CanShowSpeaker(speaker) ) then return end

    local eyePos = speaker:EyePos()
    local anchor = GetHeadAnchor(speaker, eyePos)
    local distance = frame.viewPos:Distance(anchor)

    local dotsRange = GetDistanceAlpha(distance, frame.typingRange)
    state.dots = math.Approach(state.dots, ( bTyping and dotsRange > 0 ) and 1 or 0, frame.frameTime * DOTS_FADE_RATE)

    local visibility = UpdateVisibility(state, speaker, eyePos)
    if ( visibility <= 0 ) then return end

    local screen = anchor:ToScreen()
    if ( !screen.visible ) then return end

    local dotsAlpha = state.dots * dotsRange * visibility
    if ( dotsAlpha > 0.02 ) then
        DrawTypingDots(screen.x, screen.y, dotsAlpha)
    end

    local baseY = screen.y - state.dots * ( metrics.dotsHeight + metrics.gap )
    local slide = math.min(1, frame.frameTime * STACK_SLIDE_RATE)
    local stackOffset = 0
    local rankAlpha = 1

    for index = #bubbles, 1, -1 do
        local bubble = bubbles[index]
        EnsureLayout(bubble)

        bubble.offset = Lerp(slide, bubble.offset, stackOffset)

        local alpha = visibility * rankAlpha * GetLifeAlpha(bubble) * GetDistanceAlpha(distance, bubble.range)
        if ( alpha > 0.02 ) then
            DrawBubble(bubble, screen.x, baseY - bubble.offset, alpha)
        end

        stackOffset = stackOffset + bubble.height + metrics.gap
        rankAlpha = rankAlpha * OLDER_BUBBLE_ALPHA
    end
end

--- Paints overhead chat for every player who is typing or has a live bubble. Players with neither cost one table lookup and one SyncVar read.
---@realm client
function marauth.chat.overhead:Draw()
    local localPly = marauth.client
    if ( !IsValid(localPly) ) then return end
    if ( !self:IsEnabled() ) then return end

    frame.localPly = localPly
    frame.now = CurTime()
    frame.frameTime = RealFrameTime()
    frame.viewPos = EyePos()
    frame.typingRange = tonumber(MARAUTH_CONFIG_CHAT_TYPING_DISTANCE) or 0

    UpdateMetrics()

    for _, speaker in player.Iterator() do
        local state = self.speakers[speaker]
        local bTyping = frame.typingRange > 0 and speaker:GetSyncVar("marauth.typing", false) == true
        if ( !state and !bTyping ) then continue end

        self:DrawSpeaker(speaker, state or self:GetState(speaker), bTyping)
    end
end

marauth.chat.overhead:SetStyle("ic", {})
marauth.chat.overhead:SetStyle("yell", { font = "marauth.chat.overhead.bold", bEmphasized = true, bUppercase = true })
marauth.chat.overhead:SetStyle("whisper", { font = "marauth.chat.overhead.italic" })
marauth.chat.overhead:SetStyle("me", { font = "marauth.chat.overhead.italic", bAction = true })

--- Registers the player-facing switch for overhead chat on the Settings tab.
---@realm client
local function RegisterOption()
    marauth.option:Add("chat.overhead", "boolean", true, {
        networked = false,
        category = "@chat.category.interface",
        name = "@chat.option.overhead",
    })
end

if ( marauth.option ) then
    RegisterOption()
else
    hook.Add("Initialize", "marauth.chat.overhead.option", RegisterOption)
end

-- Listens on the chatbox's own format hook because it is the one place every incoming message passes through with its class, speaker and raw text. It must never return a value: this hook decides whether the chatbox formats the line.
hook.Add("ShouldFormatMessage", "marauth.chat.overhead", function(speaker, uniqueID, text, data)
    marauth.chat.overhead:Push(speaker, uniqueID, text, data)
end)

hook.Add("HUDPaint", "marauth.chat.overhead", function()
    marauth.chat.overhead:Draw()
end)

timer.Create("marauth.chat.overhead.sweep", 10, 0, function()
    marauth.chat.overhead:Sweep()
end)
