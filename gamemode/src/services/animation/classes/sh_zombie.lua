--- Animation class for the HL2 classic zombie skeleton. The zombie skeleton has very limited weapon-aware sequences, so every hold type reuses the same unarmed table. Adapted from Parallax (MIT, attribution preserved).
---@realm shared

local zombie = {
    [ACT_MP_STAND_IDLE]  = {"idle01", "idle01"},
    [ACT_MP_WALK]        = {"walk_all", "walk_all"},
    [ACT_MP_RUN]         = {"walk_all", "walk_all"},
    [ACT_MP_CROUCH_IDLE] = {"idle01", "idle01"},
    [ACT_MP_CROUCHWALK]  = {"walk_all", "walk_all"},
    ["shoot"]            = "attack_a",
    ["land"]             = "idle01",
}

marauth.animation:Register("zombie", {
    ["normal"]  = zombie,
    ["pistol"]  = zombie,
    ["smg"]     = zombie,
    ["shotgun"] = zombie,
    ["ar2"]     = zombie,
    ["rpg"]     = zombie,
    ["melee"]   = zombie,
    ["grenade"] = zombie,
})

marauth.animation:SetModelClass("models/zombie/classic.mdl",        "zombie")
marauth.animation:SetModelClass("models/zombie/classic_torso.mdl",  "zombie")
marauth.animation:SetModelClass("models/zombie/poison.mdl",         "zombie")
marauth.animation:SetModelClass("models/zombie/zombie_soldier.mdl", "zombie")
