---@class marauth.intro
--- Registry and runtime helpers for the Marauth cinematic intro sequence. The intro is a fullscreen, one-shot narrative moment that plays after a character is loaded for the first time in a session. Schema configuration lives in `MARAUTH_CONFIG_INTRO_*` globals.
marauth.intro = marauth.intro or {}

local function BuildConfig()
    return {
        music = MARAUTH_CONFIG_INTRO_MUSIC,
        musicVolume = MARAUTH_CONFIG_INTRO_MUSIC_VOLUME,
        musicFadeIn = MARAUTH_CONFIG_INTRO_MUSIC_FADE_IN,
        musicFadeOut = MARAUTH_CONFIG_INTRO_MUSIC_FADE_OUT,

        logoMaterial = MARAUTH_MATERIAL_TITLE,
        logoWidth = MARAUTH_CONFIG_INTRO_LOGO_WIDTH,
        logoAspect = MARAUTH_CONFIG_INTRO_LOGO_ASPECT,
        logoHeader = MARAUTH_CONFIG_INTRO_LOGO_HEADER,
        logoStrokes = MARAUTH_CONFIG_INTRO_LOGO_STROKES,
        logoFadeIn = MARAUTH_CONFIG_INTRO_LOGO_FADE_IN,
        logoDrawTime = MARAUTH_CONFIG_INTRO_LOGO_DRAW_TIME,
        logoHold = MARAUTH_CONFIG_INTRO_LOGO_HOLD,

        sprite = MARAUTH_CONFIG_INTRO_SPRITE,

        preTextDelay = MARAUTH_CONFIG_INTRO_PRE_TEXT_DELAY,
        textFadeIn = MARAUTH_CONFIG_INTRO_TEXT_FADE_IN,
        textHold = MARAUTH_CONFIG_INTRO_TEXT_HOLD,
        textFadeOut = MARAUTH_CONFIG_INTRO_TEXT_FADE_OUT,

        preDossierDelay = MARAUTH_CONFIG_INTRO_PRE_DOSSIER_DELAY,
        dossierRowInterval = MARAUTH_CONFIG_INTRO_DOSSIER_ROW_INTERVAL,
        dossierRowFadeOut = MARAUTH_CONFIG_INTRO_DOSSIER_ROW_FADE_OUT,
        dossierLineSounds = MARAUTH_CONFIG_INTRO_DOSSIER_LINE_SOUNDS,
        dossierLineVolume = MARAUTH_CONFIG_INTRO_DOSSIER_LINE_VOLUME,
        postDossierDelay = MARAUTH_CONFIG_INTRO_POST_DOSSIER_DELAY,
        postDossierFadeBuffer = MARAUTH_CONFIG_INTRO_POST_DOSSIER_FADE_BUFFER,

        typewriterInterval = MARAUTH_CONFIG_INTRO_TYPEWRITER_INTERVAL,

        closeChildFade = MARAUTH_CONFIG_INTRO_CLOSE_CHILD_FADE,
        closeChildDelay = MARAUTH_CONFIG_INTRO_CLOSE_CHILD_DELAY,
        closeDelay = MARAUTH_CONFIG_INTRO_CLOSE_DELAY,
        closeSound = MARAUTH_CONFIG_INTRO_CLOSE_SOUND,

        lines = MARAUTH_CONFIG_INTRO_LINES,
        dossier = MARAUTH_CONFIG_INTRO_DOSSIER,
    }
end

--- Reads one of the map's environment properties, tolerating a schema without the builder or a refresh that has not delivered it yet.
---@param id string
---@return any
local function GetEnvironmentValue(id)
    local builder = marauth.builder

    if ( builder and isfunction(builder.GetEnvironmentValue) ) then
        return builder:GetEnvironmentValue(id)
    end
end

marauth.intro.config = {}
marauth.intro.bShown = marauth.intro.bShown or false
marauth.intro.replacements = marauth.intro.replacements or {}

--- Register a replacement token used by dossier values. Tokens are written as `{key}` inside the value and expanded at show-time. Passing a function lets the token compute its value lazily (per show).
---@realm shared
---@param key string Token name without braces.
---@param value string|function The replacement value or a generator.
---@usage marauth.intro:RegisterReplacement("charname", function() return marauth.client:Nick() end)
function marauth.intro:RegisterReplacement(key, value)
    if ( !isstring(key) or key == "" ) then
        marauth.util:PrintError("[Intro] RegisterReplacement: key must be a non-empty string.")
        return
    end

    self.replacements[key] = value
end

--- Expand `{token}` placeholders inside a string using registered replacements, then the map's environment properties by field id. Unknown tokens are left untouched so typos are easy to spot in-game.
---@realm shared
---@param text string The text to expand.
---@return string The expanded text.
function marauth.intro:ExpandTokens(text)
    if ( !isstring(text) ) then return "" end

    return ( text:gsub("{(.-)}", function(key)
        local replacement = self.replacements[key]

        if ( replacement == nil ) then
            replacement = GetEnvironmentValue(key)
        end

        if ( isfunction(replacement) ) then
            local bSuccess, result = pcall(replacement)
            if ( bSuccess and isstring(result) ) then
                return result
            end

            return "{" .. key .. "}"
        end

        if ( isstring(replacement) ) then
            return replacement
        end

        return "{" .. key .. "}"
    end) )
end

--- Retrieve the effective intro configuration table for a new panel instance.
---@realm shared
---@return table The effective intro configuration table.
function marauth.intro:GetConfig()
    local config = BuildConfig()
    for key, value in pairs(self.config) do
        config[key] = value
    end

    return config
end

--- Replace the narrative intro lines shown before the dossier. Each line may contain `[b]bold[/b]` markup to emphasise words.
---@realm shared
---@param lines table Array of strings.
function marauth.intro:SetLines(lines)
    if ( !istable(lines) ) then
        marauth.util:PrintError("[Intro] SetLines expects a table of strings.")
        return
    end

    self.config.lines = lines
end

--- Replace the dossier entries rendered with the typewriter effect. Each entry is `{label, value}`. Values may contain `{token}` placeholders.
---@realm shared
---@param entries table Array of `{label, value}` pairs.
function marauth.intro:SetDossier(entries)
    if ( !istable(entries) ) then
        marauth.util:PrintError("[Intro] SetDossier expects a table of {label, value} pairs.")
        return
    end

    self.config.dossier = entries
end

--- Return true when the intro has already played for this client session.
---@realm client
---@return boolean True when the intro has already been shown this session.
function marauth.intro:HasShown()
    return self.bShown == true
end

--- Clear the session shown flag so the intro will play again on the next trigger. Useful for the `marauth_intro` concommand and for schema reload flows.
---@realm client
function marauth.intro:Reset()
    self.bShown = false
end

if ( CLIENT ) then
    --- Create and display the intro panel if the client has a valid local player. Sets the session shown flag to prevent re-entry until `Reset()` is called. When the intro is skipped (already shown, no player, or creation failed), the `onFinished` callback still fires immediately so callers can chain post-intro behaviour (main menu creation etc.) without branching.
    ---@realm client
    ---@param onFinished? function Invoked once the intro closes or is skipped.
    ---@param bForce? boolean When true, shows even if the intro has already played.
    ---@return Panel|nil panel The created intro panel, or nil when creation was blocked.
    function marauth.intro:Show(onFinished, bForce)
        local function finish()
            if ( isfunction(onFinished) ) then onFinished() end
        end

        if ( !bForce and self:HasShown() ) then
            finish()
            return
        end

        if ( !IsValid(marauth.client) ) then
            finish()
            return
        end

        self.bShown = true

        local panel = vgui.Create("marauth.intro")
        if ( !IsValid(panel) ) then
            self.bShown = false
            finish()
            return
        end

        panel.onFinished = onFinished

        return panel
    end

    marauth.intro:RegisterReplacement("steamname", function()
        return IsValid(marauth.client) and marauth.client:SteamName() or marauth.language:Get("intro.unknown")
    end)

    marauth.intro:RegisterReplacement("charname", function()
        if ( !IsValid(marauth.client) ) then return marauth.language:Get("intro.unknown") end

        local character = marauth.client:GetCharacter()
        if ( character and isstring(character.name) and character.name != "" ) then
            return character.name
        end

        return marauth.client:Nick() or marauth.language:Get("intro.unknown")
    end)

    marauth.intro:RegisterReplacement("map", function()
        return GetEnvironmentValue("displayName") or string.upper(game.GetMap() or marauth.language:Get("intro.unknown"))
    end)
end
