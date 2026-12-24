--- Tunables for the limits on accounts without a linked Discord account. Plain globals, so a schema can override any of them after the addon loads, the same way it does `MARAUTH_CONFIG_FRISK_*`.
---@realm shared

-- SyncVar on a player holding the platform's answer: true when linked, false when not, unset until something has answered. Sent only to the player it belongs to.
MARAUTH_ACCOUNT_LINK_VAR = "accountLinked"

-- Master switch. Off by default, because without a platform bridge reporting link status every account reads as unlinked. A schema that runs on the platform turns it on.
MARAUTH_CONFIG_UNLINKED_RESTRICTIONS = false

-- Character slots an unlinked account gets. It only ever lowers the limit, and characters the account already has stay playable.
MARAUTH_CONFIG_UNLINKED_CHARACTER_LIMIT = 1

-- Multiplier on a failed quiz's cooldown for an unlinked account. A quiz without a cooldown stays retakeable at once for everyone.
MARAUTH_CONFIG_UNLINKED_QUIZ_COOLDOWN_SCALE = 4

-- Where a player links their Discord account. Named in every message about the limits.
MARAUTH_CONFIG_ACCOUNT_LINK_URL = "https://project-marauth.com/account"

-- Seconds the notice about the limits stays on screen.
MARAUTH_CONFIG_UNLINKED_NOTICE_DURATION = 15

MARAUTH_PRIV_UNLINKED_BYPASS = "account.unlinked.bypass"

if ( istable(marauth.usergroup) and isfunction(marauth.usergroup.RegisterPrivilege) ) then
    marauth.usergroup:RegisterPrivilege(MARAUTH_PRIV_UNLINKED_BYPASS, {
        name        = "@accountlink.privilege.name",
        description = "@accountlink.privilege.description",
        category    = MARAUTH_PRIV_CATEGORY_GENERAL,
        minAccess   = "admin",
    })
end
