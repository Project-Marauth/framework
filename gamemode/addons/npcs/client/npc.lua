local ADDON = ADDON

-- One in-flight action at a time, so a double-click cannot submit twice. The guard is cleared by the `npc.result` that action replies with.
marauth.npc.resultPending = false
marauth.npc.resultPendingAt = 0

-- How long a request may stay in flight before the guard gives up on it. A handler that returns no result at all would otherwise leave the guard set for the rest of the session, and every later click on that menu would be discarded in silence, which is a miserable thing to diagnose from the outside. Comfortably longer than any round trip.
local RESULT_TIMEOUT = 5

--- Arms the in-flight guard. Call this immediately before sending an action that replies with a `npc.result`.
---@realm client
function marauth.npc:SetResultPending()
    self.resultPending = true
    self.resultPendingAt = CurTime()
end

--- Whether an action is still in flight. A request older than the timeout is treated as answered, so a missing reply degrades to a usable menu rather than a dead one.
---@realm client
---@return boolean bPending
function marauth.npc:IsResultPending()
    if ( !self.resultPending ) then return false end

    if ( CurTime() - ( self.resultPendingAt or 0 ) > RESULT_TIMEOUT ) then
        self.resultPending = false
        return false
    end

    return true
end

--- Server requested we open this NPC's UI. Look up the type plugin and let it spawn whatever VGUI it wants. Type plugins own their own panel cleanup.
---@realm client
---@param entity Entity The `marauth_npc` entity to open.
---@param payload any Optional type-specific payload forwarded by the server.
local function handleOpen(entity, payload)
    if ( !IsValid(entity) ) then return end

    local record = entity:GetRecord()
    if ( !istable(record) ) then
        marauth.util:PrintWarning("[NPC] open requested for entity with no record")
        return
    end

    local typeDef = marauth.npc:GetType(record.type)
    if ( !typeDef or !isfunction(typeDef.onOpen) ) then
        marauth.util:PrintWarning("[NPC] open requested for type \"" .. tostring(record.type) .. "\" with no onOpen")
        return
    end

    typeDef.onOpen(entity, record, payload)
end

net.Receive("marauth.npc.open", function()
    local entity = net.ReadEntity()
    local payload = net.ReadType()

    handleOpen(entity, payload)
end)

net.Receive("marauth.npc.result", function()
    local bSuccess = net.ReadBool()

    local reason
    if ( net.ReadBool() ) then
        reason = net.ReadString()
    end

    marauth.npc.resultPending = false

    local menu = marauth.ui.npcMenu
    if ( IsValid(menu) and isfunction(menu.OnResult) ) then
        menu:OnResult(bSuccess, reason)
    end

    if ( bSuccess ) then
        hook.Run("OnNpcInteractionSuccess")
        ADDON.startTime = CurTime()
        return
    end

    marauth.client:Notify(tostring(reason or "@npcs.result.failed"), MARAUTH_TYPE_ALERT)
    hook.Run("OnNpcInteractionFailure", reason)
end)

ADDON.startTime   = 0
ADDON.holdTime    = 1
ADDON.fadeOutTime = 1

function ADDON:HUDPaint()
    if ( self.startTime + self.holdTime + self.fadeOutTime < CurTime() ) then return end

    local elapsed = CurTime() - self.startTime
    local alpha   = 255

    if ( elapsed >= self.holdTime ) then
        alpha = 255 - ( ( elapsed - self.holdTime ) / self.fadeOutTime ) * 255
        if ( alpha < 0 ) then alpha = 0 end
    end

    marauth.render.Draw(0, 0, 0, ScrW(), ScrH(), ColorAlpha(MARAUTH_COLOR_WHITE, alpha))
    marauth.render.DrawMaterial(0, 0, 0, ScrW(), ScrH(), ColorAlpha(MARAUTH_COLOR_BLACK, alpha), MARAUTH_MATERIAL_VIGNETTE, 0)
end
