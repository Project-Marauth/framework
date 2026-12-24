--- Staff commands for inspecting and managing the active character's inventory through its supported mutators.
---@realm shared

local PAGE_SIZE = 10
local MAX_AMOUNT = 100
local FAILURE_REASONS = {
    BUSY = "admin.commands.inventory.busy",
    NO_SPACE = "admin.commands.inventory.no_space",
    NOT_ENOUGH = "admin.commands.inventory.not_enough",
    SLOT_OCCUPIED = "admin.commands.inventory.slot_occupied",
    BAD_SLOT = "admin.commands.inventory.bad_slot",
    WRONG_SLOT = "admin.commands.inventory.wrong_slot",
    INSERT_FAILED = "admin.commands.inventory.insert_failed",
    UNEQUIP_BLOCKED = "admin.commands.inventory.unequip_blocked",
}

--- Resolves an online target's active character and hydrated inventory.
---@param target Player
---@return table|nil character
---@return Inventory|nil inventory
---@return string|nil reason
local function ResolveInventory(target)
    if ( !IsValid(target) ) then return nil, nil, marauth.language:Pack("admin.commands.common.target") end

    local character = target:GetCharacter()
    if ( !istable(character) ) then return nil, nil, marauth.language:Pack("admin.commands.common.no_character") end

    local inventory = target:GetInventory()
    if ( !istable(inventory) ) then return nil, nil, marauth.language:Pack("admin.commands.inventory.not_ready") end

    return character, inventory
end

--- Resolves usable item definitions by exact id or display name, excluding inheritance-only bases.
---@param class string
---@return table|nil definition
---@return string|nil reason
local function ResolveItem(class)
    local definition = marauth.item:Get(class) or marauth.item:Get(string.lower(class))
    if ( !istable(definition) or rawget(definition, "isBase") == true ) then
        return nil, marauth.language:Pack("admin.commands.inventory.unknown_item")
    end

    return definition
end

--- Formats a failed mutator result without hiding unrecognised failure codes.
---@param code? string
---@return string reason
local function FailureReason(code)
    local key = FAILURE_REASONS[code]
    if ( key ) then return marauth.language:Get(key) end

    return marauth.language:Get("admin.commands.inventory.unknown", tostring(code or "UNKNOWN"))
end

--- Reports the actual changed row count, including a partially completed grant or removal, and fires `OnStaffItemGiven(caller, target, definition, count)` or `OnStaffItemTaken(caller, target, definition, count)` for whatever really moved.
---@param caller Player|nil Staff member, or nil for the console.
---@param target Player
---@param definition table
---@param amount number
---@param bSuccess boolean
---@param rowIDs table
---@param code? string
---@param bTaking boolean
---@return string message
---@return boolean|nil activity
local function ItemResult(caller, target, definition, amount, bSuccess, rowIDs, code, bTaking)
    local changed = #rowIDs
    if ( !bSuccess and changed == 0 ) then return FailureReason(code) end

    if ( bTaking ) then
        hook.Run("OnStaffItemTaken", caller, target, definition, changed)
    else
        hook.Run("OnStaffItemGiven", caller, target, definition, changed)
    end

    local key = bTaking and "admin.commands.inventory.removed" or "admin.commands.inventory.added"
    local requested = bSuccess and "" or marauth.language:Get("admin.commands.inventory.requested", amount, FailureReason(code))
    local message = marauth.language:Get(key, changed, definition.name or definition.id, definition.id, target:Nick(), requested)

    target:Notify(message, bTaking and MARAUTH_TYPE_WARNING or MARAUTH_TYPE_NOTICE)

    return message, true
end

--- Snapshots backpack and optional loadout rows before destructive operations, optionally selecting only confiscatable definitions.
---@param character table
---@param inventory Inventory
---@param bBackpackOnly boolean
---@param bIllegalOnly boolean
---@return table rows
local function CollectRows(character, inventory, bBackpackOnly, bIllegalOnly)
    local rows = {}
    for rowID, _, definition in inventory:Items_Iter() do
        if ( !bIllegalOnly or istable(definition) and definition.canConfiscate == true ) then
            rows[#rows + 1] = { id = rowID, kind = "backpack" }
        end
    end

    if ( bBackpackOnly ) then return rows end

    for slot, miscIndex, definition, rowID in character:IterEquipment() do
        if ( !bIllegalOnly or istable(definition) and definition.canConfiscate == true ) then
            rows[#rows + 1] = { id = rowID, kind = "equipment", slot = slot, miscIndex = miscIndex }
        end
    end

    for slot, definition, rowID in character:IterApparel() do
        if ( !bIllegalOnly or istable(definition) and definition.canConfiscate == true ) then
            rows[#rows + 1] = { id = rowID, kind = "apparel", slot = slot }
        end
    end

    return rows
end

--- Clears the caller or a resolved target through the established wipe lifecycle, preserving its role-issued gear hooks, then fires `OnStaffInventoryCleared(caller, target, count, scope)`.
---@param caller Player|nil
---@param target Player|nil
---@param bBackpackOnly boolean
---@return string message
---@return boolean|nil activity
local function ClearInventory(caller, target, bBackpackOnly)
    target = target or caller
    if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.inventory.console_target") end

    local character, inventory, reason = ResolveInventory(target)
    if ( !inventory ) then return reason end
    if ( inventory.bAtomicExchange ) then return FailureReason("BUSY") end

    local rows = CollectRows(character, inventory, bBackpackOnly, false)
    if ( #rows == 0 ) then return marauth.language:Pack("admin.commands.inventory.clear_none") end

    local wipeCharacter
    if ( !bBackpackOnly ) then wipeCharacter = character end

    local bSuccess, code = inventory:Wipe(wipeCharacter)
    if ( bSuccess == false ) then return FailureReason(code) end

    hook.Run("OnStaffInventoryCleared", caller, target, #rows, bBackpackOnly and "backpack" or "everything")

    local key = bBackpackOnly and "admin.commands.inventory.cleared_backpack" or "admin.commands.inventory.cleared_everything"
    local message = marauth.language:Get(key, #rows, target:Nick())

    target:Notify(message, MARAUTH_TYPE_WARNING)

    return message, true
end

--- Destroys a selected illegal row after releasing equipped or worn gear through its normal removal rules and hooks.
---@param character table
---@param inventory Inventory
---@param row table
---@return boolean bSuccess
---@return string|nil code
local function RemoveIllegalRow(character, inventory, row)
    if ( row.kind == "backpack" ) then return inventory:RemoveRow(row.id) end

    local bSuccess, code

    if ( row.kind == "equipment" ) then
        bSuccess, code = inventory:ReleaseEquipment(character, row.slot, row.miscIndex)
    else
        bSuccess, code = inventory:ReleaseApparel(character, row.slot)
    end

    if ( !bSuccess ) then return false, code end

    marauth.item.row:Delete(row.id)

    return true
end

marauth.command:Add("clearinventory", {
    displayName = "@admin.commands.clearinventory.name",
    description = "@admin.commands.clearinventory.description",
    aliases = { "clearinv", "invclear", "wipeinventory" },
    category = "@admin.shared.category.inventory",
    bManagementOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        return ClearInventory(caller, target, false)
    end,
})

marauth.command:Add("clearbackpack", {
    displayName = "@admin.commands.clearbackpack.name",
    description = "@admin.commands.clearbackpack.description",
    aliases = { "invclearbackpack" },
    category = "@admin.shared.category.inventory",
    bManagementOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        return ClearInventory(caller, target, true)
    end,
})

marauth.command:Add("clearillegal", {
    displayName = "@admin.commands.clearillegal.name",
    description = "@admin.commands.clearillegal.description",
    aliases = { "clearillegalitems", "invclearillegal" },
    category = "@admin.shared.category.inventory",
    bAdminOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player, optional = true },
    },
    OnRun = function(def, caller, target)
        target = target or caller
        if ( !IsValid(target) ) then return marauth.language:Pack("admin.commands.inventory.console_target") end

        local character, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end
        if ( inventory.bAtomicExchange ) then return FailureReason("BUSY") end

        local rows = CollectRows(character, inventory, false, true)
        if ( #rows == 0 ) then return marauth.language:Pack("admin.commands.inventory.illegal_none") end

        local removed = 0
        local failureCode

        for i = 1, #rows do
            local bSuccess, code = RemoveIllegalRow(character, inventory, rows[i])
            if ( bSuccess ) then
                removed = removed + 1
            else
                failureCode = failureCode or code
            end
        end

        local message = marauth.language:Get("admin.commands.inventory.illegal", removed, target:Nick())
        if ( removed < #rows ) then
            message = marauth.language:Get("admin.commands.inventory.illegal_failed", removed, target:Nick(), #rows - removed, FailureReason(failureCode))
        end

        if ( removed == 0 ) then return message end

        hook.Run("OnStaffInventoryCleared", caller, target, removed, "illegal")

        target:Notify(message, MARAUTH_TYPE_WARNING)

        return message, true
    end,
})

marauth.command:Add("giveitem", {
    displayName = "@admin.commands.giveitem.name",
    description = "@admin.commands.giveitem.description",
    aliases = { "itemgive" },
    category = "@admin.shared.category.inventory",
    bManagementOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.item", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 1, max = MAX_AMOUNT, decimals = 0, optional = true, default = 1 },
    },
    OnRun = function(def, caller, target, class, amount)
        local _, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end

        local definition, itemReason = ResolveItem(class)
        if ( !definition ) then return itemReason end
        if ( inventory.bAtomicExchange ) then return FailureReason("BUSY") end
        if ( !target:HasSpaceFor(definition.id, amount) ) then return FailureReason("NO_SPACE") end

        local bSuccess, rowIDs, code = target:GiveItem(definition.id, amount)

        return ItemResult(caller, target, definition, amount, bSuccess, rowIDs, code, false)
    end,
})

marauth.command:Add("takeitem", {
    displayName = "@admin.commands.takeitem.name",
    description = "@admin.commands.takeitem.description",
    aliases = { "itemtake" },
    category = "@admin.shared.category.inventory",
    bManagementOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.item", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.amount", type = MARAUTH_TYPE.number, min = 1, max = MAX_AMOUNT, decimals = 0, optional = true, default = 1 },
    },
    OnRun = function(def, caller, target, class, amount)
        local _, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end

        local definition, itemReason = ResolveItem(class)
        if ( !definition ) then return itemReason end
        if ( inventory.bAtomicExchange ) then return FailureReason("BUSY") end
        if ( target:CountItem(definition.id) < amount ) then return FailureReason("NOT_ENOUGH") end

        local bSuccess, rowIDs, code = target:TakeItem(definition.id, amount)

        return ItemResult(caller, target, definition, amount, bSuccess, rowIDs, code, true)
    end,
})

marauth.command:Add("invlist", {
    displayName = "@admin.commands.invlist.name",
    description = "@admin.commands.invlist.description",
    aliases = { "inventorylist" },
    category = "@admin.shared.category.inventory",
    bAdminOnly = true,
    bIgnoreImmunity = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.page", type = MARAUTH_TYPE.number, min = 1, decimals = 0, optional = true, default = 1 },
    },
    OnRun = function(def, caller, target, page)
        local character, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end

        local rows = {}
        for rowID, entry, definition in inventory:Items_Iter() do
            rows[#rows + 1] = {
                id = rowID,
                class = entry.class,
                name = definition and definition.name or entry.class,
                location = marauth.language:Get("admin.commands.invlist.backpack", entry.x, entry.y),
            }
        end

        for slot, miscIndex, definition, rowID in character:IterEquipment() do
            local class = definition and definition.id or marauth.item.row:GetClass(rowID)
            rows[#rows + 1] = {
                id = rowID,
                class = class,
                name = definition and definition.name or class,
                location = miscIndex and marauth.language:Get("admin.commands.invlist.equipped_misc", slot, miscIndex) or marauth.language:Get("admin.commands.invlist.equipped", slot),
            }
        end

        for slot, definition, rowID in character:IterApparel() do
            local class = definition and definition.id or marauth.item.row:GetClass(rowID)
            rows[#rows + 1] = {
                id = rowID,
                class = class,
                name = definition and definition.name or class,
                location = marauth.language:Get("admin.commands.invlist.worn", slot),
            }
        end

        table.sort(rows, function(a, b) return a.id < b.id end)

        local pages = math.max(1, math.ceil(#rows / PAGE_SIZE))
        if ( page > pages ) then return marauth.language:Pack("admin.commands.inventory.page", pages) end

        local lines = {
            marauth.language:Get("admin.commands.invlist.header", target:Nick(),
                inventory:GetID(), inventory:GetWidth(), inventory:GetHeight(), #rows, page, pages),
        }

        for i = (page - 1) * PAGE_SIZE + 1, math.min(page * PAGE_SIZE, #rows) do
            local row = rows[i]
            lines[#lines + 1] = marauth.language:Get("admin.commands.invlist.row", row.id, row.name, row.class, row.location)
        end

        return table.concat(lines, "\n")
    end,
})

marauth.command:Add("invcount", {
    displayName = "@admin.commands.invcount.name",
    description = "@admin.commands.invcount.description",
    aliases = { "itemcount" },
    category = "@admin.shared.category.inventory",
    bAdminOnly = true,
    bIgnoreImmunity = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.item", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, class)
        local character, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end

        local definition, itemReason = ResolveItem(class)
        if ( !definition ) then return itemReason end

        local equipped = 0
        local worn = 0

        for _, _, entry in character:IterEquipment() do
            if ( istable(entry) and entry.id == definition.id ) then equipped = equipped + 1 end
        end

        for _, entry in character:IterApparel() do
            if ( istable(entry) and entry.id == definition.id ) then worn = worn + 1 end
        end

        local backpack = target:CountItem(definition.id)

        return marauth.language:Pack("admin.commands.invcount.summary", target:Nick(),
            backpack + equipped + worn, definition.name or definition.id, definition.id, backpack, equipped, worn)
    end,
})

marauth.command:Add("giveequipped", {
    displayName = "@admin.commands.giveequipped.name",
    description = "@admin.commands.giveequipped.description",
    category = "@admin.shared.category.inventory",
    bManagementOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.item", type = MARAUTH_TYPE.string },
        { name = "@admin.commands.arg.miscIndex", type = MARAUTH_TYPE.number, min = 1, max = MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE, decimals = 0, optional = true },
    },
    OnRun = function(def, caller, target, class, miscIndex)
        local character, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end

        local definition, itemReason = ResolveItem(class)
        if ( !definition ) then return itemReason end
        if ( !isstring(definition.equipSlot) ) then return marauth.language:Pack("admin.commands.inventory.not_equipment") end

        if ( definition.equipSlot == MARAUTH_EQUIPMENT_MISC ) then
            miscIndex = miscIndex or character:GetFreeMiscIndex()
            if ( !miscIndex ) then return marauth.language:Pack("admin.commands.inventory.misc_full") end
        elseif ( miscIndex ) then
            return marauth.language:Pack("admin.commands.inventory.misc_only")
        end

        local bSuccess, rowID, code = target:GiveItemEquipped(definition.id, definition.equipSlot, miscIndex)
        if ( !bSuccess ) then return FailureReason(code) end

        hook.Run("OnStaffItemGiven", caller, target, definition, 1)

        target:Notify(marauth.language:Pack("admin.commands.giveequipped.notify", definition.name or definition.id), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.giveequipped.set", target:Nick(), definition.name or definition.id, definition.id, rowID), true
    end,
})

marauth.command:Add("giveworn", {
    displayName = "@admin.commands.giveworn.name",
    description = "@admin.commands.giveworn.description",
    category = "@admin.shared.category.inventory",
    bManagementOnly = true,
    arguments = {
        { name = "@admin.commands.arg.target", type = MARAUTH_TYPE.player },
        { name = "@admin.commands.arg.item", type = MARAUTH_TYPE.text },
    },
    OnRun = function(def, caller, target, class)
        local _, inventory, reason = ResolveInventory(target)
        if ( !inventory ) then return reason end

        local definition, itemReason = ResolveItem(class)
        if ( !definition ) then return itemReason end
        if ( !isstring(definition.apparelSlot) ) then return marauth.language:Pack("admin.commands.inventory.not_apparel") end

        local bSuccess, rowID, code = target:GiveItemWorn(definition.id, definition.apparelSlot)
        if ( !bSuccess ) then return FailureReason(code) end

        hook.Run("OnStaffItemGiven", caller, target, definition, 1)

        target:Notify(marauth.language:Pack("admin.commands.giveworn.notify", definition.name or definition.id), MARAUTH_TYPE_NOTICE)

        return marauth.language:Pack("admin.commands.giveworn.set", target:Nick(), definition.name or definition.id, definition.id, rowID), true
    end,
})
