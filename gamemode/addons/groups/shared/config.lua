--- Tunables and registries for the group system. Schemas may override any of these after the addon loads (they are plain globals / tables) to retune cost, sizing, alignments, or emblems without editing this file.
---@realm shared

-- ---------------------------------------------------------------------------
-- Tunables
-- ---------------------------------------------------------------------------

-- Currency cost (default currency type) charged to the founder when a group is created.
MARAUTH_CONFIG_GROUP_CREATION_COST = 0

-- Most groups one character may lead at the same time. Founding another is refused past it. 0 disables the limit.
MARAUTH_CONFIG_GROUP_MAX_LED = 3

--- Named presets offered alongside the custom group color mixer.
MARAUTH_CONFIG_GROUP_COLOR_PRESETS = {
    { name = "@groups.color.white", color = Color(235, 235, 235) },
    { name = "@groups.color.gray", color = Color(170, 170, 170) },
    { name = "@groups.color.charcoal", color = Color(65, 70, 80) },
    { name = "@groups.color.red", color = Color(200, 90, 80) },
    { name = "@groups.color.orange", color = Color(230, 140, 65) },
    { name = "@groups.color.gold", color = Color(220, 185, 80) },
    { name = "@groups.color.green", color = Color(100, 170, 105) },
    { name = "@groups.color.teal", color = Color(70, 170, 160) },
    { name = "@groups.color.blue", color = Color(90, 140, 220) },
    { name = "@groups.color.purple", color = Color(155, 115, 205) },
    { name = "@groups.color.pink", color = Color(210, 125, 170) },
    { name = "@groups.color.brown", color = Color(150, 115, 85) },
}

-- Length bounds for a group name. Server clamps / rejects outside this range.
MARAUTH_CONFIG_GROUP_NAME_MIN = 3
MARAUTH_CONFIG_GROUP_NAME_MAX = 32

-- Character name filter lists (`marauth.character:RegisterNameFilter`) that a group name is also checked against when a group is founded or renamed. Only the offensive list by default: the canon list is about who a character is, and a group named after one is not the same problem.
MARAUTH_CONFIG_GROUP_NAME_FILTERS = { "offensive" }

-- Length bound for a broadcast announcement.
MARAUTH_CONFIG_GROUP_ANNOUNCE_MAX = MARAUTH_CONFIG_GROUP_ANNOUNCE_MAX or 200

-- Number of announcements retained per group (oldest dropped past this).
MARAUTH_CONFIG_GROUP_ANNOUNCE_HISTORY = 10

-- Hard cap on members per group. 0 disables the cap.
MARAUTH_CONFIG_GROUP_MAX_MEMBERS = 32

-- Seconds a pending invite stays open before it lapses. Invites are RAM-only regardless: they also die when the invited player disconnects or the server restarts. 0 disables the timer.
MARAUTH_CONFIG_GROUP_INVITE_EXPIRE = 300

-- Seconds a character must wait between sending any two invites, across every group they belong to. 0 disables it.
MARAUTH_CONFIG_GROUP_INVITE_COOLDOWN = 10

-- Seconds before a group may invite the same character again after its last invite to them, however that invite ended (declined, revoked, expired). Stops a decline from being answered with an instant re-invite. 0 disables it.
MARAUTH_CONFIG_GROUP_REINVITE_COOLDOWN = 120

-- Maximum number of custom ranks a group may define (excluding the implicit leader).
MARAUTH_CONFIG_GROUP_MAX_RANKS = 8

-- Shared storage sizing. The grid is a fixed width; height starts at BASE and grows by one
-- row for every STORAGE_PER_MEMBER members, clamped to STORAGE_HEIGHT_MAX.
MARAUTH_CONFIG_GROUP_STORAGE_WIDTH      = 8
MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_BASE = 4
MARAUTH_CONFIG_GROUP_STORAGE_PER_MEMBER = 2
MARAUTH_CONFIG_GROUP_STORAGE_HEIGHT_MAX = 12

-- ---------------------------------------------------------------------------
-- Permissions
-- ---------------------------------------------------------------------------

-- Each permission is a stable string id stored on a rank. The leader bypasses all checks; every
-- other member is gated by the permission flags on their rank. SCREAMING_SNAKE_CASE globals so call
-- sites read declaratively (group:HasPermission(charID, MARAUTH_GROUP_PERM_KICK)).
MARAUTH_GROUP_PERM_INVITE     = "invite"
MARAUTH_GROUP_PERM_KICK       = "kick"
MARAUTH_GROUP_PERM_PROMOTE    = "promote"
MARAUTH_GROUP_PERM_EDIT_RANKS = "editRanks"
MARAUTH_GROUP_PERM_CUSTOMIZE  = "customize"
MARAUTH_GROUP_PERM_ANNOUNCE   = "announce"
MARAUTH_GROUP_PERM_STORAGE    = "storage"

-- Ordered catalog used to validate incoming permission keys and to render permission toggles in the
-- rank editor. Order here is display order.
MARAUTH_GROUP_PERMISSIONS = {
    { id = MARAUTH_GROUP_PERM_INVITE,     name = "@groups.permission.invite.name",    description = "@groups.permission.invite.description" },
    { id = MARAUTH_GROUP_PERM_KICK,       name = "@groups.permission.kick.name",      description = "@groups.permission.kick.description" },
    { id = MARAUTH_GROUP_PERM_PROMOTE,    name = "@groups.permission.promote.name",      description = "@groups.permission.promote.description" },
    { id = MARAUTH_GROUP_PERM_EDIT_RANKS, name = "@groups.permission.editranks.name",        description = "@groups.permission.editranks.description" },
    { id = MARAUTH_GROUP_PERM_CUSTOMIZE,  name = "@groups.permission.customize.name",   description = "@groups.permission.customize.description" },
    { id = MARAUTH_GROUP_PERM_ANNOUNCE,   name = "@groups.permission.announce.name",  description = "@groups.permission.announce.description" },
    { id = MARAUTH_GROUP_PERM_STORAGE,    name = "@groups.permission.storage.name",       description = "@groups.permission.storage.description" },
}

-- Fast membership set for validating an incoming permission id without a linear scan.
MARAUTH_GROUP_PERMISSION_SET = {}
for i = 1, #MARAUTH_GROUP_PERMISSIONS do
    MARAUTH_GROUP_PERMISSION_SET[MARAUTH_GROUP_PERMISSIONS[i].id] = true
end

-- ---------------------------------------------------------------------------
-- Alignments
-- ---------------------------------------------------------------------------

-- A group declares an alignment toward one side of the server's conflict. The framework has no
-- native "sides", so this is a config-defined list; schemas replace it wholesale to match their own
-- conflict. Each entry is { id, name, color, description? }. The default ships a generic two-sided
-- split so the system is usable out of the box.
MARAUTH_CONFIG_GROUP_ALIGNMENTS = {
    {
        id = "order",
        name = "@groups.alignment.order.name",
        material = "marauth/icons/groups/shield.png",
        color = Color(90, 140, 220),
        description = "@groups.alignment.order.description",
    },
    {
        id = "outlaw",
        name = "@groups.alignment.outlaw.name",
        material = "marauth/icons/groups/fist.png",
        color = Color(200, 90, 80),
        description = "@groups.alignment.outlaw.description",
    },
    {
        id = "neutral",
        name = "@groups.alignment.neutral.name",
        material = "marauth/icons/groups/peace-dove.png",
        color = Color(170, 170, 170),
        description = "@groups.alignment.neutral.description",
    },
}

-- ---------------------------------------------------------------------------
-- Emblems
-- ---------------------------------------------------------------------------

-- Curated emblem registry. A group stores an emblem id; the material is resolved here so a client
-- can never inject an arbitrary path and the asset is guaranteed mounted. Schemas append their own
-- emblems by adding entries. The `id` is the stable value persisted in the DB: rename a label freely,
-- but don't change an id once groups exist. Materials are given as paths (game-icons.net, CC BY 3.0)
-- and resolved to an IMaterial on first draw by `marauth.groups:Material`, so opening the picker pays
-- for the emblems it shows instead of every client decoding all of them during boot. Order here is the
-- order the emblem grid renders in, so keep entries inside their thematic block.
MARAUTH_CONFIG_GROUP_EMBLEMS = {
    -- Heraldry / shields
    { id = "shield",          name = "@groups.emblem.shield",           material = "marauth/icons/groups/shield.png" },
    { id = "black_hand",      name = "@groups.emblem.black_hand",       material = "marauth/icons/groups/black-hand-shield.png" },
    { id = "cross_shield",    name = "@groups.emblem.cross_shield",  material = "marauth/icons/groups/cross-shield.png" },
    { id = "templar_shield",  name = "@groups.emblem.templar_shield",   material = "marauth/icons/groups/templar-shield.png" },
    { id = "viking_shield",   name = "@groups.emblem.viking_shield",    material = "marauth/icons/groups/viking-shield.png" },
    { id = "dragon_shield",   name = "@groups.emblem.dragon_shield",    material = "marauth/icons/groups/dragon-shield.png" },
    { id = "trident_shield",  name = "@groups.emblem.trident_shield",   material = "marauth/icons/groups/trident-shield.png" },
    { id = "knight_banner",   name = "@groups.emblem.knight_banner",  material = "marauth/icons/groups/knight-banner.png" },
    { id = "tattered_banner", name = "@groups.emblem.tattered_banner",  material = "marauth/icons/groups/tattered-banner.png" },
    { id = "black_flag",      name = "@groups.emblem.black_flag",       material = "marauth/icons/groups/black-flag.png" },
    { id = "pirate_flag",     name = "@groups.emblem.pirate_flag",      material = "marauth/icons/groups/pirate-flag.png" },

    -- Faith / crusade
    { id = "jerusalem_cross", name = "@groups.emblem.jerusalem_cross",  material = "marauth/icons/groups/jerusalem-cross.png" },
    { id = "gothic_cross",    name = "@groups.emblem.gothic_cross",     material = "marauth/icons/groups/gothic-cross.png" },
    { id = "camargue_cross",  name = "@groups.emblem.camargue_cross",   material = "marauth/icons/groups/camargue-cross.png" },
    { id = "iron_cross",      name = "@groups.emblem.iron_cross",       material = "marauth/icons/groups/iron-cross.png" },
    { id = "templar_eye",     name = "@groups.emblem.templar_eye",      material = "marauth/icons/groups/templar-eye.png" },
    { id = "templar_heart",   name = "@groups.emblem.templar_heart",    material = "marauth/icons/groups/templar-heart.png" },
    { id = "holy_symbol",     name = "@groups.emblem.holy_symbol",      material = "marauth/icons/groups/holy-symbol.png" },
    { id = "holy_grail",      name = "@groups.emblem.holy_grail",       material = "marauth/icons/groups/holy-grail.png" },
    { id = "crown_of_thorns", name = "@groups.emblem.crown_of_thorns",  material = "marauth/icons/groups/crown-of-thorns.png" },
    { id = "angel_wings",     name = "@groups.emblem.angel_wings",      material = "marauth/icons/groups/angel-wings.png" },
    { id = "prayer",          name = "@groups.emblem.prayer",           material = "marauth/icons/groups/prayer.png" },

    -- Cards / fortune
    { id = "ace_spades",      name = "@groups.emblem.ace_spades",    material = "marauth/icons/groups/card-ace-spades.png" },
    { id = "ace_hearts",      name = "@groups.emblem.ace_hearts",    material = "marauth/icons/groups/card-ace-hearts.png" },
    { id = "ace_clubs",       name = "@groups.emblem.ace_clubs",     material = "marauth/icons/groups/card-ace-clubs.png" },
    { id = "ace_diamonds",    name = "@groups.emblem.ace_diamonds",  material = "marauth/icons/groups/card-ace-diamonds.png" },
    { id = "joker",           name = "@groups.emblem.joker",            material = "marauth/icons/groups/card-joker.png" },
    { id = "spades",          name = "@groups.emblem.spades",           material = "marauth/icons/groups/spades.png" },
    { id = "clubs",           name = "@groups.emblem.clubs",            material = "marauth/icons/groups/clubs.png" },
    { id = "hearts",          name = "@groups.emblem.hearts",           material = "marauth/icons/groups/hearts.png" },
    { id = "diamonds",        name = "@groups.emblem.diamonds",         material = "marauth/icons/groups/diamonds.png" },
    { id = "suits",           name = "@groups.emblem.suits",       material = "marauth/icons/groups/suits.png" },
    { id = "poker_hand",      name = "@groups.emblem.poker_hand",       material = "marauth/icons/groups/poker-hand.png" },
    { id = "spade_skull",     name = "@groups.emblem.spade_skull",      material = "marauth/icons/groups/spade-skull.png" },
    { id = "clover",          name = "@groups.emblem.clover", material = "marauth/icons/groups/clover.png" },
    { id = "horseshoe",       name = "@groups.emblem.horseshoe",        material = "marauth/icons/groups/horseshoe.png" },
    { id = "dice",            name = "@groups.emblem.dice",             material = "marauth/icons/groups/perspective-dice-six-faces-six.png" },
    { id = "coins",           name = "@groups.emblem.coins",            material = "marauth/icons/groups/coins.png" },

    -- Blades
    { id = "crossed_swords",  name = "@groups.emblem.crossed_swords",   material = "marauth/icons/groups/crossed-swords.png" },
    { id = "crossed_sabres",  name = "@groups.emblem.crossed_sabres",   material = "marauth/icons/groups/crossed-sabres.png" },
    { id = "swords_emblem",   name = "@groups.emblem.swords_emblem",    material = "marauth/icons/groups/swords-emblem.png" },
    { id = "swords_power",    name = "@groups.emblem.swords_power",   material = "marauth/icons/groups/swords-power.png" },
    { id = "dervish_swords",  name = "@groups.emblem.dervish_swords",   material = "marauth/icons/groups/dervish-swords.png" },
    { id = "sword_clash",     name = "@groups.emblem.sword_clash",      material = "marauth/icons/groups/sword-clash.png" },
    { id = "stone_swords",    name = "@groups.emblem.stone_swords",  material = "marauth/icons/groups/sverd-i-fjell.png" },
    { id = "master_of_arms",  name = "@groups.emblem.master_of_arms",   material = "marauth/icons/groups/master-of-arms.png" },
    { id = "daggers",         name = "@groups.emblem.daggers",          material = "marauth/icons/groups/daggers.png" },
    { id = "dagger_rose",     name = "@groups.emblem.dagger_rose",    material = "marauth/icons/groups/dagger-rose.png" },
    { id = "axe_sword",       name = "@groups.emblem.axe_sword",      material = "marauth/icons/groups/axe-sword.png" },
    { id = "battle_axe",      name = "@groups.emblem.battle_axe",       material = "marauth/icons/groups/battle-axe.png" },
    { id = "crossed_axes",    name = "@groups.emblem.crossed_axes",     material = "marauth/icons/groups/crossed-axes.png" },
    { id = "trident",         name = "@groups.emblem.trident",          material = "marauth/icons/groups/trident.png" },
    { id = "shuriken",        name = "@groups.emblem.shuriken",         material = "marauth/icons/groups/shuriken.png" },
    { id = "bowman",          name = "@groups.emblem.bowman",           material = "marauth/icons/groups/bowman.png" },
    { id = "crossed_pistols", name = "@groups.emblem.crossed_pistols",  material = "marauth/icons/groups/crossed-pistols.png" },
    { id = "warhammer",       name = "@groups.emblem.warhammer",        material = "marauth/icons/groups/warhammer.png" },
    { id = "thor_hammer",     name = "@groups.emblem.thor_hammer",   material = "marauth/icons/groups/thor-hammer.png" },
    { id = "anvil",           name = "@groups.emblem.anvil",            material = "marauth/icons/groups/anvil.png" },

    -- Fists / hands
    { id = "fist",            name = "@groups.emblem.fist",             material = "marauth/icons/groups/fist.png" },
    { id = "mailed_fist",     name = "@groups.emblem.mailed_fist",      material = "marauth/icons/groups/mailed-fist.png" },
    { id = "gauntlet",        name = "@groups.emblem.gauntlet",         material = "marauth/icons/groups/gauntlet.png" },

    -- Helms / masks
    { id = "spartan",         name = "@groups.emblem.spartan",          material = "marauth/icons/groups/spartan-helmet.png" },
    { id = "crested_helmet",  name = "@groups.emblem.crested_helmet",     material = "marauth/icons/groups/crested-helmet.png" },
    { id = "centurion_helmet", name = "@groups.emblem.centurion_helmet",  material = "marauth/icons/groups/centurion-helmet.png" },
    { id = "viking_helmet",   name = "@groups.emblem.viking_helmet",      material = "marauth/icons/groups/viking-helmet.png" },
    { id = "samurai_helmet",  name = "@groups.emblem.samurai_helmet",     material = "marauth/icons/groups/samurai-helmet.png" },
    { id = "warlord_helmet",  name = "@groups.emblem.warlord_helmet",     material = "marauth/icons/groups/warlord-helmet.png" },
    { id = "viking_head",     name = "@groups.emblem.viking_head",           material = "marauth/icons/groups/viking-head.png" },
    { id = "gas_mask",        name = "@groups.emblem.gas_mask",         material = "marauth/icons/groups/gas-mask.png" },

    -- Skulls / crowns
    { id = "skull",           name = "@groups.emblem.skull",    material = "marauth/icons/groups/skull-crossed-bones.png" },
    { id = "crowned_skull",   name = "@groups.emblem.crowned_skull",    material = "marauth/icons/groups/crowned-skull.png" },
    { id = "pirate_skull",    name = "@groups.emblem.pirate_skull",     material = "marauth/icons/groups/pirate-skull.png" },
    { id = "crown",           name = "@groups.emblem.crown",            material = "marauth/icons/groups/crown.png" },

    -- Beasts
    { id = "wolf",            name = "@groups.emblem.wolf",             material = "marauth/icons/groups/wolf-head.png" },
    { id = "werewolf",        name = "@groups.emblem.werewolf",         material = "marauth/icons/groups/werewolf.png" },
    { id = "fox",             name = "@groups.emblem.fox",              material = "marauth/icons/groups/fox-head.png" },
    { id = "lynx",            name = "@groups.emblem.lynx",             material = "marauth/icons/groups/lynx-head.png" },
    { id = "bear",            name = "@groups.emblem.bear",             material = "marauth/icons/groups/bear-head.png" },
    { id = "tiger",           name = "@groups.emblem.tiger",            material = "marauth/icons/groups/tiger-head.png" },
    { id = "lion",            name = "@groups.emblem.lion",             material = "marauth/icons/groups/lion.png" },
    { id = "gorilla",         name = "@groups.emblem.gorilla",          material = "marauth/icons/groups/gorilla.png" },
    { id = "elephant",        name = "@groups.emblem.elephant",         material = "marauth/icons/groups/elephant-head.png" },
    { id = "stag",            name = "@groups.emblem.stag",             material = "marauth/icons/groups/stag-head.png" },
    { id = "ram",             name = "@groups.emblem.ram",              material = "marauth/icons/groups/ram.png" },
    { id = "bull",            name = "@groups.emblem.bull",             material = "marauth/icons/groups/bull-horns.png" },
    { id = "boar_tusks",      name = "@groups.emblem.boar_tusks",             material = "marauth/icons/groups/boar-tusks.png" },
    { id = "horse_head",      name = "@groups.emblem.horse_head",            material = "marauth/icons/groups/horse-head.png" },
    { id = "minotaur",        name = "@groups.emblem.minotaur",         material = "marauth/icons/groups/minotaur.png" },
    { id = "griffin",         name = "@groups.emblem.griffin",          material = "marauth/icons/groups/griffin-symbol.png" },
    { id = "dragon_head",     name = "@groups.emblem.dragon_head",           material = "marauth/icons/groups/dragon-head.png" },
    { id = "hydra",           name = "@groups.emblem.hydra",            material = "marauth/icons/groups/hydra.png" },
    { id = "scorpion",        name = "@groups.emblem.scorpion",         material = "marauth/icons/groups/scorpion.png" },
    { id = "snake",           name = "@groups.emblem.snake",            material = "marauth/icons/groups/snake.png" },
    { id = "cobra",           name = "@groups.emblem.cobra",            material = "marauth/icons/groups/cobra.png" },
    { id = "ouroboros",       name = "@groups.emblem.ouroboros",        material = "marauth/icons/groups/ouroboros.png" },
    { id = "spider",          name = "@groups.emblem.spider",           material = "marauth/icons/groups/spider-alt.png" },
    { id = "scarab",          name = "@groups.emblem.scarab",           material = "marauth/icons/groups/scarab-beetle.png" },
    { id = "octopus",         name = "@groups.emblem.octopus",          material = "marauth/icons/groups/octopus.png" },
    { id = "kraken",          name = "@groups.emblem.kraken",           material = "marauth/icons/groups/kraken-tentacle.png" },
    { id = "shark_jaws",      name = "@groups.emblem.shark_jaws",       material = "marauth/icons/groups/shark-jaws.png" },
    { id = "crab",            name = "@groups.emblem.crab",             material = "marauth/icons/groups/crab.png" },
    { id = "turtle",          name = "@groups.emblem.turtle",           material = "marauth/icons/groups/turtle-shell.png" },
    { id = "chess_knight",    name = "@groups.emblem.chess_knight",           material = "marauth/icons/groups/chess-knight.png" },

    -- Birds
    { id = "eagle",           name = "@groups.emblem.eagle",     material = "marauth/icons/groups/eagle-emblem.png" },
    { id = "eagle_head",      name = "@groups.emblem.eagle_head",       material = "marauth/icons/groups/eagle-head.png" },
    { id = "condor",          name = "@groups.emblem.condor",           material = "marauth/icons/groups/condor-emblem.png" },
    { id = "falcon",          name = "@groups.emblem.falcon",           material = "marauth/icons/groups/falcon-moon.png" },
    { id = "hawk",            name = "@groups.emblem.hawk",             material = "marauth/icons/groups/hawk-emblem.png" },
    { id = "raven",           name = "@groups.emblem.raven",            material = "marauth/icons/groups/raven.png" },
    { id = "vulture",         name = "@groups.emblem.vulture",          material = "marauth/icons/groups/vulture.png" },
    { id = "owl",             name = "@groups.emblem.owl",              material = "marauth/icons/groups/owl.png" },
    { id = "swan",            name = "@groups.emblem.swan",             material = "marauth/icons/groups/swan.png" },
    { id = "batwing",         name = "@groups.emblem.batwing",          material = "marauth/icons/groups/batwing-emblem.png" },
    { id = "steelwing",       name = "@groups.emblem.steelwing",        material = "marauth/icons/groups/steelwing-emblem.png" },
    { id = "dove",            name = "@groups.emblem.dove",             material = "marauth/icons/groups/peace-dove.png" },

    -- Occult / symbols
    { id = "pentacle",        name = "@groups.emblem.pentacle",         material = "marauth/icons/groups/pentacle.png" },
    { id = "pentagram_rose",  name = "@groups.emblem.pentagram_rose",   material = "marauth/icons/groups/pentagram-rose.png" },
    { id = "all_seeing_eye",  name = "@groups.emblem.all_seeing_eye",   material = "marauth/icons/groups/all-seeing-eye.png" },
    { id = "warlock_eye",     name = "@groups.emblem.warlock_eye",      material = "marauth/icons/groups/warlock-eye.png" },
    { id = "triple_needle",   name = "@groups.emblem.triple_needle",    material = "marauth/icons/groups/triple-needle.png" },
    { id = "triforce",        name = "@groups.emblem.triforce",         material = "marauth/icons/groups/triforce.png" },
    { id = "freemasonry",     name = "@groups.emblem.freemasonry",      material = "marauth/icons/groups/freemasonry.png" },
    { id = "anarchy",         name = "@groups.emblem.anarchy",          material = "marauth/icons/groups/anarchy.png" },
    { id = "lambda",          name = "@groups.emblem.lambda",           material = "marauth/icons/groups/lambda.png" },
    { id = "biohazard",       name = "@groups.emblem.biohazard",        material = "marauth/icons/groups/biohazard.png" },
    { id = "radioactive",     name = "@groups.emblem.radioactive",      material = "marauth/icons/groups/radioactive.png" },
    { id = "sun",             name = "@groups.emblem.sun",     material = "marauth/icons/groups/heraldic-sun.png" },
    { id = "moon",            name = "@groups.emblem.moon",    material = "marauth/icons/groups/moon.png" },
    { id = "star",            name = "@groups.emblem.star", material = "marauth/icons/groups/seven-pointed-star.png" },
    { id = "flame",           name = "@groups.emblem.flame",            material = "marauth/icons/groups/flame.png" },

    -- Marks / relics
    { id = "anchor",          name = "@groups.emblem.anchor",           material = "marauth/icons/groups/anchor.png" },
    { id = "compass",         name = "@groups.emblem.compass",          material = "marauth/icons/groups/compass.png" },
    { id = "hourglass",       name = "@groups.emblem.hourglass",        material = "marauth/icons/groups/hourglass.png" },
    { id = "three_keys",      name = "@groups.emblem.three_keys",       material = "marauth/icons/groups/three-keys.png" },
    { id = "breaking_chain",  name = "@groups.emblem.breaking_chain",     material = "marauth/icons/groups/breaking-chain.png" },
    { id = "crossed_chains",  name = "@groups.emblem.crossed_chains",   material = "marauth/icons/groups/crossed-chains.png" },
    { id = "open_book",       name = "@groups.emblem.open_book",        material = "marauth/icons/groups/open-book.png" },
    { id = "scroll",          name = "@groups.emblem.scroll",           material = "marauth/icons/groups/scroll-unfurled.png" },
    { id = "rose",            name = "@groups.emblem.rose",             material = "marauth/icons/groups/rose.png" },
    { id = "oak",             name = "@groups.emblem.oak",              material = "marauth/icons/groups/oak.png" },
    { id = "pine",            name = "@groups.emblem.pine",             material = "marauth/icons/groups/pine-tree.png" },

    -- Collective
    { id = "crew",            name = "@groups.emblem.crew",             material = "marauth/icons/groups/three-friends.png" },
}
