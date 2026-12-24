-- Shared behaviour for boxed ammunition. Using a box tips its contents into the player's reserve pool for the declared ammo type, so derived items only state what they hold.

ITEM.name        = "@items.base.ammo.name"
ITEM.description = "@items.base.ammo.description"
ITEM.isBase = true

-- Declaring `isBase` skips the framework's capability-driven base fallback, so the parent has to be named explicitly or derived items inherit no Use verb at all.
ITEM.base = "base_consumable"

ITEM.category = MARAUTH_ITEM_AMMUNITION

-- Stacking is stated on every derived item too: `marauth.item:Register` runs before the base metatable is attached, so these values do not inherit. Anything below 5 is clamped up to MARAUTH_DEFAULT_MAX_STACK.
ITEM.stackable = true
ITEM.maxStack = 8
ITEM.dropOnDeath = true

ITEM.actionLength = 1.5
ITEM.actionExtraTable = {
    ActionTimeRemainingText = "@items.action.loading",
    CancelOnAnyMovement = false,
}

-- The engine ammo type the box feeds, as registered by the weapon that fires it (`SWEP.Primary.Ammo`). Resolved through `game.GetAmmoID` at use time rather than trusted, because a typo here would otherwise be a silent no-op forever.
ITEM.ammoType = "pistol"

-- Rounds handed over per box.
ITEM.ammoAmount = 30

--- Empties the box into the player's reserve ammo pool. Reserve ammo is shared by every weapon of the same type, which is the engine's model and deliberately not the row's to own: magazines are what the framework persists per weapon (see `CHARACTER:CaptureWeaponClip`), reserves are not.
---@realm server
---@param client Player The player using the box.
---@return boolean|nil bConsume False to leave the box in the inventory when it could not be applied.
function ITEM:OnUse(client)
    if ( !IsValid(client) or !client:Alive() ) then return false end

    local ammoType = self.ammoType
    if ( !isstring(ammoType) or game.GetAmmoID(ammoType) < 0 ) then
        marauth.util:PrintWarning("[ITEM] \"" .. tostring(self.id) .. "\" declares unknown ammoType \"" .. tostring(ammoType) .. "\"")
        return false
    end

    local amount = math.floor(tonumber(self.ammoAmount) or 0)
    if ( amount <= 0 ) then return false end

    client:GiveAmmo(amount, ammoType, false)
end
