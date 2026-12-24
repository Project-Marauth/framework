--- Engine hook delegates for the player animation system. Each `hook.Add` forwards to a named method on `marauth.animation` so the body lives with the subsystem it belongs to. See `src/services/animation/sh_animation.lua` for the registry + API.

local normalizeAngle = math.NormalizeAngle
local atan2 = math.atan2
local deg = math.deg
local asin = math.asin

--- Sequence ids already looked up, by model path and then by sequence name. `Entity:LookupSequence` compares the name against every sequence the model has, which is thousands on a citizen and slowest of all for a name the model lacks, and the animation hooks ask for every player on every frame. Kept in this file, beside the hooks that lean on it, so a live update can never hand a client one without the other.
---@type table<string, table<string, number>>
marauth.animation.sequences = marauth.animation.sequences or {}

--- How many sequences each model had when its ids were remembered. A model reloaded in a running game (a recompile pushed by a model refresher) can number its sequences differently, so a changed count throws that model's remembered ids away. A recompile can also keep the count and reorder the sequences, so a remembered id is only used while the sequence at that id still has the name asked for.
---@type table<string, number>
marauth.animation.sequenceCounts = marauth.animation.sequenceCounts or {}

--- Returns the id of a named sequence on an entity's current model, or -1 when the model has none by that name, remembering the answer for the model. A miss is only remembered once the model has sequences to search, so a model that is still loading is asked again.
---@realm shared
---@param entity Entity Entity whose model to search.
---@param name string Sequence name.
---@return number sequence Sequence id, or -1.
function marauth.animation:LookupSequence(entity, name)
    local model = entity:GetModel()
    if ( !model ) then return entity:LookupSequence(name) end

    local known = self.sequences[model]
    local count = entity:GetSequenceCount()

    if ( !known or self.sequenceCounts[model] != count ) then
        known = {}
        self.sequences[model] = known
        self.sequenceCounts[model] = count
    end

    local sequence = known[name]
    if ( sequence != nil and ( sequence == -1 or entity:GetSequenceName(sequence) == name ) ) then return sequence end

    sequence = entity:LookupSequence(name)

    if ( sequence != -1 or count > 0 ) then
        known[name] = sequence
    end

    return sequence
end

-- Names the frame the animation hooks are running in: the tick on the server, the rendered frame on the client. It only keeps a pose answer from outliving the frame it was worked out in. It is never what makes an answer reusable, because one frame can hold several animation updates of the same player: the server animates a player once for every command it runs, and it often runs two or three of them in one tick.
local currentFrame = SERVER and engine.TickCount or FrameNumber

-- The two hooks that ask for a player's pose, so an answer can be told apart by who left it.
local POSE_ASKER_ACTIVITY = 1
local POSE_ASKER_UPDATE = 2

--- Start cycles from models' `startcycles` keyvalues, by model path: sequence name to the cycle a walk or run begins on when the player sets off from standing. `false` marks a model without them.
---@type table<string, table|false>
local startCycleCache = {}

--- Activities a player stands still in; setting off from one of these begins the new sequence on its start cycle.
local STANDING_ACTIVITIES = {
    [ACT_MP_STAND_IDLE] = true,
    [ACT_MP_CROUCH_IDLE] = true,
}

--- Returns the start cycles a model's build wrote, or nil when it has none.
---@param model string
---@return table|nil cycles Lower-case sequence name to cycle, 0 to 1.
local function getStartCycles(model)
    local cycles = startCycleCache[model]

    if ( cycles == nil ) then
        cycles = false

        local info = util.GetModelInfo(model)
        local keyValues = info and info.ModelKeyValues and util.KeyValuesToTable(info.ModelKeyValues)
        local listed = keyValues and keyValues.startcycles

        if ( istable(listed) ) then
            cycles = {}

            for name, value in pairs(listed) do
                cycles[string.lower(name)] = tonumber(value)
            end
        end

        startCycleCache[model] = cycles
    end

    return cycles or nil
end

--- Begins a walk or run on the cycle its model names for it when the player sets off from standing. The engine keeps a player's cycle across a change of sequence, so a walk otherwise starts wherever the idle had got to, often mid-stride, and the crossfade drags the planted feet into it. Changes between moving sequences keep their cycle, so the gait stays in step.
---@realm shared
---@param client Player Player being animated.
---@param bucket table The player's `marauth` table.
---@param ideal number Ideal activity this frame.
---@param sequence number Main sequence override this frame, or -1.
local function alignStartCycle(client, bucket, ideal, sequence)
    local lastSequence, lastIdeal = bucket.mainSequence, bucket.mainIdeal
    bucket.mainSequence, bucket.mainIdeal = sequence, ideal

    if ( sequence < 0 or sequence == lastSequence or !STANDING_ACTIVITIES[lastIdeal] or STANDING_ACTIVITIES[ideal] ) then return end

    local cycles = getStartCycles(client:GetModel())
    local start = cycles and cycles[string.lower(client:GetSequenceName(sequence))]

    if ( start ) then
        client:SetCycle(start)
    end
end

--- Asks `GetPlayerPose` for one of the two hooks that need it. `CalcMainActivity` and `UpdateAnimation` both run inside every animation update and nothing a listener reads moves between the two, so whichever asks first leaves its answer for the other, which takes it instead of asking again. An answer is taken at most once, only by the other hook and only within the same frame, so every animation update works out its own.
---@param client Player Player being animated.
---@param clientTable table The player's entity table.
---@param asker number `POSE_ASKER_ACTIVITY` or `POSE_ASKER_UPDATE`.
---@return number|nil sequence
---@return number|nil cycle
---@return number|nil yaw
local function resolvePose(client, clientTable, asker)
    local frame = currentFrame()
    local waiting = clientTable.marauthPoseAsker

    if ( waiting != nil and waiting != asker and clientTable.marauthPoseFrame == frame ) then
        clientTable.marauthPoseAsker = nil

        return clientTable.marauthPoseSequence, clientTable.marauthPoseCycle, clientTable.marauthPoseYaw
    end

    local sequence, cycle, yaw = hook.Run("GetPlayerPose", client)

    clientTable.marauthPoseAsker = asker
    clientTable.marauthPoseFrame = frame
    clientTable.marauthPoseSequence = sequence
    clientTable.marauthPoseCycle = cycle
    clientTable.marauthPoseYaw = yaw

    return sequence, cycle, yaw
end

-- ---------------------------------------------------------------------------
-- Helpers used inside CalcMainActivity. Each returns true to short-circuit the rest of the dispatch chain.
-- ---------------------------------------------------------------------------

local function handleNoClipping(client, clientTable)
    if ( client:GetMoveType() != MOVETYPE_NOCLIP or client:InVehicle() ) then
        if ( clientTable.marauthWasNoclip ) then
            clientTable.marauthWasNoclip = nil
            client:AnimResetGestureSlot(GESTURE_SLOT_CUSTOM)
        end

        return false
    end

    if ( !clientTable.marauthWasNoclip ) then
        client:AnimRestartGesture(GESTURE_SLOT_CUSTOM, ACT_GMOD_NOCLIP_LAYER, false)
        clientTable.marauthWasNoclip = true
    end

    return true
end

--- Returns the seated sequence the player's animation class names for a vehicle, looked up by the vehicle's model, then its class, then `chair`, and places the player at the entry's offset from the seat when it has one. -1 when the class names none or the model lacks the sequence, so the stock driving sequences are tried next. The class tables are written for NPC models, which have none of the player model's `sit_*` and `drive_*` sequences.
---@param client Player
---@param clientTable table
---@param vehicle Vehicle
---@return number sequence
local function lookupClassVehicleSequence(client, clientTable, vehicle)
    local bucket = clientTable.marauth
    local class = bucket and bucket.animClass or marauth.animation:GetModelClass(client:GetModel())
    local definition = marauth.animation.stored[class]
    local seats = definition and definition.vehicle
    if ( !istable(seats) ) then return -1 end

    local entry = seats[vehicle:GetModel()] or seats[vehicle:GetClass()] or seats.chair
    if ( isstring(entry) ) then return marauth.animation:LookupSequence(client, entry) end
    if ( !istable(entry) or !isstring(entry[1]) ) then return -1 end

    local sequence = marauth.animation:LookupSequence(client, entry[1])
    if ( sequence != -1 and isvector(entry[2]) ) then
        client:SetLocalPos(entry[2])
    end

    return sequence
end

local function handlePlayerDriving(client, clientTable)
    if ( !clientTable ) then clientTable = client:GetTable() end

    if ( !client:InVehicle() or !IsValid(client:GetParent()) ) then return false end

    local pVehicle = client:GetVehicle()

    if ( !pVehicle.HandleAnimation and pVehicle.GetVehicleClass ) then
        local listEntr = list.GetEntry("Vehicles", pVehicle:GetVehicleClass())
        if ( listEntr and listEntr.Members and listEntr.Members.HandleAnimation ) then
            pVehicle.HandleAnimation = listEntr.Members.HandleAnimation
        else
            pVehicle.HandleAnimation = true
        end
    end

    if ( isfunction(pVehicle.HandleAnimation) ) then
        local seq = pVehicle:HandleAnimation(client)
        if ( seq != nil ) then
            clientTable.CalcSeqOverride = seq
        end
    end

    if ( clientTable.CalcSeqOverride == -1 ) then
        clientTable.CalcSeqOverride = lookupClassVehicleSequence(client, clientTable, pVehicle)
    end

    local animation = marauth.animation

    if ( clientTable.CalcSeqOverride == -1 ) then
        local class = pVehicle:GetClass()
        if ( class == "prop_vehicle_jeep" ) then
            clientTable.CalcSeqOverride = animation:LookupSequence(client, "drive_jeep")
        elseif ( class == "prop_vehicle_airboat" ) then
            clientTable.CalcSeqOverride = animation:LookupSequence(client, "drive_airboat")
        elseif ( class == "prop_vehicle_prisoner_pod" and pVehicle:GetModel() == "models/vehicles/prisoner_pod_inner.mdl" ) then
            clientTable.CalcSeqOverride = animation:LookupSequence(client, "drive_pd")
        else
            clientTable.CalcSeqOverride = animation:LookupSequence(client, "sit_rollercoaster")
        end
    end

    local use_anims = ( clientTable.CalcSeqOverride == animation:LookupSequence(client, "sit_rollercoaster") or clientTable.CalcSeqOverride == animation:LookupSequence(client, "sit") )
    if ( use_anims and client:GetAllowWeaponsInVehicle() and IsValid( client:GetActiveWeapon() ) ) then
        local holdtype = client:GetActiveWeapon():GetHoldType()
        if ( holdtype == "smg" ) then holdtype = "smg1" end

        local seqid = animation:LookupSequence(client, "sit_" .. holdtype)
        if ( seqid != -1 ) then
            clientTable.CalcSeqOverride = seqid
        end
    end

    return true
end

local function handleVaulting(client, velocity, clientTable)
    if ( velocity:LengthSqr() < 1000000 ) then return false end
    if ( client:IsOnGround() ) then return false end

    clientTable.CalcIdeal = ACT_MP_SWIM

    return true
end

-- Plays a per-class land gesture on the air -> ground transition. Opt-in: only fires when the active animation table sets `land`. Falling back to `ACT_LAND` is unsafe on Citizen models because the engine binds that activity to the multi-second `jump_holding_land` recovery sequence, which layered on the main pose looks like the jump never ended. Uses `bucket.wasOnGround` (updated at the tail of `CalcMainActivity`) as the previous-tick sentinel.
local function handleLanding(client, clientTable)
    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then return end

    local bucket = clientTable.marauth
    if ( bucket.wasOnGround == nil ) then return end
    if ( !client:IsOnGround() or bucket.wasOnGround ) then return end

    local animTable = marauth.animation:GetActiveTable(client)
    if ( !animTable or animTable.land == nil ) then return end

    marauth.animation:PlayGesture(client, GESTURE_SLOT_JUMP, animTable.land)
end

-- Seconds after a jump starts before simply standing on the ground ends it. The jump normally ends on the frame the player is seen coming back down, but that frame can be missed: a jump under a low ceiling lands within the command that started it, another player's hop can fall between two updates, and noclip skips this handler while the ground state is still recorded. Without this the jump pose would then hold until the next jump. The wait keeps a jump from being ended while the player is still leaving the ground.
local JUMP_GROUNDED_GRACE = 0.2

--- Picks the jump activity while a player is in the air from a jump or a standing fall, and ends it on touchdown, in deep water, or once the player has been standing on the ground past `JUMP_GROUNDED_GRACE`.
---@param client Player Player being animated.
---@param velocity Vector Player velocity this frame.
---@param clientTable table The player's entity table.
---@return boolean bHandled True when the jump activity was chosen.
local function handleJumping(client, velocity, clientTable)
    local bucket = clientTable.marauth
    if ( client:GetMoveType() == MOVETYPE_NOCLIP ) then
        bucket.jumping = false
        bucket.groundTime = nil
        return false
    end

    if ( !bucket.jumping and !client:OnGround() and client:WaterLevel() <= 0 ) then
        if ( !bucket.groundTime ) then
            bucket.groundTime = CurTime()
        elseif ( ( CurTime() - bucket.groundTime ) > 0 and velocity:Length2DSqr() < 0.25 ) then
            bucket.jumping = true
            bucket.firstJumpFrame = false
            bucket.jumpStart = 0
        end
    end

    if ( bucket.jumping ) then
        if ( bucket.firstJumpFrame ) then
            bucket.firstJumpFrame = false
            client:AnimRestartMainSequence()
        end

        local bOnGround = client:IsOnGround()
        local bTouchdown = bOnGround and bucket.wasOnGround == false
        local bGrounded = bOnGround and ( CurTime() - ( bucket.jumpStart or 0 ) ) > JUMP_GROUNDED_GRACE

        if ( client:WaterLevel() >= 2 or bTouchdown or bGrounded ) then
            bucket.jumping = false
            bucket.groundTime = nil
            client:AnimRestartMainSequence()
        end

        if ( bucket.jumping ) then
            clientTable.CalcIdeal = ACT_MP_JUMP
            return true
        end
    end

    return false
end

local function handleSwimming(client, clientTable)
    if ( client:WaterLevel() < 2 or client:IsOnGround() ) then
        clientTable.marauthSwimming = false
        return false
    end

    clientTable.CalcIdeal = ACT_MP_SWIM
    clientTable.marauthSwimming = true

    return true
end

local function handleDucking(client, velocity, clientTable)
    if ( !client:IsFlagSet(FL_ANIMDUCKING) ) then return false end

    if ( velocity:Length2DSqr() > 0.25 ) then
        clientTable.CalcIdeal = ACT_MP_CROUCHWALK
    else
        clientTable.CalcIdeal = ACT_MP_CROUCH_IDLE
    end

    return true
end

--- Networked flag for a player holding sprint, so other clients pick the run as the server and the player do.
local SPRINT_HELD_NW = "marauth.animation.sprintHeld"

--- Share of the walk speed a player holding sprint must move at before the run plays, so a sprinting player still
--- walks while getting under way.
local RUN_MIN_WALK_SHARE = 0.5

--- How far the run speed must exceed the walk speed before moving fast without holding sprint plays the run, so a
--- role whose walk and run speeds match never runs unasked.
local RUN_SPEED_MARGIN = 1.1

--- Whether a player is holding sprint: read from their keys on the server and their own client, which publish it,
--- and from the published flag on other clients, which are never sent another player's keys.
---@param client Player
---@return boolean bHeld
local function isHoldingSprint(client)
    if ( SERVER or client == marauth.client ) then
        local bHeld = client:KeyDown(IN_SPEED)

        if ( SERVER and client:GetNW2Bool(SPRINT_HELD_NW, false) != bHeld ) then
            client:SetNW2Bool(SPRINT_HELD_NW, bHeld)
        end

        return bHeld
    end

    return client:GetNW2Bool(SPRINT_HELD_NW, false)
end

--- Whether a moving player plays the run: while holding sprint and past RUN_MIN_WALK_SHARE of the walk speed,
--- whatever the role's speeds, so a slow role's run still shows; otherwise only when the role runs clearly faster
--- than it walks and the player is past halfway between the two.
---@param client Player
---@param len2d number Squared horizontal speed.
---@return boolean bRunning
local function isRunGait(client, len2d)
    local walkSpeed, runSpeed = client:GetWalkSpeed(), client:GetRunSpeed()

    if ( isHoldingSprint(client) ) then
        local least = walkSpeed * RUN_MIN_WALK_SHARE
        return len2d > least * least
    end

    if ( runSpeed <= walkSpeed * RUN_SPEED_MARGIN ) then return false end

    local threshold = ( walkSpeed + runSpeed ) * 0.5

    return len2d > threshold * threshold
end

-- ---------------------------------------------------------------------------
-- Idle activity translation. When the active weapon doesn't translate the engine activity (e.g. unarmed), fall back to the HL2MP idle slot variants so the engine can still produce a sensible base pose.
-- ---------------------------------------------------------------------------

local IDLE_BASE = ACT_HL2MP_IDLE
local IDLE_TRANSLATE = {
    [ACT_MP_STAND_IDLE]                  = IDLE_BASE,
    [ACT_MP_WALK]                        = IDLE_BASE + 1,
    [ACT_MP_RUN]                         = IDLE_BASE + 2,
    [ACT_MP_CROUCH_IDLE]                 = IDLE_BASE + 3,
    [ACT_MP_CROUCHWALK]                  = IDLE_BASE + 4,
    [ACT_MP_ATTACK_STAND_PRIMARYFIRE]    = IDLE_BASE + 5,
    [ACT_MP_ATTACK_CROUCH_PRIMARYFIRE]   = IDLE_BASE + 5,
    [ACT_MP_RELOAD_STAND]                = IDLE_BASE + 6,
    [ACT_MP_RELOAD_CROUCH]               = IDLE_BASE + 6,
    [ACT_MP_JUMP]                        = ACT_HL2MP_JUMP_SLAM,
    [ACT_MP_SWIM]                        = IDLE_BASE + 9,
    [ACT_LAND]                           = ACT_LAND,
}

-- ---------------------------------------------------------------------------
-- marauth.animation:CalcMainActivity
-- ---------------------------------------------------------------------------

--- `CalcMainActivity` delegate. Writes the player's move/aim pose parameters and dispatches through the noclip/vault/jump/swim/duck/glide handler chain to pick the ideal main activity.
---@realm shared
---@param client Player Player being animated.
---@param velocity Vector Player velocity this frame.
---@return number activity Ideal `ACT_*` main activity (or -1 when a forced sequence is used).
---@return number sequence Sequence override index, or -1 for none.
function marauth.animation:CalcMainActivity(client, velocity)
    local clientTable = client:GetTable()
    local poseSequence = resolvePose(client, clientTable, POSE_ASKER_ACTIVITY)
    if ( isnumber(poseSequence) ) then
        return -1, poseSequence
    end

    local forced = client:ResolveForcedSequence()
    if ( forced ) then
        if ( client:GetSequence() != forced ) then
            client:SetCycle(0)
        end

        return -1, forced
    end

    if ( !clientTable.marauth or !clientTable.marauth.character ) then return end

    clientTable.CalcIdeal = ACT_MP_STAND_IDLE

    local eyeAngles = client:EyeAngles()
    local renderAng = client:GetRenderAngles()

    local velocityYaw = deg(atan2(velocity.y, velocity.x))
    client:SetPoseParameter("move_yaw", normalizeAngle(velocityYaw - eyeAngles.y))

    local aimYaw = normalizeAngle(renderAng.y - eyeAngles.y)
    local aimPitch = normalizeAngle(renderAng.p - eyeAngles.p)
    client:SetPoseParameter("aim_yaw", aimYaw)
    client:SetPoseParameter("aim_pitch", aimPitch)

    local aimVector = client:GetAimVector()
    local aimVectorYaw = deg(atan2(aimVector.y, aimVector.x))
    local aimVectorPitch = deg(asin(-aimVector.z))
    client:SetPoseParameter("head_yaw", normalizeAngle(renderAng.y - aimVectorYaw))
    client:SetPoseParameter("head_pitch", normalizeAngle(renderAng.p - aimVectorPitch))

    handleLanding(client, clientTable)

    if ( !( handleNoClipping(client, clientTable) or
            handlePlayerDriving(client, clientTable) or
            handleVaulting(client, velocity, clientTable) or
            handleJumping(client, velocity, clientTable) or
            handleSwimming(client, clientTable) or
            handleDucking(client, velocity, clientTable) ) ) then

        local len2d = velocity:Length2DSqr()

        if ( !client:IsOnGround() and math.abs(velocity[3]) > 50 and len2d <= 256 ) then
            clientTable.CalcIdeal = ACT_GLIDE
        elseif ( isRunGait(client, len2d) ) then
            clientTable.CalcIdeal = ACT_MP_RUN
        elseif ( len2d > 0.25 ) then
            clientTable.CalcIdeal = ACT_MP_WALK
        else
            clientTable.CalcIdeal = ACT_MP_STAND_IDLE
        end
    end

    local bucket = clientTable.marauth

    bucket.translatedActivity = nil
    bucket.bMainTranslation = true
    hook.Run("TranslateActivity", client, clientTable.CalcIdeal)
    bucket.bMainTranslation = nil

    local seqOverride = clientTable.CalcSeqOverride
    clientTable.CalcSeqOverride = -1

    bucket.wasOnGround = client:IsOnGround()

    alignStartCycle(client, bucket, clientTable.CalcIdeal, seqOverride or -1)

    return clientTable.CalcIdeal, seqOverride or -1
end

-- ---------------------------------------------------------------------------
-- marauth.animation:TranslateActivity
-- ---------------------------------------------------------------------------

--- The context table handed to every `OverrideActivity` listener. It is refilled for each call rather than built anew, because the hook runs several times per player per tick; a listener must read it during the call and never keep it.
---@type table
local overrideContext = {}

--- `TranslateActivity` delegate. Maps an engine `ACT_*` to the active class table's entry (resolving lowered/raised and string sequences), applying weapon translation, idle fallbacks, and the `OverrideActivity` hook.
---
--- `CalcMainActivity` asks for its ideal activity first, so it can read back the sequence override, and when that leaves no override the engine asks for the same activity straight afterwards. That second ask is handed the first one's answer, along with the sequence override it left, so it ends exactly as if it had been worked out again. The answer waits for exactly one ask: any other question about the player drops it, and `CalcMainActivity` always works its own out afresh, because it has to leave the sequence override behind every time it runs and it can run several times in one tick.
---@realm shared
---@param client Player Player being animated.
---@param act number Engine `ACT_*` activity to translate.
---@return number|string|nil activity Translated activity, sequence name, or nil when the character is not ready.
function marauth.animation:TranslateActivity(client, act)
    local clientTable = client:GetTable()
    local bucket = clientTable.marauth
    if ( !bucket or !bucket.character ) then return end

    local bMain = bucket.bMainTranslation == true
    local waiting = bucket.translatedActivity

    bucket.translatedActivity = nil

    if ( !bMain and waiting == act ) then
        local waitingSequence = bucket.translatedSequence
        if ( waitingSequence != nil ) then
            clientTable.CalcSeqOverride = waitingSequence
        end

        return bucket.translatedResult
    end

    local lastActivity = clientTable.LastActivity or -1
    local newAct = client:TranslateWeaponActivity(act)

    if ( act == newAct ) then
        local mapped = IDLE_TRANSLATE[act]
        if ( mapped ) then newAct = mapped end
    end

    if ( client:InVehicle() ) then
        return newAct
    end

    local animTable = bucket.animations
    if ( animTable ) then
        local entry = animTable[act]
        if ( entry ) then
            if ( istable(entry) ) then
                newAct = self:ResolveActivity(client, act, entry)
            else
                newAct = entry
            end
        elseif ( act == ACT_MP_JUMP ) then
            newAct = ACT_JUMP
        elseif ( bucket.jumping ) then
            newAct = ACT_GLIDE
        end
    end

    overrideContext.modelClass = bucket.animClass
    overrideContext.holdType = bucket.holdType
    overrideContext.animTable = animTable

    local override = hook.Run("OverrideActivity", client, act, newAct, overrideContext)

    if ( override != nil ) then newAct = override end

    local sequenceOverride

    if ( isstring(newAct) ) then
        local seq = self:LookupSequence(client, newAct)
        if ( seq != -1 ) then
            sequenceOverride = seq
        end
    elseif ( istable(newAct) ) then
        if ( !clientTable.SeqOverrideTable or lastActivity != act ) then
            clientTable.SeqOverrideTable = self:LookupSequence(client, newAct[math.random(#newAct)])
        end

        sequenceOverride = clientTable.SeqOverrideTable
    end

    if ( sequenceOverride != nil ) then
        clientTable.CalcSeqOverride = sequenceOverride
    end

    if ( lastActivity != act ) then
        clientTable.LastActivity = act
    end

    if ( bMain ) then
        bucket.translatedActivity = act
        bucket.translatedResult = newAct
        bucket.translatedSequence = sequenceOverride
    end

    return newAct
end

-- ---------------------------------------------------------------------------
-- marauth.animation:UpdateAnimation
-- ---------------------------------------------------------------------------

local HELD_POSE_PARAMETERS = { "move_x", "move_y", "move_yaw", "aim_yaw", "aim_pitch", "body_yaw", "spine_yaw", "head_yaw", "head_pitch" }

--- Holds a player on an externally driven sequence for one animation frame. The cycle is written every frame instead of advanced by playback rate, so every realm and every observer computes the same frame from the same clock, and the body yaw is pinned so looking around never turns a seated or lying body.
---@realm shared
---@param client Player Player being animated.
---@param cycle? number Cycle to hold, 0 to 1. Defaults to 0.
---@param yaw? number World yaw to pin the body to, or nil to leave render angles to the engine.
function marauth.animation:ApplyHeldPose(client, cycle, yaw)
    client:SetPlaybackRate(0)
    client:SetCycle(isnumber(cycle) and cycle or 0)

    if ( isnumber(yaw) ) then
        client:SetRenderAngles(Angle(0, yaw, 0))
    end

    for i = 1, #HELD_POSE_PARAMETERS do
        client:SetPoseParameter(HELD_POSE_PARAMETERS[i], 0)
    end
end

--- Degrees a standing player must turn before a turn gesture plays.
local TURN_THRESHOLD = 15

--- Turning speed, in degrees per second, under which a player's view counts as settled; the gesture plays once the turn settles, so it matches the whole turn.
local TURN_SETTLE_SPEED = 90

--- Degrees of turn at which the gesture plays even while the view is still moving.
local TURN_MAX = 180

--- Gesture slot turn gestures play in. Swimming is the only other user, and a player turning in place is never swimming.
local TURN_GESTURE_SLOT = GESTURE_SLOT_SWIM

--- Speed, in units per second, under which a player counts as standing still for turning.
local TURN_STILL_SPEED = 5

--- Picks the turn gesture for a turn of the given size. `turnLeft` / `turnRight` may be one sequence name, a list of names to pick from at random, or a map of turn angles to names, from which the angle nearest the turn is played.
---@param entry string|table|nil The active table's `turnLeft` or `turnRight` entry.
---@param degrees number Size of the turn.
---@return string|nil gesture Sequence name.
local function pickTurnGesture(entry, degrees)
    if ( !istable(entry) ) then return entry end
    if ( #entry > 0 ) then return entry[math.random(#entry)] end

    local best, bestGap
    for angle, name in pairs(entry) do
        local gap = math.abs(tonumber(angle) - degrees)
        if ( !bestGap or gap < bestGap ) then
            best, bestGap = name, gap
        end
    end

    return best
end

--- Plays the active table's `turnLeft` or `turnRight` gesture for a turn a standing player made, picked by its size.
---@realm shared
---@param client Player Player who turned.
---@param degrees number Signed degrees turned, positive to the left.
---@return number duration Seconds the gesture plays, 0 when there is none.
function marauth.animation:PlayTurnGesture(client, degrees)
    local animTable = self:GetActiveTable(client)
    local gesture = pickTurnGesture(animTable and animTable[degrees > 0 and "turnLeft" or "turnRight"], math.abs(degrees))
    local sequence = isstring(gesture) and self:LookupSequence(client, gesture) or -1

    if ( sequence < 0 ) then return 0 end

    client:AddVCDSequenceToGestureSlot(TURN_GESTURE_SLOT, sequence, 0, true)

    return client:SequenceDuration(sequence)
end

--- Plays turn gestures for a player turning on the spot. The model faces the view as always; once a turn of at least `TURN_THRESHOLD` settles, the gesture nearest its size plays, so the legs step round after the body. Turning on during a gesture is counted toward the next one.
---@realm shared
---@param client Player Player being animated.
---@param velocity Vector Player velocity this frame.
function marauth.animation:UpdateTurning(client, velocity)
    local clientTable = client:GetTable()
    local eyeYaw = client:EyeAngles().y
    local now = CurTime()
    local state = clientTable.marauthTurning

    if ( !state ) then
        state = {anchor = eyeYaw, last = eyeYaw, time = now, busyUntil = 0}
        clientTable.marauthTurning = state
    end

    local elapsed = now - state.time
    local speed = elapsed > 0 and math.abs(normalizeAngle(eyeYaw - state.last)) / elapsed or 0
    state.last, state.time = eyeYaw, now

    if ( velocity:Length2DSqr() > TURN_STILL_SPEED * TURN_STILL_SPEED or !client:IsOnGround() or client:InVehicle() or client:GetMoveType() != MOVETYPE_WALK ) then
        state.anchor = eyeYaw
        return
    end

    if ( now < state.busyUntil ) then return end

    local turned = normalizeAngle(eyeYaw - state.anchor)
    if ( math.abs(turned) < TURN_THRESHOLD ) then return end
    if ( speed > TURN_SETTLE_SPEED and math.abs(turned) < TURN_MAX ) then return end

    state.anchor = eyeYaw
    state.busyUntil = now + self:PlayTurnGesture(client, turned)
end

--- `UpdateAnimation` delegate. Drives playback rate (via velocity / sequence ground speed) and writes vehicle pose params client-side.
---@realm shared
---@param client Player Player being animated.
---@param velocity Vector Player velocity this frame.
---@param maxSeqGroundSpeed number Max ground speed of the current sequence.
function marauth.animation:UpdateAnimation(client, velocity, maxSeqGroundSpeed)
    local poseSequence, poseCycle, poseYaw = resolvePose(client, client:GetTable(), POSE_ASKER_UPDATE)
    if ( isnumber(poseSequence) ) then
        self:ApplyHeldPose(client, poseCycle, poseYaw)
        return true
    end

    if ( client:ResolveForcedSequence() ) then
        client:SetPlaybackRate(1)
        return true
    end

    self:UpdateTurning(client, velocity)

    local len = velocity:Length()
    local movement = 1.0
    if ( len > 0.2 ) then
        movement = ( len / maxSeqGroundSpeed )
    end

    local rate = math.min(movement, 2)
    if ( client:WaterLevel() >= 2 ) then
        rate = math.max(rate, 0.5)
    elseif ( !client:IsOnGround() and len >= 1000 ) then
        rate = 0.1
    end

    client:SetPlaybackRate(rate)

    if ( client:InVehicle() ) then
        local vehicle = client:GetVehicle()
        if ( IsValid(vehicle) ) then
            local vel = vehicle:GetVelocity()
            local fwd = vehicle:GetUp()
            local dp = fwd:Dot(vector_up)
            client:SetPoseParameter("vertical_velocity", ( dp < 0 and dp or 0 ) + fwd:Dot(vel) * 0.005)

            local steer = vehicle:GetPoseParameter("vehicle_steer")
            steer = steer * 2 - 1
            if ( vehicle:GetClass() == "prop_vehicle_prisoner_pod" ) then
                steer = 0
                local aimVec = client:GetAimVector()
                local aimYaw = deg(atan2(aimVec.y, aimVec.x))
                client:SetPoseParameter("aim_yaw", normalizeAngle(aimYaw - vehicle:GetAngles().y - 90))
            end

            client:SetPoseParameter("vehicle_steer", steer)
        end
    end
end

-- ---------------------------------------------------------------------------
-- marauth.animation:DoAnimationEvent
-- ---------------------------------------------------------------------------

--- `DoAnimationEvent` delegate. Maps engine `PLAYERANIMEVENT_*` into gestures from the active table's scalar `shoot`/`reload` keys, with `reload_lowered` taking over the reload while the weapon is lowered; falls through to the engine for the rest.
---@realm shared
---@param client Player Player the event fired for.
---@param event number `PLAYERANIMEVENT_*` constant.
---@param data number Event-specific data passed by the engine.
---@return number|nil result `ACT_*` result for the engine, or nil to ignore the event.
function marauth.animation:DoAnimationEvent(client, event, data)
    local clientTable = client:GetTable()
    if ( !clientTable.marauth or !clientTable.marauth.character ) then return end

    local animTable = self:GetActiveTable(client)

    if ( event == PLAYERANIMEVENT_ATTACK_PRIMARY ) then
        if ( !animTable ) then return end

        local desired = animTable.shoot or ACT_MP_ATTACK_STAND_PRIMARYFIRE
        if ( client:IsFlagSet(FL_ANIMDUCKING) ) then
            desired = animTable.shoot_crouch or animTable.shoot or ACT_MP_ATTACK_CROUCH_PRIMARYFIRE
        end

        if ( istable(desired) ) then
            desired = desired[math.random(#desired)]
        end

        local translated = hook.Run("TranslateEvent", client, event, data, desired)
        if ( translated ) then desired = translated end

        self:PlayGesture(client, GESTURE_SLOT_ATTACK_AND_RELOAD, desired)
        return ACT_VM_PRIMARYATTACK

    elseif ( event == PLAYERANIMEVENT_ATTACK_SECONDARY ) then
        return ACT_VM_SECONDARYATTACK

    elseif ( event == PLAYERANIMEVENT_RELOAD ) then
        if ( !animTable ) then return end

        local desired = animTable.reload or ACT_MP_RELOAD_STAND
        if ( client:IsFlagSet(FL_ANIMDUCKING) ) then
            desired = animTable.reload_crouch or animTable.reload or ACT_MP_RELOAD_CROUCH
        end

        if ( animTable.reload_lowered and isfunction(client.IsWeaponRaised) and !client:IsWeaponRaised() ) then
            desired = animTable.reload_lowered
        end

        if ( istable(desired) ) then
            desired = desired[math.random(#desired)]
        end

        local translated = hook.Run("TranslateEvent", client, event, data, desired)
        if ( translated ) then desired = translated end

        self:PlayGesture(client, GESTURE_SLOT_ATTACK_AND_RELOAD, desired)
        return ACT_INVALID

    elseif ( event == PLAYERANIMEVENT_JUMP ) then
        clientTable.marauth.jumping = true
        clientTable.marauth.firstJumpFrame = true
        clientTable.marauth.jumpStart = CurTime()
        client:AnimRestartMainSequence()
        return ACT_INVALID

    elseif ( event == PLAYERANIMEVENT_CANCEL_RELOAD ) then
        client:AnimResetGestureSlot(GESTURE_SLOT_ATTACK_AND_RELOAD)
        return ACT_INVALID
    end
end

-- ---------------------------------------------------------------------------
-- marauth.animation:OnEntityTakeDamage
-- ---------------------------------------------------------------------------

--- Seconds after a flinch before another can play, so a burst of pellets plays one flinch, not one for each pellet.
local FLINCH_COOLDOWN = 0.25

--- `EntityTakeDamage` delegate. Plays a flinch gesture from the active class's `flinch` table for the player's last hitgroup, and sends it to the players around, since a gesture played on the server is not seen on clients.
---@realm server
---@param ent Entity Entity that took damage (only players are handled).
function marauth.animation:OnEntityTakeDamage(ent)
    if ( !marauth.util:IsValidPlayer(ent) ) then return end

    local clientTable = ent:GetTable()
    if ( !clientTable.marauth or !clientTable.marauth.character ) then return end

    local now = CurTime()
    if ( ( clientTable.marauthFlinchUntil or 0 ) > now ) then return end

    local class = clientTable.marauth.animClass or self:GetModelClass(ent:GetModel())
    local gesture = self:GetFlinchGesture(class, ent:LastHitGroup())
    if ( !gesture or ent:LookupSequence(gesture) == -1 ) then return end

    clientTable.marauthFlinchUntil = now + FLINCH_COOLDOWN

    self:PlayGesture(ent, GESTURE_SLOT_FLINCH, gesture)

    net.Start("marauth.animation.flinch")
        net.WritePlayer(ent)
        net.WriteString(gesture)
    net.SendPVS(ent:GetPos())
end

-- ---------------------------------------------------------------------------
-- Engine-event forwarders.
-- ---------------------------------------------------------------------------

hook.Add("CalcMainActivity", "marauth.animation.CalcMainActivity", function(client, velocity)
    return marauth.animation:CalcMainActivity(client, velocity)
end)

hook.Add("UpdateAnimation", "marauth.animation.UpdateAnimation", function(client, velocity, maxSeqGroundSpeed)
    return marauth.animation:UpdateAnimation(client, velocity, maxSeqGroundSpeed)
end)

hook.Add("TranslateActivity", "marauth.animation.TranslateActivity", function(client, act)
    return marauth.animation:TranslateActivity(client, act)
end)

hook.Add("DoAnimationEvent", "marauth.animation.DoAnimationEvent", function(client, event, data)
    return marauth.animation:DoAnimationEvent(client, event, data)
end)

hook.Add("EntityTakeDamage", "marauth.animation.EntityTakeDamage", function(ent)
    marauth.animation:OnEntityTakeDamage(ent)
end)

-- ---------------------------------------------------------------------------
-- Weapon-raise enforcement.
-- ---------------------------------------------------------------------------

-- Block primary/secondary fire (Mouse1/Mouse2) while the weapon is lowered, and feed the presses to the double-tap raise. Both live in `marauth.animation:BlockLoweredFire` (src/services/animation/sh_keybind.lua) because the tap tracker has to read the keys before this same pass strips them.
hook.Add("StartCommand", "marauth.animation.raiseFirePrevent", function(client, cmd)
    marauth.animation:BlockLoweredFire(client, cmd)
end)
