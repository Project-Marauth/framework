ADDON.name = "Voice Lines"
ADDON.description = "Recorded chat phrases, character speech queues, and a searchable voice catalogue."
ADDON.author = "riggs9162"

marauth.voices = marauth.voices or {}

if ( CLIENT and isfunction(marauth.voices.ClearDraftPreview) ) then
    marauth.voices:ClearDraftPreview()
end

if ( isfunction(marauth.voices.ResetPlayback) ) then
    marauth.voices:ResetPlayback()
end

marauth.voices.maxClips = 8
marauth.voices.maxQueuedSeconds = 30
marauth.voices.gap = 0.1
marauth.voices.loadTimeout = 2

marauth.option:Add("voices.keywordSensitivity", "number", 0, {
    category = "@voices.category.lines",
    name = "@voices.option.keywordsensitivity.name",
    description = "@voices.option.keywordsensitivity.description",
    networked = true,
    min = 0,
    max = 100,
    step = 5,
    decimals = 0,
})
