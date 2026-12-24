--- Shared action registry and model resolution.
---@realm shared

local WHEEL = marauth.actionwheel

MARAUTH_ACTIONWHEEL_KIND_GESTURE = "gesture"
MARAUTH_ACTIONWHEEL_KIND_EMOTE = "emote"
MARAUTH_ACTIONWHEEL_KIND_POSE = "pose"

--- Order the posing categories take on the wheel, after the registered slices. Categories not listed follow alphabetically.
local POSE_ORDER = { "sit", "ground", "injured" }

--- Registers a wheel slice. Slices appear clockwise from the top in registration order.
---@realm shared
---@param id string Slice id.
---@param data table `name`.
---@return table segment
function WHEEL:RegisterSegment(id, data)
    if ( !isstring(id) or id == "" ) then
        marauth.util:PrintError("marauth.actionwheel:RegisterSegment - Invalid segment id")
        return
    end

    data = istable(data) and data or {}

    local segment = {
        id = id,
        name = data.name or id,
        items = {},
    }

    for i = 1, #self.segments do
        if ( self.segments[i].id == id ) then
            self.segments[i] = segment
            return segment
        end
    end

    self.segments[#self.segments + 1] = segment

    return segment
end

--- Registers an action into a slice.
---
--- Fields: `name`, `kind` (`MARAUTH_ACTIONWHEEL_KIND_GESTURE` or `_EMOTE`), `sequences` (candidate sequence names, the first one the model has is played), optional `bLoop` (an emote held until the player moves or jumps), optional `classes` (set of animation classes allowed to use it, for sequences several model families share but only one should offer).
---@realm shared
---@param segmentID string Slice registered with `:RegisterSegment`.
---@param id string Unique action id, also what `/gesture` and `/emote` take.
---@param data table
---@return table|nil item
function WHEEL:Register(segmentID, id, data)
    local segment

    for i = 1, #self.segments do
        if ( self.segments[i].id == segmentID ) then
            segment = self.segments[i]
            break
        end
    end

    if ( !segment ) then
        marauth.util:PrintError("marauth.actionwheel:Register - Unknown segment \"" .. tostring(segmentID) .. "\"")
        return
    end

    if ( !isstring(id) or id == "" or !istable(data) ) then return end

    data.id = string.lower(id)
    data.name = data.name or id
    data.kind = data.kind or MARAUTH_ACTIONWHEEL_KIND_GESTURE
    data.sequences = isstring(data.sequences) and { data.sequences } or data.sequences or {}
    data.segment = segmentID

    self.items[data.id] = data
    segment.items[#segment.items + 1] = data

    return data
end

--- Returns the first of an action's sequences that exists on an entity's model, or nil when the model has none of them or its animation class is outside the action's `classes`.
---@realm shared
---@param entity Entity
---@param item table
---@return string|nil sequence
function WHEEL:ResolveSequence(entity, item)
    if ( item.classes and !item.classes[marauth.animation:GetModelClass(entity:GetModel())] ) then return end

    for i = 1, #item.sequences do
        if ( entity:LookupSequence(item.sequences[i]) != -1 ) then
            return item.sequences[i]
        end
    end
end

--- Builds a pose action for one posing variant, or nil when the model cannot hold it.
---@param entity Entity
---@param categoryID string
---@param variant table
---@return table|nil item
local function buildPoseItem(entity, categoryID, variant)
    if ( !marauth.posing:Resolve(entity, categoryID, variant.index) ) then return end

    return {
        id = "pose." .. categoryID .. "." .. variant.index,
        name = variant.name,
        kind = MARAUTH_ACTIONWHEEL_KIND_POSE,
        pose = categoryID,
        poseIndex = variant.index,
    }
end

--- Returns the posing category ids in wheel order.
---@return string[]
local function getPoseCategoryOrder()
    local order = {}
    local seen = {}

    for i = 1, #POSE_ORDER do
        if ( marauth.posing.categories[POSE_ORDER[i]] ) then
            order[#order + 1] = POSE_ORDER[i]
            seen[POSE_ORDER[i]] = true
        end
    end

    for id, category in SortedPairs(marauth.posing.categories) do
        if ( !seen[id] and !category.bHidden ) then
            order[#order + 1] = id
        end
    end

    return order
end

--- Returns the slices an entity can use, each holding only the actions its model supports. Empty slices are left out. A Stance slice for the held weapon follows the registered slices, and posing categories join as slices of their own when the posing addon is loaded.
---@realm shared
---@param entity Entity
---@return table[] segments Each `{ id, name, items }`.
function WHEEL:GetSegments(entity)
    local result = {}

    for i = 1, #self.segments do
        local segment = self.segments[i]
        local items = {}

        for k = 1, #segment.items do
            local item = segment.items[k]
            if ( hook.Run("CanPlayerSeeAction", entity, item) != false and self:ResolveSequence(entity, item) ) then
                items[#items + 1] = item
            end
        end

        if ( #items > 0 ) then
            result[#result + 1] = { id = segment.id, name = segment.name, items = items }
        end
    end

    local stanceSegment = self:BuildStanceSegment(entity)
    if ( stanceSegment ) then
        result[#result + 1] = stanceSegment
    end

    if ( !marauth.posing ) then return result end

    local categories = getPoseCategoryOrder()
    for i = 1, #categories do
        local category = marauth.posing.categories[categories[i]]
        local items = {}

        for k = 1, #category.variants do
            local item = buildPoseItem(entity, category.id, category.variants[k])
            if ( item ) then
                items[#items + 1] = item
            end
        end

        if ( #items > 0 ) then
            result[#result + 1] = { id = "pose." .. category.id, name = category.name, items = items }
        end
    end

    return result
end

--- Returns the registered actions of one kind, sorted by id, that an entity's model supports.
---@realm shared
---@param entity Entity
---@param kind string
---@return string[] ids
function WHEEL:GetAvailableIDs(entity, kind)
    local ids = {}

    for id, item in SortedPairs(self.items) do
        if ( item.kind == kind and self:ResolveSequence(entity, item) ) then
            ids[#ids + 1] = id
        end
    end

    return ids
end

--- Plays a gesture layer on a player in the current realm. The server calls it for hitboxes and broadcasts `actionwheel.gesture` so each client plays it too.
---@realm shared
---@param client Player
---@param sequence string Sequence name on the player's model.
function WHEEL:ApplyGesture(client, sequence)
    if ( !IsValid(client) ) then return end

    local sequenceID = client:LookupSequence(sequence)
    if ( sequenceID == -1 ) then return end

    client:AddVCDSequenceToGestureSlot(MARAUTH_ACTIONWHEEL_GESTURE_SLOT, sequenceID, 0, true)
end
