--- Animation class for the vortigaunt skeleton. Most hold types fall back to the unarmed carry sequences; the skeleton has no true weapon-aim set. Adapted from Parallax (MIT, attribution preserved).
---@realm shared

marauth.animation:Register("vortigaunt", {
    ["normal"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, ACT_IDLE_ANGRY},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["shoot"] = {"meleehigh1", "meleehigh2", "meleehigh3"},
        ["land"] = "jump_holding_land"
    },
    ["pistol"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "TCidlecombat"},
        [ACT_MP_WALK] = {ACT_WALK, "Walk_all_TC"},
        [ACT_MP_RUN] = {ACT_RUN, "run_all_TC"},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["land"] = "jump_holding_land"
    },
    ["smg"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "TCidlecombat"},
        [ACT_MP_WALK] = {ACT_WALK, "Walk_all_TC"},
        [ACT_MP_RUN] = {ACT_RUN, "run_all_TC"},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["land"] = "jump_holding_land"
    },
    ["shotgun"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "TCidlecombat"},
        [ACT_MP_WALK] = {ACT_WALK, "Walk_all_TC"},
        [ACT_MP_RUN] = {ACT_RUN, "run_all_TC"},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["land"] = "jump_holding_land"
    },
    ["ar2"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "TCidlecombat"},
        [ACT_MP_WALK] = {ACT_WALK, "Walk_all_TC"},
        [ACT_MP_RUN] = {ACT_RUN, "run_all_TC"},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK}
    },
    ["rpg"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "TCidlecombat"},
        [ACT_MP_WALK] = {ACT_WALK, "Walk_all_TC"},
        [ACT_MP_RUN] = {ACT_RUN, "run_all_TC"},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["land"] = "jump_holding_land"
    },
    ["melee"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "ActionIdle"},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK_AIM},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN_AIM},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["land"] = "jump_holding_land"
    },
    ["grenade"] = {
        [ACT_MP_STAND_IDLE] = {ACT_IDLE, "ActionIdle"},
        [ACT_MP_WALK] = {ACT_WALK, ACT_WALK},
        [ACT_MP_RUN] = {ACT_RUN, ACT_RUN},
        [ACT_MP_CROUCH_IDLE] = {"crouchidle", "crouchidle"},
        [ACT_MP_CROUCHWALK] = {ACT_WALK, ACT_WALK},
        ["land"] = "jump_holding_land"
    },
    ["vehicle"] = {
        prop_vehicle_airboat = {"chess_wait", Vector(26, 0, -22)},
        prop_vehicle_jeep = {"chess_wait", Vector(32, 0, -16)},
        ["models/vehicles/prisoner_pod_inner.mdl"] = {"idle01", Vector(2, 1, -4)},
        chair = {"chess_wait", Vector(24, 0, -24)},
    }
})

marauth.animation:SetModelClass("models/vortigaunt.mdl",        "vortigaunt")
marauth.animation:SetModelClass("models/vortigaunt_blue.mdl",   "vortigaunt")
marauth.animation:SetModelClass("models/vortigaunt_doctor.mdl", "vortigaunt")
marauth.animation:SetModelClass("models/vortigaunt_slave.mdl",  "vortigaunt")
