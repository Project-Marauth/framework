MARAUTH_CONFIG_MUSIC_MAIN = "music/hl2_song2.mp3"
MARAUTH_CONFIG_MUSIC_INTRO = "music/hl2_song2.mp3"

-- ---------------------------------------------------------------------------
-- Intro
-- ---------------------------------------------------------------------------
MARAUTH_CONFIG_INTRO_MUSIC = "sound/" .. MARAUTH_CONFIG_MUSIC_INTRO
MARAUTH_CONFIG_INTRO_MUSIC_VOLUME = 1.0
MARAUTH_CONFIG_INTRO_MUSIC_FADE_IN = 0.3
MARAUTH_CONFIG_INTRO_MUSIC_FADE_OUT = 5

MARAUTH_CONFIG_INTRO_LOGO_WIDTH = 0.6
MARAUTH_CONFIG_INTRO_LOGO_FADE_IN = 0.5
MARAUTH_CONFIG_INTRO_LOGO_DRAW_TIME = 4.4
MARAUTH_CONFIG_INTRO_LOGO_HOLD = 9.9

-- The logo's shape for the draw-on: its aspect ratio, the UV band of the small header line, and a list of `{u0, v0, u1, v1, direction}` rectangles that reveal the main word. A schema with its own title art overrides all three from `tools/intro_logo_strokes.py`, and art with no strokes falls back to even columns.
MARAUTH_CONFIG_INTRO_LOGO_ASPECT = 2.9848
MARAUTH_CONFIG_INTRO_LOGO_HEADER = {0.3512, 0.4256}
MARAUTH_CONFIG_INTRO_LOGO_STROKES = {
    {0.0263, 0.5193, 0.0641, 0.6928, "down"},
    {0.0614, 0.5193, 0.0992, 0.6928, "up"},
    {0.1440, 0.5193, 0.2077, 0.5523, "left"},
    {0.1440, 0.5882, 0.2040, 0.6212, "right"},
    {0.1440, 0.6584, 0.2081, 0.6928, "left"},
    {0.2497, 0.5193, 0.2875, 0.6928, "down"},
    {0.2847, 0.5193, 0.3226, 0.6928, "up"},
    {0.3664, 0.5193, 0.3775, 0.6928, "up"},
    {0.4227, 0.5193, 0.4550, 0.6928, "down"},
    {0.4522, 0.5193, 0.4850, 0.6928, "up"},
    {0.5293, 0.5193, 0.5408, 0.6928, "up"},
    {0.5856, 0.5193, 0.6493, 0.5523, "right"},
    {0.5856, 0.5882, 0.6451, 0.6212, "left"},
    {0.5856, 0.6584, 0.6493, 0.6928, "right"},
    {0.6927, 0.5193, 0.7282, 0.6928, "down"},
    {0.7254, 0.5193, 0.7614, 0.6928, "up"},
    {0.8043, 0.5193, 0.8380, 0.6928, "down"},
    {0.8353, 0.5193, 0.8689, 0.6928, "up"},
    {0.9132, 0.5193, 0.9774, 0.5523, "left"},
    {0.9132, 0.5882, 0.9732, 0.6226, "right"},
    {0.9132, 0.6584, 0.9774, 0.6928, "left"},
}

MARAUTH_CONFIG_INTRO_SPRITE = MARAUTH_MATERIAL_GRADIENT_RADIAL

MARAUTH_CONFIG_INTRO_PRE_TEXT_DELAY = 11
MARAUTH_CONFIG_INTRO_TEXT_FADE_IN = 0.5
MARAUTH_CONFIG_INTRO_TEXT_HOLD = 6
MARAUTH_CONFIG_INTRO_TEXT_FADE_OUT = 0.25

MARAUTH_CONFIG_INTRO_PRE_DOSSIER_DELAY = 1
MARAUTH_CONFIG_INTRO_DOSSIER_ROW_INTERVAL = 3.6
MARAUTH_CONFIG_INTRO_DOSSIER_ROW_FADE_OUT = 1
MARAUTH_CONFIG_INTRO_DOSSIER_LINE_SOUNDS = {
    "sound/marauth/ui/dossier_intro_text_line_01.ogg",
    "sound/marauth/ui/dossier_intro_text_line_02.ogg",
    "sound/marauth/ui/dossier_intro_text_line_03.ogg",
}
MARAUTH_CONFIG_INTRO_DOSSIER_LINE_VOLUME = 0.55
MARAUTH_CONFIG_INTRO_POST_DOSSIER_DELAY = 2.4
MARAUTH_CONFIG_INTRO_POST_DOSSIER_FADE_BUFFER = 1.25

MARAUTH_CONFIG_INTRO_TYPEWRITER_INTERVAL = 0.055

MARAUTH_CONFIG_INTRO_CLOSE_CHILD_FADE = 2
MARAUTH_CONFIG_INTRO_CLOSE_CHILD_DELAY = 0.75
MARAUTH_CONFIG_INTRO_CLOSE_DELAY = 4.75
MARAUTH_CONFIG_INTRO_CLOSE_SOUND = "ambient/machines/keyboard2_clicks.wav"

MARAUTH_CONFIG_INTRO_LINES = {
    "@config.intro.line.welcome",
    "@config.intro.line.story",
}

MARAUTH_CONFIG_INTRO_DOSSIER = {
    {"@config.dossier.subject", "{charname}"},
    {"@config.dossier.location", "{map}"},
    {"@config.dossier.status", "@config.dossier.pending"},
}

-- ---------------------------------------------------------------------------
-- Usergroups
-- ---------------------------------------------------------------------------
-- Seed hierarchy, written into the `usergroups` table the first time a server boots with it empty. After that the database is the source of truth and this table is only a fallback shape, so editing it will not change an existing server - use the Usergroups panel or the `group*` commands.
-- The three entries below mirror the engine's own usergroups and are marked protected by the seeder: they may be renamed and re-permissioned, but never deleted or re-parented, because `CAMI.InheritanceRoot` has to be able to resolve every custom group back to one of them.
-- They deliberately carry no `allow` entries. Access for the base groups comes from each privilege's own `minAccess` tier, so a newly registered admin-level privilege is granted to `admin` automatically rather than needing to be listed here.
-- A schema may append its own staff ladder to this table from its config - see `marauth-hl2rp/gamemode/src/config/sh_usergroups.lua`. Anything it adds should carry `bProtected = false`, which keeps the group deletable in the panel and stops `EnsureBaseGroups` recreating it on the next boot; only the three tiers below are the inheritance root and have to survive.
MARAUTH_CONFIG_USERGROUPS_DEFAULT = {
    ["user"] = {
        name = "User",
        color = Color(255, 255, 255),
        immunity = 0,
        inherits = "",
        allow = {},
        deny = {},
    },
    ["admin"] = {
        name = "Administrator",
        color = Color(255, 100, 100),
        immunity = 50,
        inherits = "user",
        allow = {},
        deny = {},
    },
    ["superadmin"] = {
        name = "Owner",
        color = Color(255, 50, 50),
        immunity = 100,
        inherits = "admin",
        allow = {},
        deny = {},
    },
}

-- Legacy presentation view of the live registry, kept in the historical `[id] = { name, color, rank }` shape. `marauth.usergroup` rebuilds it on both realms after every sync; the assignment here is only the pre-hydration seed so the scoreboard (which indexes this table unguarded inside a `Paint`) and the schema ambience commands never see a nil global. Read `marauth.usergroup:Get(id)` in new code - this exists so the existing consumers did not all have to change at once.
MARAUTH_CONFIG_USERGROUPS = {}
for groupID, seed in pairs(MARAUTH_CONFIG_USERGROUPS_DEFAULT) do
    MARAUTH_CONFIG_USERGROUPS[groupID] = {
        name = seed.name,
        color = seed.color,
        rank = seed.immunity,
    }
end

-- Whether marauth answers the CAMI access hooks itself, i.e. acts as the server's admin mod. Turn this off if you install SAM, ULX, ServerGuard or another CAMI provider: two mods answering the same access question is the classic source of silent permission conflicts, and whichever returns first wins. With it off, marauth's groups still exist and still drive presentation, but access decisions defer to the other mod.
MARAUTH_CONFIG_USERGROUP_PROVIDE_CAMI = true

-- Immunity at or above which a group counts as staff for systems that only need a coarse "is this person a moderator" answer, such as the access gate's connect-time bypass.
MARAUTH_CONFIG_USERGROUP_STAFF_IMMUNITY = 50

-- Strict privileges. Off, a privilege no group in a chain mentions falls back to its `minAccess` tier, so every admin-tier group holds every admin-level privilege nobody denied. On, that fallback only passes privileges meant for every player: a staff privilege belongs to a group only when its own ladder grants it, and to the `superadmin` tier, which holds everything either way. A schema with a real staff ladder turns this on so a rank holds exactly what it was given.
MARAUTH_CONFIG_USERGROUP_STRICT = MARAUTH_CONFIG_USERGROUP_STRICT or false

-- ---------------------------------------------------------------------------
-- Networking
-- ---------------------------------------------------------------------------
-- Seconds before the server accepts the same message from the same player again. Enforced by `marauth.flood` for every `marauth.` message that has not opted out with `marauth.flood:Exempt`. Zero or less turns the cooldown off.
MARAUTH_CONFIG_NET_COOLDOWN = 0.1

-- Ceiling on how many `marauth.` messages one client may have the server handle in a second, across every message name and including the ones without a cooldown. The cooldown alone lets a client cycle through every name. Anything past this is dropped and reported through `OnNetFloodDetected`. Zero or less turns the budget off.
MARAUTH_CONFIG_NET_BUDGET = MARAUTH_CONFIG_NET_BUDGET or 120

-- Ceiling on the length of one chat message the server will accept and relay, in bytes. A `net` message can carry roughly 64 KB, and the server re-broadcasts whatever it accepts to every listener, so an uncapped message is a bandwidth multiplier: one packet in, one per receiver out. The cap is well above anything a person types and well below anything that costs the server to fan out.
MARAUTH_CONFIG_CHAT_MESSAGE_MAX = 512

-- ---------------------------------------------------------------------------
-- Inventory
-- ---------------------------------------------------------------------------
-- Debounce window between an `OnInventoryChanged` listener firing and a network push to the owner. Short, we want UI to feel synchronous, but long enough to coalesce bursts (e.g. a full equipment sweep).
MARAUTH_CONFIG_INVENTORY_SYNC_DEBOUNCE = 0.05

-- Debounce window between an `OnInventoryChanged` listener firing and the
-- next persisted save. A short crash window (≤ this value) is acceptable;
-- the `PlayerDisconnected` and `ShutDown` hooks flush synchronously.
MARAUTH_CONFIG_INVENTORY_SAVE_DEBOUNCE = 5

-- Cap on the number of `inventory.integrityFailed` reports honoured per net call. Prevents abusive clients from forcing a long server stall.
MARAUTH_CONFIG_INTEGRITY_REPORT_CAP = 35

-- ---------------------------------------------------------------------------
-- Progression
-- ---------------------------------------------------------------------------
-- Ceiling for every registered skill unless the registration overrides it with `maxLevel`. The experience curve is generated up to this level once at load, so raising it costs a slightly longer table and nothing else.
MARAUTH_CONFIG_SKILL_MAX_LEVEL = 99

-- Levels per proficiency tier. Ten tiers are named in `MARAUTH_SKILL_TIERS`, so with the default step of 10 a skill reaches Grandmaster at level 90 and spends its last nine levels there.
MARAUTH_CONFIG_SKILL_TIER_STEP = 10

-- Ceiling for faction experience unless a faction overrides it with `FACTION.maxLevel`. A faction setting `maxLevel = -1` has no progression at all: it never levels, never appears in a progression view, and `CHARACTER:GiveFactionXP` refuses for it.
MARAUTH_CONFIG_FACTION_MAX_LEVEL = 99

-- Experience cost multiplier per faction level unless a faction overrides it with `FACTION.xpPerLevel`. The faction curve is linear (`xpPerLevel * (level + 1)` for the next level) rather than exponential like skills: faction standing is meant to be reachable in ordinary play, where a skill is a long-term investment.
MARAUTH_CONFIG_FACTION_XP_PER_LEVEL = 200

-- Global experience rate applied to every skill and faction award before any per-character booster. This is the double-experience-weekend knob; leave it at 1 and change it for events rather than granting experience by hand.
MARAUTH_CONFIG_XP_MULTIPLIER = 1

-- Skill ids the framework's built-in award wiring pays into. The framework registers no skills of its own (a schema does that), so these name the skill a searched container or a treated injury credits, and each is a no-op until a schema registers a skill under that id. Set either to false to unwire that source entirely. Crafting is absent on purpose: an item already names its own skill through `ITEM.craftingSkill`.
MARAUTH_CONFIG_SKILL_SCAVENGING = "scavenging"
MARAUTH_CONFIG_SKILL_HEALING = "healing"

-- ---------------------------------------------------------------------------
-- Practice and sleep
-- ---------------------------------------------------------------------------
-- Master switch. With it on, skill awards bank as practice and only become experience when the character sleeps: in a bed, by passing out, or by being away for `MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS`. A skill registered with `bConsolidate = false` always pays straight away. Staff grants always pay straight away.
MARAUTH_CONFIG_PRACTICE_ENABLED = true

-- Most practice one skill can hold, as a multiple of the experience its next level costs, never below the floor, and both scaled by `MARAUTH_CONFIG_XP_MULTIPLIER` like the awards that fill it. The floor is what holds at the low and middle levels, where one craft of the best recipe in reach pays far more than a level step. Practice past the cap is lost, so a long session pays only if the character sleeps along the way.
MARAUTH_CONFIG_PRACTICE_CAP_LEVELS = 1.5
MARAUTH_CONFIG_PRACTICE_CAP_MIN = 2500

-- Share of the practice still held that each bed tick turns into experience, and the least it turns per skill. With the bed's 10 second tick almost everything is slept on in two minutes.
MARAUTH_CONFIG_PRACTICE_BED_FRACTION = 0.3
MARAUTH_CONFIG_PRACTICE_BED_MINIMUM = 25

-- How much of the practice slept on becomes experience: in a bed, in a bed with food and water both at `MARAUTH_CONFIG_PRACTICE_WELL_FED_LEVEL` or above, passed out wherever the character fell, and while logged out.
MARAUTH_CONFIG_PRACTICE_QUALITY_BED = 1
MARAUTH_CONFIG_PRACTICE_QUALITY_WELL_RESTED = 1.15
MARAUTH_CONFIG_PRACTICE_QUALITY_PASSED_OUT = 0.6
MARAUTH_CONFIG_PRACTICE_QUALITY_OFFLINE = 0.85
MARAUTH_CONFIG_PRACTICE_WELL_FED_LEVEL = 50

-- Seconds a character must be away before their practice is slept on when they next load, so relogging is not a shortcut.
MARAUTH_CONFIG_PRACTICE_OFFLINE_SECONDS = 1800

-- Share of unslept practice lost on death.
MARAUTH_CONFIG_PRACTICE_DEATH_LOSS = 0.5

-- ---------------------------------------------------------------------------
-- Declining repeats
-- ---------------------------------------------------------------------------
-- Each craft of the same thing in a row pays this share of the one before, never below the floor. A craft's family (colour variants of one garment count as one) is its `repeatGroup`, or its recipe id.
MARAUTH_CONFIG_CRAFT_REPEAT_DECAY = 0.85
MARAUTH_CONFIG_CRAFT_REPEAT_FLOOR = 0.25

-- Seconds for the repeat count of a craft to fall back by one.
MARAUTH_CONFIG_CRAFT_REPEAT_RECOVERY = 360

-- Multiplier on the first craft of anything the character has never made.
MARAUTH_CONFIG_CRAFT_FIRST_BONUS = 2

-- ---------------------------------------------------------------------------
-- Blueprint research
-- ---------------------------------------------------------------------------
-- How many levels below a recipe's own skill requirement its blueprint can be researched or reverse engineered, so a crafter works out the next tier before reaching it.
MARAUTH_CONFIG_RESEARCH_LEVEL_OFFSET = 10

-- Seconds one experiment at a research bench takes.
MARAUTH_CONFIG_RESEARCH_DURATION = 10

-- Seconds taking an item apart to reverse engineer its blueprint takes.
MARAUTH_CONFIG_REVERSE_ENGINEER_DURATION = 30

-- Raw experience paid for working out a design for the first time, as a multiple of the recipe's own `craftingXP`. Research and reverse engineering both pay it.
MARAUTH_CONFIG_RESEARCH_DISCOVERY_XP_SCALE = 3

-- Raw experience paid for producing another copy of a design the character already worked out, as a multiple of the recipe's `craftingXP`.
MARAUTH_CONFIG_RESEARCH_COPY_XP_SCALE = 0.5

-- Raw experience paid for each new insight a failed experiment gives (a part confirmed, an exact amount found, the design named), as a multiple of the recipe's `craftingXP`. Each insight pays once, so a design can only be learned from, never farmed.
MARAUTH_CONFIG_RESEARCH_INSIGHT_XP_SCALE = 0.1

-- Most distinct materials an experiment may hold, and most of any one material.
MARAUTH_CONFIG_RESEARCH_MAX_PARTS = 6
MARAUTH_CONFIG_RESEARCH_MAX_COUNT = 10

-- ---------------------------------------------------------------------------
-- Role whitelists (job gate)
-- ---------------------------------------------------------------------------
-- Master switch for `marauth.whitelist`. With it off every whitelist check passes, so a role declaring a `whitelistId` is simply open, and the requirement row for it disappears from the class picker. Off by default: a fresh schema that has not authored its gates yet should not be locked out of its own factions. This is read at call time, so flipping it takes effect without a restart. Distinct from `MARAUTH_CONFIG_ACCESS_ENFORCE`, which gates who may connect to the server at all.
MARAUTH_CONFIG_WHITELIST_ENABLED = false

-- Seconds between blacklist expiry sweeps. The sweep only prunes the in-memory cache and the table; nothing is kicked, because a blacklist bars a role or a feature rather than the server itself.
MARAUTH_CONFIG_BLACKLIST_SWEEP_INTERVAL = 60

-- Mirrors of the slot constants in `sh_enums.lua`. Service file order is filesystem-dependent, so both files declare them to the same values and whichever loads second is a harmless no-op; this keeps any file loading between the two from seeing nils.
MARAUTH_EQUIPMENT_PRIMARY   = "primary"
MARAUTH_EQUIPMENT_SECONDARY = "secondary"
MARAUTH_EQUIPMENT_TERTIARY  = "tertiary"
MARAUTH_EQUIPMENT_ARMOR     = "armor"
MARAUTH_EQUIPMENT_MISC      = "misc"

MARAUTH_APPAREL_HEAD  = "head"
MARAUTH_APPAREL_FACE  = "face"
MARAUTH_APPAREL_EYES  = "eyes"
MARAUTH_APPAREL_TORSO = "torso"
MARAUTH_APPAREL_HANDS = "hands"
MARAUTH_APPAREL_LEGS  = "legs"
MARAUTH_APPAREL_FEET  = "feet"

MARAUTH_INVENTORY_DEFAULT_WIDTH       = 5
MARAUTH_INVENTORY_DEFAULT_HEIGHT      = 4
MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE = 7

-- ---------------------------------------------------------------------------
-- Item Use lifecycle
-- ---------------------------------------------------------------------------
-- World-space distance the player can drift from their action origin before the Use timer cancels. Smaller than a step so a foot-shuffle still aborts. Squared internally at the call site.
MARAUTH_CONFIG_USE_CANCEL_DIST = 32

-- ---------------------------------------------------------------------------
-- Database
-- ---------------------------------------------------------------------------
-- Fallback for `MARAUTH_CONFIG_DATABASE.thinkInterval` when callers leave it unset. Drives the bundled wrapper's internal query queue tick rate.
MARAUTH_CONFIG_DATABASE_DEFAULT_THINK = 1

-- ---------------------------------------------------------------------------
-- Character / faction defaults
-- ---------------------------------------------------------------------------
-- Default faction index assigned to new characters when a schema does not override. Real schemas should override this in their boot phase.
MARAUTH_CONFIG_DEFAULT_FACTION = 0

-- Whether a character keeps the faction it was last put into across sessions. Faction is not a column on `marauth_characters`, so a restored row would otherwise always come back as `MARAUTH_CONFIG_DEFAULT_FACTION`; with this on, `CHARACTER:SetFaction` stamps the faction's registered id into `character.data` and the restore reads it back, which means a flag-on sticks until something changes it again. Class is deliberately not carried along: it is scoped to a faction and re-derived by the schema. Schemas whose factions are meant to be assigned fresh every session (HL2RP, where a citizen who logs off as CP is a bug) set this to false.
MARAUTH_CONFIG_PERSIST_FACTION = true

-- Default class index assigned to new characters / bots. 0 means "no class assigned": `marauth.item.issued:Resolve` skips the class merge when this is <= 0, which is the safe default for any schema whose default faction has no associated class. Schemas that want a specific starting class should override in their boot phase.
MARAUTH_CONFIG_DEFAULT_CLASS = 0

-- Number of character slots a player gets by default. Read through `PLAYER:GetCharacterLimit`, which runs the `GetCharacterLimit` hook on top so schemas can widen it per usergroup; the server is always the authority and the client only ever displays the value networked to it.
MARAUTH_CONFIG_CHARACTER_LIMIT = 3

-- Hard ceiling `PLAYER:GetCharacterLimit` clamps the resolved limit to, so a misbehaving `GetCharacterLimit` listener cannot make the selection screen allocate an unbounded number of slots.
MARAUTH_CONFIG_CHARACTER_LIMIT_MAX = 12

-- Character name length bounds enforced by the `character.create` receiver before anything is persisted.
MARAUTH_CONFIG_CHARACTER_NAME_MIN = 2
MARAUTH_CONFIG_CHARACTER_NAME_MAX = 32

-- Default `marauth_players.data` payload for first-time joiners.
MARAUTH_CONFIG_PLAYER_DATA_DEFAULT = "[]"

-- Fallback model used by `marauth.bot:Setup` when the picked faction has no model list, or the list lookup fails.
MARAUTH_CONFIG_BOT_DEFAULT_MODEL = "models/player/kleiner.mdl"

-- ---------------------------------------------------------------------------
-- Spawn selection
-- ---------------------------------------------------------------------------
-- Seconds a spawn selection stays open before `marauth.spawn` picks for the player. Long enough to read a column of zone names, short enough that an AFK joiner is not left frozen indefinitely.
MARAUTH_CONFIG_SPAWN_TIMEOUT = 60

-- Whether a role with exactly one spawn zone for the map still gets the picker. Off by default: a one-row menu is a confirmation dialog, not a choice. Read through `marauth.spawn:ShouldOfferPicker` on both realms, so changing it changes the client's fade prediction and the server's decision together.
MARAUTH_CONFIG_SPAWN_SELECT_SINGLE = false

-- ---------------------------------------------------------------------------
-- Movement
-- ---------------------------------------------------------------------------
-- Base walk speed (units/sec) applied to every player on spawn. Schemas/factions override per-character via the usual loadout hooks.
MARAUTH_CONFIG_SPEED_WALK = 68

-- Sprint speed (units/sec) applied on spawn.
MARAUTH_CONFIG_SPEED_RUN = 185

-- Slow-walk speed (units/sec, +walk key) applied on spawn.
MARAUTH_CONFIG_SPEED_SLOW_WALK = 95

-- Crouched movement speed as a fraction of walk speed (0-1), fed to SetCrouchedWalkSpeed on spawn.
MARAUTH_CONFIG_SPEED_CROUCH_FRACTION = 0.5

-- Ladder climb speed (units/sec) applied on spawn.
MARAUTH_CONFIG_SPEED_LADDER = 100

-- Jump power applied on spawn.
MARAUTH_CONFIG_JUMP_POWER = 160

-- ---------------------------------------------------------------------------
-- Stamina
-- ---------------------------------------------------------------------------
-- Stamina ceiling. Drain and regeneration below are in points per second against this, so a full meter lasts `MAX / DRAIN` seconds of running.
MARAUTH_CONFIG_STAMINA_MAX = 100

-- Points spent per second of running. Nothing else drains stamina.
MARAUTH_CONFIG_STAMINA_DRAIN = 8

-- Points recovered per second once the player has stopped running for `MARAUTH_CONFIG_STAMINA_REGEN_DELAY` seconds.
MARAUTH_CONFIG_STAMINA_REGEN = 12.5

-- Seconds of not running before stamina starts coming back.
MARAUTH_CONFIG_STAMINA_REGEN_DELAY = 1.5

-- Fraction of the meter a winded player has to recover before they may sprint again. Without it, an empty meter would let them stutter-sprint on every point regained.
MARAUTH_CONFIG_STAMINA_RECOVER_FRACTION = 0.3

-- How far between walk and run speed (0-1) the player has to be moving for holding sprint to count as running. Keeps a player pressing sprint against a wall, or while still accelerating from a stand, from draining anything.
MARAUTH_CONFIG_STAMINA_RUN_THRESHOLD = 0.5

-- ---------------------------------------------------------------------------
-- Fall damage
-- ---------------------------------------------------------------------------
-- Whether landings hurt anywhere no fall damage region or zone says otherwise. Turn it off to make fall damage opt-in: only regions and zones with a scale above 0 then deal any.
MARAUTH_CONFIG_FALLDAMAGE_ENABLED = true

-- Downward impact speed (units/sec) a landing must exceed before it hurts. 330 is a drop of roughly 90 units, about 1.7 metres: a standing jump (about 160) and hopping down a step stay safe, while dropping off a ledge, a balcony or a roof starts to cost health.
MARAUTH_CONFIG_FALLDAMAGE_SAFE_SPEED = 330

-- Impact speed (units/sec) at which a landing deals `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE`. Damage follows the impact energy (speed squared), so it grows in step with the height fallen and keeps growing past this point. 800 is a drop of roughly 530 units, about 10 metres.
MARAUTH_CONFIG_FALLDAMAGE_FATAL_SPEED = 800

-- Damage dealt by a landing at `MARAUTH_CONFIG_FALLDAMAGE_FATAL_SPEED`, before region and zone scaling.
MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE = 100

-- Impact speed (units/sec) at or above which a landing kills outright, whatever the player's health, the surface or a crouch. Only somewhere fall damage is switched off, a cushion, protection, an exempt faction or class, or a `ModifyFallDamage` hook can save them. 1000 is a drop of roughly 830 units, about 16 metres.
MARAUTH_CONFIG_FALLDAMAGE_LETHAL_SPEED = 1000

-- Seconds after spawning during which landings deal no damage, so a spawn point slightly above the floor cannot hurt anyone.
MARAUTH_CONFIG_FALLDAMAGE_SPAWN_PROTECTION = 2

-- Damage multiplier for a player who lands crouched, bracing and rolling with the impact.
MARAUTH_CONFIG_FALLDAMAGE_CROUCH_SCALE = 0.8

-- Damage multipliers by the surface landed on (`MAT_*`). Surfaces not listed take full damage.
MARAUTH_CONFIG_FALLDAMAGE_SURFACE_SCALES = {
    [MAT_SNOW] = 0.6,
    [MAT_SLOSH] = 0.7,
    [MAT_SAND] = 0.75,
    [MAT_FOLIAGE] = 0.8,
    [MAT_GRASS] = 0.9,
    [MAT_DIRT] = 0.9,
}

-- Fall damage below this leaves the player walking normally. At or above it they hobble: slowed, unable to sprint or jump, and recovering gradually.
MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_DAMAGE = 10

-- Seconds a hobble lasts after a landing that deals `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE`. Lighter landings hobble for proportionally less.
MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_DURATION = 10

-- Fraction of normal movement speed left right after a landing that deals `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE`. Lighter landings slow the player less, and speed eases back to normal over the hobble.
MARAUTH_CONFIG_FALLDAMAGE_HOBBLE_SPEED = 0.3

-- Strongest view kick, in degrees, from a landing that deals `MARAUTH_CONFIG_FALLDAMAGE_FATAL_DAMAGE`, added on top of the engine's own landing punch.
MARAUTH_CONFIG_FALLDAMAGE_VIEW_PUNCH = 20

-- ---------------------------------------------------------------------------
-- Hands SWEP
-- ---------------------------------------------------------------------------
-- Constraint force used to weld / ballsocket a picked-up entity to the invisible carry prop. Higher = harder to rip free against world geometry.
MARAUTH_CONFIG_HANDS_MAX_FORCE = 16500

-- Cap (units/sec) on the residual 2D velocity an entity keeps when the player drops it without throwing.
MARAUTH_CONFIG_HANDS_DROP_VELOCITY_MAX = 150

-- Cap (units/sec) on the launch velocity applied when the player throws an entity via primary fire.
MARAUTH_CONFIG_HANDS_THROW_VELOCITY_MAX = 150

-- Hull-trace reach (units) for secondary-fire interactions: knocking on doors, pushing players, and the punch trace.
MARAUTH_CONFIG_HANDS_RANGE_MAX = 96

-- Maximum physics mass an entity may have to be eligible for pickup.
MARAUTH_CONFIG_HANDS_CARRY_MASS_MAX = 160

-- ---------------------------------------------------------------------------
-- Weapon raise
-- ---------------------------------------------------------------------------
-- Minimum seconds between weapon-raise toggles. Shared by the hold-reload keybind, the `marauth_toggleraised` concommand, and the `/toggleraise` chat command so a key spammer can't desync the raise syncvar.
MARAUTH_CONFIG_RAISE_TOGGLE_COOLDOWN = 0.25

-- Seconds the reload key (R) must be held before it flips the raise state. Long enough that a quick tap still reloads the active weapon instead of toggling.
MARAUTH_CONFIG_RAISE_HOLD_TIME = 0.45

-- Maximum seconds between two primary-fire presses for them to count as a double-tap raise. Matches the Windows default double-click time so a deliberate double-click always lands inside it; firing is blocked while lowered, so a window this wide can never cost the player a shot.
MARAUTH_CONFIG_RAISE_TAP_WINDOW = 0.5

-- Minimum seconds between two accepted fire taps on a lowered weapon. Presses are reported by the client, so this is what stops a scripted one from flooding the click sound. Must stay well under `MARAUTH_CONFIG_RAISE_TAP_WINDOW` or it would eat the second half of a fast double-tap.
MARAUTH_CONFIG_RAISE_TAP_COOLDOWN = 0.04

-- Seconds of pull-up after a fire double-tap raise during which primary fire stays blocked, so the click that raised the weapon can never also fire it. Needed on top of the block that lasts until the click is released: the press and the raise are a network round trip apart, and a quick click is already released by the time the weapon comes up.
MARAUTH_CONFIG_RAISE_TAP_FIRE_LOCK = 0.3

-- Sound emitted on the player for every primary-fire press on a lowered weapon: the click answers a trigger pull that goes nowhere, and doubles as the confirmation when the second tap raises the weapon. Set to an empty string for a silent safety.
MARAUTH_CONFIG_RAISE_TAP_SOUND = "weapons/smg1/switch_single.wav"

-- Sound level (falloff distance) for `MARAUTH_CONFIG_RAISE_TAP_SOUND`. Kept low so the click stays a close-range cue rather than a room-wide one.
MARAUTH_CONFIG_RAISE_TAP_SOUND_LEVEL = 60

-- Weapon classes that are always raised: they draw raised, skip the holster-on-switch reset, and can't be lowered (the raise toggle no-ops on them). Keyed by weapon class name. A weapon can also opt in per-SWEP with `SWEP.AlwaysRaised = true`. By default only the building tools (camera, toolgun, construction kit and physgun) are listed, so every other weapon stays lowerable.
MARAUTH_CONFIG_RAISE_ALWAYS = {
    ["gmod_camera"] = true,
    ["gmod_tool"] = true,
    ["swep_construction_kit"] = true,
    ["weapon_physgun"] = true
}

-- Weapon classes that make the `+menu` bind open the Sandbox spawnmenu instead of the Marauth tab.
MARAUTH_CONFIG_BUILDING_TOOL_WEAPONS = {
    ["gmod_tool"] = true,
    ["swep_construction_kit"] = true,
    ["weapon_physgun"] = true
}

-- First-person view model offset applied while the weapon is lowered, relative to the view model angles (x = right, y = forward, z = up). Eased in and out by `src/services/animation/cl_viewmodel.lua`. Weapons can override per-SWEP with `SWEP.LoweredViewModelPos`.
MARAUTH_CONFIG_RAISE_VM_POS = Vector(8, -2, -1)

-- First-person view model rotation applied while the weapon is lowered (p = muzzle pitch, y = muzzle yaw, r = roll/cant). The roll component is what tilts the weapon "at an angle". Weapons can override per-SWEP with `SWEP.LoweredViewModelAng`.
MARAUTH_CONFIG_RAISE_VM_ANG = Angle(-10, 35, -5)

-- Lerp speed for easing the lowered view model offset in and out. Higher snaps faster; lower is more languid.
MARAUTH_CONFIG_RAISE_VM_SPEED = 8

-- ---------------------------------------------------------------------------
-- Options
-- ---------------------------------------------------------------------------
-- Whether `marauth.option:Add` defaults a new option to networked when the caller did not specify `data.networked`. The historical bug here was inverted; the canonical default is true.
MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED = MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED
if ( MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED == nil ) then
    MARAUTH_CONFIG_OPTION_DEFAULT_NETWORKED = true
end

-- ---------------------------------------------------------------------------
-- Chat
-- ---------------------------------------------------------------------------
-- Soft warning threshold for the accumulating spam-points bucket. The speaker gets a "you are sending messages too quickly" notice once they cross this.
MARAUTH_CONFIG_CHAT_SPAM_WARN = 3

-- Hard mute threshold. Reaching this auto-mutes the speaker for `MARAUTH_CONFIG_CHAT_SPAM_MUTE_DURATION` seconds.
MARAUTH_CONFIG_CHAT_SPAM_MUTE = 4

-- Seconds between decay ticks. Each tick removes 1 point from every player's bucket.
MARAUTH_CONFIG_CHAT_SPAM_DECAY = 10

-- Duration (seconds) of the auto-mute applied when a speaker crosses the mute threshold.
MARAUTH_CONFIG_CHAT_SPAM_MUTE_DURATION = 60

-- Whether global `/ooc` chat is open. With it off nobody can send OOC, staff included; the server console still can. Local OOC is unaffected.
MARAUTH_CONFIG_CHAT_OOC_ENABLED = true

-- Minimum seconds between consecutive `/ooc` sends from the same player. Admins bypass this gate.
MARAUTH_CONFIG_CHAT_OOC_DELAY = 5

-- Maximum `/ooc` sends per rolling 10-minute window per player. Admins bypass this gate.
MARAUTH_CONFIG_CHAT_OOC_RATE_LIMIT = 6

-- Voice-chat hearing distance (units, not squared) for each voice mode (see `marauth.voice.modes`). These mirror the `hearDistance` of the matching text chat classes (whisper / ic / yell) so speaking out loud reaches exactly as far as typing the same thing.
MARAUTH_CONFIG_CHAT_VOICE_WHISPER = 200
MARAUTH_CONFIG_CHAT_VOICE_SPEAK   = 400
MARAUTH_CONFIG_CHAT_VOICE_YELL    = 700

-- Distance (units, not squared) at which the typing-indicator dots fade out completely.
MARAUTH_CONFIG_CHAT_TYPING_DISTANCE = 512

-- ---------------------------------------------------------------------------
-- Connection announcements
-- ---------------------------------------------------------------------------
-- Whether a "<name> has joined the server." line is printed in every other player's chatbox when someone finishes connecting.
MARAUTH_CONFIG_CHAT_CONNECT_MESSAGES = true

-- Whether a "<name> has left the server." line is printed when someone disconnects. Driven by the engine's `player_disconnect` game event, so it also fires for players who drop before they ever spawned.
MARAUTH_CONFIG_CHAT_DISCONNECT_MESSAGES = true

-- Whether bots count as players for the two announcements above. Off by default: a bot-heavy test server would otherwise spam the chatbox on every map load.
MARAUTH_CONFIG_CHAT_CONNECTION_BOTS = false

-- Whether the disconnect line appends the engine-supplied reason ("Disconnect by user.", "Kicked...", a timeout, ...).
MARAUTH_CONFIG_CHAT_DISCONNECT_REASON = true

-- ---------------------------------------------------------------------------
-- Workshop content gate
-- ---------------------------------------------------------------------------
-- Master switch for the workshop-collection gate. When enabled and the active schema defines `SCHEMA.workshopCollection` (and/or `SCHEMA.workshopAddons`), joining players are verified against that content and kicked + redirected to the collection page when they fail. A schema may override per-schema with `SCHEMA.workshopEnforce`.
MARAUTH_CONFIG_WORKSHOP_ENFORCE = true

-- Enforcement mode. false (default) kicks only players who have NONE of the collection's addons mounted; true requires EVERY addon to be present. A schema may override with `SCHEMA.workshopRequireAll`.
MARAUTH_CONFIG_WORKSHOP_REQUIRE_ALL = false

-- Kick reason shown to players who fail the gate. A schema may override with `SCHEMA.workshopKickMessage`.
MARAUTH_CONFIG_WORKSHOP_KICK_MESSAGE = "@config.workshop.kick"

-- Seconds after a player's initial spawn before the content check is sent, giving their client Lua time to finish loading its net receiver.
MARAUTH_CONFIG_WORKSHOP_CHECK_DELAY = 5

-- Grace period (seconds) for a client to report its verdict before the server assumes failure and kicks. 0 disables the timeout: the default, since a silent check usually means a still-loading client rather than missing content. Raise it only if you want to also catch clients that strip the check.
MARAUTH_CONFIG_WORKSHOP_TIMEOUT = 0

-- ---------------------------------------------------------------------------
-- Logs
-- ---------------------------------------------------------------------------
-- Days the in-game logs keep a record before the hourly sweep removes it. 0 keeps everything. Chat and combat are the bulk of it, roughly two records a minute for each player online, so a busy server on SQLite should keep this short.
MARAUTH_CONFIG_LOGS_RETENTION_DAYS = 14

-- Most records the logs table holds. Past it the oldest are removed by the same sweep, whatever their age. 0 for no ceiling.
MARAUTH_CONFIG_LOGS_MAX_ROWS = 1000000

-- Days a text search reaches back when no period is picked. Free text has no index to answer it, and on SQLite a search over months of records would hold the server for a while; searches by SteamID, event type or category always cover everything kept.
MARAUTH_CONFIG_LOGS_SEARCH_DAYS = 7

-- ---------------------------------------------------------------------------
-- Access gate (server whitelist)
-- ---------------------------------------------------------------------------
-- Default enforcement state for the access gate in `addons/admin/access`. This is only the seed value: once an admin flips it with `accesstoggle`, the live state lives in the gate's JSON state file and this constant is ignored. Off by default so a fresh install never locks its own operator out before the roster has anyone in it.
MARAUTH_CONFIG_ACCESS_ENFORCE = false

-- SteamID64s that always pass the gate, checked before the database cache is consulted. This is the recovery hatch: entries here get in even when the database is unreachable and every other check would fail closed. Keep it to the operators who must always be able to reach the server.
MARAUTH_CONFIG_ACCESS_ROOT = {}

-- Optional application / Discord link, substituted for `{url}` in the messages below. Leave empty to drop the token from any message that carries it.
MARAUTH_CONFIG_ACCESS_URL = "https://project-marauth.com"

-- Seconds between expiry sweeps. The sweep prunes lapsed entries and kicks any online player whose timed pass just ran out.
MARAUTH_CONFIG_ACCESS_SWEEP_INTERVAL = 60

-- Rejection copy, keyed by the `MARAUTH_ACCESS_REASON_*` codes. Literal string keys because this file loads long before the access addon defines those constants. Supported substitution tokens: `{reason}` (the note stored on the entry), `{expiry}` (formatted expiry date), `{url}` (the link above).
MARAUTH_CONFIG_ACCESS_MESSAGES = {
    ["not_listed"] = "@config.access.not_listed",
    ["expired"]    = "@config.access.expired",
    ["denied"]     = "@config.access.denied",
    ["not_ready"]  = "@config.access.not_ready",
}

-- ---------------------------------------------------------------------------
-- Bans
-- ---------------------------------------------------------------------------
-- Seconds between ban sweeps. The sweep drops lapsed bans out of the live cache and removes any player whose timed ban has just run out from under them.
MARAUTH_CONFIG_BAN_SWEEP_INTERVAL = 60

-- Optional appeal link, substituted for `{url}` in the messages below. Leave empty to drop the token from any message that carries it.
MARAUTH_CONFIG_BAN_URL = ""

-- Disconnect copy, keyed by the `MARAUTH_BAN_REASON_*` codes. Literal string keys because this file loads long before the ban service defines those constants. Supported substitution tokens: `{reason}` (the note stored on the ban), `{expiry}` (formatted deadline, or "never"), `{url}` (the link above).
MARAUTH_CONFIG_BAN_MESSAGES = {
    ["banned"] = "@config.ban.banned",
    ["device"] = "@config.ban.device",
    ["ip"]     = "@config.ban.ip",
}

-- ---------------------------------------------------------------------------
-- Moderation
-- ---------------------------------------------------------------------------
-- Seconds between moderation sweeps. The sweep ends mutes, gags and OOC timeouts whose time is up, tells the player, and retries anything the platform has not confirmed yet.
MARAUTH_CONFIG_MODERATION_SWEEP_INTERVAL = 15

-- Whether sanctions issued in game are recorded on the platform when a backend such as Relay is connected. With it off every record stays on this server and the Records tab shows local history only.
MARAUTH_CONFIG_MODERATION_SYNC = true

-- Which sanctions are announced to everyone in chat, without naming the staff member. Literal string keys because this file loads long before the moderation addon defines its kind constants. Staff are always told, through the admin activity feed.
MARAUTH_CONFIG_MODERATION_ANNOUNCE = {
    ["kick"]        = true,
    ["ban"]         = true,
    ["ooc_timeout"] = true,
}

-- Whether an announcement carries the reason the staff member wrote. Turn it off when reasons tend to hold details that should stay between staff and the player.
MARAUTH_CONFIG_MODERATION_ANNOUNCE_REASON = true

-- Duration presets the Records dialogs offer for each kind, in `ParseDuration` spelling. The first entry is picked by default. A custom duration can always be typed.
MARAUTH_CONFIG_MODERATION_DURATIONS = {
    ["mute"]        = { "15m", "1h", "1d", "1w", "perm" },
    ["gag"]         = { "15m", "1h", "1d", "1w", "perm" },
    ["ooc_timeout"] = { "30m", "2h", "1d", "1w", "perm" },
    ["ban"]         = { "1d", "3d", "1w", "4w", "perm" },
}

-- Commands a muted player may not run, by command name, on top of every chat class. Private messages bypass the chat pipeline, so they have to be listed here to be covered by a mute.
MARAUTH_CONFIG_MODERATION_MUTED_COMMANDS = {
    ["pm"]    = true,
    ["reply"] = true,
}

-- Disconnect copy for a kick issued through the moderation tools. Supported substitution tokens: `{reason}` (what the staff member wrote) and `{url}` (the ban appeal link above).
MARAUTH_CONFIG_MODERATION_KICK_MESSAGE = "@config.moderation.kick"

-- How many records the Records tab reads for one person, newest first, from this server and from the platform each.
MARAUTH_CONFIG_MODERATION_RECORD_LIMIT = 100

-- ---------------------------------------------------------------------------
-- Durability
-- ---------------------------------------------------------------------------
-- Master switch for item condition. With this off `marauth.durability:IsTracked` answers false for everything, so nothing wears, nothing breaks, the equip / wear / use gates never refuse, and the inventory draws no condition bars. Existing values already stored on rows are left alone rather than cleared, so a schema can turn the system off and back on without losing what its players had spent.
MARAUTH_CONFIG_DURABILITY = true

-- Whether breaking an item notifies its owner. The break itself is silent otherwise: the condition bar goes red and the item stops equipping, which a player deep in a firefight will notice a good deal later than a popup.
MARAUTH_CONFIG_DURABILITY_NOTIFY = true

-- ---------------------------------------------------------------------------
-- Protection
-- ---------------------------------------------------------------------------
-- Most of a hit that additive protection (`damageReduction` / `hitGroupReduction` on worn apparel and equipped armor) can remove, summed across every piece covering the hitgroup. Layering garments and armor never passes this, so a schema can cap stacking at its strongest faction's protection. `hitGroupMultiplier` protection is applied after it and is not capped.
MARAUTH_CONFIG_DAMAGE_REDUCTION_CAP = 1

-- ---------------------------------------------------------------------------
-- PAC3 parts
-- ---------------------------------------------------------------------------
-- Master switch for cosmetic part attachment. With this off `marauth.pac:Attach` refuses and the inventory recompute resolves to an empty set, so items declaring `pacData` have no visual side effect and nothing is ever published to render. Read at call time rather than at boot, but there is no runtime path that flips it: a schema sets it once. Independent of whether PAC3 is installed, which only decides which renderer draws an attached part.
MARAUTH_CONFIG_PAC = true

-- Whether a part with no PAC3 installed falls back to the framework's own bone-follow renderer. Off makes PAC3 a hard requirement: parts still attach and still replicate, they just draw nothing until the addon is present. On is the default because a schema shipping a smoking or eyewear system should not silently lose it on a server that never mounted PAC3.
MARAUTH_CONFIG_PAC_FALLBACK = true

-- ---------------------------------------------------------------------------
-- Player vocals (pain / death / yawn)
-- ---------------------------------------------------------------------------
-- Default pain vocals, used by any character whose class and faction declare neither. A faction or class overrides with `FACTION.painSounds` / `CLASS.painSounds`, which accepts the same shapes as this default (a single path, a flat array, or the gendered table below) plus `false` to make the role mute and a function `(client, character)` returning any of those. The gendered form is indexed by `CHARACTER:GetGender`; a flat list is used for everyone.
MARAUTH_CONFIG_VOCAL_PAIN = {
    male = {
        "vo/npc/male01/pain01.wav",
        "vo/npc/male01/pain02.wav",
        "vo/npc/male01/pain03.wav",
        "vo/npc/male01/pain04.wav",
        "vo/npc/male01/pain05.wav",
        "vo/npc/male01/pain06.wav",
    },
    female = {
        "vo/npc/female01/pain01.wav",
        "vo/npc/female01/pain02.wav",
        "vo/npc/female01/pain03.wav",
        "vo/npc/female01/pain04.wav",
        "vo/npc/female01/pain05.wav",
        "vo/npc/female01/pain06.wav",
    },
}

-- Sound level (dB falloff distance) for pain vocals. Roughly the yell hearing distance, so a grunt carries about as far as the character shouting would. Overridden per role with `painSoundLevel`.
MARAUTH_CONFIG_VOCAL_PAIN_LEVEL = 75

-- Pitch for pain vocals, as a fixed number or a `{ min, max }` range rolled per emission. Overridden per role with `painSoundPitch`.
MARAUTH_CONFIG_VOCAL_PAIN_PITCH = { 95, 105 }

-- Minimum seconds between pain vocals from the same player. Damage arrives as one event per shotgun pellet / fall / burn tick, so without this a single hit stacks several grunts.
MARAUTH_CONFIG_VOCAL_PAIN_COOLDOWN = 0.65

-- Default death vocals. Same shapes and same override rules as `MARAUTH_CONFIG_VOCAL_PAIN`, via `FACTION.deathSounds` / `CLASS.deathSounds`. The deeper end of the citizen pain set doubles as the death cry, which is what the engine's own citizen death script uses.
MARAUTH_CONFIG_VOCAL_DEATH = {
    male = {
        "vo/npc/male01/pain07.wav",
        "vo/npc/male01/pain08.wav",
        "vo/npc/male01/pain09.wav",
    },
    female = {
        "vo/npc/female01/pain07.wav",
        "vo/npc/female01/pain08.wav",
        "vo/npc/female01/pain09.wav",
    },
}

-- Sound level (dB falloff distance) for death vocals. Slightly further than pain: a death cry is the loudest thing a character ever does. Overridden per role with `deathSoundLevel`.
MARAUTH_CONFIG_VOCAL_DEATH_LEVEL = 85

-- Pitch for death vocals, fixed or `{ min, max }`. Overridden per role with `deathSoundPitch`.
MARAUTH_CONFIG_VOCAL_DEATH_PITCH = { 95, 105 }

-- Default yawns. Same shapes and same override rules as `MARAUTH_CONFIG_VOCAL_PAIN`, via `FACTION.yawnSounds` / `CLASS.yawnSounds`, and a role set to `false` does not yawn at all.
MARAUTH_CONFIG_VOCAL_YAWN = {
    male = {
        "marauth/exhaustion/yawn_male_01.ogg",
        "marauth/exhaustion/yawn_male_02.ogg",
        "marauth/exhaustion/yawn_male_03.ogg",
        "marauth/exhaustion/yawn_male_04.ogg",
        "marauth/exhaustion/yawn_male_05.ogg",
    },
    female = {
        "marauth/exhaustion/yawn_female_01.ogg",
    },
}

-- Sound level (dB falloff distance) for yawns: across a room, not down the street. Overridden per role with `yawnSoundLevel`.
MARAUTH_CONFIG_VOCAL_YAWN_LEVEL = 68

-- Pitch for yawns, fixed or `{ min, max }`. Wide enough that the one female recording does not read as a repeat. Overridden per role with `yawnSoundPitch`.
MARAUTH_CONFIG_VOCAL_YAWN_PITCH = { 92, 108 }

-- Default idle vocals: the breathing, moaning or muttering a character makes now and then on its own, every `MARAUTH_CONFIG_VOCAL_IDLE_INTERVAL` seconds while alive. Off by default; a role turns it on with `idleSounds` (same shapes as `painSounds`) and may set `idleSoundLevel`, `idleSoundPitch` and `idleSoundInterval`.
MARAUTH_CONFIG_VOCAL_IDLE = false

-- Sound level for idle vocals. Overridden per role with `idleSoundLevel`.
MARAUTH_CONFIG_VOCAL_IDLE_LEVEL = 70

-- Pitch for idle vocals, fixed or `{ min, max }`. Overridden per role with `idleSoundPitch`.
MARAUTH_CONFIG_VOCAL_IDLE_PITCH = 100

-- Seconds between a character's idle vocals, `{ min, max }`, rolled afresh each time. Overridden per role with `idleSoundInterval`.
MARAUTH_CONFIG_VOCAL_IDLE_INTERVAL = { 12, 30 }

--- Tunables for the player ragdoll service. Schemas may override any of these in their configuration (they are plain globals) to retune corpse lifetime, cleanup, and the physics carried over from the death.
---@realm shared

-- Seconds a corpse stays in the world before it is removed. 0 keeps it until something else removes it (a new death by the same player, a map cleanup, an admin).
MARAUTH_CONFIG_RAGDOLL_LIFETIME = 120

-- Remove a player's corpse the moment they respawn instead of letting it live out its lifetime.
MARAUTH_CONFIG_RAGDOLL_REMOVE_ON_SPAWN = false

-- Remove a player's corpse when they disconnect. Off by default so leaving mid-fight still leaves a body behind; the lifetime timer cleans it up either way.
MARAUTH_CONFIG_RAGDOLL_REMOVE_ON_DISCONNECT = false

-- Fraction of the player's velocity at the moment of death carried into every physics bone. 1 reproduces it exactly, 0 drops the corpse in place.
MARAUTH_CONFIG_RAGDOLL_VELOCITY_SCALE = 1

-- Fraction of the killing blow's damage force applied to the physics bone nearest the hit position. 0 disables the death punch entirely.
MARAUTH_CONFIG_RAGDOLL_FORCE_SCALE = 1

-- Seconds one impact on a living body lasts. A hard landing, or a strike from one moving object, deals only its hardest hit inside the window, so a body that slaps the floor with every limb or bounces is hurt once rather than once per bone.
MARAUTH_CONFIG_RAGDOLL_IMPACT_WINDOW = 1

-- Seconds after a player lets go of a living body with the physics gun during which its next hard landing deals nothing, so staff moving an unconscious player cannot hurt them by letting go.
MARAUTH_CONFIG_RAGDOLL_DROP_CUSHION = 3
