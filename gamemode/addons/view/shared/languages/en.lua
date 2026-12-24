if ( !marauth.language:Wants("en") ) then return end

marauth.language:Register("en", {
    ["view.category.appearance"] = "Appearance",
    ["view.option.clearance.name"] = "Corner Clearance",
    ["view.option.clearance.description"] = "Cants and tucks the weapon away from a wall it is about to be carried into, and lowers the barrel when there is no room in front of it.",
    ["view.option.lens.name"] = "Dynamic Field Of View",
    ["view.option.lens.description"] = "Widens the field of view at a run. Folds away as you aim down a sight.",
    ["view.option.motion.name"] = "Camera Motion",
    ["view.option.motion.description"] = "Moves the camera with the body: a stride with weight on each foot, breath, the lean of an acceleration and the drop of a landing.",
    ["view.option.motionstrength.name"] = "Camera Motion Strength",
    ["view.option.motionstrength.description"] = "How far the camera is carried. Zero leaves it rigid, one is the shipped look, and two throws the body around harder. Rotation comes down faster than movement does.",
    ["view.option.muzzle.name"] = "Weapon-Driven Camera",
    ["view.option.muzzle.description"] = "Lets the animation the weapon in hand is playing throw the camera, so a shot kicks, a reload swings and a swing carries.",
    ["view.option.stride.name"] = "Stride Strength",
    ["view.option.stride.description"] = "How much of the walk itself reaches the camera, apart from the rest of the motion. Zero leaves the camera level while you move and keeps the landing and the lean.",
    ["view.option.weaponmotion.name"] = "Weapon Motion",
    ["view.option.weaponmotion.description"] = "Moves the weapon against the camera: it trails a turn, resists the stride, hangs behind the body, drops to a low ready at a run, and answers a shot, a reload and a swing.",
    ["view.option.weaponmotionstrength.name"] = "Weapon Motion Strength",
    ["view.option.weaponmotionstrength.description"] = "How far the weapon is carried. Zero leaves it exactly where the weapon put it.",
})
