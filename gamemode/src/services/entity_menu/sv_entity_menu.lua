marauth.entityMenu.sessions = marauth.entityMenu.sessions or {}
marauth.entityMenu.held = marauth.entityMenu.held or {}
marauth.entityMenu.nextToken = marauth.entityMenu.nextToken or 0

--- Sends a private result bound to its originating menu, including asynchronous action completions.
---@param client Player Recipient.
---@param title string Result heading.
---@param text string Result body.
---@param token? number Originating action session token.
function marauth.entityMenu:Result(client, title, text, token)
    if ( !IsValid(client) ) then return end

    net.Start("marauth.entityMenu.result")
        net.WriteString(title)
        net.WriteBool(text != nil)
        if ( text != nil ) then
            net.WriteString(text)
        end
        net.WriteBool(token != nil)
        if ( token != nil ) then
            net.WriteUInt(token, 32)
        end
    net.Send(client)
end

--- Captures both character identities so a session cannot follow a character switch.
---@param client Player Acting player.
---@param target Entity Target entity.
---@return table
function marauth.entityMenu:Capture(client, target)
    local targetCharacter = target:IsPlayer() and target:GetCharacter() or nil

    return {
        bEntityMenu = true,
        target = target,
        character = client:GetCharacter(),
        targetCharacter = targetCharacter,
    }
end

--- Revalidates a captured session, including its original character objects.
---@param client Player Acting player.
---@param context table Captured identities.
---@return boolean
function marauth.entityMenu:IsCurrent(client, context)
    if ( !self:CanReach(client, context.target) or client:GetCharacter() != context.character ) then return false end
    if ( context.target:IsPlayer() and context.target:GetCharacter() != context.targetCharacter ) then return false end

    return true
end

--- Opens a server-issued session containing only currently authorized actions. A `CanPlayerOpenEntityMenu(client, target)` listener returns false to keep the menu shut for a player whose hands or eyes are somewhere else, such as one looking through a device.
---@param client Player Acting player.
---@param context table Captured identities.
function marauth.entityMenu:Open(client, context)
    if ( !self:IsCurrent(client, context) ) then return end
    if ( hook.Run("CanPlayerOpenEntityMenu", client, context.target) == false ) then return end

    local choices = {}
    for id, definition in pairs(self.actions) do
        if ( !self:HasModifier(client, definition) or !definition.Supports(client, context.target) or !definition.CanRun(client, context.target) ) then continue end

        choices[#choices + 1] = {
            id = id,
            label = isfunction(definition.Label) and definition.Label(client, context.target) or definition.Label or id,
            order = definition.order or 50,
            description = definition.description,
            data = isfunction(definition.GetData) and definition.GetData(client, context.target) or nil,
        }
    end

    table.sort(choices, function(first, second)
        if ( first.order == second.order ) then return first.id < second.id end

        return first.order < second.order
    end)

    if ( #choices == 0 ) then return end

    self.nextToken = self.nextToken + 1
    context.token = self.nextToken
    context.expires = CurTime() + 60
    context.allowed = {}
    for i = 1, #choices do context.allowed[choices[i].id] = true end

    self.sessions[client] = context

    net.Start("marauth.entityMenu.open")
        net.WriteEntity(context.target)
        net.WriteUInt(context.token, 32)
        net.WriteUInt(context.character:GetID(), 32)
        net.WriteUInt(context.targetCharacter and context.targetCharacter:GetID() or 0, 32)
        net.WriteTable(choices, true)
    net.Send(client)
end

--- Checks the hold against release, aim changes, and captured identities.
---@param client Player Acting player.
---@param context table Captured identities.
---@return boolean
function marauth.entityMenu:CheckHold(client, context)
    return client:KeyDown(IN_USE) and self:GetAimTarget(client) == context.target and self:IsCurrent(client, context)
end

--- Completes a hold only while it is still valid.
---@param client Player Acting player.
---@param context table Captured identities.
function marauth.entityMenu:CompleteHold(client, context)
    if ( !self:CheckHold(client, context) ) then return end

    self:Open(client, context)
end

--- Opens the menu once per physical use press and reserves supported targets from ordinary Use; players who chose a hold time get a timed dial that opens the menu only if they keep holding Use on the same target.
---@param client Player Acting player.
function marauth.entityMenu:BeginHold(client)
    if ( !IsValid(client) or !client:IsPlayer() ) then return end
    if ( self.held[client] or self.sessions[client] ) then return end

    local target = self:GetAimTarget(client)
    if ( !self:Supports(client, target) ) then return end
    if ( hook.Run("CanPlayerOpenEntityMenu", client, target) == false ) then return end

    self.held[client] = true
    if ( !self:CanReach(client, target) or marauth.interaction.active[client:SteamID64()] ) then return end

    local context = self:Capture(client, target)
    local holdTime = self:GetHoldTime(client)
    if ( holdTime <= 0 ) then
        self:CompleteHold(client, context)
        return
    end

    marauth.interaction:Begin(client, {
        duration = holdTime,
        label = "@entitymenu.interact",
        ctx = context,
        onCheck = function(actor, ctx) return self:CheckHold(actor, ctx) end,
        onComplete = function(actor, ctx) self:CompleteHold(actor, ctx) end,
    })
end

--- Consumes a session before executing an authorized action, preventing duplicate submissions.
---@param client Player Acting player.
---@param token number Server-issued token.
---@param id string Registered action id.
---@param input any Optional bounded action input.
function marauth.entityMenu:Execute(client, token, id, input)
    local context = self.sessions[client]
    if ( !context or context.token != token or !isstring(id) or !context.allowed[id] ) then return end

    self.sessions[client] = nil

    if ( context.expires < CurTime() or !self:IsCurrent(client, context) ) then
        net.Start("marauth.entityMenu.close")
        net.Send(client)

        return
    end

    local definition = self.actions[id]
    if ( !definition or !definition.Supports(client, context.target) or !definition.CanRun(client, context.target, input) ) then
        self:Result(client, "@entitymenu.unavailable.title", "@entitymenu.unavailable.body", context.token)
        return
    end

    local bSuccess, reason = pcall(definition.OnRun, client, context.target, input, context)
    if ( !bSuccess ) then
        marauth.util:PrintError("Entity action " .. id .. " failed: " .. tostring(reason))
        self:Result(client, "@entitymenu.failed.title", "@entitymenu.failed.body", context.token)
    end
end

net.Receive("marauth.entityMenu.execute", function(len, client)
    local token = net.ReadUInt(32)
    local id = net.ReadString()
    local input = net.ReadType()

    marauth.entityMenu:Execute(client, token, id, input)
end)

net.Receive("marauth.entityMenu.close", function(len, client)
    local token = net.ReadUInt(32)

    local context = marauth.entityMenu.sessions[client]
    if ( context and context.token == token ) then marauth.entityMenu.sessions[client] = nil end
end)
