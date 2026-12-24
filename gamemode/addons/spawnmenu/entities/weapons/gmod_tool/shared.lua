--- Toolgun SWEP. Stock Sandbox toolgun retained for the spawnmenu addon, with marauth admin gating layered on top.
---@realm shared
SWEP.PrintName    = "#gmod_tool"
SWEP.Author       = "Facepunch"
SWEP.Contact      = ""
SWEP.Purpose      = ""
SWEP.Instructions = ""

SWEP.ViewModel    = "models/weapons/c_toolgun.mdl"
SWEP.WorldModel   = "models/weapons/w_toolgun.mdl"

SWEP.UseHands     = true
SWEP.Spawnable    = true
SWEP.AdminOnly    = true

util.PrecacheModel(SWEP.ViewModel)
util.PrecacheModel(SWEP.WorldModel)

SWEP.ShootSound = Sound("Toolgun.Single")

SWEP.Tool = {}

SWEP.Primary.ClipSize    = -1
SWEP.Primary.DefaultClip = -1
SWEP.Primary.Automatic   = false
SWEP.Primary.Ammo        = "none"

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = "none"

SWEP.CanHolster = true
SWEP.CanDeploy  = true

SWEP.Weight         = 5
SWEP.AutoSwitchTo   = false
SWEP.AutoSwitchFrom = false

function SWEP:ShouldDropOnDie()
    return false
end

function SWEP:InitializeTools()
    local owner = self:GetOwner()

    local temp = {}
    for k, v in pairs(self.Tool) do
        if ( !v.Init ) then continue end

        temp[k] = table.Copy(v)
        temp[k].SWEP = self
        temp[k].Owner = owner
        temp[k].Weapon = self
        temp[k]:Init()
    end

    self.Tool = temp
end

function SWEP:SetupDataTables()
    self:NetworkVar("Entity", 0, "TargetEntity1")
    self:NetworkVar("Entity", 1, "TargetEntity2")
    self:NetworkVar("Entity", 2, "TargetEntity3")
    self:NetworkVar("Entity", 3, "TargetEntity4")
end

function SWEP:CheckLimit(str)
    return self:GetOwner():CheckLimit(str)
end

function SWEP:Initialize()
    self:SetHoldType("revolver")

    self:InitializeTools()

    self.Primary = {
        ClipSize = -1,
        DefaultClip = -1,
        Automatic = false,
        Ammo = "none",
    }

    self.Secondary = {
        ClipSize = -1,
        DefaultClip = -1,
        Automatic = false,
        Ammo = "none",
    }
end

function SWEP:OnRestore()
    self:InitializeTools()
end

function SWEP:Precache()
    util.PrecacheSound(self.ShootSound)
end

function SWEP:GetMode()
    return self.Mode
end

function SWEP:Think()
    if ( CLIENT and self.m_uHolsterFrame == FrameNumber() ) then return end

    local owner = self:GetOwner()
    if ( !owner:IsPlayer() ) then return end

    local curmode = owner:GetInfo("gmod_toolmode")
    self.Mode = curmode

    local tool = self:GetToolObject(curmode)
    if ( !tool ) then return end

    tool:CheckObjects()

    local lastmode = self.current_mode
    self.last_mode = lastmode
    self.current_mode = curmode

    if ( !tool:Allowed() ) then
        if ( lastmode ) then
            local lastmodeObj = self:GetToolObject(lastmode)
            if ( lastmodeObj ) then
                lastmodeObj:ReleaseGhostEntity()
                lastmodeObj:Holster(true)
            end
        end

        return
    end

    if ( lastmode and lastmode != curmode ) then
        local lastmodeObj = self:GetToolObject(lastmode)
        if ( lastmodeObj ) then
            lastmodeObj:ReleaseGhostEntity()
            lastmodeObj:Holster(true)
        end

        tool:Deploy(true)
    end

    self.Primary.Automatic = tool.LeftClickAutomatic or false
    self.Secondary.Automatic = tool.RightClickAutomatic or false
    self.RequiresTraceHit = tool.RequiresTraceHit or true

    tool:Think()
end

--- Plays the toolgun shoot sound, animation, and selection/tracer effects at a hit location.
---@realm shared
---@param hitpos Vector World position the trace hit.
---@param hitnormal Vector Surface normal at the hit position.
---@param entity Entity Entity that was hit.
---@param physbone number Physics bone index of the hit entity.
---@param bFirstTimePredicted boolean Whether this is the first time the shot is predicted.
function SWEP:DoShootEffect(hitpos, hitnormal, entity, physbone, bFirstTimePredicted)
    local owner = self:GetOwner()

    self:EmitSound(self.ShootSound)
    self:SendWeaponAnim(ACT_VM_PRIMARYATTACK)
    owner:SetAnimation(PLAYER_ATTACK1)

    if ( !bFirstTimePredicted ) then return end
    if ( GetConVarNumber("gmod_drawtooleffects") == 0 ) then return end

    local effectdata = EffectData()
    effectdata:SetOrigin(hitpos)
    effectdata:SetNormal(hitnormal)
    effectdata:SetEntity(entity)
    effectdata:SetAttachment(physbone)
    util.Effect("selection_indicator", effectdata)

    local effectTr = EffectData()
    effectTr:SetOrigin(hitpos)
    effectTr:SetStart(owner:GetShootPos())
    effectTr:SetAttachment(1)
    effectTr:SetEntity(self)
    util.Effect("ToolTracer", effectTr)
end

--- Runs the player aim trace used by the toolgun, falling back to a hull trace when the line trace misses an entity.
---@realm shared
---@return table|nil Trace result table, or nil when nothing was hit.
function SWEP:DoToolTrace()
    local owner = self:GetOwner()

    local tr = util.GetPlayerTrace(owner)
    tr.mask = MARAUTH_TOOL_TRACE_MASK
    tr.mins = vector_origin
    tr.maxs = tr.mins
    tr.filter = { owner, owner:GetVehicle() }

    local trace = util.TraceLine(tr)
    if ( !trace.Hit or !IsValid(trace.Entity) ) then
        local hulltrace = util.TraceHull(tr)
        if ( IsValid(hulltrace.Entity) ) then
            trace = hulltrace
        end
    end

    if ( !trace.Hit ) then return end

    return trace
end

--- Server-authoritative gate. Even if the client thinks they have the toolgun, the server checks the privilege before honoring any tool click. Which individual tools are usable is a separate, per-group question answered in the `CanTool` hook.
---@realm shared
---@param client Player Player attempting to use the toolgun.
---@return boolean Whether the player is allowed to use the toolgun.
local function CanUseToolgun(client)
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( CLIENT ) then return true end

    return client:HasPrivilege(MARAUTH_PRIV_TOOLGUN)
end

function SWEP:PrimaryAttack()
    if ( !CanUseToolgun(self:GetOwner()) ) then return end

    local trace = self:DoToolTrace()
    if ( !trace ) then return end

    local tool = self:GetToolObject()
    if ( !tool ) then return end

    tool:CheckObjects()

    if ( !tool:Allowed() ) then return end

    local mode = self:GetMode()
    if ( !hook.Run("CanTool", self:GetOwner(), trace, mode, tool, 1) ) then return end

    if ( SERVER and marauth.builder ) then marauth.builder:BeginToolAction(self:GetOwner(), trace, tool, 1) end
    local bApplied = tool:LeftClick(trace)
    if ( SERVER and marauth.builder ) then marauth.builder:EndToolAction(bApplied) end
    if ( !bApplied ) then return end

    if ( SERVER ) then hook.Run("OnPlayerToolUsed", self:GetOwner(), mode, 1, trace.Entity) end

    self:DoShootEffect(trace.HitPos, trace.HitNormal, trace.Entity, trace.PhysicsBone, IsFirstTimePredicted())
end

function SWEP:SecondaryAttack()
    if ( !CanUseToolgun(self:GetOwner()) ) then return end

    local trace = self:DoToolTrace()
    if ( !trace ) then return end

    local tool = self:GetToolObject()
    if ( !tool ) then return end

    tool:CheckObjects()

    if ( !tool:Allowed() ) then return end

    local mode = self:GetMode()
    if ( !hook.Run("CanTool", self:GetOwner(), trace, mode, tool, 2) ) then return end

    if ( SERVER and marauth.builder ) then marauth.builder:BeginToolAction(self:GetOwner(), trace, tool, 2) end
    local bApplied = tool:RightClick(trace)
    if ( SERVER and marauth.builder ) then marauth.builder:EndToolAction(bApplied) end
    if ( !bApplied ) then return end

    if ( SERVER ) then hook.Run("OnPlayerToolUsed", self:GetOwner(), mode, 2, trace.Entity) end

    self:DoShootEffect(trace.HitPos, trace.HitNormal, trace.Entity, trace.PhysicsBone, IsFirstTimePredicted())
end

function SWEP:Reload()
    if ( !CanUseToolgun(self:GetOwner()) ) then return end

    local owner = self:GetOwner()
    if ( !owner:KeyPressed(IN_RELOAD) ) then return end

    local trace = self:DoToolTrace()
    if ( !trace ) then return end

    local tool = self:GetToolObject()
    if ( !tool ) then return end

    tool:CheckObjects()

    if ( !tool:Allowed() ) then return end

    local mode = self:GetMode()
    if ( !hook.Run("CanTool", owner, trace, mode, tool, 3) ) then return end

    if ( SERVER and marauth.builder ) then marauth.builder:BeginToolAction(owner, trace, tool, 3) end
    local bApplied = tool:Reload(trace)
    if ( SERVER and marauth.builder ) then marauth.builder:EndToolAction(bApplied) end
    if ( !bApplied ) then return end

    if ( SERVER ) then hook.Run("OnPlayerToolUsed", owner, mode, 3, trace.Entity) end

    self:DoShootEffect(trace.HitPos, trace.HitNormal, trace.Entity, trace.PhysicsBone, IsFirstTimePredicted())
end

function SWEP:Holster()
    local toolobj = self:GetToolObject()
    local bCanHolster

    if ( toolobj ) then
        bCanHolster = toolobj:Holster()
        if ( bCanHolster == nil ) then bCanHolster = self.CanHolster end
    else
        bCanHolster = self.CanHolster
    end

    if ( CLIENT and bCanHolster == true ) then self.m_uHolsterFrame = FrameNumber() end

    if ( bCanHolster == true and toolobj ) then toolobj:ReleaseGhostEntity() end

    return bCanHolster
end

function SWEP:OnRemove()
    if ( !self:GetToolObject() ) then return end

    self:GetToolObject():ReleaseGhostEntity()
end

function SWEP:OwnerChanged()
    if ( !self:GetToolObject() ) then return end

    self:GetToolObject():ReleaseGhostEntity()
end

function SWEP:Deploy()
    if ( !self:GetToolObject() ) then return self.CanDeploy end

    self:GetToolObject():UpdateData()

    local bCanDeploy = self:GetToolObject():Deploy()
    if ( bCanDeploy != nil ) then return bCanDeploy end

    return self.CanDeploy
end

--- Returns the active tool object, resolving the current tool mode from the owner when none is given.
---@realm shared
---@param tool? string Tool mode name to look up; defaults to the owner's current mode.
---@return table|false The tool object, or false when the mode has no registered tool.
function SWEP:GetToolObject(tool)
    local mode = tool or self:GetMode()

    if ( !mode ) then
        local owner = self:GetOwner()
        if ( IsValid(owner) and owner:IsPlayer() and ( SERVER or owner == marauth.client ) ) then
            mode = owner:GetInfo("gmod_toolmode")
        end
    end

    if ( !self.Tool[mode] ) then return false end

    return self.Tool[mode]
end

function SWEP:FireAnimationEvent(pos, ang, event, options)
    if ( event == 21 ) then return true end
    if ( event == 5003 ) then return true end
end
