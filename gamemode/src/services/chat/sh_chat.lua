---@class marauth.chat
---@field classes table<string, table> Registered chat-class definitions keyed by uniqueID.
---@field prefixes table<string, table> Lower-cased prefix lookup pointing at `{ uniqueID, noSpaceAfter }`.
---@field oocTrack table<string, table> Per-SteamID64 OOC rate-limit tracking (`{ last, times }`).
--- Chat registry + text pipeline + spam gate. Schemas and addons register chat classes through `marauth.chat:Add`; the server dispatches via `marauth.chat:Send`, and clients render through `marauth.chatbox:AddText` from the `chat.message` net hook.
marauth.chat          = marauth.chat or {}
marauth.chat.classes  = marauth.chat.classes or {}
marauth.chat.prefixes = marauth.chat.prefixes or {}
marauth.chat.oocTrack = marauth.chat.oocTrack or {}

local LAST_SYMBOLS = {
    ["."] = true,
    ["!"] = true,
    ["?"] = true,
    [","] = true,
    [";"] = true,
    [":"] = true,
}

local SHORTCUTS = {
    ["hi"]        = "hello",
    ["hey"]       = "hello",
    ["yo"]        = "hello",
    ["sup"]       = "hello",
    ["u"]         = "you",
    ["ur"]        = "your",
    ["pls"]       = "please",
    ["plz"]       = "please",
    ["thx"]       = "thanks",
    ["ty"]        = "thanks",
    ["brb"]       = "be right back",
    ["btw"]       = "by the way",
    ["idk"]       = "I don't know",
    ["np"]        = "no problem",
    ["ik"]        = "I know",
    ["dont"]      = "don't",
    ["cant"]      = "can't",
    ["wont"]      = "won't",
    ["didnt"]     = "didn't",
    ["doesnt"]    = "doesn't",
    ["wasnt"]     = "wasn't",
    ["werent"]    = "weren't",
    ["shouldnt"]  = "shouldn't",
    ["couldnt"]   = "couldn't",
    ["wouldnt"]   = "wouldn't",
    ["im"]        = "I'm",
    ["ive"]       = "I've",
    ["id"]        = "I'd",
    ["alot"]      = "a lot",
    ["whats"]     = "what's",
    ["wanna"]     = "want to",
    ["gonna"]     = "going to",
    ["gotta"]     = "got to",
    ["aint"]      = "ain't",
    ["lemme"]     = "let me",
    ["gimme"]     = "give me",
    ["howre"]     = "how are",
    ["heres"]     = "here is",
    ["theres"]    = "there is",
    ["whereve"]   = "where have",
    ["whatre"]    = "what are",
    ["whatcha"]   = "what are you",
}

-- Rebuild the prefix lookup whenever the registry changes. Lower-cased keys point at the class uniqueID; `noSpaceAfter` is tracked alongside so :Parse knows whether to strip a leading space.
local function RebuildPrefixIndex()
    marauth.chat.prefixes = {}

    for uniqueID, def in pairs(marauth.chat.classes) do
        local prefixes = def.prefixes or def.prefix
        if ( isstring(prefixes) ) then prefixes = { prefixes } end
        if ( !istable(prefixes) ) then continue end

        for i = 1, #prefixes do
            local prefix = prefixes[i]
            if ( !isstring(prefix) or prefix == "" ) then continue end

            marauth.chat.prefixes[string.lower(prefix)] = {
                uniqueID     = uniqueID,
                noSpaceAfter = def.noSpaceAfter == true,
            }
        end
    end
end

--- Registers a chat class. `def.prefix` may be a string or list of strings (`/me`, `/y`, ...); omit it for the fallback class used when no prefix matches (typically `ic`). When `def.prefix` is present and we're on the client, an auto-command is registered per prefix so the chatbox autocomplete and `/help` can surface it.
---@realm shared
---@param uniqueID string Class identifier (`"ic"`, `"ooc"`, `"me"`, ...).
---@param def table Definition table. See file header for supported fields.
function marauth.chat:Add(uniqueID, def)
    if ( !isstring(uniqueID) or uniqueID == "" ) then
        marauth.util:PrintError("marauth.chat:Add - Invalid chat class identifier")
        return
    end

    if ( !istable(def) ) then
        marauth.util:PrintError("marauth.chat:Add - Invalid definition for \"" .. uniqueID .. "\"")
        return
    end

    def.uniqueID    = uniqueID
    def.displayName = def.displayName or uniqueID
    def.description = def.description or marauth.language:Pack("chat.class.description", uniqueID)
    def.color       = def.color or Color(255, 255, 255)
    def.font        = def.font or "marauth.chat.text"
    def.spamPoints  = isnumber(def.spamPoints) and def.spamPoints or 1.0

    if ( isstring(def.prefix) and !istable(def.prefixes) ) then
        def.prefixes = { def.prefix }
    elseif ( istable(def.prefix) and !istable(def.prefixes) ) then
        def.prefixes = def.prefix
    end

    if ( !isfunction(def.CanHear) ) then
        def.bRangedHearing = true

        def.CanHear = function(this, speaker, listener, data)
            if ( this.bGlobal ) then return true end
            if ( !isnumber(this.hearDistance) ) then return true end

            local distSqr = speaker:EyePos():DistToSqr(listener:EyePos())

            return distSqr <= (this.hearDistance * this.hearDistance)
        end
    end

    if ( !isfunction(def.CanSay) ) then
        def.CanSay = function(this, speaker, text, data)
            if ( !IsValid(speaker) ) then return true end
            if ( !this.bDeadCanSpeak and !speaker:Alive() ) then return false end

            return true
        end
    end

    self.classes[uniqueID] = def
    RebuildPrefixIndex()

    if ( CLIENT and istable(def.prefixes) and marauth.command and isfunction(marauth.command.Add) ) then
        for i = 1, #def.prefixes do
            local prefix = def.prefixes[i]
            if ( !isstring(prefix) or string.sub(prefix, 1, 1) != "/" ) then continue end

            marauth.command:Add(string.sub(prefix, 2), {
                description = def.description,
                category    = def.category or "@chat.category.chat",
                bAdminOnly  = def.bAdminOnly == true,
                arguments   = {
                    { name = "message", type = MARAUTH_TYPE.text, optional = false },
                },
                chatClass   = uniqueID,
                OnRun       = nil,
            })
        end
    end

    hook.Run("OnChatClassRegistered", uniqueID, def)
end

--- Whether a chat class carries what characters say and do in the story. Out of character and staff channels do not, unless the class sets `bInCharacter` itself, which always wins.
---@realm shared
---@param uniqueID string Chat class identifier.
---@return boolean bInCharacter
function marauth.chat:IsInCharacter(uniqueID)
    local class = self.classes[uniqueID]
    if ( !istable(class) ) then return false end
    if ( class.bInCharacter != nil ) then return class.bInCharacter == true end

    return !class.bOutOfCharacter and !class.bAdminOnly
end

--- Returns the registered definition for `uniqueID` or `nil`.
---@realm shared
---@param uniqueID string Chat class identifier.
---@return table|nil def Registered chat-class definition, or `nil` when unknown.
function marauth.chat:GetClass(uniqueID)
    return self.classes[uniqueID]
end

--- Resolves a raw input line to its chat class. Walks the prefix index; the first prefix that matches at the start of `text` wins. Returns the matched class uniqueID plus the remainder (with a single leading space stripped when the class is not `noSpaceAfter`).
---@realm shared
---@param text string Raw input line.
---@return string uniqueID Resolved chat class.
---@return string remainder Text after the prefix is stripped.
function marauth.chat:Parse(text)
    if ( !isstring(text) or text == "" ) then return "ic", "" end

    local lower = string.lower(text)
    for prefix, entry in pairs(self.prefixes) do
        local bMatch = false

        if ( entry.noSpaceAfter ) then
            bMatch = string.sub(lower, 1, #prefix) == prefix

            if ( bMatch and string.find(prefix, "%w$") and string.find(string.sub(lower, #prefix + 1, #prefix + 1), "^%w") ) then
                bMatch = false
            end
        else
            bMatch = string.sub(lower, 1, #prefix + 1) == prefix .. " "
        end

        if ( bMatch ) then
            local remainder = string.sub(text, #prefix + 1)
            if ( !entry.noSpaceAfter ) then
                remainder = string.sub(remainder, 2)
            elseif ( string.sub(remainder, 1, 1) == " " ) then
                remainder = string.sub(remainder, 2)
            end

            return entry.uniqueID, remainder
        end
    end

    return "ic", text
end

--- Expands chat shortcuts using whole-word frontiers so partial matches inside other words are left alone.
---@realm shared
---@param text string Source text.
---@return string text Text with shortcuts expanded.
function marauth.chat:ApplyShortcuts(text)
    for k, v in pairs(SHORTCUTS) do
        text = string.gsub(text, "%f[%w]" .. k .. "%f[%W]", v)
    end

    return text
end

--- Collapses runs of whitespace, fixes leading-space-before-punctuation, and dedupes long runs of `?` / `!` / `.`.
---@realm shared
---@param text string Source text.
---@return string text Normalized text.
function marauth.chat:NormalizeSpacing(text)
    text = string.gsub(text, "%s+", " ")
    text = string.gsub(text, "%s+([,%.%!%?%:%;])", "%1")
    text = string.gsub(text, "([,%:%;])%s*", "%1 ")
    text = string.gsub(text, "%?%?%?+", "?")
    text = string.gsub(text, "!!!+", "!")
    text = string.gsub(text, "%.%.%.%.+", "...")

    return string.Trim(text)
end

--- Uppercases the first letter of every sentence, skipping markdown markers (`*`, `_`, `~`) that may sit before the word.
---@realm shared
---@param text string Source text.
---@return string text Text with sentence starts capitalized.
function marauth.chat:CapitalizeSentences(text)
    text = string.gsub(text, "^([%s%*_~]*)([%l])", function(prefix, ch)
        return prefix .. string.upper(ch)
    end)

    text = string.gsub(text, "([%.%!%?]%s+)([%*_~]*)([%l])", function(punct, markers, ch)
        return punct .. markers .. string.upper(ch)
    end)

    return text
end

--- Restores the standalone pronoun `I` and its common contractions.
---@realm shared
---@param text string Source text.
---@return string text Text with the `I` pronoun restored.
function marauth.chat:FixPronounI(text)
    text = string.gsub(text, "%f[%a]i%f[%A]", "I")
    text = string.gsub(text, "%f[%a]i('?)m%f[%A]", "I%1m")
    text = string.gsub(text, "%f[%a]i('?)ve%f[%A]", "I%1ve")
    text = string.gsub(text, "%f[%a]i('?)d%f[%A]", "I%1d")
    text = string.gsub(text, "%f[%a]i('?)ll%f[%A]", "I%1ll")

    return text
end

--- Lowercases the first letter of the text so an action reads as a continuation of the speaker's name (`Clark Tejada says ...`). Skips markdown markers before the word, and leaves the pronoun `I` (and its contractions) and all-caps words such as acronyms alone.
---@realm shared
---@param text string Source text.
---@return string text Text with the first letter lowercased.
function marauth.chat:LowercaseFirst(text)
    if ( !isstring(text) or text == "" ) then return text end

    return ( string.gsub(text, "^([%s%*_~]*)(%u)([%w']*)", function(prefix, first, rest)
        if ( first == "I" and ( rest == "" or string.sub(rest, 1, 1) == "'" ) ) then return end
        if ( string.find(rest, "^%u") ) then return end

        return prefix .. string.lower(first) .. rest
    end) )
end

--- Wraps every `"quoted"` span (quotes included) in a `<color>` tag so spoken words stand out from the surrounding text, which resumes its own colour afterwards. Unpaired quotes are left alone.
---@realm shared
---@param text string Markup text, as returned by `marauth.chat:Format`.
---@param color table Colour for the quoted spans.
---@return string text Text with quoted spans recoloured.
function marauth.chat:ColorQuotes(text, color)
    if ( !isstring(text) or text == "" ) then return text end

    local open = string.format("<color=%d,%d,%d>", color.r, color.g, color.b)

    return ( string.gsub(text, "\"[^\"]*\"", function(span)
        return open .. span .. "</color>"
    end) )
end

--- Reports the original casing of `text` as `"upper"`, `"lower"`, or `"mixed"`. Used to preserve all-caps input through the pipeline.
---@realm shared
---@param text string Source text.
---@return string casing One of `"upper"`, `"lower"`, or `"mixed"`.
function marauth.chat:DetectCapitalization(text)
    if ( string.upper(text) == text ) then return "upper" end
    if ( string.lower(text) == text ) then return "lower" end

    return "mixed"
end

-- Builds a markdown font name like "marauth.chat.text.bold.italic" given the active style flags. Returns the base font when no styles are set.
local function BuildFontName(baseFont, styles)
    if ( !next(styles) ) then return baseFont end

    local names = {}
    if ( styles.bold ) then names[#names + 1] = "bold" end
    if ( styles.italic ) then names[#names + 1] = "italic" end
    table.sort(names)

    return baseFont .. "." .. table.concat(names, ".")
end

--- Discord-style markdown to `<font=...>` tag conversion. Supports `*italic*`, `**bold**`, `***bold+italic***`. Unmatched markers are passed through as literal text.
---@realm shared
---@param text string Source string.
---@param baseFont? string Font tag to wrap styled spans with. Defaults to `"marauth.chat.text"`.
---@param styles? table Active style flags (recursion only: callers should omit this).
---@return string text Text with markdown converted to `<font=...>` tags.
function marauth.chat:ParseMarkdown(text, baseFont, styles)
    if ( !isstring(text) or text == "" ) then return text end

    baseFont = baseFont or "marauth.chat.text"
    styles   = styles or {}

    local result = ""
    local i = 1

    while ( i <= #text ) do
        local matched = false

        if ( string.sub(text, i, i + 2) == "***" ) then
            local endPos = string.find(text, "***", i + 3, true)
            if ( endPos ) then
                local nextStyles = table.Copy(styles)
                nextStyles.bold, nextStyles.italic = true, true
                result = result .. self:ParseMarkdown(string.sub(text, i + 3, endPos - 1), baseFont, nextStyles)
                i = endPos + 3
                matched = true
            else
                result = result .. "***"
                i = i + 3
                matched = true
            end
        end

        if ( !matched and string.sub(text, i, i + 1) == "**" ) then
            local endPos = string.find(text, "**", i + 2, true)
            if ( endPos ) then
                local nextStyles = table.Copy(styles)
                nextStyles.bold = true
                result = result .. self:ParseMarkdown(string.sub(text, i + 2, endPos - 1), baseFont, nextStyles)
                i = endPos + 2
                matched = true
            else
                result = result .. "**"
                i = i + 2
                matched = true
            end
        end

        if ( !matched and string.sub(text, i, i) == "*" ) then
            local endPos = string.find(text, "*", i + 1, true)
            if ( endPos ) then
                local nextStyles = table.Copy(styles)
                nextStyles.italic = true
                result = result .. self:ParseMarkdown(string.sub(text, i + 1, endPos - 1), baseFont, nextStyles)
                i = endPos + 1
                matched = true
            else
                result = result .. "*"
                i = i + 1
                matched = true
            end
        end

        if ( !matched ) then
            local plain = ""
            while ( i <= #text ) do
                local ch = string.sub(text, i, i)
                if ( ch == "*" or string.sub(text, i, i + 1) == "**" ) then break end

                plain = plain .. ch
                i = i + 1
            end

            if ( plain != "" ) then
                if ( next(styles) ) then
                    result = result .. "<font=" .. BuildFontName(baseFont, styles) .. ">" .. plain .. "</font>"
                else
                    result = result .. plain
                end
            end
        end
    end

    return result
end

-- Insert a trailing period (or `!` if emphasized) before any closing markdown markers so the punctuation gets styled along with the span.
local function InsertPeriodBeforeTrailingMarkers(text, bEmphasized)
    if ( !isstring(text) or text == "" ) then return text end

    local i = #text
    while ( i > 0 ) do
        local ch = string.sub(text, i, i)
        if ( ch != "*" and ch != "_" and ch != "~" ) then break end

        i = i - 1
    end

    local terminal = bEmphasized and "!" or "."
    if ( i == 0 ) then return text .. terminal end

    local lastChar = string.sub(text, i, i)
    if ( LAST_SYMBOLS[lastChar] ) then return text end

    return string.sub(text, 1, i) .. terminal .. string.sub(text, i + 1)
end

--- Ensures the message reads like English. Capitalizes the leading character (unless `bNoFirstCapital`) and appends a terminal `.` or `!` (when `bEmphasized`) if no terminal punctuation is already present.
---@realm shared
---@param text string Source text.
---@param bNoFirstCapital? boolean Skip the leading capitalization step (for `/me` / `/it` action verbs). Defaults to `false`.
---@param bEmphasized? boolean Use `!` instead of `.` for the appended terminal. Defaults to `false`.
---@return string text Grammar-checked text.
function marauth.chat:CheckGrammar(text, bNoFirstCapital, bEmphasized)
    if ( !isstring(text) or text == "" ) then return text end

    text = InsertPeriodBeforeTrailingMarkers(text, bEmphasized)

    if ( !bNoFirstCapital ) then
        text = string.gsub(text, "^([%s%*_~]*)([%l])", function(prefix, ch)
            return prefix .. string.upper(ch)
        end)
    end

    return text
end

--- Runs the full chat-text pipeline. `opts.bNoGrammarCheck` skips capitalization + punctuation; `opts.markdown == false` skips the markdown-to-font-tag pass.
---@realm shared
---@param message string Source message.
---@param opts? table Pipeline flags (`baseFont`, `bNoFirstCapital`, `bEmphasized`, `bNoGrammarCheck`, `markdown`).
---@return string message Rendered message.
function marauth.chat:Format(message, opts)
    if ( !isstring(message) or message == "" ) then return "" end

    opts = opts or {}
    message = string.Trim(message)

    local baseFont       = opts.baseFont or "marauth.chat.text"
    local enableMarkdown = opts.markdown != false
    local capStyle       = self:DetectCapitalization(message)

    message = self:ApplyShortcuts(message)
    message = self:FixPronounI(message)
    message = self:NormalizeSpacing(message)
    message = self:CapitalizeSentences(message)

    if ( !opts.bNoGrammarCheck ) then
        message = self:CheckGrammar(message, opts.bNoFirstCapital == true, opts.bEmphasized == true)
    end

    if ( opts.bNoFirstCapital ) then
        message = self:LowercaseFirst(message)
    end

    if ( enableMarkdown ) then
        message = self:ParseMarkdown(message, baseFont)
    end

    if ( capStyle == "upper" ) then
        message = string.upper(message)
    end

    return message
end

--- Whether a listener out of a class's earshot still overhears a speaker from a second place they hear from, such as a device they are looking through elsewhere on the map. A `GetPlayerHearingOrigin(listener)` listener names that place, and the speaker is measured from it by the class's own distance. Only classes heard by plain distance are overheard this way, so one that picks its own audience keeps it. The server decides who is sent a line; a client asks the same question about its own player when it has to agree with that, and needs a listener of its own on the hook to do so.
---@realm shared
---@param class table Resolved chat class definition.
---@param speaker Player|nil Sender of the message.
---@param listener Player Player who is out of the class's earshot.
---@return boolean bOverheard
function marauth.chat:CanOverhear(class, speaker, listener)
    if ( !class.bRangedHearing or class.bGlobal or !isnumber(class.hearDistance) ) then return false end
    if ( !IsValid(speaker) ) then return false end

    local origin = hook.Run("GetPlayerHearingOrigin", listener)
    if ( !isvector(origin) ) then return false end

    return speaker:EyePos():DistToSqr(origin) <= class.hearDistance * class.hearDistance
end

if ( SERVER ) then
    --- Prints a dispatched chat message to the server console, tinted with the chat class colour. System messages (no speaker) are logged as `Server`; players are logged as `<character name> (<steam name>) [<SteamID64>]`.
    ---@realm server
    ---@param speaker Player|nil Sender of the message, or `nil` for server-authored messages.
    ---@param class table Resolved chat class definition.
    ---@param uniqueID string Chat class identifier.
    ---@param text string Raw text as the speaker typed it.
    function marauth.chat:LogMessage(speaker, class, uniqueID, text)
        local label = "Server"

        if ( IsValid(speaker) and speaker:IsPlayer() ) then
            local character = speaker:GetCharacter()
            local name = character and character:GetName() or speaker:SteamName()

            label = name .. " (" .. speaker:SteamName() .. ") [" .. speaker:SteamID64() .. "]"
        end

        marauth.util:Print(class.color, "[CHAT] [" .. string.upper(uniqueID) .. "] " .. label .. ": " .. text)
    end

    --- Dispatches a chat message. With no `receivers`, walks `player.Iterator()` and includes everyone the class can hear (plus the speaker, when valid) and everyone who overhears it from somewhere else (see `CanOverhear`). Runs the `CanPlayerSendMessage` and `PlayerMessageSend` hooks, where a string returned by `PlayerMessageSend` replaces the text and is sanitised and capped like any inbound line, and applies spam-points.
    ---@realm server
    ---@param speaker Player|nil Sender; `nil` for server-authored system messages (skips CanSay and spam gate).
    ---@param uniqueID string Chat class identifier.
    ---@param text string Raw text from the speaker.
    ---@param data? table Payload table sent alongside the message.
    ---@param receivers? table Explicit recipient list; computed from `CanHear` when absent.
    function marauth.chat:Send(speaker, uniqueID, text, data, receivers)
        local class = self.classes[uniqueID]
        if ( !istable(class) ) then
            marauth.util:PrintError("marauth.chat:Send - Unknown chat class \"" .. tostring(uniqueID) .. "\"")
            return
        end

        if ( !isstring(text) ) then text = "" end
        data = data or {}

        local bValidSpeaker = IsValid(speaker)
        if ( bValidSpeaker ) then
            if ( !class:CanSay(speaker, text, data) ) then return end
            if ( hook.Run("CanPlayerSendMessage", speaker, uniqueID, text, data) == false ) then return end

            if ( class.spamPoints > 0 and !self:SpamCheck(speaker, class.spamPoints) ) then return end
        end

        if ( isfunction(class.BeforeSend) ) then
            class:BeforeSend(speaker, text, data)
        end

        if ( !istable(receivers) ) then
            receivers = {}
            if ( bValidSpeaker ) then receivers[1] = speaker end

            for _, listener in player.Iterator() do
                if ( !marauth.util:IsValidPlayer(listener) ) then continue end
                if ( listener == speaker ) then continue end

                if ( class.bGlobal or class:CanHear(speaker, listener, data) or self:CanOverhear(class, speaker, listener) ) then
                    if ( hook.Run("CanPlayerReceiveMessage", listener, speaker, uniqueID, text, data) == false ) then
                        continue
                    end

                    receivers[#receivers + 1] = listener
                end
            end
        end

        if ( receivers[1] == nil ) then return end

        local rawText = text
        local hookResult = hook.Run("PlayerMessageSend", speaker, uniqueID, rawText, text, receivers, data)
        if ( isstring(hookResult) ) then text = self:SanitizeMessage(hookResult) end

        net.Start("marauth.chat.message")
            net.WriteBool(speaker != nil)
            if ( speaker != nil ) then
                net.WritePlayer(speaker)
            end
            net.WriteString(uniqueID)
            net.WriteString(text)
            net.WriteTable(data)
        net.Send(receivers)

        if ( isfunction(class.PostSay) ) then
            class:PostSay(speaker, text, data)
        end

        self:LogMessage(speaker, class, uniqueID, text)

        hook.Run("PostPlayerSay", speaker, uniqueID, text, data)
    end

    --- Normalises one inbound line into something safe to relay: stripped of the control characters that would otherwise reach every listener's markup renderer, trimmed, and truncated to `MARAUTH_CONFIG_CHAT_MESSAGE_MAX`. Nothing capped the length before, so a client could hand the server a 60 KB line and have it fanned out to the whole server once per listener - the cheapest bandwidth amplifier in the framework. Truncation is deliberate rather than a refusal: a legitimate overlong paste should still say something.
    ---@realm server
    ---@param text string The raw line as it arrived.
    ---@return string message The line as it will be relayed; empty when there is nothing left to say.
    function marauth.chat:SanitizeMessage(text)
        if ( !isstring(text) ) then return "" end

        text = string.gsub(text, "[%z\1-\31\127]", " ")
        text = string.Trim(text)

        local maximum = tonumber(MARAUTH_CONFIG_CHAT_MESSAGE_MAX) or 512
        if ( #text > maximum ) then
            text = string.sub(text, 1, maximum)
        end

        return text
    end

    --- Server-side entrypoint for raw text from a client's chatbox or `PlayerSay` hook. Parses the prefix, branches into command dispatch when the resulting text starts with a command prefix, otherwise calls `Send`. Every line that is not a command is offered to the `GetPlayerChatClass(client, uniqueID, text)` hook first, which may name another class for it to go out on and a payload table to send with it.
    ---@realm server
    ---@param client Player Speaker whose chatbox text is being handled.
    ---@param text string Raw text the client typed.
    function marauth.chat:HandleSay(client, text)
        if ( !marauth.util:IsValidPlayer(client) ) then return end
        if ( !isstring(text) ) then return end

        text = self:SanitizeMessage(text)
        if ( text == "" ) then return end

        local clientTable = client:GetTable()
        local bucket = clientTable.marauth or {}
        if ( bucket.spamMuted and CurTime() < (bucket.spamMutedUntil or 0) ) then
            client:ChatAddText(marauth.language:Pack("chat.muted.timed", math.ceil((bucket.spamMutedUntil or CurTime()) - CurTime())))
            return
        end

        local uniqueID, remainder = self:Parse(text)

        if ( uniqueID == "ic" and marauth.command ) then
            local firstChar = string.sub(remainder, 1, 1)
            for i = 1, #marauth.command.prefixes do
                if ( firstChar == marauth.command.prefixes[i] ) then
                    local name, rawArgs = marauth.command:Parse(remainder)
                    if ( !name ) then
                        client:ChatAddText(marauth.language:Pack("chat.command.unknown", remainder))
                        return
                    end

                    local _, result = marauth.command:Run(client, name, rawArgs)
                    if ( isstring(result) and result != "" ) then
                        marauth.command:PrintResult(client, result)
                    end

                    return
                end
            end
        end

        local override, data = hook.Run("GetPlayerChatClass", client, uniqueID, remainder)
        if ( isstring(override) and self.classes[override] ) then uniqueID = override end

        self:Send(client, uniqueID, remainder, istable(data) and data or nil)
    end

    -- ---------------------------------------------------------------------------
    -- Spam-points
    -- ---------------------------------------------------------------------------

    --- Returns the speaker's current spam-points bucket.
    ---@realm server
    ---@param client Player Player whose spam-points to read.
    ---@return number points Current accumulated spam-points.
    function marauth.chat:GetSpamPoints(client)
        local clientTable = client:GetTable()
        if ( !clientTable.marauth ) then return 0 end

        return clientTable.marauth.spamPoints or 0
    end

    --- Adds `points` to the player's bucket. Returns `false` once the mute threshold is crossed so callers can short-circuit the send.
    ---@realm server
    ---@param client Player Player accumulating spam-points.
    ---@param points number Points to add for this message.
    ---@return boolean bAllowed `false` once the player is muted, `true` otherwise.
    function marauth.chat:SpamCheck(client, points)
        if ( !marauth.util:IsValidPlayer(client) ) then return true end
        if ( client:HasPrivilege(MARAUTH_PRIV_CHAT_BYPASS_SPAM) ) then return true end

        local try = hook.Run("MarauthChatSpamCheck", client, points)
        if ( try and try == true ) then
            return try
        end

        local clientTable = client:GetTable()
        clientTable.marauth = clientTable.marauth or {}

        local bucket = clientTable.marauth
        if ( bucket.spamMuted ) then
            if ( CurTime() >= (bucket.spamMutedUntil or 0) ) then
                bucket.spamMuted = false
                bucket.spamPoints = 0
            else
                return false
            end
        end

        bucket.spamPoints = (bucket.spamPoints or 0) + points

        local warnThreshold = MARAUTH_CONFIG_CHAT_SPAM_WARN
        local muteThreshold = MARAUTH_CONFIG_CHAT_SPAM_MUTE
        local muteDuration  = MARAUTH_CONFIG_CHAT_SPAM_MUTE_DURATION

        if ( bucket.spamPoints >= muteThreshold ) then
            bucket.spamMuted      = true
            bucket.spamMutedUntil = CurTime() + muteDuration
            client:ChatAddText(marauth.language:Pack("chat.spam.muted", muteDuration))
            marauth.util:PrintWarning("[CHAT] " .. tostring(client) .. " muted for spamming")
            return false
        end

        if ( bucket.spamPoints >= warnThreshold ) then
            client:ChatAddText("@chat.spam.warn")
        end

        return true
    end

    local lastDecay = 0
    hook.Add("Think", "marauth.chat.spamDecay", function()
        local decay = MARAUTH_CONFIG_CHAT_SPAM_DECAY
        if ( !isnumber(decay) or decay <= 0 ) then return end
        if ( CurTime() - lastDecay < decay ) then return end

        lastDecay = CurTime()

        for _, client in player.Iterator() do
            if ( !marauth.util:IsValidPlayer(client) ) then continue end

            local clientTable = client:GetTable()
            local bucket = clientTable.marauth
            if ( !istable(bucket) ) then continue end

            if ( bucket.spamPoints and bucket.spamPoints > 0 ) then
                bucket.spamPoints = math.max(0, bucket.spamPoints - 1)
            end

            if ( bucket.spamMuted and CurTime() >= (bucket.spamMutedUntil or 0) ) then
                bucket.spamMuted = false
                bucket.spamPoints = 0
            end
        end
    end)

    -- Drop OOC entries older than 10 minutes once a minute to bound the SteamID64 -> { last, times } table.
    local lastOocSweep = 0
    hook.Add("Think", "marauth.chat.oocSweep", function()
        if ( CurTime() - lastOocSweep < 60 ) then return end

        lastOocSweep = CurTime()

        local cutoff = CurTime() - 600
        for steam64, entry in pairs(marauth.chat.oocTrack) do
            if ( !istable(entry) ) then
                marauth.chat.oocTrack[steam64] = nil
                continue
            end

            if ( (entry.last or 0) < cutoff ) then
                marauth.chat.oocTrack[steam64] = nil
            end
        end
    end)
end
