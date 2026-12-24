--- Shared pose registry, placement math, placement validation and held-pose resolution.
---@realm shared

local POSING = marauth.posing
local VECTOR_UP = Vector(0, 0, 1)
local STUDIO_LOOPING = 1
local CORE_MINS = Vector(-5, -5, -3)
local CORE_MAXS = Vector(5, 5, 3)
local PASSAGE_MINS = Vector(-MARAUTH_POSING_PASSAGE_HALF_WIDTH, -MARAUTH_POSING_PASSAGE_HALF_WIDTH, 2 - MARAUTH_POSING_CORE_HEIGHT)
local PASSAGE_MAXS = Vector(MARAUTH_POSING_PASSAGE_HALF_WIDTH, MARAUTH_POSING_PASSAGE_HALF_WIDTH, 12)

POSING.loopCache = POSING.loopCache or {}
POSING.sources = POSING.sources or {}
POSING.sourceSequences = {}

--- Registers a pose category. Each category becomes one chat command whose optional number picks a variant by registration order, so `/animsit 4` always names the same pose regardless of the player's model. A `bHidden` category gets no command and no action wheel slice; it is held only by the system that registered it, through `:Hold`.
---@realm shared
---@param id string Category id, also the default command name.
---@param data table `name`, `description`, optional `command`, `aliases` and `bHidden`.
---@return table category
function POSING:RegisterCategory(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("marauth.posing:RegisterCategory - Invalid category id")
        return
    end

    data = istable(data) and data or {}

    local category = self.categories[id] or {}
    category.id = id
    category.name = data.name or id
    category.description = data.description or ""
    category.command = data.command or id
    category.aliases = data.aliases
    category.bHidden = data.bHidden == true
    category.variants = {}

    self.categories[id] = category

    if ( !category.bHidden ) then
        self:AddCommand(category)
    end

    return category
end

--- Registers the chat command that opens a category's placement preview.
---@realm shared
---@param category table
function POSING:AddCommand(category)
    marauth.command:Add(category.command, {
        displayName = category.name,
        description = category.description,
        aliases = category.aliases,
        category = "@actionwheel.category.animations",
        bAllowConsole = false,
        arguments = {
            { name = "animation", type = MARAUTH_TYPE.number, optional = true },
        },
        OnRun = function(def, caller, index)
            return POSING:RequestPreview(caller, category.id, index)
        end,
    })
end

--- Appends a variant to a category. A variant either carries its own sequence fields or lists `candidates`, each a full set of sequence fields; the first candidate whose sequence exists on the player's model is the one used, which is how one index serves models whose sequence sets differ.
---
--- Candidate fields: `sequence` (held sequence), optional `entry` and `exit` sequences, optional `look` (how far the head turns in first person, in degrees: `yaw` the centre relative to the pose, positive to the left, `side` to either side of it, `up`, and `down`, which is negative when the gaze has to stay above level, as when lying down; each falls back to its `MARAUTH_POSING_LOOK_*` default), `seat` (local point that rests on the support), `eye` (local eye position while held), `probes` (each a local point that must be reachable from the hips, or a `{ from, to }` pair of local points for a limb segment such as knee to foot, so shins may hang past an edge the hips sit behind), optional `classes` (set of animation classes the candidate is limited to, for models that share a sequence name but not its proportions), optional `bReturnToStart` (stand back up where the player stood before posing, for poses held on furniture they should not end up standing on).
---@realm shared
---@param categoryID string Category registered with `:RegisterCategory`.
---@param variant table Variant definition with `name` plus candidate fields or `candidates`.
---@return number|nil index The variant's 1-based index within its category.
function POSING:Register(categoryID, variant)
    local category = self.categories[categoryID]
    if ( !category ) then
        marauth.util:PrintError("marauth.posing:Register - Unknown category \"" .. tostring(categoryID) .. "\"")
        return
    end

    if ( !istable(variant) ) then return end

    variant.candidates = variant.candidates or { variant }
    for i = 1, #variant.candidates do
        local candidate = variant.candidates[i]
        candidate.seat = candidate.seat or vector_origin
        candidate.eye = candidate.eye or Vector(0, 0, 64)
        candidate.probes = candidate.probes or {}
    end

    category.variants[#category.variants + 1] = variant
    variant.index = #category.variants
    variant.category = categoryID

    return variant.index
end

--- Returns a registered category.
---@realm shared
---@param id string
---@return table|nil
function POSING:GetCategory(id)
    return self.categories[id]
end

--- Resolves a category variant against an entity's model.
---@realm shared
---@param entity Entity Player or model entity whose sequences are looked up.
---@param categoryID string
---@param index? number 1-based variant index; defaults to 1.
---@return table|nil variant
---@return table|nil candidate The first candidate the model supports.
---@return string|nil error Reason the pose cannot be used.
function POSING:Resolve(entity, categoryID, index)
    local category = self.categories[categoryID]
    if ( !category ) then return nil, nil, "@posing.reason.missing" end

    index = math.floor(tonumber(index) or 1)
    local variant = category.variants[index]
    if ( !variant ) then
        return nil, nil, marauth.language:Pack("posing.reason.range", #category.variants)
    end

    if ( !IsValid(entity) ) then return nil, nil, "@posing.reason.unavailable" end

    local class = marauth.animation:GetModelClass(entity:GetModel())
    for i = 1, #variant.candidates do
        local candidate = variant.candidates[i]
        if ( candidate.classes and !candidate.classes[class] ) then continue end

        if ( entity:LookupSequence(candidate.sequence) != -1 ) then
            return variant, candidate
        end
    end

    local source = self.sources[class]
    if ( source ) then
        local sourceClass = marauth.animation:GetModelClass(source)
        for i = 1, #variant.candidates do
            local candidate = variant.candidates[i]
            if ( candidate.classes and !candidate.classes[sourceClass] ) then continue end

            if ( self:LookupPoseSequence(entity, source, candidate.sequence) != -1 ) then
                return variant, candidate, nil, source
            end
        end
    end

    return nil, nil, "@posing.reason.model"
end

--- Lends an animation class the poses of another model. A class whose own models hold none of a candidate's sequences plays them through the source instead: every realm times the pose on the source model, the player's body holds an idle, and each client lays the source's bones onto that body. For skeletons that share the ValveBiped rig but ship without sitting or lying sequences, such as Civil Protection.
---@realm shared
---@param class string Animation class that borrows.
---@param model string Model whose sequences are borrowed.
function POSING:SetSourceModel(class, model)
    if ( !isstring(class) or class == "" or !isstring(model) or model == "" ) then return end

    self.sources[string.lower(class)] = model
end

--- Returns the source model a candidate is borrowed from on an entity, or nil when the entity's own model has the candidate's sequence.
---@realm shared
---@param entity Entity
---@param candidate table
---@return string|nil source
function POSING:GetPoseSource(entity, candidate)
    if ( entity:LookupSequence(candidate.sequence) != -1 ) then return nil end

    local source = self.sources[marauth.animation:GetModelClass(entity:GetModel())]
    if ( source and self:LookupPoseSequence(entity, source, candidate.sequence) != -1 ) then
        return source
    end
end

--- Returns the sequence table of a source model, read once from a model entity and kept: `byName` (lowercased name -> index), `durations` and `loops` (index -> seconds and whether it loops). The client reads it from the puppet that is sampled for bones; the server from an entity that is never spawned and is removed straight after.
---@realm shared
---@param model string
---@return table|nil sequences
function POSING:GetSourceSequences(model)
    local cached = self.sourceSequences[model]
    if ( cached != nil ) then return cached or nil end

    local entity

    if ( CLIENT ) then
        entity = self:GetPuppet(model)
    else
        util.PrecacheModel(model)
        entity = ents.Create("prop_dynamic")
        if ( IsValid(entity) ) then
            entity:SetModel(model)
        end
    end

    if ( !IsValid(entity) ) then
        self.sourceSequences[model] = false
        marauth.util:PrintWarning("Posing: source model '" .. model .. "' could not be loaded.")
        return nil
    end

    local sequences = { byName = {}, durations = {}, loops = {} }
    for index = 0, entity:GetSequenceCount() - 1 do
        local name = entity:GetSequenceName(index)
        if ( isstring(name) and name != "" ) then
            local info = entity:GetSequenceInfo(index)
            sequences.byName[string.lower(name)] = index
            sequences.durations[index] = entity:SequenceDuration(index)
            sequences.loops[index] = istable(info) and bit.band(info.flags or 0, STUDIO_LOOPING) != 0 or false
        end
    end

    if ( SERVER ) then
        entity:Remove()
    end

    self.sourceSequences[model] = sequences

    return sequences
end

--- Looks a sequence up on the model a pose plays on: the entity's own, or a source model's.
---@realm shared
---@param entity Entity
---@param source string|nil Source model, or nil for the entity's own.
---@param name string|nil
---@return number sequence -1 when missing.
function POSING:LookupPoseSequence(entity, source, name)
    if ( !isstring(name) ) then return -1 end
    if ( !source ) then return entity:LookupSequence(name) end

    local sequences = self:GetSourceSequences(source)

    return sequences and sequences.byName[string.lower(name)] or -1
end

--- Returns how long a sequence runs on the model a pose plays on.
---@realm shared
---@param entity Entity
---@param source string|nil
---@param sequence number
---@return number seconds
function POSING:GetPoseDuration(entity, source, sequence)
    if ( !source ) then return entity:SequenceDuration(sequence) end

    local sequences = self:GetSourceSequences(source)

    return sequences and sequences.durations[sequence] or 0
end

--- Whether a sequence loops on the model a pose plays on.
---@realm shared
---@param entity Entity
---@param source string|nil
---@param sequence number
---@return boolean
function POSING:IsPoseLooping(entity, source, sequence)
    if ( !source ) then return self:IsLooping(entity, sequence) end

    local sequences = self:GetSourceSequences(source)

    return sequences != nil and sequences.loops[sequence] == true
end

--- Returns the sequence a borrowing body holds under its borrowed pose: the model's idle, picked once per model so a weighted pick never flickers between idles.
---@realm shared
---@param entity Entity
---@return number sequence
function POSING:GetHostSequence(entity)
    local entityTable = entity:GetTable()
    local model = entity:GetModel()
    if ( entityTable.posingHostModel == model ) then return entityTable.posingHostSequence end

    local sequence = entity:SelectWeightedSequence(ACT_IDLE)
    if ( !sequence or sequence < 0 ) then sequence = 0 end

    entityTable.posingHostModel = model
    entityTable.posingHostSequence = sequence

    return sequence
end

--- Rotates a pose-local vector by a world yaw.
---@realm shared
---@param localVector Vector
---@param yaw number
---@return Vector
function POSING:RotateLocal(localVector, yaw)
    local rotated = Vector(localVector)
    rotated:Rotate(Angle(0, yaw, 0))

    return rotated
end

--- Returns the entity origin that rests a candidate's seat on a world contact point.
---@realm shared
---@param candidate table
---@param contact Vector World point the seat touches.
---@param yaw number
---@return Vector origin
function POSING:GetOrigin(candidate, contact, yaw)
    return contact - self:RotateLocal(candidate.seat, yaw)
end

--- Returns the view offset that puts the camera at a candidate's eye while held.
---@realm shared
---@param candidate table
---@param yaw number
---@return Vector
function POSING:GetViewOffset(candidate, yaw)
    return self:RotateLocal(candidate.eye, yaw)
end

--- Whether a number is usable as a coordinate.
---@param value any
---@return boolean
local function isFinite(value)
    return isnumber(value) and value == value and value != math.huge and value != -math.huge
end

--- Whether a vector has finite components.
---@realm shared
---@param vector any
---@return boolean
function POSING:IsFiniteVector(vector)
    return isvector(vector) and isFinite(vector.x) and isFinite(vector.y) and isFinite(vector.z)
end

--- Whether a pose at a contact point is physically possible: the seat rests on a walkable surface that is not a living thing, the core of the body has room, and every probe line, from the hips or along a limb segment, is clear of the world and other players. Range is checked separately so a far but otherwise fine placement still reads as valid on the ghost.
---@realm shared
---@param candidate table
---@param contact Vector World point the seat touches.
---@param yaw number
---@param filter table|Entity Entities the traces ignore.
---@return boolean bValid
---@return string|nil reason
---@return Entity|nil support The non-world entity the pose rests on.
function POSING:Validate(candidate, contact, yaw, filter)
    if ( !self:IsFiniteVector(contact) or !isFinite(yaw) ) then return false, "@posing.reason.invalid" end

    local support = util.TraceLine({
        start = contact + VECTOR_UP * 4,
        endpos = contact - VECTOR_UP * 4,
        filter = filter,
        mask = MASK_PLAYERSOLID,
    })

    if ( !support.Hit or support.StartSolid or support.HitNormal.z < MARAUTH_POSING_MIN_SUPPORT_NORMAL ) then
        return false, "@posing.reason.nothing"
    end

    local supportEntity = support.Entity
    if ( IsValid(supportEntity) and ( supportEntity:IsPlayer() or supportEntity:IsNPC() or supportEntity:IsNextBot() ) ) then
        return false, "@posing.reason.rest"
    end

    local core = contact + VECTOR_UP * MARAUTH_POSING_CORE_HEIGHT
    local room = util.TraceHull({
        start = core,
        endpos = core,
        mins = CORE_MINS,
        maxs = CORE_MAXS,
        filter = filter,
        mask = MASK_PLAYERSOLID,
    })

    if ( room.Hit ) then return false, "@posing.reason.room" end

    local origin = self:GetOrigin(candidate, contact, yaw)
    for i = 1, #candidate.probes do
        local probe = candidate.probes[i]
        local from = core
        local to

        if ( isvector(probe) ) then
            to = origin + self:RotateLocal(probe, yaw)
        else
            from = origin + self:RotateLocal(probe[1], yaw)
            to = origin + self:RotateLocal(probe[2], yaw)
        end

        local trace = util.TraceLine({
            start = from,
            endpos = from + ( to - from ) * MARAUTH_POSING_PROBE_REACH,
            filter = filter,
            mask = MASK_PLAYERSOLID,
        })

        if ( trace.Hit ) then return false, "@posing.reason.blocked" end
    end

    return true, nil, IsValid(supportEntity) and supportEntity or nil
end

--- Trace filter for body passage: players step aside, so only the world and props block a path.
---@param entity Entity
---@return boolean bHit
local function ignorePlayers(entity)
    return !entity:IsPlayer()
end

--- Whether a body could move between two points. A hull as wide as the narrowest gap a person squeezes through is swept from one to the other, so cell bars, grates and window gaps that a line of sight passes through still block. The sweep may stop up to `MARAUTH_POSING_PASSAGE_SLACK` short of the end against a nearby wall or floor, provided the core-sized hull finishes the trip; that slack is smaller than any gap the wide hull refuses, so the finish never threads one. Players never block.
---@realm shared
---@param from Vector Body centre to start from, known to be clear.
---@param to Vector Point the body must reach.
---@return boolean bPassable
function POSING:CanPass(from, to)
    local sweep = util.TraceHull({
        start = from,
        endpos = to,
        mins = PASSAGE_MINS,
        maxs = PASSAGE_MAXS,
        filter = ignorePlayers,
        mask = MASK_PLAYERSOLID,
    })

    if ( !sweep.Hit ) then return true end
    if ( sweep.StartSolid or sweep.HitPos:DistToSqr(to) > MARAUTH_POSING_PASSAGE_SLACK * MARAUTH_POSING_PASSAGE_SLACK ) then return false end

    local finish = util.TraceHull({
        start = sweep.HitPos,
        endpos = to,
        mins = CORE_MINS,
        maxs = CORE_MAXS,
        filter = ignorePlayers,
        mask = MASK_PLAYERSOLID,
    })

    return !finish.Hit
end

--- Whether a body could settle onto a seat, either straight or by lifting over its armrests first. The wide passage hull is broader than most armchairs, so a second route sweeps it to `MARAUTH_POSING_SEAT_LIFT` above the seat and lowers only the core-sized hull between the arms. Bars and narrow gaps still stop the wide hull. Stand-up spots use `:CanPass` alone, so this never lets a player get up beyond what they reached over.
---@realm shared
---@param from Vector Body centre to start from, known to be clear.
---@param to Vector Pose core above the seat.
---@return boolean bReachable
function POSING:CanSettle(from, to)
    if ( self:CanPass(from, to) ) then return true end

    local raised = to + VECTOR_UP * MARAUTH_POSING_SEAT_LIFT
    if ( !self:CanPass(from, raised) ) then return false end

    local lower = util.TraceHull({
        start = raised,
        endpos = to,
        mins = CORE_MINS,
        maxs = CORE_MAXS,
        filter = ignorePlayers,
        mask = MASK_PLAYERSOLID,
    })

    return !lower.Hit
end

--- Returns the body centre a player's placements and stand-up spots must be reachable from: where they stood before their first pose while posing, otherwise their current centre. Chained pose swaps all measure from the same standing spot, so a pose cannot be used to step through a wall one placement at a time.
---@realm shared
---@param client Player
---@return Vector anchor
function POSING:GetAnchor(client)
    local state = self:GetState(client)
    if ( state and isvector(state.anchor) ) then return state.anchor end

    return client:WorldSpaceCenter()
end

--- Whether a contact point is within reach and in sight of the player, and whether their body could get there. Sight alone is not enough: a player can see, and aim a placement, through cell bars they cannot fit through.
---@realm shared
---@param client Player
---@param contact Vector
---@return boolean bReachable
---@return string|nil reason
function POSING:CanReach(client, contact)
    local eyePos = client:EyePos()
    if ( eyePos:DistToSqr(contact) > MARAUTH_POSING_MAX_DISTANCE * MARAUTH_POSING_MAX_DISTANCE ) then
        return false, "@posing.reason.far"
    end

    local sight = util.TraceLine({
        start = eyePos,
        endpos = contact + VECTOR_UP * 2,
        filter = client,
        mask = MASK_SOLID,
    })

    if ( sight.Hit and sight.HitPos:DistToSqr(contact) > 64 ) then
        return false, "@posing.reason.sight"
    end

    if ( !self:CanSettle(self:GetAnchor(client), contact + VECTOR_UP * MARAUTH_POSING_CORE_HEIGHT) ) then
        return false, "@posing.reason.reach"
    end

    return true
end

--- Whether a sequence on a model loops, cached per model.
---@realm shared
---@param entity Entity
---@param sequence number
---@return boolean
function POSING:IsLooping(entity, sequence)
    local model = entity:GetModel()
    local cache = self.loopCache[model]
    if ( !cache ) then
        cache = {}
        self.loopCache[model] = cache
    end

    local bLooping = cache[sequence]
    if ( bLooping == nil ) then
        local info = entity:GetSequenceInfo(sequence)
        bLooping = istable(info) and bit.band(info.flags or 0, STUDIO_LOOPING) != 0 or false
        cache[sequence] = bLooping
    end

    return bLooping
end

--- Returns the replicated pose state a player is holding, or nil.
---@realm shared
---@param client Player
---@return table|nil state
function POSING:GetState(client)
    local state = client:GetSyncVar("pose")
    if ( !istable(state) or state.model != client:GetModel() ) then return nil end

    return state
end

--- Whether a player is holding a pose.
---@realm shared
---@param client Player
---@return boolean
function POSING:IsPosing(client)
    return self:GetState(client) != nil
end

--- Computes the frame a cycle-driven sequence shows after `elapsed` seconds.
---@param entity Entity
---@param source string|nil Source model the sequence belongs to, or nil for the entity's own.
---@param sequence number
---@param elapsed number
---@param bLoop boolean Wrap instead of holding the last frame.
---@return number cycle
local function cycleAt(entity, source, sequence, elapsed, bLoop)
    local duration = POSING:GetPoseDuration(entity, source, sequence)
    if ( duration <= 0 ) then return 0 end

    local cycle = elapsed / duration
    if ( bLoop ) then return cycle % 1 end

    return math.Clamp(cycle, 0, 1)
end

--- Resolves the frame of a posing player's pose timeline: the sequence and cycle on the model the pose plays on, the body yaw, and the source model when the pose is borrowed. Every value comes from replicated timestamps, so all realms and observers agree without the cycle being networked.
---@realm shared
---@param client Player
---@return number|nil sequence
---@return number|nil cycle
---@return number|nil yaw
---@return string|nil source Source model the sequence belongs to, or nil for the player's own.
function POSING:ResolvePoseFrame(client)
    local state = self:GetState(client)
    if ( !state ) then return end

    local source = state.source
    local now = CurTime()
    if ( state.exitStartedAt and state.exit ) then
        return state.exit, cycleAt(client, source, state.exit, now - state.exitStartedAt, false), state.yaw, source
    end

    local mainStartedAt = state.startedAt + ( state.entryDuration or 0 )
    if ( state.entry and now < mainStartedAt ) then
        return state.entry, cycleAt(client, source, state.entry, now - state.startedAt, false), state.yaw, source
    end

    return state.sequence, cycleAt(client, source, state.sequence, now - mainStartedAt, self:IsPoseLooping(client, source, state.sequence)), state.yaw, source
end

--- Resolves the sequence, cycle and body yaw the player's own model shows this frame. A borrowed pose holds the body on its idle; the client lays the borrowed bones over it.
---@realm shared
---@param client Player
---@return number|nil sequence
---@return number|nil cycle
---@return number|nil yaw
function POSING:ResolveFrame(client)
    local sequence, cycle, yaw, source = self:ResolvePoseFrame(client)
    if ( !sequence ) then return end
    if ( !source ) then return sequence, cycle, yaw end

    return self:GetHostSequence(client), 0, yaw
end
