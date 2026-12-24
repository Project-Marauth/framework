--- Tunables and state constants for the near-death addon. Schemas may override any of the config globals after the addon loads (they are plain globals), exactly as they do for `MARAUTH_CONFIG_RAGDOLL_*`.
---@realm shared

-- ---------------------------------------------------------------------------
-- States. Replicated verbatim in the `nearDeath.state` syncvar, so the numbers are network-stable.
-- ---------------------------------------------------------------------------
MARAUTH_NEARDEATH_STATE_NONE       = MARAUTH_NEARDEATH_STATE_NONE       or 0
MARAUTH_NEARDEATH_STATE_DOWNED     = MARAUTH_NEARDEATH_STATE_DOWNED     or 1
MARAUTH_NEARDEATH_STATE_STABILISED = MARAUTH_NEARDEATH_STATE_STABILISED or 2
MARAUTH_NEARDEATH_STATE_DECEASED   = MARAUTH_NEARDEATH_STATE_DECEASED   or 3

-- ---------------------------------------------------------------------------
-- Behaviour
-- ---------------------------------------------------------------------------

-- Master switch. With this off a lethal blow kills outright and the addon only supplies the deceased respawn wait.
MARAUTH_CONFIG_NEARDEATH_ENABLED = true

-- Seconds a freshly downed character has before the bleedout clock expires into a real death.
MARAUTH_CONFIG_NEARDEATH_BLEEDOUT = 120

-- Seconds removed from the bleedout clock per point of damage landed on a downed body.
MARAUTH_CONFIG_NEARDEATH_DAMAGE_PENALTY = 1.5

-- A single hit at or above this damage finishes a downed character outright instead of shortening their clock.
MARAUTH_CONFIG_NEARDEATH_EXECUTE_DAMAGE = 40

-- Seconds after going down during which the body cannot be shot. Without it the burst that put somebody down would carry straight through into an execution, and nobody would ever reach the floor alive.
MARAUTH_CONFIG_NEARDEATH_BODY_GRACE = 5

-- Multiplier applied to world damage (the hunger and thirst depletion ticks) landing on a downed character. 0 freezes needs damage entirely while they are down.
MARAUTH_CONFIG_NEARDEATH_NEEDS_MULTIPLIER = 0.5

-- Rate the bleedout clock runs at once stabilised. 0 pauses it outright; 0.25 makes stabilisation a fourfold slowdown rather than a stop.
MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY = 0

-- Seconds a stabilised character lies there before coming to on their own at `MARAUTH_CONFIG_NEARDEATH_REVIVE_HEALTH`. Only applies while `MARAUTH_CONFIG_NEARDEATH_STABILISED_DECAY` is 0. 0 leaves them down until somebody raises them.
MARAUTH_CONFIG_NEARDEATH_STABILISED_RECOVERY = 300

-- Seconds a recovering character keeps trying to stand up when there is no room around their body, before they die there instead of staying down forever.
MARAUTH_CONFIG_NEARDEATH_RECOVERY_PATIENCE = 30

-- Health a raised character comes back on when their item does not override it.
MARAUTH_CONFIG_NEARDEATH_REVIVE_HEALTH = 15

-- Seconds spent on the dial when a stabilising item does not declare its own `nearDeathLength`.
MARAUTH_CONFIG_NEARDEATH_STABILISE_TIME = 10

-- Seconds spent on the dial when a raising item does not declare its own `nearDeathLength`.
MARAUTH_CONFIG_NEARDEATH_RAISE_TIME = 6

-- Suggested dial length for a schema item that stabilises and raises in one long treatment. Not consumed by the addon itself.
MARAUTH_CONFIG_NEARDEATH_TREATMENT_TIME = 30

-- How far a medic may be from the body before the dial is cancelled. Measured against the body, not the (invisible) downed player.
MARAUTH_CONFIG_NEARDEATH_REVIVE_DISTANCE = 96

-- How far a medic may drift from where they started the dial before it cancels.
MARAUTH_CONFIG_NEARDEATH_REVIVE_MOVE_DIST = 24

-- Let the framework's global `PlayerHurt` interaction cancel end a revive. Off resumes the dial with its remaining time instead, so suppressing fire no longer interrupts treatment.
MARAUTH_CONFIG_NEARDEATH_CANCEL_ON_HURT = true

-- Seconds a genuinely dead player spends on the DECEASED screen before they are respawned.
MARAUTH_CONFIG_NEARDEATH_DECEASED_WAIT = 30

-- Lifetime applied through `marauth.ragdoll:SetLifetime` for a downed body. 0 leaves removal to this addon, which is what a stabilised character waiting out their recovery needs.
MARAUTH_CONFIG_NEARDEATH_RAGDOLL_LIFETIME = 0

-- Seconds an abandoned body sticks around after its owner disconnects while downed.
MARAUTH_CONFIG_NEARDEATH_ORPHAN_LIFETIME = 30

-- Explosive killing blows bypass near death entirely and kill outright.
MARAUTH_CONFIG_NEARDEATH_BLOCK_BLAST = true

-- Killing blows to the head bypass near death entirely and kill outright.
MARAUTH_CONFIG_NEARDEATH_BLOCK_HEADSHOT = true

-- Chat classes a downed character may still use, keyed by class unique id. Everything else is refused while they are on the floor.
MARAUTH_CONFIG_NEARDEATH_CHAT_CLASSES = {
    ["me"] = true,
    ["it"] = true,
    ["looc"] = true,
    ["ooc"] = true,
}

-- Whether bystanders can hear a downed character over voice.
MARAUTH_CONFIG_NEARDEATH_VOICE = false

-- Bottom-of-screen warning shown under the overlay. Purely cosmetic here: marauth ships no ban system, so a schema wanting this to be true has to enforce it itself from `OnPlayerNearDeath` / `PlayerDisconnected`.
MARAUTH_CONFIG_NEARDEATH_DISCONNECT_WARNING = "@neardeath.disconnect.warning"
