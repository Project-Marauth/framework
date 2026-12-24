---@class marauth.auris
--- Marauth-side wrapper around the upstream Auris voice transcription addon. All marauth code that wants to react to transcriptions should subscribe via this namespace rather than touching the global `Auris` table directly.
marauth.auris = marauth.auris or {}
marauth.auris.subscribers = marauth.auris.subscribers or {}

local SUBSCRIBER_PREFIX = "Marauth_"

--- Check whether the upstream Auris core is fully booted and ready to dispatch.
---@realm shared
---@return boolean True if Auris is loaded and reports ready, false otherwise.
function marauth.auris:IsReady()
    if ( !istable(Auris) or !isfunction(Auris.IsReady) ) then return false end

    return Auris.IsReady() == true
end

--- Get a copy of the upstream Auris config table.
---@realm shared
---@return table Empty table if Auris is unavailable, otherwise the upstream config copy.
function marauth.auris:GetConfig()
    if ( !istable(Auris) or !isfunction(Auris.GetConfig) ) then return {} end

    return Auris.GetConfig()
end

--- Subscribe a callback to the `Auris_Transcription` dispatch. The callback receives `(client, sid64, text, audio)` where `audio` is a binary string of float32 PCM samples (16kHz mono) or nil for backends that do not expose raw audio. The name is namespaced with a `Marauth_` prefix internally so marauth subscribers do not collide with other addons that subscribe directly through the upstream API.
---@realm shared
---@param name string Subscriber identifier unique within marauth.
---@param callback function Function to invoke for each transcription.
function marauth.auris:Subscribe(name, callback)
    if ( !isstring(name) or name == "" ) then
        marauth.util:PrintError("[AURIS] Subscribe: name must be a non-empty string.")
        return
    end

    if ( !isfunction(callback) ) then
        marauth.util:PrintError("[AURIS] Subscribe: callback must be a function.")
        return
    end

    if ( !istable(Auris) or !isfunction(Auris.Subscribe) ) then
        marauth.util:PrintWarning("[AURIS] Subscribe: Auris core not loaded, ignoring subscription \"" .. name .. "\".")
        return
    end

    Auris.Subscribe(SUBSCRIBER_PREFIX .. name, callback)
    self.subscribers[name] = true
end

--- Unsubscribe a previously registered marauth subscriber.
---@realm shared
---@param name string Subscriber identifier passed to `Subscribe`.
function marauth.auris:Unsubscribe(name)
    if ( !isstring(name) or name == "" ) then return end

    if ( istable(Auris) and isfunction(Auris.Unsubscribe) ) then
        Auris.Unsubscribe(SUBSCRIBER_PREFIX .. name)
    end

    self.subscribers[name] = nil
end

--- Wrap raw PCM voice bytes from `Auris_Transcription` into a WAV container. Thin wrapper around the upstream `Auris.PCMToWAV`. Returns nil when Auris is not loaded so callers can guard once instead of guarding on the global.
---@realm server
---@param pcm string Float32 PCM samples (16kHz mono) from the transcription event.
---@return string|nil Complete WAV file bytes, or nil if Auris is unavailable or pcm is empty.
function marauth.auris:PCMToWAV(pcm)
    if ( !isstring(pcm) or pcm == "" ) then return nil end
    if ( !istable(Auris) or !isfunction(Auris.PCMToWAV) ) then return nil end

    return Auris.PCMToWAV(pcm)
end

--- Unsubscribe every marauth-owned subscriber. Used during addon reload so transcriptions are not dispatched to multiple copies of the same callback after a hot reload.
---@realm shared
function marauth.auris:UnsubscribeAll()
    if ( !istable(Auris) or !isfunction(Auris.Unsubscribe) ) then
        self.subscribers = {}
        return
    end

    for name in pairs(self.subscribers) do
        Auris.Unsubscribe(SUBSCRIBER_PREFIX .. name)
    end

    self.subscribers = {}
end
