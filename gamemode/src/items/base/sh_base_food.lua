-- Shared behaviour for anything eaten or drunk. Derived items state what they are worth in `hunger` / `thirst` / `energy` and, when the packaging survives, what it leaves behind in `useResult`, so the food files stay declarative.

ITEM.name        = "@items.base.food.name"
ITEM.description = "@items.base.food.description"
ITEM.isBase = true

-- Declaring `isBase` skips the framework's capability-driven base fallback, so the parent has to be named explicitly or derived items inherit no Use verb at all.
ITEM.base = "base_consumable"

ITEM.category = MARAUTH_ITEM_PROVISION

-- Stacking is stated on every derived item too: `marauth.item:Register` runs before the base metatable is attached, so these values do not inherit. Anything below 5 is clamped up to MARAUTH_DEFAULT_MAX_STACK.
ITEM.stackable = true
ITEM.maxStack = 8
ITEM.dropOnDeath = true

ITEM.actionLength = 3
ITEM.actionExtraTable = {
    ActionTimeRemainingText = "@items.action.consuming",
    CancelOnAnyMovement = false,
}

-- Need restoration, in points off a 100-point meter. Negative values are legitimate and already used: salted and dry food feeds you while making you thirstier.
ITEM.hunger = 0
ITEM.thirst = 0

-- Rest, not stamina. Caffeine nudges this; only sleeping actually restores it.
ITEM.energy = 0

-- Flat health restored on top of the needs, for the handful of foods that are also mildly medicinal.
ITEM.health = 0

-- What the packaging leaves behind, as `{itemID = count}`. Empty cans, bottles and mugs come back to the inventory when there is room for them.
ITEM.useResult = nil

--- Returns what eating or drinking this does to each status bar, keyed by bar id (`health` or a need id), in points. Read by the inventory's hover preview, so it must state what `OnUse` applies.
---@realm shared
---@param client Player The player who would consume it.
---@param entry? table Visible inventory row.
---@param rowID? number Item instance id.
---@return table effects Signed point changes keyed by bar id.
function ITEM:GetStatEffects(client, entry, rowID)
    return {
        health = math.max(tonumber(self.health) or 0, 0),
        [MARAUTH_NEED_HUNGER] = tonumber(self.hunger) or 0,
        [MARAUTH_NEED_THIRST] = tonumber(self.thirst) or 0,
        [MARAUTH_NEED_ENERGY] = tonumber(self.energy) or 0,
    }
end

--- Consumes the item: applies its need values, any incidental health, and hands back the packaging. Silent on a full inventory, since refusing to let someone eat because they have nowhere to put the empty can would be worse than losing the can.
---@realm server
---@param client Player The player eating or drinking.
---@return boolean|nil bConsume False when the item could not be consumed at all.
function ITEM:OnUse(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return false end

    character:ModifyNeed(MARAUTH_NEED_HUNGER, tonumber(self.hunger) or 0)
    character:ModifyNeed(MARAUTH_NEED_THIRST, tonumber(self.thirst) or 0)
    character:ModifyNeed(MARAUTH_NEED_ENERGY, tonumber(self.energy) or 0)

    local restore = tonumber(self.health) or 0
    if ( restore > 0 ) then
        client:SetHealth(math.min(client:Health() + restore, client:GetMaxHealth()))
    end

    if ( istable(self.useResult) ) then
        for class, count in pairs(self.useResult) do
            client:GiveItem(class, tonumber(count) or 1)
        end
    end

    if ( self.OnItemConsume ) then
        self:OnItemConsume( client )
    end
end
