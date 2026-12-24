DEFINE_BASECLASS("marauth.create.step")

--- The clothing step (`marauth.create.step.outfit`): a preset row over the three garment slots. Presets are a shortcut rather than a mode: picking one fills every slot, and changing any single slot afterwards simply leaves no preset selected. Every garment tile previews the whole outfit with that one slot swapped, so a shirt is judged against the trousers it will actually be worn with.
---@class marauth.create.step.outfit : marauth.create.step
local PANEL = {}

PANEL.framing = "body"

-- Headings for the offered slots. Kept beside the step rather than in config because the step is the only thing that needs them; what is actually offered per slot comes from the items themselves.
local SLOT_LABELS = {
    [MARAUTH_APPAREL_TORSO] = "character.outfit.shirt",
    [MARAUTH_APPAREL_LEGS] = "character.outfit.trousers",
    [MARAUTH_APPAREL_FEET] = "character.outfit.footwear",
}

-- Per-slot tile crops, so a shoe is not previewed at chest height.
local SLOT_FRAMES = {
    [MARAUTH_APPAREL_TORSO] = { pos = Vector(58, 0, 52), look = Vector(0, 0, 50), fov = 22 },
    [MARAUTH_APPAREL_LEGS] = { pos = Vector(58, 0, 28), look = Vector(0, 0, 26), fov = 24 },
    [MARAUTH_APPAREL_FEET] = { pos = Vector(46, 0, 12), look = Vector(0, 0, 8), fov = 22 },
}

-- Whole-body crop for the preset tiles, which are judged as a complete outfit rather than as one garment.
local PRESET_FRAME = { pos = Vector(82, -12, 40), look = Vector(0, 0, 38), fov = 24 }

--- Returns the position of the first entry in `list` that satisfies `predicate`, or nil.
---@realm client
---@param list table Array to search.
---@param predicate fun(item: any): boolean Test applied to each entry.
---@return number|nil index
local function indexWhere(list, predicate)
    for i = 1, #list do
        if ( predicate(list[i]) ) then return i end
    end

    return nil
end

--- Builds the preset row, one section per garment slot, and the note shown when the schema offers no starting garments.
---@realm client
function PANEL:Build()
    self.presetSection, self.presetRow = self:AddTileSection(marauth.language:Get("character.outfit.presets"), {
        body = marauth.language:Get("character.outfit.presetshelp"),
        min = 18,
        max = 26,
    })
    self.presetRow:SetOnPick(function(preset) self:PickPreset(preset) end)

    self.slots = {}
    for i = 1, #MARAUTH_CREATION_OUTFIT_SLOTS do
        local slotKey = MARAUTH_CREATION_OUTFIT_SLOTS[i]
        local label = SLOT_LABELS[slotKey]
        local section, row = self:AddTileSection(label and marauth.language:Get(label) or slotKey, { min = 18, max = 26 })

        row:SetOnPick(function(definition) self:PickGarment(slotKey, definition.id) end)

        self.slots[i] = { slot = slotKey, section = section, row = row }
    end

    self.note = vgui.Create("marauth.text", self)
    self.note:Dock(TOP)
    self.note:SetFont("marauth.ui.body")
    self.note:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.note:SetText(marauth.language:Get("character.outfit.none"))
    self.note:SetWrap(true)
    self.note:SetAutoStretchVertical(true)
    self.note:SetVisible(false)
end

--- Rebuilds the rows whose offerings changed, re-dresses every tile against the current look, and re-reads the selections. Shows the note instead when no preset and no garment is on offer.
---@realm client
function PANEL:Refresh()
    local session = self:GetSession()
    if ( !istable(session) ) then return end

    self:RefreshPresets(session)
    self:RefreshSlots(session)

    self.note:SetVisible(!self:HasOfferings())

    self:InvalidateLayout()
end

--- True when the schema offers at least one preset or one garment for any slot.
---@realm client
---@return boolean
function PANEL:HasOfferings()
    if ( marauth.character:GetOutfitPresets()[1] != nil ) then return true end

    for i = 1, #self.slots do
        if ( marauth.character:GetCreationOutfits(self.slots[i].slot)[1] != nil ) then return true end
    end

    return false
end

--- Rebuilds the preset row. Hidden when the schema declares no presets, or when every one it declares names a garment that is no longer offered.
---@realm client
---@param session table The creation session.
function PANEL:RefreshPresets(session)
    local presets = marauth.character:GetOutfitPresets()

    self.presetSection:SetShown(presets[1] != nil)

    if ( !marauth.create:SameList(self.presetRow:GetSource(), presets) ) then
        self.presetRow:SetSource(presets, function(tile, preset)
            self:FrameTile(tile, PRESET_FRAME)
            tile:SetTooltip(marauth.language:Translate(preset.description or preset.name or preset.id))
            tile:SetCaption(marauth.typography.Upper(marauth.language:Translate(preset.name or preset.id)))

            marauth.create:Dress(tile.model, session, { outfit = preset.outfit })
        end)
    else
        for i = 1, #presets do
            local tile = self.presetRow:GetTile(i)
            if ( IsValid(tile) ) then
                marauth.create:Dress(tile.model, session, { outfit = presets[i].outfit })
            end
        end
    end

    self.presetRow:SetSelectedIndex(indexWhere(presets, function(preset) return preset.id == session.presetID end))
end

--- Rebuilds or re-dresses each garment row, hiding any slot the schema offers nothing for.
---@realm client
---@param session table The creation session.
function PANEL:RefreshSlots(session)
    for i = 1, #self.slots do
        local entry = self.slots[i]
        local offered = marauth.character:GetCreationOutfits(entry.slot)

        entry.section:SetShown(offered[1] != nil)

        if ( !marauth.create:SameList(entry.row:GetSource(), offered) ) then
            entry.row:SetSource(offered, function(tile, definition)
                self:FrameTile(tile, SLOT_FRAMES[entry.slot])
                tile:SetTooltip(marauth.language:Translate(definition.name or definition.id))

                marauth.create:Dress(tile.model, session, { outfit = self:OutfitWith(session, entry.slot, definition.id) })
            end)
        else
            for j = 1, #offered do
                local tile = entry.row:GetTile(j)
                if ( IsValid(tile) ) then
                    marauth.create:Dress(tile.model, session, { outfit = self:OutfitWith(session, entry.slot, offered[j].id) })
                end
            end
        end

        entry.row:SetSelectedIndex(indexWhere(offered, function(definition) return definition.id == session.outfit[entry.slot] end))
    end
end

--- Returns the session's outfit with one slot swapped, so a tile previews its candidate as part of the whole set rather than on a bare body.
---@realm client
---@param session table The creation session.
---@param slotKey string The slot being varied.
---@param id string The candidate garment id.
---@return table outfit
function PANEL:OutfitWith(session, slotKey, id)
    local outfit = table.Copy(session.outfit or {})
    outfit[slotKey] = id

    return outfit
end

--- Gives a tile a model preview on the supplied crop.
---@realm client
---@param tile Panel The tile to frame.
---@param frame table `{ pos = Vector, look = Vector, fov = number }`.
function PANEL:FrameTile(tile, frame)
    local model = tile:SetModelContent()
    if ( !istable(frame) ) then return end

    model:SetCamPos(frame.pos)
    model:SetLookAt(frame.look)
    model:SetFOV(frame.fov)
end

--- Applies a preset to every slot at once.
---@realm client
---@param preset table The chosen preset definition.
function PANEL:PickPreset(preset)
    self:Commit(function(session)
        marauth.create:ApplyPreset(session, preset)
    end)
end

--- Sets one slot's garment. Whether a preset is still selected afterwards is decided by the session normaliser, which re-lights a preset only when the whole set still matches it.
---@realm client
---@param slotKey string The slot being set.
---@param id string The chosen garment id.
function PANEL:PickGarment(slotKey, id)
    self:Commit(function(session)
        session.outfit[slotKey] = id
    end)
end

vgui.Register("marauth.create.step.outfit", PANEL, "marauth.create.step")

marauth.create:RegisterStep({
    id = "outfit",
    order = 30,
    panel = "marauth.create.step.outfit",
    title = "@character.outfit.tab",
    IsAvailable = function(session)
        if ( !istable(session) ) then return true end

        local faction = marauth.create:GetFaction(session)

        return !( istable(faction) and faction.bNoOutfit )
    end,
})
