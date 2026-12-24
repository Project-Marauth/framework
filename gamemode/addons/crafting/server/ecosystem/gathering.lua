marauth.gathering.stock = marauth.gathering.stock or {}

--- Resolves a carried or equipped usable tool and its exact row condition.
---@param character table
---@param inventory table
---@param class string
---@return number|nil rowID
---@return table|nil definition
function marauth.gathering:GetTool(character, inventory, class)
    for _, _, definition, rowID in character:IterEquipment() do
        if ( definition and definition.id == class and !marauth.durability:IsBroken(rowID) ) then
            return rowID, definition
        end
    end

    for rowID, entry in pairs(inventory.items) do
        if ( entry.class == class and !marauth.durability:IsBroken(rowID) ) then
            local definition = marauth.crafting.ecosystem:GetRow(inventory, rowID)
            if ( definition ) then
                return rowID, definition
            end
        end
    end
end

--- Resolves shared node stock and replenishes elapsed charges without a global polling timer.
---@param node Entity
---@param character table
---@param definition table
---@return table state
function marauth.gathering:GetStock(node, character, definition)
    local state = self.stock[node]
    if ( !state ) then
        state = { amount = definition.stock, nextRefill = 0 }
        self.stock[node] = state
    end

    if ( state.amount < definition.stock and state.nextRefill > 0 and CurTime() >= state.nextRefill ) then
        local count = 1 + math.floor((CurTime() - state.nextRefill) / definition.replenishInterval)
        state.amount = math.min(definition.stock, state.amount + count)
        state.nextRefill = state.amount == definition.stock and 0 or state.nextRefill + count * definition.replenishInterval
    end

    return state
end

--- Grants a resource, prices exact-tool wear and advances shared stock only after a committed exchange.
---@param client Player
---@param node Entity
---@return boolean
function marauth.gathering:Harvest(client, node)
    if ( !IsValid(node) ) then
        return false
    end

    local definition = self.types[node.resourceType or node:GetSyncVar("gathering.type")]
    if ( !definition ) then
        return false
    end

    local ecosystem = marauth.crafting.ecosystem

    local function Check(actor, character, inventory)
        if ( !IsValid(node) or actor:GetShootPos():DistToSqr(node:NearestPoint(actor:GetShootPos())) > 128 ^ 2 ) then
            return false
        end

        if ( definition.CanHarvest and definition.CanHarvest(actor, node) == false ) then
            return false
        end

        if ( definition.skill and character:GetSkillLevel(definition.skill) < definition.level ) then
            return false
        end

        if ( !self:GetTool(character, inventory, definition.tool) ) then
            return false
        end

        local state = self:GetStock(node, character, definition)

        return state.amount > 0 and !state.bPending
    end

    return ecosystem:Begin(client, definition.duration, "@crafting.progress.gather", Check, function(actor, character, inventory)
        local state = self:GetStock(node, character, definition)
        local toolID, tool = self:GetTool(character, inventory, definition.tool)
        local value = marauth.durability:Resolve(toolID, tool)
        local cost = marauth.durability:GetCost(tool, MARAUTH_DURABILITY_CONTEXT_TOOL, actor, toolID)
        local updates = {}
        local remaining = value
        if ( value != nil and cost > 0 ) then
            remaining = math.max(0, value - cost)
            local data = table.Copy(marauth.item.row:GetData(toolID))
            data[MARAUTH_DATA_DURABILITY] = remaining
            updates[1] = {id = toolID, data = data}
        end

        state.bPending = true
        local spec = {give = {{class = definition.output, count = definition.count}}, updates = updates}
        ecosystem:StageAward(spec, character, definition.skill, definition.xp, function()
            state.amount = state.amount - 1
            state.nextRefill = CurTime() + definition.replenishDelay

            if ( value != remaining ) then
                marauth.durability:Push(actor, toolID, remaining)
                hook.Run("OnItemDurabilityChanged", actor, tool, toolID, remaining, value, "gathering")

                if ( remaining <= 0 ) then
                    marauth.durability:Break(actor, tool, toolID, "gathering")
                end
            end

            if ( IsValid(actor) and IsValid(node) ) then
                net.Start("marauth.gathering.stock")
                    net.WriteEntity(node)
                    net.WriteUInt(state.amount, 32)
                    net.WriteUInt(definition.stock, 32)
                net.Send(actor)
            end
        end)

        inventory:Exchange(spec, function(bSuccess, result, code)
            state.bPending = nil
            ecosystem:Reply(actor, bSuccess, bSuccess and "@crafting.gather.done" or code)
        end)
    end)
end
