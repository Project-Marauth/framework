marauth.addon:Require("posing")

--- Framework pose catalogue for the HL2 human models. Every `seat`, `eye` and probe below was measured from the sequence's mid-cycle bone positions on `male_07.mdl` and `female_02.mdl`. The Civil Protection models have none of these sequences, so they borrow the male citizen's through `:SetSourceModel`. Use `marauth_posing_bones` with a preview open to measure new ones.
---@realm shared

local POSING = marauth.posing
local FEMALE = { citizen_female = true }

POSING:SetSourceModel("metrocop", "models/humans/group01/male_07.mdl")

POSING:RegisterCategory("sit", {
    name = "@posing.category.sit",
    description = "@posing.category.sit.description",
    command = "animsit",
})

POSING:Register("sit", {
    name = "@posing.variant.sit.hunched",
    candidates = {
        {
            sequence = "d1_t01_BreakRoom_Sit01_Idle",
            entry = "Idle_to_d1_t01_BreakRoom_Sit01",
            exit = "d1_t01_BreakRoom_Sit01_to_Idle",
            seat = Vector(-3, 1, 17),
            eye = Vector(16, 1, 43),
            probes = { Vector(13, 1, 38), Vector(1, 1, 31), Vector(16, 11, 21), Vector(16, -9, 21), { Vector(16, 11, 21), Vector(18, 10, 4) }, { Vector(16, -9, 21), Vector(18, -7, 4) } },
        },
        {
            sequence = "d1_t02_Plaza_Sit01_Idle",
            classes = FEMALE,
            seat = Vector(-3, 1, 15),
            eye = Vector(5, 1, 47),
            probes = { Vector(2, 1, 42), Vector(-5, 1, 30), Vector(14, 0, 22), Vector(14, 8, 22), { Vector(14, 0, 22), Vector(11, 1, 4) }, { Vector(14, 8, 22), Vector(14, 8, 9) } },
        },
    },
})

POSING:Register("sit", {
    name = "@posing.variant.sit.upright",
    candidates = {
        {
            sequence = "d1_t01_BreakRoom_Sit02",
            entry = "d1_t01_BreakRoom_Sit02_Entry",
            exit = "d1_t01_BreakRoom_Sit02_Exit",
            seat = Vector(-3, 1, 18),
            eye = Vector(3, 1, 50),
            probes = { Vector(0, 1, 45), Vector(-7, 0, 31), Vector(14, 12, 19), Vector(14, -10, 19), { Vector(14, 12, 19), Vector(5, 7, 6) }, { Vector(14, -10, 19), Vector(7, -4, 6) } },
        },
        {
            sequence = "d1_t02_Plaza_Sit02",
            classes = FEMALE,
            seat = Vector(-3, 1, 15),
            eye = Vector(5, 1, 47),
            probes = { Vector(2, 1, 42), Vector(-5, 1, 30), Vector(14, 0, 22), Vector(14, 8, 22), { Vector(14, 0, 22), Vector(11, 1, 4) }, { Vector(14, 8, 22), Vector(14, 8, 9) } },
        },
    },
})

POSING:Register("sit", {
    name = "@posing.variant.sit.relaxed",
    sequence = "sitchair1",
    seat = Vector(-4, 0, 22),
    eye = Vector(4, 0, 55),
    probes = { Vector(1, 0, 50), Vector(-6, 0, 37), Vector(15, 5, 22), Vector(15, -5, 22), { Vector(15, 5, 22), Vector(11, 5, 6) }, { Vector(15, -5, 22), Vector(12, -5, 6) } },
})

POSING:Register("sit", {
    name = "@posing.variant.sit.chair",
    sequence = "Sit_Chair",
    entry = "Idle_to_Sit_Chair",
    exit = "Sit_Chair_to_Idle",
    seat = Vector(-22, 0, 17),
    eye = Vector(-3, 0, 44),
    probes = { Vector(-6, 0, 39), Vector(-19, 0, 31), Vector(-3, 9, 21), Vector(-3, -9, 21), { Vector(-3, 9, 21), Vector(-1, 8, 4) }, { Vector(-3, -9, 21), Vector(-1, -7, 4) } },
})

POSING:Register("sit", {
    name = "@posing.variant.sit.bench",
    candidates = {
        {
            sequence = "silo_sit",
            classes = FEMALE,
            seat = Vector(-14, -1, 18),
            eye = Vector(-7, 0, 51),
            probes = { Vector(-10, 0, 46), Vector(-13, -1, 33), Vector(3, 5, 21), Vector(3, -7, 21), { Vector(3, 5, 21), Vector(-1, 7, 4) }, { Vector(3, -7, 21), Vector(-5, -7, 5) } },
        },
        {
            sequence = "silo_sit",
            seat = Vector(-8, 2, 20),
            eye = Vector(3, 2, 52),
            probes = { Vector(0, 2, 47), Vector(-8, 1, 34), Vector(12, 7, 20), Vector(12, -5, 20), { Vector(12, 7, 20), Vector(7, 8, 4) }, { Vector(12, -5, 20), Vector(10, -7, 4) } },
        },
    },
})

POSING:Register("sit", {
    name = "@posing.variant.sit.leaningback",
    sequence = "d1_t01_TrainRide_Sit_Idle",
    exit = "d1_t01_TrainRide_Sit_Exit",
    seat = Vector(-27, 0, 18),
    eye = Vector(-20, 0, 48),
    probes = { Vector(-23, 0, 43), Vector(-31, 0, 31), Vector(-8, 7, 20), Vector(-8, -7, 20), { Vector(-8, 7, 20), Vector(-13, 5, 4) }, { Vector(-8, -7, 20), Vector(-13, -6, 4) } },
})

POSING:Register("sit", {
    name = "@posing.variant.sit.edge",
    sequence = "Canals_Matt_sitonedge",
    seat = Vector(7, -14, 1),
    eye = Vector(20, -13, 30),
    probes = { Vector(17, -13, 25), Vector(6, -14, 15), Vector(26, -6, 0), Vector(26, -22, 0), { Vector(26, -6, 0), Vector(20, -8, -15) }, { Vector(26, -22, 0), Vector(26, -18, -16) } },
})

POSING:RegisterCategory("ground", {
    name = "@posing.category.ground",
    description = "@posing.category.ground.description",
    command = "animground",
})

POSING:Register("ground", {
    name = "@posing.variant.ground.crosslegged",
    sequence = "Sit_Ground",
    entry = "Idle_to_Sit_Ground",
    exit = "Sit_Ground_to_Idle",
    seat = Vector(-9, 0, 0),
    eye = Vector(-6, 0, 31),
    probes = { Vector(-8, 0, 26), Vector(-14, 0, 12), Vector(0, 10, 18), Vector(0, -10, 18), Vector(8, 7, 4), Vector(10, -5, 4) },
})

POSING:Register("ground", {
    name = "@posing.variant.ground.kneel",
    sequence = "d1_town05_Daniels_Kneel_Idle",
    entry = "d1_town05_Daniels_Kneel_Entry",
    seat = Vector(9, 6, 0),
    eye = Vector(25, 1, 38),
    probes = { Vector(22, 1, 33), Vector(7, 0, 29), Vector(5, -1, 18), Vector(-6, 5, 9), Vector(12, -5, 4) },
})

POSING:RegisterCategory("injured", {
    name = "@posing.category.injured",
    description = "@posing.category.injured.description",
    command = "animinjured",
})

POSING:Register("injured", {
    name = "@posing.variant.injured.lyingwounded",
    sequence = "d1_town05_Wounded_Idle_1",
    seat = Vector(-3, 3, 1),
    eye = Vector(-30, 5, 9),
    look = { yaw = 45, up = 89, down = -30 },
    probes = { Vector(-29, 5, 4), Vector(-14, 0, 3), Vector(11, 15, 2), Vector(19, 1, 1), Vector(23, 2, 3) },
})

POSING:Register("injured", {
    name = "@posing.variant.injured.slumped",
    sequence = "injured1",
    seat = Vector(-17, -4, -3),
    eye = Vector(-26, -5, 27),
    look = { down = 15 },
    probes = { Vector(-27, -5, 22), Vector(-26, -4, 7), Vector(0, 2, 1), Vector(16, 4, 0), Vector(15, -18, 0) },
})

POSING:Register("injured", {
    name = "@posing.variant.injured.lyingdown",
    sequence = "Lying_Down",
    seat = Vector(-3, 0, 2),
    eye = Vector(-31, 0, 8),
    look = { up = 89, down = -35 },
    probes = { Vector(-30, 0, 3), Vector(-14, 0, 2), Vector(14, 6, 5), Vector(31, 7, 3), Vector(31, -4, 3) },
})

POSING:Register("injured", {
    name = "@posing.variant.injured.sprawled",
    sequence = "injured3",
    seat = Vector(0, -4, -3),
    eye = Vector(-25, 4, 8),
    look = { up = 89, down = -15 },
    probes = { Vector(-24, 4, 3), Vector(-11, 1, -2), Vector(19, -3, 2), Vector(35, -2, 0), Vector(33, -10, -1) },
})

POSING:Register("injured", {
    name = "@posing.variant.injured.curled",
    sequence = "d1_town05_Wounded_Idle_2",
    seat = Vector(-3, 0, 1),
    eye = Vector(-31, 2, 8),
    look = { up = 89, down = -35 },
    probes = { Vector(-30, 2, 3), Vector(-15, 0, 3), Vector(11, 14, 4), Vector(14, -2, 0), Vector(30, -2, 3) },
})
