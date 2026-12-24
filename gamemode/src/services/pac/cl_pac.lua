--- Client-side part rendering: reconciles what is attached against what the server says should be, through PAC3 when it is installed and through a bone-following clientside model when it is not.
---@realm client

-- What is currently attached, keyed by SteamID64 then part id. Each entry records how the part was realised so the reconcile can take it back off the same way it put it on, and which player model it was resolved against so a model swap rebuilds the bone binding instead of leaving a part welded to a bone index that has moved.
marauth.pac.applied = marauth.pac.applied or {}

local CATEGORY = "@pac.category.appearance"

marauth.option:Add("pac.enabled", "boolean", true, {
    networked = false,
    category = CATEGORY,
    name = "@pac.option.enabled",
    OnChanged = function()
        marauth.pac:Sweep()
    end,
})

marauth.option:Add("pac.firstPerson", "boolean", false, {
    networked = false,
    category = CATEGORY,
    name = "@pac.option.firstPerson",
    OnChanged = function()
        marauth.pac:Sweep()
    end,
})

local function appliedFor(client)
    local steamID = client:SteamID64()
    marauth.pac.applied[steamID] = marauth.pac.applied[steamID] or {}

    return marauth.pac.applied[steamID]
end

local HEAD_BONE = "ValveBiped.Bip01_Head1"

-- Whether the local player's head is scaled away because the camera sits inside it, as in a pose or the third-person head camera. Their body is drawn then, so `ShouldDrawLocalPlayer` alone does not tell that this is their own view.
local function isHeadHidden(client)
    local bone = client:LookupBone(HEAD_BONE)

    return bone != nil and client:GetManipulateBoneScale(bone):IsZero()
end

--- Whether the local viewer should see `part` on `client` at this moment. Everything the server says is worn is worn; this is only about the wearer's own camera, where a part sitting on the face is a wall of geometry rather than a costume.
---@realm client
---@param client Player Wearer.
---@param part table Registered part.
---@return boolean bVisible
function marauth.pac:IsVisible(client, part)
    if ( !marauth.option:Get("pac.enabled", true) ) then return false end
    if ( !part.bHideInFirstPerson and !part.bAlwaysHideInFirstPerson ) then return true end
    if ( client != LocalPlayer() ) then return true end
    if ( !part.bAlwaysHideInFirstPerson and marauth.option:Get("pac.firstPerson", false) ) then return true end

    return client:ShouldDrawLocalPlayer() and !isHeadHidden(client)
end

--- Whether `partID` is actually realised on `client` right now, by either renderer. The honest test for "is this on screen", as distinct from `:IsVisible` (which answers whether it *should* be) and from `PLAYER:HasPacPart` (which answers what the server says is worn). Anything drawing an effect off a part should ask this, so the effect cannot outlive the thing it comes from.
---@realm client
---@param client Player Wearer.
---@param partID string Registered part id.
---@return boolean bApplied
function marauth.pac:IsApplied(client, partID)
    if ( !IsValid(client) or !isstring(partID) ) then return false end

    local applied = self.applied[client:SteamID64()]

    return istable(applied) and applied[partID] != nil
end

-- Hands the compiled tree to PAC3. `pac.SetupENT` is what installs the attach methods on an entity, and a part handed over before it has run is dropped rather than queued, so a first attempt that finds no method sets the entity up and leaves the attach to the next sweep.
local function attachThroughPac(client, part)
    if ( !isfunction(client.AttachPACPart) ) then
        pac.SetupENT(client)
        return false
    end

    client:AttachPACPart(marauth.pac:BuildOutfit(part))

    return true
end

local function detachThroughPac(client, part)
    if ( !isfunction(client.RemovePACPart) ) then return end

    client:RemovePACPart(marauth.pac:BuildOutfit(part))
end

--- Returns the world transform of a resolved target on `entity`. Bones come off the bone matrix, attachments off `GetAttachment`; both can legitimately answer nil for an entity whose bones have not been set up this frame, which is why every caller treats nil as "not now" rather than as an error.
---@realm client
---@param entity Entity Entity carrying the target.
---@param target table `{ kind, index }` from `marauth.pac:ResolveTarget`.
---@return Vector|nil position
---@return Angle|nil angles
function marauth.pac:GetTargetTransform(entity, target)
    if ( !IsValid(entity) or !istable(target) ) then return nil end

    if ( target.kind == "attachment" ) then
        local data = entity:GetAttachment(target.index)
        if ( !istable(data) ) then return nil end

        return data.Pos, data.Ang
    end

    local matrix = entity:GetBoneMatrix(target.index)
    if ( !matrix ) then return nil end

    return matrix:GetTranslation(), matrix:GetAngles()
end

--- Returns the world transform of `part` as worn by `entity`: its target's transform with the part's own offset applied. The one place that maths lives, so anything hanging an effect off a part lands exactly where the part is drawn instead of re-deriving it.
---@realm client
---@param entity Entity Wearer.
---@param part table Registered part.
---@param target? table Pre-resolved target, when the caller already has one.
---@return Vector|nil position
---@return Angle|nil angles
function marauth.pac:GetPartTransform(entity, part, target)
    if ( !istable(part) ) then return nil end

    target = target or self:ResolveTarget(entity, part.bone)

    local origin, angles = self:GetTargetTransform(entity, target)
    if ( !origin ) then return nil end

    local fit = self:GetFit(part, entity:GetModel())

    return LocalToWorld(fit.position, fit.angles, origin, angles)
end

--- Sizes a part's model for the wearer it is fitted to: the fit's uniform scale, then its per-axis stretch when it has one.
---@realm client
---@param entity Entity The part's clientside model.
---@param part table Registered part.
---@param model? string Wearer model path.
function marauth.pac:SizePart(entity, part, model)
    local fit = self:GetFit(part, model)

    entity:SetModelScale(fit.scale, 0)

    if ( fit.stretch ) then
        local matrix = Matrix()
        matrix:Scale(fit.stretch)
        entity:EnableMatrix("RenderMultiply", matrix)
    else
        entity:DisableMatrix("RenderMultiply")
    end
end

--- Writes a fallback part's world transform from the target it follows. Returns false when the wearer's transform cannot be read yet, which happens for a player who is not being rendered this frame.
---@realm client
---@param client Player Wearer.
---@param entry table The applied-part record, carrying the resolved target.
---@param part table Registered part.
---@return boolean bPlaced
function marauth.pac:PlaceFallback(client, entry, part)
    local position, angles = self:GetPartTransform(client, part, entry.target)
    if ( !position ) then return false end

    entry.entity:SetPos(position)
    entry.entity:SetAngles(angles)

    return true
end

-- Builds the framework's own realisation of a part: an unparented clientside model whose transform is written from the wearer's bone or attachment every frame. Deliberately NOT `SetParent` + `FollowBone`: that call adds `EF_FOLLOWBONE`, which locks the entity to the bone's own transform and discards its local offset, so every part would sit exactly on the bone origin no matter what position and angles it declared. Doing the transform by hand is the only way the declared offset is honoured, and it also makes attachment targets possible, which parenting to a bone cannot express. Returns nil when the wearer's model offers the part's target as neither a bone nor an attachment, which leaves the part unattached rather than pinned to the origin.
local function attachFallback(client, part)
    local target = marauth.pac:ResolveTarget(client, part.bone)
    if ( !target ) then return nil end

    local bTranslucent = part.alpha < 1
    local entity = ClientsideModel(part.model, bTranslucent and RENDERGROUP_TRANSLUCENT or RENDERGROUP_OPAQUE)
    if ( !IsValid(entity) ) then return nil end

    marauth.pac:SizePart(entity, part, client:GetModel())
    entity:SetSkin(part.skin)

    if ( bTranslucent or part.color ) then
        local color = part.color or color_white

        entity:SetRenderMode(RENDERMODE_TRANSALPHA)
        entity:SetColor(Color(color.r, color.g, color.b, part.alpha * 255))
    end

    return entity, target
end

--- Attaches `partID` to `client` and records how. No-ops when the part is unknown or when neither renderer could realise it, in which case the sweep tries again: which is what covers PAC3 still starting up and a player entity whose model has not arrived yet.
---@realm client
---@param client Player Wearer.
---@param partID string Registered part id.
function marauth.pac:Apply(client, partID)
    local part = self:Get(partID)
    if ( !part ) then return end

    local applied = appliedFor(client)
    if ( applied[partID] ) then return end

    if ( self:IsAvailable() ) then
        if ( !attachThroughPac(client, part) ) then return end

        applied[partID] = { bPac = true, playerModel = client:GetModel() }
        return
    end

    if ( MARAUTH_CONFIG_PAC_FALLBACK == false ) then return end

    local entity, target = attachFallback(client, part)
    if ( !IsValid(entity) ) then return end

    local entry = { entity = entity, target = target, playerModel = client:GetModel() }
    applied[partID] = entry

    self:PlaceFallback(client, entry, part)
end

--- Detaches `partID` from `client`, taking it off through whichever renderer put it on. Requires a wearer who is still here; a departed one is cleaned up by the sweep instead, which can free the clientside models without needing the entity the bookkeeping is keyed by.
---@realm client
---@param client Player Wearer.
---@param partID string Registered part id.
function marauth.pac:Unapply(client, partID)
    if ( !IsValid(client) ) then return end

    local applied = appliedFor(client)
    local entry = applied[partID]
    if ( !entry ) then return end

    applied[partID] = nil

    if ( IsValid(entry.entity) ) then
        entry.entity:Remove()
        return
    end

    if ( !entry.bPac or !IsValid(client) ) then return end

    local part = self:Get(partID)
    if ( !part ) then return end

    detachThroughPac(client, part)
end

--- Brings `client`'s attached parts in line with the set the server published. Also rebuilds any part whose binding was resolved against a model the wearer is no longer using, since a bone index does not survive a model swap.
---@realm client
---@param client Player Wearer to reconcile.
function marauth.pac:Reconcile(client)
    if ( !marauth.util:IsValidPlayer(client) or !IsValid(client) ) then return end

    local applied = appliedFor(client)
    local desired = client:GetSyncVar(MARAUTH_PAC_SYNCVAR_PARTS, nil)
    if ( !istable(desired) ) then desired = {} end

    local model = client:GetModel()

    for partID, entry in pairs(applied) do
        local part = self:Get(partID)

        if ( !desired[partID] or !part or !self:IsVisible(client, part) ) then
            self:Unapply(client, partID)
        elseif ( entry.playerModel != model or ( !entry.bPac and !IsValid(entry.entity) ) ) then
            self:Unapply(client, partID)
        end
    end

    for partID in pairs(desired) do
        local part = self:Get(partID)
        if ( part and self:IsVisible(client, part) ) then
            self:Apply(client, partID)
        end
    end
end

--- Reconciles every player, and drops the bookkeeping of any who have left. This is the load-bearing half of the design rather than a safety net: the bulk SyncVar push a joining client receives raises no per-key event, PAC3 finishes its own startup on its own schedule, and a player entity can enter the world well after the parts they are wearing were published, so all three are covered by asking the question again instead of by trying to order the answers.
---@realm client
function marauth.pac:Sweep()
    for steamID, applied in pairs(self.applied) do
        local client = marauth.util:GetPlayerBySteamID64(steamID)
        if ( IsValid(client) ) then continue end

        for partID, entry in pairs(applied) do
            if ( IsValid(entry.entity) ) then
                entry.entity:Remove()
            end

            applied[partID] = nil
        end

        self.applied[steamID] = nil
    end

    for _, client in player.Iterator() do
        self:Reconcile(client)
    end
end

--- Re-places every fallback part from its wearer's current bone matrix. Runs inside the render pass, where the bone cache is current for anyone actually on screen; a wearer whose bones cannot be read this frame keeps last frame's transform rather than snapping to the origin. A player wearing nothing is passed over before they are even looked up, since the bookkeeping holds an entry for everyone and this runs on every render pass of every frame.
---@realm client
function marauth.pac:UpdateTransforms()
    for steamID, applied in pairs(self.applied) do
        if ( next(applied) == nil ) then continue end

        local client = marauth.util:GetPlayerBySteamID64(steamID)
        if ( !IsValid(client) ) then continue end

        for partID, entry in pairs(applied) do
            if ( entry.bPac or !IsValid(entry.entity) ) then continue end

            local part = self:Get(partID)
            if ( part ) then
                self:PlaceFallback(client, entry, part)
            end
        end
    end
end

hook.Add("EntitySyncVarChanged", "marauth.pac.reconcile", function(entity, var)
    if ( var != MARAUTH_PAC_SYNCVAR_PARTS ) then return end

    marauth.pac:Reconcile(entity)
end)

hook.Add("PreDrawOpaqueRenderables", "marauth.pac.transform", function(bDepth, bSkybox)
    if ( bSkybox ) then return end

    marauth.pac:UpdateTransforms()
end)

timer.Create("marauth.pac.sweep", MARAUTH_PAC_SWEEP_INTERVAL, 0, function()
    marauth.pac:Sweep()
end)
