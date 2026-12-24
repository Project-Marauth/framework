--- Server authority for restyling: who has agreed to be styled by whom, and the write itself.
---@realm server

-- Pending consent, keyed by the SteamID64 of the person being asked. One outstanding request each, so a second stylist asking replaces the first rather than queueing; the value records who asked and when, and both are checked before any style is accepted.
--
-- This table is the whole reason the flow is safe. The reference implementation this replaces took the target as an argument on the styling message and trusted it, which let any client restyle or forcibly shave anyone on the server. Here a stylist can only ever write to a character whose own player put an entry in here first.
marauth.barber.pending = marauth.barber.pending or {}

--- Records that `target` has been asked to let `actor` style them, replacing any earlier request. Returns the expiry so the caller can tell the client how long it has.
---@realm server
---@param actor Player The stylist.
---@param target Player The subject being asked.
function marauth.barber:Request(actor, target)
    self.pending[target:SteamID64()] = {
        actor = actor,
        expires = CurTime() + MARAUTH_BARBER_CONSENT_TIMEOUT,
    }
end

--- Marks a pending request as agreed. Only the target's own client can reach this, which is what makes consent meaningful.
---@realm server
---@param target Player The subject agreeing.
---@return Player|nil actor The stylist they agreed to, or nil when there was no live request.
function marauth.barber:Accept(target)
    local entry = self.pending[target:SteamID64()]
    if ( !istable(entry) ) then return nil end

    self.pending[target:SteamID64()] = nil

    if ( !marauth.util:IsValidPlayer(entry.actor) ) then return nil end
    if ( CurTime() > entry.expires ) then return nil end

    entry.granted = CurTime() + MARAUTH_BARBER_CONSENT_TIMEOUT
    self.granted = self.granted or {}
    self.granted[target:SteamID64()] = entry

    return entry.actor
end

--- Clears any pending or granted request involving `target`, used on refusal and on disconnect.
---@realm server
---@param target Player The subject.
function marauth.barber:Clear(target)
    if ( !IsValid(target) ) then return end

    local steamID = target:SteamID64()
    self.pending[steamID] = nil

    if ( istable(self.granted) ) then
        self.granted[steamID] = nil
    end
end

--- True when `actor` currently holds this target's agreement. Styling your own head needs no agreement; styling anyone else's needs a live, unexpired grant from that exact player.
---@realm server
---@param actor Player The stylist.
---@param target Player The subject.
---@return boolean
function marauth.barber:HasConsent(actor, target)
    if ( actor == target ) then return true end
    if ( !istable(self.granted) ) then return false end

    local entry = self.granted[target:SteamID64()]
    if ( !istable(entry) ) then return false end
    if ( entry.actor != actor ) then return false end
    if ( CurTime() > ( entry.granted or 0 ) ) then return false end

    return true
end

--- Starts a styling request against whoever `client` is looking at. The subject is resolved from the server's own eye trace rather than anything the client sent, so a stylist cannot name someone across the map, and range is checked against that same trace. Shared by the net receiver and the kit's item action so both take exactly one path into the consent flow.
---@realm server
---@param client Player The stylist.
---@return boolean bAsked
---@return string|nil reason `MARAUTH_BARBER_FAIL_*` when the request could not be made.
function marauth.barber:BeginRequest(client)
    if ( !self:HasKit(client) ) then return false, MARAUTH_BARBER_FAIL_NO_KIT end

    local target = client:GetEyeTrace().Entity
    if ( !marauth.util:IsValidPlayer(target) or target == client ) then return false, MARAUTH_BARBER_FAIL_NO_TARGET end
    if ( !istable(target:GetCharacter()) ) then return false, MARAUTH_BARBER_FAIL_NO_TARGET end
    if ( !self:InRange(client, target) ) then return false, MARAUTH_BARBER_FAIL_RANGE end

    self:Request(client, target)

    net.Start("marauth.barber.asked")
        net.WritePlayer(client)
    net.Send(target)

    net.Start("marauth.barber.awaiting")
        net.WritePlayer(target)
    net.Send(client)

    return true
end

--- Writes a validated style onto a character. Re-validates first, so there is exactly one place a style can enter a character regardless of which path asked for it, and then delegates each field to the appearance service's own setter rather than writing `character.data` here: those setters already validate against the model, persist, and re-apply the appearance, so duplicating any of that would only create a second version of it to keep in step. Fires `OnCharacterRestyled(character, actor, style)` once every field is in.
---@realm server
---@param character CHARACTER The character being restyled.
---@param style table `{ hair, beard, hairColor }`.
---@param actor? Player The stylist.
---@return boolean bApplied
---@return string|nil reason
function marauth.barber:Apply(character, style, actor)
    local bValid, reason = self:IsValidStyle(character, style)
    if ( !bValid ) then return false, reason end

    local appearance = marauth.appearance
    local model = character:GetModel()

    if ( appearance:GetHairStyles(model)[1] != nil ) then
        character:SetHairStyle(style.hair)
    end

    if ( appearance:GetBeardStyles(model)[1] != nil ) then
        character:SetBeardStyle(style.beard)
    end

    local color = appearance:ToColor(style.hairColor)
    if ( color ) then
        character:SetHairColor(color)
    end

    hook.Run("OnCharacterRestyled", character, actor, style)

    return true
end
