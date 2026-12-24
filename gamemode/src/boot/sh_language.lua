---@class marauth.language
--- Phrase registry that follows the game's `gmod_language` setting. Code asks for a phrase by key and gets it in the player's language, falling back to English and then to the key itself. Text that travels from the server is sent as a packed `@key` string and resolved on the client, so every player reads it in their own language.
---@field stored table<string, table<string, string>> Phrases keyed by language code, then phrase key.
---@field names table<string, string> Native display name of each known language, keyed by code.
---@field engine table<string, string> Engine `language.Add` tokens fed from phrases, keyed by token, valued by phrase key.
---@field generation number Bumped every time the active language changes, so cached text can tell it is stale.
marauth.language = marauth.language or {}
marauth.language.stored = marauth.language.stored or {}
marauth.language.engine = marauth.language.engine or {}
marauth.language.generation = marauth.language.generation or 0

--- The language every phrase is written in first, and the fallback for any phrase a translation lacks.
MARAUTH_LANGUAGE_DEFAULT = "en"

--- Separates a packed phrase key from its arguments. A unit separator never appears in typed text.
MARAUTH_LANGUAGE_SEPARATOR = "\31"

local PHRASE_PREFIX = "@"
local PLURAL_SUFFIX = "#"
local POLL_INTERVAL = 2

marauth.language.names = {
    ["bg"] = "Български",
    ["cs"] = "Čeština",
    ["da"] = "Dansk",
    ["de"] = "Deutsch",
    ["el"] = "Ελληνικά",
    ["en"] = "English",
    ["es-es"] = "Español",
    ["fi"] = "Suomi",
    ["fr"] = "Français",
    ["hu"] = "Magyar",
    ["it"] = "Italiano",
    ["ja"] = "日本語",
    ["ko"] = "한국어",
    ["nl"] = "Nederlands",
    ["no"] = "Norsk",
    ["pl"] = "Polski",
    ["pt-br"] = "Português (Brasil)",
    ["pt-pt"] = "Português",
    ["ru"] = "Русский",
    ["sv-se"] = "Svenska",
    ["tr"] = "Türkçe",
    ["uk"] = "Українська",
    ["zh-cn"] = "简体中文",
    ["zh-tw"] = "繁體中文",
}

marauth.language.files = marauth.language.files or {}

--- Turns a language code into the form the registry keys by: lower case with dashes, as the folders under `resource/localization/` are named.
---@realm shared
---@param code string Language code such as `"es-ES"` or `"pt_BR"`.
---@return string normalized The normalized code, or the default language for an empty value.
function marauth.language:Normalize(code)
    if ( !isstring(code) or code == "" ) then return MARAUTH_LANGUAGE_DEFAULT end

    return string.lower(string.gsub(string.Trim(code), "_", "-"))
end

--- Adds phrases to a language. Call it from a language file once per file; later calls merge into what is there, so an addon or a schema can add its own phrases or replace framework ones.
---@realm shared
---@param code string Language code, as `gmod_language` names it (`"de"`, `"es-es"`, `"zh-cn"`).
---@param phrases table<string, string> Phrase text keyed by phrase key.
function marauth.language:Register(code, phrases)
    if ( !istable(phrases) ) then
        marauth.util:PrintError("marauth.language:Register - phrases must be a table.")
        return
    end

    code = self:Normalize(code)

    local existing = self.stored[code]
    if ( !existing ) then
        existing = {}
        self.stored[code] = existing
    end

    for key, text in pairs(phrases) do
        if ( isstring(key) and isstring(text) ) then
            existing[key] = text
        end
    end

    if ( CLIENT ) then
        self:RefreshEngine()
    end
end

--- Guards the top of a language file: true when this realm needs the language now (English, or the active language), false otherwise. The calling file is remembered either way, so switching to its language later runs it then. This keeps every client from building the phrase tables of languages it is not reading.
---@realm shared
---@param code string The language the calling file registers.
---@return boolean bWanted
function marauth.language:Wants(code)
    code = self:Normalize(code)

    local source = debug.getinfo(2, "S").source
    local path = string.gsub(string.gsub(source, "^@", ""), "^gamemodes/", "")

    local files = self.files[code]
    if ( !files ) then
        files = {}
        self.files[code] = files
    end

    files[path] = true

    return code == MARAUTH_LANGUAGE_DEFAULT or code == self:GetCode()
end

--- Reads the language a language file registers from its path: the folder name in `languages/<code>/<part>.lua`, or the file name in `languages/<code>.lua`. Returns nil for any other path, or when the name is not a known language code.
---@realm shared
---@param path string LUA-relative path of the file.
---@return string|nil code The normalized language code.
function marauth.language:GetFileCode(path)
    if ( !isstring(path) or !string.find(path, "/languages/", 1, true) ) then return nil end

    local code = string.match(path, "/languages/([%w%-_]+)/[^/]+%.lua$") or string.match(path, "/languages/([%w%-_]+)%.lua$")
    if ( !code ) then return nil end

    code = self:Normalize(code)
    if ( !self.names[code] ) then return nil end

    return code
end

--- Decides before a language file is read whether this realm can leave it alone: true for a file of a language that is neither English nor the active one, which `Wants` would turn away on its first line anyway. The path is remembered just as `Wants` remembers it, so switching to that language later runs the file then. Skipping here saves reading and compiling the file, and the language folders hold more than half of all the Lua a client is sent.
---@realm shared
---@param path string LUA-relative path about to be included.
---@return boolean bSkip
function marauth.language:SkipsFile(path)
    local code = self:GetFileCode(path)
    if ( !code or code == MARAUTH_LANGUAGE_DEFAULT or code == self:GetCode() ) then return false end

    local files = self.files[code]
    if ( !files ) then
        files = {}
        self.files[code] = files
    end

    files[path] = true

    return true
end

--- Runs every language file remembered for a language that was skipped when it loaded.
---@realm shared
---@param code string Language code.
function marauth.language:LoadFiles(code)
    local files = self.files[self:Normalize(code)]
    if ( !files ) then return end

    for path in SortedPairs(files) do
        include(path)
    end
end

--- The language phrases resolve in: the client's `gmod_language`, or the server's own on the server.
---@realm shared
---@return string code The normalized language code.
function marauth.language:GetCode()
    if ( CLIENT and self.active ) then return self.active end

    return self:ReadCode()
end

--- Reads `gmod_language` directly. The client keeps the result in `active` and refreshes it in `:Check`, so `:GetCode` costs nothing per call.
---@realm shared
---@return string code The normalized language code.
function marauth.language:ReadCode()
    local convar = GetConVar("gmod_language")
    if ( !convar ) then return MARAUTH_LANGUAGE_DEFAULT end

    return self:Normalize(convar:GetString())
end

--- The native name of a language, for a language picker or a report.
---@realm shared
---@param code? string Language code; defaults to the active one.
---@return string name The native name, or the code when it is not a known language.
function marauth.language:GetName(code)
    code = self:Normalize(code or self:GetCode())

    return self.names[code] or code
end

--- Whether a phrase key exists in English, the language every key must have.
---@realm shared
---@param key string Phrase key.
---@return boolean bExists
function marauth.language:Exists(key)
    local english = self.stored[MARAUTH_LANGUAGE_DEFAULT]

    return english != nil and english[key] != nil
end

--- Whether a value is a phrase reference: a string that starts with `@`.
---@realm shared
---@param text any The value to test.
---@return boolean bPhrase
function marauth.language:IsPhrase(text)
    return isstring(text) and string.sub(text, 1, 1) == PHRASE_PREFIX
end

--- Looks a key up in one language, then in the language its code is a region of, then in English.
---@realm shared
---@param code string Normalized language code.
---@param key string Phrase key.
---@return string|nil text The phrase, or nil when no language has it.
local function lookUp(self, code, key)
    local phrases = self.stored[code]
    local text = phrases and phrases[key]
    if ( text ) then return text end

    local base = string.match(code, "^(%a+)%-")
    phrases = base and self.stored[base]
    text = phrases and phrases[key]
    if ( text ) then return text end

    phrases = self.stored[MARAUTH_LANGUAGE_DEFAULT]

    return phrases and phrases[key]
end

--- Fills `{1}`, `{2}` and so on in a phrase with its arguments. Arguments that are phrase references or engine `#tokens` are resolved first, so an item or entity name can travel as its own key.
---@realm shared
---@param text string Phrase text.
---@param code string Language the arguments resolve in.
---@param arguments table Positional arguments.
---@return string text
local function fill(self, text, code, arguments)
    if ( arguments.n == 0 ) then return text end

    return (string.gsub(text, "{(%d+)}", function(index)
        local value = arguments[tonumber(index)]
        if ( value == nil ) then return nil end

        if ( isstring(value) ) then
            return self:TranslateFor(code, value)
        end

        return tostring(value)
    end))
end

--- A phrase in a given language with its placeholders filled.
---@realm shared
---@param code string Language code.
---@param key string Phrase key.
---@param ... any Values for `{1}`, `{2}` and so on.
---@return string text The phrase, or the key itself when no language has it.
function marauth.language:GetFor(code, key, ...)
    code = self:Normalize(code)

    local text = lookUp(self, code, key)
    if ( !text ) then
        self:ReportMissing(key)
        text = key
    end

    return fill(self, text, code, { n = select("#", ...), ... })
end

--- A phrase in the active language with its placeholders filled. This is the call to use wherever text is shown.
---@realm shared
---@param key string Phrase key.
---@param ... any Values for `{1}`, `{2}` and so on.
---@return string text The phrase, or the key itself when no language has it.
function marauth.language:Get(key, ...)
    return self:GetFor(self:GetCode(), key, ...)
end

local SLAVIC_ONE_FEW_MANY = { ["ru"] = true, ["uk"] = true }
local WEST_SLAVIC_FEW = { ["pl"] = "many", ["cs"] = "other", ["sk"] = "other" }
local NO_PLURAL = { ["ja"] = true, ["ko"] = true, ["zh-cn"] = true, ["zh-tw"] = true, ["vi"] = true, ["th"] = true }
local ZERO_IS_ONE = { ["fr"] = true, ["pt-br"] = true }

--- The plural form a count takes in a language: `one`, `few`, `many` or `other`, after the common CLDR rules.
---@realm shared
---@param code string Normalized language code.
---@param count number The count.
---@return string form
function marauth.language:GetPluralForm(code, count)
    count = math.abs(math.floor(tonumber(count) or 0))

    if ( NO_PLURAL[code] ) then return "other" end

    local lastDigit = count % 10
    local lastTwo = count % 100
    local bFew = lastDigit >= 2 and lastDigit <= 4 and ( lastTwo < 12 or lastTwo > 14 )

    if ( SLAVIC_ONE_FEW_MANY[code] ) then
        if ( lastDigit == 1 and lastTwo != 11 ) then return "one" end
        if ( bFew ) then return "few" end

        return "many"
    end

    local otherForm = WEST_SLAVIC_FEW[code]
    if ( otherForm ) then
        if ( count == 1 ) then return "one" end
        if ( bFew and ( code == "pl" or count <= 4 ) ) then return "few" end

        return otherForm
    end

    if ( count == 1 or ( count == 0 and ZERO_IS_ONE[code] ) ) then return "one" end

    return "other"
end

--- A counted phrase in a given language. The key names a family of phrases, `<key>.one`, `<key>.few`, `<key>.many` and `<key>.other`; the count picks one by the language's plural rule, falling back to `<key>.other`, and fills `{1}`. Further arguments fill `{2}` and on. English needs only `.one` and `.other`.
---@realm shared
---@param code string Language code.
---@param key string Phrase family key.
---@param count number The count, also passed as `{1}`.
---@param ... any Values for `{2}`, `{3}` and so on.
---@return string text
function marauth.language:GetPluralFor(code, key, count, ...)
    code = self:Normalize(code)

    local form = self:GetPluralForm(code, count)
    local candidate = key .. "." .. form

    if ( !lookUp(self, code, candidate) ) then
        candidate = key .. ".other"
    end

    return self:GetFor(code, candidate, count, ...)
end

--- A counted phrase in the active language; see `:GetPluralFor`.
---@realm shared
---@param key string Phrase family key.
---@param count number The count, also passed as `{1}`.
---@param ... any Values for `{2}`, `{3}` and so on.
---@return string text
function marauth.language:GetPlural(key, count, ...)
    return self:GetPluralFor(self:GetCode(), key, count, ...)
end

--- Packs a counted phrase for a client the way `:Pack` does, so the client picks the plural form by its own language's rule.
---@realm shared
---@param key string Phrase family key.
---@param count number The count, also passed as `{1}`.
---@param ... any Values for `{2}`, `{3}` and so on.
---@return string packed
function marauth.language:PackPlural(key, count, ...)
    return self:Pack(key .. PLURAL_SUFFIX, count, ...)
end

--- Packs a phrase key and its arguments into one `@key` string that can travel to a client through any text path (notifications, chat, net strings) and be resolved there with `:Translate`. Arguments are sent as text; an argument may itself be a bare `@key`, but not a packed phrase with arguments of its own.
---@realm shared
---@param key string Phrase key.
---@param ... any Values for `{1}`, `{2}` and so on.
---@return string packed
function marauth.language:Pack(key, ...)
    local count = select("#", ...)
    if ( count == 0 ) then return PHRASE_PREFIX .. key end

    local parts = { PHRASE_PREFIX .. key }
    for i = 1, count do
        parts[i + 1] = string.gsub(tostring(select(i, ...)), MARAUTH_LANGUAGE_SEPARATOR, "")
    end

    return table.concat(parts, MARAUTH_LANGUAGE_SEPARATOR)
end

--- Resolves a value that may be a phrase reference in a given language. On the client an engine `#token` the game knows resolves too (in the game's language, whatever `code` says). Plain text, non-strings and `@` text that names no known phrase (a player who typed a leading `@`) come back unchanged, so a field can hold either a typed name or an `@key`.
---@realm shared
---@param code string Language code.
---@param text any The value to resolve.
---@return any resolved
function marauth.language:TranslateFor(code, text)
    if ( CLIENT and isstring(text) and string.sub(text, 1, 1) == "#" ) then
        local token = string.sub(text, 2)
        local phrase = language.GetPhrase(token)
        if ( phrase != token ) then return phrase end

        return text
    end

    if ( !self:IsPhrase(text) ) then return text end

    local parts = string.Explode(MARAUTH_LANGUAGE_SEPARATOR, string.sub(text, 2), false)
    local key = parts[1]
    if ( key == "" ) then return text end

    code = self:Normalize(code)

    if ( string.EndsWith(key, PLURAL_SUFFIX) ) then
        local stem = string.sub(key, 1, -2)
        if ( !lookUp(self, code, stem .. ".other") ) then return text end

        return self:GetPluralFor(code, stem, tonumber(parts[2]) or 0, unpack(parts, 3, #parts))
    end

    if ( !lookUp(self, code, key) ) then return text end

    return self:GetFor(code, key, unpack(parts, 2, #parts))
end

--- Resolves every phrase reference in a list of values in the active language and returns the list, for argument lists such as `chat.AddText`'s where text and colours mix.
---@realm shared
---@param ... any Values to resolve.
---@return any ... The resolved values, in order.
function marauth.language:TranslateAll(...)
    local values = { n = select("#", ...), ... }
    local code = self:GetCode()

    for i = 1, values.n do
        values[i] = self:TranslateFor(code, values[i])
    end

    return unpack(values, 1, values.n)
end

--- Resolves a value that may be a phrase reference in the active language. Use it wherever a registered field (a name, a description, a category) or a server message is shown.
---@realm shared
---@param text any The value to resolve.
---@return any resolved
function marauth.language:Translate(text)
    return self:TranslateFor(self:GetCode(), text)
end

marauth.language.reported = marauth.language.reported or {}

--- Prints a key that no language has, once per key, while `developer` is on.
---@realm shared
---@param key string Phrase key.
function marauth.language:ReportMissing(key)
    if ( self.reported[key] ) then return end

    self.reported[key] = true

    local developer = GetConVar("developer")
    if ( !developer or developer:GetInt() < 1 ) then return end

    marauth.util:PrintWarning("Missing phrase \"" .. tostring(key) .. "\".")
end

--- Lists the keys a language lacks compared with English.
---@realm shared
---@param code string Language code.
---@return table<number, string> missing Sorted missing keys.
function marauth.language:GetMissing(code)
    code = self:Normalize(code)

    local english = self.stored[MARAUTH_LANGUAGE_DEFAULT] or {}
    local phrases = self.stored[code] or {}
    local missing = {}

    for key in pairs(english) do
        if ( !phrases[key] ) then
            missing[#missing + 1] = key
        end
    end

    table.sort(missing)

    return missing
end

if ( CLIENT ) then
    --- Feeds an engine localisation token from a phrase, so text the engine resolves by token (tool names, spawn menu labels, `#token` strings) follows the active language too.
    ---@realm client
    ---@param token string Engine token, as given to `language.Add`.
    ---@param key string Phrase key.
    function marauth.language:AddEngine(token, key)
        self.engine[token] = key
        language.Add(token, self:Get(key))
    end

    --- Writes every engine token again in the active language.
    ---@realm client
    function marauth.language:RefreshEngine()
        for token, key in pairs(self.engine) do
            language.Add(token, self:Get(key))
        end
    end

    --- Runs when the active language changes: bumps the generation, refreshes engine tokens and tells the rest of the gamemode through `OnLanguageChanged(code, previous)`.
    ---@realm client
    ---@param code string The new language code.
    ---@param previous string The language before.
    function marauth.language:OnChanged(code, previous)
        if ( !self.stored[code] ) then
            self:LoadFiles(code)
        end

        self.generation = self.generation + 1
        self:RefreshEngine()

        hook.Run("OnLanguageChanged", code, previous)
    end

    --- Compares the active language with the one last seen and runs `:OnChanged` when they differ. The engine does not report every change of its own settings to Lua, so this also runs on a slow timer.
    ---@realm client
    function marauth.language:Check()
        local code = self:ReadCode()
        local previous = self.active
        self.active = code

        if ( previous and previous != code ) then
            self:OnChanged(code, previous)
        end
    end

    marauth.language.active = marauth.language.active or marauth.language:ReadCode()

    cvars.AddChangeCallback("gmod_language", function()
        marauth.language:Check()
    end, "marauth.language")

    timer.Create("marauth.language.check", POLL_INTERVAL, 0, function()
        marauth.language:Check()
    end)

    concommand.Add("marauth_language_report", function()
        local codes = table.GetKeys(marauth.language.stored)
        table.sort(codes)

        local english = table.Count(marauth.language.stored[MARAUTH_LANGUAGE_DEFAULT] or {})
        marauth.util:Print("Active language: " .. marauth.language:GetCode() .. " (" .. marauth.language:GetName() .. "), " .. english .. " English phrases.")

        for i = 1, #codes do
            local code = codes[i]
            local missing = #marauth.language:GetMissing(code)
            marauth.util:Print(string.format("  %-6s %-20s %d missing", code, marauth.language:GetName(code), missing))
        end
    end, nil, "Lists every registered language and how many phrases each lacks compared with English.")
end
