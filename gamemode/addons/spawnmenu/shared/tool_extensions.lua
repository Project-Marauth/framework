--- Sandbox-compatible methods that extend the existing `marauth.tool.meta` for tools that expect the full Sandbox `ToolObj` interface. The base meta lives in `src/services/tool/sh_meta.lua`; these additions cover everything Sandbox stools use beyond the Helix-derived core.
---@class marauth.tool.meta
---@realm shared

local TOOL = marauth.tool.meta

--- Refreshes the tool's stage counter to match the current number of stored objects.
---@realm shared
function TOOL:UpdateData()
    self:SetStage(self:NumObjects())
end

--- Sets the tool's networked stage counter (server-only; no-op on the client).
---@realm shared
---@param i number Stage index to store.
function TOOL:SetStage(i)
    if ( SERVER ) then
        self:GetWeapon():SetNWInt("Stage", i)
    end
end

--- Returns the tool's current networked stage counter.
---@realm shared
---@return number stage Current stage index, or 0 if unset.
function TOOL:GetStage()
    return self:GetWeapon():GetNWInt("Stage", 0)
end

--- Sets the tool's networked operation counter (server-only; no-op on the client).
---@realm shared
---@param i number Operation index to store.
function TOOL:SetOperation(i)
    if ( SERVER ) then
        self:GetWeapon():SetNWInt("Op", i)
    end
end

--- Returns the tool's current networked operation counter.
---@realm shared
---@return number operation Current operation index, or 0 if unset.
function TOOL:GetOperation()
    return self:GetWeapon():GetNWInt("Op", 0)
end

--- Releases the ghost entity and resets all stored objects, stage, and operation.
---@realm shared
function TOOL:ClearObjects()
    self:ReleaseGhostEntity()
    self.Objects = {}
    self:SetStage(0)
    self:SetOperation(0)
end

--- Returns the entity stored at the given object slot.
---@realm shared
---@param i number Object slot index.
---@return Entity ent Stored entity, or NULL if the slot is empty.
function TOOL:GetEnt(i)
    if ( !self.Objects[i] ) then return NULL end

    return self.Objects[i].Ent
end

--- Returns the world-space position of the stored object at the given slot.
---@realm shared
---@param i number Object slot index.
---@return Vector pos World-space position of the stored object.
function TOOL:GetPos(i)
    if ( self.Objects[i].Ent:EntIndex() == 0 ) then
        return self.Objects[i].Pos
    end

    if ( IsValid(self.Objects[i].Phys) ) then
        return self.Objects[i].Phys:LocalToWorld(self.Objects[i].Pos)
    end

    return self.Objects[i].Ent:LocalToWorld(self.Objects[i].Pos)
end

--- Returns the entity-local position of the stored object at the given slot.
---@realm shared
---@param i number Object slot index.
---@return Vector pos Local position relative to the stored entity or physics object.
function TOOL:GetLocalPos(i)
    return self.Objects[i].Pos
end

--- Returns the bone index of the stored object at the given slot.
---@realm shared
---@param i number Object slot index.
---@return number bone Stored bone index.
function TOOL:GetBone(i)
    return self.Objects[i].Bone
end

--- Returns the world-space surface normal of the stored object at the given slot.
---@realm shared
---@param i number Object slot index.
---@return Vector normal World-space normal direction at the stored object.
function TOOL:GetNormal(i)
    if ( self.Objects[i].Ent:EntIndex() == 0 ) then
        return self.Objects[i].Normal
    end

    local norm

    if ( IsValid(self.Objects[i].Phys) ) then
        norm = self.Objects[i].Phys:LocalToWorld(self.Objects[i].Normal)
    else
        norm = self.Objects[i].Ent:LocalToWorld(self.Objects[i].Normal)
    end

    return norm - self:GetPos(i)
end

--- Returns the physics object of the stored object at the given slot, falling back to the entity's main physics object.
---@realm shared
---@param i number Object slot index.
---@return PhysObj phys Stored physics object, or the entity's main physics object.
function TOOL:GetPhys(i)
    if ( self.Objects[i].Phys == nil ) then
        return self:GetEnt(i):GetPhysicsObject()
    end

    return self.Objects[i].Phys
end

--- Stores an object slot, converting the supplied world-space position and normal to entity-local space.
---@realm shared
---@param i number Object slot index.
---@param ent Entity Entity to store (world entity has EntIndex 0).
---@param pos Vector World-space position to store.
---@param phys PhysObj Physics object to anchor against, or nil to use the entity.
---@param bone number Bone index to store.
---@param norm Vector World-space surface normal to store.
function TOOL:SetObject(i, ent, pos, phys, bone, norm)
    self.Objects[i] = {}
    self.Objects[i].Ent = ent
    self.Objects[i].Phys = phys
    self.Objects[i].Bone = bone
    self.Objects[i].Normal = norm

    if ( ent:EntIndex() == 0 ) then
        self.Objects[i].Phys = nil
        self.Objects[i].Pos = pos
    else
        norm = norm + pos
        if ( IsValid(phys) ) then
            self.Objects[i].Normal = self.Objects[i].Phys:WorldToLocal(norm)
            self.Objects[i].Pos = self.Objects[i].Phys:WorldToLocal(pos)
        else
            self.Objects[i].Normal = self.Objects[i].Ent:WorldToLocal(norm)
            self.Objects[i].Pos = self.Objects[i].Ent:WorldToLocal(pos)
        end
    end
end

--- Returns how many objects the tool currently has stored (stage count on the client, table length on the server).
---@realm shared
---@return number count Number of stored objects.
function TOOL:NumObjects()
    if ( CLIENT ) then
        return self:GetStage()
    end

    return #self.Objects
end

--- Reads a boolean client convar for this tool's mode, returning a default when the owner is invalid.
---@realm shared
---@param property string Convar suffix appended to the tool mode (e.g. "mode_<property>").
---@param default any Fallback value coerced to a boolean when the owner is invalid.
---@return boolean value Resolved boolean convar value.
function TOOL:GetClientBool(property, default)
    local owner = self:GetOwner()
    if ( !IsValid(owner) ) then return tobool(default) end

    return math.floor(owner:GetInfoNum(self:GetMode() .. "_" .. property, tonumber(default) or 0)) != 0
end

--- Creates a translucent, non-solid ghost preview entity for the tool, respecting singleplayer/prediction realm rules.
---@realm shared
---@param model string Model path to preview.
---@param pos Vector Initial spawn position.
---@param angle Angle Initial spawn angles.
function TOOL:MakeGhostEntity(model, pos, angle)
    util.PrecacheModel(model)

    if ( SERVER and !game.SinglePlayer() ) then return end
    if ( CLIENT and game.SinglePlayer() ) then return end

    if ( !IsFirstTimePredicted() ) then return end

    self:ReleaseGhostEntity()

    if ( !util.IsValidProp(model) ) then return end

    if ( CLIENT ) then
        self.GhostEntity = ents.CreateClientProp(model)
    else
        self.GhostEntity = ents.Create("prop_physics")
    end

    if ( !IsValid(self.GhostEntity) ) then
        self.GhostEntity = nil
        return
    end

    self.GhostEntity:SetModel(model)
    self.GhostEntity:SetPos(pos)
    self.GhostEntity:SetAngles(angle)
    self.GhostEntity:Spawn()

    self.GhostEntity:PhysicsDestroy()
    self.GhostEntity:SetMoveType(MOVETYPE_NONE)
    self.GhostEntity:SetNotSolid(true)
    self.GhostEntity:SetRenderMode(RENDERMODE_TRANSCOLOR)
    self.GhostEntity:SetColor(Color(255, 255, 255, 150))

    self.GhostEntity.DoNotDuplicate = true
    self.GhostEntity.IsToolGhost = true
end

--- Creates a ghost preview entity matching an existing entity's model, position, and angles.
---@realm shared
---@param ent Entity Entity whose model and pose seed the ghost.
function TOOL:StartGhostEntity(ent)
    if ( SERVER and !game.SinglePlayer() ) then return end
    if ( CLIENT and game.SinglePlayer() ) then return end

    self:MakeGhostEntity(ent:GetModel(), ent:GetPos(), ent:GetAngles())
end

--- Repositions and re-aligns the active ghost entity to the owner's current aim trace.
---@realm shared
function TOOL:UpdateGhostEntity()
    if ( self.GhostEntity == nil ) then return end
    if ( !IsValid(self.GhostEntity) ) then self.GhostEntity = nil return end

    local trace = self:GetOwner():GetEyeTrace()
    if ( !trace.Hit ) then return end

    local Ang1, Ang2 = self:GetNormal(1):Angle(), (trace.HitNormal * -1):Angle()
    local TargetAngle = self:GetEnt(1):AlignAngles(Ang1, Ang2)

    self.GhostEntity:SetPos(self:GetEnt(1):GetPos())
    self.GhostEntity:SetAngles(TargetAngle)

    local TranslatedPos = self.GhostEntity:LocalToWorld(self:GetLocalPos(1))
    local TargetPos = trace.HitPos + (self:GetEnt(1):GetPos() - TranslatedPos) + trace.HitNormal

    self.GhostEntity:SetPos(TargetPos)
end

if ( CLIENT ) then
    --- Clears and rebuilds this tool's spawnmenu control panel via its BuildCPanel function. A panel the spawnmenu has not built yet is left alone: `spawnmenu.ActivateTool` fills any panel it finds uninitialised, so filling one ahead of it makes it fill a second time and the tool's controls end up on the panel twice.
    ---@realm client
    ---@param ... any Extra arguments forwarded to the tool's BuildCPanel function.
    function TOOL:RebuildControlPanel(...)
        if ( !controlpanel or !controlpanel.Get ) then return end

        local cPanel = controlpanel.Get(self.Mode)
        if ( !cPanel ) then
            marauth.util:PrintWarning("Couldn't find control panel to rebuild for tool: " .. tostring(self.Mode))
            return
        end

        if ( !cPanel:GetInitialized() ) then return end

        cPanel:Clear()

        if ( isfunction(self.BuildCPanel) ) then
            self.BuildCPanel(cPanel, ...)
        end
    end
end
