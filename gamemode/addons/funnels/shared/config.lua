--- Tunables for balance funnels. Plain globals, so a schema can set any of them in its own configuration after the addon loads. Read when they are used, never at load, so the schema's values always win.
---@realm shared

-- Whether funnels record anything at all. Off by default: a schema opts in, and until it does the addon creates no tables and adds no admin section.
MARAUTH_CONFIG_FUNNELS_ENABLED = MARAUTH_CONFIG_FUNNELS_ENABLED == true

-- The schema's balance version, stamped on every character and account when it is first tracked and on every milestone when it is reached. Change it whenever rates or prices change, so the report can compare the old balance with the new one.
MARAUTH_CONFIG_FUNNELS_VERSION = MARAUTH_CONFIG_FUNNELS_VERSION or "1"

-- Hours of play recorded as `character:played:<hours>` and `account:played:<hours>` milestones, for retention.
MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS = MARAUTH_CONFIG_FUNNELS_PLAYTIME_HOURS or { 1, 2, 5, 10, 25, 50, 100, 250 }

-- Balances recorded as `currency:<type>:<amount>` milestones the first time a character's balance reaches them.
MARAUTH_CONFIG_FUNNELS_CURRENCY_STEPS = MARAUTH_CONFIG_FUNNELS_CURRENCY_STEPS or { 100, 1000, 10000, 100000, 1000000 }

-- Whether the first time a character holds each kind of item is recorded as `item:<class>`.
if ( MARAUTH_CONFIG_FUNNELS_ITEMS == nil ) then
    MARAUTH_CONFIG_FUNNELS_ITEMS = true
end

-- Whether the framework's own funnels (Onboarding for accounts, Play time for characters) are registered alongside the schema's.
if ( MARAUTH_CONFIG_FUNNELS_DEFAULTS == nil ) then
    MARAUTH_CONFIG_FUNNELS_DEFAULTS = true
end

-- Days without being played after which a character or account that has not reached a step counts as stalled rather than still on the way.
MARAUTH_CONFIG_FUNNELS_STALLED_DAYS = MARAUTH_CONFIG_FUNNELS_STALLED_DAYS or 14

-- Below this many characters or accounts, the report warns that a figure is too thin to balance on.
MARAUTH_CONFIG_FUNNELS_SMALL_SAMPLE = MARAUTH_CONFIG_FUNNELS_SMALL_SAMPLE or 5

-- The one data colour the report's charts draw in. Everything that is context rather than the subject is drawn in greys. A schema matching its own accent should keep the colour mid-light and saturated against its menu background, so it reads as data and stays clear of the status colours.
MARAUTH_CONFIG_FUNNELS_CHART_COLOR = MARAUTH_CONFIG_FUNNELS_CHART_COLOR or Color(51, 140, 237)

-- The menu background behind the charts, used for the gap ringed around median dots so they stay legible where they cross a line.
MARAUTH_CONFIG_FUNNELS_CHART_SURFACE = MARAUTH_CONFIG_FUNNELS_CHART_SURFACE or Color(18, 18, 20)
