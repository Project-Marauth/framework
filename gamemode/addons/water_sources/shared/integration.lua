--- Registers water sources with the World Editor. Deferred to `OnSchemaLoaded` because `builder` loads after this addon alphabetically; a Lua refresh, where it already exists, registers straight away.
---@realm shared

local SOURCES = marauth.waterSources

--- Adds the source to the World Editor: its hitbox, whether it gives clean water, and the callbacks behind them. A source has no model to dress, so only its name and transform join those fields.
local function registerEditorType()
    local BUILDER = marauth.builder
    if ( !BUILDER ) then return end

    if ( SERVER and isfunction(BUILDER.RegisterAdapter) ) then
        BUILDER:RegisterAdapter("marauth_water_source", { dataTables = { "HitboxMins", "HitboxMaxs", "Clean" }, bPreservePhysics = true })
    end

    BUILDER:RegisterEditorType("water_source", {
        label = "@watersources.editor.label",
        classes = { marauth_water_source = true },
        bTransformOnly = true,
        fields = {
            { id = "waterHitboxMins", label = "@watersources.field.hitbox.min", type = "vector", path = "dupe.DT.HitboxMins", default = MARAUTH_WATER_HITBOX_MINS },
            { id = "waterHitboxMaxs", label = "@watersources.field.hitbox.max", type = "vector", path = "dupe.DT.HitboxMaxs", default = MARAUTH_WATER_HITBOX_MAXS },
            { id = "waterClean", label = "@watersources.field.clean", type = "boolean", path = "dupe.DT.Clean", default = false },
        },
        GetPreviewGeometry = function(record)
            return SOURCES:GetPreviewGeometry(record)
        end,
        Validate = function(record)
            return SOURCES:ValidateRecord(record)
        end,
        ResizeBox = function(record, mins, maxs)
            return SOURCES:ResizeRecord(record, mins, maxs)
        end,
    })
end

registerEditorType()
hook.Add("OnSchemaLoaded", "marauth.waterSources.register", registerEditorType)
