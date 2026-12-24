--- Animation class for HL2MP / Synth player models. Bound by filename pattern in `marauth.animation:GetModelClass` (`/player/`, `/pm/`) rather than by an explicit model binding. Adapted from Parallax (MIT, attribution preserved).
---@realm shared

marauth.animation:Register("player", {
    ["normal"] = {
        [ACT_MP_STAND_IDLE] = {"idle_all_01", "idle_fist"},
        [ACT_MP_WALK] = {"walk_all", "walk_fist"},
        [ACT_MP_RUN] = {"run_all_01", "run_fist"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_all", "cidle_fist"},
        [ACT_MP_CROUCHWALK] = {"cwalk_all", "cwalk_fist"},
        [ACT_MP_JUMP] = {"jump_slam", "jump_fist"},
        ["land"] = "jump_land",
        ["shoot"] = {"range_fists_l", "range_fists_r"}
    },
    ["pistol"] = {
        [ACT_MP_STAND_IDLE] = {"idle_all_01", "idle_revolver"},
        [ACT_MP_WALK] = {"walk_all", "walk_revolver"},
        [ACT_MP_RUN] = {"run_all_01", "run_revolver"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_all", "cidle_revolver"},
        [ACT_MP_CROUCHWALK] = {"cwalk_all", "cwalk_revolver"},
        [ACT_MP_JUMP] = {"jump_revolver", "jump_revolver"},
        ["land"] = "jump_land",
        ["shoot"] = "range_pistol",
        ["reload"] = "gesture_reload_357"
    },
    ["smg"] = {
        [ACT_MP_STAND_IDLE] = {"idle_passive", "idle_smg1"},
        [ACT_MP_WALK] = {"walk_passive", "walk_smg1"},
        [ACT_MP_RUN] = {"run_passive", "run_smg1"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_passive", "cidle_smg1"},
        [ACT_MP_CROUCHWALK] = {"cwalk_passive", "cwalk_smg1"},
        [ACT_MP_JUMP] = {"jump_passive", "jump_smg1"},
        ["land"] = "jump_land",
        ["shoot"] = "range_smg1",
        ["reload"] = {"gesture_reload_smg1", "reload_smg1_alt"}
    },
    ["shotgun"] = {
        [ACT_MP_STAND_IDLE] = {"idle_passive", "idle_shotgun"},
        [ACT_MP_WALK] = {"walk_passive", "walk_shotgun"},
        [ACT_MP_RUN] = {"run_passive", "run_shotgun"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_passive", "cidle_shotgun"},
        [ACT_MP_CROUCHWALK] = {"cwalk_passive", "cwalk_shotgun"},
        [ACT_MP_JUMP] = {"jump_passive", "jump_shotgun"},
        ["land"] = "jump_land",
        ["shoot"] = "range_shotgun",
        ["reload"] = "gesture_reload_shotgun"
    },
    ["ar2"] = {
        [ACT_MP_STAND_IDLE] = {"idle_passive", "idle_ar2"},
        [ACT_MP_WALK] = {"walk_passive", "walk_ar2"},
        [ACT_MP_RUN] = {"run_passive", "run_ar2"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_passive", "cidle_ar2"},
        [ACT_MP_CROUCHWALK] = {"cwalk_passive", "cwalk_ar2"},
        [ACT_MP_JUMP] = {"jump_passive", "jump_ar2"},
        ["land"] = "jump_land",
        ["shoot"] = "range_ar2",
        ["reload"] = "gesture_reload_ar2"
    },
    ["rpg"] = {
        [ACT_MP_STAND_IDLE] = {"idle_passive", "idle_rpg"},
        [ACT_MP_WALK] = {"walk_passive", "walk_rpg"},
        [ACT_MP_RUN] = {"run_passive", "run_rpg"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_passive", "cidle_rpg"},
        [ACT_MP_CROUCHWALK] = {"cwalk_passive", "cwalk_rpg"},
        [ACT_MP_JUMP] = {"jump_passive", "jump_rpg"},
        ["land"] = "jump_land",
        ["shoot"] = "range_rpg",
        ["reload"] = "gesture_reload_rpg"
    },
    ["melee"] = {
        [ACT_MP_STAND_IDLE] = {"idle_all_01", "idle_melee"},
        [ACT_MP_WALK] = {"walk_all", "walk_melee"},
        [ACT_MP_RUN] = {"run_all_01", "run_melee"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_all", "cidle_melee"},
        [ACT_MP_CROUCHWALK] = {"cwalk_all", "cwalk_melee"},
        [ACT_MP_JUMP] = {"jump_melee", "jump_melee"},
        ["land"] = "jump_land",
        ["shoot"] = "range_melee"
    },
    ["grenade"] = {
        [ACT_MP_STAND_IDLE] = {"idle_all_01", "idle_grenade"},
        [ACT_MP_WALK] = {"walk_all", "walk_grenade"},
        [ACT_MP_RUN] = {"run_all_01", "run_grenade"},
        [ACT_MP_CROUCH_IDLE] = {"cidle_all", "cidle_grenade"},
        [ACT_MP_CROUCHWALK] = {"cwalk_all", "cwalk_grenade"},
        [ACT_MP_JUMP] = {"jump_grenade", "jump_grenade"},
        ["land"] = "jump_land",
        ["shoot"] = "range_grenade"
    },
    ["flinch"] = {
        [HITGROUP_HEAD] = {"flinchheadgest1", "flinchheadgest2"},
        [HITGROUP_CHEST] = {"flinchgutgest1", "flinchgutgest2"},
        [HITGROUP_STOMACH] = {"flinchgutgest1", "flinchgutgest2"},
        [HITGROUP_LEFTARM] = "flinchlarmgest",
        [HITGROUP_RIGHTARM] = "flinchrarmgest",
        [HITGROUP_LEFTLEG] = {"flinchgutgest1", "flinchgutgest2"},
        [HITGROUP_RIGHTLEG] = {"flinchgutgest1", "flinchgutgest2"},
        [HITGROUP_GEAR] = "flinch_gesture",
    }
})
