--- A row of `marauth.tile` cells that lays itself out (`marauth.tile.row`). Tiles are positioned rather than docked because Derma's dock solver cannot wrap a line, and wrapping is what keeps a 25-swatch palette or a 16-style hair list legible in a half-width column instead of shrinking every tile to a smear. The row measures in its own `PerformLayout`, where its width is settled, and only pushes a new height to its parent when the height actually changed, so the pass converges instead of looping.
---@class marauth.tile.row : Panel
---@field tiles table Array of the `marauth.tile` panels currently built.
local PANEL = {}

-- Wrapping square grid: the default, used by model, face, hair, beard, garment and swatch rows.
MARAUTH_TILE_ROW_GRID = "grid"
-- Single line of equal-width cells filling the row: used where the choices are short labels rather than pictures, such as eye colour.
MARAUTH_TILE_ROW_STRIP = "strip"

AccessorFunc(PANEL, "sMode", "Mode", FORCE_STRING)
AccessorFunc(PANEL, "fnBuild", "Build")
AccessorFunc(PANEL, "fnPick", "OnPick")

--- Initialises an empty grid row with the framework's default tile sizing.
---@realm client
function PANEL:Init()
    self.tiles = {}
    self.source = {}
    self.layoutHeight = -1

    self:SetMode(MARAUTH_TILE_ROW_GRID)
    self:SetTileRange(16, 24)
    self:SetSpacing(1)
end

--- Sets the smallest and largest a tile may become, in unscaled units. The row wraps onto another line rather than letting a tile fall below the minimum, and never grows one past the maximum.
---@realm client
---@param min number Smallest tile edge, before `ScreenScale`.
---@param max number Largest tile edge, before `ScreenScale`.
function PANEL:SetTileRange(min, max)
    self.minTile = ScreenScale(min)
    self.maxTile = ScreenScale(max)
end

--- Sets the gap between tiles, in unscaled units.
---@realm client
---@param spacing number Gap, before `ScreenScale`.
function PANEL:SetSpacing(spacing)
    self.spacing = ScreenScale(spacing)
end

--- Removes every tile the row currently holds.
---@realm client
function PANEL:ClearTiles()
    for i = 1, #self.tiles do
        if ( IsValid(self.tiles[i]) ) then
            self.tiles[i]:Remove()
        end
    end

    self.tiles = {}
end

--- Points the row at a list and rebuilds it. `build` dresses each freshly created tile; the row itself only handles the frame, the value and the click.
---@realm client
---@param list table Array of items to build a tile for.
---@param build? fun(tile: Panel, item: any, index: number) Dresses one tile. Defaults to whatever `SetBuild` was given.
function PANEL:SetSource(list, build)
    self.source = istable(list) and list or {}

    if ( isfunction(build) ) then
        self:SetBuild(build)
    end

    self:Repopulate()
end

--- Returns the item list the row was last given.
---@realm client
---@return table items
function PANEL:GetSource()
    return self.source
end

--- Returns the tile at `index`, or nil when the row holds none there.
---@realm client
---@param index number 1-based tile index.
---@return Panel|nil tile
function PANEL:GetTile(index)
    local tile = self.tiles[index]

    return IsValid(tile) and tile or nil
end

--- Returns how many tiles the row currently holds.
---@realm client
---@return number count
function PANEL:GetTileCount()
    return #self.tiles
end

--- Rebuilds every tile from the current source. Deliberately not named `Rebuild`: Derma calls a handful of reserved method names on panels mid-layout, and a row is cheap enough to rebuild that the collision is not worth risking.
---@realm client
function PANEL:Repopulate()
    self:ClearTiles()

    local build = self:GetBuild()

    for i = 1, #self.source do
        local item = self.source[i]

        local tile = vgui.Create("marauth.tile", self)
        tile:SetValue(item)
        tile.DoClick = function() self:PickIndex(i) end

        if ( isfunction(build) ) then
            build(tile, item, i)
        end

        self.tiles[i] = tile
    end

    self.layoutHeight = -1
    self:InvalidateLayout()
end

--- Marks the tile at `index` as the selection and clears the rest. Does not fire the pick callback, so a caller can reflect an externally decided selection.
---@realm client
---@param index number 1-based tile index.
function PANEL:SetSelectedIndex(index)
    self.selectedIndex = index

    for i = 1, #self.tiles do
        if ( IsValid(self.tiles[i]) ) then
            self.tiles[i]:SetSelected(i == index)
        end
    end
end

--- Marks whichever tile carries `value` as the selection, comparing by the value the tile was built with. Clears the selection when no tile matches.
---@realm client
---@param value any The value to look for.
function PANEL:SetSelectedValue(value)
    for i = 1, #self.tiles do
        if ( IsValid(self.tiles[i]) and self.tiles[i]:GetValue() == value ) then
            self:SetSelectedIndex(i)
            return
        end
    end

    self:SetSelectedIndex(nil)
end

--- Returns the currently selected tile's source item, or nil when nothing is selected.
---@realm client
---@return any|nil item
function PANEL:GetSelectedItem()
    return self.selectedIndex and self.source[self.selectedIndex] or nil
end

--- Handles a click on the tile at `index`: marks it selected, then hands the item to the pick callback.
---@realm client
---@param index number 1-based tile index.
function PANEL:PickIndex(index)
    self:SetSelectedIndex(index)

    local pick = self:GetOnPick()
    if ( !isfunction(pick) ) then return end

    pick(self.source[index], index)
end

--- Positions the tiles and, in grid mode, resizes the row to whatever the wrapped lines need. The parent is only invalidated when the height moved, so repeated passes settle rather than ping-ponging.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    if ( width < 1 ) then return end

    if ( self:GetMode() == MARAUTH_TILE_ROW_STRIP ) then
        self:LayoutStrip(width, height)
        return
    end

    self:LayoutGrid(width)
end

--- Lays the tiles out as a wrapping square grid. Once the line count is known the tiles-per-line is recomputed from it, so sixteen tiles over two lines come out as eight and eight rather than fifteen and one.
---@realm client
---@param width number Width available to the row.
function PANEL:LayoutGrid(width)
    local count = #self.tiles
    if ( count < 1 ) then
        self:ApplyHeight(0)
        return
    end

    local spacing = self.spacing
    local perLine = math.Clamp(math.floor((width + spacing) / (self.minTile + spacing)), 1, count)
    local lines = math.ceil(count / perLine)
    perLine = math.ceil(count / lines)

    local size = math.min(math.floor((width - spacing * (perLine - 1)) / perLine), self.maxTile)

    for i = 1, count do
        local tile = self.tiles[i]
        if ( IsValid(tile) ) then
            tile:SetSize(size, size)
            tile:SetPos(( ( i - 1 ) % perLine ) * ( size + spacing ), math.floor(( i - 1 ) / perLine) * ( size + spacing ))
        end
    end

    self:ApplyHeight(lines * size + ( lines - 1 ) * spacing)
end

--- Lays the tiles out as one line of equal-width cells filling the row, leaving the row's height to the caller.
---@realm client
---@param width number Width available to the row.
---@param height number The row's own height.
function PANEL:LayoutStrip(width, height)
    local count = #self.tiles
    if ( count < 1 ) then return end

    local spacing = self.spacing
    local size = math.floor((width - spacing * (count - 1)) / count)

    for i = 1, count do
        local tile = self.tiles[i]
        if ( IsValid(tile) ) then
            tile:SetSize(size, height)
            tile:SetPos(( i - 1 ) * ( size + spacing ), 0)
        end
    end
end

--- Applies a computed height, telling the parent to re-measure only when the value actually moved.
---@realm client
---@param height number The height the row needs.
function PANEL:ApplyHeight(height)
    if ( self.layoutHeight == height ) then return end

    self.layoutHeight = height
    self:SetTall(height)

    local parent = self:GetParent()
    if ( IsValid(parent) ) then
        parent:InvalidateLayout()
    end
end

vgui.Register("marauth.tile.row", PANEL, "Panel")
