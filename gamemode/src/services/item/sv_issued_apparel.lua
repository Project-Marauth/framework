--- Returns whether this faction parks personal attire while its issued uniform is active.
---@realm server
---@param character Character
---@return boolean
function marauth.item.issued:ShouldStowApparel(character)
    local faction = character:GetFactionTable()
    return istable(faction) and faction.bStowApparel == true
end

--- Collects hidden attire rows across inventory groups for hydration and character deletion.
---@realm server
---@param character Character
---@return table ids
function marauth.item.issued:GetStowedApparelRowIDs(character)
    local ids = {}
    local groups = character:GetStoredSyncVar("issuedApparel", {})
    for _, entry in pairs(groups) do
        for _, rowID in pairs(entry.slots or {}) do
            ids[#ids + 1] = rowID
        end

        for _, rowID in ipairs(entry.spare or {}) do
            ids[#ids + 1] = rowID
        end
    end

    return ids
end

--- Parks original worn rows outside the backpack while on duty and restores them before issuing the next role's gear; displaced personal items remain protected if the backpack is full.
---@realm server
---@param character Character
function marauth.item.issued:ReconcileApparel(character)
    local inventory = character:GetInventory()
    if ( !istable(inventory) ) then return end

    local bStow = self:ShouldStowApparel(character)
    local groups = character:GetStoredSyncVar("issuedApparel", {})
    local key = tostring(inventory:GetID())
    local entry = groups[key] or groups[tonumber(key)]
    if ( !bStow and !istable(entry) ) then return end

    entry = entry or { slots = {}, spare = {} }
    groups[tonumber(key)] = nil
    groups[key] = entry
    character.data.issuedApparel = groups

    if ( bStow and !entry.bActive ) then
        local faction = character:GetFactionTable()
        local keepSlots = faction.issuedApparelKeepSlots or {}
        for slotKey, _, rowID, data in character:IterApparel() do
            if ( !keepSlots[slotKey] and !(data and data.bIssued) ) then
                entry.slots[slotKey] = rowID
                character:SetApparel(slotKey, nil)
            end
        end

        entry.bActive = true
    elseif ( !bStow ) then
        for slotKey, rowID in pairs(entry.slots) do
            if ( marauth.item.row:Get(rowID) ) then
                local previousID = character:GetApparel(slotKey)
                if ( previousID and previousID != rowID ) then
                    entry.spare[#entry.spare + 1] = previousID
                end

                character:SetApparel(slotKey, rowID)
                entry.slots[slotKey] = nil
            end
        end

        entry.bActive = false
    end

    for i = #entry.spare, 1, -1 do
        local rowID = entry.spare[i]
        local class = marauth.item.row:GetClass(rowID)
        local x, y = inventory:FindStackOrEmptyPosition(class)
        if ( x and inventory:_AttachItem(rowID, class, x, y) ) then
            table.remove(entry.spare, i)
        end
    end

    if ( !entry.bActive and next(entry.slots) == nil and #entry.spare == 0 ) then
        groups[key] = nil
    end

    marauth.character:Save(character)
    inventory:InventoryChanged()
    character:ApplyApparel()
end
