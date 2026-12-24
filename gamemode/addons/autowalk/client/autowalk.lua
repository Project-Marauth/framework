--- Core auto-walk logic: tracks the real movement buttons every frame, snapshots them when the chatbox opens (the chatbox steals keyboard focus, so the engine releases the keys one frame before `StartChat` runs), and replays the snapshot into each move command until the player takes back control.
---@realm client

local bitBand = bit.band
local bitBor = bit.bor

-- Direction buttons drive actual movement; once the chat is closed, pressing any of them hands control back to the player and stops the auto-walk.
local DIRECTION_BUTTONS = bit.bor(IN_FORWARD, IN_BACK, IN_MOVELEFT, IN_MOVERIGHT)

-- Modifier buttons are captured alongside the directions so sprint-, walk- and crouch-walking survive the chatbox, but they never activate or cancel the auto-walk on their own.
local MODIFIER_BUTTONS = bit.bor(IN_SPEED, IN_WALK, IN_DUCK)

-- Full set of buttons a chat-open snapshot may carry.
local TRACKED_BUTTONS = bit.bor(DIRECTION_BUTTONS, MODIFIER_BUTTONS)

-- Requested move magnitude; the engine clamps it to the player's actual max speed, so it only needs to be large enough to always saturate.
local MOVE_SPEED = 10000

--- Returns whether the auto-walk is currently replaying captured buttons.
---@realm client
---@return boolean bActive True while captured movement is being injected into move commands.
function marauth.autowalk:IsActive()
    return self.state.bActive
end

--- Returns the captured button mask currently being replayed.
---@realm client
---@return number buttons Bitfield of `IN_*` buttons, 0 when inactive.
function marauth.autowalk:GetButtons()
    return self.state.buttons
end

--- Master gate: false when auto-walk must not inject movement this frame - option disabled, dead, in a vehicle, observing, the director owning the player, or a `ShouldAutoWalk` hook veto.
---@realm client
---@param client Player Local player.
---@return boolean bCanAutoWalk True when injecting captured movement is allowed.
function marauth.autowalk:CanAutoWalk(client)
    if ( !marauth.option:Get("autowalk.enabled", true) ) then return false end
    if ( !IsValid(client) or !client:Alive() ) then return false end
    if ( IsValid(client:GetVehicle()) ) then return false end
    if ( client:GetObserverMode() != OBS_MODE_NONE ) then return false end

    if ( marauth.director and marauth.director.IsActive and marauth.director:IsActive() ) then return false end

    if ( hook.Run("ShouldAutoWalk", client) == false ) then return false end

    return true
end

--- Begins replaying the given button mask and announces the transition through `OnAutoWalkStarted`.
---@realm client
---@param buttons number Bitfield of `IN_*` buttons to hold.
function marauth.autowalk:Start(buttons)
    if ( self.state.bActive ) then return end

    self.state.buttons = buttons
    self.state.bActive = true

    hook.Run("OnAutoWalkStarted", buttons)
end

--- Stops replaying captured buttons and announces the transition through `OnAutoWalkStopped`.
---@realm client
function marauth.autowalk:Stop()
    if ( !self.state.bActive ) then return end

    self.state.buttons = 0
    self.state.bActive = false

    hook.Run("OnAutoWalkStopped")
end

--- Chat opened: snapshot the tracked buttons from the last real move command and begin auto-walking if a direction key was held. Modifiers alone (only sprint or crouch held) never activate, and the `autowalk.modifiers` option strips them from the snapshot entirely.
---@realm client
function marauth.autowalk:HandleStartChat()
    self.state.bChatOpen = true

    local tracked = marauth.option:Get("autowalk.modifiers", true) and TRACKED_BUTTONS or DIRECTION_BUTTONS
    local held = bitBand(self.state.lastButtons, tracked)
    if ( bitBand(held, DIRECTION_BUTTONS) == 0 ) then return end
    if ( !self:CanAutoWalk(marauth.client) ) then return end

    self:Start(held)
end

--- Chat closed: by default the replay keeps running until the player presses a movement key themselves (handled per move command); with `autowalk.keep` disabled it releases immediately.
---@realm client
function marauth.autowalk:HandleFinishChat()
    self.state.bChatOpen = false

    if ( !marauth.option:Get("autowalk.keep", true) ) then
        self:Stop()
    end
end

--- Per-move-command pass: records the real buttons while the chat is closed (the snapshot source for the next chat open), then merges the captured buttons and their forward/side move values into the command while active. Ends the replay when the gate fails or, after closing the chat, the player presses a direction key (or any tracked key with `autowalk.anykey` enabled).
---@realm client
---@param cmd CUserCmd Active move command.
function marauth.autowalk:HandleCreateMove(cmd)
    local realButtons = cmd:GetButtons()

    if ( !self.state.bChatOpen ) then
        self.state.lastButtons = realButtons
    end

    if ( !self.state.bActive ) then return end

    if ( !self:CanAutoWalk(marauth.client) ) then
        self:Stop()
        return
    end

    local cancelButtons = marauth.option:Get("autowalk.anykey", false) and TRACKED_BUTTONS or DIRECTION_BUTTONS
    if ( !self.state.bChatOpen and bitBand(realButtons, cancelButtons) != 0 ) then
        self:Stop()
        return
    end

    local buttons = self.state.buttons
    cmd:SetButtons(bitBor(realButtons, buttons))

    local forward = 0
    if ( bitBand(buttons, IN_FORWARD) != 0 ) then forward = forward + MOVE_SPEED end
    if ( bitBand(buttons, IN_BACK) != 0 ) then forward = forward - MOVE_SPEED end

    local side = 0
    if ( bitBand(buttons, IN_MOVERIGHT) != 0 ) then side = side + MOVE_SPEED end
    if ( bitBand(buttons, IN_MOVELEFT) != 0 ) then side = side - MOVE_SPEED end

    if ( forward != 0 ) then cmd:SetForwardMove(forward) end
    if ( side != 0 ) then cmd:SetSideMove(side) end
end
