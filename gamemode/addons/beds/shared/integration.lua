--- Registers beds with the posing and World Editor systems. Deferred to `OnSchemaLoaded` because `posing` and `builder` load after this addon alphabetically; a Lua refresh, where they already exist, registers straight away.
---@realm shared

local BEDS = marauth.beds

--- Adds the lying animations as a hidden pose category. Every variant shares a footprint with its head toward -X and its pelvis over the origin, so one placed bed suits them all. A variant holds one sequence per model family and the first the player's model has wins: the Willard male and female citizens have their own, and stock humans fall back on `Lying_Down`. `eye` is measured from each sequence's head bone. Variant 2 is male only, as the female citizens have no `injured3`.
local function registerPoses()
    local POSING = marauth.posing
    if ( !POSING ) then return end

    POSING:RegisterCategory(MARAUTH_BED_POSE_CATEGORY, {
        name = "@beds.pose.name",
        description = "@beds.pose.description",
        bHidden = true,
    })

    POSING:Register(MARAUTH_BED_POSE_CATEGORY, {
        name = "@beds.pose.first",
        candidates = {
            { sequence = "willard_male_male_down01", eye = Vector(-27, 5, 9), look = { yaw = 45, up = 89, down = -30 }, bReturnToStart = true },
            { sequence = "willard_female_down01", eye = Vector(-26, 5, 8), look = { yaw = 45, up = 89, down = -30 }, bReturnToStart = true },
            { sequence = "Lying_Down", eye = Vector(-31, 0, 8), look = { up = 89, down = -35 }, bReturnToStart = true },
        },
    })

    POSING:Register(MARAUTH_BED_POSE_CATEGORY, {
        name = "@beds.pose.second",
        sequence = "injured3",
        eye = Vector(-25, 4, 8),
        look = { up = 89, down = -15 },
        bReturnToStart = true,
    })

    POSING:Register(MARAUTH_BED_POSE_CATEGORY, {
        name = "@beds.pose.third",
        candidates = {
            { sequence = "willard_male_male_down02", eye = Vector(-27, 0, 8), look = { up = 89, down = -35 }, bReturnToStart = true },
            { sequence = "willard_female_down02", eye = Vector(-28, 0, 8), look = { up = 89, down = -35 }, bReturnToStart = true },
        },
    })

    POSING:Register(MARAUTH_BED_POSE_CATEGORY, {
        name = "@beds.pose.fourth",
        candidates = {
            { sequence = "willard_male_male_down03", eye = Vector(-27, 1, 10), look = { up = 89, down = -25 }, bReturnToStart = true },
            { sequence = "willard_female_down03", eye = Vector(-27, 1, 10), look = { up = 89, down = -25 }, bReturnToStart = true },
        },
    })
end

--- Adds the bed to the World Editor: its hitbox, the pose its preview body shows, and the callbacks behind them. A bed has no model to dress, so only its name and transform join those fields.
local function registerEditorType()
    local BUILDER = marauth.builder
    if ( !BUILDER ) then return end

    local choices = {}
    for index, preview in ipairs(BEDS.previews) do
        choices[index] = { value = index, label = preview.label }
    end

    if ( SERVER and isfunction(BUILDER.RegisterAdapter) ) then
        BUILDER:RegisterAdapter("marauth_bed", { dataTables = { "HitboxMins", "HitboxMaxs", "Preview" }, bPreservePhysics = true })
    end

    BUILDER:RegisterEditorType("bed", {
        label = "@beds.editor.label",
        classes = { marauth_bed = true },
        bTransformOnly = true,
        fields = {
            { id = "bedHitboxMins", label = "@beds.field.hitbox.min", type = "vector", path = "dupe.DT.HitboxMins", default = MARAUTH_BED_HITBOX_MINS },
            { id = "bedHitboxMaxs", label = "@beds.field.hitbox.max", type = "vector", path = "dupe.DT.HitboxMaxs", default = MARAUTH_BED_HITBOX_MAXS },
            { id = "bedPreview", label = "@beds.field.preview", type = "choice", path = "dupe.DT.Preview", choices = choices, default = 1 },
        },
        GetPreviewGeometry = function(record)
            return BEDS:GetPreviewGeometry(record)
        end,
        Validate = function(record)
            return BEDS:ValidateRecord(record)
        end,
        ResizeBox = function(record, mins, maxs)
            return BEDS:ResizeRecord(record, mins, maxs)
        end,
    })
end

--- Registers with whichever systems are already loaded.
local function register()
    registerPoses()
    registerEditorType()
end

register()
hook.Add("OnSchemaLoaded", "marauth.beds.register", register)
