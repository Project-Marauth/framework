---@class marauth.radio
--- Resolved presentation state for the radio interface, in the same shape the weapon-selection column uses: every `radio.*` option is collapsed into `settings` and the scaled layout into `metrics` once per entry point, so the badge and the menu read plain fields instead of hitting the option store per element per frame. Every element and every animation is individually switchable, and with `animations` off each eased value snaps instead.
---@field settings table Resolved option values for the current frame.
---@field metrics table Resolved layout metrics for the current frame, scaled by the `scale` option.
---@realm client
marauth.radio.settings = marauth.radio.settings or {}
marauth.radio.metrics = marauth.radio.metrics or {}

-- Unscaled layout baselines. Everything here is run through `ScreenScale` and the `scale` option in `RefreshSettings`.
local BASE_BADGE = 16
local BASE_LABEL_GAP = 5
local BASE_LABEL_WIDTH = 46

local BASE_PANEL_WIDTH = 124
local BASE_HEADER = 13
local BASE_READOUT = 21
local BASE_ROW = 10
local BASE_FOOTER = 11
local BASE_PADDING = 5
local BASE_LIST_MAX = 110
local BASE_BOTTOM_MARGIN = 30

-- Row gutter and the gap between a row's ghost numeral and its name.
local BASE_INSET = 4
local BASE_INDEX_GAP = 4

-- Gap between the boxed-invert footer buttons.
local BASE_BUTTON_GAP = 2

local BASE_PANEL_SLIDE = 10
local BASE_ROW_SLIDE = 5
local BASE_BADGE_SLIDE = 6

--- Reads a boolean `radio.*` option.
---@realm client
---@param key string Option key without the `radio.` prefix.
---@param bFallback boolean Value used when the option is unset.
---@return boolean value
local function optionBool(key, bFallback)
    return marauth.option:Get("radio." .. key, bFallback) == true
end

--- Reads a numeric `radio.*` option, clamped into the bounds the settings tab enforces so a hand-edited ConVar cannot break the layout.
---@realm client
---@param key string Option key without the `radio.` prefix.
---@param fallback number Value used when the option is unset or unparseable.
---@param min number Lower bound.
---@param max number Upper bound.
---@return number value
local function optionNumber(key, fallback, min, max)
    return math.Clamp(tonumber(marauth.option:Get("radio." .. key, fallback)) or fallback, min, max)
end

--- Resolves every `radio.*` option into `self.settings` and the scaled layout into `self.metrics`.
---@realm client
---@return table settings The resolved settings.
function marauth.radio:RefreshSettings()
    local settings = self.settings

    settings.bEnabled = optionBool("enabled", true)
    settings.bSounds = optionBool("sounds", true)

    settings.scale = optionNumber("scale", 1, 0.5, 2)
    settings.opacity = optionNumber("opacity", 1, 0.1, 1)

    settings.bLetterspace = optionBool("letterspacing", true)
    settings.bHeader = optionBool("header", true)
    settings.bReadout = optionBool("readout", true)
    settings.bGhost = optionBool("ghost", true)
    settings.bRules = optionBool("rules", true)
    settings.bInvert = optionBool("invert", true)
    settings.bFrequencies = optionBool("frequencies", true)

    settings.bAnimations = optionBool("animations", true)
    settings.animationSpeed = optionNumber("animationSpeed", 1, 0.25, 3)
    settings.bReveal = settings.bAnimations and optionBool("reveal", true)
    settings.bTravel = settings.bAnimations and optionBool("travel", true)

    local scale = settings.scale
    local slide = settings.bAnimations and optionNumber("slide", 1, 0, 3) or 0
    local metrics = self.metrics

    metrics.marginX = ScreenScale(optionNumber("offsetX", 12, 0, 160))
    metrics.marginY = ScreenScale(optionNumber("offsetY", 12, 0, 160))

    metrics.badge = ScreenScale(BASE_BADGE * scale)
    metrics.labelGap = ScreenScale(BASE_LABEL_GAP * scale)
    metrics.labelWidth = ScreenScale(BASE_LABEL_WIDTH * scale)

    metrics.panelWidth = ScreenScale(BASE_PANEL_WIDTH * scale)
    metrics.header = settings.bHeader and ScreenScale(BASE_HEADER * scale) or 0
    metrics.readout = settings.bReadout and ScreenScale(BASE_READOUT * scale) or 0
    metrics.row = ScreenScale(BASE_ROW * scale)
    metrics.footer = ScreenScale(BASE_FOOTER * scale)
    metrics.padding = ScreenScale(BASE_PADDING * scale)
    metrics.listMax = ScreenScale(BASE_LIST_MAX * scale)
    metrics.bottomMargin = ScreenScale(BASE_BOTTOM_MARGIN * scale)
    metrics.inset = ScreenScale(BASE_INSET * scale)
    metrics.indexGap = ScreenScale(BASE_INDEX_GAP * scale)
    metrics.buttonGap = ScreenScale(BASE_BUTTON_GAP * scale)

    metrics.panelSlide = ScreenScale(BASE_PANEL_SLIDE * scale * slide)
    metrics.rowSlide = ScreenScale(BASE_ROW_SLIDE * scale * slide)
    metrics.badgeSlide = ScreenScale(BASE_BADGE_SLIDE * scale * slide)

    return settings
end

--- Frame-rate independent approach fraction for a `Lerp`, collapsing to an instant snap when animations are off.
---@realm client
---@param speed number Approach rate per second.
---@return number frac Fraction to lerp by this frame.
function marauth.radio:ApproachFrac(speed)
    if ( !self.settings.bAnimations ) then return 1 end

    return math.Clamp(FrameTime() * speed * self.settings.animationSpeed, 0, 1)
end

--- A panel's reveal fraction from the staggered cascade, or a flat 1 when the cascade is off.
---@realm client
---@param stamp table|nil Panel or stamp table carrying `fRevealStart`.
---@return number frac Reveal fraction in the 0-1 range.
function marauth.radio:RevealFrac(stamp)
    if ( !self.settings.bReveal or !istable(stamp) ) then return 1 end

    return marauth.typography.GetRevealFrac(stamp)
end

--- Stamps a panel's place in the reveal cascade. A no-op with the cascade off, so a stamped panel still reads as fully revealed.
---@realm client
---@param panel Panel The panel to stamp.
---@param index number Zero-based build-order index.
function marauth.radio:StampReveal(panel, index)
    marauth.typography.SetRevealIndex(panel, index)
end

--- Applies the letterspacing treatment unless the player has turned it off.
---@realm client
---@param text string The text to treat.
---@return string treated
function marauth.radio:Letterspace(text)
    if ( !self.settings.bLetterspace ) then return string.upper(text) end

    return marauth.typography.LetterSpace(text)
end

--- White at an explicit alpha, scaled by the opacity option and clamped, so compounded fade/reveal fractions can never push past the palette.
---@realm client
---@param alpha number Alpha in the 0-255 range.
---@return Color color
function marauth.radio:White(alpha)
    return ColorAlpha(MARAUTH_COLOR_WHITE, math.Clamp(alpha * ( self.settings.opacity or 1 ), 0, 255))
end

--- A colour at an explicit alpha, scaled by the opacity option. Used for the few places the interface is not white (the online/offline status word).
---@realm client
---@param color Color Base colour.
---@param alpha number Alpha in the 0-255 range.
---@return Color color
function marauth.radio:Tint(color, alpha)
    return ColorAlpha(color, math.Clamp(alpha * ( self.settings.opacity or 1 ), 0, 255))
end

--- Plays one of the shared UI sounds, unless the player has muted the interface.
---@realm client
---@param path string Sound path.
function marauth.radio:PlaySound(path)
    if ( !self.settings.bSounds ) then return end
    if ( !IsValid(marauth.client) ) then return end

    marauth.client:EmitSound(path, 75, 100, 1, CHAN_STATIC)
end
