local CATEGORY = "@view.category.appearance"

marauth.option:Add("view.motion", "boolean", true, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.motion.name",
    description = "@view.option.motion.description",
})

marauth.option:Add("view.motionStrength", "number", 1, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.motionstrength.name",
    description = "@view.option.motionstrength.description",
    min = 0,
    max = 2,
    decimals = 2,
    step = 0.05,
})

marauth.option:Add("view.stride", "number", 1, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.stride.name",
    description = "@view.option.stride.description",
    min = 0,
    max = 2,
    decimals = 2,
    step = 0.05,
})

marauth.option:Add("view.muzzle", "boolean", true, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.muzzle.name",
    description = "@view.option.muzzle.description",
})

marauth.option:Add("view.clearance", "boolean", true, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.clearance.name",
    description = "@view.option.clearance.description",
})

marauth.option:Add("view.lens", "boolean", true, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.lens.name",
    description = "@view.option.lens.description",
})

marauth.option:Add("view.weaponMotion", "boolean", true, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.weaponmotion.name",
    description = "@view.option.weaponmotion.description",
})

marauth.option:Add("view.weaponMotionStrength", "number", 1, {
    networked = false,
    category = CATEGORY,
    name = "@view.option.weaponmotionstrength.name",
    description = "@view.option.weaponmotionstrength.description",
    min = 0,
    max = 1,
    decimals = 2,
    step = 0.05,
})
