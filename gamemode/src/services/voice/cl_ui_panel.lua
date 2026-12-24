--- HUD voice panel: the bottom-right stack of everyone currently transmitting, one row per talker, each a gradient mic badge followed by the talker's label. Whole rows are right-aligned against the screen edge so a long name grows leftward instead of running off. Replaces the engine's `VoiceNotify` avatar list, which is torn down at the bottom of this file. Rows are tracked from the `PlayerStartVoice` / `PlayerEndVoice` hooks rather than polled through `Player:IsSpeaking`, because that only reports players the client receives audio from: your own transmission never registers through it without `voice_loopback`.
---@class marauth.voicePanel
marauth.voicePanel = marauth.voicePanel or {}
marauth.voicePanel.rows = marauth.voicePanel.rows or {}
marauth.voicePanel.order = marauth.voicePanel.order or {}

-- Layout, in unscaled units: every one of these is run through `ScreenScale` at draw time.
local BADGE_SIZE = 12
local ROW_SPACING = 3
local RIGHT_MARGIN = 12
local LABEL_GAP = 3
local SLIDE_DISTANCE = 12
local RISE_DISTANCE = 3

local ANCHOR_HEIGHT = 0.875

-- Badge background: a flat dark disc, a black gradient deepening it toward the bottom, and a top sheen whose strength rides the talker's level.
local BADGE_BASE_ALPHA = 100
local BADGE_GRADIENT_ALPHA = 200
local BADGE_SHEEN_ALPHA = 50
local BADGE_SHEEN_LEVEL = 50

-- Animation tuning. The badge leads a row in and the label trails it by `LABEL_SLIDE_SCALE` of the same slide, so a row assembles itself out of its parts instead of arriving as one block; the whole thing plays in reverse when the talker goes quiet.
local LABEL_SLIDE_SCALE = 1.75
local BADGE_ENTER_SCALE = 0.6
local BADGE_PEAK_SCALE = 0.16
local SLOT_SPEED = 12
local PEAK_DECAY = 1.6

-- Sonar rings pushed out of the badge whenever a talker's level spikes, rate-limited so a sustained shout doesn't machine-gun them.
local RIPPLE_THRESHOLD = 0.35
local RIPPLE_INTERVAL = 0.32
local RIPPLE_LIFETIME = 0.9
local RIPPLE_MAX_SCALE = 2.4
local RIPPLE_ALPHA = 110

-- How much of the badge glyph stays lit while a talker is quiet, so the mic never reads as empty mid-sentence.
local GLYPH_FILL_MIN = 0.2
-- Alpha multiplier for the unfilled part of the mic head.
local GLYPH_DIM = 0.3

-- Draws the microphone glyph inside a square box: a capsule head that fills bottom-up with `fill`, a U-shaped cradle, and the stem and base under it. Registered as the "mic" glyph at the bottom of this file, which is also the fallback every other icon set falls back to.
local function DrawMicGlyph(x, y, size, color, fill)
    local centerX = x + size * 0.5
    local thickness = math.max(1, size * 0.09)

    local headWidth = size * 0.34
    local headHeight = size * 0.5
    local headX = centerX - headWidth * 0.5
    local headY = y + size * 0.06
    local headRadius = headWidth * 0.5

    marauth.render().Rect(headX, headY, headWidth, headHeight)
        :Rad(headRadius)
        :Color(ColorAlpha(color, color.a * GLYPH_DIM))
        :Draw()

    local fillHeight = headHeight * fill
    if ( fillHeight > 0 ) then
        local topRadius = math.min(headRadius, fillHeight * 0.5)

        marauth.render().Rect(headX, headY + headHeight - fillHeight, headWidth, fillHeight)
            :Radii(topRadius, topRadius, headRadius, headRadius)
            :Color(color)
            :Draw()
    end

    local cradleWidth = size * 0.56
    local cradleLeft = centerX - cradleWidth * 0.5
    local cradleTop = headY + headHeight * 0.55
    local cradleBottom = y + size * 0.72

    marauth.render().Rect(cradleLeft, cradleTop, thickness, cradleBottom - cradleTop)
        :Rad(thickness * 0.5)
        :Color(color)
        :Draw()

    marauth.render().Rect(cradleLeft + cradleWidth - thickness, cradleTop, thickness, cradleBottom - cradleTop)
        :Rad(thickness * 0.5)
        :Color(color)
        :Draw()

    marauth.render().Rect(cradleLeft, cradleBottom - thickness, cradleWidth, thickness)
        :Rad(thickness * 0.5)
        :Color(color)
        :Draw()

    local stemBottom = y + size * 0.9

    marauth.render().Rect(centerX - thickness * 0.5, cradleBottom - thickness, thickness, stemBottom - cradleBottom + thickness)
        :Rad(thickness * 0.5)
        :Color(color)
        :Draw()

    marauth.render().Rect(centerX - size * 0.18, stemBottom - thickness, size * 0.36, thickness)
        :Rad(thickness * 0.5)
        :Color(color)
        :Draw()
end

marauth.voice:RegisterGlyph("mic", DrawMicGlyph)

--- Opens (or revives) a talker's row and appends them to the draw order, so the stack lists speakers in the order they started talking.
---@realm client
---@param client Player The player that started transmitting.
function marauth.voicePanel:Add(client)
    local row = self:EnsureRow(client)
    if ( !row ) then return end

    row.bSpeaking = true
end

--- Returns a talker's row, opening it and appending them to the draw order if they don't have one yet. Split out of `Add` so a row can be created without also claiming the talker is transmitting audio, which is what `Hold` needs.
---@realm client
---@param client Player The player to open a row for.
---@return table|nil row The row state, or nil for an invalid player.
function marauth.voicePanel:EnsureRow(client)
    if ( !IsValid(client) ) then return nil end

    local row = self.rows[client]
    if ( row ) then return row end

    row = { alpha = 0, volume = 0, peak = 0, nextRipple = 0, ripples = {} }

    self.rows[client] = row
    self.order[#self.order + 1] = client

    return row
end

--- Marks a talker as silent. The row itself lingers until its exit animation has run out, which `Update` takes care of.
---@realm client
---@param client Player The player that stopped transmitting.
function marauth.voicePanel:Remove(client)
    local row = self.rows[client]
    if ( !row ) then return end

    row.bSpeaking = false
end

--- Returns the meter level to show for a talker in [0, 1]. `Player:VoiceVolume` only reports players the client actually receives audio from, so the local player (who never hears their own stream without `voice_loopback`) holds a full meter for as long as they transmit instead of sitting at a dead zero.
---@realm client
---@param client Player The talking player (assumed valid).
---@return number level
function marauth.voicePanel:GetLevel(client)
    local volume = client:VoiceVolume()
    if ( volume <= 0 and client == marauth.client ) then return 1 end

    return math.Clamp(volume * 2, 0, 1)
end

--- Returns the row label: your own row names the voice mode you're transmitting on, everyone else's uses their perceived display name, so a schema that hides identities behind `GetPlayerDisplayName` (recognition, masks, Combine designations) is reflected here for free.
---@realm client
---@param client Player The talking player (assumed valid).
---@return string
function marauth.voicePanel:GetLabel(client)
    local override = hook.Run("GetPlayerVoiceLabel", client)
    if ( isstring(override) and override != "" ) then return marauth.language:Translate(override) end

    if ( client == marauth.client ) then
        return marauth.language:Translate(marauth.voice:GetModeData(marauth.voice:GetMode(client)).verb)
    end

    return client:GetDisplayName(marauth.client)
end

--- Holds a row open regardless of whether the player is transmitting audio, and releases it again. Systems that key a player up have to wait on the microphone actually opening (`permissions.EnableVoiceChat` is deferred, and prompts for permission the first time), so the hold is what puts the row on screen the instant they key up rather than whenever audio starts flowing. A held row draws no meter and emits no ripples until real audio arrives, since `bSpeaking` stays independent of it.
---@realm client
---@param client Player The player whose row to hold.
---@param bHold boolean Whether to keep the row open.
function marauth.voicePanel:Hold(client, bHold)
    if ( !bHold ) then
        local row = self.rows[client]
        if ( row ) then row.bHeld = false end

        return
    end

    local row = self:EnsureRow(client)
    if ( !row ) then return end

    row.bHeld = true
end

--- Retires ripples that have expanded past their lifetime and emits a fresh one whenever the talker's peak envelope crosses the threshold, no more often than `RIPPLE_INTERVAL`. Ripples are stored as the timestamp they were emitted at; the draw pass turns that into a radius and an alpha.
---@realm client
---@param row table Row state.
---@param now number Current `CurTime()`.
function marauth.voicePanel:UpdateRipples(row, now)
    local ripples = row.ripples or {}
    row.ripples = ripples
    row.nextRipple = row.nextRipple or 0

    for i = #ripples, 1, -1 do
        if ( now - ripples[i] >= RIPPLE_LIFETIME ) then
            table.remove(ripples, i)
        end
    end

    if ( !row.bSpeaking or row.peak < RIPPLE_THRESHOLD ) then return end
    if ( now < row.nextRipple ) then return end

    ripples[#ripples + 1] = now
    row.nextRipple = now + RIPPLE_INTERVAL
end

--- Eases every visible row toward its slot in the stack so rows glide down into the gap when the row below them clears, rather than snapping. A row seen for the first time is planted on its slot instead of gliding in from slot zero.
---@realm client
---@param blend number Per-frame blend fraction toward the target slot.
function marauth.voicePanel:UpdateSlots(blend)
    local slot = 0

    for i = #self.order, 1, -1 do
        local row = self.rows[self.order[i]]
        if ( !row or row.alpha <= 0.01 ) then continue end

        row.slot = Lerp(blend, row.slot or slot, slot)
        slot = slot + 1
    end
end

--- Eases every row's fade, meter level and peak envelope, feeds the ripple emitter, and drops rows once their talker has gone silent and faded out. The peak envelope attacks instantly and decays slowly, so a badge kicks on a shout and settles back down over the following second. Called every Think tick.
---@realm client
function marauth.voicePanel:Update()
    local frameTime = FrameTime()
    local fadeSpeed = frameTime * MARAUTH_VOICE_FADE_SPEED
    local volumeBlend = math.min(frameTime * MARAUTH_VOICE_VOLUME_SMOOTHING, 1)
    local now = CurTime()

    for i = #self.order, 1, -1 do
        local client = self.order[i]
        local row = self.rows[client]

        if ( !IsValid(client) or !row ) then
            self.rows[client] = nil
            table.remove(self.order, i)

            continue
        end

        local bOpen = row.bSpeaking or row.bHeld
        local level = row.bSpeaking and self:GetLevel(client) or 0

        row.alpha = math.Approach(row.alpha, bOpen and 1 or 0, fadeSpeed)
        row.volume = Lerp(volumeBlend, row.volume, level)
        row.peak = math.max(level, math.Approach(row.peak or 0, 0, frameTime * PEAK_DECAY))

        self:UpdateRipples(row, now)

        if ( !bOpen and row.alpha <= 0 ) then
            self.rows[client] = nil
            table.remove(self.order, i)
        end
    end

    self:UpdateSlots(math.min(frameTime * SLOT_SPEED, 1))
end

--- Draws the badge behind the mic glyph: a dark disc graded from a lighter top to a solid bottom, topped with a sheen that brightens as the talker gets louder, then ringed by a hairline that tracks the same level.
---@realm client
---@param row table Row state (`alpha`, `volume`).
---@param centerX number Badge centre x.
---@param centerY number Badge centre y.
---@param disc number Drawn badge diameter, which already carries the entry pop and the peak kick.
function marauth.voicePanel:DrawBadge(row, centerX, centerY, disc)
    local fade = row.alpha

    marauth.render().Circle(centerX, centerY, disc)
        :Color(ColorAlpha(MARAUTH_COLOR_BLACK, BADGE_BASE_ALPHA * fade))
        :Draw()

    marauth.render().Circle(centerX, centerY, disc)
        :Material(MARAUTH_MATERIAL_GRADIENT_DOWN)
        :Color(ColorAlpha(MARAUTH_COLOR_BLACK, BADGE_GRADIENT_ALPHA * fade))
        :Draw()

    marauth.render().Circle(centerX, centerY, disc)
        :Material(MARAUTH_MATERIAL_GRADIENT_UP)
        :Color(ColorAlpha(MARAUTH_COLOR_WHITE, ( BADGE_SHEEN_ALPHA + BADGE_SHEEN_LEVEL * row.volume ) * fade))
        :Draw()

    marauth.render().Circle(centerX, centerY, disc)
        :Outline(math.max(1, ScreenScale(0.5)))
        :Color(ColorAlpha(MARAUTH_COLOR_WHITE, ( 40 + 130 * row.volume ) * fade))
        :Draw()
end

--- Draws the sonar rings still alive on a row, each expanding out of the badge to `RIPPLE_MAX_SCALE` of its diameter and fading out quadratically over its lifetime.
---@realm client
---@param row table Row state (`ripples`, `alpha`).
---@param centerX number Badge centre x.
---@param centerY number Badge centre y.
---@param badge number Badge diameter.
function marauth.voicePanel:DrawRipples(row, centerX, centerY, badge)
    local now = CurTime()
    local thickness = math.max(1, ScreenScale(0.4))

    for i = 1, #row.ripples do
        local age = math.Clamp(( now - row.ripples[i] ) / RIPPLE_LIFETIME, 0, 1)
        local remaining = 1 - age

        marauth.render().Circle(centerX, centerY, badge * ( 1 + ( RIPPLE_MAX_SCALE - 1 ) * math.ease.OutCubic(age) ))
            :Outline(thickness)
            :Color(ColorAlpha(MARAUTH_COLOR_WHITE, RIPPLE_ALPHA * remaining * remaining * row.alpha))
            :Draw()
    end
end

--- Draws one row: the talker's ripples, then the badge holding the mic glyph, then the label to its right. The badge and label are measured as one block and pushed flush against `right`, so the badge column shifts with the label's width rather than the label overflowing the screen. Entry pops the badge up from `BADGE_ENTER_SCALE` with a slight overshoot, lifts the row into place, and lets the label trail behind the badge; each peak in the talker's voice kicks the badge a little wider.
---@realm client
---@param client Player The talking player (assumed valid).
---@param row table Row state (`alpha`, `volume`, `peak`, `ripples`).
---@param right number Screen x the row's right edge is flush with.
---@param y number Screen y of the row's top edge.
---@param badge number Badge diameter, which is also the row height.
function marauth.voicePanel:DrawRow(client, row, right, y, badge)
    local fade = row.alpha
    local alpha = 255 * fade
    local ease = math.ease.OutBack(fade)
    local label = self:GetLabel(client)
    local gap = ScreenScale(LABEL_GAP)

    surface.SetFont("marauth.voice.label")
    local labelWidth = surface.GetTextSize(label)

    local slide = ScreenScale(SLIDE_DISTANCE) * ( 1 - fade )
    local blockLeft = right - ( badge + gap + labelWidth )
    local rowY = y + ScreenScale(RISE_DISTANCE) * ( 1 - fade )

    local centerX = blockLeft + slide + badge * 0.5
    local centerY = rowY + badge * 0.5

    self:DrawRipples(row, centerX, centerY, badge)

    local disc = badge * ( BADGE_ENTER_SCALE + ( 1 - BADGE_ENTER_SCALE ) * ease + BADGE_PEAK_SCALE * row.peak )

    self:DrawBadge(row, centerX, centerY, disc)

    local glyph = disc * 0.56
    local drawGlyph = marauth.voice:GetGlyph(marauth.voice:ResolveIconID(client))
    if ( isfunction(drawGlyph) ) then
        drawGlyph(centerX - glyph * 0.5, centerY - glyph * 0.5, glyph, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), Lerp(row.volume, GLYPH_FILL_MIN, 1))
    end

    local labelX = blockLeft + slide * LABEL_SLIDE_SCALE + badge + gap

    draw.SimpleText(label, "marauth.voice.label", labelX + 1, centerY + 1, ColorAlpha(MARAUTH_COLOR_BLACK, 140 * fade), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(label, "marauth.voice.label", labelX, centerY, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

--- Paints the stack, newest talker on the bottom row and older ones stacked above it, each row sitting on its own eased slot so the stack closes its gaps in motion.
---@realm client
function marauth.voicePanel:Paint()
    local badge = ScreenScale(BADGE_SIZE)
    local step = badge + ScreenScale(ROW_SPACING)
    local right = ScrW() - ScreenScale(RIGHT_MARGIN)
    local bottom = ScrH() * ANCHOR_HEIGHT

    for i = 1, #self.order do
        local client = self.order[i]
        local row = self.rows[client]

        if ( !IsValid(client) or !row or row.alpha <= 0.01 ) then continue end

        self:DrawRow(client, row, right, bottom - badge - ( row.slot or 0 ) * step, badge)
    end
end

hook.Add("PlayerStartVoice", "marauth.voicePanel.Add", function(client)
    marauth.voicePanel:Add(client)
end)

hook.Add("PlayerEndVoice", "marauth.voicePanel.Remove", function(client)
    marauth.voicePanel:Remove(client)
end)

hook.Add("Think", "marauth.voicePanel.Update", function()
    if ( !IsValid(marauth.client) ) then return end

    marauth.voicePanel:Update()
end)

hook.Add("HUDPaintShaded", "marauth.voicePanel.Paint", function()
    if ( !IsValid(marauth.client) ) then return end

    marauth.voicePanel:Paint()
end)

-- The base gamemode parents an empty `VoiceNotify` list to the HUD on InitPostEntity and fills it from its own `GM:PlayerStartVoice`. Dropping the builder (and the panel itself, in case this file reloaded after the map spawned) leaves that path inert, because that hook early-returns when there's no list to add rows to.
hook.Remove("InitPostEntity", "CreateVoiceVGUI")

if ( IsValid(g_VoicePanelList) ) then
    g_VoicePanelList:Remove()
    g_VoicePanelList = nil
end
