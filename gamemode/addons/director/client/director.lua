---@class marauth.director
--- Client-side cutscene playback state. Holds at most one active cutscene at a time. Hooks read from here to drive the camera, overlays, fade, and HUD-hide behaviour.
marauth.director = marauth.director or {}
marauth.director.playback = marauth.director.playback or nil

--- Returns the active cutscene table, or nil.
---@realm client
---@return table|nil cutscene The active cutscene, or nil when none is playing.
function marauth.director:GetActive()
    local pb = self.playback
    return pb and pb.cutscene or nil
end

--- True when a cutscene is currently being played for the local viewer.
---@realm client
---@return boolean bActive Whether a cutscene is playing.
function marauth.director:IsActive()
    return self.playback != nil
end

--- Returns the elapsed time within the active cutscene.
---@realm client
---@return number elapsed Seconds since playback began.
function marauth.director:GetElapsed()
    local pb = self.playback
    if ( !pb ) then return 0 end

    return CurTime() - pb.startTime
end

--- Begins client-side playback of a cutscene. Triggered by the `director.cutscene.start` net handler.
---@realm client
---@param cutscene table A live (deserialised) cutscene.
function marauth.director:Play(cutscene)
    if ( !istable(cutscene) ) then return end

    local now = CurTime()
    self.playback = {
        cutscene  = cutscene,
        startTime = now,
        prevTime  = 0,
        soundChannels = {},
    }

    hook.Run("DirectorCutsceneStarted", cutscene)
end

--- Stops the active cutscene.
---@realm client
---@param bSkipped boolean True when the viewer cancelled, false when the cutscene ran out.
function marauth.director:Stop(bSkipped)
    local pb = self.playback
    if ( !pb ) then return end

    for _, snd in ipairs(pb.soundChannels) do
        if ( snd and snd.Stop ) then
            snd:Stop()
        end
    end

    self.playback = nil
    hook.Run("DirectorCutsceneEnded", pb.cutscene, bSkipped == true)
end

--- Asks the server to end the cutscene early.
---@realm client
function marauth.director:RequestSkip()
    if ( !self:IsActive() ) then return end

    local cutscene = self:GetActive()
    if ( !cutscene or cutscene.skippable == false ) then return end

    net.Start("marauth.director.cutscene.skip")
    net.SendToServer()
end

-- Frame advance --------------------------------------------------------------

--- Advances the cutscene by one frame: ends if past duration, fires sounds. Called from the addon's Think hook.
---@realm client
function marauth.director:Tick()
    local pb = self.playback
    if ( !pb ) then return end

    local elapsed = CurTime() - pb.startTime
    local cutscene = pb.cutscene

    if ( elapsed >= ( cutscene.duration or 0 ) ) then
        self:Stop(false)
        return
    end

    local triggered = self:CollectSoundsBetween(cutscene, pb.prevTime, elapsed)
    for i = 1, #triggered do
        local entry = triggered[i]
        if ( isstring(entry.path) and entry.path != "" ) then
            local volume = entry.volume or 1
            surface.PlaySound(entry.path)

            if ( entry.bLooped ) then
                local snd = CreateSound(marauth.client, entry.path)
                snd:PlayEx(volume, 100)
                pb.soundChannels[#pb.soundChannels + 1] = snd
            end
        end
    end

    pb.prevTime = elapsed
end
