--- The `/radio` chat class: typed traffic on the speaker's frequency. Audibility is frequency membership rather than distance, so this deliberately sets no `hearDistance` and overrides `CanHear` outright.
---@realm shared

-- Color literal: chat classes register before `src/ui/sh_colors.lua` runs, so the `MARAUTH_COLOR_*` constants aren't available yet.
local CHAT_COLOR_RADIO = Color(120, 190, 150)

-- Resolves the speaker's display name the way the framework classes do, preferring the perceived character name.
local function GetSpeakerName(speaker)
    if ( !IsValid(speaker) ) then return marauth.language:Get("chat.server.name") end

    local displayName = speaker:GetDisplayName()
    if ( displayName and displayName != "" ) then return displayName end

    return speaker:Nick()
end

marauth.chat:Add("radio", {
    displayName  = "@radio.chat.name",
    description  = "@radio.chat.description",
    prefixes     = { "/radio", "/r" },
    color        = CHAT_COLOR_RADIO,
    font         = "marauth.chat.text",
    spamPoints   = 1.0,
    bUseQuotes   = true,
    CanSay = function(this, speaker, text, data)
        if ( !IsValid(speaker) ) then return true end
        if ( marauth.radio:IsLive(speaker) ) then return true end

        if ( SERVER ) then
            speaker:ChatAddText("@radio.reason.nopower")
        end

        return false
    end,
    BeforeSend = function(this, speaker, text, data)
        data.frequency = marauth.radio:GetFrequency(speaker)
    end,
    CanHear = function(this, speaker, listener, data)
        return marauth.radio:CanHearFrequency(listener, data and data.frequency or marauth.radio:GetFrequency(speaker))
    end,
    OnRun = function(this, speaker, text, data)
        local frequency = marauth.radio:FormatFrequency(data and data.frequency)
        local channel = marauth.radio:GetChannelByFrequency(data and data.frequency)
        local label = channel and ( channel.name .. " " .. frequency ) or frequency

        return string.format("<color=%d,%d,%d><font=%s>[%s] %s: \"%s\"</font></color>",
            this.color.r, this.color.g, this.color.b, this.font,
            label, GetSpeakerName(speaker), marauth.chat:Format(text))
    end,
})
