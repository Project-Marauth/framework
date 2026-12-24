---@class marauth.frisk
--- Server half of searching restrained people: the gate, the timed search, the transient record a finished search opens, and the grant that keeps it open. A grant lives exactly as long as the searcher's session on its record; a watch timer ends it the moment the detainee is freed, goes down, changes character or moves out of reach, or the searcher opens something else.
---@realm server
---@field grants table Searcher SteamID64 -> { recordID, body, target, character, searcherCharacter, invID } for every open search.

marauth.frisk.grants = marauth.frisk.grants or {}

local WATCH_TIMER = "frisk.watch"
local WATCH_INTERVAL = 0.5

--- Runs every gate for searching someone: a conscious, unrestrained searcher with a character, a restrained detainee with a character who is not the searcher, eyes within `MARAUTH_CONFIG_FRISK_DISTANCE` of them, and the schema's say through `CanPlayerSearchPlayer(client, target)`. Checked before the search, again when it finishes, and on every message while their belongings are open.
---@realm server
---@param client Player Searching player.
---@param body Entity The detainee, or the unconscious body they lie in.
---@return boolean bAllowed
---@return string|nil reason Refusal for the player when bAllowed is false.
function marauth.frisk:CanSearch(client, body)
    if ( !marauth.util:IsValidPlayer(client) or !marauth.inventory:CanInteract(client) ) then return false, "@frisk.refuse.now" end
    if ( !istable(client:GetCharacter()) ) then return false end
    if ( self:IsRestrained(client) ) then return false, "@frisk.refuse.restrained" end

    local target = self:GetDetainee(body)
    if ( !IsValid(target) or target == client ) then return false, "@frisk.refuse.notrestrained" end
    if ( !istable(target:GetCharacter()) ) then return false end

    if ( client:EyePos():DistToSqr(body:WorldSpaceCenter()) > MARAUTH_CONFIG_FRISK_DISTANCE * MARAUTH_CONFIG_FRISK_DISTANCE ) then
        return false, "@frisk.refuse.far"
    end

    local bAllowed, reason = hook.Run("CanPlayerSearchPlayer", client, target)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or "@frisk.refuse.default"
    end

    return true
end

function marauth.frisk:CanUncuff(client, target)
    if ( !marauth.util:IsValidPlayer(client) or !marauth.inventory:CanInteract(client) ) then return false, "@frisk.refuse.now" end
    if ( !client:GetCharacter() ) then return false end
    if ( self:IsRestrained(client) ) then return false, "@frisk.refuse.restrained" end

    if ( !IsValid(target) or target == client ) then return false, "@frisk.refuse.notrestrained" end
    if ( !target:GetCharacter() ) then return false end

    if ( !self:IsRestrained(target) ) then return false, "@frisk.uncuff.notcuffed" end

    local bAllowed, reason = hook.Run("CanPlayerUncuffPlayer", client, target)
    if ( bAllowed == false ) then
        return false, isstring(reason) and reason or "@frisk.uncuff.default"
    end

    return true
end

--- Whether a search may take a row off the detainee. Issued gear belongs to their role and bound items never leave their owner, the same rows death drops leave alone.
---@realm server
---@param rowID number Row id.
---@param definition table|nil Item definition of that row.
---@return boolean bAllowed
---@return string|nil reason Refusal for the searcher when bAllowed is false.
function marauth.frisk:CanTake(rowID, definition)
    if ( !istable(definition) or definition.permanent or definition.soulBound ) then return false, "@frisk.refuse.take" end
    if ( marauth.item.row:GetData(rowID).bIssued ) then return false, "@frisk.refuse.issued" end

    return true
end

--- Starts the timed search of a detainee, who is told about it since they are standing right there. Fires `OnPlayerSearchStarted(client, target)` once the timer is running; it cannot refuse, use `CanPlayerSearchPlayer` for that.
---@realm server
---@param client Player Searching player.
---@param body Entity The detainee, or the unconscious body they lie in.
function marauth.frisk:BeginSearch(client, body)
    local bAllowed, reason = self:CanSearch(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    local target = self:GetDetainee(body)

    marauth.interaction:Begin(client, {
        duration = MARAUTH_CONFIG_FRISK_DURATION,
        label = "@frisk.interaction.searching",
        color = MARAUTH_COLOR_GRAY,
        cancelOnMovement = true,
        ctx = { body = body, target = target, character = target:GetCharacter() },
        onCheck = function(searcher, ctx)
            if ( !IsValid(ctx.body) or marauth.frisk:GetDetainee(ctx.body) != ctx.target ) then return false end
            if ( ctx.target:GetCharacter() != ctx.character ) then return false end

            return marauth.frisk:CanSearch(searcher, ctx.body) == true
        end,
        onComplete = function(searcher, ctx)
            marauth.frisk:CompleteSearch(searcher, ctx.body, ctx.target)
        end,
    })

    target:Notify("@frisk.notice.searched", MARAUTH_TYPE_ALERT)

    hook.Run("OnPlayerSearchStarted", client, target)
end

--- Finishes a search: the searcher is granted a transient view onto the detainee's bag and the inventory tab opens on it, with the detainee and their equipment and apparel slots on the character side.
---@realm server
---@param client Player Searching player.
---@param body Entity The detainee, or the unconscious body they lie in.
---@param target Player The detainee the search started on.
function marauth.frisk:CompleteSearch(client, body, target)
    local bAllowed, reason = self:CanSearch(client, body)
    if ( !bAllowed ) then
        if ( reason ) then client:Notify(reason, MARAUTH_TYPE_ALERT) end
        return
    end

    if ( self:GetDetainee(body) != target ) then return end

    self:EndSearch(client)

    local character = target:GetCharacter()
    local inventory = character:GetInventory()
    if ( !istable(inventory) or inventory.bAtomicExchange ) then
        client:Notify("@frisk.error.search", MARAUTH_TYPE_ALERT)
        return
    end

    local record = marauth.storage:CreateTransientRecord(MARAUTH_FRISK_STORAGE_TYPE, inventory, { target = target })
    if ( !istable(record) ) then
        client:Notify("@frisk.error.search", MARAUTH_TYPE_ALERT)
        return
    end

    self.grants[client:SteamID64()] = {
        recordID = record:GetID(),
        body = body,
        target = target,
        character = character,
        searcherCharacter = client:GetCharacter(),
        invID = inventory.id,
    }

    if ( !marauth.storage:Open(client, record, { entity = body }) ) then
        self:EndSearch(client)
        return
    end

    client:CreateTimer(WATCH_TIMER, WATCH_INTERVAL, 0, function(searcher)
        marauth.frisk:Watch(searcher)
    end)

    local identity = self:DescribeDetainee(target, client)

    net.Start("marauth.frisk.open")
        net.WriteInt(record:GetID(), 32)
        net.WriteUInt(body:EntIndex(), 32)
        net.WriteTable(identity)
    net.Send(client)

    hook.Run("OnPlayerSearchedPlayer", client, target, record)
end

--- Returns the character a search record looks into, while the detainee is still on it.
---@realm server
---@param record table Search record.
---@return table|nil character
---@return table|nil inventory
local function getRecordCharacter(record)
    local target = record:GetData().target
    local character = IsValid(target) and target:GetCharacter() or nil
    local inventory = istable(character) and character:GetInventory() or nil
    if ( !istable(inventory) or inventory.id != record:GetInvID() ) then return nil end

    return character, inventory
end

--- Returns copies of the detainee's equipment and apparel maps for the searcher's view, shaped like `character.equipment` and `character.apparel`.
---@realm server
---@param record table Search record.
---@return table|nil slots `{ equipment, apparel }`
function marauth.frisk:GetRecordSlots(record)
    local character = getRecordCharacter(record)
    if ( !istable(character) ) then return nil end

    return {
        equipment = table.Copy(istable(character.equipment) and character.equipment or {}),
        apparel = table.Copy(istable(character.apparel) and character.apparel or {}),
    }
end

--- Releases the row in one of the detainee's slots through the inventory's own `ReleaseEquipment` / `ReleaseApparel`, which strip the weapon or recompute their look and honour `canUnequip`. Issued and bound rows were already refused through the type's `CanWithdraw`.
---@realm server
---@param record table Search record.
---@param slotKind string `"equipment"` or `"apparel"`.
---@param slotKey string Slot key.
---@param miscIndex number|nil Misc slot index.
---@return boolean bReleased
---@return string|nil code
---@return string|nil reason
function marauth.frisk:ReleaseRecordSlot(record, slotKind, slotKey, miscIndex)
    local character, inventory = getRecordCharacter(record)
    if ( !istable(character) ) then return false, "NO_CHARACTER" end

    local bReleased, code, reason

    if ( slotKind == "apparel" ) then
        bReleased, code, reason = inventory:ReleaseApparel(character, slotKey)
    else
        bReleased, code, reason = inventory:ReleaseEquipment(character, slotKey, miscIndex)
    end

    if ( !bReleased ) then
        return false, code, code == "UNEQUIP_BLOCKED" and isstring(reason) and reason or "@frisk.refuse.take"
    end

    marauth.character:Save(character)

    return true
end

--- Describes a detainee for the searcher's character side: the name the searcher sees them as, their faction and their class.
---@realm server
---@param target Player Detainee.
---@param viewer Player Searcher.
---@return table identity `{ name, faction, class }`.
function marauth.frisk:DescribeDetainee(target, viewer)
    local character = target:GetCharacter()

    return {
        name = target:GetDisplayName(viewer, "world"),
        faction = target:Team(),
        class = istable(character) and character:GetClass() or 0,
    }
end

--- Whether a grant still describes the search it was made for: the same detainee in the same body with the same character and bag, a searcher still on the character they searched with, and every gate in `CanSearch` still passing.
---@realm server
---@param client Player Searcher.
---@param grant table Grant from `marauth.frisk.grants`.
---@return boolean bCurrent
function marauth.frisk:IsGrantCurrent(client, grant)
    if ( !IsValid(grant.body) or self:GetDetainee(grant.body) != grant.target ) then return false end
    if ( client:GetCharacter() != grant.searcherCharacter ) then return false end

    local character = grant.target:GetCharacter()
    if ( character != grant.character ) then return false end

    local inventory = character:GetInventory()
    if ( !istable(inventory) or inventory.id != grant.invID ) then return false end

    return self:CanSearch(client, grant.body) == true
end

--- Storage `CanAccess` for search records: a grant for this record that is still current. Failing it ends the search, which closes the session on the searcher's screen as well.
---@realm server
---@param client Player Player using the session.
---@param record table Search record.
---@return boolean bAllowed
function marauth.frisk:CanAccessRecord(client, record)
    if ( !marauth.util:IsValidPlayer(client) or !istable(record) ) then return false end

    local grant = self.grants[client:SteamID64()]
    if ( !istable(grant) or grant.recordID != record:GetID() ) then return false end

    if ( !self:IsGrantCurrent(client, grant) ) then
        self:EndSearch(client)
        return false
    end

    return true
end

--- Watch tick for an open search. Storage only rechecks access when the searcher acts, so this is what closes the view when the detainee is uncuffed or walks off while the searcher just looks, or when the searcher's session moved on to another container.
---@realm server
---@param client Player Searcher.
function marauth.frisk:Watch(client)
    local grant = self.grants[client:SteamID64()]
    if ( !istable(grant) ) then
        client:RemoveTimer(WATCH_TIMER)
        return
    end

    local session = marauth.storage.sessions[client:SteamID64()]
    if ( !istable(session) or session.recordID != grant.recordID or !self:IsGrantCurrent(client, grant) ) then
        self:EndSearch(client)
    end
end

--- Ends a searcher's search: the grant goes, the watch stops, and the transient record is forgotten, which closes the session if it is still open. Accepts a Player or a SteamID64 (disconnect cleanup); with `recordID`, only a search of that record ends.
---@realm server
---@param client Player|string Searcher or their SteamID64.
---@param recordID? number Only end the search when it is of this record.
function marauth.frisk:EndSearch(client, recordID)
    local key = isstring(client) and client or ( IsValid(client) and client:SteamID64() or nil )
    if ( !key ) then return end

    local grant = self.grants[key]
    if ( !istable(grant) or ( recordID and grant.recordID != recordID ) ) then return end

    self.grants[key] = nil

    local searcher = isstring(client) and player.GetBySteamID64(client) or client
    if ( IsValid(searcher) ) then
        searcher:RemoveTimer(WATCH_TIMER)
    end

    local record = marauth.storage:GetRecord(grant.recordID)
    if ( istable(record) ) then
        marauth.storage:ForgetTransientRecord(record)
    end
end

--- Ends every search going through a detainee, such as when they leave.
---@realm server
---@param target Player Detainee.
function marauth.frisk:EndSearchesOf(target)
    local searchers = {}
    for steamID, grant in pairs(self.grants) do
        if ( grant.target == target ) then
            searchers[#searchers + 1] = steamID
        end
    end

    for i = 1, #searchers do
        self:EndSearch(searchers[i])
    end
end
