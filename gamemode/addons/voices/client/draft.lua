--- Resolves a chat draft with the current keyword preference and character eligibility, without playing or sending anything.
---@realm client
---@param client Player
---@param text string
---@return table|nil
function marauth.voices:GetDraftPreview(client, text)
    if ( !isstring(text) or text == "" ) then return end

    local cleaned = string.gsub(text, "[%z\1-\31\127]", " ")
    text = string.Trim(cleaned)
    text = string.sub(text, 1, tonumber(MARAUTH_CONFIG_CHAT_MESSAGE_MAX) or 512)
    local chatClass, remainder = marauth.chat:Parse(text)
    if ( chatClass == "ic" and marauth.command ) then
        for _, prefix in ipairs(marauth.command.prefixes) do
            if ( string.StartWith(remainder, prefix) ) then return end
        end
    end

    return self:Parse(client, remainder, chatClass, true)
end

--- Inserts an eligible exact recording into the current chat route without sending it.
local function CompleteSuggestion(result, definition)
    if ( !marauth.voices:CanUse(LocalPlayer(), definition.classID) ) then return end

    local box = marauth.ui.chatbox
    if ( !IsValid(box) or !IsValid(box.entry) ) then return end

    local text = result.prefix .. definition.alias
    box.entry:SetText(text)
    box.entry:SetCaretPos(#text)
    box.entry:RequestFocus()
    marauth.chatbox:UpdatePreview(text)
end

--- Lists every usable recording matching the draft, including ambiguous alternatives and variants.
---@realm client
---@param client Player
---@param text string
---@return table|nil
function marauth.voices:GetDraftSuggestions(client, text)
    if ( !isstring(text) ) then return end

    text = string.gsub(text, "[%z\1-\31\127]", " ")
    text = string.sub(text, 1, tonumber(MARAUTH_CONFIG_CHAT_MESSAGE_MAX) or 512)
    local chatClass, remainder = marauth.chat:Parse(text)
    if ( !self:IsChatClassSupported(chatClass) ) then return end
    if ( string.Trim(remainder) == "" ) then return end

    if ( chatClass == "ic" and marauth.command ) then
        for _, prefix in ipairs(marauth.command.prefixes) do
            if ( string.StartWith(remainder, prefix) ) then return end
        end
    end

    self:BuildIndex()
    local allowed, eligible = {}, {}
    for id in SortedPairs(self.classes) do
        allowed[id] = self:CanUse(client, id)
        if ( allowed[id] ) then eligible[#eligible + 1] = id end
    end

    local key = text .. "\n" .. self.revision .. "\n" .. table.concat(eligible, ",")
    if ( self.draftSuggestionsCache and self.draftSuggestionsCache.key == key ) then return self.draftSuggestionsCache.result end

    local prefix = string.sub(text, 1, #text - #remainder)
    local search = remainder
    local aliasStart = string.find(remainder, "@[^%s]*$")
    if ( aliasStart and (aliasStart == 1 or string.match(string.sub(remainder, aliasStart - 1, aliasStart - 1), "%s")) ) then
        prefix = prefix .. string.sub(remainder, 1, aliasStart - 1)
        search = string.sub(remainder, aliasStart)
    elseif ( string.match(remainder, "%s$") ) then
        prefix = text
        search = "@"
    else
        local nextPhrase = string.match(remainder, ".*@[%w_%]%-]+%s+()")
        if ( nextPhrase ) then
            prefix = prefix .. string.sub(remainder, 1, nextPhrase - 1)
            search = string.sub(remainder, nextPhrase)
        end
    end

    local matches = {}
    local aliasPrefix = string.StartWith(search, "@") and string.lower(string.sub(search, 2)) or nil
    if ( aliasPrefix ) then
        for _, group in SortedPairs(self.groups) do
            if ( allowed[group.classID] ) then matches[#matches + 1] = { group = group } end
        end
    else
        matches = self:FindKeywordMatches(self:Tokenize(search), allowed, 100, true)
    end

    local recordings, seen = {}, {}
    for _, match in ipairs(matches) do
        for _, definition in ipairs(match.group.variants) do
            local bMatches = !aliasPrefix
                or string.find(string.lower(string.sub(definition.alias, 2)), aliasPrefix, 1, true) != nil
                or string.find(string.lower(definition.category or ""), aliasPrefix, 1, true) != nil

            if ( !seen[definition.id] and bMatches ) then
                recordings[#recordings + 1] = definition
                seen[definition.id] = true
            end
        end
    end

    if ( #recordings == 0 and remainder != "" and !aliasPrefix ) then
        local parsed = self:Parse(client, search, chatClass, true)
        for _, definition in ipairs(parsed and parsed.clips or {}) do
            if ( !seen[definition.id] ) then
                recordings[#recordings + 1] = definition
                seen[definition.id] = true
            end
        end
    end

    local result = #recordings > 0 and { recordings = recordings, prefix = prefix } or nil
    if ( result ) then
        result.suggestions = recordings
        result.provider = "voices"
        result.label = marauth.language:Get("voices.suggestion.label")
        result.rowClass = "marauth.chatbox.voice.row"
        result.Complete = CompleteSuggestion
    end

    self.draftSuggestionsCache = { key = key, result = result }

    return result
end

--- Releases legacy panels and hides voice suggestions when chat closes or reloads.
---@realm client
function marauth.voices:ClearDraftPreview()
    if ( IsValid(self.draftPanel) ) then
        if ( isfunction(self.draftPanel.RestoreHistory) ) then self.draftPanel:RestoreHistory() end
        self.draftPanel:Remove()
    end

    self.draftPanel = nil
    local preview = marauth.ui.chatboxPreview
    if ( IsValid(preview) and preview.result and preview.result.provider == "voices" ) then preview:SetVisible(false) end
    self.lastDraftSuggestions = nil
    self.lastDraftText = nil
end

--- Refreshes eligibility while the shared preview is open.
---@realm client
function marauth.voices:UpdateDraftPreview()
    if ( RealTime() < (self.nextDraftUpdate or 0) ) then return end

    self.nextDraftUpdate = RealTime() + 0.15
    local box = marauth.ui.chatbox
    if ( !IsValid(box) or !box:GetActive() or !IsValid(box.entry) ) then
        self:ClearDraftPreview()
        return
    end

    local text = box.entry:GetValue()
    local result = self:GetDraftSuggestions(LocalPlayer(), text)
    if ( result == self.lastDraftSuggestions and text == self.lastDraftText ) then return end

    self.lastDraftSuggestions = result
    self.lastDraftText = text
    marauth.chatbox:UpdatePreview(text)
end
