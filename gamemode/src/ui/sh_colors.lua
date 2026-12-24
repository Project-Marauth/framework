--- Shared palette of `MARAUTH_COLOR_*` global `Color` constants used across the UI.
---@realm shared
MARAUTH_COLOR_WHITE = Color(255, 255, 255)
MARAUTH_COLOR_WHITE_05 = Color(255, 255, 255, 13)
MARAUTH_COLOR_WHITE_10 = Color(255, 255, 255, 25)
MARAUTH_COLOR_WHITE_20 = Color(255, 255, 255, 51)
MARAUTH_COLOR_WHITE_30 = Color(255, 255, 255, 76)
MARAUTH_COLOR_WHITE_40 = Color(255, 255, 255, 102)
MARAUTH_COLOR_WHITE_50 = Color(255, 255, 255, 127)
MARAUTH_COLOR_WHITE_60 = Color(255, 255, 255, 153)
MARAUTH_COLOR_WHITE_70 = Color(255, 255, 255, 178)
MARAUTH_COLOR_WHITE_80 = Color(255, 255, 255, 204)

MARAUTH_COLOR_BLACK = Color(0, 0, 0)
MARAUTH_COLOR_BLACK_10 = Color(0, 0, 0, 25)
MARAUTH_COLOR_BLACK_20 = Color(0, 0, 0, 51)
MARAUTH_COLOR_BLACK_30 = Color(0, 0, 0, 76)
MARAUTH_COLOR_BLACK_40 = Color(0, 0, 0, 102)
MARAUTH_COLOR_BLACK_50 = Color(0, 0, 0, 127)
MARAUTH_COLOR_BLACK_60 = Color(0, 0, 0, 153)
MARAUTH_COLOR_BLACK_70 = Color(0, 0, 0, 178)
MARAUTH_COLOR_BLACK_80 = Color(0, 0, 0, 204)
MARAUTH_COLOR_BLACK_90 = Color(0, 0, 0, 229)

MARAUTH_COLOR_GRAY_LIGHT = Color(200, 200, 200)
MARAUTH_COLOR_GRAY = Color(100, 100, 100)
MARAUTH_COLOR_GRAY_DARKER = Color(50, 50, 50)

MARAUTH_COLOR_BLUE_10 = Color(0, 0, 255, 25)
MARAUTH_COLOR_BLUE_40 = Color(0, 0, 255, 102)

MARAUTH_COLOR_BLOOD = Color(140, 60, 60)

MARAUTH_COLOR_HEALTH = Color(120, 70, 70)
MARAUTH_COLOR_HUNGER = Color(130, 120, 90)
MARAUTH_COLOR_THIRST = Color(80, 100, 120)
MARAUTH_COLOR_ENERGY = Color(70, 80, 120)

-- Stamina bar tints. The bar art carries its own shading, so the resting fill is a plain white multiply; it only takes on colour once the player is winded.
MARAUTH_COLOR_STAMINA = Color(255, 255, 255)
MARAUTH_COLOR_STAMINA_TRACK = Color(255, 255, 255)
MARAUTH_COLOR_STAMINA_EXHAUSTED = Color(220, 110, 110)

MARAUTH_COLOR_ERROR = Color(220, 110, 110)
MARAUTH_COLOR_SUCCESS = Color(110, 220, 110)
MARAUTH_COLOR_INFO = Color(110, 140, 220)
MARAUTH_COLOR_WARNING = Color(220, 200, 110)

-- Item condition, one per `MARAUTH_DURABILITY_TIER_*` band. Deliberately monochrome until an item is actually in trouble: a well-kept weapon reads as the same grey as everything else on the panel, and colour only arrives as a warning.
MARAUTH_COLOR_DURABILITY_PRISTINE = Color(200, 200, 200)
MARAUTH_COLOR_DURABILITY_USED = Color(160, 160, 160)
MARAUTH_COLOR_DURABILITY_WORN = Color(220, 200, 110)
MARAUTH_COLOR_DURABILITY_RUINED = Color(220, 140, 110)
MARAUTH_COLOR_DURABILITY_BROKEN = Color(220, 110, 110)

-- Wash laid over an inventory cell holding a broken item, so a dead row reads as dead at a glance rather than only in its condition bar.
MARAUTH_COLOR_DURABILITY_BROKEN_WASH = Color(140, 40, 40, 60)

-- Glow behind an inventory cell holding contraband (`canConfiscate`), so an item that can be seized reads as such at a glance.
MARAUTH_COLOR_CONTRABAND_GLOW = Color(210, 40, 40)

MARAUTH_COLOR_CROSSHAIR = Color(255, 255, 255, 255)
MARAUTH_COLOR_CROSSHAIR_OUTLINE = Color(0, 0, 0, 255)

MARAUTH_COLOR_DOOR_LOCKED = Color(140, 40, 40)

MARAUTH_COLOR_TOOLTIP_BACKGROUND = Color(38, 38, 38, 195)
MARAUTH_COLOR_TOOLTIP_BODY = Color(225, 225, 225)
