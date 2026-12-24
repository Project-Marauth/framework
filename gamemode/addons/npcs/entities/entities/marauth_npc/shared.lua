ENT.Type            = "anim"
ENT.Base            = "base_gmodentity"
ENT.PrintName       = "Marauth NPC"
ENT.Category        = "Marauth"
ENT.Spawnable       = false
ENT.AdminOnly       = true
ENT.AutomaticFrameAdvance = true

ENT.DefaultModel = "models/humans/group01/male_07.mdl"

--- Returns the registration record bound to this entity.
---@realm shared
---@return table|nil
function ENT:GetRecord()
    if ( CLIENT and marauth.builder and marauth.builder.DecodeValue ) then
        local projection = self:GetSyncVar("npcRecord")

        if ( istable(projection) ) then
            local authored = marauth.builder:DecodeValue(projection)
            local record = table.Copy(marauth.npc:GetDefinition(authored.defKey) or {})
            table.Merge(record, authored)
            return record
        end
    end

    local id = self:GetSyncVar("npcId", "")
    if ( id != "" ) then
        local record = marauth.npc:Get(id)
        if ( istable(record) ) then return record end
    end

    local defKey = self:GetSyncVar("npcDef", "")
    if ( defKey != "" ) then
        return marauth.npc:GetDefinition(defKey)
    end

    return nil
end

--- Returns the type plugin owning this NPC's behavior.
---@realm shared
---@return table|nil
function ENT:GetTypeDef()
    local record = self:GetRecord()
    if ( !istable(record) ) then return nil end

    return marauth.npc:GetType(record.type or "")
end

--- Convenience accessor for the NPC's display name.
---@realm shared
---@return string
function ENT:GetDisplayName()
    return marauth.npc:GetDisplayName(self:GetRecord())
end

--- Convenience accessor for the NPC's display description.
---@realm shared
---@return string
function ENT:GetDisplayDescription()
    return marauth.npc:GetDisplayDescription(self:GetRecord())
end

--- Convenience accessor for the NPC's +use prompt. Passes the entity along so type plugins can resolve live state (e.g. dispenser availability) when building the phrase.
---@realm shared
---@return string
function ENT:GetDisplayPhrase()
    return marauth.npc:GetDisplayPhrase(self:GetRecord(), self)
end

if ( CLIENT ) then
    --- Look-at nameplate dataset consumed by `marauth.nameplate`.
    ---@realm client
    ---@param client Player Local player looking at the NPC.
    ---@return table Nameplate fields: name, subtitle, icon, color, subtitleColor, offset.
    function ENT:GetNameplate(client)
        local record = self:GetRecord()
        local typeDef = self:GetTypeDef()

        local subtitle = marauth.language:Translate(self:GetDisplayDescription())
        if ( subtitle == "" and typeDef ) then subtitle = marauth.language:Translate(typeDef.label) end
        if ( marauth.npc:IsLocked(record) ) then subtitle = marauth.language:Get("npcs.nameplate.offline") end

        return {
            name          = marauth.language:Translate(self:GetDisplayName() or "@npcs.unknown"),
            subtitle      = subtitle != "" and subtitle or marauth.language:Get("npcs.unknown"),
            icon          = marauth.npc:GetDisplayIcon(record) or MARAUTH_NAMEPLATE_DEFAULT_ICON,
            color         = marauth.npc:GetDisplayColor(record),
            subtitleColor = MARAUTH_COLOR_WHITE,
            offset        = Vector(8, 0, 0),
        }
    end
end
