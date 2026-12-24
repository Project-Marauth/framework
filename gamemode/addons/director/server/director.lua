---@class marauth.director
--- Server-side director orchestration. Loads cutscene JSON files into the registry on boot, brokers play/stop requests, and persists editor saves. Authority for `bFreeze` and the `inCutscene` sync var lives here.
---@field activeViewers table Maps SteamID64 -> active cutscene id for each viewer currently in a cutscene.
marauth.director = marauth.director or {}
marauth.director.activeViewers = marauth.director.activeViewers or {}

-- Persistence ----------------------------------------------------------------

--- Loads every cutscene JSON file from the director data directory. Discards anything that fails validation; survivors land in the registry.
---@realm server
---@return number loaded How many cutscenes were loaded.
function marauth.director:LoadAll()
    self:Clear()

    local dir = self:GetDirectory()
    marauth.util:EnsureDataDir(dir)

    local files = file.Find(dir .. "*" .. ".json", "DATA")
    if ( !istable(files) ) then return 0 end

    local loaded = 0
    for i = 1, #files do
        local raw = marauth.util:ReadJSON(dir .. files[i])
        if ( !istable(raw) ) then continue end

        local cutscene = self:DeserializeCutscene(raw)
        if ( !istable(cutscene) ) then continue end

        local ok, reason = self:Validate(cutscene)
        if ( !ok ) then
            marauth.util:PrintWarning("[DIRECTOR] Skipping invalid cutscene '" .. tostring(files[i]) .. "': " .. tostring(reason))
            continue
        end

        self:Register(cutscene)
        loaded = loaded + 1
    end

    marauth.util:PrintSuccess("[DIRECTOR] loaded " .. loaded .. " cutscene(s) from " .. dir)

    return loaded
end

--- Writes a cutscene to disk and refreshes the in-memory registry, then fires `OnDirectorCutsceneSaved(cutscene, actor)`.
---@realm server
---@param cutscene table Cutscene to persist.
---@param actor? Player Staff member responsible.
---@return boolean success True if the cutscene validated and was written.
function marauth.director:Save(cutscene, actor)
    if ( !istable(cutscene) or !isstring(cutscene.id) or cutscene.id == "" ) then return false end

    local ok, reason = self:Validate(cutscene)
    if ( !ok ) then
        marauth.util:PrintWarning("[DIRECTOR] Refusing to save invalid cutscene: " .. tostring(reason))
        return false
    end

    self:SortTracks(cutscene)
    self:ComputeDuration(cutscene)

    local serialised = self:SerializeCutscene(cutscene)
    local path = self:GetCutscenePath(cutscene.id)
    if ( !marauth.util:WriteJSON(path, serialised) ) then return false end

    self:Register(cutscene)

    hook.Run("OnDirectorCutsceneSaved", cutscene, actor)

    return true
end

--- Removes a cutscene from disk and the registry, then fires `OnDirectorCutsceneDeleted(id, actor)`.
---@realm server
---@param id string Cutscene id to delete.
---@param actor? Player Staff member responsible.
---@return boolean success Always true once handled.
function marauth.director:Delete(id, actor)
    if ( !isstring(id) or id == "" ) then return false end

    local path = self:GetCutscenePath(id)
    if ( file.Exists(path, "DATA") ) then
        file.Delete(path)
    end

    self.cutscenes[id] = nil

    hook.Run("OnDirectorCutsceneDeleted", id, actor)

    return true
end

-- Playback orchestration -----------------------------------------------------

local function resolveTargets(target)
    if ( target == nil ) then
        return player.GetAll()
    end

    if ( marauth.util:IsValidPlayer(target) and IsValid(target) ) then
        return { target }
    end

    if ( istable(target) ) then
        local out = {}
        for i = 1, #target do
            local entry = target[i]
            if ( marauth.util:IsValidPlayer(entry) and IsValid(entry) ) then
                out[#out + 1] = entry
            end
        end

        return out
    end

    return {}
end

local CUTSCENE_TIMER = "director.cutscene"

--- Begins playback of `id` for the given target(s). `target` may be nil (broadcast), a Player, or a table of Players. Sets `inCutscene` sync var and freezes if the cutscene's `bFreeze` flag is on. Schedules a per-viewer auto-stop timer for the cutscene's duration so state is always cleaned up even if the client never sends a skip request. Fires `OnDirectorCutscenePlayed(id, targets, actor)`.
---@realm server
---@param target Player|table|nil Recipients: nil broadcasts to all, a Player, or a table of Players.
---@param id string Cutscene id to play.
---@param actor? Player Staff member who started it, when one did.
---@return boolean success True if the cutscene exists and at least one valid target was resolved.
function marauth.director:Play(target, id, actor)
    local cutscene = self:Get(id)
    if ( !istable(cutscene) ) then
        marauth.util:PrintWarning("[DIRECTOR] Director:Play - unknown cutscene '" .. tostring(id) .. "'")
        return false
    end

    local targets = resolveTargets(target)
    if ( #targets == 0 ) then return false end

    local duration = cutscene.duration or 0

    for i = 1, #targets do
        local viewer = targets[i]
        self.activeViewers[viewer:SteamID64()] = id
        viewer:SetSyncVar("inCutscene", true)

        if ( cutscene.bFreeze ) then
            viewer:Freeze(true)
        end

        if ( duration > 0 ) then
            viewer:CreateTimer(CUTSCENE_TIMER, duration, 1, function(timerOwner)
                marauth.director:Stop(timerOwner)
            end)
        end
    end

    local packed = sfs.encode(self:SerializeCutscene(cutscene))
    local bCompressed = #packed > 60000

    if ( bCompressed ) then
        packed = util.Compress(packed)
    end

    net.Start("marauth.director.cutscene.start")
        net.WriteBool(bCompressed)
        net.WriteUInt(#packed, 16)
        net.WriteData(packed, #packed)
    net.Send(targets)

    hook.Run("OnDirectorCutscenePlayed", id, targets, actor)

    return true
end

--- Stops playback for the given target(s). Clears `inCutscene` sync var, unfreezes movement, cancels the auto-stop timer, and tells the client(s) to end their local playback.
---@realm server
---@param target Player|table|nil Recipients: nil broadcasts to all, a Player, or a table of Players.
function marauth.director:Stop(target)
    local targets = resolveTargets(target)
    if ( #targets == 0 ) then return end

    for i = 1, #targets do
        local viewer = targets[i]
        self.activeViewers[viewer:SteamID64()] = nil
        viewer:SetSyncVar("inCutscene", false)
        viewer:Freeze(false)
        viewer:RemoveTimer(CUTSCENE_TIMER)
    end

    net.Start("marauth.director.cutscene.stop")
    net.Send(targets)
end

--- Clears server-side state for a disconnected player. Called by the addon's PlayerDisconnected hook.
---@realm server
---@param client Player The disconnecting player.
function marauth.director:HandleDisconnect(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    self.activeViewers[client:SteamID64()] = nil
end

--- Returns the active cutscene id for a given client, or nil.
---@realm server
---@param client Player The player to query.
---@return string|nil id Active cutscene id, or nil if the player is not in a cutscene.
function marauth.director:GetActiveFor(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return nil end

    return self.activeViewers[client:SteamID64()]
end
