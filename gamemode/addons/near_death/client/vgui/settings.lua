-- Purely local presentation, so it never leaves the client: the countdown, the wording and the vignette stay either way, and only the render-target work (blur and colour grade) is dropped.
marauth.option:Add("neardeath.effects", "boolean", true, {
    networked = false,
    category = "@neardeath.category.interface",
    name = "@neardeath.option.effects",
})
