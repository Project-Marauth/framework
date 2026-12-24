--- Server-side spawn handlers triggered by the spawnmenu's content icons. Every console command checks `IsAdmin` before doing anything; regular players cannot spawn props, ragdolls, effects, NPCs, SENTs, SWEPs, or vehicles via this gamemode.
---@realm server

--- Whether the player may use spawn commands at all. This is the coarse gate on the console-command layer; the per-category privilege and the group's spawn limits are enforced a layer down, in the `PlayerSpawn*` hooks, so both a faked command and a legitimate one land on the same rules.
---@realm server
---@param client Player Player attempting to spawn.
---@return boolean allowed True if the player may spawn entities.
local function AdminGate(client)
    if ( game.SinglePlayer() ) then return true end
    if ( !marauth.util:IsValidPlayer(client) ) then return false end

    return client:HasPrivilege(MARAUTH_PRIV_SPAWNMENU)
end

-- Sandbox's prop-fixup helper: walks each OBB axis and nudges the prop out of any wall it spawned partway inside. Copied verbatim from sandbox/gamemode/commands.lua so spawnpos behaviour stays familiar.
local function fixupProp(client, ent, hitpos, mins, maxs)
    local entPos = ent:GetPos()
    local endposD = ent:LocalToWorld(mins)
    local trDown = util.TraceLine({
        start = entPos,
        endpos = endposD,
        filter = { ent, client },
    })

    local endposU = ent:LocalToWorld(maxs)
    local trUp = util.TraceLine({
        start = entPos,
        endpos = endposU,
        filter = { ent, client },
    })

    if ( trUp.Hit and trDown.Hit ) then return end

    if ( trDown.Hit ) then ent:SetPos(entPos + (trDown.HitPos - endposD)) end
    if ( trUp.Hit ) then ent:SetPos(entPos + (trUp.HitPos - endposU)) end
end

local function TryFixPropPosition(client, ent, hitpos)
    fixupProp(client, ent, hitpos, Vector(ent:OBBMins().x, 0, 0), Vector(ent:OBBMaxs().x, 0, 0))
    fixupProp(client, ent, hitpos, Vector(0, ent:OBBMins().y, 0), Vector(0, ent:OBBMaxs().y, 0))
    fixupProp(client, ent, hitpos, Vector(0, 0, ent:OBBMins().z), Vector(0, 0, ent:OBBMaxs().z))
end

--- Traces from the player's eyes forward to find where a spawned entity should be placed.
---@realm server
---@param client Player Player whose aim is traced.
---@return table tr Trace result for the spawn position.
local function GetSpawnTrace(client)
    local vStart = client:GetShootPos()
    local vForward = client:EyeAngles():Forward()

    return util.TraceLine({
        start = vStart,
        endpos = vStart + (vForward * 2048),
        filter = { client, client:GetVehicle() },
    })
end

local function DoPropSpawnedEffect(ent)
    if ( DisablePropCreateEffect ) then return end

    ent:SetSpawnEffect(true)
end

local function FixInvalidPhysicsObject(prop)
    local PhysObj = prop:GetPhysicsObject()
    if ( !IsValid(PhysObj) ) then return end

    local minA, maxA = PhysObj:GetAABB()
    if ( !minA or !maxA ) then return end

    local PhysSize = (minA - maxA):Length()
    if ( PhysSize > 5 ) then return end

    local mins = prop:OBBMins()
    local maxs = prop:OBBMaxs()
    if ( !mins or !maxs ) then return end

    local ModelSize = (mins - maxs):Length()
    if ( math.abs(ModelSize - PhysSize) < 10 ) then return end

    prop:PhysicsInitBox(mins, maxs)
    prop:SetCollisionGroup(COLLISION_GROUP_DEBRIS)

    PhysObj = prop:GetPhysicsObject()
    if ( !IsValid(PhysObj) ) then return end

    PhysObj:SetMass(100)
    PhysObj:Wake()
end

--- Adapted from sandbox/gamemode/commands.lua. Performs the actual entity creation given a class and spawn pose, then nudges it flush with the surface it landed on.
---@realm server
---@param client Player Spawning player.
---@param entityName string Entity class to create (e.g. "prop_physics").
---@param model string Model path to apply.
---@param iSkin number Skin index to apply.
---@param strBody? string Bodygroup string to apply, or nil.
---@return Entity|nil ent Spawned entity, or nil if creation failed.
local function DoPlayerEntitySpawn(client, entityName, model, iSkin, strBody)
    local tr = GetSpawnTrace(client)

    local ent = ents.Create(entityName)
    if ( !IsValid(ent) ) then return end

    local ang = client:EyeAngles()
    ang.yaw = ang.yaw + 180
    ang.roll = 0
    ang.pitch = 0

    if ( entityName == "prop_ragdoll" ) then
        ang.pitch = -90
    end

    ent:SetModel(model)
    ent:SetSkin(iSkin)
    ent:SetAngles(ang)
    if ( strBody ) then ent:SetBodyGroups(strBody) end
    ent:SetPos(tr.HitPos)
    ent:SetCreator(client)
    ent:Spawn()
    ent:Activate()

    if ( strBody and entityName == "prop_effect" and IsValid(ent.AttachedEntity) ) then
        ent.AttachedEntity:SetBodyGroups(strBody)
    end

    local vFlushPoint = tr.HitPos - (tr.HitNormal * 512)
    vFlushPoint = ent:NearestPoint(vFlushPoint)
    vFlushPoint = ent:GetPos() - vFlushPoint
    vFlushPoint = tr.HitPos + vFlushPoint

    if ( entityName != "prop_ragdoll" ) then
        ent:SetPos(vFlushPoint)
    else
        local VecOffset = vFlushPoint - ent:GetPos()
        for i = 0, ent:GetPhysicsObjectCount() - 1 do
            local phys = ent:GetPhysicsObjectNum(i)
            phys:SetPos(phys:GetPos() + VecOffset)
        end
    end

    TryFixPropPosition(client, ent, tr.HitPos)

    return ent
end

--- Duplicator-friendly prop constructor. Registered with `duplicator.RegisterEntityClass("prop_physics", ...)` so dupes/saves can rebuild props with the same gate.
---@realm server
---@param client Player Player the prop is created for.
---@param pos Vector Spawn position.
---@param ang Angle Spawn angles.
---@param model string Model path.
---@param _ any Unused positional argument from the duplicator signature.
---@param data table Duplicator data table.
---@return Entity|nil prop Created prop, or nil if blocked or creation failed.
local function MakeProp(client, pos, ang, model, _, data)
    data.Pos = pos
    data.Angle = ang
    data.Model = model

    if ( IsValid(client) and !hook.Run("PlayerSpawnProp", client, model) ) then return end

    local prop = ents.Create("prop_physics")
    if ( !IsValid(prop) ) then return end

    duplicator.DoGeneric(prop, data)
    prop:Spawn()
    duplicator.DoGenericPhysics(prop, client, data)

    if ( IsValid(client) ) then
        prop:SetCreator(client)
        hook.Run("PlayerSpawnedProp", client, model, prop)
    end

    FixInvalidPhysicsObject(prop)
    DoPropSpawnedEffect(prop)

    return prop
end

duplicator.RegisterEntityClass("prop_physics", MakeProp, "Pos", "Ang", "Model", "PhysicsObjects", "Data")
duplicator.RegisterEntityClass("prop_physics_multiplayer", MakeProp, "Pos", "Ang", "Model", "PhysicsObjects", "Data")

--- Duplicator-friendly ragdoll constructor registered for the "prop_ragdoll" class.
---@realm server
---@param client Player Player the ragdoll is created for.
---@param _ any Unused position argument from the duplicator signature.
---@param _ any Unused angle argument from the duplicator signature.
---@param model string Model path.
---@param _ any Unused argument from the duplicator signature.
---@param data table Duplicator data table.
---@return Entity|nil ent Created ragdoll, or nil if blocked or creation failed.
local function MakeRagdoll(client, _, _, model, _, data)
    if ( IsValid(client) and !hook.Run("PlayerSpawnRagdoll", client, model) ) then return end

    local ent = ents.Create("prop_ragdoll")
    if ( !IsValid(ent) ) then return end

    duplicator.DoGeneric(ent, data)
    ent:Spawn()
    duplicator.DoGenericPhysics(ent, client, data)
    ent:Activate()

    if ( IsValid(client) ) then
        ent:SetCreator(client)
        hook.Run("PlayerSpawnedRagdoll", client, model, ent)
    end

    DoPropSpawnedEffect(ent)

    return ent
end

duplicator.RegisterEntityClass("prop_ragdoll", MakeRagdoll, "Pos", "Ang", "Model", "PhysicsObjects", "Data")

--- Duplicator-friendly effect prop constructor registered for the "prop_effect" class.
---@realm server
---@param client Player Player the effect is created for.
---@param model string Model path.
---@param data table Duplicator data table.
---@return Entity|nil prop Created effect prop, or nil if blocked or creation failed.
local function MakeEffect(client, model, data)
    data.Model = model

    if ( IsValid(client) and !hook.Run("PlayerSpawnEffect", client, model) ) then return end

    local prop = ents.Create("prop_effect")
    if ( !IsValid(prop) ) then return end

    duplicator.DoGeneric(prop, data)

    if ( data.AttachedEntityInfo ) then
        prop.AttachedEntityInfo = table.Copy(data.AttachedEntityInfo)
    end

    prop:Spawn()

    if ( IsValid(client) ) then
        prop:SetCreator(client)
        hook.Run("PlayerSpawnedEffect", client, model, prop)
    end

    if ( IsValid(prop.AttachedEntity) ) then
        DoPropSpawnedEffect(prop.AttachedEntity)
    end

    return prop
end

duplicator.RegisterEntityClass("prop_effect", MakeEffect, "Model", "Data")

--- Spawns a prop in front of the player with undo/cleanup registration, used by gm_spawn.
---@realm server
---@param client Player Spawning player.
---@param model string Model path.
---@param iSkin number Skin index.
---@param strBody? string Bodygroup string, or nil.
local function GMODSpawnProp(client, model, iSkin, strBody)
    if ( IsValid(client) and !hook.Run("PlayerSpawnProp", client, model) ) then return end

    local e = DoPlayerEntitySpawn(client, "prop_physics", model, iSkin, strBody)
    if ( !IsValid(e) ) then return end

    if ( IsValid(client) ) then
        hook.Run("PlayerSpawnedProp", client, model, e)
    end

    FixInvalidPhysicsObject(e)
    DoPropSpawnedEffect(e)

    undo.Create("prop_physics")
        undo.SetPlayer(client)
        undo.AddEntity(e)
    undo.Finish("#prop_physics (" .. tostring(model) .. ")")

    client:AddCleanup("props", e)
end

--- Spawns a ragdoll in front of the player with undo/cleanup registration, used by gm_spawn.
---@realm server
---@param client Player Spawning player.
---@param model string Model path.
---@param iSkin number Skin index.
---@param strBody? string Bodygroup string, or nil.
local function GMODSpawnRagdoll(client, model, iSkin, strBody)
    if ( IsValid(client) and !hook.Run("PlayerSpawnRagdoll", client, model) ) then return end

    local e = DoPlayerEntitySpawn(client, "prop_ragdoll", model, iSkin, strBody)
    if ( !IsValid(e) ) then return end

    if ( IsValid(client) ) then
        hook.Run("PlayerSpawnedRagdoll", client, model, e)
    end

    DoPropSpawnedEffect(e)

    undo.Create("prop_ragdoll")
        undo.SetPlayer(client)
        undo.AddEntity(e)
    undo.Finish("#prop_ragdoll (" .. tostring(model) .. ")")

    client:AddCleanup("ragdolls", e)
end

--- Spawns an effect prop in front of the player with undo/cleanup registration, used by gm_spawn.
---@realm server
---@param client Player Spawning player.
---@param model string Model path.
---@param iSkin number Skin index.
---@param strBody? string Bodygroup string, or nil.
local function GMODSpawnEffect(client, model, iSkin, strBody)
    if ( IsValid(client) and !hook.Run("PlayerSpawnEffect", client, model) ) then return end

    local e = DoPlayerEntitySpawn(client, "prop_effect", model, iSkin, strBody)
    if ( !IsValid(e) ) then return end

    if ( IsValid(client) ) then
        hook.Run("PlayerSpawnedEffect", client, model, e)
    end

    if ( IsValid(e.AttachedEntity) ) then
        DoPropSpawnedEffect(e.AttachedEntity)
    end

    undo.Create("prop_effect")
        undo.SetPlayer(client)
        undo.AddEntity(e)
    undo.Finish("#prop_effect (" .. tostring(model) .. ")")

    client:AddCleanup("effects", e)
end

--- Console command handler for gm_spawn: validates the model path then routes to the prop, ragdoll, or effect spawner.
---@realm server
---@param client Player Spawning player.
---@param command string Console command name.
---@param arguments table Command arguments: model path, skin, bodygroup string.
local function CCSpawn(client, command, arguments)
    if ( !AdminGate(client) ) then return end
    if ( !client:Alive() ) then return end

    local modelName = arguments[1]
    if ( modelName == nil ) then return end
    if ( modelName:find("%.[/\\]") ) then return end

    modelName = modelName:gsub("\\\\+", "/")
    modelName = modelName:gsub("//+", "/")
    modelName = modelName:gsub("\\/+", "/")
    modelName = modelName:gsub("/\\+", "/")
    modelName = modelName:lower()
    modelName = modelName:gsub("\\+", "/")

    if ( !modelName:StartsWith("models/") or !modelName:EndsWith(".mdl") ) then return end
    if ( !util.IsValidModel(modelName) ) then return end

    local iSkin = tonumber(arguments[2]) or 0
    local strBody = arguments[3] or nil

    if ( !hook.Run("PlayerSpawnObject", client, modelName, iSkin) ) then return end

    if ( util.IsValidProp(modelName) ) then
        GMODSpawnProp(client, modelName, iSkin, strBody)
        return
    end

    if ( util.IsValidRagdoll(modelName) ) then
        GMODSpawnRagdoll(client, modelName, iSkin, strBody)
        return
    end

    GMODSpawnEffect(client, modelName, iSkin, strBody)
end

concommand.Add("gm_spawn", CCSpawn, nil, "Spawns props/ragdolls (admin-only)")

-- ---------------------------------------------------------------------------
-- NPC spawning
-- ---------------------------------------------------------------------------

--- Core NPC factory shared by the spawn command and the duplicator: builds, configures, and spawns an NPC from its list entry.
---@realm server
---@param NPCData table NPC list entry describing class, model, flags, and behaviour.
---@param client Player Spawning player, used for admin checks and orientation.
---@param Position Vector Surface position the NPC is placed relative to.
---@param Normal Vector Surface normal used for offset and ceiling/floor checks.
---@param Class string NPC list key, stored on the spawned NPC as NPCName.
---@param Equipment string Weapon class to give the NPC, or "none".
---@param SpawnFlagsSaved? number Spawn flags to force, overriding computed flags.
---@param NoDropToFloor? boolean When true, disables drop-to-floor placement.
---@return Entity NPC Spawned NPC, or NULL if creation was blocked or failed.
local function InternalSpawnNPC(NPCData, client, Position, Normal, Class, Equipment, SpawnFlagsSaved, NoDropToFloor)
    if ( !NPCData ) then return NULL end

    local isAdmin = (IsValid(client) and client:IsAdmin()) or game.SinglePlayer()
    if ( NPCData.AdminOnly and !isAdmin ) then return NULL end

    local bDropToFloor = false
    local wasSpawnedOnCeiling = false
    local wasSpawnedOnFloor = false

    if ( NPCData.OnCeiling or NPCData.OnFloor ) then
        local isOnCeiling = Vector(0, 0, -1):Dot(Normal) >= 0.95
        local isOnFloor   = Vector(0, 0,  1):Dot(Normal) >= 0.95

        if ( !isOnCeiling and !NPCData.OnFloor ) then return NULL end
        if ( !isOnFloor and !NPCData.OnCeiling ) then return NULL end
        if ( !isOnFloor and !isOnCeiling ) then return NULL end

        wasSpawnedOnCeiling = isOnCeiling
        wasSpawnedOnFloor = isOnFloor
    else
        bDropToFloor = true
    end

    if ( NPCData.NoDrop or NoDropToFloor ) then bDropToFloor = false end

    local NPC = ents.Create(NPCData.Class)
    if ( !IsValid(NPC) ) then return NULL end

    local Offset = NPCData.Offset or 32
    NPC:SetPos(Position + Normal * Offset)

    local Angles = Angle(0, 0, 0)
    if ( IsValid(client) ) then
        Angles = client:GetAngles()
    end

    Angles.pitch = 0
    Angles.roll = 0
    Angles.yaw = Angles.yaw + 180

    if ( NPCData.Rotate ) then Angles = Angles + NPCData.Rotate end

    NPC:SetAngles(Angles)

    if ( NPCData.SnapToNormal ) then
        NPC:SetAngles(Normal:Angle())
    end

    local NPCModel = NPCData.Model
    if ( istable(NPCModel) ) then NPCModel = NPCModel[math.random(#NPCModel)] end

    if ( NPCModel ) then
        NPC:SetModel(NPCModel)
    end

    if ( NPCData.Material ) then
        NPC:SetMaterial(NPCData.Material)
    end

    local SpawnFlags = bit.bor(SF_NPC_FADE_CORPSE, SF_NPC_ALWAYSTHINK)
    if ( NPCData.SpawnFlags ) then SpawnFlags = bit.bor(SpawnFlags, NPCData.SpawnFlags) end
    if ( NPCData.TotalSpawnFlags ) then SpawnFlags = NPCData.TotalSpawnFlags end
    if ( SpawnFlagsSaved ) then SpawnFlags = SpawnFlagsSaved end
    NPC:SetKeyValue("spawnflags", SpawnFlags)
    NPC.SpawnFlags = SpawnFlags

    local squadName = nil
    if ( NPCData.KeyValues ) then
        for k, v in pairs(NPCData.KeyValues) do
            NPC:SetKeyValue(k, v)
            if ( string.lower(k) == "squadname" ) then squadName = v end
        end
    end

    local MAX_SQUAD_MEMBERS = 16
    if ( squadName and ai.GetSquadMemberCount(squadName) >= MAX_SQUAD_MEMBERS ) then
        local sqNum = 0
        while ( ai.GetSquadMemberCount(squadName .. sqNum) >= MAX_SQUAD_MEMBERS ) do
            sqNum = sqNum + 1
        end

        NPC:SetKeyValue("SquadName", squadName .. sqNum)
    end

    if ( NPCData.Skin ) then
        NPC:SetSkin(NPCData.Skin)
    end

    local bValid = false
    for _, v in pairs(list.Get("NPCUsableWeapons")) do
        if ( v.class == Equipment ) then bValid = true break end
    end

    for _, v in pairs(NPCData.Weapons or {}) do
        if ( v == Equipment ) then bValid = true break end
    end

    if ( Equipment and Equipment != "none" and bValid ) then
        NPC:SetKeyValue("additionalequipment", Equipment)
        NPC.Equipment = Equipment
    end

    if ( wasSpawnedOnCeiling and isfunction(NPCData.OnCeiling) ) then
        NPCData.OnCeiling(NPC)
    elseif ( wasSpawnedOnFloor and isfunction(NPCData.OnFloor) ) then
        NPCData.OnFloor(NPC)
    end

    if ( isfunction(NPCData.OnDuplicated) ) then
        NPC.OnDuplicated = NPCData.OnDuplicated
    end

    DoPropSpawnedEffect(NPC)

    NPC:Spawn()
    NPC:Activate()

    NPC.NPCName = Class
    NPC._wasSpawnedOnCeiling = wasSpawnedOnCeiling

    if ( NPCModel and NPC:GetModel():lower() != NPCModel:lower() ) then
        NPC:SetModel(NPCModel)
    end

    if ( NPCData.Skin ) then
        NPC:SetSkin(NPCData.Skin)
    end

    if ( bDropToFloor ) then
        NPC:DropToFloor()
    end

    if ( NPCData.Health ) then
        NPC:SetHealth(NPCData.Health)
        NPC:SetMaxHealth(NPCData.Health)
    end

    if ( NPCData.BodyGroups ) then
        for k, v in pairs(NPCData.BodyGroups) do
            NPC:SetBodygroup(k, v)
        end
    end

    return NPC
end

--- Admin-gated NPC spawn entry point used by gmod_spawnnpc, with undo and cleanup registration.
---@realm server
---@param client Player Spawning player.
---@param NPCClassName string NPC list key to spawn.
---@param WeaponName string Weapon class to give the NPC.
---@param tr? table Optional precomputed spawn trace; one is generated if omitted.
---@return Entity|nil SpawnedNPC Spawned NPC, or nil if blocked or invalid.
local function Spawn_NPC(client, NPCClassName, WeaponName, tr)
    if ( !AdminGate(client) ) then return end
    if ( !client:Alive() ) then return end
    if ( !NPCClassName ) then return end

    if ( !hook.Run("PlayerSpawnNPC", client, NPCClassName, WeaponName) ) then return end

    if ( !tr ) then
        tr = GetSpawnTrace(client)
    end

    local NPCData = list.GetEntry("NPC", NPCClassName)

    local SpawnedNPC = InternalSpawnNPC(NPCData, client, tr.HitPos, tr.HitNormal, NPCClassName, WeaponName)
    if ( !IsValid(SpawnedNPC) ) then return end

    TryFixPropPosition(client, SpawnedNPC, tr.HitPos)

    if ( IsValid(client) ) then
        SpawnedNPC:SetCreator(client)
        hook.Run("PlayerSpawnedNPC", client, SpawnedNPC)
    end

    local NiceName = NPCClassName
    if ( NPCData and NPCData.Name ) then NiceName = NPCData.Name end

    undo.Create("NPC")
        undo.SetPlayer(client)
        undo.AddEntity(SpawnedNPC)

        if ( NiceName ) then
            undo.SetCustomUndoText("Undone " .. NiceName)
        end

    undo.Finish("#undo.generic.npc (" .. tostring(NiceName) .. ")")

    client:AddCleanup("npcs", SpawnedNPC)

    return SpawnedNPC
end

concommand.Add("gmod_spawnnpc", function(client, cmd, args) Spawn_NPC(client, args[1], args[2]) end)

--- Duplicator constructor for NPCs, registered for every supported NPC class so dupes/saves rebuild them.
---@realm server
---@param client Player Player the NPC is created for.
---@param mdl string Model path from the dupe data.
---@param class string NPC list key.
---@param equipment string Weapon class to give the NPC.
---@param spawnflags number Saved spawn flags to apply.
---@param data table Duplicator data table.
---@return Entity ent Recreated NPC, or NULL if blocked or invalid.
local function GenericNPCDuplicator(client, mdl, class, equipment, spawnflags, data)
    if ( data.NPCName ) then class = data.NPCName end

    if ( IsValid(client) and !hook.Run("PlayerSpawnNPC", client, class, equipment) ) then return NULL end

    local NPCData = list.GetEntry("NPC", class)

    local normal = Vector(0, 0, 1)
    if ( NPCData and NPCData.OnCeiling and (NPCData.OnFloor and data._wasSpawnedOnCeiling or !NPCData.OnFloor) ) then
        normal = Vector(0, 0, -1)
    end

    local ent = InternalSpawnNPC(NPCData, client, data.Pos, normal, class, equipment, spawnflags, true)
    if ( IsValid(ent) ) then
        local pos = ent:GetPos()
        duplicator.DoGeneric(ent, data)

        if ( NPCData and !NPCData.OnCeiling and !NPCData.NoDrop ) then
            ent:SetPos(pos)
        end

        if ( IsValid(client) ) then
            ent:SetCreator(client)
            hook.Run("PlayerSpawnedNPC", client, ent)
            client:AddCleanup("npcs", ent)
        end

        if ( data.CurHealth ) then ent:SetHealth(data.CurHealth) end
        if ( data.MaxHealth ) then ent:SetMaxHealth(data.MaxHealth) end

        table.Merge(ent:GetTable(), data)
    end

    return ent
end

-- Registered classes match Sandbox's defaults so dupes from a stock Sandbox install load on this gamemode.
local NPC_DUPLICATOR_CLASSES = {
    "npc_alyx", "npc_breen", "npc_kleiner", "npc_antlion", "npc_antlionguard",
    "npc_barnacle", "npc_barney", "npc_combine_s", "npc_crow", "npc_cscanner",
    "npc_clawscanner", "npc_dog", "npc_eli", "npc_gman", "npc_headcrab",
    "npc_headcrab_black", "npc_headcrab_poison", "npc_headcrab_fast",
    "npc_manhack", "npc_metropolice", "npc_monk", "npc_mossman", "npc_pigeon",
    "npc_rollermine", "npc_strider", "npc_helicopter", "npc_combinegunship",
    "npc_combinedropship", "npc_turret_ceiling", "npc_combine_camera",
    "npc_turret_floor", "npc_vortigaunt", "npc_sniper", "npc_seagull",
    "npc_citizen", "npc_stalker", "npc_zombie", "npc_zombie_torso", "npc_zombine",
    "npc_poisonzombie", "npc_fastzombie", "npc_fastzombie_torso",
    "npc_hunter", "npc_antlion_worker", "npc_antlion_grub", "npc_magnusson",
    "npc_fisherman",
    "monster_alien_grunt", "monster_alien_slave", "monster_alien_controller",
    "monster_barney", "monster_bigmomma", "monster_bullchicken",
    "monster_babycrab", "monster_cockroach", "monster_houndeye",
    "monster_headcrab", "monster_gargantua", "monster_human_assassin",
    "monster_human_grunt", "monster_scientist", "monster_snark",
    "monster_nihilanth", "monster_tentacle", "monster_zombie",
    "monster_turret", "monster_miniturret", "monster_sentry",
    "npc_portal_turret_floor", "npc_rocket_turret", "npc_security_camera",
}

for i = 1, #NPC_DUPLICATOR_CLASSES do
    duplicator.RegisterEntityClass(NPC_DUPLICATOR_CLASSES[i], GenericNPCDuplicator, "Model", "Class", "Equipment", "SpawnFlags", "Data")
end

-- ---------------------------------------------------------------------------
-- Scripted entities
-- ---------------------------------------------------------------------------

--- Returns whether the player may spawn the given scripted entity, honouring its Spawnable/AdminOnly flags.
---@realm server
---@param client Player Player attempting to spawn.
---@param EntityName string Scripted entity class name.
---@return boolean allowed True if the entity may be spawned.
local function CanPlayerSpawnSENT(client, EntityName)
    local isAdmin = (IsValid(client) and client:IsAdmin()) or game.SinglePlayer()

    local sent = scripted_ents.GetStored(EntityName)
    if ( sent == nil ) then
        local EntTable = list.GetEntry("SpawnableEntities", EntityName)
        if ( !EntTable ) then return false end
        if ( EntTable.AdminOnly and !isAdmin ) then return false end

        return true
    end

    local SpawnFunction = scripted_ents.GetMember(EntityName, "SpawnFunction")
    if ( !isfunction(SpawnFunction) ) then return false end

    if ( !scripted_ents.GetMember(EntityName, "Spawnable") and !isAdmin ) then return false end
    if ( scripted_ents.GetMember(EntityName, "AdminOnly") and !isAdmin ) then return false end

    return true
end

--- Admin-gated scripted-entity spawn entry point used by gm_spawnsent, with undo and cleanup registration.
---@realm server
---@param client Player Spawning player.
---@param EntityName string Scripted entity class name to spawn.
---@param tr? table Optional precomputed spawn trace; one is generated if omitted.
---@return Entity|nil entity Spawned entity, or nil if blocked or invalid.
local function Spawn_SENT(client, EntityName, tr)
    if ( !AdminGate(client) ) then return end
    if ( !client:Alive() ) then return end
    if ( EntityName == nil ) then return end
    if ( !CanPlayerSpawnSENT(client, EntityName) ) then return end

    if ( !hook.Run("PlayerSpawnSENT", client, EntityName) ) then return end

    if ( !tr ) then
        tr = GetSpawnTrace(client)
    end

    local entity = nil
    local PrintName = EntityName
    local sent = scripted_ents.GetStored(EntityName)

    if ( sent ) then
        local sentTable = sent.t
        local SpawnFunction = scripted_ents.GetMember(EntityName, "SpawnFunction")
        if ( !SpawnFunction ) then return end

        ClassName = EntityName
            entity = SpawnFunction(sentTable, client, tr, EntityName)
            if ( IsValid(entity) ) then
                entity:SetCreator(client)
            end

        ClassName = nil

        PrintName = sentTable.PrintName
    else
        local EntTable = list.GetEntry("SpawnableEntities", EntityName)
        if ( !EntTable ) then return end

        PrintName = EntTable.PrintName

        local SpawnPos = tr.HitPos + tr.HitNormal * 16
        if ( EntTable.NormalOffset ) then SpawnPos = SpawnPos + tr.HitNormal * EntTable.NormalOffset end

        local oobTr = util.TraceLine({
            start = tr.HitPos,
            endpos = SpawnPos,
            mask = MASK_SOLID_BRUSHONLY,
        })

        if ( oobTr.Hit ) then
            SpawnPos = oobTr.HitPos + oobTr.HitNormal * (tr.HitPos:Distance(oobTr.HitPos) / 2)
        end

        entity = ents.Create(EntTable.ClassName)
        entity:SetPos(SpawnPos)

        if ( EntTable.KeyValues ) then
            for k, v in pairs(EntTable.KeyValues) do
                entity:SetKeyValue(k, v)
            end
        end

        if ( EntTable.Material ) then
            entity:SetMaterial(EntTable.Material)
        end

        entity:Spawn()
        entity:Activate()
        entity.EntityName = EntityName

        DoPropSpawnedEffect(entity)

        if ( EntTable.DropToFloor ) then
            entity:DropToFloor()
        end
    end

    if ( !IsValid(entity) ) then return end

    TryFixPropPosition(client, entity, tr.HitPos)

    if ( IsValid(client) ) then
        hook.Run("PlayerSpawnedSENT", client, entity)
    end

    undo.Create("SENT")
        undo.SetPlayer(client)
        undo.AddEntity(entity)

        if ( PrintName ) then
            undo.SetCustomUndoText("Undone " .. PrintName)
        end

    undo.Finish("#undo.generic.entity (" .. tostring(PrintName) .. ")")

    client:AddCleanup("sents", entity)
    entity:SetVar("Player", client)

    return entity
end

concommand.Add("gm_spawnsent", function(client, cmd, args) Spawn_SENT(client, args[1]) end)

-- ---------------------------------------------------------------------------
-- SWEPs
-- ---------------------------------------------------------------------------

--- Console command handler for gm_giveswep: gives and selects a spawnable weapon directly to an admin. A weapon they did not already hold fires `OnPlayerGaveSWEP(client, class)`.
---@realm server
---@param client Player Player to receive the weapon.
---@param command string Console command name.
---@param arguments table Command arguments: weapon list key.
local function CCGiveSWEP(client, command, arguments)
    if ( !AdminGate(client) ) then return end
    if ( !client:Alive() ) then return end
    if ( arguments[1] == nil ) then return end

    local swep = list.GetEntry("Weapon", arguments[1])
    if ( swep == nil ) then return end

    local isAdmin = client:IsAdmin() or game.SinglePlayer()
    if ( (!swep.Spawnable and !isAdmin) or (swep.AdminOnly and !isAdmin) ) then return end

    if ( !hook.Run("PlayerGiveSWEP", client, arguments[1], swep) ) then return end

    if ( !client:HasWeapon(swep.ClassName) ) then
        client:Give(swep.ClassName)
        hook.Run("OnPlayerGaveSWEP", client, swep.ClassName)
    end

    client:SelectWeapon(swep.ClassName)
end

concommand.Add("gm_giveswep", CCGiveSWEP)

--- Admin-gated SWEP world-spawn entry point used by gm_spawnswep, placing a pickupable weapon entity with undo/cleanup.
---@realm server
---@param client Player Spawning player.
---@param wepname string Weapon list key to spawn.
---@param tr? table Optional precomputed spawn trace; one is generated if omitted.
---@return Entity|nil entity Spawned weapon entity, or nil if blocked or invalid.
local function Spawn_Weapon(client, wepname, tr)
    if ( !AdminGate(client) ) then return end
    if ( !client:Alive() ) then return end
    if ( wepname == nil ) then return end

    local swep = list.GetEntry("Weapon", wepname)
    if ( swep == nil ) then return end

    local isAdmin = client:IsAdmin() or game.SinglePlayer()
    if ( (!swep.Spawnable and !isAdmin) or (swep.AdminOnly and !isAdmin) ) then return end

    local swepTable = weapons.Get(swep.ClassName)
    if ( swepTable and swepTable.WorldModel == "" and !isAdmin ) then return end

    if ( !hook.Run("PlayerSpawnSWEP", client, wepname, swep) ) then return end

    if ( !tr ) then
        tr = GetSpawnTrace(client)
    end

    if ( !tr.Hit ) then return end

    local entity = ents.Create(swep.ClassName)
    if ( !IsValid(entity) ) then return end

    DoPropSpawnedEffect(entity)

    local SpawnPos = tr.HitPos + tr.HitNormal * 32

    local oobTr = util.TraceLine({
        start = tr.HitPos,
        endpos = SpawnPos,
        mask = MASK_SOLID_BRUSHONLY,
    })

    if ( oobTr.Hit ) then
        SpawnPos = oobTr.HitPos + oobTr.HitNormal * (tr.HitPos:Distance(oobTr.HitPos) / 2)
    end

    entity:SetCreator(client)
    entity:SetPos(SpawnPos)
    entity:Spawn()

    undo.Create("SWEP")
        undo.SetPlayer(client)
        undo.AddEntity(entity)
        undo.SetCustomUndoText("Undone " .. tostring(swep.PrintName))
    undo.Finish("#undo.generic.weapon (" .. tostring(swep.PrintName) .. ")")

    client:AddCleanup("sents", entity)

    TryFixPropPosition(client, entity, tr.HitPos)

    hook.Run("PlayerSpawnedSWEP", client, entity)

    return entity
end

concommand.Add("gm_spawnswep", function(client, cmd, args) Spawn_Weapon(client, args[1]) end)

hook.Add("WeaponEquip", "marauth.spawnmenu.SpawnWeaponUndoRemoval", function(weapon, client)
    undo.ReplaceEntity(weapon, nil)
    cleanup.ReplaceEntity(weapon, nil)
end)

-- ---------------------------------------------------------------------------
-- Vehicles
-- ---------------------------------------------------------------------------

--- Duplicator-friendly vehicle constructor registered for every supported vehicle prop class.
---@realm server
---@param client Player Player the vehicle is created for.
---@param pos Vector Spawn position.
---@param ang Angle Spawn angles.
---@param model string Model path (overridden by the vehicle list entry when present).
---@param className string Entity class (overridden by the vehicle list entry when present).
---@param VName string Vehicle list key.
---@param data table Duplicator data table.
---@return Entity vehicle Created vehicle, or NULL if blocked or invalid.
local function MakeVehicle(client, pos, ang, model, className, VName, data)
    local VTable = list.GetEntry("Vehicles", VName)
    if ( VTable ) then
        model = VTable.Model
        className = VTable.Class
    end

    if ( IsValid(client) and !hook.Run("PlayerSpawnVehicle", client, model, VName, VTable) ) then return end

    local vehicle = ents.Create(className)
    if ( !IsValid(vehicle) ) then return NULL end

    duplicator.DoGeneric(vehicle, data)

    vehicle:SetModel(model)

    if ( model == "models/buggy.mdl" ) then vehicle:SetKeyValue("vehiclescript", "scripts/vehicles/jeep_test.txt") end
    if ( model == "models/vehicle.mdl" ) then vehicle:SetKeyValue("vehiclescript", "scripts/vehicles/jalopy.txt") end

    if ( VTable and VTable.KeyValues ) then
        for k, v in pairs(VTable.KeyValues) do
            vehicle:SetKeyValue(k, v)
        end
    end

    if ( client ) then vehicle:SetCreator(client) end
    vehicle:SetAngles(ang)
    vehicle:SetPos(pos)

    DoPropSpawnedEffect(vehicle)

    vehicle:Spawn()
    vehicle:Activate()

    if ( VTable and VTable.Health ) then
        vehicle:SetHealth(VTable.Health)
        vehicle:SetMaxHealth(VTable.Health)
    end

    if ( data and data.ColGroup ) then vehicle:SetCollisionGroup(data.ColGroup) end

    if ( vehicle.SetVehicleClass and VName ) then vehicle:SetVehicleClass(VName) end
    vehicle.VehicleName = VName
    vehicle.ClassOverride = className

    if ( IsValid(client) ) then
        hook.Run("PlayerSpawnedVehicle", client, vehicle)
    end

    return vehicle
end

duplicator.RegisterEntityClass("prop_vehicle_jeep_old", MakeVehicle, "Pos", "Ang", "Model", "Class", "VehicleName", "Data")
duplicator.RegisterEntityClass("prop_vehicle_jeep", MakeVehicle, "Pos", "Ang", "Model", "Class", "VehicleName", "Data")
duplicator.RegisterEntityClass("prop_vehicle_apc", MakeVehicle, "Pos", "Ang", "Model", "Class", "VehicleName", "Data")
duplicator.RegisterEntityClass("prop_vehicle_airboat", MakeVehicle, "Pos", "Ang", "Model", "Class", "VehicleName", "Data")
duplicator.RegisterEntityClass("prop_vehicle_prisoner_pod", MakeVehicle, "Pos", "Ang", "Model", "Class", "VehicleName", "Data")

--- Admin-gated vehicle spawn entry point used by gm_spawnvehicle, with undo and cleanup registration.
---@realm server
---@param client Player Spawning player.
---@param vname string Vehicle list key to spawn.
---@param tr? table Optional precomputed spawn trace; one is generated if omitted.
---@return Entity|nil Ent Spawned vehicle, or nil if blocked or invalid.
local function Spawn_Vehicle(client, vname, tr)
    if ( !AdminGate(client) ) then return end
    if ( !client:Alive() ) then return end
    if ( !vname ) then return end

    local vehicle = list.GetEntry("Vehicles", vname)
    if ( !vehicle ) then return end

    if ( !tr ) then
        tr = GetSpawnTrace(client)
    end

    local Angles = client:GetAngles()
    Angles.pitch = 0
    Angles.roll = 0
    Angles.yaw = Angles.yaw + 180

    local pos = tr.HitPos
    if ( vehicle.Offset ) then
        pos = pos + tr.HitNormal * vehicle.Offset
    end

    local Ent = MakeVehicle(client, pos, Angles, vehicle.Model, vehicle.Class, vname)
    if ( !IsValid(Ent) ) then return end

    if ( vehicle.Members ) then
        table.Merge(Ent, vehicle.Members)
        duplicator.StoreEntityModifier(Ent, "VehicleMemDupe", vehicle.Members)
    end

    undo.Create("Vehicle")
        undo.SetPlayer(client)
        undo.AddEntity(Ent)
        undo.SetCustomUndoText("Undone " .. vehicle.Name)
    undo.Finish("#undo.generic.vehicle (" .. tostring(vehicle.Name) .. ")")

    client:AddCleanup("vehicles", Ent)

    return Ent
end

concommand.Add("gm_spawnvehicle", function(client, cmd, args) Spawn_Vehicle(client, args[1]) end)

duplicator.RegisterEntityModifier("VehicleMemDupe", function(client, ent, data)
    table.Merge(ent, data)
end)

-- ---------------------------------------------------------------------------
-- Public spawn API
-- ---------------------------------------------------------------------------

--- Admin-gated spawn entry points exposed for other spawnmenu code (the creator tool); each is documented at its definition above.
---@realm server
marauth.spawnmenu.SpawnSENT    = Spawn_SENT
marauth.spawnmenu.SpawnVehicle = Spawn_Vehicle
marauth.spawnmenu.SpawnNPC     = Spawn_NPC
marauth.spawnmenu.SpawnWeapon  = Spawn_Weapon
marauth.spawnmenu.SpawnModel   = CCSpawn
