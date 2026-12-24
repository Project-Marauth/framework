---@class marauth.voices
--- Optional whole-message keyword expansion; the server retains recording selection and queue authority.
marauth.voices.bIndexDirty = true

local FILLER_WORDS = {
    a = true, an = true, the = true, to = true, of = true, ["in"] = true, on = true,
    at = true, ["and"] = true, is = true, are = true, be = true, it = true,
    this = true, that = true, i = true, you = true, we = true,
}

local NEGATIONS = {
    ["not"] = true, no = true, never = true, without = true, negative = true,
    ["don't"] = true, ["can't"] = true, ["won't"] = true, cannot = true,
    ["isn't"] = true, ["aren't"] = true, ["wasn't"] = true, ["didn't"] = true,
}

--- Reads the speaker's persisted slider value in the current realm, rejecting malformed overrides.
---@realm shared
---@param client Player
---@return number sensitivity
function marauth.voices:GetKeywordSensitivity(client)
    if ( !marauth.option ) then return 0 end

    local value

    if ( SERVER ) then
        value = marauth.option:Get(client, "voices.keywordSensitivity", 0)
    else
        value = marauth.option:Get("voices.keywordSensitivity", 0)
    end

    if ( !isnumber(value) or value != value or value == math.huge or value == -math.huge ) then return 0 end

    return math.Clamp(value, 0, 100)
end

--- Builds a compact posting list and distinct word sets once per catalogue revision.
---@realm shared
function marauth.voices:BuildKeywordIndex()
    self.keywordIndex = {}
    self.keywordPrefixes = {}
    for _, group in pairs(self.groups) do
        group.keywords = {}
        group.keywordCount = 0
        group.negations = {}
        local bVerbal = true
        for _, definition in ipairs(group.variants) do
            if ( definition.bNonverbal ) then bVerbal = false end
        end

        if ( !bVerbal ) then continue end

        for _, token in ipairs(self:Tokenize(group.trigger)) do
            local key = token.key
            if ( FILLER_WORDS[key] or group.keywords[key] ) then continue end

            if ( NEGATIONS[key] or string.sub(key, -3) == "n't" ) then group.negations[key] = true end
            group.keywords[key] = true
            group.keywordCount = group.keywordCount + 1
            self.keywordIndex[key] = self.keywordIndex[key] or {}
            self.keywordIndex[key][#self.keywordIndex[key] + 1] = group
        end

        local seenPrefixes = {}
        for key in pairs(group.keywords) do
            if ( group.negations[key] or !string.match(key, "^[a-z]+$") ) then continue end

            for length = 3, #key - 1 do
                local prefix = string.sub(key, 1, length)
                if ( seenPrefixes[prefix] ) then continue end

                seenPrefixes[prefix] = true
                self.keywordPrefixes[prefix] = self.keywordPrefixes[prefix] or {}
                self.keywordPrefixes[prefix][#self.keywordPrefixes[prefix] + 1] = group
            end
        end
    end
end

--- Assigns one keyword without letting two abbreviations count as the same spoken word.
---@realm shared
---@param index number
---@param choices table
---@param owners table
---@param seen table
---@return boolean
local function AssignKeyword(index, choices, owners, seen)
    for _, word in ipairs(choices[index]) do
        if ( seen[word] ) then continue end

        seen[word] = true

        if ( !owners[word] or AssignKeyword(owners[word], choices, owners, seen) ) then
            owners[word] = index
            return true
        end
    end

    return false
end

--- Requires distinct input keywords to resolve to distinct spoken words, including overlapping prefixes.
---@realm shared
---@param group table
---@param keywords table<string, boolean> True means an exact word; false means a partial word.
---@return boolean
local function MatchesDistinctWords(group, keywords)
    local choices = {}
    for key, bExact in pairs(keywords) do
        local words = {}
        for word in pairs(group.keywords) do
            if ( word == key or (!bExact and !group.negations[word] and string.sub(word, 1, #key) == key) ) then
                words[#words + 1] = word
            end
        end

        if ( #words == 0 ) then return false end

        choices[#choices + 1] = words
    end

    local owners = {}

    for index = 1, #choices do
        if ( !AssignKeyword(index, choices, owners, {}) ) then return false end
    end

    return true
end

--- Lists eligible phrase matches, optionally including ambiguous suggestions and single-keyword searches.
---@realm shared
---@param tokens table
---@param allowed table<string, boolean>
---@param sensitivity number
---@param bSuggestions? boolean
---@return table matches
function marauth.voices:FindKeywordMatches(tokens, allowed, sensitivity, bSuggestions)
    local matches = {}
    if ( (!bSuggestions and sensitivity <= 0) or #tokens < (bSuggestions and 1 or 2) or #tokens > 12 or !self.keywordIndex ) then return matches end

    local keywords, count = {}, 0
    local candidates
    local exact = self.index
    for _, token in ipairs(tokens) do
        local key = token.key
        if ( string.sub(key, 1, 1) == "@" or string.sub(key, 1, 1) == "[" ) then return matches end

        exact = exact and exact.children and exact.children[key]
        if ( FILLER_WORDS[key] or keywords[key] != nil ) then continue end

        local postings = self.keywordIndex[key]
        local bExact = false
        for _, group in ipairs(postings or {}) do
            if ( allowed[group.classID] ) then bExact = true break end
        end

        keywords[key] = bExact
        count = count + 1
        postings = bExact and postings or (self.keywordPrefixes and self.keywordPrefixes[key])
        if ( !postings ) then return matches end

        if ( !candidates or #postings < #candidates ) then candidates = postings end
    end

    if ( count < (bSuggestions and 1 or 2) or (!bSuggestions and exact and self:PickGroup(exact, allowed)) ) then return matches end

    for _, group in ipairs(candidates) do
        if ( !allowed[group.classID] ) then continue end

        local bMatches = MatchesDistinctWords(group, keywords)
        for key in pairs(group.negations) do
            if ( !keywords[key] ) then bMatches = false break end
        end

        if ( !bMatches ) then continue end

        local score = count / group.keywordCount
        matches[#matches + 1] = { group = group, score = score }
    end

    table.sort(matches, function(a, b)
        if ( a.score == b.score ) then return a.group.key < b.group.key end

        return a.score > b.score
    end)

    return matches
end

--- Chooses one sufficiently confident result for automatic expansion while leaving ties as ordinary text.
---@realm shared
---@param tokens table
---@param allowed table<string, boolean>
---@param sensitivity number
---@return table|nil group
function marauth.voices:MatchKeywords(tokens, allowed, sensitivity)
    local matches = self:FindKeywordMatches(tokens, allowed, sensitivity)
    if ( !matches[1] ) then return end

    local threshold = 1 - sensitivity * 0.0085
    if ( matches[1].score < threshold or (matches[2] and matches[1].score - matches[2].score < 0.08) ) then return end

    return matches[1].group
end
