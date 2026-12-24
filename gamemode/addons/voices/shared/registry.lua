local DEFAULT_CATEGORY = "General"

---@class marauth.voices
--- Shared catalogue and phrase index; schemas register recordings without owning playback code.
---@field stored table<string, table> Recordings keyed by stable identifier.
---@field classes table<string, table> Voice packs and their character eligibility predicates.
---@field groups table<string, table> Equivalent triggers grouped into recording variants.
marauth.voices.stored = marauth.voices.stored or {}
marauth.voices.classes = marauth.voices.classes or {}
marauth.voices.revision = marauth.voices.revision or 0
marauth.voices.mountRules = marauth.voices.mountRules or {}
marauth.voices.chatClasses = {
    ic = true,
    whisper = true,
    yell = true,
    radio = true,
}

--- The category as players read it: a trailing separator an ungrouped chapter leaves behind is dropped, and the default category is translated.
---@realm shared
---@param category string|nil
---@return string
function marauth.voices:GetCategoryName(category)
    category = string.gsub(category or "", "%s*/%s*$", "")
    if ( category == DEFAULT_CATEGORY ) then return marauth.language:Get("voices.category.general") end

    return category
end

--- Includes schema chat routes that explicitly opt into recorded voice lines.
---@realm shared
---@param chatClass string
---@return boolean
function marauth.voices:IsChatClassSupported(chatClass)
    if ( self.chatClasses[chatClass] ) then return true end

    local class = marauth.chat and marauth.chat.GetClass and marauth.chat:GetClass(chatClass)

    return class != nil and class.bVoiceLines == true
end

--- Identifies radio-style routes whose audio should not attenuate with distance.
---@realm shared
---@param chatClass string
---@return boolean
function marauth.voices:IsGlobalChatClass(chatClass)
    if ( chatClass == "radio" ) then return true end

    local class = marauth.chat and marauth.chat.GetClass and marauth.chat:GetClass(chatClass)

    return class != nil and class.bVoiceLines == true and class.bVoiceLinesGlobal == true
end

--- Tokenizes phrases while retaining original byte spans; bracketed captions and exact recording aliases are indivisible.
---@realm shared
---@param text string
---@return table tokens
function marauth.voices:Tokenize(text)
    local tokens = {}
    if ( !isstring(text) ) then return tokens end

    local cursor = 1

    while ( cursor <= #text ) do
        local char = string.sub(text, cursor, cursor)
        local first, last

        if ( char == "[" ) then
            first, last = string.find(text, "%b[]", cursor)
            if ( first != cursor ) then first = nil end
        elseif ( char == "@" ) then
            first, last = string.find(text, "@[%w_]+%]?", cursor)
            if ( first != cursor ) then first = nil end
        elseif ( string.find(char, "[%w_]") ) then
            first, last = string.find(text, "[%w_]+", cursor)
            local apostrophe = string.match(string.sub(text, last + 1), "^'") or string.match(string.sub(text, last + 1), "^’")
            if ( apostrophe ) then
                local wordStart, wordEnd = string.find(text, "[%w_]+", last + #apostrophe + 1)
                if ( wordStart == last + #apostrophe + 1 ) then last = wordEnd end
            end
        end

        if ( first ) then
            local key = string.lower(string.sub(text, first, last))
            key = string.gsub(key, "’", "'")
            key = string.gsub(key, "%s+", " ")
            tokens[#tokens + 1] = { key = key, first = first, last = last }
            cursor = last + 1
        else
            cursor = cursor + 1
        end
    end

    return tokens
end

--- Returns a punctuation-insensitive trigger key.
---@realm shared
---@param text string
---@return string
function marauth.voices:Normalize(text)
    local keys = {}
    for _, token in ipairs(self:Tokenize(text)) do
        keys[#keys + 1] = token.key
    end

    return table.concat(keys, " ")
end

--- Registers a voice class; eligibility is evaluated at use time so schema classes may load later.
---@realm shared
---@param id string
---@param data table Name, optional priority, and CanUse(client) predicate.
---@return boolean
function marauth.voices:DefineClass(id, data)
    if ( !isstring(id) or id == "" or !istable(data) or !isfunction(data.CanUse) ) then return false end

    self.classes[id] = {
        id = id,
        name = data.name or id,
        priority = tonumber(data.priority) or 0,
        CanUse = data.CanUse,
    }
    self.revision = self.revision + 1
    self.bIndexDirty = true

    return true
end

--- Registers one recording with its canonical text, local sound path, measured seconds, classID, category, and optional trigger aliases.
---@realm shared
---@param uniqueID string
---@param data table
---@return boolean
function marauth.voices:Register(uniqueID, data)
    if ( !isstring(uniqueID) or uniqueID == "" or !istable(data) ) then return false end
    if ( !isstring(data.classID) or !isstring(data.text) or data.text == "" ) then return false end
    if ( !isstring(data.sound) or !string.match(data.sound, "^[%w_/%-%.%] ]+$") or string.find(data.sound, "..", 1, true) ) then return false end
    if ( !isnumber(data.duration) or data.duration <= 0 or data.duration > 300 or data.duration != data.duration ) then return false end

    local definition = table.Copy(data)
    definition.id = uniqueID
    definition.category = data.category or DEFAULT_CATEGORY
    definition.alias = "@" .. string.gsub(string.StripExtension(string.GetFileFromFilename(data.sound)), " ", "_")
    definition.trigger = data.trigger or data.text
    definition.bNonverbal = data.bNonverbal == true

    if ( definition.bNonverbal and string.sub(definition.trigger, 1, 1) != "[" ) then
        definition.trigger = "[" .. definition.trigger .. "]"
    end

    self.stored[uniqueID] = definition
    self.revision = self.revision + 1
    self.bIndexDirty = true

    return true
end

--- Removes a pack's recordings before a catalogue reload, including entries deleted since the last registration.
---@realm shared
---@param classID string
function marauth.voices:ClearClass(classID)
    if ( isfunction(self.ResetPlayback) ) then self:ResetPlayback() end

    for id, definition in pairs(self.stored) do
        if ( definition.classID == classID ) then self.stored[id] = nil end
    end

    self.revision = self.revision + 1
    self.bIndexDirty = true
end

--- Declares that every recording whose sound path starts with `prefix` ships only with the game mounted as `game` (an `IsMounted` folder such as `"episodic"`), so players without that game cannot hear it. A recording can also name its game directly with `mount` when registered.
---@realm shared
---@param prefix string Sound path prefix, relative to `sound/`.
---@param game string Mount folder passed to `IsMounted`.
function marauth.voices:RequireMount(prefix, game)
    if ( !isstring(prefix) or prefix == "" or !isstring(game) or game == "" ) then return end

    self.mountRules[string.lower(prefix)] = game
end

--- Returns the game a recording needs mounted to be heard, or nil when it ships with every install.
---@realm shared
---@param definition table
---@return string|nil game
function marauth.voices:GetRequiredMount(definition)
    if ( isstring(definition.mount) ) then return definition.mount end

    local path = string.lower(definition.sound)
    for prefix, game in pairs(self.mountRules) do
        if ( string.sub(path, 1, #prefix) == prefix ) then return game end
    end
end

--- Picks one recording from a phrase's variants, preferring those every player can hear and only falling back to recordings that need an extra game mounted when the phrase has nothing else.
---@realm shared
---@param variants table
---@param bPreview? boolean Pick the first eligible variant instead of a random one.
---@return table definition
function marauth.voices:PickVariant(variants, bPreview)
    local universal = {}
    for _, definition in ipairs(variants) do
        if ( !self:GetRequiredMount(definition) ) then universal[#universal + 1] = definition end
    end

    local pool = #universal > 0 and universal or variants

    return pool[bPreview and 1 or math.random(#pool)]
end

--- Checks a pack's predicate without letting a faulty schema callback break chat.
---@realm shared
---@param client Player
---@param classID string
---@return boolean
function marauth.voices:CanUse(client, classID)
    local class = self.classes[classID]
    if ( !class or !IsValid(client) or !client:GetCharacter() ) then return false end

    local bOk, bAllowed = pcall(class.CanUse, client)

    return bOk and bAllowed == true
end

--- Inserts one trigger into the longest-match index.
---@realm shared
---@param trigger string
---@param group table
function marauth.voices:IndexTrigger(trigger, group)
    local tokens = self:Tokenize(trigger)
    if ( #tokens == 0 ) then return end

    local node = self.index
    for _, token in ipairs(tokens) do
        node.children = node.children or {}
        node.children[token.key] = node.children[token.key] or {}
        node = node.children[token.key]
    end

    node.groups = node.groups or {}
    node.groups[group.key] = group
end

--- Rebuilds deterministic phrase groups, aliases, and keyword postings once after registrations change.
---@realm shared
function marauth.voices:BuildIndex()
    if ( !self.bIndexDirty and self.index ) then return end

    self.index = {}
    self.groups = {}

    for id, definition in SortedPairs(self.stored) do
        if ( !isstring(definition.trigger) or !isstring(definition.alias) or !self.classes[definition.classID] ) then continue end

        local key = definition.classID .. ":" .. self:Normalize(definition.trigger)
        local group = self.groups[key]
        if ( !group ) then
            group = {
                key = key,
                classID = definition.classID,
                text = definition.text,
                trigger = definition.trigger,
                category = definition.category,
                variants = {},
            }
            self.groups[key] = group
        end

        group.variants[#group.variants + 1] = definition
        self:IndexTrigger(definition.trigger, group)
        self:IndexTrigger(definition.alias, { key = id, classID = definition.classID, variants = { definition } })

        for _, alias in ipairs(definition.triggers or {}) do
            self:IndexTrigger(alias, { key = id .. ":" .. alias, classID = definition.classID, variants = { definition } })
        end
    end

    self:BuildKeywordIndex()
    self.bIndexDirty = false
end

--- Selects a terminal match by class priority and stable identifier.
---@realm shared
---@param node table
---@param allowed table<string, boolean>
---@return table|nil
function marauth.voices:PickGroup(node, allowed)
    local selected
    local priority = -math.huge

    for key, group in pairs(node.groups or {}) do
        local class = self.classes[group.classID]
        if ( !allowed[group.classID] or !class ) then continue end
        if ( class.priority < priority ) then continue end
        if ( class.priority == priority and selected and key >= selected.key ) then continue end

        selected = group
        priority = class.priority
    end

    return selected
end

--- Resolves the original input once into canonical text and selected recordings, preserving unmatched spans.
---@realm shared
---@param client Player
---@param text string
---@param chatClass string
---@param bPreview? boolean Select stable representative recordings without consuming randomness.
---@return table|nil utterance
---@return string|nil reason
function marauth.voices:Parse(client, text, chatClass, bPreview)
    if ( !self:IsChatClassSupported(chatClass) or !isstring(text) or #text > 2048 ) then return end

    self:BuildIndex()

    local allowed = {}
    for id in pairs(self.classes) do allowed[id] = self:CanUse(client, id) end

    local tokens = self:Tokenize(text)
    local keywordMatch = self:MatchKeywords(tokens, allowed, self:GetKeywordSensitivity(client))
    if ( keywordMatch ) then
        local definition = self:PickVariant(keywordMatch.variants, bPreview)
        return { text = definition.text, clips = { definition }, duration = definition.duration + self.gap }
    end

    local output, clips = {}, {}
    local cursor, copiedThrough, duration = 1, 0, 0

    while ( cursor <= #tokens ) do
        local node = self.index
        local matched, lastToken

        for index = cursor, #tokens do
            node = node.children and node.children[tokens[index].key]
            if ( !node ) then break end

            local group = self:PickGroup(node, allowed)
            if ( group ) then
                matched = group
                lastToken = index
            end
        end

        if ( !matched ) then
            cursor = cursor + 1
            continue
        end

        if ( #clips >= self.maxClips ) then return nil, marauth.language:Pack("voices.error.clips", self.maxClips) end

        local definition = self:PickVariant(matched.variants, bPreview)
        local last = tokens[lastToken].last
        local replacement = definition.text
        local punctuation = string.match(string.sub(text, last + 1), "^[%.%!%?]+")
        if ( punctuation and string.find(string.sub(definition.text, -1), "[%.%!%?]") ) then
            last = last + #punctuation
        end

        if ( string.find(string.sub(text, last + 1, last + 1), "[,;:]") ) then
            replacement = string.gsub(replacement, "[%.%!%?]+$", "")
        end

        output[#output + 1] = string.sub(text, copiedThrough + 1, tokens[cursor].first - 1)
        output[#output + 1] = replacement
        clips[#clips + 1] = definition
        duration = duration + definition.duration + self.gap
        copiedThrough = last
        cursor = lastToken + 1
    end

    if ( #clips == 0 ) then return end

    output[#output + 1] = string.sub(text, copiedThrough + 1)

    return { text = table.concat(output), clips = clips, duration = duration }
end
