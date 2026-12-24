---@class marauth.frisk
--- Client half: who the inventory tab's character side shows while a detainee's belongings are open.
---@realm client
---@field subject table|nil `{ id, entity, name, faction, class, label, note }` for the detainee last opened, or nil.
marauth.frisk = marauth.frisk or {}

--- Remembers the detainee the server just opened for us, as the server described them.
---@realm client
---@param recordID number Search record id.
---@param body Entity The detainee, or the unconscious body they lie in.
---@param identity table `{ name, faction, class }` from the server.
function marauth.frisk:SetSubject(recordID, body, identity)
    self.subject = {
        id = recordID,
        entity = body,
        name = isstring(identity.name) and marauth.language:Translate(identity.name) or marauth.language:Get("frisk.subject.unknown"),
        faction = tonumber(identity.faction) or 0,
        class = tonumber(identity.class) or 0,
        label = marauth.language:Get("frisk.subject.label"),
        note = marauth.language:Get("frisk.subject.note"),
    }
end

--- Returns the subject while their belongings are still the open search session, and forgets it the moment they are not.
---@realm client
---@return table|nil subject
function marauth.frisk:GetSubject()
    local subject = self.subject
    if ( !istable(subject) ) then return nil end

    local _, recordID = marauth.lootable:GetOpenSession()
    if ( recordID != subject.id ) then
        self.subject = nil
        return nil
    end

    return subject
end
