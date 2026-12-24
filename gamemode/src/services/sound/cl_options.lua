--- User configuration for the sound spot service, surfaced in the F1 settings tab under "Audio". Playback is computed entirely on the listening client, so every option is client-only (networked = false) and can only attenuate or disable audio: nothing here can raise a spot above the volume the server registered it with.
---@realm client

local CATEGORY       = "@sound.category.audio"

-- Master toggle. Channels stay loaded but fade to silence when disabled, so re-enabling is instant.
marauth.option:Add("sound.enabled", "boolean", true, { networked = false, category = CATEGORY, name = "@sound.option.enabled" })

-- Master volume multiplier applied on top of each spot's registered volume. Capped at 1 so it can only attenuate.
marauth.option:Add("sound.volume", "number", 1, { networked = false, min = 0, max = 1, step = 0.05, category = CATEGORY, name = "@sound.option.volume" })

-- Trace-based wall muffling. Turning it off skips the two TraceLines per audible spot per tick.
marauth.option:Add("sound.occlusion", "boolean", true, { networked = false, category = CATEGORY, name = "@sound.option.occlusion" })

-- How strongly walls muffle occluded spots: 0 behaves as if occlusion were off, 1 applies the full trace-computed muffling.
marauth.option:Add("sound.occlusionStrength", "number", 1, { networked = false, min = 0, max = 1, step = 0.05, category = CATEGORY, name = "@sound.option.occlusionStrength" })

-- Volume smoothing responsiveness. Higher values snap volume changes in quickly; lower values drift them in gently.
marauth.option:Add("sound.smoothing", "number", 6, { networked = false, min = 1, max = 20, step = 1, category = CATEGORY, name = "@sound.option.smoothing" })

-- How many times per second distance and occlusion volumes are recomputed. Lower saves CPU, higher tracks fast movement more closely.
marauth.option:Add("sound.tickRate", "number", 20, { networked = false, min = 5, max = 60, step = 5, category = CATEGORY, name = "@sound.option.tickRate" })

-- BASS channels ignore the engine's snd_mute_losefocus, so spot audio keeps playing while tabbed out unless we mute it ourselves whenever the game window loses focus.
marauth.option:Add("sound.muteUnfocused", "boolean", true, { networked = false, category = CATEGORY, name = "@sound.option.muteUnfocused" })
