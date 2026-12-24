--- Examination panel. One full-screen surface carries a quiz attempt through its brief, one question at a time, a review grid and the result, painted straight onto a blurred, darkened view of the game instead of inside a framed window. The panel only ever holds what the server chose to send: the brief, then the drawn questions with their choices in a per-attempt order, and finally the score. It submits client-visible choice indices and never learns which answer was right.
---@realm client

local PANEL = {}

local FONTS = {
    "marauth.quiz.headline",
    "marauth.quiz.question",
    "marauth.quiz.choice",
    "marauth.quiz.body",
    "marauth.quiz.caption",
    "marauth.quiz.key",
    "marauth.quiz.timer",
    "marauth.quiz.stat",
    "marauth.quiz.score",
    "marauth.quiz.ghost",
    "marauth.quiz.glyph",
}

local FONT_HEADLINE = "marauth.quiz.headline"
local FONT_QUESTION = "marauth.quiz.question"
local FONT_CHOICE = "marauth.quiz.choice"
local FONT_BODY = "marauth.quiz.body"
local FONT_CAPTION = "marauth.quiz.caption"
local FONT_KEY = "marauth.quiz.key"
local FONT_TIMER = "marauth.quiz.timer"
local FONT_STAT = "marauth.quiz.stat"
local FONT_SCORE = "marauth.quiz.score"
local FONT_GHOST = "marauth.quiz.ghost"
local FONT_GLYPH = "marauth.quiz.glyph"

local STATE_BRIEF = "brief"
local STATE_LOADING = "loading"
local STATE_QUESTION = "question"
local STATE_REVIEW = "review"
local STATE_SUBMITTING = "submitting"
local STATE_RESULT = "result"

local GLYPH_NEXT = "→"
local GLYPH_PREVIOUS = "←"
local GLYPH_CLOSE = "×"
local GLYPH_LINK = "↗"

--- Seconds the panel takes to fade in when it opens, and out when it closes.
local OPEN_DURATION = 0.3
local CLOSE_DURATION = 0.2

--- Staggered reveal of a screen's elements: each one fades and rises over `REVEAL_DURATION`, starting `REVEAL_STAGGER` after the one before.
local REVEAL_DURATION = 0.35
local REVEAL_STAGGER = 0.045

--- Seconds the outgoing question takes to fade before the next one starts to arrive, so the two never overlap.
local SWAP_OUT_DURATION = 0.12

--- The result dial waits `COUNT_DELAY`, counts the score up over `COUNT_DURATION`, then reveals the outcome.
local COUNT_DELAY = 0.35
local COUNT_DURATION = 1.4

--- Remaining seconds at which the clock turns to a warning, then to an alert.
local TIMER_WARNING = 120
local TIMER_CRITICAL = 30

--- Opacity of the oversized question numeral behind the question.
local GHOST_ALPHA = 0.05

--- Most columns the review grid lays out before wrapping.
local REVIEW_COLUMNS = 10

local NUMBER_KEYS = {
    [KEY_1] = 1, [KEY_2] = 2, [KEY_3] = 3, [KEY_4] = 4, [KEY_5] = 5, [KEY_6] = 6, [KEY_7] = 7, [KEY_8] = 8, [KEY_9] = 9,
    [KEY_PAD_1] = 1, [KEY_PAD_2] = 2, [KEY_PAD_3] = 3, [KEY_PAD_4] = 4, [KEY_PAD_5] = 5, [KEY_PAD_6] = 6, [KEY_PAD_7] = 7, [KEY_PAD_8] = 8, [KEY_PAD_9] = 9,
}

local ink = Color(255, 255, 255)
local mixed = Color(255, 255, 255)
local spacedCache = {}

--- Scales layout units against a 640 by 360 reference, fitting whichever of width or height is tighter so ultrawide screens do not blow the layout up.
---@realm client
---@param value number Layout units.
---@return number pixels
local function Unit(value)
    return value * math.min(ScreenScale(1), ScrH() / 360)
end

--- Returns how far a timed transition has run, independent of frame rate.
---@realm client
---@param started number|nil SysTime the transition began; nil reads as finished.
---@param duration number Transition length in seconds.
---@return number fraction Clamped to the 0-1 range.
local function Progress(started, duration)
    if ( !started ) then return 1 end

    return math.Clamp((SysTime() - started) / duration, 0, 1)
end

--- Smoothstep.
---@realm client
---@param t number Fraction in the 0-1 range.
---@return number eased
local function Smooth(t)
    return t * t * (3 - 2 * t)
end

--- Cubic ease out.
---@realm client
---@param t number Fraction in the 0-1 range.
---@return number eased
local function OutCubic(t)
    return 1 - (1 - t) ^ 3
end

--- Moves a value toward a target with exponential decay, reading the same at any frame rate.
---@realm client
---@param current number Current value.
---@param target number Target value.
---@param speed number Decay rate per second.
---@return number value
local function Damp(current, target, speed)
    return Lerp(1 - math.exp(-speed * RealFrameTime()), current, target)
end

--- Returns a shared colour carrying `color` with its alpha scaled by `alpha`. The result is reused by the next call, so it has to be consumed immediately.
---@realm client
---@param color Color Source colour.
---@param alpha? number Alpha multiplier.
---@return Color tinted
local function Tint(color, alpha)
    ink.r = color.r
    ink.g = color.g
    ink.b = color.b
    ink.a = math.Clamp(color.a * (alpha or 1), 0, 255)

    return ink
end

--- Returns a shared colour between two colours. Reused by the next call, like `Tint`.
---@realm client
---@param from Color Colour at 0.
---@param to Color Colour at 1.
---@param t number Blend fraction.
---@return Color blended
local function Mix(from, to, t)
    mixed.r = Lerp(t, from.r, to.r)
    mixed.g = Lerp(t, from.g, to.g)
    mixed.b = Lerp(t, from.b, to.b)
    mixed.a = Lerp(t, from.a, to.a)

    return mixed
end

--- Draws text at whole pixels with its colour's alpha scaled.
---@realm client
---@param text string Text.
---@param font string Font name.
---@param x number Anchor x.
---@param y number Anchor y.
---@param color Color Text colour.
---@param alpha number Alpha multiplier.
---@param alignX? number TEXT_ALIGN_ value, left by default.
---@param alignY? number TEXT_ALIGN_ value, top by default.
local function Text(text, font, x, y, color, alpha, alignX, alignY)
    if ( alpha <= 0 ) then return end

    draw.SimpleText(text, font, math.Round(x), math.Round(y), Tint(color, alpha), alignX or TEXT_ALIGN_LEFT, alignY or TEXT_ALIGN_TOP)
end

--- Measures the width of text in a font.
---@realm client
---@param text string Text.
---@param font string Font name.
---@return number width
local function TextWidth(text, font)
    surface.SetFont(font)

    local width = surface.GetTextSize(text)

    return width
end

--- Letterspaces a caption once and caches it, so painters can ask for it every frame.
---@realm client
---@param text string Caption.
---@return string letterspaced
local function Spaced(text)
    local cached = spacedCache[text]
    if ( !cached ) then
        cached = marauth.typography.LetterSpace(text)
        spacedCache[text] = cached
    end

    return cached
end

--- Returns the hover id of a numbered control, built once per number so painters do not concatenate it every frame.
---@realm client
---@param ids table Cache of ids already built, keyed by number.
---@param prefix string Id prefix, such as `"choice"`.
---@param number number The control's number.
---@return string id
local function NumberedID(ids, prefix, number)
    local id = ids[number]
    if ( !id ) then
        id = prefix .. number
        ids[number] = id
    end

    return id
end

local choiceIDs = {}
local pipIDs = {}
local reviewIDs = {}

--- Draws a hairline that fades out toward both ends, centred on `cx`, so a rule never reads as the edge of a box.
---@realm client
---@param cx number Centre x.
---@param y number Line y.
---@param width number Full width.
---@param color Color Line colour.
---@param alpha number Alpha multiplier.
local function Hairline(cx, y, width, color, alpha)
    if ( width <= 0 or alpha <= 0 ) then return end

    marauth.render.DrawMaterial(0, math.Round(cx - width / 2), math.Round(y), math.Round(width), math.max(1, math.Round(Unit(0.4))), Tint(color, alpha), MARAUTH_MATERIAL_GRADIENT_HORIZONTAL)
end

--- Draws a solid one-unit rule, used for underline sweeps.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param width number Width.
---@param color Color Rule colour.
---@param alpha number Alpha multiplier.
local function Rule(x, y, width, color, alpha)
    if ( width <= 0 or alpha <= 0 ) then return end

    marauth.render.Draw(0, math.Round(x), math.Round(y), math.Round(width), math.max(1, math.Round(Unit(0.4))), Tint(color, alpha))
end

--- Draws a soft elliptical pool of colour.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param width number Full width.
---@param height number Full height.
---@param color Color Tint.
---@param alpha number Alpha multiplier.
local function Glow(cx, cy, width, height, color, alpha)
    if ( alpha <= 0 ) then return end

    marauth.render.DrawMaterial(0, cx - width / 2, cy - height / 2, width, height, Tint(color, alpha), MARAUTH_MATERIAL_GRADIENT_RADIAL)
end

--- Fills a circle.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param radius number Radius in pixels.
---@param color Color Fill colour.
---@param alpha number Alpha multiplier.
local function Disc(cx, cy, radius, color, alpha)
    if ( radius <= 0 or alpha <= 0 ) then return end

    marauth.render().Circle(cx, cy, radius * 2):Color(Tint(color, alpha)):Draw()
end

--- Strokes a whole circle.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param radius number Outer radius in pixels.
---@param thickness number Stroke width, drawn inward.
---@param color Color Stroke colour.
---@param alpha number Alpha multiplier.
local function Ring(cx, cy, radius, thickness, color, alpha)
    if ( radius <= 0 or alpha <= 0 ) then return end

    marauth.render().Circle(cx, cy, radius * 2):Outline(thickness):Color(Tint(color, alpha)):Draw()
end

--- Strokes part of a circle starting at a screen angle measured clockwise from +X. The arc shader cannot wrap across its zero angle, so the arc is rotated to start exactly there.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param radius number Outer radius in pixels.
---@param thickness number Stroke width, drawn inward.
---@param from number Start angle in degrees.
---@param span number Sweep in degrees, clockwise.
---@param color Color Stroke colour.
---@param alpha number Alpha multiplier.
local function Arc(cx, cy, radius, thickness, from, span, color, alpha)
    if ( span <= 0 or alpha <= 0 ) then return end

    if ( span >= 360 ) then
        Ring(cx, cy, radius, thickness, color, alpha)
        return
    end

    marauth.render().Circle(cx, cy, radius * 2):Outline(thickness):Rotation((360 - from % 360) % 360):StartAngle(0):EndAngle(span):Color(Tint(color, alpha)):Draw()
end

--- Draws a square marker with softened corners, filled or outlined, for questions that take more than one answer.
---@realm client
---@param cx number Centre x.
---@param cy number Centre y.
---@param half number Half the side length.
---@param thickness number|nil Stroke width, or nil to fill.
---@param color Color Colour.
---@param alpha number Alpha multiplier.
local function Square(cx, cy, half, thickness, color, alpha)
    if ( half <= 0 or alpha <= 0 ) then return end

    local shape = marauth.render().Rect(cx - half, cy - half, half * 2, half * 2):Rad(half * 0.35)
    if ( thickness ) then
        shape = shape:Outline(thickness)
    end

    shape:Color(Tint(color, alpha)):Draw()
end

--- Formats remaining seconds as a clock, minutes and seconds.
---@realm client
---@param seconds number Seconds remaining.
---@return string clock
local function FormatClock(seconds)
    local whole = math.max(0, math.ceil(seconds))

    return string.format("%02d:%02d", math.floor(whole / 60), whole % 60)
end

--- Splits a duration into the number and the unit phrase family a stat column shows: minutes up to two hours, hours beyond.
---@realm client
---@param seconds number Duration.
---@return string value
---@return string unit Phrase family key of the unit word, counted by `value`.
local function SplitDuration(seconds)
    local minutes = math.max(1, math.ceil(seconds / 60))
    if ( minutes < 120 ) then
        return tostring(minutes), "quiz.unit.minute"
    end

    local hours = math.Round(minutes / 60)

    return tostring(hours), "quiz.unit.hour"
end

--- Formats a duration for a sentence, such as "45 minutes" or "3 hours".
---@realm client
---@param seconds number Duration.
---@return string phrase
local function FormatDuration(seconds)
    local value, unit = SplitDuration(seconds)

    return marauth.language:Get("quiz.duration", value, marauth.language:GetPlural(unit, tonumber(value)))
end

--- Allocates the panel's per-attempt state and makes it a modal popup over the whole screen.
---@realm client
function PANEL:Init()
    for i = 1, #FONTS do
        marauth.fonts:Ensure(FONTS[i])
    end

    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:MakePopup()
    self:SetKeyboardInputEnabled(true)
    self:SetMouseInputEnabled(true)

    self.openedAt = SysTime()
    self.stateAt = SysTime()
    self.state = STATE_BRIEF
    self.brief = {}
    self.questions = {}
    self.picks = {}
    self.current = 1
    self.displayIndex = 1
    self.hotspots = {}
    self.hover = {}
    self.ripples = {}
    self.wrapCache = {}
end

--- The token of the attempt this panel was opened for.
---@realm client
---@return string|nil token
function PANEL:GetToken()
    return self.token
end

--- The quiz this panel is showing.
---@realm client
---@return string|nil quizID
function PANEL:GetQuizID()
    return self.brief.quizID
end

--- Moves the panel to another screen and restarts its reveal cascade.
---@realm client
---@param state string One of the STATE_ values.
function PANEL:SetState(state)
    self.state = state
    self.stateAt = SysTime()
    self.hoveredID = nil
end

--- Receives the brief from `quiz.open` and shows it.
---@realm client
---@param brief table `{ quizID, token, name, description, questionCount, passMark, timeLimit, cooldown, bForfeitOnLeave, guide }`.
function PANEL:SetBrief(brief)
    self.brief = brief
    self.token = brief.token

    self:SetState(STATE_BRIEF)
end

--- Asks the server to draw the questions and start the clock.
---@realm client
function PANEL:Begin()
    if ( self.state != STATE_BRIEF ) then return end

    surface.PlaySound(MARAUTH_SOUNDS_UI_ENTER)

    self:SetState(STATE_LOADING)

    local payload = { token = self.token }

    net.Start("marauth.quiz.begin")
        net.WriteTable(payload)
    net.SendToServer()
end

--- Receives the drawn questions from `quiz.questions` and opens the first one.
---@realm client
---@param payload table `{ token, timeLimit, questions = { { text, section, maxSelections, bMultiple, choices } } }`.
function PANEL:SetQuestions(payload)
    self.questions = payload.questions
    self.picks = {}
    self.deadline = SysTime() + ( tonumber(payload.timeLimit) or 0 )

    self:SetState(STATE_QUESTION)
    self:GoTo(1, true)
end

--- Shows the question at `index`. The outgoing question fades first and the new one cascades in after it.
---@realm client
---@param index number Question index.
---@param bInstant? boolean Skip the outgoing fade.
function PANEL:GoTo(index, bInstant)
    if ( !self.questions[index] ) then return end

    local bFromReview = self.state == STATE_REVIEW
    if ( bFromReview ) then
        self:SetState(STATE_QUESTION)
        bInstant = true
    end

    if ( index == self.current and !bInstant ) then return end

    self.current = index
    self.focusChoice = nil

    if ( bInstant ) then
        self.displayIndex = index
        self.swapOutAt = nil
        self.swapInAt = SysTime()
        return
    end

    self.swapOutAt = SysTime()
end

--- Advances the swap between questions once the outgoing one has faded.
---@realm client
function PANEL:AdvanceSwap()
    if ( !self.swapOutAt ) then return end
    if ( Progress(self.swapOutAt, SWAP_OUT_DURATION) < 1 ) then return end

    self.swapOutAt = nil
    self.displayIndex = self.current
    self.swapInAt = SysTime()
end

--- Whether the question at `index` has at least one pick.
---@realm client
---@param index number Question index.
---@return boolean bAnswered
function PANEL:IsAnswered(index)
    local picks = self.picks[index]

    return istable(picks) and #picks > 0
end

--- Whether a choice is currently picked.
---@realm client
---@param index number Question index.
---@param choiceIndex number Choice index.
---@return boolean bPicked
function PANEL:IsPicked(index, choiceIndex)
    local picks = self.picks[index]
    if ( !istable(picks) ) then return false end

    for i = 1, #picks do
        if ( picks[i] == choiceIndex ) then return true end
    end

    return false
end

--- How many questions have an answer.
---@realm client
---@return number count
function PANEL:GetAnsweredCount()
    local count = 0
    for i = 1, #self.questions do
        if ( self:IsAnswered(i) ) then
            count = count + 1
        end
    end

    return count
end

--- Picks or unpicks a choice on the current question. A single-answer question swaps its pick; a multiple-answer one toggles up to its limit.
---@realm client
---@param choiceIndex number Choice index.
function PANEL:Pick(choiceIndex)
    if ( self.state != STATE_QUESTION or self.swapOutAt ) then return end

    local index = self.current
    local question = self.questions[index]
    if ( !istable(question) or !question.choices[choiceIndex] ) then return end

    local picks = self.picks[index] or {}
    self.picks[index] = picks
    self.focusChoice = choiceIndex

    for i = 1, #picks do
        if ( picks[i] == choiceIndex ) then
            table.remove(picks, i)
            surface.PlaySound(MARAUTH_SOUNDS_QUIZ_PICK)
            return
        end
    end

    local maxSelections = tonumber(question.maxSelections) or 1
    if ( maxSelections <= 1 ) then
        self.picks[index] = { choiceIndex }
    elseif ( #picks < maxSelections ) then
        picks[#picks + 1] = choiceIndex
    else
        return
    end

    surface.PlaySound(MARAUTH_SOUNDS_QUIZ_PICK)
end

--- Moves the keyboard focus up or down the current question's choices.
---@realm client
---@param step number +1 for down, -1 for up.
function PANEL:MoveFocus(step)
    local question = self.questions[self.current]
    if ( !istable(question) ) then return end

    local count = #question.choices
    local focus = self.focusChoice or ( step > 0 and 0 or count + 1 )

    self.focusChoice = math.Clamp(focus + step, 1, count)
end

--- Goes to the next question, or to the review screen after the last one.
---@realm client
function PANEL:Next()
    if ( self.state != STATE_QUESTION ) then return end

    surface.PlaySound(MARAUTH_SOUNDS_BUTTON_CLICK)

    if ( self.current < #self.questions ) then
        self:GoTo(self.current + 1)
        return
    end

    self:OpenReview()
end

--- Goes back one question.
---@realm client
function PANEL:Previous()
    if ( self.state != STATE_QUESTION or self.current <= 1 ) then return end

    surface.PlaySound(MARAUTH_SOUNDS_UI_BACK)

    self:GoTo(self.current - 1)
end

--- Opens the review grid.
---@realm client
function PANEL:OpenReview()
    if ( self.state != STATE_QUESTION ) then return end

    self:SetState(STATE_REVIEW)
end

--- Leaves the review grid for the question the player was last on.
---@realm client
function PANEL:BackToQuestions()
    if ( self.state != STATE_REVIEW ) then return end

    surface.PlaySound(MARAUTH_SOUNDS_UI_BACK)

    self:GoTo(self.current, true)
end

--- Sends the answers for scoring. Unanswered questions go as they are and score as wrong on the server.
---@realm client
function PANEL:Submit()
    if ( self.state != STATE_QUESTION and self.state != STATE_REVIEW ) then return end

    surface.PlaySound(MARAUTH_SOUNDS_UI_ENTER)

    self:SetState(STATE_SUBMITTING)

    local payload = {
        token = self.token,
        answers = self.picks,
    }

    net.Start("marauth.quiz.submit")
        net.WriteTable(payload)
    net.SendToServer()
end

--- Receives the result from `quiz.result` and plays the result screen.
---@realm client
---@param result table `{ bPass, score, total, passMark, review, bForfeit, cooldownRemaining, message, guide }`.
function PANEL:ShowResult(result)
    self.result = result
    self.bFinished = true
    self.bConfirmLeave = false
    self.bResultCued = false

    self:SetState(STATE_RESULT)
end

--- Opens the guide the quiz is based on in the Steam overlay browser.
---@realm client
function PANEL:OpenGuide()
    local guide = ( istable(self.result) and self.result.guide ) or self.brief.guide
    if ( !istable(guide) or !isstring(guide.url) ) then return end

    gui.OpenURL(guide.url)
end

--- Handles a request to leave. Leaving a begun attempt that would forfeit asks first; anything else closes straight away.
---@realm client
function PANEL:RequestLeave()
    local bBegun = self.state == STATE_LOADING or self.state == STATE_QUESTION or self.state == STATE_REVIEW
    if ( bBegun and self.brief.bForfeitOnLeave ) then
        self.bConfirmLeave = true
        self.confirmAt = SysTime()
        self.hoveredID = nil
        return
    end

    self:Close()
end

--- Leaves after confirming, forfeiting the attempt.
---@realm client
function PANEL:ConfirmLeave()
    self:Close()
end

--- Dismisses the leave confirmation and carries on.
---@realm client
function PANEL:DismissLeave()
    self.bConfirmLeave = false
    self.hoveredID = nil
end

--- Fades the panel out and removes it. Removal tells the server the attempt was closed unless a result already ended it.
---@realm client
function PANEL:Close()
    if ( self.closeAt ) then return end

    surface.PlaySound(MARAUTH_SOUNDS_UI_BACK)

    self.closeAt = SysTime()
    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)
end

--- Tells the server the attempt was closed, unless it already finished.
---@realm client
function PANEL:OnRemove()
    if ( marauth.ui.quizFrame == self ) then
        marauth.ui.quizFrame = nil
    end

    if ( self.bFinished or !isstring(self.token) ) then return end

    local payload = { token = self.token }

    net.Start("marauth.quiz.cancel")
        net.WriteTable(payload)
    net.SendToServer()
end

--- Routes Escape: it closes an open confirmation, asks before forfeiting a begun attempt, and closes anything else.
---@realm client
function PANEL:OnEscape()
    if ( self.bConfirmLeave ) then
        self:DismissLeave()
        return
    end

    if ( self.state == STATE_SUBMITTING ) then return end

    self:RequestLeave()
end

--- Keeps the panel full-screen, takes Escape back from the pause menu, tracks the hovered control, advances transitions and runs the clock.
---@realm client
function PANEL:Think()
    if ( self.closeAt ) then
        if ( Progress(self.closeAt, CLOSE_DURATION) >= 1 ) then
            self:Remove()
        end

        return
    end

    if ( self:GetWide() != ScrW() or self:GetTall() != ScrH() ) then
        self:SetSize(ScrW(), ScrH())
        self.wrapCache = {}
    end

    if ( marauth.kit and marauth.kit.TakeEscape() ) then
        self:OnEscape()
    end

    self:UpdateHover()
    self:AdvanceSwap()
    self:CheckDeadline()
    self:CheckResultCue()
end

--- Submits automatically when the clock runs out.
---@realm client
function PANEL:CheckDeadline()
    if ( !self.deadline ) then return end
    if ( self.state != STATE_QUESTION and self.state != STATE_REVIEW ) then return end
    if ( SysTime() < self.deadline ) then return end

    self.bConfirmLeave = false
    self:Submit()
end

--- Plays the pass or fail cue the moment the result dial finishes counting.
---@realm client
function PANEL:CheckResultCue()
    if ( self.state != STATE_RESULT or self.bResultCued ) then return end
    if ( SysTime() < self.stateAt + COUNT_DELAY + COUNT_DURATION ) then return end

    self.bResultCued = true

    surface.PlaySound(self.result.bPass and MARAUTH_SOUNDS_QUIZ_PASS or MARAUTH_SOUNDS_QUIZ_FAIL)
end

--- Registers a clickable area for this frame. Hotspots are rebuilt on every paint; the last one added wins where they overlap.
---@realm client
---@param id string Control id, used for hover state.
---@param x number Left edge.
---@param y number Top edge.
---@param width number Width.
---@param height number Height.
---@param method string Name of the panel method the click calls.
---@param arg any Argument passed to that method.
---@param bSound? boolean Whether hovering it plays the hover tick.
function PANEL:AddHotspot(id, x, y, width, height, method, arg, bSound)
    self.hotspots[#self.hotspots + 1] = {
        id = id,
        x = x,
        y = y,
        width = width,
        height = height,
        method = method,
        arg = arg,
        bSound = bSound,
    }
end

--- Returns the hotspot under the cursor, if any.
---@realm client
---@return table|nil hotspot
function PANEL:GetHotspotUnderCursor()
    local x, y = self:CursorPos()

    for i = #self.hotspots, 1, -1 do
        local spot = self.hotspots[i]
        if ( x >= spot.x and x <= spot.x + spot.width and y >= spot.y and y <= spot.y + spot.height ) then
            return spot
        end
    end

    return nil
end

--- Tracks which control the cursor is over, ticking when it moves onto a new one.
---@realm client
function PANEL:UpdateHover()
    local spot = self:GetHotspotUnderCursor()
    local id = spot and spot.id or nil

    if ( id != self.hoveredID ) then
        self.hoveredID = id

        if ( spot and spot.bSound ) then
            surface.PlaySound(MARAUTH_SOUNDS_BUTTON_HOVER)
        end
    end

    self:SetCursor(spot and "hand" or "arrow")
end

--- Returns the eased hover fraction of a control, damped toward 1 while it is hovered.
---@realm client
---@param id string Control id.
---@return number fraction
function PANEL:GetHover(id)
    local target = ( self.hoveredID == id ) and 1 or 0
    local value = Damp(self.hover[id] or 0, target, 18)

    self.hover[id] = value

    return value
end

--- Clicks the control under the cursor.
---@realm client
---@param code number Mouse button.
function PANEL:OnMousePressed(code)
    if ( code != MOUSE_LEFT or self.closeAt ) then return end

    local spot = self:GetHotspotUnderCursor()
    if ( !spot ) then return end

    self.ripples[spot.id] = SysTime()

    local method = self[spot.method]
    if ( isfunction(method) ) then
        method(self, spot.arg)
    end
end

--- Keyboard control: number keys answer, arrows and Space move and pick, Enter goes forward, Backspace goes back.
---@realm client
---@param key number KEY_ code.
function PANEL:OnKeyCodePressed(key)
    if ( self.closeAt ) then return end

    local bEnter = key == KEY_ENTER or key == KEY_PAD_ENTER

    if ( self.bConfirmLeave ) then
        if ( bEnter or key == KEY_BACKSPACE ) then
            self:DismissLeave()
        end

        return
    end

    if ( self.state == STATE_BRIEF ) then
        if ( bEnter or key == KEY_SPACE ) then
            self:Begin()
        end
    elseif ( self.state == STATE_QUESTION ) then
        self:HandleQuestionKey(key, bEnter)
    elseif ( self.state == STATE_REVIEW ) then
        if ( bEnter ) then
            self:Submit()
        elseif ( key == KEY_BACKSPACE or key == KEY_LEFT ) then
            self:BackToQuestions()
        end
    elseif ( self.state == STATE_RESULT ) then
        if ( bEnter or key == KEY_SPACE ) then
            self:Close()
        end
    end
end

--- Keyboard control on a question.
---@realm client
---@param key number KEY_ code.
---@param bEnter boolean Whether the key is Enter.
function PANEL:HandleQuestionKey(key, bEnter)
    local number = NUMBER_KEYS[key]
    if ( number ) then
        self:Pick(number)
    elseif ( key == KEY_DOWN ) then
        self:MoveFocus(1)
    elseif ( key == KEY_UP ) then
        self:MoveFocus(-1)
    elseif ( key == KEY_SPACE and self.focusChoice ) then
        self:Pick(self.focusChoice)
    elseif ( bEnter or key == KEY_RIGHT ) then
        self:Next()
    elseif ( key == KEY_BACKSPACE or key == KEY_LEFT ) then
        self:Previous()
    end
end

--- Word-wraps text to a width, cached per panel. Phrase references resolve first, so a schema's questions and choices may be `@key` values.
---@realm client
---@param text string Text to wrap.
---@param font string Font name.
---@param width number Available width in pixels.
---@return table wrapped `{ lines = string[], widest = number }`.
function PANEL:Wrap(text, font, width)
    text = marauth.language:Translate(text)

    local byFont = self.wrapCache[font]
    if ( !byFont ) then
        byFont = {}
        self.wrapCache[font] = byFont
    end

    local widthKey = math.floor(width)
    local byWidth = byFont[widthKey]
    if ( !byWidth ) then
        byWidth = {}
        byFont[widthKey] = byWidth
    end

    local cached = byWidth[text]
    if ( cached ) then return cached end

    surface.SetFont(font)

    local lines = {}
    local current = ""

    for word in string.gmatch(text, "%S+") do
        local candidate = ( current == "" ) and word or ( current .. " " .. word )
        if ( current != "" and surface.GetTextSize(candidate) > width ) then
            lines[#lines + 1] = current
            current = word
        else
            current = candidate
        end
    end

    if ( current != "" ) then
        lines[#lines + 1] = current
    end

    local widest = 0
    for i = 1, #lines do
        widest = math.max(widest, surface.GetTextSize(lines[i]))
    end

    cached = { lines = lines, widest = widest }
    byWidth[text] = cached

    return cached
end

--- Returns the reveal of the element at `index` in the current screen's cascade: its opacity, and how far below its resting place it still sits.
---@realm client
---@param index number Zero-based cascade position.
---@return number alpha
---@return number offset
function PANEL:Reveal(index)
    local fraction = Smooth(Progress(self.stateAt + index * REVEAL_STAGGER, REVEAL_DURATION))

    return fraction, ( 1 - fraction ) * Unit(3)
end

--- Returns the reveal of a question element: fading out while the previous question leaves, cascading in once the new one arrives.
---@realm client
---@param index number Zero-based cascade position.
---@return number alpha
---@return number offset
function PANEL:QuestionReveal(index)
    if ( self.swapOutAt ) then
        local fraction = Smooth(Progress(self.swapOutAt, SWAP_OUT_DURATION))
        return 1 - fraction, -fraction * Unit(3)
    end

    local fraction = Smooth(Progress(( self.swapInAt or self.stateAt ) + index * REVEAL_STAGGER, REVEAL_DURATION))

    return fraction, ( 1 - fraction ) * Unit(3)
end

--- Paints a circular control: a ring that fills from its centre and inverts its glyph on hover, the verb letterspaced beneath and a key hint under that. The primary control of a screen carries a slowly turning broken ring.
---@realm client
---@param id string Control id.
---@param cx number Centre x.
---@param cy number Centre y.
---@param glyph string Glyph drawn in the ring.
---@param label string Verb under the ring.
---@param hint string|nil Key hint under the verb.
---@param alpha number Alpha multiplier.
---@param method string|nil Panel method the click calls; nil draws it disabled.
---@param arg any Argument for that method.
---@param bPrimary? boolean Whether this is the screen's recommended action.
function PANEL:PaintNode(id, cx, cy, glyph, label, hint, alpha, method, arg, bPrimary)
    local radius = Unit(12)
    local thickness = math.max(1, Unit(0.7))
    local bEnabled = method != nil
    local hover = bEnabled and self:GetHover(id) or 0
    local baseAlpha = bEnabled and alpha or alpha * 0.3

    if ( bPrimary and bEnabled ) then
        local spin = ( SysTime() * 24 ) % 360

        Arc(cx, cy, radius + Unit(3.5), thickness, spin, 100, MARAUTH_COLOR_WHITE, baseAlpha * 0.35)
        Arc(cx, cy, radius + Unit(3.5), thickness, spin + 180, 100, MARAUTH_COLOR_WHITE, baseAlpha * 0.35)
    end

    Ring(cx, cy, radius, thickness, MARAUTH_COLOR_WHITE, baseAlpha * ( 0.45 + 0.55 * hover ))
    Disc(cx, cy, radius * hover, MARAUTH_COLOR_WHITE, baseAlpha * hover)
    Text(glyph, FONT_GLYPH, cx, cy, Mix(MARAUTH_COLOR_WHITE, MARAUTH_COLOR_BLACK, hover), baseAlpha, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local pressed = self.ripples[id]
    if ( pressed ) then
        local fraction = Progress(pressed, 0.45)
        if ( fraction < 1 ) then
            Ring(cx, cy, radius * ( 1 + OutCubic(fraction) * 0.7 ), thickness, MARAUTH_COLOR_WHITE, baseAlpha * ( 1 - fraction ) * 0.6)
        end
    end

    local spacedLabel = Spaced(label)
    local captionTall = draw.GetFontHeight(FONT_CAPTION)
    local labelY = cy + radius + Unit(5)

    Text(spacedLabel, FONT_CAPTION, cx, labelY, MARAUTH_COLOR_WHITE, baseAlpha * ( 0.6 + 0.4 * hover ), TEXT_ALIGN_CENTER)

    if ( hint ) then
        Text(Spaced(hint), FONT_CAPTION, cx, labelY + captionTall + Unit(1.5), MARAUTH_COLOR_WHITE, baseAlpha * 0.25, TEXT_ALIGN_CENTER)
    end

    if ( !bEnabled ) then return end

    local halfWidth = math.max(radius + Unit(4), TextWidth(spacedLabel, FONT_CAPTION) / 2 + Unit(2))
    local top = cy - radius - Unit(4)

    self:AddHotspot(id, cx - halfWidth, top, halfWidth * 2, ( labelY + captionTall * 2 + Unit(2) ) - top, method, arg, true)
end

--- Paints a letterspaced text link with an underline that sweeps out from its centre on hover.
---@realm client
---@param id string Control id.
---@param label string Link text.
---@param x number Anchor x.
---@param y number Top edge.
---@param alignX number TEXT_ALIGN_LEFT, _CENTER or _RIGHT.
---@param alpha number Alpha multiplier.
---@param method string Panel method the click calls.
---@param hint? string Key hint drawn beside it.
function PANEL:PaintLink(id, label, x, y, alignX, alpha, method, hint)
    local spaced = Spaced(label)
    local width = TextWidth(spaced, FONT_CAPTION)
    local tall = draw.GetFontHeight(FONT_CAPTION)
    local hover = self:GetHover(id)
    local left = x

    if ( alignX == TEXT_ALIGN_RIGHT ) then
        left = x - width
    elseif ( alignX == TEXT_ALIGN_CENTER ) then
        left = x - width / 2
    end

    Text(spaced, FONT_CAPTION, left, y, MARAUTH_COLOR_WHITE, alpha * ( 0.55 + 0.45 * hover ))
    Rule(left + width / 2 * ( 1 - hover ), y + tall + Unit(1), width * hover, MARAUTH_COLOR_WHITE, alpha * 0.8)

    if ( hint ) then
        local spacedHint = Spaced(hint)
        local hintX = ( alignX == TEXT_ALIGN_RIGHT ) and ( left - Unit(5) ) or ( left + width + Unit(5) )
        local hintAlign = ( alignX == TEXT_ALIGN_RIGHT ) and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT

        Text(spacedHint, FONT_CAPTION, hintX, y, MARAUTH_COLOR_WHITE, alpha * 0.22, hintAlign)
    end

    self:AddHotspot(id, left - Unit(3), y - Unit(2), width + Unit(6), tall + Unit(5), method, nil, true)
end

--- Paints a letterspaced word one letter at a time, each rising into place after the one before.
---@realm client
---@param word string The word.
---@param font string Font name.
---@param cx number Centre x.
---@param y number Top edge.
---@param color Color Colour.
---@param alpha number Alpha multiplier.
---@param startedAt number SysTime the cascade begins.
function PANEL:PaintCascade(word, font, cx, y, color, alpha, startedAt)
    local spaced = Spaced(word)

    surface.SetFont(font)

    local total = surface.GetTextSize(spaced)
    local x = cx - total / 2
    local index = 0

    for _, code in utf8.codes(spaced) do
        local character = utf8.char(code)
        local width = surface.GetTextSize(character)

        if ( character != " " ) then
            local fraction = Smooth(Progress(startedAt + index * 0.035, 0.3))

            Text(character, font, x, y + ( 1 - fraction ) * Unit(4), color, alpha * fraction)

            index = index + 1
        end

        x = x + width
    end
end

--- Darkens and blurs the game behind the panel, with soft falloff at the top and bottom instead of a frame.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintBackdrop(width, height, alpha)
    marauth.render().Rect(0, 0, width, height):Color(Tint(MARAUTH_COLOR_BLACK, 0)):Blur(alpha):Draw()

    marauth.render.Draw(0, 0, 0, width, height, Tint(MARAUTH_COLOR_BLACK, alpha * 0.8))
    marauth.render.DrawMaterial(0, 0, 0, width, height * 0.3, Tint(MARAUTH_COLOR_BLACK, alpha * 0.6), MARAUTH_MATERIAL_GRADIENT_UP)
    marauth.render.DrawMaterial(0, 0, height * 0.7, width, height * 0.3, Tint(MARAUTH_COLOR_BLACK, alpha * 0.6), MARAUTH_MATERIAL_GRADIENT_DOWN)

    Glow(width / 2, height * 0.48, width * 0.9, height * 0.9, MARAUTH_COLOR_WHITE, alpha * 0.03)
end

--- Paints the frame's fixed furniture: the quiz name top left and the way out top right.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintChrome(width, height, alpha)
    local margin = Unit(18)

    Text(Spaced(marauth.language:Translate(self.brief.name or "@quiz.default.name")), FONT_CAPTION, margin, Unit(16), MARAUTH_COLOR_WHITE, alpha * 0.45)

    if ( self.state == STATE_SUBMITTING ) then return end

    local label = ( self.state == STATE_RESULT ) and marauth.language:Get("quiz.action.close") or marauth.language:Get("quiz.action.leave")

    self:PaintLink("leave", label, width - margin, Unit(16), TEXT_ALIGN_RIGHT, alpha, "OnEscape", marauth.language:Get("quiz.key.esc"))
end

--- Paints the brief: the title, what the attempt involves in numbers, its rules and the way into the guide.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintBrief(width, height, alpha)
    local brief = self.brief
    local cx = width / 2
    local column = math.min(width * 0.62, Unit(380))
    local y = height * 0.17
    local headlineTall = draw.GetFontHeight(FONT_HEADLINE)
    local bodyTall = draw.GetFontHeight(FONT_BODY)
    local captionTall = draw.GetFontHeight(FONT_CAPTION)

    local a, dy = self:Reveal(0)
    Text(Spaced(marauth.language:Get("quiz.brief.title")), FONT_CAPTION, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.4, TEXT_ALIGN_CENTER)
    y = y + captionTall + Unit(6)

    a, dy = self:Reveal(1)

    local headline = self:Wrap(marauth.language:Translate(brief.name or "@quiz.default.name"), FONT_HEADLINE, column)
    for i = 1, #headline.lines do
        Text(headline.lines[i], FONT_HEADLINE, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a, TEXT_ALIGN_CENTER)
        y = y + headlineTall
    end

    y = y + Unit(6)

    a = self:Reveal(2)
    Hairline(cx, y, column * 0.6 * a, MARAUTH_COLOR_WHITE, alpha * 0.3)
    y = y + Unit(9)

    if ( isstring(brief.description) and brief.description != "" ) then
        a, dy = self:Reveal(3)

        local description = self:Wrap(marauth.language:Translate(brief.description), FONT_BODY, column * 0.85)
        for i = 1, #description.lines do
            Text(description.lines[i], FONT_BODY, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.7, TEXT_ALIGN_CENTER)
            y = y + bodyTall
        end

        y = y + Unit(14)
    end

    y = self:PaintBriefStats(cx, y, column, alpha) + Unit(14)

    a, dy = self:Reveal(9)

    local rules = { marauth.language:Get("quiz.brief.rule.random") }
    if ( brief.bForfeitOnLeave ) then
        rules[#rules + 1] = marauth.language:Get("quiz.brief.rule.forfeit")
    end

    for i = 1, #rules do
        Text(rules[i], FONT_BODY, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.45, TEXT_ALIGN_CENTER)
        y = y + bodyTall
    end

    if ( istable(brief.guide) ) then
        y = y + Unit(8)
        a, dy = self:Reveal(10)

        Text(marauth.language:Get("quiz.brief.guide", brief.guide.name), FONT_BODY, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.75, TEXT_ALIGN_CENTER)
        y = y + bodyTall + Unit(5)

        self:PaintLink("guide", marauth.language:Get("quiz.brief.openGuide", GLYPH_LINK), cx, y + dy, TEXT_ALIGN_CENTER, alpha * a, "OpenGuide")
    end

    a = self:Reveal(11)
    self:PaintNode("begin", cx, height - Unit(52), GLYPH_NEXT, marauth.language:Get("quiz.action.begin"), marauth.language:Get("quiz.key.enter"), alpha * a, "Begin", nil, true)
end

--- Paints the brief's row of figures: questions, pass mark, time limit and lockout.
---@realm client
---@param cx number Centre x.
---@param y number Top edge.
---@param column number Row width.
---@param alpha number Alpha multiplier.
---@return number bottom The y below the row.
function PANEL:PaintBriefStats(cx, y, column, alpha)
    local brief = self.brief
    local stats = {
        { value = tostring(brief.questionCount or #self.questions), label = marauth.language:Get("quiz.stat.questions") },
        { value = tostring(brief.passMark or 0), label = marauth.language:Get("quiz.stat.correctToPass") },
    }

    if ( ( tonumber(brief.timeLimit) or 0 ) > 0 ) then
        local value, unit = SplitDuration(brief.timeLimit)
        stats[#stats + 1] = { value = value, label = marauth.language:Get("quiz.stat.toFinish", marauth.language:GetPlural(unit, tonumber(value))) }
    end

    if ( ( tonumber(brief.cooldown) or 0 ) > 0 ) then
        local value, unit = SplitDuration(brief.cooldown)
        stats[#stats + 1] = { value = value, label = marauth.language:Get("quiz.stat.lockout", marauth.language:GetPlural(unit, tonumber(value))) }
    end

    local statTall = draw.GetFontHeight(FONT_STAT)
    local captionTall = draw.GetFontHeight(FONT_CAPTION)
    local spacing = column / #stats

    for i = 1, #stats do
        local a, dy = self:Reveal(4 + i)
        local x = cx - column / 2 + spacing * ( i - 0.5 )

        Text(stats[i].value, FONT_STAT, x, y + dy, MARAUTH_COLOR_WHITE, alpha * a, TEXT_ALIGN_CENTER)
        Text(Spaced(stats[i].label), FONT_CAPTION, x, y + statTall + Unit(1) + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.4, TEXT_ALIGN_CENTER)
    end

    return y + statTall + Unit(1) + captionTall
end

--- Paints a waiting state: a turning arc over a faint track, with a caption.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
---@param label string Caption.
function PANEL:PaintWaiting(width, height, alpha, label)
    local cx = width / 2
    local cy = height / 2
    local radius = Unit(14)
    local thickness = math.max(1, Unit(0.8))
    local a = self:Reveal(0)

    Ring(cx, cy, radius, thickness, MARAUTH_COLOR_WHITE, alpha * a * 0.12)
    Arc(cx, cy, radius, thickness, ( SysTime() * 300 ) % 360, 80, MARAUTH_COLOR_WHITE, alpha * a * 0.8)
    Text(Spaced(label), FONT_CAPTION, cx, cy + radius + Unit(8), MARAUTH_COLOR_WHITE, alpha * a * 0.6, TEXT_ALIGN_CENTER)
end

--- Paints the clock, top centre. It turns to a warning in the last two minutes and pulses in the last thirty seconds.
---@realm client
---@param width number Panel width.
---@param alpha number Alpha multiplier.
function PANEL:PaintClock(width, alpha)
    if ( !self.deadline ) then return end

    local remaining = math.max(0, self.deadline - SysTime())
    local color = MARAUTH_COLOR_WHITE
    local clockAlpha = 0.8

    if ( remaining <= TIMER_CRITICAL ) then
        color = MARAUTH_COLOR_ERROR
        clockAlpha = 0.7 + 0.3 * math.abs(math.sin(SysTime() * 4))
    elseif ( remaining <= TIMER_WARNING ) then
        color = MARAUTH_COLOR_WARNING
    end

    Text(FormatClock(remaining), FONT_TIMER, width / 2, Unit(12), color, alpha * clockAlpha, TEXT_ALIGN_CENTER)
end

--- Paints the progress rail under the clock: one pip per question, filled once answered, ringed where the player is. Pips are clickable.
---@realm client
---@param width number Panel width.
---@param alpha number Alpha multiplier.
function PANEL:PaintRail(width, alpha)
    local count = #self.questions
    if ( count == 0 ) then return end

    local cx = width / 2
    local y = Unit(34)
    local rail = math.min(width * 0.5, Unit(300))
    local spacing = ( count > 1 ) and rail / ( count - 1 ) or 0
    local left = cx - rail / 2
    local thickness = math.max(1, Unit(0.6))

    Hairline(cx, y, rail + Unit(24), MARAUTH_COLOR_WHITE, alpha * 0.12)

    for i = 1, count do
        local x = ( count > 1 ) and ( left + ( i - 1 ) * spacing ) or cx
        local id = NumberedID(pipIDs, "pip", i)
        local hover = self:GetHover(id)

        if ( i == self.current ) then
            Ring(x, y, Unit(3), thickness, MARAUTH_COLOR_WHITE, alpha)
        end

        if ( self:IsAnswered(i) ) then
            Disc(x, y, Unit(1.5) + hover * Unit(0.6), MARAUTH_COLOR_WHITE, alpha * 0.85)
        else
            Disc(x, y, Unit(1.1) + hover * Unit(0.6), MARAUTH_COLOR_WHITE, alpha * ( 0.22 + 0.4 * hover ))
        end

        if ( hover > 0.01 ) then
            Text(string.format("%02d", i), FONT_CAPTION, x, y + Unit(5), MARAUTH_COLOR_WHITE, alpha * hover * 0.7, TEXT_ALIGN_CENTER)
        end

        local hitWidth = math.max(spacing, Unit(4))

        self:AddHotspot(id, x - hitWidth / 2, y - Unit(5), hitWidth, Unit(10), "GoTo", i, false)
    end
end

--- Measures a question for the panel's width: its wrapped text, each choice's wrapped rows and the heights they take. Kept until the question, the width or the fonts change, so painting does not re-wrap every frame.
---@realm client
---@param question table The question being shown.
---@param width number Panel width.
---@return table layout
function PANEL:GetQuestionLayout(question, width)
    local cached = self.questionLayout
    if ( cached and cached.question == question and cached.width == width and cached.generation == marauth.fonts.generation ) then return cached end

    local column = math.min(width * 0.56, Unit(330))
    local markerRadius = Unit(6)
    local textWidth = column - ( markerRadius * 2 + Unit(8) )
    local questionTall = draw.GetFontHeight(FONT_QUESTION)
    local choiceTall = draw.GetFontHeight(FONT_CHOICE)
    local captionTall = draw.GetFontHeight(FONT_CAPTION)
    local wrapped = self:Wrap(question.text, FONT_QUESTION, column)

    local rows = {}
    local choicesHeight = 0
    for i = 1, #question.choices do
        local lines = self:Wrap(question.choices[i], FONT_CHOICE, textWidth)
        local rowHeight = math.max(markerRadius * 2, #lines.lines * choiceTall) + Unit(7)

        rows[i] = { wrapped = lines, height = rowHeight }
        choicesHeight = choicesHeight + rowHeight
    end

    local headerHeight = captionTall + Unit(5) + #wrapped.lines * questionTall + Unit(4)
    if ( question.bMultiple ) then
        headerHeight = headerHeight + captionTall + Unit(3)
    end

    headerHeight = headerHeight + Unit(8)

    cached = {
        question = question,
        width = width,
        generation = marauth.fonts.generation,
        column = column,
        markerRadius = markerRadius,
        wrapped = wrapped,
        rows = rows,
        choicesHeight = choicesHeight,
        headerHeight = headerHeight,
    }
    self.questionLayout = cached

    return cached
end

--- Paints the current question: the oversized ghost numeral, its section in the guide, the question and its choices, with navigation beneath.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintQuestion(width, height, alpha)
    self:PaintClock(width, alpha)
    self:PaintRail(width, alpha)

    local index = self.displayIndex
    local question = self.questions[index]
    if ( !istable(question) ) then return end

    local layout = self:GetQuestionLayout(question, width)
    local cx = width / 2
    local column = layout.column
    local left = cx - column / 2
    local markerRadius = layout.markerRadius
    local textX = left + markerRadius * 2 + Unit(8)
    local questionTall = draw.GetFontHeight(FONT_QUESTION)
    local choiceTall = draw.GetFontHeight(FONT_CHOICE)
    local captionTall = draw.GetFontHeight(FONT_CAPTION)
    local wrapped = layout.wrapped
    local rows = layout.rows

    local top = math.max(Unit(56), ( height - layout.headerHeight - layout.choicesHeight ) / 2 - Unit(10))
    local y = top

    local a, dy = self:QuestionReveal(0)
    Text(string.format("%02d", index), FONT_GHOST, left - Unit(10), top - draw.GetFontHeight(FONT_GHOST) * 0.2 + dy, MARAUTH_COLOR_WHITE, alpha * a * GHOST_ALPHA, TEXT_ALIGN_RIGHT)
    Text(Spaced(marauth.language:Translate(question.section or MARAUTH_QUIZ_DEFAULT_SECTION)), FONT_CAPTION, left, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.45)
    y = y + captionTall + Unit(5)

    a, dy = self:QuestionReveal(1)
    for i = 1, #wrapped.lines do
        Text(wrapped.lines[i], FONT_QUESTION, left, y + dy, MARAUTH_COLOR_WHITE, alpha * a)
        y = y + questionTall
    end

    y = y + Unit(4)

    if ( question.bMultiple ) then
        Text(Spaced(marauth.language:Get("quiz.question.selectAll")), FONT_CAPTION, left, y + Unit(3) + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.5)
        y = y + captionTall + Unit(3)
    end

    y = y + Unit(8)

    local bAnswered = self:IsAnswered(index)

    for i = 1, #rows do
        self:PaintChoice(index, i, rows[i], left, y, column, textX, markerRadius, choiceTall, bAnswered, alpha)
        y = y + rows[i].height
    end

    self:PaintQuestionNav(width, height, alpha)
end

--- Paints one choice row: its marker with the key that picks it, the wrapped answer, a soft glow and an underline sweep while hovered or focused.
---@realm client
---@param index number Question index.
---@param choiceIndex number Choice index.
---@param row table `{ wrapped, height }`.
---@param left number Column left edge.
---@param top number Row top edge.
---@param column number Column width.
---@param textX number Left edge of the answer text.
---@param markerRadius number Marker radius.
---@param choiceTall number Line height of the answer font.
---@param bAnswered boolean Whether the question has any pick.
---@param alpha number Alpha multiplier.
function PANEL:PaintChoice(index, choiceIndex, row, left, top, column, textX, markerRadius, choiceTall, bAnswered, alpha)
    local question = self.questions[index]
    local id = NumberedID(choiceIDs, "choice", choiceIndex)
    local a, dy = self:QuestionReveal(choiceIndex + 1)
    local hover = self:GetHover(id)
    local bPicked = self:IsPicked(index, choiceIndex)
    local emphasis = math.max(hover, ( self.focusChoice == choiceIndex ) and 0.7 or 0)
    local cy = top + row.height / 2 + dy
    local markerX = left + markerRadius
    local thickness = math.max(1, Unit(0.6))
    local lineCount = #row.wrapped.lines
    local textTop = cy - lineCount * choiceTall / 2

    Glow(left + column / 2, cy, column * 1.25, row.height * 2.2, MARAUTH_COLOR_WHITE, alpha * a * 0.07 * emphasis)

    if ( question.bMultiple ) then
        if ( bPicked ) then
            Square(markerX, cy, markerRadius * 0.9, nil, MARAUTH_COLOR_WHITE, alpha * a)
        else
            Square(markerX, cy, markerRadius * 0.9, thickness, MARAUTH_COLOR_WHITE, alpha * a * ( 0.35 + 0.5 * emphasis ))
        end
    elseif ( bPicked ) then
        Disc(markerX, cy, markerRadius, MARAUTH_COLOR_WHITE, alpha * a)
    else
        Ring(markerX, cy, markerRadius, thickness, MARAUTH_COLOR_WHITE, alpha * a * ( 0.35 + 0.5 * emphasis ))
    end

    local keyColor = bPicked and MARAUTH_COLOR_BLACK or MARAUTH_COLOR_WHITE
    local keyAlpha = bPicked and 1 or ( 0.55 + 0.45 * emphasis )
    Text(tostring(choiceIndex), FONT_KEY, markerX, cy, keyColor, alpha * a * keyAlpha, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local textAlpha = 0.8 + 0.2 * emphasis
    if ( bPicked ) then
        textAlpha = 1
    elseif ( bAnswered ) then
        textAlpha = 0.45 + 0.45 * emphasis
    end

    for i = 1, lineCount do
        Text(row.wrapped.lines[i], FONT_CHOICE, textX, textTop + ( i - 1 ) * choiceTall, MARAUTH_COLOR_WHITE, alpha * a * textAlpha)
    end

    Rule(textX, textTop + lineCount * choiceTall + Unit(0.5), row.wrapped.widest * emphasis, MARAUTH_COLOR_WHITE, alpha * a * 0.35)

    self:AddHotspot(id, left - Unit(6), top, column + Unit(12), row.height, "Pick", choiceIndex, true)
end

--- Paints the navigation under a question: back and forward controls either side of the question count, and the keyboard hint.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintQuestionNav(width, height, alpha)
    local cx = width / 2
    local y = height - Unit(52)
    local count = #self.questions
    local bLast = self.current >= count
    local question = self.questions[self.current]

    self:PaintNode("previous", cx - Unit(56), y, GLYPH_PREVIOUS, marauth.language:Get("quiz.action.previous"), marauth.language:Get("quiz.key.backspace"), alpha, ( self.current > 1 ) and "Previous" or nil)
    self:PaintNode("next", cx + Unit(56), y, GLYPH_NEXT, marauth.language:Get(bLast and "quiz.action.review" or "quiz.action.next"), marauth.language:Get("quiz.key.enter"), alpha, "Next", nil, self:IsAnswered(self.current))

    Text(string.format("%02d", self.current), FONT_TIMER, cx, y, MARAUTH_COLOR_WHITE, alpha * 0.85, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
    Text(Spaced(marauth.language:Get("quiz.progress.of", count)), FONT_CAPTION, cx, y + Unit(1.5), MARAUTH_COLOR_WHITE, alpha * 0.35, TEXT_ALIGN_CENTER)

    if ( istable(question) ) then
        local hint = marauth.language:Get("quiz.hint.answer", #question.choices)
        Text(Spaced(hint), FONT_CAPTION, cx, height - Unit(14), MARAUTH_COLOR_WHITE, alpha * 0.18, TEXT_ALIGN_CENTER)
    end
end

--- Paints the review grid: every question as a numbered node, filled once answered, with a warning for anything left blank and the submit control.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintReview(width, height, alpha)
    self:PaintClock(width, alpha)

    local cx = width / 2
    local count = #self.questions
    local answered = self:GetAnsweredCount()
    local unanswered = count - answered
    local captionTall = draw.GetFontHeight(FONT_CAPTION)
    local questionTall = draw.GetFontHeight(FONT_QUESTION)
    local y = height * 0.2

    local a, dy = self:Reveal(0)
    Text(Spaced(marauth.language:Get("quiz.review.title")), FONT_CAPTION, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.45, TEXT_ALIGN_CENTER)
    y = y + captionTall + Unit(5)

    a, dy = self:Reveal(1)
    Text(marauth.language:Get("quiz.review.answered", answered, count), FONT_QUESTION, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a, TEXT_ALIGN_CENTER)
    y = y + questionTall + Unit(16)

    local columns = math.min(REVIEW_COLUMNS, count)
    local rows = math.ceil(count / columns)
    local cell = Unit(22)
    local radius = Unit(7)
    local thickness = math.max(1, Unit(0.6))
    local gridLeft = cx - ( columns - 1 ) * cell / 2

    for i = 1, count do
        local column = ( i - 1 ) % columns
        local row = math.floor(( i - 1 ) / columns)
        local x = gridLeft + column * cell
        local cellY = y + radius + row * cell
        local id = NumberedID(reviewIDs, "review", i)
        local hover = self:GetHover(id)
        local ra, rdy = self:Reveal(2 + i * 0.35)
        local bAnswered = self:IsAnswered(i)

        if ( bAnswered ) then
            Disc(x, cellY + rdy, radius, MARAUTH_COLOR_WHITE, alpha * ra * ( 0.8 + 0.2 * hover ))
        else
            Ring(x, cellY + rdy, radius, thickness, MARAUTH_COLOR_WHITE, alpha * ra * ( 0.3 + 0.6 * hover ))
        end

        Text(tostring(i), FONT_KEY, x, cellY + rdy, bAnswered and MARAUTH_COLOR_BLACK or MARAUTH_COLOR_WHITE, alpha * ra * ( bAnswered and 1 or ( 0.5 + 0.5 * hover ) ), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

        self:AddHotspot(id, x - cell / 2, cellY - cell / 2, cell, cell, "GoTo", i, true)
    end

    y = y + rows * cell + Unit(10)

    a, dy = self:Reveal(14)

    if ( unanswered > 0 ) then
        Text(marauth.language:GetPlural("quiz.review.unanswered", unanswered), FONT_BODY, cx, y + dy, MARAUTH_COLOR_WARNING, alpha * a * 0.9, TEXT_ALIGN_CENTER)
    else
        Text(marauth.language:Get("quiz.review.complete"), FONT_BODY, cx, y + dy, MARAUTH_COLOR_WHITE, alpha * a * 0.5, TEXT_ALIGN_CENTER)
    end

    a = self:Reveal(15)

    local navY = height - Unit(52)
    self:PaintNode("back", cx - Unit(56), navY, GLYPH_PREVIOUS, marauth.language:Get("quiz.action.back"), marauth.language:Get("quiz.key.backspace"), alpha * a, "BackToQuestions")
    self:PaintNode("submit", cx + Unit(56), navY, GLYPH_NEXT, marauth.language:Get("quiz.action.submit"), marauth.language:Get("quiz.key.enter"), alpha * a, "Submit", nil, true)
end

--- Paints the result: the score counting up around a dial that marks the pass line, the outcome cascading in once it lands, what happens next and which parts of the guide to revise.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintResult(width, height, alpha)
    local result = self.result
    if ( !istable(result) ) then return end

    local cx = width / 2
    local total = math.max(1, tonumber(result.total) or 1)
    local score = math.Clamp(tonumber(result.score) or 0, 0, total)
    local passMark = math.Clamp(tonumber(result.passMark) or total, 0, total)
    local countFraction = OutCubic(Progress(self.stateAt + COUNT_DELAY, COUNT_DURATION))
    local revealAt = self.stateAt + COUNT_DELAY + COUNT_DURATION
    local outcomeFraction = Smooth(Progress(revealAt, 0.4))
    local outcomeColor = result.bPass and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR
    local radius = Unit(40)
    local thickness = math.max(2, Unit(1.4))
    local dialY = height * 0.32
    local a = self:Reveal(0)

    Glow(cx, dialY, radius * 5, radius * 5, outcomeColor, alpha * outcomeFraction * 0.08)
    Ring(cx, dialY, radius, thickness, MARAUTH_COLOR_WHITE, alpha * a * 0.1)
    Arc(cx, dialY, radius, thickness, -90, 360 * score / total * countFraction, Mix(MARAUTH_COLOR_WHITE, outcomeColor, outcomeFraction), alpha * a)

    local markAngle = math.rad(-90 + 360 * passMark / total)
    Disc(cx + math.cos(markAngle) * ( radius - thickness / 2 ), dialY + math.sin(markAngle) * ( radius - thickness / 2 ), Unit(1.6), MARAUTH_COLOR_WHITE, alpha * a * 0.8)

    local shown = math.floor(score * countFraction + 0.5)
    Text(tostring(shown), FONT_SCORE, cx, dialY + Unit(2), MARAUTH_COLOR_WHITE, alpha * a, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM)
    Text(Spaced(marauth.language:Get("quiz.progress.of", total)), FONT_CAPTION, cx, dialY + Unit(4), MARAUTH_COLOR_WHITE, alpha * a * 0.45, TEXT_ALIGN_CENTER)

    local y = dialY + radius + Unit(14)
    local word = marauth.language:Get(result.bPass and "quiz.result.passed" or "quiz.result.failed")

    self:PaintCascade(word, FONT_HEADLINE, cx, y, outcomeColor, alpha, revealAt)
    y = y + draw.GetFontHeight(FONT_HEADLINE) + Unit(6)

    local bodyTall = draw.GetFontHeight(FONT_BODY)
    local after = Smooth(Progress(revealAt + 0.25, 0.4))
    local lines = self:GetResultLines(result, score, total, passMark)

    for i = 1, #lines do
        Text(lines[i], FONT_BODY, cx, y, MARAUTH_COLOR_WHITE, alpha * after * ( i == 1 and 0.85 or 0.6 ), TEXT_ALIGN_CENTER)
        y = y + bodyTall
    end

    y = self:PaintResultReview(cx, y + Unit(12), alpha, revealAt + 0.45)

    local navAlpha = alpha * Smooth(Progress(revealAt + 0.5, 0.4))
    local navY = height - Unit(52)

    if ( istable(result.guide) ) then
        self:PaintNode("guide", cx - Unit(56), navY, GLYPH_LINK, marauth.language:Get("quiz.action.guide"), nil, navAlpha, "OpenGuide")
        self:PaintNode("close", cx + Unit(56), navY, GLYPH_CLOSE, marauth.language:Get("quiz.action.close"), marauth.language:Get("quiz.key.enter"), navAlpha, "Close", nil, true)
    else
        self:PaintNode("close", cx, navY, GLYPH_CLOSE, marauth.language:Get("quiz.action.close"), marauth.language:Get("quiz.key.enter"), navAlpha, "Close", nil, true)
    end
end

--- Builds the sentences under the result's headline: the score against the pass line, then what happens next.
---@realm client
---@param result table The result payload.
---@param score number Correct answers.
---@param total number Questions in the attempt.
---@param passMark number Correct answers needed.
---@return string[] lines
function PANEL:GetResultLines(result, score, total, passMark)
    local lines = {}

    if ( result.bForfeit ) then
        lines[1] = marauth.language:Get("quiz.result.forfeit")
    else
        lines[1] = marauth.language:Get("quiz.result.score", score, total, passMark)
    end

    if ( isstring(result.message) and result.message != "" ) then
        lines[#lines + 1] = marauth.language:Translate(result.message)
    elseif ( result.bPass ) then
        lines[#lines + 1] = marauth.language:Get("quiz.result.recorded")
    end

    local cooldown = tonumber(result.cooldownRemaining) or 0
    if ( !result.bPass and cooldown > 0 ) then
        lines[#lines + 1] = marauth.language:Get("quiz.result.retry", FormatDuration(cooldown))
    end

    return lines
end

--- Paints the sections of the guide where answers were missed, most missed first.
---@realm client
---@param cx number Centre x.
---@param y number Top edge.
---@param alpha number Alpha multiplier.
---@param startedAt number SysTime the list starts to appear.
---@return number bottom The y below the list.
function PANEL:PaintResultReview(cx, y, alpha, startedAt)
    local review = self.result.review
    if ( !istable(review) or #review == 0 ) then return y end

    local captionTall = draw.GetFontHeight(FONT_CAPTION)
    local bodyTall = draw.GetFontHeight(FONT_BODY)
    local headerAlpha = Smooth(Progress(startedAt, 0.35))

    Hairline(cx, y, Unit(120) * headerAlpha, MARAUTH_COLOR_WHITE, alpha * 0.25)
    y = y + Unit(6)

    Text(Spaced(marauth.language:Get("quiz.result.revise")), FONT_CAPTION, cx, y, MARAUTH_COLOR_WHITE, alpha * headerAlpha * 0.4, TEXT_ALIGN_CENTER)
    y = y + captionTall + Unit(4)

    for i = 1, #review do
        local entry = review[i]
        local fraction = Smooth(Progress(startedAt + i * REVEAL_STAGGER * 2, 0.35))
        local missed = tonumber(entry.missed) or 0
        local line = marauth.language:Get("quiz.result.missed", entry.section, missed)

        Text(line, FONT_BODY, cx, y + ( 1 - fraction ) * Unit(3), MARAUTH_COLOR_WHITE, alpha * fraction * 0.7, TEXT_ALIGN_CENTER)
        y = y + bodyTall
    end

    return y
end

--- Paints the confirmation over a begun attempt: leaving forfeits it. The screen underneath has already faded back, so the question stays faintly in view without competing.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
---@param alpha number Alpha multiplier.
function PANEL:PaintLeaveConfirm(width, height, alpha)
    local fraction = Smooth(Progress(self.confirmAt, 0.2))
    local cx = width / 2
    local y = height * 0.36
    local bodyTall = draw.GetFontHeight(FONT_BODY)

    Glow(cx, height * 0.45, width * 0.7, height * 0.6, MARAUTH_COLOR_BLACK, alpha * fraction * 0.6)

    Text(Spaced(marauth.language:Get("quiz.leave.title")), FONT_CAPTION, cx, y, MARAUTH_COLOR_WHITE, alpha * fraction * 0.6, TEXT_ALIGN_CENTER)
    y = y + draw.GetFontHeight(FONT_CAPTION) + Unit(8)

    Text(marauth.language:Get("quiz.leave.warning"), FONT_QUESTION, cx, y, MARAUTH_COLOR_WHITE, alpha * fraction, TEXT_ALIGN_CENTER)
    y = y + draw.GetFontHeight(FONT_QUESTION) + Unit(4)

    local cooldown = tonumber(self.brief.cooldown) or 0
    if ( cooldown > 0 ) then
        Text(marauth.language:Get("quiz.leave.lockout", FormatDuration(cooldown)), FONT_BODY, cx, y, MARAUTH_COLOR_WHITE, alpha * fraction * 0.6, TEXT_ALIGN_CENTER)
        y = y + bodyTall
    end

    local navY = height * 0.62
    self:PaintNode("stay", cx - Unit(56), navY, GLYPH_PREVIOUS, marauth.language:Get("quiz.action.stay"), marauth.language:Get("quiz.key.enter"), alpha * fraction, "DismissLeave", nil, true)
    self:PaintNode("forfeit", cx + Unit(56), navY, GLYPH_CLOSE, marauth.language:Get("quiz.action.leave"), nil, alpha * fraction, "ConfirmLeave")
end

--- Paints the panel: backdrop, the current screen, its furniture and any open confirmation. Hotspots are rebuilt here every frame, and a confirmation drops everything under it so only its own controls answer clicks.
---@realm client
---@param width number Panel width.
---@param height number Panel height.
function PANEL:Paint(width, height)
    self.hotspots = {}

    local alpha = Smooth(Progress(self.openedAt, OPEN_DURATION))
    if ( self.closeAt ) then
        alpha = alpha * ( 1 - Smooth(Progress(self.closeAt, CLOSE_DURATION)) )
    end

    self:PaintBackdrop(width, height, alpha)

    local confirmFraction = self.bConfirmLeave and Smooth(Progress(self.confirmAt, 0.2)) or 0
    local contentAlpha = alpha * ( 1 - 0.9 * confirmFraction )
    local state = self.state

    if ( state == STATE_BRIEF ) then
        self:PaintBrief(width, height, contentAlpha)
    elseif ( state == STATE_LOADING ) then
        self:PaintWaiting(width, height, contentAlpha, marauth.language:Get("quiz.waiting.preparing"))
    elseif ( state == STATE_QUESTION ) then
        self:PaintQuestion(width, height, contentAlpha)
    elseif ( state == STATE_REVIEW ) then
        self:PaintReview(width, height, contentAlpha)
    elseif ( state == STATE_SUBMITTING ) then
        self:PaintWaiting(width, height, contentAlpha, marauth.language:Get("quiz.waiting.marking"))
    elseif ( state == STATE_RESULT ) then
        self:PaintResult(width, height, contentAlpha)
    end

    self:PaintChrome(width, height, contentAlpha)

    if ( self.bConfirmLeave ) then
        self.hotspots = {}
        self:PaintLeaveConfirm(width, height, alpha)
    end

    return true
end

vgui.Register("marauth.quiz.frame", PANEL, "EditablePanel")
