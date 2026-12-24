DEFINE_BASECLASS("marauth.create.step")

--- The body step (`marauth.create.step.appearance`): gender, model, eye colour, face and, on a model that offers it, bust size. Gender leads because it decides which model pool the rest of the step is drawn from, and eye colour precedes the face because on a model set that paints the iris into the skin, the colour decides which faces are on offer at all.
---@class marauth.create.step.appearance : marauth.create.step
local PANEL = {}

PANEL.framing = "body"

-- Upper-body crop used by the model and face tiles: close enough that two faces are told apart, wide enough that a body swap still reads.
local TILE_POS = Vector(60, 0, 64)
local TILE_LOOK = Vector(0, 0, 64)
local TILE_FOV = 20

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

--- Builds the six sections.
---@realm client
function PANEL:Build()
    self.genderSection, self.genderRow = self:AddTileSection(marauth.language:Get("character.body.gender"), { min = 13, max = 16 })
    self.genderRow:SetOnPick(function(gender) self:Commit(function(session) session.gender = gender end) end)

    self.modelSection, self.modelRow = self:AddTileSection(marauth.language:Get("character.body.model"), { min = 16, max = 20 })
    self.modelRow:SetOnPick(function(model) self:Commit(function(session) session.model = model end) end)

    self.eyeSection, self.eyeRow = self:AddTileSection(marauth.language:Get("character.body.eyecolour"), { mode = MARAUTH_TILE_ROW_STRIP, tall = 11 })
    self.eyeRow:SetOnPick(function(entry) self:Commit(function(session) session.eyeColor = entry.id end) end)

    self.faceSection, self.faceRow = self:AddTileSection(marauth.language:Get("character.body.face"), { min = 16, max = 28 })
    self.faceRow:SetOnPick(function(_, index) self:Commit(function(session) session.facePosition = index end) end)

    self.bustSection = self:AddSection(marauth.language:Get("character.body.bust"), marauth.language:Get("character.body.busthelp"))
    self.bustSlider = self.bustSection:Add("marauth.kit.slider")
    self.bustSlider:SetTall(ScreenScale(10))
    self.bustSlider:SetRange(MARAUTH_APPEARANCE_BUST_MIN, MARAUTH_APPEARANCE_BUST_MAX, MARAUTH_APPEARANCE_BUST_STEP, 2)

    self.bustSlider.OnValueChanged = function(_, value)
        self:Commit(function(session) session.bust = value end)
    end

    self:BuildEyesight()
end

--- Builds the eyesight opt-in. It sits on the body step because this step always shows, while a faction can skip the Hair and Clothing steps, and because opting in commits the character to keeping a pair of glasses rather than merely to a look.
---@realm client
function PANEL:BuildEyesight()
    self.eyesightSection = self:AddSection(marauth.language:Get("character.outfit.eyesight"), marauth.language:Get("character.outfit.eyesighthelp"))

    local holder = self.eyesightSection:Add("Panel")
    holder:SetTall(ScreenScale(18))

    self.glasses = vgui.Create("marauth.tile", holder)
    self.glasses:Dock(LEFT)
    self.glasses:SetWide(ScreenScale(18))
    self.glasses:SetIcon(MARAUTH_MATERIAL_ICON_SUNGLASSES)
    self.glasses:SetTooltip(marauth.language:Get("character.outfit.glasses"))
    self.glasses.DoClick = function() self:ToggleGlasses() end
end

--- Flips the eyesight opt-in.
---@realm client
function PANEL:ToggleGlasses()
    self:Commit(function(session)
        session.bWearsGlasses = session.bWearsGlasses != true
    end)
end

--- Rebuilds whichever rows the offered lists have changed for, re-dresses the model previews so every tile wears the current look, and re-reads the selections.
---@realm client
function PANEL:Refresh()
    local session = self:GetSession()
    if ( !istable(session) ) then return end

    self:RefreshGender(session)
    self:RefreshModels(session)
    self:RefreshEyeColors(session)
    self:RefreshFaces(session)
    self:RefreshBust(session)

    self.glasses:SetSelected(session.bWearsGlasses == true)

    self:InvalidateLayout()
end

--- Shows the bust slider only on a model with an adjustable bust, and re-reads its value unless the thumb is mid-drag, where writing back the committed value would fight the cursor.
---@realm client
---@param session table The creation session.
function PANEL:RefreshBust(session)
    self.bustSection:SetShown(session.bust != nil)

    if ( session.bust != nil and !self.bustSlider:IsDragging() ) then
        self.bustSlider:SetValue(session.bust, true)
    end
end

--- Builds the gender row once and hides it entirely on a faction that offers a single body pool, where the choice would be inert.
---@realm client
---@param session table The creation session.
function PANEL:RefreshGender(session)
    local order = marauth.create:GetGenderOrder(marauth.create:GetFaction(session))

    self.genderSection:SetShown(#order > 1)

    if ( !marauth.create:SameList(self.genderRow:GetSource(), order) ) then
        self.genderRow:SetSource(order, function(tile, id)
            local meta = marauth.create.genderMeta[id]

            tile:SetGlyph(meta and meta.icon or "?")
            tile:SetTooltip(marauth.language:Translate(meta and meta.label or id))
        end)
    end

    self.genderRow:SetSelectedValue(session.gender)
end

--- Rebuilds the model row when the gender changed and re-dresses it otherwise, so a tile always shows the body wearing the hair, tint and outfit already chosen.
---@realm client
---@param session table The creation session.
function PANEL:RefreshModels(session)
    local models = marauth.create:GetModels(session)

    if ( !marauth.create:SameList(self.modelRow:GetSource(), models) ) then
        self.modelRow:SetSource(models, function(tile, model)
            self:FrameTile(tile)
            marauth.create:Dress(tile.model, session, { model = model })
        end)
    else
        for i = 1, #models do
            local tile = self.modelRow:GetTile(i)
            if ( IsValid(tile) ) then
                marauth.create:Dress(tile.model, session, { model = models[i] })
            end
        end
    end

    self.modelRow:SetSelectedValue(session.model)
end

--- Builds the eye-colour row. Labelled rather than previewed: at the zoom the creator frames the body an iris is a couple of pixels, so a swatch or a head crop would read as noise where the name does not. Hidden entirely when the schema declares no eye colours.
---@realm client
---@param session table The creation session.
function PANEL:RefreshEyeColors(session)
    local colors = marauth.appearance:GetEyeColors()

    self.eyeSection:SetShown(colors[1] != nil)

    if ( !marauth.create:SameList(self.eyeRow:GetSource(), colors) ) then
        self.eyeRow:SetSource(colors, function(tile, entry)
            tile:SetGlyph(marauth.typography.LetterSpace(marauth.language:Translate(entry.name or entry.id)), "marauth.ui.action")
        end)
    end

    self.eyeRow:SetSelectedIndex(indexWhere(colors, function(entry) return entry.id == session.eyeColor end))
end

--- Rebuilds the face row when the model or the eye colour changed, since either moves which faces are on offer, and re-dresses it otherwise.
---@realm client
---@param session table The creation session.
function PANEL:RefreshFaces(session)
    local skins = marauth.create:GetSkins(session)

    self.faceSection:SetShown(#skins > 1)

    if ( !marauth.create:SameList(self.faceRow:GetSource(), skins) ) then
        self.faceRow:SetSource(skins, function(tile, skin)
            self:FrameTile(tile)
            marauth.create:Dress(tile.model, session, { skin = skin })
        end)
    else
        for i = 1, #skins do
            local tile = self.faceRow:GetTile(i)
            if ( IsValid(tile) ) then
                marauth.create:Dress(tile.model, session, { skin = skins[i] })
            end
        end
    end

    self.faceRow:SetSelectedIndex(session.facePosition)
end

--- Gives a tile a model preview framed on the upper body.
---@realm client
---@param tile Panel The tile to frame.
function PANEL:FrameTile(tile)
    local model = tile:SetModelContent()
    model:SetCamPos(TILE_POS)
    model:SetLookAt(TILE_LOOK)
    model:SetFOV(TILE_FOV)
end

vgui.Register("marauth.create.step.appearance", PANEL, "marauth.create.step")

marauth.create:RegisterStep({
    id = "appearance",
    order = 10,
    panel = "marauth.create.step.appearance",
    title = "@character.body.tab",
})
