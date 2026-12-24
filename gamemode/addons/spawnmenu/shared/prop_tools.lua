--- Sandbox-globals shim: the stools (camera, balloon, dynamite, hoverball, lamp, light, emitter, button, physprop, thruster, wheel) call `DoPropSpawnedEffect` / `CheckPropSolid` as plain globals. Sandbox defines them in `gamemode/prop_tools.lua`; we mirror them here so the verbatim stool ports don't need patching.
---@realm shared

--- Triggers the "spawned" particle effect on a prop. Skipped while `DisablePropCreateEffect` is truthy (the duplicator tool sets it during a paste to suppress effect spam).
---@realm shared
---@param ent Entity Prop to flag for the spawn effect.
function DoPropSpawnedEffect(ent)
    if ( DisablePropCreateEffect ) then return end
    if ( !IsValid(ent) ) then return end
    if ( !ent.SetSpawnEffect ) then return end

    ent:SetSpawnEffect(true)
end

--- Traces an entity against itself; if it's overlapping geometry, swaps to a non-solid collision group and retries 0.5s later. Used by tools that spawn props which may temporarily intersect the world (axis, ballsocket, etc.).
---@realm shared
---@param ent Entity Prop to test and assign a collision group to.
---@param solidtype number Collision group to apply once the prop is clear of geometry.
---@param nonsolidtype number Collision group to apply while the prop is overlapping geometry.
---@param SolidCallback? function Called with `ent` once it settles into the solid collision group.
function CheckPropSolid(ent, solidtype, nonsolidtype, SolidCallback)
    if ( !IsValid(ent) ) then return end

    local trace = { start = ent:GetPos(), endpos = ent:GetPos(), filter = ent }
    local tr = util.TraceEntity(trace, ent)

    if ( tr.Hit ) then
        ent:SetCollisionGroup(nonsolidtype)
        timer.Simple(0.5, function() CheckPropSolid(ent, solidtype, nonsolidtype, SolidCallback) end)
        return
    end

    ent:SetCollisionGroup(solidtype)

    if ( SolidCallback ) then
        SolidCallback(ent)
    end
end
