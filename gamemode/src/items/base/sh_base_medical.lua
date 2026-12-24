-- Shared behaviour for field medicine. Same shape as `base_food` but slower, movement-cancelling and colour-coded, so the medical files only have to state how much they mend and how far they can mend it.

ITEM.name        = "@items.base.medical.name"
ITEM.description = "@items.base.medical.description"
ITEM.isBase = true

-- Declaring `isBase` skips the framework's capability-driven base fallback, so the parent has to be named explicitly or derived items inherit no Use verb at all.
ITEM.base = "base_consumable"

ITEM.category = MARAUTH_ITEM_MEDICAL

-- Stacking is stated on every derived item too: `marauth.item:Register` runs before the base metatable is attached, so these values do not inherit. Anything below 5 is clamped up to MARAUTH_DEFAULT_MAX_STACK.
ITEM.stackable = true
ITEM.maxStack = 6
ITEM.dropOnDeath = true

ITEM.actionLength = 5
ITEM.actionExtraTable = {
    ActionTimeRemainingText = "@items.action.treating",
    ActionColor = MARAUTH_COLOR_BLOOD,
    CancelOnAnyMovement = true,
}

-- Health restored per application.
ITEM.health = 10

-- The share of maximum health this item can carry you up to, as a fraction. A bandage capped at 0.5 will not take anyone past half health no matter how many are applied, which is what makes the better supplies worth holding on to.
ITEM.healthCap = 1

-- First-aid experience paid for a successful application, whether self-administered or used to bring someone else round. Inherited by every derived item, so a better supply states a bigger number rather than every file restating this one. Awarded against `MARAUTH_CONFIG_SKILL_HEALING` unless the item names its own `healingSkill`; nothing is paid on a schema that registered no such skill.
ITEM.healingXP = 25

--- Returns the health this treatment would actually mend on `client`: `ITEM.health`, stopped at `ITEM.healthCap` of their maximum, and zero when they are already at or above that ceiling.
---@realm shared
---@param client Player The player being treated.
---@return number healing Points of health restored.
function ITEM:GetHealing(client)
    local restore = tonumber(self.health) or 0
    if ( restore <= 0 ) then return 0 end

    local ceiling = math.Clamp(tonumber(self.healthCap) or 1, 0, 1) * client:GetMaxHealth()
    local current = client:Health()

    return math.max(math.min(current + restore, ceiling) - current, 0)
end

--- Returns what this treatment does to each status bar, keyed by bar id, in points. Read by the inventory's hover preview.
---@realm shared
---@param client Player The player who would be treated.
---@return table effects Point changes keyed by bar id.
function ITEM:GetStatEffects(client)
    return {
        health = self:GetHealing(client),
    }
end

--- Applies the treatment. Refuses without consuming when `GetHealing` finds nothing to mend, so a vial is not wasted on someone who cannot benefit from it.
---@realm server
---@param client Player The player being treated.
---@return boolean|nil bConsume False when the treatment could not be applied.
function ITEM:OnUse(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end

    local healing = self:GetHealing(client)
    if ( healing <= 0 ) then return false end

    client:SetHealth(client:Health() + healing)

    return true
end
