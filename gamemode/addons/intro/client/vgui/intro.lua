DEFINE_BASECLASS("EditablePanel")

local PANEL = {}

local RAJU_PATH = "resource/fonts/raju-light.ttf"
local RAJU_STRIKE = 0.33
local STRIKE_PASSES = {{1, 0}, {-1, 0}, {0, 1}, {0, -1}}
local MAX_TEXT_WIDTH = 0.86
local LINE_LEADING = 1.35
local PUSH_IN_RATE = 0.0015
local PARALLAX_RANGE = 3
local PARALLAX_RESPONSE = 2.5
local SWAY_SHARE = 0.35
local SWAY_RATE_X = 0.23
local SWAY_RATE_Y = 0.17
local ROW_SOUND_FADE_OUT = 0.2
local ROW_MIN_GAP = 0.6
local MIN_FADE = 0.001
local FLASH_LEVEL = 0.58
local FLASH_TIME = 1.15
local WHITE_HOLD = 3.65
local SETTLE_TIME = 4.25
local WHITEOUT_TIME = 1.75
local STROKE_TIME = 1.2
local STROKE_SCATTER = 0.618
local FALLBACK_STROKE_COLUMNS = 14
local MOTE_MARGIN = 30
local VOID_COLOR = Color(232, 234, 231, 255)
local TEXT_COLOR_LIGHT = Color(102, 97, 89, 255)
local TEXT_COLOR_BOLD = Color(0, 0, 0, 255)

-- Motes hang almost still in the void, each a tiny dark core inside a wide soft halo, with a few pale blooms between them. Sizes are in ScreenScale units, and the nearest layer passes in front of the text to stand in for the depth a headset gives it.
local MOTE_LAYERS = {
    {count = 10, depth = 0.4, halo = 5, core = 0.8, haloAlpha = 25, coreAlpha = 130, speed = 0.004, bFront = false},
    {count = 5, depth = 1, halo = 13, core = 1.6, haloAlpha = 38, coreAlpha = 170, speed = 0.007, bFront = false},
    {count = 2, depth = 1.4, halo = 44, core = 0, haloAlpha = 140, coreAlpha = 0, speed = 0.006, bFront = false, bLight = true},
    {count = 2, depth = 2.2, halo = 28, core = 3.2, haloAlpha = 48, coreAlpha = 215, speed = 0.012, bFront = true},
}

--- Parse `[b]bold[/b]` markup into a list of `{text, bBold}` segments. Walks the line left-to-right, emitting plain spans before each `[b]` and bold spans between each matched `[b]…[/b]` pair. Unclosed tags terminate in a final bold span so malformed input still renders.
---@realm client
---@param line string The source line.
---@return table Array of `{text, bBold}` segments.
local function ParseBoldSegments(line)
    local segments = {}
    local cursor = 1
    local length = #line

    while ( cursor <= length ) do
        local openStart, openEnd = line:find("%[b%]", cursor, false)
        if ( !openStart ) then
            segments[#segments + 1] = {text = line:sub(cursor), bBold = false}
            break
        end

        if ( openStart > cursor ) then
            segments[#segments + 1] = {text = line:sub(cursor, openStart - 1), bBold = false}
        end

        local closeStart, closeEnd = line:find("%[/b%]", openEnd + 1, false)
        if ( !closeStart ) then
            segments[#segments + 1] = {text = line:sub(openEnd + 1), bBold = true}
            break
        end

        segments[#segments + 1] = {text = line:sub(openEnd + 1, closeStart - 1), bBold = true}
        cursor = closeEnd + 1
    end

    return segments
end

--- Smoothstep easing for every fade on the stage.
---@realm client
---@param frac number Linear progress, 0-1.
---@return number Eased progress, 0-1.
local function Ease(frac)
    return frac * frac * ( 3 - 2 * frac )
end

--- Measure one line of markup and resolve each segment's ink and horizontal offset so it can be painted left to right.
---@realm client
---@param markup string Line with optional `[b]` markup.
---@param font string The font to measure with.
---@return table line `{segments, width, height}`.
local function MeasureLine(markup, font)
    local line = {segments = {}, width = 0, height = 0}

    surface.SetFont(font)

    for _, segment in ipairs(ParseBoldSegments(markup)) do
        local segmentWidth, segmentHeight = surface.GetTextSize(segment.text)

        line.segments[#line.segments + 1] = {
            text = segment.text,
            color = segment.bBold and TEXT_COLOR_BOLD or TEXT_COLOR_LIGHT,
            offset = line.width,
        }

        line.width = line.width + segmentWidth
        line.height = math.max(line.height, segmentHeight)
    end

    return line
end

--- Draw a run of text in the current font at the element's alpha. A `strike` above zero repeats the text around itself, which thickens a face that only exists in a lighter weight.
---@realm client
---@param text string The text to draw.
---@param color Color The ink.
---@param x number Left edge.
---@param y number Top edge.
---@param alpha number Element alpha, 0-1.
---@param strike number Offset of the repeat passes in whole pixels, 0 for none.
local function DrawInk(text, color, x, y, alpha, strike)
    surface.SetTextColor(color.r, color.g, color.b, color.a * alpha)
    surface.SetTextPos(x, y)
    surface.DrawText(text)

    if ( strike == 0 ) then return end

    for _, pass in ipairs(STRIKE_PASSES) do
        surface.SetTextPos(x + pass[1] * strike, y + pass[2] * strike)
        surface.DrawText(text)
    end
end

--- Paint a centred block of narrative lines.
---@realm client
---@param element table The stage element.
---@param alpha number Element alpha, 0-1.
local function DrawNarrative(element, alpha)
    surface.SetFont(element.font)

    for _, line in ipairs(element.lines) do
        for _, segment in ipairs(line.segments) do
            DrawInk(segment.text, segment.color, line.x + segment.offset, line.y, alpha, element.strike)
        end
    end
end

--- Paint the dossier rows, typing each label and then its value straight on from the clock. A row counts characters rather than bytes so accented character names never split mid-glyph.
---@realm client
---@param element table The stage element.
---@param alpha number Element alpha, 0-1.
local function DrawDossier(element, alpha)
    local now = RealTime()

    surface.SetFont(element.font)

    for _, row in ipairs(element.rows) do
        local typed = math.floor(( now - row.startsAt ) / element.interval)

        if ( typed > 0 ) then
            DrawInk(utf8.sub(row.label, 1, typed), TEXT_COLOR_LIGHT, element.left, row.y, alpha, element.strike)

            if ( typed > row.labelLength ) then
                DrawInk(utf8.sub(row.value, 1, typed - row.labelLength), TEXT_COLOR_BOLD, element.left + row.valueOffset, row.y, alpha, element.strike)
            end
        end
    end
end

--- Paint the logo's header band, the small line above the main word.
---@realm client
---@param element table The stage element.
---@param alpha number Element alpha, 0-1.
local function DrawLogoHeader(element, alpha)
    local top = element.header[1]
    local bottom = element.header[2]

    surface.SetMaterial(element.material)
    surface.SetDrawColor(TEXT_COLOR_LIGHT.r, TEXT_COLOR_LIGHT.g, TEXT_COLOR_LIGHT.b, TEXT_COLOR_LIGHT.a * alpha)
    surface.DrawTexturedRectUV(element.x, element.y + top * element.height, element.width, ( bottom - top ) * element.height, 0, top, 1, bottom)
end

--- Reveal one stroke of the logo by sliding the far edge of its rectangle along its direction.
---@realm client
---@param element table The stage element.
---@param stroke table `{u0, v0, u1, v1, direction}`.
---@param frac number Eased progress, 0-1.
local function DrawStroke(element, stroke, frac)
    local u0, v0, u1, v1 = stroke[1], stroke[2], stroke[3], stroke[4]
    local direction = stroke[5]

    if ( direction == "right" ) then
        u1 = Lerp(frac, u0, u1)
    elseif ( direction == "left" ) then
        u0 = Lerp(frac, u1, u0)
    elseif ( direction == "down" ) then
        v1 = Lerp(frac, v0, v1)
    else
        v0 = Lerp(frac, v1, v0)
    end

    surface.DrawTexturedRectUV(element.x + u0 * element.width, element.y + v0 * element.height, ( u1 - u0 ) * element.width, ( v1 - v0 ) * element.height, u0, v0, u1, v1)
end

--- Paint the logo's main word, drawing each stroke on from its own start time.
---@realm client
---@param element table The stage element.
---@param alpha number Element alpha, 0-1.
local function DrawLogoStrokes(element, alpha)
    local now = RealTime()

    surface.SetMaterial(element.material)
    surface.SetDrawColor(TEXT_COLOR_BOLD.r, TEXT_COLOR_BOLD.g, TEXT_COLOR_BOLD.b, TEXT_COLOR_BOLD.a * alpha)

    for index, stroke in ipairs(element.strokes) do
        local frac = math.Clamp(( now - element.startTimes[index] ) / STROKE_TIME, 0, 1)

        if ( frac > 0 ) then
            DrawStroke(element, stroke, Ease(frac))
        end
    end
end

--- Cut the logo into even columns for art that has no stroke data, wiped in alternating directions.
---@realm client
---@param top number Upper UV edge of the main word.
---@return table strokes Array of `{u0, v0, u1, v1, direction}`.
local function BuildColumnStrokes(top)
    local strokes = {}

    for column = 1, FALLBACK_STROKE_COLUMNS do
        strokes[column] = {
            ( column - 1 ) / FALLBACK_STROKE_COLUMNS,
            top,
            column / FALLBACK_STROKE_COLUMNS,
            1,
            column % 2 == 0 and "up" or "down",
        }
    end

    return strokes
end

--- Initialise the fullscreen intro panel, store it on `marauth.ui.intro`, and kick off the staged sequence.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.intro) ) then
        marauth.ui.intro:Remove(true)
    end

    marauth.ui.intro = self

    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:SetZPos(32767)
    self:SetCursor("blank")
    self:MakePopup()

    self.config = marauth.intro:GetConfig()
    self.startTime = RealTime()
    self.elements = {}
    self.rowChannels = {}
    self.cameraMatrix = Matrix()
    self.parallaxRange = ScreenScale(PARALLAX_RANGE)
    self.parallaxX = 0
    self.parallaxY = 0
    self.bAllowClose = false
    self.activeTimers = {}

    self:ResolveTextFace()
    self:BuildMotes()
    self:StartSequence()
end

--- Pick the text face. Raju is used wherever its file reached the client, thickened towards the semi-bold the sequence is set in, and everyone else gets the closest face the framework ships.
---@realm client
function PANEL:ResolveTextFace()
    if ( file.Exists(RAJU_PATH, "GAME") ) then
        self.textFont = "marauth.intro.raju"
        self.textStrike = math.max(math.Round(ScreenScale(RAJU_STRIKE)), 1)
    else
        self.textFont = "marauth.intro.text"
        self.textStrike = 0
    end
end

--- Create and track a uniquely-named timer so OnRemove can clean them up.
---@realm client
---@param delay number Delay before the callback fires.
---@param repetitions number Timer repetition count, 1 for one-shot.
---@param callback function Callback invoked while the panel is still valid.
function PANEL:CreateTimer(delay, repetitions, callback)
    local identifier = "marauth.intro." .. tostring(self) .. "." .. tostring(#self.activeTimers + 1)
    self.activeTimers[#self.activeTimers + 1] = identifier

    timer.Create(identifier, delay, repetitions, function()
        if ( !IsValid(self) ) then
            timer.Remove(identifier)
            return
        end

        callback(self)
    end)
end

--- Cancel every tracked timer.
---@realm client
function PANEL:CancelTimers()
    for _, identifier in ipairs(self.activeTimers or {}) do
        timer.Remove(identifier)
    end

    self.activeTimers = {}
end

--- Entry point for the staged intro sequence. Sequences are chained via callbacks so each stage starts only once the previous one has fully settled. A close-sound "button" plays up front to match the cinematic beat.
---@realm client
function PANEL:StartSequence()
    sound.PlayFile("sound/buttons/combine_button2.wav", "", function() end)

    self:StartMusic(function()
        self:CreateTimer(self.config.preTextDelay or 2, 1, function(panel)
            panel:PlayNarrative(function()
                panel:PlayDossier(function()
                    panel:PlayLogo()
                end)
            end)
        end)
    end)
end

--- Start the intro music and fade its volume up to the configured target.
---@realm client
---@param onReady function Invoked once the music channel is playing.
function PANEL:StartMusic(onReady)
    local path = self.config.music
    if ( !isstring(path) or path == "" ) then
        onReady()
        return
    end

    sound.PlayFile(path, "", function(channel, errorID, errorName)
        if ( !IsValid(channel) ) then
            if ( isstring(errorName) ) then
                marauth.util:PrintWarning("[Intro] Music failed: " .. errorName)
            end

            onReady()
            return
        end

        if ( !IsValid(self) ) then
            channel:Stop()
            return
        end

        channel:SetVolume(0)
        self.music = channel

        self:FadeMusic(self.config.musicVolume or 1.0, self.config.musicFadeIn or 0.3)
        onReady()
    end)
end

--- Tween a sound channel's volume to a target over `duration` seconds. Calls sharing an `identifier` supersede each other.
---@realm client
---@param channel IGModAudioChannel The channel to fade.
---@param identifier string Timer name.
---@param target number Target volume (0-1).
---@param duration number Duration in seconds.
---@param callback? function Called when the tween finishes.
function PANEL:FadeChannel(channel, identifier, target, duration, callback)
    if ( !IsValid(channel) ) then
        if ( callback ) then callback() end
        return
    end

    local start = CurTime()
    local from = channel:GetVolume()

    self.activeTimers[#self.activeTimers + 1] = identifier

    timer.Create(identifier, 0.05, 0, function()
        if ( !IsValid(self) or !IsValid(channel) ) then
            timer.Remove(identifier)
            return
        end

        local frac = math.Clamp(( CurTime() - start ) / duration, 0, 1)
        channel:SetVolume(Lerp(frac, from, target))

        if ( frac >= 1 ) then
            timer.Remove(identifier)
            if ( callback ) then callback() end
        end
    end)
end

--- Tween the music channel volume to a target over `duration` seconds.
---@realm client
---@param target number Target volume (0-1).
---@param duration number Duration in seconds.
---@param callback? function Called when the tween finishes.
function PANEL:FadeMusic(target, duration, callback)
    self:FadeChannel(self.music, "marauth.intro.musicfade." .. tostring(self), target, duration, callback)
end

--- Put something on the stage and fade it in. An element is a table with a `Draw(element, alpha)` function, and optional `depth` (parallax multiplier, default 1) and `fit` (scale that keeps it on screen, default 1).
---@realm client
---@param element table The element to add.
---@param fadeIn number Fade-in duration in seconds.
---@return table element The added element.
function PANEL:AddElement(element, fadeIn)
    local now = RealTime()

    element.born = now
    element.depth = element.depth or 1
    element.fit = element.fit or 1
    element.fadeFrom = 0
    element.fadeTo = 1
    element.fadeStart = now
    element.fadeDuration = math.max(fadeIn, MIN_FADE)

    self.elements[#self.elements + 1] = element

    return element
end

--- Fade an element out from wherever it currently is, then take it off the stage.
---@realm client
---@param element table The element to fade.
---@param duration number Fade-out duration in seconds.
---@param delay? number Seconds to wait before fading.
function PANEL:FadeElement(element, duration, delay)
    local start = RealTime() + ( delay or 0 )

    element.fadeFrom = self:GetElementAlpha(element)
    element.fadeTo = 0
    element.fadeStart = start
    element.fadeDuration = math.max(duration, MIN_FADE)
    element.removeAt = start + duration
end

--- Resolve an element's alpha from its fade.
---@realm client
---@param element table The stage element.
---@return number Alpha, 0-1.
function PANEL:GetElementAlpha(element)
    local frac = math.Clamp(( RealTime() - element.fadeStart ) / element.fadeDuration, 0, 1)

    return Lerp(Ease(frac), element.fadeFrom, element.fadeTo)
end

--- Scale that keeps content of the given width inside the safe width, for long lines and narrow aspect ratios.
---@realm client
---@param contentWidth number Unscaled width in pixels.
---@return number Scale, at most 1.
function PANEL:GetFit(contentWidth)
    return math.min(1, self:GetWide() * MAX_TEXT_WIDTH / math.max(contentWidth, 1))
end

--- Build the centred narrative block and hold it on screen. Each line of the schema's text stays its own line, and `[b]` swaps the ink rather than the weight.
---@realm client
---@param onComplete function Invoked after all lines fade out.
function PANEL:PlayNarrative(onComplete)
    local lines = self.config.lines or {}
    if ( #lines == 0 ) then
        onComplete()
        return
    end

    local width, height = self:GetSize()
    local measured = {}
    local widest, totalHeight = 0, 0

    for index = 1, #lines do
        local line = MeasureLine(marauth.language:Translate(lines[index]), self.textFont)

        measured[index] = line
        widest = math.max(widest, line.width)
        totalHeight = totalHeight + line.height * LINE_LEADING
    end

    local y = ( height - totalHeight ) / 2

    for _, line in ipairs(measured) do
        line.x = ( width - line.width ) / 2
        line.y = y
        y = y + line.height * LINE_LEADING
    end

    local fadeIn = self.config.textFadeIn or 0.5
    local hold = self.config.textHold or 6
    local fadeOut = self.config.textFadeOut or 0.25

    local element = self:AddElement({
        Draw = DrawNarrative,
        lines = measured,
        font = self.textFont,
        strike = self.textStrike,
        fit = self:GetFit(widest),
    }, fadeIn)

    self:CreateTimer(fadeIn + hold, 1, function(panel)
        panel:FadeElement(element, fadeOut)

        panel:CreateTimer(fadeOut + ( panel.config.preDossierDelay or 1 ), 1, function()
            onComplete()
        end)
    end)
end

--- Resolve the dossier config into measured rows, skipping malformed entries. The label's colon is followed by two spaces, as a label and a space-led value would sit side by side.
---@realm client
---@return table rows Array of row tables.
function PANEL:BuildDossierRows()
    local rows = {}

    surface.SetFont(self.textFont)

    local spacedWidth = surface.GetTextSize("M  M")
    local closedWidth = surface.GetTextSize("MM")
    local gap = spacedWidth - closedWidth

    for _, entry in ipairs(self.config.dossier or {}) do
        if ( !istable(entry) or #entry < 2 ) then continue end

        local label = marauth.language:Translate(tostring(entry[1])) .. ":"
        local value = marauth.intro:ExpandTokens(marauth.language:Translate(tostring(entry[2])))
        local labelWidth, rowHeight = surface.GetTextSize(label)
        local valueWidth = surface.GetTextSize(value)
        local labelLength = utf8.len(label) or #label
        local valueLength = utf8.len(value) or #value

        rows[#rows + 1] = {
            label = label,
            value = value,
            labelLength = labelLength,
            length = labelLength + valueLength,
            valueOffset = labelWidth + gap,
            width = labelWidth + gap + valueWidth,
            height = rowHeight * LINE_LEADING,
        }
    end

    return rows
end

--- Render the dossier as one left-aligned block in the middle of the screen. Rows start on a steady beat of `dossierRowInterval` seconds whatever their length, a row too long for the beat pushes the next one back, and every row carries its own looping cue for as long as it types.
---@realm client
---@param onComplete function Invoked after the dossier fades out.
function PANEL:PlayDossier(onComplete)
    local rows = self:BuildDossierRows()
    if ( #rows == 0 ) then
        onComplete()
        return
    end

    local interval = self.config.typewriterInterval or 0.055
    local rowInterval = self.config.dossierRowInterval or 3.6
    local widest, totalHeight = 0, 0

    for _, row in ipairs(rows) do
        widest = math.max(widest, row.width)
        totalHeight = totalHeight + row.height
    end

    local now = RealTime()
    local y = ( self:GetTall() - totalHeight ) / 2
    local delay, typingTime = 0, 0

    for index, row in ipairs(rows) do
        local duration = row.length * interval

        row.y = y
        row.startsAt = now + delay
        y = y + row.height

        self:ScheduleRowSound(row, index, delay, duration)

        typingTime = delay + duration
        delay = delay + math.max(rowInterval, duration + ROW_MIN_GAP)
    end

    local element = self:AddElement({
        Draw = DrawDossier,
        rows = rows,
        font = self.textFont,
        strike = self.textStrike,
        interval = interval,
        left = ( self:GetWide() - widest ) / 2,
        fit = self:GetFit(widest),
    }, 0)

    local fadeOut = self.config.dossierRowFadeOut or 1

    self:CreateTimer(typingTime + ( self.config.postDossierDelay or 2.4 ), 1, function(panel)
        panel:FadeElement(element, fadeOut)

        panel:CreateTimer(fadeOut + ( panel.config.postDossierFadeBuffer or 1.25 ), 1, function()
            onComplete()
        end)
    end)
end

--- Start a row's typing cue with the row and fade it away the moment the row finishes.
---@realm client
---@param row table The dossier row.
---@param index number The row's position, which picks its cue.
---@param delay number Seconds until the row starts typing.
---@param duration number Seconds the row spends typing.
function PANEL:ScheduleRowSound(row, index, delay, duration)
    local cues = self.config.dossierLineSounds
    if ( !istable(cues) or #cues == 0 ) then return end

    local cue = cues[( index - 1 ) % #cues + 1]

    self:CreateTimer(math.max(delay, MIN_FADE), 1, function(panel)
        panel:PlayRowSound(row, cue)
    end)

    self:CreateTimer(delay + duration, 1, function(panel)
        panel:StopRowSound(row, index)
    end)
end

--- Play a row's typing cue. It loops because a long name outlasts the cue, and a cue that loads after its row finished is stopped on arrival.
---@realm client
---@param row table The dossier row.
---@param cue string Sound path including the `sound/` prefix.
function PANEL:PlayRowSound(row, cue)
    sound.PlayFile(cue, "", function(channel, errorID, errorName)
        if ( !IsValid(channel) ) then
            if ( isstring(errorName) ) then
                marauth.util:PrintWarning("[Intro] Dossier cue failed: " .. errorName)
            end

            return
        end

        if ( !IsValid(self) or row.bFinished ) then
            channel:Stop()
            return
        end

        channel:SetVolume(self.config.dossierLineVolume or 0.5)
        channel:EnableLooping(true)

        row.channel = channel
        self.rowChannels[#self.rowChannels + 1] = channel
    end)
end

--- Fade a row's typing cue away and stop it.
---@realm client
---@param row table The dossier row.
---@param index number The row's position, which names its fade.
function PANEL:StopRowSound(row, index)
    local channel = row.channel

    row.bFinished = true

    self:FadeChannel(channel, "marauth.intro.rowfade." .. tostring(index) .. "." .. tostring(self), 0, ROW_SOUND_FADE_OUT, function()
        if ( IsValid(channel) ) then
            channel:Stop()
        end
    end)
end

--- Stop every row cue that is still sounding.
---@realm client
function PANEL:StopRowChannels()
    for _, channel in ipairs(self.rowChannels or {}) do
        if ( IsValid(channel) ) then
            channel:Stop()
        end
    end

    self.rowChannels = {}
end

--- Reveal the logo: the header band fades in, the main word draws on stroke by stroke in a scattered order, and after the hold the intro whites out by itself. Space skips the hold from here on.
---@realm client
function PANEL:PlayLogo()
    local material = self.config.logoMaterial
    if ( !material ) then
        self:Close()
        return
    end

    local width, height = self:GetSize()
    local logoWidth = width * ( self.config.logoWidth or 0.6 )
    local logoHeight = logoWidth / ( self.config.logoAspect or 3 )
    local header = self.config.logoHeader
    local fadeIn = self.config.logoFadeIn or 0.5
    local drawDelay = 0

    local logo = {
        material = material,
        x = ( width - logoWidth ) / 2,
        y = ( height - logoHeight ) / 2,
        width = logoWidth,
        height = logoHeight,
    }

    if ( header ) then
        drawDelay = fadeIn

        self:AddElement({
            Draw = DrawLogoHeader,
            material = logo.material,
            header = header,
            x = logo.x,
            y = logo.y,
            width = logo.width,
            height = logo.height,
        }, fadeIn)
    end

    local strokes = self.config.logoStrokes or BuildColumnStrokes(header and header[2] or 0)
    local spread = math.max(( self.config.logoDrawTime or 4.4 ) - STROKE_TIME, 0)
    local firstStroke = RealTime() + drawDelay

    logo.Draw = DrawLogoStrokes
    logo.strokes = strokes
    logo.startTimes = {}

    for index = 1, #strokes do
        logo.startTimes[index] = firstStroke + ( index * STROKE_SCATTER % 1 ) * spread
    end

    self:AddElement(logo, 0)

    self.bAllowClose = true

    self:CreateTimer(self.config.logoHold or 9.9, 1, function(panel)
        panel:Close()
    end)
end

--- Scatter the motes through their depth layers. A mote is only a set of seeds and `DrawMotes` derives its position from the clock, so the drift is identical at any frame rate and nothing is allocated while the intro plays.
---@realm client
function PANEL:BuildMotes()
    self.moteMargin = ScreenScale(MOTE_MARGIN)
    self.motes = {}

    for _, layer in ipairs(MOTE_LAYERS) do
        for _ = 1, layer.count do
            local heading = math.Rand(0, math.pi * 2)
            local scale = math.Rand(0.7, 1.3)

            self.motes[#self.motes + 1] = {
                layer = layer,
                x = math.Rand(0, 1),
                y = math.Rand(0, 1),
                driftX = math.cos(heading) * layer.speed,
                driftY = math.sin(heading) * layer.speed,
                halo = ScreenScale(layer.halo * scale),
                core = ScreenScale(layer.core * scale),
            }
        end
    end
end

--- Paint the motes on one side of the text. They wrap outside the screen, shift with the stage camera, and vanish into the white as the void washes out.
---@realm client
---@param bFront boolean True for the layer that passes in front of the text.
---@param wash number How far the void has washed out to white, 0-1.
function PANEL:DrawMotes(bFront, wash)
    local sprite = self.config.sprite
    if ( !sprite or wash >= 1 ) then return end

    local width, height = self:GetSize()
    local elapsed = RealTime() - self.startTime
    local margin = self.moteMargin
    local strength = 1 - wash

    surface.SetMaterial(sprite)

    for _, mote in ipairs(self.motes) do
        local layer = mote.layer
        if ( layer.bFront != bFront ) then continue end

        local x = Lerp(( mote.x + mote.driftX * elapsed ) % 1, -margin, width + margin) + self.parallaxX * layer.depth
        local y = Lerp(( mote.y + mote.driftY * elapsed ) % 1, -margin, height + margin) + self.parallaxY * layer.depth
        local tint = layer.bLight and 255 or 0
        local halo = mote.halo

        surface.SetDrawColor(tint, tint, tint, layer.haloAlpha * strength)
        surface.DrawTexturedRect(x - halo / 2, y - halo / 2, halo, halo)

        if ( mote.core > 0 ) then
            local core = mote.core

            surface.SetDrawColor(0, 0, 0, layer.coreAlpha * strength)
            surface.DrawTexturedRect(x - core / 2, y - core / 2, core, core)
        end
    end
end

--- Push the stage camera for something at the given depth. The camera creeps forward and leans with the parallax, the flat stand-in for a headset's head movement.
---@realm client
---@param depth number Parallax multiplier.
---@param scale number Scale around the centre of the screen.
function PANEL:PushCamera(depth, scale)
    local width, height = self:GetSize()
    local matrix = self.cameraMatrix

    matrix:Identity()
    matrix:Translate(Vector(width / 2 + self.parallaxX * depth, height / 2 + self.parallaxY * depth, 0))
    matrix:Scale(Vector(scale, scale, 1))
    matrix:Translate(Vector(-width / 2, -height / 2, 0))

    cam.PushModelMatrix(matrix)
end

--- Paint every element on the stage through the camera. Clipping is lifted because a line scaled down to fit lays out wider than the panel.
---@realm client
function PANEL:DrawElements()
    local now = RealTime()
    local bClipping = DisableClipping(true)

    render.PushFilterMag(TEXFILTER.ANISOTROPIC)
    render.PushFilterMin(TEXFILTER.ANISOTROPIC)

    for _, element in ipairs(self.elements) do
        local alpha = self:GetElementAlpha(element)

        if ( alpha > 0 ) then
            self:PushCamera(element.depth, element.fit * ( 1 + PUSH_IN_RATE * ( now - element.born ) ))
            element.Draw(element, alpha)
            cam.PopModelMatrix()
        end
    end

    render.PopFilterMin()
    render.PopFilterMag()

    DisableClipping(bClipping)
end

--- Ease the stage camera towards the cursor, adding a slow idle sway so it never sits dead still for a player who leaves the mouse alone.
---@realm client
function PANEL:UpdateCamera()
    local width, height = self:GetSize()
    if ( width <= 0 or height <= 0 ) then return end

    local mouseX, mouseY = gui.MousePos()
    local now = RealTime()
    local range = self.parallaxRange
    local targetX = ( 0.5 - mouseX / width ) * 2 * range + math.sin(now * SWAY_RATE_X) * range * SWAY_SHARE
    local targetY = ( 0.5 - mouseY / height ) * 2 * range + math.cos(now * SWAY_RATE_Y) * range * SWAY_SHARE
    local response = 1 - math.exp(-RealFrameTime() * PARALLAX_RESPONSE)

    self.parallaxX = Lerp(response, self.parallaxX, targetX)
    self.parallaxY = Lerp(response, self.parallaxY, targetY)
end

--- Move the camera and take finished elements off the stage.
---@realm client
function PANEL:Think()
    self:UpdateCamera()

    local now = RealTime()

    for index = #self.elements, 1, -1 do
        local removeAt = self.elements[index].removeAt

        if ( removeAt and now >= removeAt ) then
            table.remove(self.elements, index)
        end
    end
end

--- Resolve how far the void is washed out to pure white. It opens fully white, holds, settles down to the void, and climbs back when the intro closes.
---@realm client
---@return number Wash, 0 for the settled void and 1 for pure white.
function PANEL:GetWash()
    local now = RealTime()
    local wash = 1 - Ease(math.Clamp(( now - self.startTime - WHITE_HOLD ) / SETTLE_TIME, 0, 1))

    if ( self.whiteoutStart ) then
        wash = math.max(wash, math.Clamp(( now - self.whiteoutStart ) / WHITEOUT_TIME, 0, 1))
    end

    return wash
end

--- Paint the void, the motes behind the text, the stage, and the motes in front of it. The void comes up from mid grey on the very first frames.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local wash = self:GetWash()
    local flash = Lerp(math.Clamp(( RealTime() - self.startTime ) / FLASH_TIME, 0, 1), FLASH_LEVEL, 1)

    marauth.render().Rect(-1, -1, width + 2, height + 2):Color(Lerp(wash, VOID_COLOR.r, 255) * flash, Lerp(wash, VOID_COLOR.g, 255) * flash, Lerp(wash, VOID_COLOR.b, 255) * flash, 255):Draw()

    self:DrawMotes(false, wash)
    self:DrawElements()
    self:DrawMotes(true, wash)
end

--- Skip the logo hold when space is pressed, once the logo has armed `bAllowClose`.
---@realm client
---@param key number The KEY_* enum of the pressed key.
function PANEL:OnKeyCodePressed(key)
    if ( key != KEY_SPACE or !self.bAllowClose or self.bClosing ) then return end

    if ( isstring(self.config.closeSound) and self.config.closeSound != "" ) then
        surface.PlaySound(self.config.closeSound)
    end

    self:Close()
end

--- Begin the close sequence: wash the void out to white, let the stage go with it, swap the menu in behind the white, then dissolve to it and remove. Re-entry is guarded by `bClosing` so stacked triggers cannot double-fire the animation.
---@realm client
function PANEL:Close()
    if ( self.bClosing ) then return end

    self.bClosing = true

    self:CancelTimers()
    self:StopRowChannels()

    self.whiteoutStart = RealTime()

    for _, element in ipairs(self.elements) do
        self:FadeElement(element, self.config.closeChildFade or 2, self.config.closeChildDelay or 0.75)
    end

    self:CreateTimer(self.config.closeDelay or 4.75, 1, function(panel)
        panel:SetMouseInputEnabled(false)
        panel:SetKeyboardInputEnabled(false)

        panel:FadeMusic(0, panel.config.musicFadeOut or 5)

        panel:AlphaTo(0, panel.config.musicFadeOut or 5, 0, function()
            if ( IsValid(panel) ) then
                panel:Remove(true)
            end
        end)

        if ( isfunction(self.onFinished) ) then
            local callback = self.onFinished
            self.onFinished = nil

            local bSuccess, err = pcall(callback)
            if ( !bSuccess ) then
                marauth.util:PrintWarning("[Intro] onFinished callback errored: " .. tostring(err))
            end
        end

        hook.Run("IntroClosed", panel)
    end)

    hook.Run("IntroClosing", self)
end

--- Clean up tracked timers, stop every sound channel, and clear the cached reference when the panel is removed.
---@realm client
function PANEL:OnRemove()
    self:CancelTimers()
    self:StopRowChannels()

    if ( IsValid(self.music) ) then
        self.music:Stop()
        self.music = nil
    end

    if ( marauth.ui.intro == self ) then
        marauth.ui.intro = nil
    end

    hook.Run("IntroRemoved", self)
end

--- Override Remove so direct calls trigger the fade sequence, not an abrupt close. Pass `bForce = true` to short-circuit and remove immediately: used internally once the fade has finished.
---@realm client
---@param bForce? boolean When true, skip the fade and remove immediately.
function PANEL:Remove(bForce)
    if ( bForce ) then
        BaseClass.Remove(self)
        return
    end

    self:Close()
end

vgui.Register("marauth.intro", PANEL, "EditablePanel")

concommand.Add("marauth_intro", function()
    if ( IsValid(marauth.ui.intro) ) then
        marauth.ui.intro:Remove(true)
    end

    marauth.intro:Reset()
    marauth.intro:Show(nil, true)
end)
