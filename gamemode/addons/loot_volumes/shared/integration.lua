--- Registers loot volumes with the World Editor. Deferred to `OnSchemaLoaded` because `builder` loads after this addon alphabetically; a Lua refresh, where it already exists, registers straight away.
---@realm shared

local VOLUMES = marauth.lootVolumes

--- Adds the volume to the World Editor: its hitbox, its loot profile, and the callbacks behind them. The profile lives in the entity's data table rather than the record's `lootType`, because a record carrying `lootType` is always resolved as the model-backed `lootable` type and would lose the box tools.
local function registerEditorType()
    local BUILDER = marauth.builder
    if ( !BUILDER ) then return end

    if ( SERVER and isfunction(BUILDER.RegisterAdapter) ) then
        BUILDER:RegisterAdapter("marauth_loot_volume", { dataTables = { "HitboxMins", "HitboxMaxs", "LootType" }, bPreservePhysics = true })
    end

    BUILDER:RegisterEditorType("loot_volume", {
        label = "@lootvolumes.editor.label",
        classes = { marauth_loot_volume = true },
        bTransformOnly = true,
        fields = {
            { id = "lootVolumeType", label = "@lootvolumes.field.profile", type = "choice", path = "dupe.DT.LootType", registry = "loot" },
            { id = "lootVolumeHitboxMins", label = "@lootvolumes.field.hitbox.min", type = "vector", path = "dupe.DT.HitboxMins", default = MARAUTH_LOOT_VOLUME_HITBOX_MINS },
            { id = "lootVolumeHitboxMaxs", label = "@lootvolumes.field.hitbox.max", type = "vector", path = "dupe.DT.HitboxMaxs", default = MARAUTH_LOOT_VOLUME_HITBOX_MAXS },
        },
        GetPreviewGeometry = function(record)
            return VOLUMES:GetPreviewGeometry(record)
        end,
        Validate = function(record)
            return VOLUMES:ValidateRecord(record)
        end,
        ResizeBox = function(record, mins, maxs)
            return VOLUMES:ResizeRecord(record, mins, maxs)
        end,
    })
end

registerEditorType()
hook.Add("OnSchemaLoaded", "marauth.lootVolumes.register", registerEditorType)
