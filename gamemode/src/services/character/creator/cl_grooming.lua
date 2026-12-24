DEFINE_BASECLASS("marauth.stack")

--- The hair, facial-hair and hair-colour pickers as one reusable block (`marauth.create.grooming`). Hosted by the creator's grooming step against a pending session and by the barber against a live character, so the two can never drift: the styles offered, the head framing and the tint all come from here.
---@class marauth.create.grooming : marauth.stack
---@realm client

-- Head crop used by the style tiles. Tight enough that a hairline is legible at tile size, which is the whole point of previewing a style rather than naming it.
local HEAD_POS = Vector(38, 0, 68)
local HEAD_LOOK = Vector(0, 0, 68)
local HEAD_FOV = 12

local PANEL = {}

AccessorFunc(PANEL, "fnChange", "OnChange")

--- Builds the three sections. Rows start empty; `SetContext` is what fills them.
---@realm client
function PANEL:Init()
    BaseClass.Init(self)

    self.look = { model = MARAUTH_CREATE_FALLBACK_MODEL }
    self.style = {}

    self.hairSection, self.hairRow = self:BuildStyleSection(marauth.language:Get("character.grooming.hair"))
    self.beardSection, self.beardRow = self:BuildStyleSection(marauth.language:Get("character.grooming.beard"))
    self.colorSection, self.colorRow = self:BuildColorSection()
end

--- Creates one head-preview section and its row.
---@realm client
---@param title string Section header.
---@return Panel section, Panel row
function PANEL:BuildStyleSection(title)
    local section = vgui.Create("marauth.form.section", self)
    section:Dock(TOP)
    section:DockMargin(0, 0, 0, ScreenScale(6))
    section:SetTitle(title)

    local row = section:Add("marauth.tile.row")
    row:SetTileRange(20, 24)

    return section, row
end

--- Creates the flat-swatch colour section and its row. A swatch reads the colour faster than a tinted head crop does, and the two style rows already show the selected tint in place.
---@realm client
---@return Panel section, Panel row
function PANEL:BuildColorSection()
    local section = vgui.Create("marauth.form.section", self)
    section:Dock(TOP)
    section:DockMargin(0, 0, 0, ScreenScale(6))
    section:SetTitle(marauth.language:Get("character.grooming.haircolour"))

    local row = section:Add("marauth.tile.row")
    row:SetTileRange(8, 10)
    row:SetOnPick(function(color) self:PickColor(color) end)

    return section, row
end

--- Points the block at a look and a style. The look supplies the head the crops render; the style supplies the current picks. `onChange` is called with the new style every time a pick moves.
---@realm client
---@param look table A creation session, or any table carrying `model`, `gender` and `faction`.
---@param style table `{ hair, beard, hairColor }`.
---@param onChange? fun(style: table) Called after every pick.
function PANEL:SetContext(look, style, onChange)
    self.look = istable(look) and look or self.look
    self.style = istable(style) and style or {}

    if ( isfunction(onChange) ) then
        self:SetOnChange(onChange)
    end

    self:Refresh()
end

--- Returns the current picks, projected onto what is actually on offer: a field the model has no styles for comes back nil rather than stale, because both the creation validator and the barber's own validator refuse a value for a choice that does not exist.
---@realm client
---@return table style `{ hair, beard, hairColor }`.
function PANEL:GetStyle()
    local hairStyles = marauth.create:GetHairStyles(self.look)
    local beardStyles = marauth.create:GetBeardStyles(self.look)
    local colors = marauth.create:GetHairColors()

    local style = {}

    if ( hairStyles[1] != nil ) then style.hair = self.style.hair end
    if ( beardStyles[1] != nil ) then style.beard = self.style.beard end

    if ( colors[1] != nil and ( style.hair != nil or style.beard != nil ) ) then
        style.hairColor = self.style.hairColor
    end

    return style
end

--- Rebuilds whichever rows the offered lists have changed for, re-dresses the rest, and hides any section the current model cannot actually render. A model the config lists styles for but which carries no matching bodygroup shows no row: the value is still carried, there is simply nothing to look at.
---@realm client
function PANEL:Refresh()
    local hairStyles = marauth.create:CanShowHair(self.look) and marauth.create:GetHairStyles(self.look) or {}
    local beardStyles = marauth.create:CanShowBeard(self.look) and marauth.create:GetBeardStyles(self.look) or {}
    local colors = marauth.create:GetHairColors()

    self.hairSection:SetShown(hairStyles[1] != nil)
    self.beardSection:SetShown(beardStyles[1] != nil)
    self.colorSection:SetShown(colors[1] != nil and ( hairStyles[1] != nil or beardStyles[1] != nil ))

    self:SyncStyleRow(self.hairRow, hairStyles, "hair")
    self:SyncStyleRow(self.beardRow, beardStyles, "beard")
    self:SyncColorRow(colors)

    self:InvalidateLayout()
end

--- Repopulates a style row when the offered list has changed and re-dresses it when only the picks have, so clicking a style costs bodygroup writes rather than a rebuilt tile per style.
---@realm client
---@param row Panel The row to sync.
---@param styles table Offered style values.
---@param field string Session field the row writes: `hair` or `beard`.
function PANEL:SyncStyleRow(row, styles, field)
    if ( !marauth.create:SameList(row:GetSource(), styles) ) then
        row:SetOnPick(function(value) self:PickStyle(field, value) end)

        row:SetSource(styles, function(tile, value)
            local model = tile:SetModelContent()
            model:SetCamPos(HEAD_POS)
            model:SetLookAt(HEAD_LOOK)
            model:SetFOV(HEAD_FOV)

            self:DressStyleTile(tile, field, value)
        end)
    else
        for i = 1, #styles do
            self:DressStyleTile(row:GetTile(i), field, styles[i])
        end
    end

    row:SetSelectedValue(self.style[field])
end

--- Dresses one style tile: the current look with just this row's field varied, so the tile answers "what would this style look like on the head I have" rather than showing a stranger.
---@realm client
---@param tile Panel|nil The tile to dress.
---@param field string Session field the row varies.
---@param value number The candidate style value.
function PANEL:DressStyleTile(tile, field, value)
    if ( !IsValid(tile) or !IsValid(tile.model) ) then return end

    marauth.create:Dress(tile.model, self.look, {
        hair = field == "hair" and value or self.style.hair,
        beard = field == "beard" and value or self.style.beard,
        hairColor = self.style.hairColor,
    })
end

--- Repopulates the swatch row only when the palette itself has changed; a colour pick just moves the selection.
---@realm client
---@param colors table Offered palette colours.
function PANEL:SyncColorRow(colors)
    if ( !marauth.create:SameList(self.colorRow:GetSource(), colors) ) then
        self.colorRow:SetSource(colors, function(tile, color)
            tile:SetSwatch(color)
        end)
    end

    self.colorRow:SetSelectedValue(self:FindColor(colors))
end

--- Returns the palette entry matching the current tint by component, since the stored colour is never the same table the palette holds.
---@realm client
---@param colors table Offered palette colours.
---@return Color|nil match
function PANEL:FindColor(colors)
    local current = marauth.appearance:ToColor(self.style.hairColor)
    if ( !current ) then return nil end

    for i = 1, #colors do
        local candidate = colors[i]
        if ( candidate.r == current.r and candidate.g == current.g and candidate.b == current.b ) then
            return candidate
        end
    end

    return nil
end

--- Records a style pick and reports it. Both rows are re-dressed because they crop the same head, so a mismatched hairline between them would read as a bug.
---@realm client
---@param field string Session field: `hair` or `beard`.
---@param value number The chosen style value.
function PANEL:PickStyle(field, value)
    self.style[field] = value

    self:Refresh()
    self:ReportChange()
end

--- Records a colour pick and reports it. The tint goes on hair and beard alike, since both share one material proxy.
---@realm client
---@param color Color The chosen palette colour.
function PANEL:PickColor(color)
    self.style.hairColor = color

    self:Refresh()
    self:ReportChange()
end

--- Hands the current style to whatever is hosting the block.
---@realm client
function PANEL:ReportChange()
    local callback = self:GetOnChange()
    if ( !isfunction(callback) ) then return end

    callback(self:GetStyle())
end

vgui.Register("marauth.create.grooming", PANEL, "marauth.stack")
