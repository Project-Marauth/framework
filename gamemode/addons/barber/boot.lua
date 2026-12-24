local ADDON = ADDON

ADDON.name = "Barber"
ADDON.description = "Restyling hair, facial hair and hair colour after creation: a barber kit for your own head, a consent-gated flow for someone else's, and a privilege-gated editor for staff."
ADDON.author = "riggs9162"

---@class marauth.barber
--- Post-creation restyling of the appearance choices made in the character creator.
marauth.barber = marauth.barber or {}

-- Item this addon's actions require the actor to be holding. Checked when the panel is requested and again when a style is submitted, because the item can leave the inventory in between.
MARAUTH_BARBER_KIT_CLASS = "barber_kit"

-- Seconds a styling request waits for the target to answer before the server forgets it. Short enough that a stale prompt cannot be answered long after the fact, long enough to read.
MARAUTH_BARBER_CONSENT_TIMEOUT = 30

-- Seconds the styling action takes once confirmed, driven through `marauth.interaction` so it can be interrupted.
MARAUTH_BARBER_DURATION = 6

-- Why a styling attempt was refused. Sent to the client so the notification can be specific about what went wrong.
MARAUTH_BARBER_FAIL_NO_KIT       = "NO_KIT"
MARAUTH_BARBER_FAIL_NO_TARGET    = "NO_TARGET"
MARAUTH_BARBER_FAIL_NO_CONSENT   = "NO_CONSENT"
MARAUTH_BARBER_FAIL_RANGE        = "RANGE"
MARAUTH_BARBER_FAIL_INVALID      = "INVALID"
MARAUTH_BARBER_FAIL_BUSY         = "BUSY"

-- How far apart the stylist and their subject may be, both when the request is made and when it completes.
MARAUTH_BARBER_RANGE = 96

-- Privilege that opens the staff editor, which skips the consent handshake and can target anyone.
MARAUTH_PRIV_BARBER_ADMIN = MARAUTH_PRIV_BARBER_ADMIN or "barber.admin"
