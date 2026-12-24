--- When the weapon in a player's hands is taken from them (stripped, unequipped, removed), the engine switches to its next best weapon, which picks by weight and often lands on the toolgun. This sends the player to their bare hands instead. A switch asked for on purpose through `SelectWeapon` is left alone.
---@realm server

local PLAYER = FindMetaTable("Player")

---@class marauth.player
marauth.player = marauth.player or {}

--- The weapon class a player falls back to.
MARAUTH_PLAYER_FALLBACK_WEAPON = "marauth_hands"

-- The engine's own SelectWeapon, kept once so a Lua refresh does not wrap the wrapper.
marauth.player.engineSelectWeapon = marauth.player.engineSelectWeapon or PLAYER.SelectWeapon

--- Selects a weapon by class, marking the switch as asked for so the fallback to the hands lets it through.
---@realm server
---@param class string
function PLAYER:SelectWeapon(class)
    self.bMarauthSelectingWeapon = true
    ProtectedCall(marauth.player.engineSelectWeapon, self, class)
    self.bMarauthSelectingWeapon = nil
end

--- Refuses the engine's own pick of a next weapon after the one in hand was taken away, and selects the hands on the next tick unless something else was selected by then. Switches asked for through `SelectWeapon`, switches from a weapon still held, and players without hands are left alone.
---@realm server
---@param client Player
---@param oldWeapon Weapon NULL when the weapon in hand was removed.
---@param newWeapon Weapon
---@return boolean|nil bBlock
function marauth.player:FallBackToHands(client, oldWeapon, newWeapon)
    if ( IsValid(oldWeapon) or client.bMarauthSelectingWeapon or !client:Alive() ) then return end
    if ( !IsValid(newWeapon) or newWeapon:GetClass() == MARAUTH_PLAYER_FALLBACK_WEAPON ) then return end
    if ( !client:HasWeapon(MARAUTH_PLAYER_FALLBACK_WEAPON) ) then return end

    timer.Simple(0, function()
        if ( !IsValid(client) or !client:Alive() or IsValid(client:GetActiveWeapon()) ) then return end

        client:SelectWeapon(MARAUTH_PLAYER_FALLBACK_WEAPON)
    end)

    return true
end

hook.Add("PlayerSwitchWeapon", "marauth.player.handsFallback", function(client, oldWeapon, newWeapon)
    return marauth.player:FallBackToHands(client, oldWeapon, newWeapon)
end)
