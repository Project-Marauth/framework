--- Animation class for the Civil Protection / metropolice skeleton. Adapted from Parallax (MIT, attribution preserved).
---@realm shared

marauth.animation:Register("metrocop", {
    ["normal"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_pistol", "crouch_idle_pistol"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "swinggesture",
        ["land"] = "jump_holding_land"
    },
    ["pistol"] = {
        [ACT_MP_STAND_IDLE] = {"pistolidle1", "pistolangryidle2"},
        [ACT_MP_WALK] = {"walk_hold_pistol", "walk_aiming_pistol_all"},
        [ACT_MP_RUN] = {"run_hold_pistol", "run_aiming_pistol_all"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_pistol", "lowcover_aim_pistol"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "gesture_shoot_pistol",
        ["reload"] = "gesture_reload_pistol",
        ["land"] = "jump_holding_land"
    },
    ["smg"] = {
        [ACT_MP_STAND_IDLE] = {"smg1idle1", "smg1angryidle1"},
        [ACT_MP_WALK] = {"walk_hold_smg1", "walk_aiming_smg1"},
        [ACT_MP_RUN] = {"run_hold_smg1", "run_aiming_smg1"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_smg1", "lowcover_aim_smg1"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "gesture_shoot_smg1",
        ["reload"] = "gesture_reload_smg1",
        ["land"] = "jump_holding_land"
    },
    ["shotgun"] = {
        [ACT_MP_STAND_IDLE] = {"rifleidle1", "sgangryidle1"},
        [ACT_MP_WALK] = {"walk_hold_ar2", "walk_aiming_sg_all"},
        [ACT_MP_RUN] = {"run_hold_ar2", "run_aiming_sg_all"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_smg1", "lowcover_aim_ar2"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "gesture_shoot_sg",
        ["reload"] = "gesture_reload_shotgun",
        ["land"] = "jump_holding_land"
    },
    ["ar2"] = {
        [ACT_MP_STAND_IDLE] = {"rifleidle1", "rifleangryidle1"},
        [ACT_MP_WALK] = {"walk_hold_ar2", "walk_aiming_ar2"},
        [ACT_MP_RUN] = {"run_hold_ar2", "run_aiming_ar2"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_smg1", "lowcover_aim_ar2"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "gesture_shoot_ar2",
        ["reload"] = "gesture_reload_ar2",
        ["land"] = "jump_holding_land"
    },
    ["rpg"] = {
        [ACT_MP_STAND_IDLE] = {"rpgidle2", "rpgangryidle1"},
        [ACT_MP_WALK] = {"walk_hold_rpg", "walk_hold_rpg"},
        [ACT_MP_RUN] = {"run_hold_rpg", "run_hold_rpg"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_smg1", "crouch_idle_smg1"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "gesture_shoot_rpg",
        ["reload"] = "gesture_reload_ar2",
        ["land"] = "jump_holding_land"
    },
    ["melee"] = {
        [ACT_MP_STAND_IDLE] = {{"batonidle1", "batonidle2"}, "batonangryidle1"},
        [ACT_MP_WALK] = {"walk_all", "walk_hold_baton_angry"},
        [ACT_MP_RUN] = {"run_all", "run_all"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_pistol", "crouch_idle_pistol"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "swinggesture",
        ["land"] = "jump_holding_land"
    },
    ["grenade"] = {
        [ACT_MP_STAND_IDLE] = {{"batonidle1", "batonidle2"}, "batonangryidle1"},
        [ACT_MP_WALK] = {"walk_all", "walk_hold_baton_angry"},
        [ACT_MP_RUN] = {"run_all", "run_all"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_pistol", "crouch_idle_pistol"},
        [ACT_MP_CROUCHWALK] = {"crouch_all", "crouch_all"},
        ["shoot"] = "grenadethrow",
        ["land"] = "jump_holding_land"
    },
    ["vehicle"] = {
        prop_vehicle_airboat = {"crouch_idle_pistol", Vector(10, -2, -10)},
        prop_vehicle_jeep = {"crouch_idle_pistol", Vector(18, -2, 0)},
        ["models/vehicles/prisoner_pod_inner.mdl"] = {"batonidle2", Vector(-4, -1, -4)},
        chair = {"crouch_idle_pistol", Vector(8, -4, -10)},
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

marauth.animation:SetModelClass("models/police.mdl", "metrocop")
