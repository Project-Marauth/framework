---@class marauth.deathDrops
--- Client half: who the inventory tab's character side shows while a body's belongings are open.
---@realm client
---@field subject table|nil `{ id, entity, name, faction, class, label, note }` for the body last opened, or nil.
marauth.deathDrops = marauth.deathDrops or {}

--- Returns the caption and explanation the character side shows above a searched body, so nobody mistakes the body's slots for their own. Searching your own corpse looks exactly like your own inventory otherwise, since the name, face and clothes all match.
---@realm client
---@param identity table `{ state, bSelf }` from the server.
---@return string label Short caption, letterspaced by the tab.
---@return string note One-line explanation of what the slots show.
local function describeSearch(identity)
    if ( identity.state == MARAUTH_DEATHDROPS_STATE_DOWNED ) then
        return marauth.language:Get("deathdrops.downed.label"), marauth.language:Get("deathdrops.downed.note")
    end

    if ( identity.bSelf == true ) then
        return marauth.language:Get("deathdrops.self.label"), marauth.language:Get("deathdrops.self.note")
    end

    return marauth.language:Get("deathdrops.corpse.label"), marauth.language:Get("deathdrops.corpse.note")
end

--- Remembers the person on a body the server just opened for us, as the server described them.
---@realm client
---@param recordID number Body record id.
---@param body Entity The body.
---@param identity table `{ name, faction, class, state, bSelf }` from the server.
function marauth.deathDrops:SetSubject(recordID, body, identity)
    local label, note = describeSearch(identity)

    self.subject = {
        id = recordID,
        entity = body,
        name = marauth.language:Translate(isstring(identity.name) and identity.name or "@deathdrops.name.unknown"),
        faction = tonumber(identity.faction) or 0,
        class = tonumber(identity.class) or 0,
        label = label,
        note = note,
    }
end

--- Returns the subject while its belongings are still the open search session, and forgets it the moment they are not.
---@realm client
---@return table|nil subject
function marauth.deathDrops:GetSubject()
    local subject = self.subject
    if ( !istable(subject) ) then return nil end

    local _, recordID = marauth.lootable:GetOpenSession()
    if ( recordID != subject.id ) then
        self.subject = nil
        return nil
    end

    return subject
end
