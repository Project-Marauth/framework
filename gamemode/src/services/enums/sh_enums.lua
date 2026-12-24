--- Single-source-of-truth for `MARAUTH_*` constants used across core. Subsystems that previously declared the same enums idempotently (notably `sh_inventory.lua` and `sh_item.lua`) keep an `or`-guarded redeclaration so this file's load order does not matter: whichever file evaluates first wins.
---@realm shared

-- ---------------------------------------------------------------------------
-- Item categories. Purely presentational: they group items for the player and for the admin spawn menu, and nothing else. No framework behaviour keys off them, so the correct question when picking one is only ever "what shelf does this belong on", never "what should this item be able to do". What an item can do is stated by what it declares: `equipSlot` makes it equippable, `apparelSlot` makes it wearable, an `OnUse` makes it useable.
--
-- Each is a lower_snake_case string that greps cleanly; display names live in `MARAUTH_ITEM_CATEGORY_LABELS` beside them, so the raw id never reaches a player.
-- ---------------------------------------------------------------------------

-- Guns, melee weapons and shields. Things whose purpose is to hurt somebody.
MARAUTH_ITEM_WEAPON = "weapon"

-- Boxed rounds, magazines, shells and rockets. Feeds a weapon, is not one.
MARAUTH_ITEM_AMMUNITION = "ammunition"

-- Protective plate, vests and helmets that occupy an equipment slot. Ordinary clothing is `APPAREL`.
MARAUTH_ITEM_ARMOR = "armor"

-- Worn clothing: jackets, trousers, boots, gloves, masks. Anything filling an apparel slot for how it looks rather than what it stops.
MARAUTH_ITEM_APPAREL = "apparel"

-- Carried working equipment: radios, lockpicks, flashlights, restraints, watches. Kit you use to do a job.
MARAUTH_ITEM_GEAR = "gear"

-- Bandages, kits, injectors, antidotes. Anything applied to a body to mend it.
MARAUTH_ITEM_MEDICAL = "medical"

-- Food and drink alike. Named for provisions rather than food because half the shelf is water, soda and coffee, and calling those "food" never sat right.
MARAUTH_ITEM_PROVISION = "provision"

-- Refined crafting inputs: steel, cloth, gunpowder, circuitry. Stock you build from, already processed into a usable form.
MARAUTH_ITEM_MATERIAL = "material"

-- Scrap and broken goods recovered rather than made: dead rifles, burnt-out electronics, bones, wreckage. Feedstock for a breakdown bench, not a workbench.
MARAUTH_ITEM_SALVAGE = "salvage"

-- Sealed bulk packages bought from a vendor and broken open for their contents. The crate is the item; what is inside it is not.
MARAUTH_ITEM_SUPPLY = "supply"

-- Paperwork: identification, ration and relocation coupons, blueprints, newspapers. Read or presented, never used up.
MARAUTH_ITEM_DOCUMENT = "document"

-- Money and anything else carried purely to be traded for its worth.
MARAUTH_ITEM_CURRENCY = "currency"

-- Items that stop being items when used: radios, televisions, campfires, turrets and mines that become a world entity on placement.
MARAUTH_ITEM_DEPLOYABLE = "deployable"

-- Display names, resolved through `marauth.item:GetCategoryLabel`. Kept here next to the ids so adding a category is one edit rather than two files apart, and so a schema registering its own can extend the table in place.
MARAUTH_ITEM_CATEGORY_LABELS = {
    [MARAUTH_ITEM_WEAPON]     = "@item.category.weapon",
    [MARAUTH_ITEM_AMMUNITION] = "@item.category.ammunition",
    [MARAUTH_ITEM_ARMOR]      = "@item.category.armor",
    [MARAUTH_ITEM_APPAREL]    = "@item.category.apparel",
    [MARAUTH_ITEM_GEAR]       = "@item.category.gear",
    [MARAUTH_ITEM_MEDICAL]    = "@item.category.medical",
    [MARAUTH_ITEM_PROVISION]  = "@item.category.provisions",
    [MARAUTH_ITEM_MATERIAL]   = "@item.category.materials",
    [MARAUTH_ITEM_SALVAGE]    = "@item.category.salvage",
    [MARAUTH_ITEM_SUPPLY]     = "@item.category.supplies",
    [MARAUTH_ITEM_DOCUMENT]   = "@item.category.documents",
    [MARAUTH_ITEM_CURRENCY]   = "@item.category.currency",
    [MARAUTH_ITEM_DEPLOYABLE] = "@item.category.deployables",
}

-- ---------------------------------------------------------------------------
-- Equipment slot keys (named singletons). Misc is an array, addressed via a separate index argument on the relevant API methods.
-- ---------------------------------------------------------------------------
MARAUTH_EQUIPMENT_PRIMARY   = "primary"
MARAUTH_EQUIPMENT_SECONDARY = "secondary"
MARAUTH_EQUIPMENT_TERTIARY  = "tertiary"
MARAUTH_EQUIPMENT_ARMOR     = "armor"
MARAUTH_EQUIPMENT_MISC      = "misc"

-- ---------------------------------------------------------------------------
-- Apparel slot keys (named singletons).
-- ---------------------------------------------------------------------------
MARAUTH_APPAREL_HEAD  = "head"
MARAUTH_APPAREL_FACE  = "face"
MARAUTH_APPAREL_EYES  = "eyes"
MARAUTH_APPAREL_TORSO = "torso"
MARAUTH_APPAREL_HANDS = "hands"
MARAUTH_APPAREL_LEGS  = "legs"
MARAUTH_APPAREL_FEET  = "feet"

-- ---------------------------------------------------------------------------
-- Character `data` JSON keys (network-stable strings; constants give call sites a grep-able handle). Written by the framework and read by the addons that own the corresponding feature.
-- ---------------------------------------------------------------------------
-- True when the character opted into corrective eyewear at creation: their vision blurs while no vision-correcting item is worn in the EYES apparel slot. Owned by the `eyesight` addon; persisted by the character-creation handler.
MARAUTH_DATA_GLASSES_REQUIRED = "glasses.required"

-- The gender picked at creation (`"male"` / `"female"`). Read by `CHARACTER:GetGender` ahead of any model-derived guess so the choice survives onto factions whose model pool has no female variant.
MARAUTH_DATA_GENDER = "gender"

-- The registered faction id (string, not the numeric index) the character last belonged to. Stamped by `CHARACTER:SetFaction` and read back by the character restore so a faction outlives the session that set it; see `MARAUTH_CONFIG_PERSIST_FACTION`, which gates the whole mechanism.
MARAUTH_DATA_FACTION = "faction"

-- The chosen `hair` bodygroup submodel value. Owned by `marauth.appearance`; validated against `MARAUTH_CONFIG_HAIR_STYLES` for the character's model, and re-stamped by every appearance recompute rather than persisted as a bodygroup, since bodygroups are never saved.
MARAUTH_DATA_HAIR = "hair"

-- The chosen `beard` bodygroup submodel value, 0 being clean-shaven. Only meaningful on models carrying a `beard` bodygroup, which is the male citizen set; stored but inert everywhere else.
MARAUTH_DATA_BEARD = "beard"

-- The chosen hair colour. Tints hair and beard together because both materials carry the same `HairColor` material proxy. Stored as a `Color` and read back through `marauth.appearance:ToColor`, since the JSON round-trip drops the metatable.
MARAUTH_DATA_HAIR_COLOR = "hair.color"

-- The chosen eye-colour id from `MARAUTH_CONFIG_EYE_COLORS`. Carries no appearance of its own: it selects which band of the model's face skins the character's `skin` is drawn from, because these models encode eye colour into the skin rather than into a bodygroup.
MARAUTH_DATA_EYE_COLOR = "eye.color"

-- The chosen bust size, from -1 (smallest) through 0 (the model's default) to 1 (largest). Owned by `marauth.appearance`; only models listed in `MARAUTH_CONFIG_BUST_MODELS` carry the flex controllers it drives, so it is stored but inert on every other model.
MARAUTH_DATA_BUST = "bust"

-- Key prefix for persisted need levels: the full key is `MARAUTH_DATA_NEED_PREFIX .. needID` (e.g. `"needs.hunger"`). Owned by `marauth.needs`; read and written through `CHARACTER:GetNeed` / `SetNeed` rather than by touching `character.data` directly.
MARAUTH_DATA_NEED_PREFIX = "needs."

-- Key prefix for a skill's accumulated experience: `MARAUTH_DATA_SKILL_PREFIX .. skillID` (e.g. `"skill.scavenging"`). Owned by `marauth.progression`; the stored value is raw XP, never a level, so retuning the curve re-derives every level without a migration.
MARAUTH_DATA_SKILL_PREFIX = "skill."

-- Key prefix for an active experience booster: `MARAUTH_DATA_SKILL_BOOST_PREFIX .. skillID`, holding `{ multiplier, endTime }` where `endTime` is an absolute `os.time()` deadline so a booster survives a restart rather than restarting with it.
MARAUTH_DATA_SKILL_BOOST_PREFIX = "skill.boost."

-- Key prefix for banked flat bonus experience: `MARAUTH_DATA_SKILL_BONUS_PREFIX .. skillID`. Unlike a booster this never expires and is consumed whole by the next award into that skill.
MARAUTH_DATA_SKILL_BONUS_PREFIX = "skill.bonus."

-- Key prefix for practice not yet slept on: `MARAUTH_DATA_SKILL_PRACTICE_PREFIX .. skillID`. Awards bank here first and only become experience when the character sleeps.
MARAUTH_DATA_SKILL_PRACTICE_PREFIX = "skill.practice."

-- When the character was last played, as `os.time()`. Written on logout so the next load can tell how long they were away and consolidate their practice if it was long enough.
MARAUTH_DATA_PRACTICE_LAST_SEEN = "practice.lastSeen"

-- Key prefix for how often a craft was made recently: `MARAUTH_DATA_CRAFT_REPEAT_PREFIX .. group`, holding `{ count, time }`. The count falls by one every `MARAUTH_CONFIG_CRAFT_REPEAT_RECOVERY` seconds.
MARAUTH_DATA_CRAFT_REPEAT_PREFIX = "craft.repeat."

-- Key prefix marking a craft the character has made before: `MARAUTH_DATA_CRAFT_KNOWN_PREFIX .. group`. The first one pays `MARAUTH_CONFIG_CRAFT_FIRST_BONUS` times as much.
MARAUTH_DATA_CRAFT_KNOWN_PREFIX = "craft.known."

-- Key prefix for per-faction experience: `MARAUTH_DATA_FACTION_XP_PREFIX .. factionID`. Keyed by the faction's string id rather than its numeric index, which is load-order dependent and would silently re-point a character's progress if a faction file were added or removed.
MARAUTH_DATA_FACTION_XP_PREFIX = "factionxp."

-- Key prefix for a point pool balance: `MARAUTH_DATA_POINTS_PREFIX .. poolID` (e.g. `"points.loyalty"`). Pools are registered by the schema; the framework only owns the storage and the tier banding.
MARAUTH_DATA_POINTS_PREFIX = "points."

-- Key prefix for a granted whitelist: `MARAUTH_DATA_WHITELIST_PREFIX .. whitelistID`, stored as a literal `true`. Grants are per character, so the same account can hold a whitelist on one character and not another.
MARAUTH_DATA_WHITELIST_PREFIX = "whitelist."

-- ---------------------------------------------------------------------------
-- Progression: the skill experience curve. Levels run 1 to `MARAUTH_CONFIG_SKILL_MAX_LEVEL`, each costing seven percent more than the one before it, so the first ten levels together cost less than the last one alone. Zero experience reads as level 1, never level 0.
-- ---------------------------------------------------------------------------
-- Experience cost of the second level, and the base every later cost is grown from.
MARAUTH_SKILL_BASE_COST = 83

-- Per-level growth factor applied to `MARAUTH_SKILL_BASE_COST`: `cost(L) = floor(base * growth ^ (L - 1))`.
MARAUTH_SKILL_GROWTH = 1.07

-- Proficiency tier names, ordered lowest to highest, one per `MARAUTH_CONFIG_SKILL_TIER_STEP` levels. The tier rather than the raw level is what a skill card shows as a rank, which is where names like "Journeyman Cook" come from: the tier supplies the adjective and the skill's `title` supplies the noun.
MARAUTH_SKILL_TIERS = {
    "@enums.skill.tier.novice",
    "@enums.skill.tier.amateur",
    "@enums.skill.tier.apprentice",
    "@enums.skill.tier.adept",
    "@enums.skill.tier.journeyman",
    "@enums.skill.tier.professional",
    "@enums.skill.tier.veteran",
    "@enums.skill.tier.expert",
    "@enums.skill.tier.master",
    "@enums.skill.tier.grandmaster",
}

-- ---------------------------------------------------------------------------
-- Progression failure codes, returned as the second value from the CHARACTER mutators.
-- ---------------------------------------------------------------------------
MARAUTH_PROGRESSION_FAIL_INVALID_SKILL   = "INVALID_SKILL"
MARAUTH_PROGRESSION_FAIL_INVALID_POOL    = "INVALID_POOL"
MARAUTH_PROGRESSION_FAIL_INVALID_FACTION = "INVALID_FACTION"
MARAUTH_PROGRESSION_FAIL_NO_PROGRESSION  = "NO_PROGRESSION"
MARAUTH_PROGRESSION_FAIL_MAX_LEVEL       = "MAX_LEVEL"
MARAUTH_PROGRESSION_FAIL_BAD_AMOUNT      = "BAD_AMOUNT"
MARAUTH_PROGRESSION_FAIL_NOT_ENOUGH      = "NOT_ENOUGH"

-- ---------------------------------------------------------------------------
-- Whitelist and blacklist. A whitelist is a plain string id declared by a role (`CLASS.whitelistId` / `FACTION.whitelistId`) and granted per character; a blacklist is the inverse, held against a SteamID64 so a sanction cannot be shed by rerolling.
-- ---------------------------------------------------------------------------
-- Blacklist scopes. `feature` targets an id registered with `marauth.blacklist:RegisterFeature`; the other two target a faction or class registry id.
MARAUTH_BLACKLIST_SCOPE_FACTION = "faction"
MARAUTH_BLACKLIST_SCOPE_CLASS   = "class"
MARAUTH_BLACKLIST_SCOPE_FEATURE = "feature"

MARAUTH_WHITELIST_FAIL_DISABLED    = "DISABLED"
MARAUTH_WHITELIST_FAIL_UNKNOWN_ID  = "UNKNOWN_ID"
MARAUTH_WHITELIST_FAIL_NO_CHARACTER = "NO_CHARACTER"
MARAUTH_WHITELIST_FAIL_ALREADY     = "ALREADY"
MARAUTH_WHITELIST_FAIL_NOT_HELD    = "NOT_HELD"

-- ---------------------------------------------------------------------------
-- Need ids (string enums; keys into `marauth.needs` and, prefixed, into `character.data`). Schemas may register further needs of their own; these three ship with the framework.
-- ---------------------------------------------------------------------------
MARAUTH_NEED_HUNGER = "hunger"
MARAUTH_NEED_THIRST = "thirst"

-- Rest, not stamina: this need tracks how slept the character is, drains steadily while awake, and is restored properly only by sleeping. The id stays `"energy"` because that is the field name the food items already declare (`ITEM.energy` on coffee, tea, espresso), which top it up a little without substituting for actual sleep.
MARAUTH_NEED_ENERGY = "energy"

-- Ceiling for a need level unless the registration overrides it via `max`. Levels run 0 (fully depleted) to this value (fully satisfied), so a bar fraction is always `level / max`.
MARAUTH_NEED_DEFAULT_MAX = 100

-- Seconds between drain ticks. One shared timer serves every player, so this is a server-wide cadence rather than a per-player one; decay rates are declared per real-time minute and scaled by this interval.
MARAUTH_NEED_TICK_INTERVAL = 5

-- Severity tiers returned by `marauth.needs:GetTier`, ordered worst to best. Network-stable strings so HUD labels and threshold hooks can switch on them.
MARAUTH_NEED_TIER_EMPTY    = "empty"
MARAUTH_NEED_TIER_CRITICAL = "critical"
MARAUTH_NEED_TIER_LOW      = "low"
MARAUTH_NEED_TIER_FINE     = "fine"

-- ---------------------------------------------------------------------------
-- Stamina. The SyncVar carries the server's anchor `{ value, time, rate, bExhausted }` to the owner only; tunables live in `sh_config.lua`.
-- ---------------------------------------------------------------------------
MARAUTH_STAMINA_SYNCVAR = "marauth.stamina"

-- Seconds between stamina evaluations. One shared timer serves every player; the level itself is extrapolated continuously, so this only bounds how late a rate change is noticed.
MARAUTH_STAMINA_TICK_INTERVAL = 0.1

-- ---------------------------------------------------------------------------
-- Fall damage. The SyncVar carries a hard landing's hobble `{ start, duration, speed }` to the owner only, so both realms slow the player identically; tunables live in `sh_config.lua`.
-- ---------------------------------------------------------------------------
MARAUTH_FALLDAMAGE_HOBBLE_SYNCVAR = "marauth.falldamage.hobble"

-- ---------------------------------------------------------------------------
-- Player visibility. `EF_NODRAW` rides the engine's entity snapshot, and a client can be left holding a stale `true` after the server has cleared it, which leaves the player invisible to that client until a full update (rejoin, or `record 1; stop`). The server mirrors every `PLAYER:SetNoDraw` into a broadcast SyncVar, which travels over the reliable net channel, and each client sweeps its copy of the flag back into line with it.
-- ---------------------------------------------------------------------------
MARAUTH_PLAYER_NODRAW_SYNCVAR = "marauth.player.noDraw"

-- Seconds between client sweeps of every player's drawn state.
MARAUTH_PLAYER_NODRAW_SWEEP_INTERVAL = 0.5

-- Seconds a disagreement has to last before the client corrects it. The SyncVar and the entity snapshot are sent on different channels and land in either order, so a disagreement shorter than this is a change still arriving, not a stale flag.
MARAUTH_PLAYER_NODRAW_GRACE = 1.5

-- ---------------------------------------------------------------------------
-- Player hull. The server narrows every player's standing and ducked hull to this width on spawn and broadcasts it as a SyncVar, since `SetHull` is not networked by the engine; each client applies the same width so movement prediction matches the server.
-- ---------------------------------------------------------------------------
MARAUTH_PLAYER_HULL_WIDTH = 12

MARAUTH_PLAYER_HULL_SYNCVAR = "marauth.player.hullWidth"

-- Hull width the engine's damage knockback is rescaled to. The engine divides the push by the hull's volume, so a narrow hull would send a shot player flying; the knockback is corrected back to what a hull this wide would get.
MARAUTH_PLAYER_HULL_KNOCKBACK_WIDTH = 32

-- Ceiling the engine puts on a single damage knockback, in units per second.
MARAUTH_PLAYER_HULL_KNOCKBACK_MAX = 1000

-- ---------------------------------------------------------------------------
-- Combat state. `PLAYER:InCombat` reports true for this many seconds after the player last dealt or received damage; item definitions use it to stretch `actionLength` under fire.
-- ---------------------------------------------------------------------------
MARAUTH_COMBAT_TIMEOUT = 10

-- ---------------------------------------------------------------------------
-- Inventory grid defaults. Per-character overrides are still honoured.
-- ---------------------------------------------------------------------------
MARAUTH_INVENTORY_DEFAULT_WIDTH       = 5
MARAUTH_INVENTORY_DEFAULT_HEIGHT      = 4
MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE = 7

-- Default per-item stack ceiling unless an item overrides via `MaxStack`.
MARAUTH_DEFAULT_MAX_STACK = 32

-- Default action-bar length (seconds) for equipping equipment-category items. Item definitions can override per item via the `equipLength` field; apparel skips the timer entirely (clothes go on instantly).
MARAUTH_DEFAULT_EQUIP_LENGTH = 2

-- Key a crafted row's assembly stamp is stored under inside `marauth_items.data`: `{ time = os.time() of the claim, zone = id of the zone the bench stood in, or nil }`. Written once by the crafting addon when a finished job is claimed; schemas read it to tell freshly assembled goods from old stock, or to trace where something was made.
MARAUTH_DATA_CRAFTED = "crafted"

-- ---------------------------------------------------------------------------
-- Durability. Condition is per row, not per class: two rifles of the same class age independently, because the number lives in that row's own `marauth_items.data` blob rather than on the shared registry definition. A row that has never been worn stores nothing at all and reads as full, which is what lets the system land on an existing database without a migration. Reaching zero breaks the row for good: it stays in the inventory as a broken object and can never be equipped, worn or used again.
-- ---------------------------------------------------------------------------
-- Key the condition is stored under inside `marauth_items.data`. Network-stable: the same string identifies the value on the wire when the server pushes it to the owning client.
MARAUTH_DATA_DURABILITY = "durability"

-- Full condition, and the unit everything else is expressed in. A bar fraction is always `value / max`, so an item declaring `ITEM.maxDurability = 250` simply has more of the same points to spend rather than a different scale.
MARAUTH_DURABILITY_MAX = 100

-- The condition at which a row is broken. Zero rather than a separate flag, so there is exactly one source of truth: nothing can report a row as broken while it still holds points, or as whole while it holds none.
MARAUTH_DURABILITY_BROKEN = 0

-- ---------------------------------------------------------------------------
-- Wear contexts. A context names *how* an item was worked, and the item states what that costs it, so the same swing charges a machete and a crowbar differently without either knowing anything about the other. The framework charges the first five on its own; a schema may pass any other string of its own invention to `marauth.durability:Consume`, which treats an unknown context as costing whatever the item declares for it and nothing otherwise.
-- ---------------------------------------------------------------------------
-- The Use verb completing successfully on a row that survives the use. A consumable that is eaten by its own use never reaches this: the row is already gone.
MARAUTH_DURABILITY_CONTEXT_USE = "use"

-- A melee strike landing on something. Charged per hit that connects, not per swing, so flailing at open air costs nothing.
MARAUTH_DURABILITY_CONTEXT_MELEE = "melee"

-- A round leaving the barrel and hitting something. Per-hit rather than per-shot for the same reason melee is, and priced far lower because a magazine is a great many hits.
MARAUTH_DURABILITY_CONTEXT_FIRE = "fire"

-- A technical operation: a lockpick turning, a welder running, a terminal being spliced. Nothing in the engine announces these, so the schema owning the operation calls `marauth.durability:Consume` when its own action succeeds, or declares `ITEM.durabilityContext` so its Use verb charges this instead of `use`.
MARAUTH_DURABILITY_CONTEXT_TOOL = "tool"

-- Worn apparel or equipped armor absorbing a hit. Charged only against pieces that actually protect the hitgroup that was struck, and scaled by how hard the hit was.
MARAUTH_DURABILITY_CONTEXT_IMPACT = "impact"

-- Fallback cost per context, in condition points, used by any tracked item that declares nothing of its own. These are what make durability real out of the box rather than an opt-in nobody opts into: at these numbers a melee weapon survives a hundred landed hits and a firearm a thousand. Zero the entries here (or set `MARAUTH_CONFIG_DURABILITY = false`) to make wear entirely declaration-driven.
MARAUTH_DURABILITY_DEFAULT_COSTS = {
    [MARAUTH_DURABILITY_CONTEXT_USE]    = 0,
    [MARAUTH_DURABILITY_CONTEXT_MELEE]  = 1,
    [MARAUTH_DURABILITY_CONTEXT_FIRE]   = 0.1,
    [MARAUTH_DURABILITY_CONTEXT_TOOL]   = 0,
    [MARAUTH_DURABILITY_CONTEXT_IMPACT] = 0.5,
}

-- Single-context shorthand fields on an item definition, for items that only ever wear one way and would rather write `ITEM.durabilityLossOnUse = 10` than a one-entry `durabilityCosts` table. Read after `ITEM.durabilityCosts` and before the defaults above.
MARAUTH_DURABILITY_COST_FIELDS = {
    [MARAUTH_DURABILITY_CONTEXT_USE]    = "durabilityLossOnUse",
    [MARAUTH_DURABILITY_CONTEXT_MELEE]  = "durabilityLossOnHit",
    [MARAUTH_DURABILITY_CONTEXT_FIRE]   = "durabilityLossOnFire",
    [MARAUTH_DURABILITY_CONTEXT_TOOL]   = "durabilityLossOnTool",
    [MARAUTH_DURABILITY_CONTEXT_IMPACT] = "durabilityLossOnDamage",
}

-- Damage that counts as exactly one impact charge. A hit for this much costs a protective piece its declared impact cost; harder and softer hits scale linearly from it, clamped to `MARAUTH_DURABILITY_IMPACT_SCALE_MIN`/`_MAX` so neither a graze nor a point-blank slug is worth an absurd multiple.
MARAUTH_DURABILITY_IMPACT_UNIT = 25
MARAUTH_DURABILITY_IMPACT_SCALE_MIN = 0.25
MARAUTH_DURABILITY_IMPACT_SCALE_MAX = 4

-- ---------------------------------------------------------------------------
-- Condition tiers, worst to best. The tier rather than the raw percentage is what an item's condition reads as in words, and what a schema should switch on when it wants behaviour to change with wear.
-- ---------------------------------------------------------------------------
MARAUTH_DURABILITY_TIER_BROKEN   = "broken"
MARAUTH_DURABILITY_TIER_RUINED   = "ruined"
MARAUTH_DURABILITY_TIER_WORN     = "worn"
MARAUTH_DURABILITY_TIER_USED     = "used"
MARAUTH_DURABILITY_TIER_PRISTINE = "pristine"

MARAUTH_DURABILITY_TIER_LABELS = {
    [MARAUTH_DURABILITY_TIER_BROKEN]   = "@enums.durability.tier.broken",
    [MARAUTH_DURABILITY_TIER_RUINED]   = "@enums.durability.tier.ruined",
    [MARAUTH_DURABILITY_TIER_WORN]     = "@enums.durability.tier.worn",
    [MARAUTH_DURABILITY_TIER_USED]     = "@enums.durability.tier.used",
    [MARAUTH_DURABILITY_TIER_PRISTINE] = "@enums.durability.tier.pristine",
}

-- Lower bound of each tier as a fraction of the item's maximum, highest tier first. Walked in order by `marauth.durability:GetTier`, so the last entry's floor is what everything above zero falls back to; zero itself is `MARAUTH_DURABILITY_TIER_BROKEN` and is checked before this table is consulted.
MARAUTH_DURABILITY_TIER_BANDS = {
    { tier = MARAUTH_DURABILITY_TIER_PRISTINE, floor = 0.85 },
    { tier = MARAUTH_DURABILITY_TIER_USED,     floor = 0.55 },
    { tier = MARAUTH_DURABILITY_TIER_WORN,     floor = 0.25 },
    { tier = MARAUTH_DURABILITY_TIER_RUINED,   floor = 0 },
}

-- ---------------------------------------------------------------------------
-- Durability failure codes, returned as the second value from the `marauth.durability` mutators.
-- ---------------------------------------------------------------------------
MARAUTH_DURABILITY_FAIL_DISABLED    = "DISABLED"
MARAUTH_DURABILITY_FAIL_NO_SUCH_ROW = "NO_SUCH_ROW"
MARAUTH_DURABILITY_FAIL_NOT_TRACKED = "NOT_TRACKED"
MARAUTH_DURABILITY_FAIL_BAD_AMOUNT  = "BAD_AMOUNT"
MARAUTH_DURABILITY_FAIL_NO_COST     = "NO_COST"
MARAUTH_DURABILITY_FAIL_BROKEN      = "BROKEN"

-- ---------------------------------------------------------------------------
-- PAC3 parts. A part is a registered cosmetic attachment identified by a short string id; what travels to clients is the id set a player currently wears, never the geometry, because every client already holds the same registry. Whether PAC3 itself is installed only decides how a part is rendered, not whether it attaches.
-- ---------------------------------------------------------------------------
-- Broadcast SyncVar carrying `{ partID = true }` for every part a player wears. Broadcast rather than owner-only because everyone needs to see everyone's parts, and it rides the `entity.sync_all` push on join, which is what gives late joiners the parts of players already wearing them.
MARAUTH_PAC_SYNCVAR_PARTS = "pac.parts"

-- Source tags recorded against each attached part, server-side only. They exist so the inventory-driven recompute can rewrite everything it owns without disturbing a part some addon attached by hand.
MARAUTH_PAC_SOURCE_MANUAL = "manual"
MARAUTH_PAC_SOURCE_ITEM   = "item"

-- Prefix for the part id auto-generated from an item declaring an inline `ITEM.pacData`. Keeps generated ids in their own namespace so they can never collide with one a schema registered itself.
MARAUTH_PAC_ITEM_PREFIX = "item."

-- How often the client reconciles what is attached against what should be. A sweep rather than pure event-driven attachment because three things arrive out of order and none of them raise an event: the `entity.sync_all` bulk push on join, PAC3 finishing its own startup, and a player entity entering the client's world late.
MARAUTH_PAC_SWEEP_INTERVAL = 0.25

-- Last-resort aliases for a part's target name, mapped to the engine bones they fall back to in order of preference. Consulted only after the name has been tried as a bone and as an attachment point, because PAC3's vocabulary merges bones and attachments under one set of friendly names and the natural targets for worn things (`mouth`, `eyes`, `chest`) are often `$attachment` points rather than bones. So a model carrying a real `mouth` attachment uses it, and one carrying neither still gets somewhere sensible instead of nothing. A name that resolves to none of the three simply never attaches.
MARAUTH_PAC_BONES = {
    ["head"]           = { "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Head", "head" },

    -- A stock ValveBiped skeleton drives the face with flexes and carries no mouth bone, so on a model with no `mouth` attachment either this lands on the head bone. Offsets authored against a real mouth attachment do not transfer to that fallback: they are different origins.
    ["mouth"]          = { "ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Head", "head" },
    ["neck"]           = { "ValveBiped.Bip01_Neck1", "ValveBiped.Bip01_Head1" },
    ["chest"]          = { "ValveBiped.Bip01_Spine4", "ValveBiped.Bip01_Spine2" },
    ["spine"]          = { "ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1" },
    ["pelvis"]         = { "ValveBiped.Bip01_Pelvis" },
    ["right hand"]     = { "ValveBiped.Bip01_R_Hand" },
    ["left hand"]      = { "ValveBiped.Bip01_L_Hand" },
    ["right forearm"]  = { "ValveBiped.Bip01_R_Forearm" },
    ["left forearm"]   = { "ValveBiped.Bip01_L_Forearm" },
    ["right upperarm"] = { "ValveBiped.Bip01_R_UpperArm" },
    ["left upperarm"]  = { "ValveBiped.Bip01_L_UpperArm" },
    ["right thigh"]    = { "ValveBiped.Bip01_R_Thigh" },
    ["left thigh"]     = { "ValveBiped.Bip01_L_Thigh" },
    ["right foot"]     = { "ValveBiped.Bip01_R_Foot" },
    ["left foot"]      = { "ValveBiped.Bip01_L_Foot" },
}

-- Attach / detach failure codes.
MARAUTH_PAC_FAIL_INVALID_PLAYER = "INVALID_PLAYER"
MARAUTH_PAC_FAIL_UNKNOWN_PART   = "UNKNOWN_PART"
MARAUTH_PAC_FAIL_DISABLED       = "DISABLED"
MARAUTH_PAC_FAIL_NOT_ATTACHED   = "NOT_ATTACHED"

-- ---------------------------------------------------------------------------
-- SyncVar dispatch types. Mirrors `marauth.sync.enums.TYPE.*` so call sites can use named constants instead of dotted lookups.
-- ---------------------------------------------------------------------------
MARAUTH_SYNC_TYPE_ALL             = 1
MARAUTH_SYNC_TYPE_PAS             = 2
MARAUTH_SYNC_TYPE_PVS             = 3
MARAUTH_SYNC_TYPE_RECIPIENTS      = 4
MARAUTH_SYNC_TYPE_RECIPIENTS_OMIT = 5

-- ---------------------------------------------------------------------------
-- Item-Use cancel reasons. Strings are network-stable; the constants give call sites a grep-able handle.
-- ---------------------------------------------------------------------------
MARAUTH_USE_CANCEL_REASON_CANCEL       = "cancel"
MARAUTH_USE_CANCEL_REASON_MOVED        = "moved"
MARAUTH_USE_CANCEL_REASON_DAMAGED      = "damaged"
MARAUTH_USE_CANCEL_REASON_DIED         = "died"
MARAUTH_USE_CANCEL_REASON_PREEMPTED    = "preempted"
MARAUTH_USE_CANCEL_REASON_ITEM_GONE    = "item_gone"
MARAUTH_USE_CANCEL_REASON_COMPLETE     = "complete"
MARAUTH_USE_CANCEL_REASON_NO_INVENTORY = "no_inventory"
MARAUTH_USE_CANCEL_REASON_NOT_USEABLE  = "not_useable"

-- ---------------------------------------------------------------------------
-- Inventory action-result codes returned to clients via `inventory.actionResult`.
-- ---------------------------------------------------------------------------
MARAUTH_INVENTORY_FAIL_NO_INVENTORY     = "NO_INVENTORY"
MARAUTH_INVENTORY_FAIL_MOVE_BLOCKED     = "MOVE_BLOCKED"
MARAUTH_INVENTORY_FAIL_DROP_INVALID     = "DROP_INVALID"
MARAUTH_INVENTORY_FAIL_DROP_BOUND       = "DROP_BOUND"
MARAUTH_INVENTORY_FAIL_DROP_UNAVAILABLE = "DROP_UNAVAILABLE"
MARAUTH_INVENTORY_FAIL_DROP_FAILED      = "DROP_FAILED"
MARAUTH_INVENTORY_FAIL_EQUIP_BLOCKED    = "EQUIP_BLOCKED"
MARAUTH_INVENTORY_FAIL_UNEQUIP_BLOCKED  = "UNEQUIP_BLOCKED"
MARAUTH_INVENTORY_FAIL_WEAR_BLOCKED     = "WEAR_BLOCKED"
MARAUTH_INVENTORY_FAIL_UNWEAR_BLOCKED   = "UNWEAR_BLOCKED"
MARAUTH_INVENTORY_FAIL_USE_UNAVAILABLE  = "USE_UNAVAILABLE"
MARAUTH_INVENTORY_FAIL_USE_FAILED       = "USE_FAILED"
MARAUTH_INVENTORY_FAIL_ITEM_BROKEN      = "ITEM_BROKEN"
