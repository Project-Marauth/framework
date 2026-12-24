marauth.addon:Require("stances")

--- Framework action catalogue for the HL2 citizen, Civil Protection and Overwatch models. Each action lists the sequences that play it, so a model missing one simply does not show it, and a slice with nothing for a model drops off that model's wheel. Coverage was read from the stock model files: male citizens carry the full `g_*` gesture set, female citizens about a dozen gestures of their own, stock Civil Protection none (some server police models merge the citizen set in), and Overwatch none, so its signals are full-body emotes.
---@realm shared

local WHEEL = marauth.actionwheel
local GESTURE = MARAUTH_ACTIONWHEEL_KIND_GESTURE
local EMOTE = MARAUTH_ACTIONWHEEL_KIND_EMOTE
local CITIZENS = { citizen_male = true, citizen_female = true }
local COMBINE = { metrocop = true, overwatch = true, combine_heavy = true }
local TRANSHUMANS = { overwatch = true, combine_heavy = true }

WHEEL:RegisterSegment("greet", { name = "@actionwheel.segment.greet" })
WHEEL:Register("greet", "wave", { name = "@actionwheel.item.greet.wave", kind = GESTURE, sequences = "g_wave" })
WHEEL:Register("greet", "salute", { name = "@actionwheel.item.greet.salute", kind = GESTURE, sequences = "g_salute" })
WHEEL:Register("greet", "thumbsup", { name = "@actionwheel.item.greet.thumbsup", kind = GESTURE, sequences = "g_thumbsup" })
WHEEL:Register("greet", "nod", { name = "@actionwheel.item.greet.nod", kind = GESTURE, sequences = "hg_nod_yes" })
WHEEL:Register("greet", "beckon", { name = "@actionwheel.item.greet.beckon", kind = GESTURE, sequences = "g_preRaid_Beckon" })
WHEEL:Register("greet", "overhere", { name = "@actionwheel.item.greet.overhere", kind = GESTURE, sequences = { "g_OverHere_Left", "g_display_left" } })
WHEEL:Register("greet", "present", { name = "@actionwheel.item.greet.present", kind = GESTURE, sequences = { "g_present", "give" } })
WHEEL:Register("greet", "clap", { name = "@actionwheel.item.greet.clap", kind = GESTURE, sequences = "g_clap" })
WHEEL:Register("greet", "fistpump", { name = "@actionwheel.item.greet.fistpump", kind = GESTURE, sequences = "g_rarmpump" })

WHEEL:RegisterSegment("point", { name = "@actionwheel.segment.point" })
WHEEL:Register("point", "point", { name = "@actionwheel.item.point.point", kind = GESTURE, sequences = { "g_point", "g_display_left" } })
WHEEL:Register("point", "pointleft", { name = "@actionwheel.item.point.pointleft", kind = GESTURE, sequences = "g_pointleft_l" })
WHEEL:Register("point", "pointright", { name = "@actionwheel.item.point.pointright", kind = GESTURE, sequences = "g_pointright_l" })
WHEEL:Register("point", "pointaround", { name = "@actionwheel.item.point.pointaround", kind = GESTURE, sequences = "g_point_swing" })
WHEEL:Register("point", "lookatthis", { name = "@actionwheel.item.point.lookatthis", kind = GESTURE, sequences = "G_lookatthis" })
WHEEL:Register("point", "frustratedpoint", { name = "@actionwheel.item.point.frustratedpoint", kind = GESTURE, sequences = "g_frustrated_point" })
WHEEL:Register("point", "scanid", { name = "@actionwheel.item.point.scanid", kind = GESTURE, sequences = "g_scan_ID" })
WHEEL:Register("point", "checkwatch", { name = "@actionwheel.item.point.checkwatch", kind = GESTURE, sequences = "g_BreakRoom_WatchClock" })

WHEEL:RegisterSegment("talk", { name = "@actionwheel.segment.talk" })
WHEEL:Register("talk", "shrug", { name = "@actionwheel.item.talk.shrug", kind = GESTURE, sequences = "G_shrug" })
WHEEL:Register("talk", "what", { name = "@actionwheel.item.talk.what", kind = GESTURE, sequences = "G_what" })
WHEEL:Register("talk", "headshake", { name = "@actionwheel.item.talk.headshake", kind = GESTURE, sequences = "hg_headshake" })
WHEEL:Register("talk", "noway", { name = "@actionwheel.item.talk.noway", kind = GESTURE, sequences = "G_noway_small" })
WHEEL:Register("talk", "nowaybig", { name = "@actionwheel.item.talk.nowaybig", kind = GESTURE, sequences = "G_noway_big" })
WHEEL:Register("talk", "explain", { name = "@actionwheel.item.talk.explain", kind = GESTURE, sequences = { "G_righthandroll", "b_accent_fwd" } })
WHEEL:Register("talk", "plead", { name = "@actionwheel.item.talk.plead", kind = GESTURE, sequences = { "g_plead_01", "holdhands" } })
WHEEL:Register("talk", "urgent", { name = "@actionwheel.item.talk.urgent", kind = GESTURE, sequences = { "G_medurgent_mid", "urgenthandsweep" } })
WHEEL:Register("talk", "calmdown", { name = "@actionwheel.item.talk.calmdown", kind = GESTURE, sequences = { "g_Lhandease", "broadsweepdown" } })
WHEEL:Register("talk", "openhand", { name = "@actionwheel.item.talk.openhand", kind = GESTURE, sequences = { "g_palm_up_l", "g_right_openhand" } })
WHEEL:Register("talk", "openarms", { name = "@actionwheel.item.talk.openarms", kind = GESTURE, sequences = { "g_openarms", "g_left_openhand" } })
WHEEL:Register("talk", "brushoff", { name = "@actionwheel.item.talk.brushoff", kind = GESTURE, sequences = "g_righthand_flick" })
WHEEL:Register("talk", "punctuate", { name = "@actionwheel.item.talk.punctuate", kind = GESTURE, sequences = { "G_puncuate", "b_accent_back" } })

WHEEL:RegisterSegment("react", { name = "@actionwheel.segment.react" })
WHEEL:Register("react", "fistshake", { name = "@actionwheel.item.react.fistshake", kind = GESTURE, sequences = "g_fistshake" })
WHEEL:Register("react", "armsup", { name = "@actionwheel.item.react.armsup", kind = GESTURE, sequences = "g_armsup" })
WHEEL:Register("react", "armsout", { name = "@actionwheel.item.react.armsout", kind = GESTURE, sequences = { "g_armsout", "g_armsout_high" } })
WHEEL:Register("react", "stop", { name = "@actionwheel.item.react.stop", kind = GESTURE, sequences = { "g_palm_out_r", "g_palm_out_l" } })
WHEEL:Register("react", "holdon", { name = "@actionwheel.item.react.holdon", kind = GESTURE, sequences = "g_palm_out_high_l" })
WHEEL:Register("react", "stayback", { name = "@actionwheel.item.react.stayback", kind = GESTURE, sequences = "g_antman_stayback" })
WHEEL:Register("react", "dontmove", { name = "@actionwheel.item.react.dontmove", kind = GESTURE, sequences = "g_antman_dontmove" })
WHEEL:Register("react", "startle", { name = "@actionwheel.item.react.startle", kind = GESTURE, sequences = "Fear_Reaction_gesture" })
WHEEL:Register("react", "handtochest", { name = "@actionwheel.item.react.handtochest", kind = GESTURE, sequences = { "g_chestup", "g_Clutch_Chainlink_HandtoChest" } })
WHEEL:Register("react", "clench", { name = "@actionwheel.item.react.clench", kind = GESTURE, sequences = { "g_fist", "g_arrest_clench" } })
WHEEL:Register("react", "headup", { name = "@actionwheel.item.react.headup", kind = GESTURE, sequences = { "g_head_back", "g_arlene_postidle_headup" } })
WHEEL:Register("react", "crossarms", { name = "@actionwheel.item.react.crossarms", kind = GESTURE, sequences = "g_Pacer_ArmsCrossed" })

WHEEL:RegisterSegment("emote", { name = "@actionwheel.segment.emote" })
WHEEL:Register("emote", "cheer", { name = "@actionwheel.item.emote.cheer", kind = EMOTE, sequences = "cheer1" })
WHEEL:Register("emote", "celebrate", { name = "@actionwheel.item.emote.celebrate", kind = EMOTE, sequences = "cheer2" })
WHEEL:Register("emote", "wavearm", { name = "@actionwheel.item.emote.wavearm", kind = EMOTE, sequences = "wave" })
WHEEL:Register("emote", "waveclose", { name = "@actionwheel.item.emote.waveclose", kind = EMOTE, sequences = "Wave_close" })
WHEEL:Register("emote", "lookatsky", { name = "@actionwheel.item.emote.lookatsky", kind = EMOTE, sequences = "Scan_Skies_Respond" })
WHEEL:Register("emote", "curious", { name = "@actionwheel.item.emote.curious", kind = EMOTE, sequences = "arrestcurious" })
WHEEL:Register("emote", "luggageshrug", { name = "@actionwheel.item.emote.luggageshrug", kind = EMOTE, sequences = "luggageshrug" })
WHEEL:Register("emote", "readmap", { name = "@actionwheel.item.emote.readmap", kind = EMOTE, sequences = "mapcircle" })
WHEEL:Register("emote", "heal", { name = "@actionwheel.item.emote.heal", kind = EMOTE, sequences = { "Heal", "base_cit_medic_anim" } })
WHEEL:Register("emote", "throw", { name = "@actionwheel.item.emote.throw", kind = EMOTE, sequences = "ThrowItem" })
WHEEL:Register("emote", "pickup", { name = "@actionwheel.item.emote.pickup", kind = EMOTE, sequences = "pickup" })
WHEEL:Register("emote", "checkon", { name = "@actionwheel.item.emote.checkon", kind = EMOTE, sequences = "checkmale" })
WHEEL:Register("emote", "startled", { name = "@actionwheel.item.emote.startled", kind = EMOTE, sequences = { "Startle_behind", "photo_react_startle" } })
WHEEL:Register("emote", "cower", { name = "@actionwheel.item.emote.cower", kind = EMOTE, sequences = "cower" })
WHEEL:Register("emote", "flinch", { name = "@actionwheel.item.emote.flinch", kind = EMOTE, sequences = "Fear_Reaction" })
WHEEL:Register("emote", "shieldeyes", { name = "@actionwheel.item.emote.shieldeyes", kind = EMOTE, sequences = "photo_react_blind" })

WHEEL:RegisterSegment("idle", { name = "@actionwheel.segment.idle" })
WHEEL:Register("idle", "armscrossed", { name = "@actionwheel.item.idle.armscrossed", kind = EMOTE, bLoop = true, sequences = "d1_t02_Playground_Cit1_Arms_Crossed" })
WHEEL:Register("idle", "pockets", { name = "@actionwheel.item.idle.pockets", kind = EMOTE, bLoop = true, sequences = "d1_t02_Playground_Cit2_Pockets" })
WHEEL:Register("idle", "queue", { name = "@actionwheel.item.idle.queue", kind = EMOTE, bLoop = true, sequences = { "LineIdle01", "LineIdle03" } })
WHEEL:Register("idle", "queuebored", { name = "@actionwheel.item.idle.queuebored", kind = EMOTE, bLoop = true, sequences = { "LineIdle04", "LineIdle02" } })
WHEEL:Register("idle", "lounge", { name = "@actionwheel.item.idle.lounge", kind = EMOTE, bLoop = true, sequences = "plazaidle1" })
WHEEL:Register("idle", "loiter", { name = "@actionwheel.item.idle.loiter", kind = EMOTE, bLoop = true, sequences = "plazaidle2" })
WHEEL:Register("idle", "restless", { name = "@actionwheel.item.idle.restless", kind = EMOTE, bLoop = true, sequences = "plazaidle4" })
WHEEL:Register("idle", "lookout", { name = "@actionwheel.item.idle.lookout", kind = EMOTE, bLoop = true, sequences = "lookoutidle" })
WHEEL:Register("idle", "rooftop", { name = "@actionwheel.item.idle.rooftop", kind = EMOTE, bLoop = true, sequences = "roofidle1" })
WHEEL:Register("idle", "alert", { name = "@actionwheel.item.idle.alert", kind = EMOTE, bLoop = true, sequences = "idle_alert_01" })
WHEEL:Register("idle", "angry", { name = "@actionwheel.item.idle.angry", kind = EMOTE, bLoop = true, sequences = "idle_angry" })
WHEEL:Register("idle", "subtle", { name = "@actionwheel.item.idle.subtle", kind = EMOTE, bLoop = true, sequences = "idle_subtle" })
WHEEL:Register("idle", "package", { name = "@actionwheel.item.idle.package", kind = EMOTE, bLoop = true, sequences = "idlepackage" })
WHEEL:Register("idle", "luggage", { name = "@actionwheel.item.idle.luggage", kind = EMOTE, bLoop = true, sequences = "luggageidle" })
WHEEL:Register("idle", "scared", { name = "@actionwheel.item.idle.scared", kind = EMOTE, bLoop = true, sequences = { "scaredidle", "Fear_Reaction_Idle" } })
WHEEL:Register("idle", "cowering", { name = "@actionwheel.item.idle.cowering", kind = EMOTE, bLoop = true, sequences = "cower_Idle" })
WHEEL:Register("idle", "hide", { name = "@actionwheel.item.idle.hide", kind = EMOTE, bLoop = true, sequences = "crouchidlehide" })

WHEEL:RegisterSegment("detained", { name = "@actionwheel.segment.detained" })
WHEEL:Register("detained", "surrender", { name = "@actionwheel.item.detained.surrender", kind = EMOTE, classes = CITIZENS, bLoop = true, sequences = "arrestidle" })
WHEEL:Register("detained", "againstwall", { name = "@actionwheel.item.detained.againstwall", kind = EMOTE, classes = CITIZENS, bLoop = true, sequences = "spreadwallidle" })
WHEEL:Register("detained", "handsready", { name = "@actionwheel.item.detained.handsready", kind = EMOTE, classes = CITIZENS, bLoop = true, sequences = "arrestpreidle" })

WHEEL:RegisterSegment("orders", { name = "@actionwheel.segment.orders" })
WHEEL:Register("orders", "cppoint", { name = "@actionwheel.item.orders.cppoint", kind = EMOTE, classes = COMBINE, sequences = "point" })
WHEEL:Register("orders", "halt", { name = "@actionwheel.item.orders.halt", kind = EMOTE, classes = COMBINE, sequences = { "plazahalt", "harassfront2" } })
WHEEL:Register("orders", "threaten", { name = "@actionwheel.item.orders.threaten", kind = EMOTE, classes = COMBINE, sequences = { "plazathreat1", "plazathreat2", "swing" } })
WHEEL:Register("orders", "shove", { name = "@actionwheel.item.orders.shove", kind = EMOTE, classes = COMBINE, sequences = "harassfront1" })
WHEEL:Register("orders", "pushback", { name = "@actionwheel.item.orders.pushback", kind = EMOTE, classes = COMBINE, sequences = { "pushplayer", "luggagepush" } })
WHEEL:Register("orders", "spreadwall", { name = "@actionwheel.item.orders.spreadwall", kind = EMOTE, classes = COMBINE, sequences = { "Spreadwall", "harassfront2" } })
WHEEL:Register("orders", "moveleft", { name = "@actionwheel.item.orders.moveleft", kind = EMOTE, classes = COMBINE, sequences = { "motionleft", "buttonleft" } })
WHEEL:Register("orders", "moveright", { name = "@actionwheel.item.orders.moveright", kind = EMOTE, classes = COMBINE, sequences = { "motionright", "buttonright" } })
WHEEL:Register("orders", "stopsomeone", { name = "@actionwheel.item.orders.stopsomeone", kind = EMOTE, classes = COMBINE, sequences = { "stopwoman", "harassfront1" } })
WHEEL:Register("orders", "punch", { name = "@actionwheel.item.orders.punch", kind = EMOTE, classes = COMBINE, sequences = { "arrestpunch", "swing" } })
WHEEL:Register("orders", "kickdoor", { name = "@actionwheel.item.orders.kickdoor", kind = EMOTE, classes = COMBINE, sequences = "adoorkick" })
WHEEL:Register("orders", "scanner", { name = "@actionwheel.item.orders.scanner", kind = EMOTE, classes = COMBINE, sequences = "forcescanner" })
WHEEL:Register("orders", "manhack", { name = "@actionwheel.item.orders.manhack", kind = EMOTE, classes = COMBINE, sequences = "deploy" })
WHEEL:Register("orders", "batonon", { name = "@actionwheel.item.orders.batonon", kind = EMOTE, classes = COMBINE, sequences = "activatebaton" })
WHEEL:Register("orders", "batonoff", { name = "@actionwheel.item.orders.batonoff", kind = EMOTE, classes = COMBINE, sequences = "deactivatebaton" })
WHEEL:Register("orders", "pressbutton", { name = "@actionwheel.item.orders.pressbutton", kind = EMOTE, classes = COMBINE, sequences = "buttonfront" })
WHEEL:Register("orders", "batonswing", { name = "@actionwheel.item.orders.batonswing", kind = EMOTE, classes = COMBINE, sequences = "swing" })
WHEEL:Register("orders", "drawpistol", { name = "@actionwheel.item.orders.drawpistol", kind = EMOTE, classes = COMBINE, sequences = "drawpistol" })
WHEEL:Register("orders", "throw", { name = "@actionwheel.item.orders.throw", kind = EMOTE, classes = COMBINE, sequences = "grenadethrow" })
WHEEL:Register("orders", "pickup", { name = "@actionwheel.item.orders.pickup", kind = EMOTE, classes = COMBINE, sequences = "pickup" })

WHEEL:RegisterSegment("signals", { name = "@actionwheel.segment.signals" })
WHEEL:Register("signals", "advance", { name = "@actionwheel.item.signals.advance", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_advance" })
WHEEL:Register("signals", "forward", { name = "@actionwheel.item.signals.forward", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_forward" })
WHEEL:Register("signals", "regroup", { name = "@actionwheel.item.signals.regroup", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_group" })
WHEEL:Register("signals", "signalhalt", { name = "@actionwheel.item.signals.signalhalt", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_halt" })
WHEEL:Register("signals", "flankleft", { name = "@actionwheel.item.signals.flankleft", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_left" })
WHEEL:Register("signals", "flankright", { name = "@actionwheel.item.signals.flankright", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_right" })
WHEEL:Register("signals", "takecover", { name = "@actionwheel.item.signals.takecover", kind = EMOTE, classes = TRANSHUMANS, sequences = "signal_takecover" })
WHEEL:Register("signals", "grenade", { name = "@actionwheel.item.signals.grenade", kind = EMOTE, classes = TRANSHUMANS, sequences = "grenThrow" })
WHEEL:Register("signals", "buttstroke", { name = "@actionwheel.item.signals.buttstroke", kind = EMOTE, classes = TRANSHUMANS, sequences = "melee_gunhit" })

WHEEL:RegisterSegment("post", { name = "@actionwheel.segment.post" })
WHEEL:Register("post", "baton", { name = "@actionwheel.item.post.baton", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "Idle_Baton" })
WHEEL:Register("post", "batonangry", { name = "@actionwheel.item.post.batonangry", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "batonangryidle1" })
WHEEL:Register("post", "leanback", { name = "@actionwheel.item.post.leanback", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "busyidle1" })
WHEEL:Register("post", "standwatch", { name = "@actionwheel.item.post.standwatch", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "busyidle2" })
WHEEL:Register("post", "plazalean", { name = "@actionwheel.item.post.plazalean", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "plazalean" })
WHEEL:Register("post", "harass", { name = "@actionwheel.item.post.harass", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "harrassidle" })
WHEEL:Register("post", "harassalert", { name = "@actionwheel.item.post.harassalert", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "harrassalert" })
WHEEL:Register("post", "doorguard", { name = "@actionwheel.item.post.doorguard", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "dooridle" })
WHEEL:Register("post", "barricade", { name = "@actionwheel.item.post.barricade", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "stopwomanpre" })
WHEEL:Register("post", "apcguard", { name = "@actionwheel.item.post.apcguard", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "APCidle" })
WHEEL:Register("post", "knock", { name = "@actionwheel.item.post.knock", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "adoorknock" })
WHEEL:Register("post", "binoculars", { name = "@actionwheel.item.post.binoculars", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "binoculars_idle" })
WHEEL:Register("post", "console", { name = "@actionwheel.item.post.console", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "console_type_loop" })
WHEEL:Register("post", "combatready", { name = "@actionwheel.item.post.combatready", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "CombatIdle1" })
WHEEL:Register("post", "atease", { name = "@actionwheel.item.post.atease", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "Idle_Unarmed" })
WHEEL:Register("post", "cornerleft", { name = "@actionwheel.item.post.cornerleft", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "leanwall_Left_idle" })
WHEEL:Register("post", "cornerright", { name = "@actionwheel.item.post.cornerright", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "leanwall_right_idle" })
WHEEL:Register("post", "crouchcover", { name = "@actionwheel.item.post.crouchcover", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = { "cover_crouch", "lowcover_smg", "lowcover_pistol" } })
WHEEL:Register("post", "batonrest", { name = "@actionwheel.item.post.batonrest", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = { "batonidle1", "standing_baton" } })
WHEEL:Register("post", "batonlow", { name = "@actionwheel.item.post.batonlow", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "batonidle2" })
WHEEL:Register("post", "pistolready", { name = "@actionwheel.item.post.pistolready", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = { "pistolidle1", "standing_pistol" } })
WHEEL:Register("post", "pistolalert", { name = "@actionwheel.item.post.pistolalert", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "pistolangryidle2" })
WHEEL:Register("post", "rifleready", { name = "@actionwheel.item.post.rifleready", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = { "smg1idle1", "standing_smg" } })
WHEEL:Register("post", "riflealert", { name = "@actionwheel.item.post.riflealert", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "smg1angryidle1" })
WHEEL:Register("post", "cower", { name = "@actionwheel.item.post.cower", kind = EMOTE, classes = COMBINE, bLoop = true, sequences = "cower" })

WHEEL:RegisterStance("batontap", { name = "@actionwheel.stance.batontap", weapons = { "ls_stunstick", "weapon_stunstick" }, classes = COMBINE, sequences = "baton_idle_tap" })
WHEEL:RegisterStance("batonhold", { name = "@actionwheel.stance.batonhold", weapons = { "ls_stunstick", "weapon_stunstick" }, classes = COMBINE, sequences = "alyx_alley_end_idle" })
WHEEL:RegisterStance("batonholdstill", { name = "@actionwheel.stance.batonholdstill", weapons = { "ls_stunstick", "weapon_stunstick" }, classes = COMBINE, sequences = "alyx_back_to_laundry_01_end_idle" })
WHEEL:RegisterStance("batonholdrestless", { name = "@actionwheel.stance.batonholdrestless", weapons = { "ls_stunstick", "weapon_stunstick" }, classes = COMBINE, sequences = "alyx_back_to_laundry_02_end_idle" })
WHEEL:RegisterStance("batonholdwatch", { name = "@actionwheel.stance.batonholdwatch", weapons = { "ls_stunstick", "weapon_stunstick" }, classes = COMBINE, sequences = "alyx_facing_laundry_end_idle" })

--- Each Alyx idle supports lowered firearm carries and three empty-handed poses with hands on the vest, arms crossed or hands on hips.
local ALYX_IDLES = {
    { id = "calm", name = "@actionwheel.stance.idle.calm", sequence = "alyx_alley_end_idle" },
    { id = "still", name = "@actionwheel.stance.idle.still", sequence = "alyx_back_to_laundry_01_end_idle" },
    { id = "restless", name = "@actionwheel.stance.idle.restless", sequence = "alyx_back_to_laundry_02_end_idle" },
    { id = "watching", name = "@actionwheel.stance.idle.watching", sequence = "alyx_facing_laundry_end_idle" },
    { id = "waiting", name = "@actionwheel.stance.idle.waiting", sequence = "alyx_3_end_idle_only" },
    { id = "waitinglong", name = "@actionwheel.stance.idle.waitinglong", sequence = "alyx_2_end_idle_only" },
}

local ALYX_ARMS = {
    { id = "pistol", name = "@actionwheel.stance.arms.pistol", suffix = "_pistol", holdTypes = { "pistol", "revolver" }, raised = false },
    { id = "smg", name = "@actionwheel.stance.arms.smg", suffix = "_smg", holdTypes = { "smg", "ar2" }, raised = false },
    { id = "shotgun", name = "@actionwheel.stance.arms.shotgun", suffix = "_shotgun", holdTypes = { "shotgun" }, raised = false },
    { id = "vest", name = "@actionwheel.stance.arms.vest", suffix = "_vest", weapons = { "marauth_hands" } },
    { id = "armscrossed", name = "@actionwheel.item.idle.armscrossed", suffix = "_arms_crossed", weapons = { "marauth_hands" } },
    { id = "handsonhips", name = "@actionwheel.stance.arms.hips", suffix = "_hands_on_hips", weapons = { "marauth_hands" } },
}

for _, arms in ipairs(ALYX_ARMS) do
    for _, idle in ipairs(ALYX_IDLES) do
        WHEEL:RegisterStance(arms.id .. idle.id, {
            name = marauth.language:Pack("actionwheel.stance.pair", arms.name, idle.name),
            weapons = arms.weapons,
            holdTypes = arms.holdTypes,
            raised = arms.raised,
            classes = COMBINE,
            sequences = idle.sequence .. arms.suffix
        })
    end
end
