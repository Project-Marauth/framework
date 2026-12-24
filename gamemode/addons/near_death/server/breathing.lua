--- Picks breathing or moaning from the highest-priority eligible voice pack, with longer pauses for moans.
---@realm server
---@param client Player
---@return table|nil
---@return number|nil pause Seconds of silence after the recording.
function marauth.nearDeath:PickBreathing(client)
    local voices = marauth.voices
    if ( !voices or !voices.stored ) then return end

    local recordings = {}
    local priority = -math.huge
    local allowed = {}

    for id, class in pairs(voices.classes) do
        if ( voices:CanUse(client, id) ) then allowed[id] = class.priority end
    end

    for _, definition in pairs(voices.stored) do
        local classPriority = allowed[definition.classID]
        if ( classPriority == nil or !definition.bNonverbal ) then continue end

        local bBreathing = string.find(string.GetFileFromFilename(definition.sound), "breathing", 1, true) != nil
        if ( !bBreathing and definition.text != "[Moans]" ) then continue end
        if ( classPriority < priority ) then continue end

        if ( classPriority > priority ) then
            recordings = {}
            priority = classPriority
        end

        recordings[#recordings + 1] = definition
    end

    if ( #recordings > 0 ) then
        local definition = recordings[math.random(#recordings)]
        return definition, definition.text == "[Moans]" and math.Rand(8, 16) or 0
    end
end

--- Releases one character's ambient channel and legacy repetition timer.
---@realm server
---@param client Player
function marauth.nearDeath:StopBreathing(client)
    client:RemoveTimer("nearDeath.breathing")
    local entry = self.breathing and self.breathing[client]
    if ( entry and entry.sound ) then entry.sound:Stop() end
    if ( self.breathing ) then self.breathing[client] = nil end
    local medical = self.downed[client:SteamID64()]
    if ( medical and medical.breathingSound ) then medical.breathingSound:Stop() end

    if ( medical ) then
        medical.breathingSound = nil
        medical.nextBreathing = nil
    end
end

--- Stops every owned channel before reloading the addon.
---@realm server
function marauth.nearDeath:ResetBreathing()
    for _, entry in pairs(self.breathing or {}) do
        if ( entry.sound ) then entry.sound:Stop() end
    end

    self.breathing = {}
    self.nextBreathingScan = nil
    for _, client in player.Iterator() do self:StopBreathing(client) end
end

--- Plays quiet positional breathing or occasional moans on a living medical or unconscious body.
---@realm server
---@param client Player
function marauth.nearDeath:UpdateBreathing(client)
    self.breathing = self.breathing or {}
    local body = marauth.ragdoll:GetBody(client)
    local character = client:GetCharacter()
    if ( !client:Alive() or !character or (!self:IsDown(client) and !self:IsUnconscious(client)) or !IsValid(body) ) then
        self:StopBreathing(client)
        return
    end

    local entry = self.breathing[client]
    if ( entry and (entry.body != body or entry.character != character or (entry.definition and !marauth.voices:CanUse(client, entry.definition.classID))) ) then
        self:StopBreathing(client)
        entry = nil
    end

    if ( !entry ) then
        entry = { body = body, character = character, nextSound = CurTime() + 2 }
        self.breathing[client] = entry
    end

    if ( CurTime() < entry.nextSound ) then return end

    if ( entry.sound ) then entry.sound:Stop() end
    entry.sound = nil
    entry.nextSound = CurTime() + 2
    if ( client:IsSpeaking() ) then return end

    local definition, pause = self:PickBreathing(client)
    if ( !definition ) then return end

    local patch = CreateSound(body, definition.sound)
    if ( !patch ) then return end

    patch:SetSoundLevel(55)
    patch:PlayEx(definition.text == "[Moans]" and 0.65 or 0.5, 100)
    entry.sound = patch
    entry.definition = definition
    entry.nextSound = CurTime() + definition.duration + pause
end

marauth.nearDeath:ResetBreathing()
