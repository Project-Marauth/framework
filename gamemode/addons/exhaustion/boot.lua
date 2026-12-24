local ADDON = ADDON

ADDON.name = "Exhaustion"
ADDON.description = "Getting tired shows: heavy eyelids, double vision, yawns other people catch, nodding off on your feet. Characters who run out of rest collapse for a short while and wake with a little rest back."
ADDON.author = "riggs9162"

---@class marauth.exhaustion
--- What running out of sleep looks and feels like, and passing out at the bottom of the meter. The body and recovery are an ordinary timed ragdoll, so the near-death addon's unconscious camera, overlay and countdown all apply without any code here. The eyes are client presentation driven by the needs replication the owner already receives; only yawns, which other players hear, go over the network.
---@field collapsing table<Player, boolean> Server: players in the seconds between giving out and hitting the floor.
---@field yawn table<Player, table> Server: each tired player's yawn schedule.
---@field yawning table<Player, number> Client: when each yawning player in view started, for their open mouth.
---@field eyes table Client: the local player's eye state. Kept across reloads so a live reload does not snap the screen clear.
marauth.exhaustion = marauth.exhaustion or {}
marauth.exhaustion.collapsing = marauth.exhaustion.collapsing or {}
marauth.exhaustion.yawn = marauth.exhaustion.yawn or {}
marauth.exhaustion.yawning = marauth.exhaustion.yawning or {}

--- Rest level at or below which a character passes out.
MARAUTH_EXHAUSTION_THRESHOLD = 1

--- Seconds a character stays unconscious.
MARAUTH_EXHAUSTION_DURATION = 30

--- Rest level a character is given the moment they pass out.
MARAUTH_EXHAUSTION_RECOVERED_LEVEL = 10

--- Seconds between checks. Matches the needs tick, since the level cannot change faster than that on its own.
MARAUTH_EXHAUSTION_CHECK_INTERVAL = MARAUTH_NEED_TICK_INTERVAL

--- Ragdoll reason a blackout runs under, which is how a client tells it apart from being knocked out by something else.
MARAUTH_EXHAUSTION_RAGDOLL_REASON = "exhaustion"

--- Seconds between a character giving out and their body hitting the floor. Long enough to feel it coming and too short to do anything about it.
MARAUTH_EXHAUSTION_COLLAPSE_TIME = 4

--- Rest level at which tiredness starts to show. Matches the top of the "Tired" need tier.
MARAUTH_EXHAUSTION_TIRED_LEVEL = 35

--- Fatigue at `MARAUTH_EXHAUSTION_TIRED_LEVEL`, so the first point of being tired can already be seen.
MARAUTH_EXHAUSTION_FATIGUE_FLOOR = 0.22

--- Fatigue from which a character starts nodding off on their feet. About the top of the "Exhausted" need tier.
MARAUTH_EXHAUSTION_NOD_FATIGUE = 0.65

--- Seconds between yawns at the first sign of tiredness.
MARAUTH_EXHAUSTION_YAWN_GAP_MAX = 240

--- Seconds between yawns at the very bottom of the meter.
MARAUTH_EXHAUSTION_YAWN_GAP_MIN = 70

--- Shortest gap between any two yawns from one player, which also stops a crowd passing one yawn around forever.
MARAUTH_EXHAUSTION_YAWN_COOLDOWN = 30

--- Seconds a yawn lasts, from the first breath to the eyes clearing.
MARAUTH_EXHAUSTION_YAWN_TIME = 5.5

--- How close someone must be to catch a yawn.
MARAUTH_EXHAUSTION_CONTAGION_RADIUS = 400

--- Rest level at or below which a character can catch a yawn. Higher than tiredness itself, since catching one takes no real need to sleep.
MARAUTH_EXHAUSTION_CONTAGION_LEVEL = 60

--- Odds of catching a yawn from someone in sight.
MARAUTH_EXHAUSTION_CONTAGION_CHANCE = 0.35

--- Whether yawns, nods, collapses and wakings show as forced `/me` actions in chat.
MARAUTH_EXHAUSTION_EMOTES = true

--- Shortest gap between two nodding-off actions from one player, however often their client reports one.
MARAUTH_EXHAUSTION_NOD_EMOTE_COOLDOWN = 20

--- Whether hearing loss also muffles the world through the engine's player DSP. Off because a player's sound stayed muffled with `dsp_player` back at 0, and that has not been explained. The heartbeat does not depend on this.
MARAUTH_EXHAUSTION_MUFFLE_HEARING = false

--- Music under being tired, looped from a random point and louder the less rest is left.
MARAUTH_EXHAUSTION_MUSIC = "sound/marauth/conscioustypebeat.ogg"

--- Volume of the music at the very bottom of the meter, before the player's own setting.
MARAUTH_EXHAUSTION_MUSIC_VOLUME = 0.6

--- How far the schema's ambient and combat music drops while the tiredness music is at its loudest. 0.85 leaves it at 15% so the tired music carries the moment.
MARAUTH_EXHAUSTION_AMBIENCE_DUCK = 0.85

--- Compiled eyelid shader. See tools/shaders/marauth_eyelids2_ps2x.hlsl.
MARAUTH_EXHAUSTION_SHADER = "marauth_eyelids2_ps20b"

--- The first eyelid shader, used only by clients whose Workshop content predates the current one. It takes the lower lid and a tilt where the current one takes the eye shape and the blood vessels, so it always shows one eye with vessels.
MARAUTH_EXHAUSTION_SHADER_LEGACY = "marauth_eyelids_ps20b"

--- Retina map the closed lids are drawn from.
MARAUTH_EXHAUSTION_RETINA = "marauth/exhaustion/retina.png"
