--- Tunables for selling items from the inventory. Plain globals, so a schema can override any of them after the addon loads, the same way it does `MARAUTH_CONFIG_FRISK_*`.
---@realm shared

-- Entity class of an item standing in the world for sale.
MARAUTH_MARKETING_LISTING_CLASS = "marauth_market_listing"

-- Name of the inventory action that puts an item up for sale.
MARAUTH_MARKETING_ACTION = "Market"

-- Lowest price a listing may ask.
MARAUTH_CONFIG_MARKETING_PRICE_MIN = 1

-- Highest price a listing may ask.
MARAUTH_CONFIG_MARKETING_PRICE_MAX = 100000

-- How far (units) from the seller's eyes a listing may be set down.
MARAUTH_CONFIG_MARKETING_PLACE_DISTANCE = 192

-- How close (units) a living seller has to be to their listing to stop anyone stealing it.
MARAUTH_CONFIG_MARKETING_OWNER_DISTANCE = 512

-- Seconds a thief has to wait after stealing before they may put anything up for sale themselves.
MARAUTH_CONFIG_MARKETING_STEAL_COOLDOWN = 180

-- How many listings one character may have standing at once.
MARAUTH_CONFIG_MARKETING_LISTING_LIMIT = 5
