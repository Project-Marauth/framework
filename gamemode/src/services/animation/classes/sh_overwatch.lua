--- Animation class for the Combine soldier skeleton (soldier / prison guard / super soldier). Adapted from Parallax (MIT, attribution preserved).
---@realm shared

marauth.animation:Register("overwatch", {
    ["normal"] = {
        [ACT_MP_STAND_IDLE] = {"idle_unarmed", ACT_IDLE_ANGRY},
        [ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_RIFLE},
        [ACT_MP_RUN] = {"runall", "runall"},
        [ACT_MP_CROUCH_IDLE] = {"cover_crouch_low", "cover_crouch_low"},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "melee_gunhit",
        ["land"] = "jump_holding_land"
    },
    ["pistol"] = {
        [ACT_MP_STAND_IDLE] = {"idle2_p", "combatidle1_p"},
        [ACT_MP_WALK] = {"walk_hold_pistol", "walk_aiming_pistol_all"},
        [ACT_MP_RUN] = {"run_hold_pistol", "run_aiming_pistol_all"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_idle_pistol", "crouch_aim_pistol"},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "gesture_shoot_pistol",
        ["reload"] = "gesture_reload_pistol",
        ["land"] = "jump_holding_land"
    },
    ["smg"] = {
        [ACT_MP_STAND_IDLE] = {"idle2_smg1", "combatidle1_smg1"},
        [ACT_MP_WALK] = {"walkwep_smg1", "walk_aiming_all"},
        [ACT_MP_RUN] = {"runwep_smg1", "runaimall1"},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle_smg1", "crouchidle_smg1"},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "gesture_shoot_smg1",
        ["reload"] = "gesture_reload_smg1",
        ["land"] = "jump_holding_land"
    },
    ["shotgun"] = {
        [ACT_MP_STAND_IDLE] = {"idle2_ar2", "combatidle1_sg"},
        [ACT_MP_WALK] = {"walkwep", "walk_aiming_all_sg"},
        [ACT_MP_RUN] = {"runwep", "runaimall1_sg"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_aim_ar2", "crouch_aim_ar2"},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "gesture_shoot_shotgun",
        ["reload"] = "gesture_reload_shotgun",
        ["land"] = "jump_holding_land"
    },
    ["ar2"] = {
        [ACT_MP_STAND_IDLE] = {"idle2_ar2", "combatidle1_ar2"},
        [ACT_MP_WALK] = {"walkwep", "walk_aiming_all"},
        [ACT_MP_RUN] = {"runwep", "runaimall1"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_aim_ar2", "crouch_aim_ar2"},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "gesture_shoot_ar2",
        ["reload"] = "gesture_reload",
        ["land"] = "jump_holding_land"
    },
    ["rpg"] = {
        [ACT_MP_STAND_IDLE] = {"idle2_rpg", "combatidle1_rpg"},
        [ACT_MP_WALK] = {"walkwep_rpg", "walk_aiming_all"},
        [ACT_MP_RUN] = {"runwep_rpg", "runaimall1"},
        [ACT_MP_CROUCH_IDLE] = {"crouch_aim_rpg", "crouch_aim_rpg"},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "gesture_shoot_rpg",
        ["reload"] = "gesture_reload",
        ["land"] = "jump_holding_land"
    },
    ["melee"] = {
        [ACT_MP_STAND_IDLE] = {"idle_unarmed", ACT_IDLE_ANGRY},
        [ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN_AIM_RIFLE, ACT_RUN_AIM_RIFLE},
        [ACT_MP_CROUCH_IDLE] = {ACT_CROUCHIDLE, ACT_CROUCHIDLE},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "melee_gunhit",
        ["land"] = "jump_holding_land"
    },
    ["grenade"] = {
        [ACT_MP_STAND_IDLE] = {"idle_unarmed", ACT_IDLE_ANGRY},
        [ACT_MP_WALK] = {"walkunarmed_all", ACT_WALK_RIFLE},
        [ACT_MP_RUN] = {ACT_RUN_AIM_RIFLE, ACT_RUN_AIM_RIFLE},
        [ACT_MP_CROUCH_IDLE] = {ACT_CROUCHIDLE, ACT_CROUCHIDLE},
        [ACT_MP_CROUCHWALK] = {"crouch_walkall", "crouch_walkall"},
        ["shoot"] = "grenthrow",
        ["land"] = "jump_holding_land"
    },
    ["vehicle"] = {
        prop_vehicle_airboat = {"crouchidle", Vector(0, -2, -10)},
        prop_vehicle_jeep = {"crouchidle", Vector(8, -2, 0)},
        ["models/vehicles/prisoner_pod_inner.mdl"] = {"idle_unarmed", Vector(-7, -1, -4)},
        chair = {"crouchidle", Vector(0, 0, -10)},
    }
})

marauth.animation:SetModelClass("models/combine_soldier.mdl",             "overwatch")
marauth.animation:SetModelClass("models/combine_soldier_prisonguard.mdl", "overwatch")
marauth.animation:SetModelClass("models/combine_super_soldier.mdl",       "overwatch")
