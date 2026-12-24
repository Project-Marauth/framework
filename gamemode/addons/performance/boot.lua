local ADDON = ADDON

ADDON.name = "Performance Mode"
ADDON.description = "Measures the frame rate while a character is playing and, when it stays low, offers to switch on the lighter settings that addons and the schema registered as performance mode."
ADDON.author = "riggs9162"

marauth.option:Add("performance.offer", "boolean", true, {
    networked = false,
    category = "@performance.category.interface",
    name = "@performance.option.offer",
    description = "@performance.option.offer.description",
})
