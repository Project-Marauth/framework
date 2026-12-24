--- Weapon-raise toggle inputs. Hold the reload key (R) for `MARAUTH_CONFIG_RAISE_HOLD_TIME` seconds to flip the raise state, double-tap primary fire while lowered to bring the weapon up, or bind/console-run `marauth_toggleraised`. All three route through `PLAYER:RequestRaiseToggle`, which is liveness- and cooldown-gated server-side so a key spammer can't desync the syncvar.
---
--- The double-tap is the one input a weapon can opt out of, by declaring `SWEP.FireWhenLowered`: such a weapon stays usable with the hands down, so its clicks belong to it rather than to the raise. The hands are the weapon this exists for.

--- Weapons may preserve only secondary input while lowered with SWEP.SecondaryFireWhenLowered; primary double-tap raising remains active.
local FIRE_KEYS = bit.bor(IN_ATTACK, IN_ATTACK2)

-- Per-player scratch bucket, created on first use. Each realm keeps its own: the client tracks the presses it generates, the server tracks the ones it is told about.
local function getBucket(client)
    local clientTable = client:GetTable()
    clientTable.marauth = clientTable.marauth or {}

    return clientTable.marauth
end

--- Whether the player's active weapon opts out of the lowered-fire block with `SWEP.FireWhenLowered`. The hands are what this exists for: picking something up is not an act of aggression, so it must not cost the character the tell of putting their fists up first.
---@realm shared
---@param client Player Player to test.
---@return boolean bAllowed
function marauth.animation:AllowsLoweredFire(client)
    local weapon = client:GetActiveWeapon()
    if ( !IsValid(weapon) ) then return false end

    return weapon.FireWhenLowered == true
end

--- Fire gate for the raise system. While the weapon is lowered both fire keys are stripped and each press is fed to the tap tracker. The click that raises the weapon must not also fire it, so once raised the primary key stays stripped for whichever lasts longer: the rest of that click, or `MARAUTH_CONFIG_RAISE_TAP_FIRE_LOCK` seconds of pull-up. Both are needed, because the press and the raise are a network round trip apart and the click can be released on either side of it. Called from `StartCommand` rather than `SetupMove`: the engine latches the button mask the weapon reads to fire right after `StartCommand`, so stripping the keys any later blocks movement input but never the actual shot. Shared so the client predicts the same block and never flashes a phantom muzzle.
---
--- A weapon that passes `AllowsLoweredFire` is exempt from all of it: it keeps both keys and never feeds the tap tracker, because every one of its clicks is a real action and pairing two of them into a raise would fire that action twice and put the fists up on top. Those weapons are raised by the reload hold or the concommand instead. Their tap state is cleared rather than left alone, so switching back to a normal weapon starts from a clean press edge.
---@realm shared
---@param client Player Player whose command is being processed.
---@param cmd CUserCmd Command to strip the fire keys from.
function marauth.animation:BlockLoweredFire(client, cmd)
    local bucket = getBucket(client)
    local bRaised = client:IsWeaponRaised()

    if ( self:AllowsLoweredFire(client) ) then
        bucket.raiseWasRaised = bRaised
        bucket.raiseTapDown = false
        bucket.raiseTapTime = 0
        bucket.raiseTapFireLock = 0

        return
    end

    if ( bRaised != bucket.raiseWasRaised ) then
        bucket.raiseWasRaised = bRaised

        if ( bRaised and self:WasRaiseTapRecent(client, cmd) ) then
            bucket.raiseTapFireLock = CurTime() + MARAUTH_CONFIG_RAISE_TAP_FIRE_LOCK
        end
    end

    if ( !bRaised ) then
        self:HandleRaiseFireTap(client, cmd)
        local weapon = client:GetActiveWeapon()
        local bSecondaryAllowed = IsValid(weapon) and weapon.SecondaryFireWhenLowered == true
        cmd:RemoveKey(bSecondaryAllowed and IN_ATTACK or FIRE_KEYS)

        return
    end

    local bHeld = ( bucket.raiseTapDown == true )
    if ( bHeld and !cmd:KeyDown(IN_ATTACK) ) then
        bucket.raiseTapDown = false
        bHeld = false
    end

    if ( !bHeld and CurTime() >= ( bucket.raiseTapFireLock or 0 ) ) then return end

    cmd:RemoveKey(IN_ATTACK)
end

--- Returns whether the player pressed fire recently enough for a raise landing right now to be the one that click asked for. What keeps the pull-up lock off a weapon that came up on its own terms: switching to an always-raised weapon like the physgun should draw ready to fire, while a raise that follows a click within `MARAUTH_CONFIG_RAISE_TAP_WINDOW` seconds, or that lands with the trigger still down, is one the player is mid-click on.
---@realm shared
---@param client Player Player to test.
---@param cmd CUserCmd Command to read the current fire button from.
---@return boolean bRecent
function marauth.animation:WasRaiseTapRecent(client, cmd)
    if ( cmd:KeyDown(IN_ATTACK) ) then return true end

    local bucket = getBucket(client)

    return ( CurTime() - ( bucket.raiseTapLastPress or 0 ) ) <= MARAUTH_CONFIG_RAISE_TAP_WINDOW
end

--- Press-edge tracker for the fire taps that raise a lowered weapon. Called from `BlockLoweredFire` before it strips the keys, so the press is still readable, and only while the weapon is lowered. Pairing is decided here, right next to the input, and the result is handed to `HandleRaiseTapRequest` along with the press. Shared on purpose: `StartCommand` runs on the client as the command is *generated* and on the server as it is *received*, so by the time the server sees a real player's command the client's own fire block has already stripped IN_ATTACK out of it. The client therefore reports its own presses over `animation.raiseTap`, while the server-side branch still covers commands no client ever touched (bots, and singleplayer).
---@realm shared
---@param client Player Player whose command is being processed.
---@param cmd CUserCmd Command to read the fire button from.
---@return boolean bPressed True when this command opened a new press.
function marauth.animation:HandleRaiseFireTap(client, cmd)
    if ( CLIENT and client != LocalPlayer() ) then return false end

    local bucket = getBucket(client)

    if ( !cmd:KeyDown(IN_ATTACK) ) then
        bucket.raiseTapDown = false

        return false
    end

    if ( bucket.raiseTapDown ) then return false end

    bucket.raiseTapDown = true

    local now = CurTime()
    local gap = now - ( bucket.raiseTapTime or 0 )
    local bPair = gap <= MARAUTH_CONFIG_RAISE_TAP_WINDOW

    bucket.raiseTapTime = bPair and 0 or now

    bucket.raiseTapLastPress = now

    marauth.util:PrintDebug("[RAISE] Fire tap, gap " .. math.Round(gap, 2) .. "s, pair " .. tostring(bPair))

    if ( CLIENT ) then
        net.Start("marauth.animation.raiseTap")
            net.WriteBool(bPair)
        net.SendToServer()
    else
        marauth.animation:HandleRaiseTapRequest(client, bPair)
    end

    return true
end

--- Handles one reported fire tap on a lowered weapon. Every tap plays `MARAUTH_CONFIG_RAISE_TAP_SOUND` on the player, so a click on a holstered weapon always answers with the safety instead of silence, and a tap that closed a pair raises the weapon. Server only; the single entry point for both the client's `animation.raiseTap` message and the server-side press tracker, so every gate lives here rather than in the callers. `bPair` is the sender's word, which buys a client nothing it could not already do by holding the raise keybind: the raise itself still goes through `PLAYER:RequestRaiseToggle`, and the tap rate is capped here.
---@realm server
---@param client Player Player that tapped.
---@param bPair boolean True when the sender reports this press closed a double-tap.
---@return boolean bRaised True when this tap raised the weapon.
function marauth.animation:HandleRaiseTapRequest(client, bPair)
    if ( CLIENT ) then return false end
    if ( !marauth.util:IsValidPlayer(client) ) then return false end
    if ( !client:Alive() or !client:GetCharacter() ) then return false end
    if ( client:IsWeaponRaised() ) then return false end

    local bucket = getBucket(client)
    local now = CurTime()

    if ( now < ( bucket.nextRaiseTap or 0 ) ) then
        marauth.util:PrintDebug("[RAISE] Fire tap from " .. client:Nick() .. " dropped, rate limited")

        return false
    end

    bucket.nextRaiseTap = now + MARAUTH_CONFIG_RAISE_TAP_COOLDOWN

    bucket.raiseTapLastPress = now

    if ( MARAUTH_CONFIG_RAISE_TAP_SOUND != "" ) then
        client:EmitSound(MARAUTH_CONFIG_RAISE_TAP_SOUND, MARAUTH_CONFIG_RAISE_TAP_SOUND_LEVEL, 100, 0.6, CHAN_ITEM)
    end

    if ( bPair != true ) then return false end

    local bRaised = client:RequestRaiseToggle()
    marauth.util:PrintDebug("[RAISE] Fire double-tap from " .. client:Nick() .. ", raised " .. tostring(bRaised))

    return bRaised
end

if ( SERVER ) then
    concommand.Add("marauth_toggleraised", function(client)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        client:RequestRaiseToggle()
    end)

    -- Hold-to-toggle: the reload key doubles as the raise toggle. A short hold is required so a quick tap still reloads the active weapon. This is the only way up for a weapon that fires lowered (see `AllowsLoweredFire`), since those never reach the double-tap raise.
    hook.Add("SetupMove", "marauth.animation.raiseHold", function(client, _, cmd)
        if ( !marauth.util:IsValidPlayer(client) ) then return end

        local clientTable = client:GetTable()
        clientTable.marauth = clientTable.marauth or {}
        local bucket = clientTable.marauth

        if ( !cmd:KeyDown(IN_RELOAD) ) then
            bucket.raiseHoldStart = nil
            bucket.raiseHoldFired = nil
            return
        end

        if ( !bucket.raiseHoldStart ) then
            bucket.raiseHoldStart = CurTime()
            bucket.raiseHoldFired = false
        elseif ( !bucket.raiseHoldFired and ( CurTime() - bucket.raiseHoldStart ) >= MARAUTH_CONFIG_RAISE_HOLD_TIME ) then
            bucket.raiseHoldFired = true
            client:RequestRaiseToggle()
        end
    end)
end
