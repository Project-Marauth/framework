--- Server-side sound spot registry. Owns the authoritative `marauth.sound.spots` table and is the only place that mutates it. Callers register through `:Register`/`:Unregister`/`:Clear`; network deltas to the connected clients are emitted automatically. Late joiners get a full snapshot in `PlayerInitialSpawn`. Triggered spots (specs with `bTriggered = true`) stay silent until something calls `:Play(id)` / `:Stop(id)` / `:Toggle(id)`. The active state is tracked in `marauth.sound.activations` so late-joining clients adopt the current state via `:Sync`.
marauth.sound.activations = marauth.sound.activations or {}

--- Registers a sound spot. See sh_sound.lua for the spec shape. Returns the canonical id (which the caller can pass to `:Unregister`) or nil if the spec was rejected.
---@realm server
---@param spec table
---@return string|nil
function marauth.sound:Register(spec)
    local normalized = self:Normalize(spec)
    if ( !normalized ) then
        marauth.util:PrintWarning("[sound] Rejected invalid spec: " .. tostring(spec and spec.path or "<nil>"))
        return nil
    end

    self.spots[normalized.id] = normalized

    net.Start("marauth.sound.delta")
        net.WriteUInt(MARAUTH_SOUND_OP_ADD, 8)
        net.WriteType(normalized)
    net.Broadcast()

    return normalized.id
end

--- Removes a single spot by id.
---@realm server
---@param id string
---@return boolean Whether anything was removed.
function marauth.sound:Unregister(id)
    if ( !isstring(id) ) then return false end
    if ( !self.spots[id] ) then return false end

    self.spots[id]       = nil
    self.activations[id] = nil

    net.Start("marauth.sound.delta")
        net.WriteUInt(MARAUTH_SOUND_OP_REMOVE, 8)
        net.WriteType(id)
    net.Broadcast()

    return true
end

--- Removes every spot whose `source` tag matches. Pass nil to clear the entire registry.
---@realm server
---@param sourceTag string|nil
---@return number Number of spots removed.
function marauth.sound:Clear(sourceTag)
    local removed = 0

    if ( sourceTag == nil ) then
        for id in pairs(self.spots) do
            self.spots[id]       = nil
            self.activations[id] = nil
            removed = removed + 1
        end
    else
        if ( !isstring(sourceTag) ) then return 0 end

        for id, spec in pairs(self.spots) do
            if ( spec.source == sourceTag ) then
                self.spots[id]       = nil
                self.activations[id] = nil
                removed = removed + 1
            end
        end
    end

    if ( removed > 0 ) then
        net.Start("marauth.sound.delta")
            net.WriteUInt(MARAUTH_SOUND_OP_CLEAR, 8)
            net.WriteType(sourceTag)
        net.Broadcast()
    end

    return removed
end

-- ---------------------------------------------------------------------------
-- Triggered spots
-- ---------------------------------------------------------------------------

local function broadcastTrigger(id, bActive)
    local payload = {
        id      = id,
        bActive = bActive,
    }

    net.Start("marauth.sound.delta")
        net.WriteUInt(MARAUTH_SOUND_OP_TRIGGER, 8)
        net.WriteType(payload)
    net.Broadcast()
end

--- Activates a triggered spot: the client opens the channel and starts playback. No-op if `id` isn't registered, isn't `bTriggered`, or is already active.
---@realm server
---@param id string
---@return boolean True when a state change was broadcast.
function marauth.sound:Play(id)
    local spec = self.spots[id]
    if ( !istable(spec) or !spec.bTriggered ) then return false end

    self.activations[id] = true
    broadcastTrigger(id, true)

    return true
end

--- Deactivates a triggered spot: the client stops the channel.
---@realm server
---@param id string
---@return boolean True when a state change was broadcast.
function marauth.sound:Stop(id)
    local spec = self.spots[id]
    if ( !istable(spec) or !spec.bTriggered ) then return false end

    self.activations[id] = nil
    broadcastTrigger(id, false)

    return true
end

--- Flips the active state of a triggered spot.
---@realm server
---@param id string
---@return boolean True when a state change was broadcast.
function marauth.sound:Toggle(id)
    if ( self.activations[id] ) then
        return self:Stop(id)
    end

    return self:Play(id)
end

--- Plays a sound once on the given clients, as if heard in their own head. Use it for alarms, radio chirps and other cues that have no place in the world; positional or looping sounds belong in a spot.
---@realm server
---@param targets Player|Player[]|nil The receivers; nil sends to everyone.
---@param soundPath string A sound script name or a file path relative to `sound/`, played through `sound.PlayFile`.
---@param volume number|nil From 0 to 1; defaults to 0.6.
---@param pitch number|nil From 1 to 255; defaults to 100.
function marauth.sound:PlayFor(targets, soundPath, volume, pitch)
    if ( !isstring(soundPath) or soundPath == "" ) then return end

    net.Start("marauth.sound.emit")
        net.WriteString(soundPath)
        net.WriteBool(volume != nil)
        if ( volume != nil ) then
            net.WriteFloat(volume)
        end
        net.WriteBool(pitch != nil)
        if ( pitch != nil ) then
            net.WriteFloat(pitch)
        end

    if ( targets ) then
        net.Send(targets)
    else
        net.Broadcast()
    end
end

--- Registers a sound script. Stores it in the shared registry, registers it with the engine via `sound.Add`, and broadcasts to every connected client so they do the same. See https://wiki.facepunch.com/gmod/Structures/SoundData for the data shape.
---@realm server
---@param data table SoundData (`name`, `sound`, plus optional channel/volume/level/pitch).
---@return string|nil The registered name, or nil if the spec was rejected.
function marauth.sound:RegisterScript(data)
    local name = self:StoreScript(data)
    if ( !name ) then
        marauth.util:PrintWarning("[sound] Rejected invalid script: " .. tostring(data and data.name or "<nil>"))
        return nil
    end

    net.Start("marauth.sound.delta")
        net.WriteUInt(MARAUTH_SOUND_OP_SCRIPT, 8)
        net.WriteType(self.scripts[name])
    net.Broadcast()

    return name
end

--- Sends the full registry (spots, scripts, activations) to one client. Broadcasts when `target` is nil.
---@realm server
---@param target Player|nil
function marauth.sound:Sync(target)
    local activations = {}
    for id, bActive in pairs(self.activations) do
        if ( bActive ) then
            activations[id] = true
        end
    end

    local payload = {
        spots       = self:GetAll(),
        scripts     = self:GetAllScripts(),
        activations = activations,
    }

    local packed = sfs.encode(payload)
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.sound.sync")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)

    if ( target ) then
        net.Send(target)
    else
        net.Broadcast()
    end
end

net.Receive("marauth.sound.requestSync", function(len, client)
    if ( !IsValid(client) ) then return end

    marauth.sound:Sync(client)
end)
