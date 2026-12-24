include("shared.lua")

--- Use-key prompt reflecting the container's networked lock state.
---@realm client
---@return string key
---@return string label
function ENT:GetUseText()
    if ( self:GetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false) ) then
        return "+use", marauth.language:Get("entities.lootable.use.force_open")
    end

    return "+use", marauth.language:Get("entities.lootable.use.search")
end

--- Look-at nameplate dataset consumed by `marauth.nameplate`. The name mirrors the registered lootable type through NW2 (with `ENT.PrintName` as the fallback for unregistered props) and the subtitle reflects the locked / searched state.
---@realm client
---@param client Player Local player looking at the container.
---@return table Nameplate fields: name, subtitle, icon, color, subtitleColor.
function ENT:GetNameplate(client)
    local name = self:GetNW2String(MARAUTH_LOOTABLE_NW_NAME, "")
    if ( name == "" ) then
        name = self.PrintName and language.GetPhrase(self.PrintName) or marauth.language:Get("entities.lootable.container")
    end

    name = marauth.language:Translate(name)

    local subtitle = marauth.language:Get("entities.lootable.state.lootable")
    local requirement = marauth.lootable:GetRequirementText(self, client or LocalPlayer())
    if ( requirement ) then
        subtitle = requirement
    elseif ( self:GetNW2Bool(MARAUTH_LOOTABLE_NW_LOCKED, false) ) then
        subtitle = marauth.language:Get("entities.lootable.state.locked")
    elseif ( self:GetNW2Int(MARAUTH_LOOTABLE_NW_NEXT_REFILL, 0) > os.time() ) then
        subtitle = marauth.language:Get("entities.lootable.state.searched")
    end

    return {
        name          = name,
        subtitle      = subtitle,
        icon          = MARAUTH_MATERIAL_ICON_BOX,
        color         = MARAUTH_COLOR_WHITE,
        subtitleColor = MARAUTH_COLOR_GRAY_LIGHT,
    }
end
