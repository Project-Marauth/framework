---@class marauth.character
---@field nameFilters table<string, table> Compiled name filter lists keyed by id, each `{ reason = string, terms = string[] }`. Server only.
marauth.character.nameFilters = marauth.character.nameFilters or {}

-- Punctuation players type in place of a letter to slip a word past the filter, mapped back to that letter. Digits are already refused by the character name rule, so punctuation is all that is left to undo.
local LOOKALIKES = {
    ["@"] = "a",
    ["$"] = "s",
    ["!"] = "i",
    ["|"] = "l",
    ["+"] = "t",
    ["("] = "c",
}

-- Pattern matching any character in `LOOKALIKES`.
local LOOKALIKE_PATTERN = "[@$!|+(]"

-- Reason given when a list or the `CanUseCharacterName` hook refuses a name without saying why.
local DEFAULT_REASON = "@character.name.notallowed"

--- Reads text the way the filter compares it: lowercased, lookalike punctuation turned back into letters, split into words on everything else, and runs of single letters ("f u c k", "f.u.c.k") joined back into one word. Returns the words padded with a space on either side and between each, so a term can be looked for as a whole word by padding it the same way.
---@param text string The text to read.
---@return string spaced The padded words, or an empty string when there are none.
local function readWords(text)
    local lowered = string.gsub(string.lower(text), LOOKALIKE_PATTERN, LOOKALIKES)
    local words = {}
    local letters = {}

    for word in string.gmatch(lowered, "%a+") do
        if ( string.len(word) == 1 ) then
            letters[#letters + 1] = word
        else
            if ( letters[1] ) then
                words[#words + 1] = table.concat(letters)
                letters = {}
            end

            words[#words + 1] = word
        end
    end

    if ( letters[1] ) then
        words[#words + 1] = table.concat(letters)
    end

    if ( !words[1] ) then return "" end

    return " " .. table.concat(words, " ") .. " "
end

--- Cuts every lowercase letter repeated three or more times in a row down to `copies` copies. Done one letter at a time because a Lua pattern cannot repeat a back-reference.
---@param text string Text read by `readWords`, so lowercase letters and spaces only.
---@param copies number How many copies of the letter to keep.
---@return string cut
local function cutStretched(text, copies)
    for byte = string.byte("a"), string.byte("z") do
        local letter = string.char(byte)

        text = string.gsub(text, letter .. letter .. letter .. "+", string.rep(letter, copies))
    end

    return text
end

--- Compiles a list's terms into the plain strings the matcher looks for in a name read by `readWords`. An `anywhere` term is its letters alone, so it is found inside any word; a `words` term is padded with spaces, so it is only found as whole words, and is entered a second time with a trailing `s` to catch the plural. Terms are cut to two copies of any stretched letter, the same as the name's double spelling, so a term such as "kkk" still matches.
---@param definition table The list definition passed to `RegisterNameFilter`.
---@return table terms
local function compileTerms(definition)
    local terms = {}

    if ( istable(definition.anywhere) ) then
        for i = 1, #definition.anywhere do
            local letters = cutStretched(string.gsub(readWords(tostring(definition.anywhere[i])), " ", ""), 2)

            if ( letters != "" ) then
                terms[#terms + 1] = letters
            end
        end
    end

    if ( istable(definition.words) ) then
        for i = 1, #definition.words do
            local spaced = cutStretched(readWords(tostring(definition.words[i])), 2)

            if ( spaced != "" ) then
                terms[#terms + 1] = spaced
                terms[#terms + 1] = string.sub(spaced, 1, -2) .. "s "
            end
        end
    end

    return terms
end

--- Returns the spellings of a read name worth matching: letters stretched three or more times ("fuuuck") cut back to one and to two, so both "fuck" and "nigger" are found under any amount of padding while a doubled letter in a real name ("Bonner") is never touched.
---@param spaced string A name read by `readWords`.
---@return string single
---@return string double
local function readSpellings(spaced)
    return cutStretched(spaced, 1), cutStretched(spaced, 2)
end

--- True when any of a compiled list's terms appears in one of the spellings.
---@param terms table A compiled term list.
---@param single string The single-letter spelling.
---@param double string The double-letter spelling.
---@return boolean bMatched
local function matchesTerms(terms, single, double)
    for i = 1, #terms do
        local term = terms[i]

        if ( string.find(single, term, 1, true) or string.find(double, term, 1, true) ) then
            return true
        end
    end

    return false
end

--- Registers a list of terms character names may not contain, with the sentence, or `@key` phrase reference, a refused player reads. `anywhere` terms are found inside any word, for words with no innocent use inside a longer one ("fuck"); `words` terms, which may be several words long, only match whole words of the name, for words that sit inside real names ("cock" in "Hancock") or names that are only a problem in full ("Gordon Freeman"). Every term is lowercase letters, matched after lookalike punctuation, stretched letters and spaced-out letters are undone. Registering an id that already exists replaces it, which is how a schema swaps a framework list.
---@realm server
---@param id string Unique list id.
---@param definition table `{ reason = string, anywhere? = string[], words? = string[] }`.
function marauth.character:RegisterNameFilter(id, definition)
    if ( !isstring(id) or id == "" or !istable(definition) ) then return end

    self.nameFilters[id] = {
        reason = isstring(definition.reason) and definition.reason or DEFAULT_REASON,
        terms = compileTerms(definition),
    }
end

--- Removes a registered name filter list, so a schema can drop a framework list it does not want. Safe to call for an id that was never registered.
---@realm server
---@param id string The list id.
function marauth.character:RemoveNameFilter(id)
    self.nameFilters[id] = nil
end

--- Checks text against name filter lists without the `CanUseCharacterName` hook, so another name players choose, such as a group name, can share a list without taking on the character rules. With `ids` only those lists are checked, in the order given, and an id that is not registered is skipped; without it every registered list is checked in id order. The first match gives its reason.
---@realm server
---@param text string The text to check.
---@param ids? table Array of list ids.
---@return boolean bAllowed
---@return string|nil reason Why the text was refused, when it was.
function marauth.character:CheckNameFilters(text, ids)
    if ( !isstring(text) ) then return false, DEFAULT_REASON end

    local spaced = readWords(text)
    if ( spaced == "" ) then return true end

    local single, double = readSpellings(spaced)

    if ( istable(ids) ) then
        for i = 1, #ids do
            local list = self.nameFilters[ids[i]]

            if ( list and matchesTerms(list.terms, single, double) ) then
                return false, list.reason
            end
        end

        return true
    end

    for _, list in SortedPairs(self.nameFilters) do
        if ( matchesTerms(list.terms, single, double) ) then
            return false, list.reason
        end
    end

    return true
end

--- Checks a proposed character name against the `CanUseCharacterName(client, name)` hook and then every registered name filter list. The hook refuses by returning false plus an optional reason. Expects the name already trimmed and limited to the character name characters.
---@realm server
---@param name string The proposed name.
---@param client? Player The player asking, passed to the hook.
---@return boolean bAllowed
---@return string|nil reason Why the name was refused, when it was.
function marauth.character:CanUseName(name, client)
    if ( !isstring(name) ) then return false, DEFAULT_REASON end

    local bHookAllowed, hookReason = hook.Run("CanUseCharacterName", client, name)
    if ( bHookAllowed == false ) then
        return false, isstring(hookReason) and hookReason or DEFAULT_REASON
    end

    return self:CheckNameFilters(name)
end
