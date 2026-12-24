--- Animation class for the HL2 male citizen skeleton. This is the framework default: `marauth.animation:GetModelClass` falls back to it for any model that matches no explicit binding and no filename pattern. Adapted from Parallax (MIT, attribution preserved).
---@realm shared

marauth.animation:Register("citizen_male", {
    ["normal"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_ANGRY_SMG1},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_COVER_LOW},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_RIFLE_STIMULATED},
        ["shoot"] = "meleeattack01",
        ["land"] = "jump_holding_land"
    },
    ["pistol"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_RANGE_ATTACK_PISTOL},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_ATTACK_PISTOL_LOW},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM_RIFLE_STIMULATED},
        ["shoot"] = "gesture_shootp1",
        ["reload"] = "gesture_reload_smg1",
        ["land"] = "jump_holding_land"
    },
    ["smg"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE_SMG1_RELAXED, ACT_IDLE_ANGRY_SMG1},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
        [ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_AIM_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
        ["shoot"] = "gesture_shoot_smg1",
        ["reload"] = "gesture_reload_smg1",
        ["land"] = "jump_holding_land"
    },
    ["shotgun"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE_SHOTGUN_RELAXED, ACT_IDLE_ANGRY_SMG1},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
        [ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
        ["shoot"] = "gesture_shoot_shotgun",
        ["shoot_crouch"] = "gesture_shoot_shotgun",
        ["reload"] = "gesture_reload_smg1",
        ["land"] = "jump_holding_land"
    },
    ["ar2"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE_SMG1_RELAXED, ACT_IDLE_ANGRY_SMG1},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
        [ACT_MP_WALK] = {ACT_WALK_RIFLE_RELAXED, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH_RIFLE, ACT_WALK_CROUCH_AIM_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN_RIFLE_RELAXED, ACT_RUN_AIM_RIFLE_STIMULATED},
        ["shoot"] = "gesture_shoot_ar2",
        ["reload"] = "gesture_reload_ar2",
        ["land"] = "jump_holding_land"
    },
    ["rpg"] = {
        [ACT_MP_STAND_IDLE] = {{"idle_rpg_relaxed", "idle_angry_rpg"}, "idle_rpg_aim"},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
        [ACT_MP_WALK] = {{"walk_rpg_relaxed_all", "walk_holding_rpg_all"}, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {"crouch_walk_holding_rpg_all", ACT_WALK_CROUCH_AIM_RIFLE},
        [ACT_MP_RUN] = {{"run_rpg_relaxed_all", "run_holding_rpg_all"}, ACT_RUN_AIM_RIFLE_STIMULATED},
        ["shoot"] = "gesture_shoot_rpg",
        ["reload"] = "gesture_reload_ar2",
        ["land"] = "jump_holding_land"
    },
    ["melee"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_ANGRY_MELEE},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_COVER_LOW},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM_RIFLE},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN},
        ["shoot"] = "swing",
        ["land"] = "jump_holding_land"
    },
    ["grenade"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_MANNEDGUN},
        [ACT_MP_CROUCH_IDLE] = {ACT_COVER_LOW, ACT_RANGE_AIM_SMG1_LOW},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM_RIFLE_STIMULATED},
        [ACT_MP_CROUCHWALK] = {ACT_WALK_CROUCH, ACT_WALK_CROUCH_AIM_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN_RIFLE_STIMULATED},
        ["shoot"] = "grenthrow_gesture",
        ["land"] = "jump_holding_land"
    },
    ["vehicle"] = {
        prop_vehicle_prisoner_pod = {"silo_sit", vector_origin},
        prop_vehicle_airboat = {"silo_sit", Vector(10, 0, -18)},
        prop_vehicle_jeep = {"silo_sit", Vector(18, 0, -14)},
        ["models/vehicles/prisoner_pod_inner.mdl"] = {"podpose", Vector(-3.5, 0, -4)},
        chair = {"silo_sit", Vector(8, 0, -22)},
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
