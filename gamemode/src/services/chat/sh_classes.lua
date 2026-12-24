--- Baseline chat classes: `ic`, `ooc`, `looc`, `me`, `it`, `yell`, `whisper`, `event`, `roll`. Schemas extend the registry by calling `marauth.chat:Add` from their own files.
---@realm shared

-- Color literals: chat classes register during the `systems/` boot pass, before `interface/sh_colors.lua` runs, so the `MARAUTH_COLOR_*` constants aren't available yet.
local CHAT_COLOR_DEFAULT = Color( 250, 240, 200)
local CHAT_COLOR_GRAY    = Color(200, 200, 200)
local CHAT_COLOR_ACTION  = Color(255, 255, 175)
local CHAT_COLOR_QUOTE   = Color(150, 215, 255)
local CHAT_COLOR_YELL    = Color(255, 100, 100)
local CHAT_COLOR_EVENT   = Color(200, 100, 50)
local CHAT_COLOR_ROLL    = Color(150, 75, 75)
local CHAT_COLOR_ADMIN_TAG  = Color(60, 220, 90)
local CHAT_COLOR_ADMIN_TEXT = Color(170, 240, 180)

--- Escapes markup brackets in a name so a Steam or character name cannot open its own `<color>` or `<font>` tag.
local function EscapeName(name)
    return ( string.gsub(string.gsub(tostring(name), "<", "&lt;"), ">", "&gt;") )
end

-- Resolves the speaker's display name preferring an active character, falling back to Steam nick.
local function GetSpeakerName(speaker, context)
    if ( !IsValid(speaker) ) then return marauth.language:Get("chat.server.name") end

    local displayName = speaker:GetDisplayName(nil, context)
    if ( displayName and displayName != "" ) then
        return EscapeName(displayName)
    end

    return EscapeName(speaker:Nick())
end

-- Wraps `body` in `<color=r,g,b><font=name>...</font></color>` markup so the chatbox renders the line with the class's font + color without needing structured arg tables.
local function WrapMarkup(color, font, body)
    return string.format("<color=%d,%d,%d><font=%s>%s</font></color>",
        color.r, color.g, color.b, font, body)
end

local function ToMarkupColor(color)
    return string.format("<color=%d,%d,%d>", color.r, color.g, color.b)
end

-- ---------------------------------------------------------------------------
-- IC
-- ---------------------------------------------------------------------------
marauth.chat:Add("ic", {
    displayName  = "@chat.ic.name",
    description  = "@chat.ic.description",
    hearDistance = 400,
    color        = CHAT_COLOR_DEFAULT,
    font         = "marauth.chat.text",
    spamPoints   = 0.5,
    bUseQuotes   = true,
    OnRun = function(this, speaker, text, data)
        local formatted = marauth.chat:Format(text)
        local teamColor = team.GetColor(speaker:Team())
        local name      = GetSpeakerName(speaker)

        chat.PlaySound()

        return marauth.language:Get("chat.ic.says", ToMarkupColor(teamColor) .. name .. ToMarkupColor(this.color), formatted)
    end,
})

-- ---------------------------------------------------------------------------
-- OOC
-- ---------------------------------------------------------------------------
marauth.chat:Add("ooc", {
    displayName  = "@chat.ooc.name",
    description  = "@chat.ooc.description",
    prefixes     = { "//", "/ooc" },
    noSpaceAfter = true,
    color        = MARAUTH_COLOR_GRAY,
    font         = "marauth.chat.text",
    spamPoints   = 1.0,
    bGlobal      = true,
    bDeadCanSpeak = true,
    bNoGrammarCheck = true,
    bOutOfCharacter = true,
    CanSay = function(this, speaker, text, data)
        if ( !IsValid(speaker) ) then return true end
        if ( SERVER and !marauth.chat:CheckOOCAllowed(speaker) ) then return false end

        return true
    end,
    OnRun = function(this, speaker, text, data)
        local name = IsValid(speaker) and EscapeName(speaker:SteamName()) or marauth.language:Get("chat.server.name")
        return marauth.language:Get("chat.ooc.line", ToMarkupColor(MARAUTH_COLOR_BLOOD), ToMarkupColor(MARAUTH_COLOR_GRAY) .. name, text)
    end,
})

-- ---------------------------------------------------------------------------
-- LOOC
-- ---------------------------------------------------------------------------
marauth.chat:Add("looc", {
    displayName  = "@chat.looc.name",
    description  = "@chat.looc.description",
    prefixes     = { ".//", "[[", "/looc" },
    noSpaceAfter = true,
    hearDistance = 600,
    color        = MARAUTH_COLOR_GRAY,
    font         = "marauth.chat.text",
    spamPoints   = 1.0,
    bDeadCanSpeak = true,
    bNoGrammarCheck = true,
    bOutOfCharacter = true,
    OnRun = function(this, speaker, text, data)
        local name = IsValid(speaker) and EscapeName(speaker:SteamName()) or marauth.language:Get("chat.server.name")
        return marauth.language:Get("chat.looc.line", ToMarkupColor(MARAUTH_COLOR_BLOOD), ToMarkupColor(MARAUTH_COLOR_GRAY) .. name, text)
    end,
})

-- ---------------------------------------------------------------------------
-- /me
-- ---------------------------------------------------------------------------
marauth.chat:Add("me", {
    displayName  = "@chat.me.name",
    description  = "@chat.me.description",
    prefixes     = { "/me" },
    hearDistance = 600,
    color        = CHAT_COLOR_ACTION,
    font         = "marauth.chat.text.italic",
    spamPoints   = 0.25,
    OnRun = function(this, speaker, text, data)
        local formatted = marauth.chat:ColorQuotes(marauth.chat:Format(text, { bNoFirstCapital = true }), CHAT_COLOR_QUOTE)
        local name      = GetSpeakerName(speaker, "action")

        return WrapMarkup(this.color, this.font, marauth.language:Get("chat.me.line", name, formatted))
    end,
})

-- ---------------------------------------------------------------------------
-- /it
-- ---------------------------------------------------------------------------
marauth.chat:Add("it", {
    displayName  = "@chat.it.name",
    description  = "@chat.it.description",
    prefixes     = { "/it" },
    hearDistance = 600,
    color        = CHAT_COLOR_ACTION,
    font         = "marauth.chat.text.italic",
    spamPoints   = 0.25,
    OnRun = function(this, speaker, text, data)
        local formatted = marauth.chat:ColorQuotes(marauth.chat:Format(text, { bNoFirstCapital = true }), CHAT_COLOR_QUOTE)
        return WrapMarkup(this.color, this.font, marauth.language:Get("chat.scene.line", formatted))
    end,
})

-- ---------------------------------------------------------------------------
-- /y(ell)
-- ---------------------------------------------------------------------------
marauth.chat:Add("yell", {
    displayName  = "@chat.yell.name",
    description  = "@chat.yell.description",
    prefixes     = { "/y", "/yell", "/shout" },
    hearDistance = 700,
    color        = CHAT_COLOR_YELL,
    font         = "marauth.chat.text",
    spamPoints   = 1.0,
    bUseQuotes   = true,
    OnRun = function(this, speaker, text, data)
        local formatted = string.gsub(string.gsub(string.upper(marauth.chat:Format(text, { bEmphasized = true })), "&LT;", "&lt;"), "&GT;", "&gt;")
        local name      = GetSpeakerName(speaker)

        return WrapMarkup(this.color, this.font, marauth.language:Get("chat.yell.line", name, formatted))
    end,
})

-- ---------------------------------------------------------------------------
-- /w(hisper)
-- ---------------------------------------------------------------------------
marauth.chat:Add("whisper", {
    displayName  = "@chat.whisper.name",
    description  = "@chat.whisper.description",
    prefixes     = { "/w", "/whisper" },
    hearDistance = 200,
    color        = CHAT_COLOR_GRAY,
    font         = "marauth.chat.text.italic",
    spamPoints   = 1.0,
    bUseQuotes   = true,
    OnRun = function(this, speaker, text, data)
        local formatted = marauth.chat:Format(text)
        local name      = GetSpeakerName(speaker)

        return WrapMarkup(this.color, this.font, marauth.language:Get("chat.whisper.line", name, formatted))
    end,
})

-- ---------------------------------------------------------------------------
-- /event (admin global announcement)
-- ---------------------------------------------------------------------------
marauth.chat:Add("event", {
    displayName  = "@chat.event.name",
    description  = "@chat.event.description",
    prefixes     = { "/event" },
    color        = CHAT_COLOR_EVENT,
    font         = "marauth.chat.text.italic",
    spamPoints   = 0,
    bGlobal      = true,
    bAdminOnly   = true,
    bInCharacter = true,
    bDeadCanSpeak = true,
    CanSay = function(this, speaker, text, data)
        if ( !IsValid(speaker) ) then return true end

        return speaker:HasPrivilege(MARAUTH_PRIV_CHAT_EVENT)
    end,
    OnRun = function(this, speaker, text, data)
        return WrapMarkup(this.color, this.font, marauth.language:Get("chat.scene.line", marauth.chat:Format(text)))
    end,
})

-- ---------------------------------------------------------------------------
-- ADMIN CHAT
-- ---------------------------------------------------------------------------
marauth.chat:Add("ac", {
    displayName  = "@chat.ac.name",
    description  = "@chat.ac.description",
    prefixes     = { "/ac", "/adminchat" },
    noSpaceAfter = true,
    color        = CHAT_COLOR_ADMIN_TEXT,
    font         = "marauth.chat.text",
    spamPoints   = 0.0,
    bGlobal      = false,
    bDeadCanSpeak = true,
    bNoGrammarCheck = true,
    bAdminOnly = true,
    CanSay = function(this, speaker, text, data)
        if ( !IsValid(speaker) ) then return true end

        return speaker:HasPrivilege(MARAUTH_PRIV_CHAT_ADMIN)
    end,
    CanHear = function(this, speaker, listener)
        if ( !IsValid(listener) ) then return false end

        return listener:HasPrivilege(MARAUTH_PRIV_CHAT_ADMIN)
    end,
    OnRun = function(this, speaker, text, data)
        local name = IsValid(speaker) and EscapeName(speaker:SteamName()) or marauth.language:Get("chat.server.name")
        return marauth.language:Get("chat.ac.line", ToMarkupColor(CHAT_COLOR_ADMIN_TAG), ToMarkupColor(CHAT_COLOR_ADMIN_TEXT) .. name, text)
    end,
})

-- ---------------------------------------------------------------------------
-- /roll (dice)
-- ---------------------------------------------------------------------------
marauth.chat:Add("roll", {
    displayName  = "@chat.roll.name",
    description  = "@chat.roll.description",
    prefixes     = { "/roll" },
    hearDistance = 400,
    color        = CHAT_COLOR_ROLL,
    font         = "marauth.chat.text",
    spamPoints   = 0,
    bNoGrammarCheck = true,
    bDeadCanSpeak = true,
    bInCharacter = false,
    BeforeSend = function(this, speaker, text, data)
        local sides = tonumber(text)
        if ( !sides or sides < 2 ) then sides = 100 end
        data.sides  = math.Clamp(math.floor(sides), 2, 1000000)
        data.result = math.random(1, data.sides)
    end,
    OnRun = function(this, speaker, text, data)
        local sides  = (data and tonumber(data.sides))  or 100
        local result = (data and tonumber(data.result)) or 0
        local name   = GetSpeakerName(speaker)

        return WrapMarkup(this.color, this.font, marauth.language:Get("chat.roll.line", name, result, sides))
    end,
})

if ( SERVER ) then
    --- Gate for `/ooc` and `/looc`. Implements the global OOC delay and the 10-minute rate-limit window. Returns true when the speaker is allowed to send.
    ---@realm server
    ---@param speaker Player Player attempting to send an OOC message.
    ---@return boolean bAllowed `true` when the speaker may send OOC right now.
    function marauth.chat:CheckOOCAllowed(speaker)
        if ( !marauth.util:IsValidPlayer(speaker) ) then return false end

        if ( MARAUTH_CONFIG_CHAT_OOC_ENABLED == false ) then
            speaker:ChatAddText("@chat.ooc.disabled")

            return false
        end

        if ( speaker:HasPrivilege(MARAUTH_PRIV_CHAT_BYPASS_OOC) ) then return true end

        local steam64 = speaker:SteamID64()
        local entry   = marauth.chat.oocTrack[steam64]
        if ( !istable(entry) ) then
            entry = { last = 0, times = {} }
            marauth.chat.oocTrack[steam64] = entry
        end

        local delay = MARAUTH_CONFIG_CHAT_OOC_DELAY
        if ( CurTime() - entry.last < delay ) then
            speaker:ChatAddText(marauth.language:Pack("chat.ooc.wait", math.ceil(delay - (CurTime() - entry.last))))
            return false
        end

        local cutoff   = CurTime() - 600
        local fresh    = {}
        for i = 1, #entry.times do
            if ( entry.times[i] >= cutoff ) then
                fresh[#fresh + 1] = entry.times[i]
            end
        end

        entry.times = fresh

        local rateLimit = MARAUTH_CONFIG_CHAT_OOC_RATE_LIMIT
        if ( #entry.times >= rateLimit ) then
            speaker:ChatAddText("@chat.ooc.ratelimit")
            return false
        end

        entry.last = CurTime()
        entry.times[#entry.times + 1] = CurTime()

        return true
    end
end
