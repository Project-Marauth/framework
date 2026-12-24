-- Purely local presentation, so it never leaves the client: everyone still hears a character yawn, and they still pass out at the same point. Turning it off drops the eyelids, the double vision and the head movement, which some players will need.
marauth.option:Add("exhaustion.effects", "boolean", true, {
    networked = false,
    category = "@exhaustion.category.interface",
    name = "@exhaustion.option.effects",
})

-- Two eyes trades the one wide almond for a pair of openings that run into each other in the middle.
marauth.option:Add("exhaustion.eyeShape", "string", "one", {
    networked = false,
    category = "@exhaustion.category.interface",
    name = "@exhaustion.option.eyeshape",
    choices = {
        { value = "one", label = "@exhaustion.choice.eyeshape.one" },
        { value = "two", label = "@exhaustion.choice.eyeshape.two" },
    },
})

-- The blood vessels and the red light on the inside of the lids put some players off. The soft look keeps the warm light and drops the vessels; plain black drops both.
marauth.option:Add("exhaustion.lidLook", "string", "vessels", {
    networked = false,
    category = "@exhaustion.category.interface",
    name = "@exhaustion.option.lidlook",
    choices = {
        { value = "vessels", label = "@exhaustion.choice.lidlook.vessels" },
        { value = "glow", label = "@exhaustion.choice.lidlook.glow" },
        { value = "black", label = "@exhaustion.choice.lidlook.black" },
    },
})

-- Scales the music under being tired. It is separate from the screen effects, so a player can keep one without the other.
marauth.option:Add("exhaustion.musicVolume", "number", 1, {
    networked = false,
    min = 0,
    max = 1,
    step = 0.05,
    category = "@exhaustion.category.audio",
    name = "@exhaustion.option.music",
})
