--- Server-side fall damage: judging each landing, the cushion and protection windows, and dealing the damage. The engine deals none of its own; `GM:GetFallDamage` returns 0 so only this service decides.
---@realm server

-- Players whose next landing deals no damage, mapped to the `CurTime()` the cushion lapses at. Weak-keyed so a departed player's entry goes with them.
local cushions = setmetatable({}, { __mode = "k" })

-- Players immune to fall damage until the mapped `CurTime()`.
local protections = setmetatable({}, { __mode = "k" })

-- Players taking the damage of a landing at or above `MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED`, set only for the duration of the `TakeDamageInfo` call.
local lethalLandings = setmetatable({}, { __mode = "k" })

-- The highest point each player has reached since they last stood on firm ground, as a world height.
local apexes = setmetatable({}, { __mode = "k" })

-- How fast the thing under a player's feet may be dropping and still count as firm ground. A prop falling faster than this is being ridden down, and the fall is measured from where the ride began.
local FALLING_GROUND_SPEED = 50

-- Ticks of gravity a landing may exceed the speed its height allows by, covering the tick the height is sampled on either side of the fall.
local HEIGHT_SLACK_TICKS = 2

local gravity = GetConVar("sv_gravity")

--- Absorbs the player's next landing, however hard. Used for anything that drops a player from a height they did not choose, such as a staff physgun drop. The cushion is spent by the next landing, or lapses after `duration` seconds when one is given.
---@realm server
---@param client Player
---@param duration? number Seconds before an unspent cushion lapses.
function marauth.falldamage:Cushion(client, duration)
    if ( !IsValid(client) ) then return end

    cushions[client] = isnumber(duration) and CurTime() + duration or math.huge
end

--- Removes an unspent cushion.
---@realm server
---@param client Player
function marauth.falldamage:ClearCushion(client)
    cushions[client] = nil
end

--- True while the player holds an unspent, unlapsed cushion.
---@realm server
---@param client Player
---@return boolean bCushioned
function marauth.falldamage:IsCushioned(client)
    local expiry = cushions[client]

    return expiry != nil and expiry > CurTime()
end

--- Makes the player immune to fall damage for `duration` seconds, covering every landing in that window. A longer window already running is kept.
---@realm server
---@param client Player
---@param duration number
function marauth.falldamage:Protect(client, duration)
    if ( !IsValid(client) or !isnumber(duration) or duration <= 0 ) then return end

    protections[client] = math.max(protections[client] or 0, CurTime() + duration)
end

--- Ends a protection window early.
---@realm server
---@param client Player
function marauth.falldamage:ClearProtection(client)
    protections[client] = nil
end

--- True while the player is inside a protection window.
---@realm server
---@param client Player
---@return boolean bProtected
function marauth.falldamage:IsProtected(client)
    local expiry = protections[client]

    return expiry != nil and expiry > CurTime()
end

--- Returns the rule deciding fall damage at `position`, or nil when none covers it. Rules come from registered regions and from anything answering `CollectFallDamageRules(client, position, rules)` by appending `{ scale = number, priority = number }` entries (the zones addon does this for zones with the `falldamage` effect). The highest priority wins; ties go to the region, then to whichever was added first.
---@realm server
---@param client Player
---@param position Vector
---@return table|nil rule
function marauth.falldamage:GetRule(client, position)
    local rules = {}

    local regions = self:GetRegionsAt(position)
    for i = 1, #regions do
        rules[#rules + 1] = {
            scale = regions[i].scale,
            priority = regions[i].priority,
            region = regions[i],
        }
    end

    hook.Run("CollectFallDamageRules", client, position, rules)

    local best, bestPriority

    for i = 1, #rules do
        local rule = rules[i]
        local priority = istable(rule) and tonumber(rule.priority) or 0
        if ( istable(rule) and ( !best or priority > bestPriority ) ) then
            best, bestPriority = rule, priority
        end
    end

    return best
end

--- Returns the multiplier for a landing at `position`: the winning rule's `scale`, or 1 when no rule applies and `MARAUTH_CONFIG_FALLDAMAGE_ENABLED` is on, 0 when it is off.
---@realm server
---@param client Player
---@param position Vector
---@return number scale
function marauth.falldamage:GetScale(client, position)
    local rule = self:GetRule(client, position)
    if ( rule ) then
        return math.max(0, tonumber(rule.scale) or 1)
    end

    return MARAUTH_CONFIG_FALLDAMAGE_ENABLED and 1 or 0
end

--- Returns the damage multiplier for the surface under `position`, from `MARAUTH_CONFIG_FALLDAMAGE_SURFACE_SCALES`. Snow, mud, sand and plant cover soften a landing; anything unlisted is 1.
---@realm server
---@param client Player
---@param position Vector
---@return number scale
function marauth.falldamage:GetSurfaceScale(client, position)
    local trace = util.TraceHull({
        start = position + Vector(0, 0, 4),
        endpos = position - Vector(0, 0, 16),
        mins = client:OBBMins() * Vector(1, 1, 0),
        maxs = client:OBBMaxs() * Vector(1, 1, 0),
        filter = client,
        mask = MASK_PLAYERSOLID,
    })

    if ( !trace.Hit ) then return 1 end

    return tonumber(MARAUTH_CONFIG_FALLDAMAGE_SURFACE_SCALES[trace.MatType]) or 1
end

--- Returns the damage a landing at `speed` and `position` would deal, without spending a cushion or dealing anything. The curve is scaled by the area's rule, by the surface landed on, and by `MARAUTH_CONFIG_FALLDAMAGE_CROUCH_SCALE` for a crouched landing. A landing at or above `MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED` anywhere fall damage applies deals at least the player's whole health. `ModifyFallDamage(client, damage, speed, position)` may return a number to replace the result.
---@realm server
---@param client Player
---@param speed number
---@param position Vector
---@return number damage
function marauth.falldamage:Calculate(client, speed, position)
    if ( self:IsIgnored(client) ) then return 0 end

    local damage = self:GetDamageForSpeed(speed)
    if ( damage <= 0 ) then return 0 end

    local areaScale = self:GetScale(client, position)
    if ( areaScale <= 0 ) then return 0 end

    damage = damage * areaScale * self:GetSurfaceScale(client, position)

    if ( client:Crouching() ) then
        damage = damage * MARAUTH_CONFIG_FALLDAMAGE_CROUCH_SCALE
    end

    if ( speed >= MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED ) then
        damage = math.max(damage, client:Health() + client:Armor())
    end

    local override = hook.Run("ModifyFallDamage", client, damage, speed, position)
    override = tonumber(override)

    return math.max(0, override or damage)
end

--- Hobbles the player after a hard landing: slowed to a speed and for a time that scale with `severity`, unable to sprint or jump until it wears off. A heavier hobble already running is kept.
---@realm server
---@param client Player
---@param severity number 0-1, see `GetSeverity`.
function marauth.falldamage:Hobble(client, severity)
    local duration = MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_DURATION * severity
    if ( duration <= 0 ) then return end

    local speed = Lerp(severity, 1, MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_SPEED)
    if ( self:GetHobbleFactor(client) < speed ) then return end

    client:SetLocalSyncVar(MARAUTH_FALLDAMAGE_HOBBLE_SYNCVAR, {
        start = CurTime(),
        duration = duration,
        speed = speed,
    })
end

--- Ends a hobble early.
---@realm server
---@param client Player
function marauth.falldamage:ClearHobble(client)
    if ( client:GetSyncVar(MARAUTH_FALLDAMAGE_HOBBLE_SYNCVAR) == nil ) then return end

    client:SetLocalSyncVar(MARAUTH_FALLDAMAGE_HOBBLE_SYNCVAR, nil)
end

--- Deals `damage` as `DMG_FALL` from the world, with the engine's fall-damage crunch and a view kick that scales with the damage, hobbles a survivor of a hard landing, and fires `OnPlayerFallDamage(client, damage, speed)`.
---@realm server
---@param client Player
---@param damage number
---@param speed number
function marauth.falldamage:Apply(client, damage, speed)
    local world = game.GetWorld()
    local info = DamageInfo()
    info:SetDamage(damage)
    info:SetDamageType(DMG_FALL)
    info:SetAttacker(world)
    info:SetInflictor(world)
    info:SetDamagePosition(client:GetPos())
    info:SetDamageForce(vector_origin)

    local severity = self:GetSeverity(damage)
    local punch = MARAUTH_CONFIG_FALLDAMAGE_VIEW_PUNCH * severity

    client:EmitSound("Player.FallDamage")
    client:ViewPunch(Angle(punch, math.Rand(-0.3, 0.3) * punch, math.Rand(-0.5, 0.5) * punch))

    lethalLandings[client] = speed >= MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED or nil
    client:TakeDamageInfo(info)
    lethalLandings[client] = nil

    if ( client:Alive() and damage >= MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_DAMAGE ) then
        self:Hobble(client, severity)
    end

    hook.Run("OnPlayerFallDamage", client, damage, speed)
end

--- Judges a landing at `speed` and `position` without dealing it, and spends the player's cushion. Dead, cushioned and protected players, and any landing a `ShouldTakeFallDamage(client, speed)` hook answers with false, are judged 0; anything else is what `Calculate` gives. Whatever lands a player some other way, such as their ragdoll hitting the ground, is judged here so the same rules apply.
---@realm server
---@param client Player
---@param speed number
---@param position Vector
---@return number damage
function marauth.falldamage:JudgeLanding(client, speed, position)
    local bCushioned = self:IsCushioned(client)
    self:ClearCushion(client)

    if ( !client:Alive() or bCushioned or self:IsProtected(client) ) then return 0 end
    if ( hook.Run("ShouldTakeFallDamage", client, speed) == false ) then return 0 end

    return self:Calculate(client, speed, position)
end

--- Follows how high a player has been since they last stood on firm ground, one movement command at a time. Standing on the world, or on anything that is not dropping away, starts the measure again from their feet.
---@realm server
---@param client Player
---@param moveData CMoveData
function marauth.falldamage:TrackHeight(client, moveData)
    local height = moveData:GetOrigin().z

    if ( client:OnGround() ) then
        local ground = client:GetGroundEntity()

        if ( !IsValid(ground) or ground:GetVelocity().z > -FALLING_GROUND_SPEED ) then
            apexes[client] = height
            return
        end
    end

    apexes[client] = math.max(apexes[client] or height, height)
end

--- Returns the fastest a player can have been falling when they land at `position`, going by the height they dropped from, or nil when no height is on record. The engine's own landing speed is not tied to height: standing on a prop that shifts underfoot lets it build up tick after tick, and a step down of a few units then reports the speed of a long fall.
---@realm server
---@param client Player
---@param speed number Landing speed the engine reported.
---@param position Vector Where the player is as the landing is judged.
---@return number|nil limit
function marauth.falldamage:GetHeightSpeedLimit(client, speed, position)
    local apex = apexes[client]
    if ( !apex ) then return nil end

    local scale = client:GetGravity()
    local pull = gravity:GetFloat() * ( scale != 0 and scale or 1 )
    if ( pull <= 0 ) then return nil end

    local tick = engine.TickInterval()
    local drop = math.max(0, apex - position.z) + speed * tick

    return math.sqrt(2 * pull * drop) + pull * tick * HEIGHT_SLACK_TICKS
end

--- Judges one landing on foot through `JudgeLanding` and deals it. The landing is judged at no more than the speed its height allows, see `GetHeightSpeedLimit`. Water and floater landings never hurt, but still spend the cushion.
---@realm server
---@param client Player
---@param bInWater boolean
---@param bOnFloater boolean
---@param speed number
function marauth.falldamage:HandleLanding(client, bInWater, bOnFloater, speed)
    if ( bInWater or bOnFloater ) then
        self:ClearCushion(client)
        return
    end

    local position = client:GetPos()
    speed = math.min(speed, self:GetHeightSpeedLimit(client, speed, position) or speed)

    local damage = self:JudgeLanding(client, speed, position)
    if ( damage <= 0 ) then return end

    self:Apply(client, damage, speed)
end

--- Clears the player's cushion and hobble and opens the spawn protection window, so a spawn point a little off the ground cannot hurt anyone.
---@realm server
---@param client Player
function marauth.falldamage:HandleSpawn(client)
    self:ClearCushion(client)
    self:ClearProtection(client)
    self:ClearHobble(client)
    self:Protect(client, MARAUTH_CONFIG_FALLDAMAGE_SPAWN_PROTECTION)
end

hook.Add("SetupMove", "marauth.falldamage.height", function(client, moveData)
    marauth.falldamage:TrackHeight(client, moveData)
end)

hook.Add("OnPlayerHitGround", "marauth.falldamage.landing", function(client, bInWater, bOnFloater, speed)
    marauth.falldamage:HandleLanding(client, bInWater, bOnFloater, speed)
end)

--- True for the fall damage of a landing at or above `MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED`, so a fall from that height kills outright instead of leaving the player downed by near death.
---@realm server
---@param client Player
---@param dmginfo CTakeDamageInfo
---@return boolean|nil bLethal
function marauth.falldamage:IsDamageInstantlyLethal(client, dmginfo)
    if ( !lethalLandings[client] or !dmginfo:IsDamageType(DMG_FALL) ) then return end

    return true
end

hook.Add("IsDamageInstantlyLethal", "marauth.falldamage.lethal", function(client, dmginfo)
    return marauth.falldamage:IsDamageInstantlyLethal(client, dmginfo)
end)

hook.Add("PlayerSpawn", "marauth.falldamage.spawn", function(client)
    marauth.falldamage:HandleSpawn(client)
end)
