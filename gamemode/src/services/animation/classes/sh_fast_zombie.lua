--- Animation class for the HL2 fast zombie skeleton. Same caveat as `zombie`: sparse weapon-aware sequences, so the unarmed table is reused for every hold type. Adapted from Parallax (MIT, attribution preserved).
---@realm shared

local fastZombie = {
    [ACT_MP_STAND_IDLE]  = {"idle01", "idle01"},
    [ACT_MP_WALK]        = {"walk_all", "walk_all"},
    [ACT_MP_RUN]         = {"run_all", "run_all"},
    [ACT_MP_CROUCH_IDLE] = {"idle01", "idle01"},
    [ACT_MP_CROUCHWALK]  = {"walk_all", "walk_all"},
    ["shoot"]            = "swing",
    ["land"]             = "idle01",
}

marauth.animation:Register("fastZombie", {
    ["normal"]  = fastZombie,
    ["pistol"]  = fastZombie,
    ["smg"]     = fastZombie,
    ["shotgun"] = fastZombie,
    ["ar2"]     = fastZombie,
    ["rpg"]     = fastZombie,
    ["melee"]   = fastZombie,
    ["grenade"] = fastZombie,
})

marauth.animation:SetModelClass("models/zombie/fast.mdl",       "fastZombie")
marauth.animation:SetModelClass("models/zombie/fast_torso.mdl", "fastZombie")
