--- Reusable backpack-grid panel. Renders an `Inventory` instance's items map as a field of corner ticks with each item floating on it, plus the drag preview and drop dispatch. Empty cells are painted, not built: the grid itself takes clicks and drops on empty ground, so a refresh only ever touches the panels of items that exist. The composer (`marauth.inventory`) uses one for the player's own bag; container / storage / trade UIs can drop in additional instances and re-bind them to other inventories.
--
-- Stacking: items of the same class sharing `(x, y)` are collapsed into one slot panel with a count badge. The `bottomRowID` of a stack is what drag-drop and selection key off of; the rest of the rows in the stack ride along on Move (the class entries with matching `(x, y)` get repositioned together by the server when one is moved).
--
-- Configuration knobs: `SetInventory(inv)`: bind a backing inventory (required). `SetOriginKind("backpack" | "container")`: origin kind tag for slot panels. Defaults to "backpack". `SetDropEnabled(bool)`: register the grid as a drag-drop receiver. Defaults to true. `SetSlotSizeOverride(size)`: pin the cell size instead of fitting it to the panel. `SetSelectedInstanceID(id)`: visually highlight the stack whose anchor row id matches. `SetOnSlotSelected(fn)`: fn(grid, origin) on slot click. `SetOnEmptyClick(fn)`: fn(grid) on empty-cell click. `SetOnDrop(fn)`: fn(grid, dragged) replaces default Move/Unequip/Unwear dispatch. `SetAcceptFilter(fn)`: fn(definition, origin) returning false paints a foreign drop as refused.
---@realm client

local kit = marauth.kit

local PANEL = {}

--- Damping rate items slide between cells at when the server moves them, and the drop preview follows the cursor at. Frame-rate independent, see `marauth.kit.Damp`.
local SLOT_MOVE_RATE = 22

--- Closest an item gets to its cell, in pixels, before it is snapped onto it.
local SLOT_SNAP_DISTANCE = 0.5

--- Alpha of the corner ticks that mark out the grid.
local TICK_ALPHA = 46

function PANEL:Init()
    self.boundInventory = nil
    self.originKind     = "backpack"
    self.dropEnabled    = true
    self.dragHover      = nil
    self.dragHoverFrame = 0
    self.lastSlotSize   = 0
    self.slotSizeOverride = nil
    self.selectedInstanceID = nil
    self.previewFrac    = 0

    self.onSlotSelected = nil
    self.onEmptyClick   = nil
    self.onDrop         = nil
    self.onDoubleClick  = nil
    self.acceptFilter   = nil

    self.stackPanels  = {}
    self.movingPanels = {}

    local outer = self
    self:Receiver(MARAUTH_INVENTORY_DRAG_CHANNEL, function(_, dragged, dropped)
        if ( !outer.dropEnabled ) then return end

        outer:UpdateDragHover(dragged)

        if ( dropped ) then
            outer.dragHover = nil
            outer:HandleDrop(dragged)
        end
    end)
end

--- Bind the grid to an inventory. When the inventory's id changes (different logical inventory: character switch, container swap), nukes all panels and starts fresh. When the id matches (the typical inventory.sync path that just reuses the same logical inventory with a new instance), keeps the panel cache so Refresh can diff against it.
---@realm client
---@param inventory table Inventory instance to bind (must carry an `items` map).
function PANEL:SetInventory(inventory)
    if ( !istable(inventory) or !istable(inventory.items) ) then return end

    if ( getmetatable(inventory) != marauth.inventory.meta ) then
        setmetatable(inventory, marauth.inventory.meta)
    end

    local oldID = istable(self.boundInventory) and self.boundInventory.id or nil
    local newID = inventory.id
    if ( oldID != newID ) then
        self:Clear()
        self.stackPanels  = {}
        self.movingPanels = {}
    end

    self.boundInventory = inventory
    self:Refresh()
end

--- Returns the inventory currently bound to the grid.
---@realm client
---@return table|nil inventory The bound inventory, or nil if none.
function PANEL:GetInventory()
    return self.boundInventory
end

--- Sets the origin kind tag stamped onto slot panels. Defaults to "backpack".
---@realm client
---@param kind string Origin kind, e.g. "backpack" or "container".
function PANEL:SetOriginKind(kind)
    self.originKind = isstring(kind) and kind or "backpack"
end

--- Toggles whether the grid registers as a drag-drop receiver. Defaults to enabled.
---@realm client
---@param enabled boolean Pass false to disable drop handling.
function PANEL:SetDropEnabled(enabled)
    self.dropEnabled = enabled != false
end

--- Sets the slot-click callback `fn(grid, origin)`. Pass nil to clear.
---@realm client
---@param fn function|nil Callback invoked with the grid and clicked slot origin.
function PANEL:SetOnSlotSelected(fn)
    self.onSlotSelected = isfunction(fn) and fn or nil
end

--- Sets the empty-cell click callback `fn(grid)`. Composers use it as a "deselect" gesture: clicking bare grid is the only way to dismiss a selection without picking another item. Pass nil to clear.
---@realm client
---@param fn function|nil Callback invoked with the grid when an unoccupied cell is clicked.
function PANEL:SetOnEmptyClick(fn)
    self.onEmptyClick = isfunction(fn) and fn or nil
end

--- Overrides the default drop dispatch with `fn(grid, dragged)`. Pass nil to clear.
---@realm client
---@param fn function|nil Callback replacing the default Move/Unequip/Unwear dispatch.
function PANEL:SetOnDrop(fn)
    self.onDrop = isfunction(fn) and fn or nil
end

--- Sets a filter `fn(definition, origin)` deciding whether an item dragged in from another grid or slot would be accepted here. Returning false paints the drag preview red; it is presentation only, the server still has the final say. Pass nil to clear.
---@realm client
---@param fn function|nil Filter returning false to mark the drop as refused.
function PANEL:SetAcceptFilter(fn)
    self.acceptFilter = isfunction(fn) and fn or nil
end

--- Overrides the default double-click dispatch with `fn(grid, origin)`. Pass nil to clear.
---@realm client
---@param fn function|nil Callback replacing the default double-click transfer dispatch.
function PANEL:SetOnDoubleClick(fn)
    self.onDoubleClick = isfunction(fn) and fn or nil
end

function PANEL:HandleSlotDoubleClick(slot)
    if ( self.onDoubleClick ) then
        return self.onDoubleClick(self, slot:GetOrigin())
    end
end

--- Sets the quick-transfer callback for occupied slots in this grid.
---@realm client
---@param fn function|nil Callback receiving the grid and slot origin, returning true when handled.
function PANEL:SetOnTransfer(fn)
    self.onTransfer = isfunction(fn) and fn or nil
end

--- Dispatches the configured transfer binding while leaving unhandled input to the slot's normal click and drag behavior.
---@realm client
---@param slot Panel Slot receiving the input.
---@param code number Pressed button code.
---@return boolean bHandled Whether the input requested a transfer.
function PANEL:HandleSlotTransfer(slot, code)
    if ( !self.onTransfer or code != marauth.option:Get("inventory.transferKey", MOUSE_RIGHT) ) then return false end

    return self.onTransfer(self, slot:GetOrigin()) == true
end

--- Highlights the stack whose anchor row id matches. Pass nil to clear.
---@realm client
---@param rowID number|nil Anchor row id to highlight, or nil to clear the selection.
function PANEL:SetSelectedInstanceID(rowID)
    self.selectedInstanceID = tonumber(rowID)

    for anchorID, panel in pairs(self.stackPanels or {}) do
        if ( IsValid(panel) and isfunction(panel.SetSelected) ) then
            panel:SetSelected(anchorID == self.selectedInstanceID)
        end
    end
end

function PANEL:Think()
    self:StepMovingPanels()

    if ( !istable(self.dragHover) ) then return end

    if ( !dragndrop.IsDragging() ) then
        self.dragHover = nil
        return
    end

    if ( FrameNumber() - (self.dragHoverFrame or 0) > 1 ) then
        self.dragHover = nil
    end
end

--- Sends a stack panel toward a cell position. It glides there over the next frames instead of jumping, which is how a move the server confirms reads as the item sliding into place.
---@realm client
---@param panel Panel Stack panel.
---@param x number Target x in grid pixels.
---@param y number Target y in grid pixels.
function PANEL:GlidePanel(panel, x, y)
    if ( !panel.glideX ) then
        panel.glidePosX, panel.glidePosY = panel:GetPos()
    end

    panel.glideX = x
    panel.glideY = y
    self.movingPanels[panel] = true
end

--- Advances every gliding stack panel one frame and drops the ones that have arrived. The position is tracked unrounded, since a panel only takes whole pixels and re-reading it would stall the last pixel short of the cell.
---@realm client
function PANEL:StepMovingPanels()
    for panel in pairs(self.movingPanels) do
        if ( !IsValid(panel) or !panel.glideX ) then
            self.movingPanels[panel] = nil
            continue
        end

        local nextX = kit.Damp(panel.glidePosX, panel.glideX, SLOT_MOVE_RATE)
        local nextY = kit.Damp(panel.glidePosY, panel.glideY, SLOT_MOVE_RATE)

        if ( math.abs(nextX - panel.glideX) < SLOT_SNAP_DISTANCE and math.abs(nextY - panel.glideY) < SLOT_SNAP_DISTANCE ) then
            nextX, nextY = panel.glideX, panel.glideY
            panel.glideX, panel.glideY = nil, nil
            self.movingPanels[panel] = nil
        end

        panel.glidePosX, panel.glidePosY = nextX, nextY
        panel:SetPos(math.Round(nextX), math.Round(nextY))
    end
end

--- Places a stack panel on a cell at once, cancelling any glide it was on.
---@realm client
---@param panel Panel Stack panel.
---@param x number
---@param y number
function PANEL:SnapPanel(panel, x, y)
    panel.glideX, panel.glideY = nil, nil
    self.movingPanels[panel] = nil
    panel:SetPos(x, y)
end

--- Computes the per-cell pixel size that fits the bound inventory's column/row count into the given rect, ignoring any override. Composers call this with an explicit rect to ask what the grid *would* fit before resizing it, which is how two grids negotiate a shared cell size without a resize round-trip.
---@realm client
---@param width? number Rect width in pixels; defaults to the panel's own width.
---@param height? number Rect height in pixels; defaults to the panel's own height.
---@return number size Cell size in pixels, or 0 when unavailable.
function PANEL:GetFittedSlotSize(width, height)
    local inventory = self.boundInventory
    if ( !istable(inventory) ) then return 0 end

    local w = tonumber(width) or self:GetWide()
    local h = tonumber(height) or self:GetTall()
    if ( w <= 0 or h <= 0 ) then return 0 end

    return math.min(w / inventory.width, h / inventory.height)
end

--- Pins the cell size to an explicit value instead of the natural fit. The composer uses this to make the player grid and an open container grid draw identically sized cells even though their column/row counts differ. Pass nil or a non-positive value to go back to fitting.
---@realm client
---@param size number|nil Cell size in pixels, or nil to clear the override.
function PANEL:SetSlotSizeOverride(size)
    local value = tonumber(size)
    if ( !value or value <= 0 ) then value = nil end
    if ( value ) then value = math.floor(value) end
    if ( self.slotSizeOverride == value ) then return end

    self.slotSizeOverride = value

    if ( istable(self.boundInventory) ) then
        self:Refresh()
    end
end

--- Computes the per-cell pixel size every renderer and drop calculation keys off. Returns the override when one is pinned, otherwise the natural fit. Returns 0 when no inventory is bound or the panel has no size yet.
---@realm client
---@return number size Cell size in pixels, or 0 when unavailable.
function PANEL:CalcSlotSize()
    if ( self.slotSizeOverride ) then
        if ( !istable(self.boundInventory) ) then return 0 end

        return self.slotSizeOverride
    end

    return self:GetFittedSlotSize()
end

--- Reports the pixel footprint the bound inventory's cells actually occupy inside the panel, which is smaller than the panel itself whenever the pane is wider than the column count needs. Callers centre headers and overlays on this rather than on the pane so they sit over the cells. Returns zeros while nothing is bound or the cell size isn't resolvable yet.
---@realm client
---@return number wide Width of the drawn cell block in pixels.
---@return number tall Height of the drawn cell block in pixels.
function PANEL:GetGridBounds()
    local inventory = self.boundInventory
    if ( !istable(inventory) ) then return 0, 0 end

    local slotSize = self:CalcSlotSize()
    if ( slotSize <= 0 ) then return 0, 0 end

    return slotSize * inventory.width, slotSize * inventory.height
end

--- Counts the cells the bound inventory's items cover and the cells it has, for the "used of total" caption over a grid.
---@realm client
---@return number used
---@return number total
function PANEL:GetCellUsage()
    local inventory = self.boundInventory
    if ( !istable(inventory) ) then return 0, 0 end

    local total = ( tonumber(inventory.width) or 0 ) * ( tonumber(inventory.height) or 0 )
    local free = isfunction(inventory.CountEmptyTiles) and inventory:CountEmptyTiles() or total

    return math.max(0, total - free), total
end

--- Returns the current cursor position translated into the grid's local pixel space.
---@realm client
---@return number x Local x in pixels.
---@return number y Local y in pixels.
function PANEL:CursorInGrid()
    return self:ScreenToLocal(gui.MouseX(), gui.MouseY())
end

local function readDragOrigin(dragged)
    local panel = istable(dragged) and dragged[1] or nil
    if ( !IsValid(panel) or !isfunction(panel.GetOrigin) ) then return nil, nil end

    return panel:GetOrigin(), panel
end

-- Group the items map into stacks keyed by (class, x, y). Each stack carries the anchor row id (lowest in the group), the class, the footprint from the registry, and the rows array. The renderer paints one slot panel per stack; mutators key off the anchor.
local function buildStacks(inventory)
    local groups = {}
    if ( !istable(inventory) or !istable(inventory.items) ) then return groups end

    for rowID, entry in pairs(inventory.items) do
        if ( !istable(entry) or !isstring(entry.class) ) then continue end

        local key = entry.class .. ":" .. tostring(entry.x) .. "," .. tostring(entry.y)
        local group = groups[key]
        if ( !group ) then
            local definition = marauth.item:Get(entry.class)
            group = {
                anchorID = rowID,
                class    = entry.class,
                x        = entry.x,
                y        = entry.y,
                width    = definition and (tonumber(definition.width)  or 1) or 1,
                height   = definition and (tonumber(definition.height) or 1) or 1,
                rows     = {},
            }
            groups[key] = group
        end

        if ( rowID < group.anchorID ) then group.anchorID = rowID end
        group.rows[#group.rows + 1] = rowID
    end

    local list = {}
    for _, group in pairs(groups) do
        list[#list + 1] = group
    end

    return list
end

-- Resolves the class a dragged origin is carrying. Grid cells and the character-row docks both stamp `class` onto their origin; the bridge-map lookup is the fallback for a dock cell whose origin predates that, and accepts either key form because the map arrives over the wire.
local function readDragClass(origin)
    local class = origin.class or origin.itemClass
    if ( isstring(class) ) then return class end

    local client = marauth.client
    local character = marauth.util:IsValidPlayer(client) and client:GetCharacter() or nil
    if ( !istable(character) or !istable(character.itemClasses) ) then return nil end

    local rowID = tonumber(origin.instanceID)
    if ( !rowID ) then return nil end

    local bridged = character.itemClasses[rowID] or character.itemClasses[tostring(rowID)]

    return isstring(bridged) and bridged or nil
end

-- True when a same-class stack already anchors the target cell, which the preview paints blue to read as "combines with this" rather than "lands here".
local function isStackingAt(inventory, gridX, gridY, class, excludeRowID)
    for rowID, entry in pairs(inventory.items) do
        if ( rowID == excludeRowID or !istable(entry) ) then continue end
        if ( entry.class == class and entry.x == gridX and entry.y == gridY ) then return true end
    end

    return false
end

--- Updates `self.dragHover` for the next PaintOver pass. Cursor is read fresh via CursorInGrid so preview and HandleDrop always agree. Every origin previews, not just this grid's own: an equipment / apparel dock, and the grid on the other side of a container view, all land in this grid by footprint the same way, so they all get to show the player where.
---@realm client
---@param dragged table The Receiver-supplied dragged-panels array.
function PANEL:UpdateDragHover(dragged)
    self.dragHoverFrame = FrameNumber()
    self.dragHover      = nil

    local inventory = self.boundInventory
    if ( !istable(inventory) or !istable(inventory.items) ) then return end

    local origin = readDragOrigin(dragged)
    if ( !istable(origin) ) then return end

    local slotSize = self:CalcSlotSize()
    if ( slotSize <= 0 ) then return end

    local bSameGrid = origin.kind == self.originKind
    local rowID = bSameGrid and tonumber(origin.instanceID) or nil

    local definition

    if ( bSameGrid ) then
        local entry
        entry, definition = inventory:GetItem(rowID)
        if ( !istable(entry) ) then return end
    else
        definition = marauth.item:Get(readDragClass(origin))
    end

    if ( !istable(definition) ) then return end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    local class  = definition.id

    local curX, curY = self:CursorInGrid()
    local gridX = math.Clamp(math.floor(curX / slotSize) + 1, 1, math.max(1, inventory.width  - width  + 1))
    local gridY = math.Clamp(math.floor(curY / slotSize) + 1, 1, math.max(1, inventory.height - height + 1))

    local valid = inventory:IsBackpackRectFree(gridX, gridY, width, height, rowID, class)
    if ( !bSameGrid and self.acceptFilter and self.acceptFilter(definition, origin) == false ) then
        valid = false
    end

    if ( bSameGrid ) then
        gridX = math.floor(curX / slotSize) + 1
        gridY = math.floor(curY / slotSize) + 1
        local source = inventory.items[rowID]
        local excludeSet, count = {}, 0
        local bSingle = marauth.inventory:IsDragModifierHeld()
        for id, entry in pairs(inventory.items) do
            if ( id == rowID or (!bSingle and istable(entry) and entry.class == source.class and entry.x == source.x and entry.y == source.y) ) then
                excludeSet[id] = true
                count = count + 1
            end
        end

        valid = inventory:IsBackpackRectFreeForStack(gridX, gridY, width, height, excludeSet, class, count)
        if ( !valid ) then
            local targetRows, targetX, targetY = inventory:GetStackSwap(rowID, gridX, gridY, bSingle)
            if ( targetRows ) then
                valid = true
                gridX, gridY = targetX, targetY
            end
        end
    end

    self.dragHover = {
        gridX   = gridX,
        gridY   = gridY,
        width   = width,
        height  = height,
        valid   = valid,
        combine = valid and isStackingAt(inventory, gridX, gridY, class, rowID),
    }
end

--- Paints the corner ticks that mark the grid out: a small cross at every cell corner, so the cells read as a field rather than as a wall of boxes. The crosses on the right and bottom edges would sit on the panel's border, where clipping cuts one of their strokes away, so those are pulled in by their own thickness and keep both strokes.
---@realm client
---@param width number
---@param height number
function PANEL:Paint(width, height)
    local inventory = self.boundInventory
    if ( !istable(inventory) ) then return end

    local slotSize = self:CalcSlotSize()
    if ( slotSize <= 0 ) then return end

    local arm = math.max(2, math.floor(slotSize * 0.07))
    local thickness = math.max(1, math.floor(ScreenScale(0.35)))

    for column = 0, inventory.width do
        local x = math.min(math.floor(column * slotSize), width - thickness)

        for row = 0, inventory.height do
            local y = math.min(math.floor(row * slotSize), height - thickness)

            marauth.render().Rect(x - arm, y, arm * 2 + thickness, thickness):Color(255, 255, 255, TICK_ALPHA):Draw()
            marauth.render().Rect(x, y - arm, thickness, arm * 2 + thickness):Color(255, 255, 255, TICK_ALPHA):Draw()
        end
    end
end

--- Paints the drop preview: where the dragged item would land, washed and outlined in its verdict's colour, gliding from cell to cell as the cursor moves and fading out when the drag leaves.
---@realm client
---@param width number
---@param height number
function PANEL:PaintOver(width, height)
    local dh = self.dragHover
    self.previewFrac = kit.Damp(self.previewFrac or 0, istable(dh) and 1 or 0)

    if ( istable(dh) ) then
        self.lastPreview = dh
    end

    local preview = self.lastPreview
    if ( !istable(preview) or self.previewFrac <= 0.01 ) then
        self.previewX = nil
        return
    end

    local slotSize = self:CalcSlotSize()
    if ( slotSize <= 0 ) then return end

    local targetX = (preview.gridX - 1) * slotSize
    local targetY = (preview.gridY - 1) * slotSize

    self.previewX = self.previewX and kit.Damp(self.previewX, targetX, SLOT_MOVE_RATE) or targetX
    self.previewY = self.previewY and kit.Damp(self.previewY, targetY, SLOT_MOVE_RATE) or targetY

    local color = preview.combine and MARAUTH_COLOR_INFO or preview.valid and MARAUTH_COLOR_SUCCESS or MARAUTH_COLOR_ERROR
    local x, y = math.floor(self.previewX), math.floor(self.previewY)
    local wide, tall = math.floor(preview.width * slotSize), math.floor(preview.height * slotSize)

    marauth.render.Draw(0, x, y, wide, tall, ColorAlpha(color, 26 * self.previewFrac))

    marauth.render().Rect(x, y, wide, tall):Outline(1):Color(color.r, color.g, color.b, 190 * self.previewFrac):Draw()
end

--- Clicking empty ground counts as clicking an empty cell, which composers use to clear the selection.
---@realm client
---@param code number
function PANEL:OnMousePressed(code)
    if ( code != MOUSE_LEFT or !self.onEmptyClick ) then return end

    self.onEmptyClick(self)
end

--- Spawns a transient ghost of the stack that picks up where the engine's drag preview left off and glides into the target cell. The real stack panel is hidden for the duration so the ghost is the only thing the player sees moving; on arrival the ghost is removed and the real panel re-appears at whatever cell Refresh has by then placed it in (the server echo from RequestMove* arrives during the glide).
--
-- Falls back gracefully if the source panel is already gone or the coords can't be resolved: the move request itself is unaffected.
---@realm client
---@param dragged table The Receiver-supplied dragged-panels array.
---@param anchorID number Anchor row id of the stack being moved.
---@param gridX number 1-based target column.
---@param gridY number 1-based target row.
---@param slotSize number Grid cell size in pixels.
---@param width number Item footprint width in cells.
---@param height number Item footprint height in cells.
---@param class string Item id (used to render the same item in the ghost).
function PANEL:StartDropAnim(dragged, anchorID, gridX, gridY, slotSize, width, height, class)
    local sourcePanel = istable(dragged) and dragged[1] or nil
    if ( !IsValid(sourcePanel) ) then return end

    local pw = width  * slotSize
    local ph = height * slotSize
    local startX, startY = self:ScreenToLocal(gui.MouseX() + 8 - pw * 0.5, gui.MouseY() + 8 - ph * 0.5)

    local stackPanel = self.stackPanels[anchorID]
    local count = ( IsValid(stackPanel) and isfunction(stackPanel.GetCount) ) and stackPanel:GetCount() or 1

    if ( IsValid(stackPanel) ) then
        stackPanel:SetVisible(false)
        stackPanel.bDropAnimHidden = true
    end

    local targetX = (gridX - 1) * slotSize
    local targetY = (gridY - 1) * slotSize

    local outer = self
    marauth.inventory.dragGhost:Launch(self, class, pw, ph, startX, startY, targetX, targetY, {
        count = count,
        onComplete = function()
            local s = outer.stackPanels[anchorID]
            if ( !IsValid(s) or !s.bDropAnimHidden ) then return end

            local inv = outer.boundInventory
            local entry = ( istable(inv) and istable(inv.items) ) and inv.items[anchorID] or nil
            local size = outer:CalcSlotSize()
            local restX, restY = targetX, targetY
            if ( istable(entry) ) then
                restX = (entry.x - 1) * size
                restY = (entry.y - 1) * size
            end

            outer:SnapPanel(s, math.floor(restX), math.floor(restY))
            s:SetVisible(true)
            s.bDropAnimHidden = nil
        end,
    })
end

--- Default drop handler. Dispatches based on the dragged origin: backpack-on-backpack ↦ Move (stacking onto same-class is also a Move) equipment ↦ Unequip; apparel ↦ Unwear (the source docks live in cl_ui_tab.lua's character side, but the backpack grid is the natural "send back" target). Override via SetOnDrop for container / storage / trade contexts.
---@realm client
---@param dragged table The Receiver-supplied dragged-panels array.
function PANEL:HandleDrop(dragged)
    if ( self.onDrop ) then
        return self.onDrop(self, dragged)
    end

    local inventory = self.boundInventory
    if ( !istable(inventory) or !istable(inventory.items) ) then return end

    local origin = readDragOrigin(dragged)
    if ( !istable(origin) ) then return end

    if ( origin.kind == "equipment" or origin.kind == "apparel" ) then
        local slotSize = self:CalcSlotSize()
        if ( slotSize <= 0 ) then return end

        local class = origin.class or origin.itemClass
        if ( !isstring(class) ) then
            local client = marauth.client
            local character = marauth.util:IsValidPlayer(client) and client:GetCharacter() or nil
            local rid = tonumber(origin.instanceID)
            if ( istable(character) and istable(character.itemClasses) and rid ) then
                class = character.itemClasses[rid]
            end
        end

        local definition = isstring(class) and marauth.item:Get(class) or nil
        if ( !istable(definition) ) then return end

        local width  = tonumber(definition.width)  or 1
        local height = tonumber(definition.height) or 1

        local curX, curY = self:CursorInGrid()
        local gridX = math.floor(curX / slotSize) + 1
        local gridY = math.floor(curY / slotSize) + 1

        if ( gridX < 1 or gridY < 1 ) then return end
        if ( gridX + width  - 1 > self.boundInventory.width  ) then return end
        if ( gridY + height - 1 > self.boundInventory.height ) then return end

        local targetX = (gridX - 1) * slotSize
        local targetY = (gridY - 1) * slotSize
        marauth.inventory.dragGhost:Slide(self, nil, targetX, targetY, slotSize, definition.id)

        if ( origin.kind == "equipment" ) then
            return marauth.inventory:RequestUnequip(origin.slot, origin.miscIndex, gridX, gridY)
        end

        return marauth.inventory:RequestUnwear(origin.slot, gridX, gridY)
    end

    if ( origin.kind != self.originKind ) then return end

    local rowID = tonumber(origin.instanceID)
    if ( !rowID ) then return end

    local entry, definition = inventory:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return end

    local slotSize = self:CalcSlotSize()
    if ( slotSize <= 0 ) then return end

    local curX, curY = self:CursorInGrid()
    local gridX = math.floor(curX / slotSize) + 1
    local gridY = math.floor(curY / slotSize) + 1

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1

    local targetRows, targetX, targetY = inventory:GetStackSwap(rowID, gridX, gridY, marauth.inventory:IsDragModifierHeld())
    if ( targetRows ) then
        gridX, gridY = targetX, targetY
    end

    if ( gridX < 1 or gridY < 1 ) then return end
    if ( gridX + width  - 1 > inventory.width  ) then return end
    if ( gridY + height - 1 > inventory.height ) then return end

    if ( entry.x == gridX and entry.y == gridY ) then return end

    self:StartDropAnim(dragged, rowID, gridX, gridY, slotSize, width, height, definition.id)

    if ( marauth.inventory:IsDragModifierHeld() ) then
        marauth.inventory:RequestMove(rowID, gridX, gridY)
    else
        marauth.inventory:RequestMoveStack(rowID, gridX, gridY)
    end
end

--- Diff-based refresh: keeps existing slot panels for stacks whose anchor row id is still present, only spawning panels for new stacks and removing panels for stacks that vanished. Mutated stacks (moved, count change, class swap on an anchor swap) glide to their new cell or take a size / count update instead of a tear-down. Empty cells are painted, so nothing is built for them.
---@realm client
function PANEL:Refresh()
    self.dragHover = nil

    local inventory = self.boundInventory
    if ( !istable(inventory) ) then return end

    local slotSize = self:CalcSlotSize()
    if ( slotSize <= 0 ) then return end

    local stacks = buildStacks(inventory)

    local stacksByAnchor = {}
    for _, stack in ipairs(stacks) do
        stacksByAnchor[stack.anchorID] = stack
    end

    for anchorID, panel in pairs(self.stackPanels) do
        if ( !IsValid(panel) ) then
            self.stackPanels[anchorID] = nil
        elseif ( !stacksByAnchor[anchorID] ) then
            panel:Remove()
            self.stackPanels[anchorID] = nil
        end
    end

    local bSnapAll = self.lastSlotSize != slotSize
    self.lastSlotSize = slotSize

    local outer = self
    for _, stack in ipairs(stacks) do
        local panel = self.stackPanels[stack.anchorID]
        local bFresh = !IsValid(panel)
        if ( bFresh ) then
            panel = self:Add("marauth.inventory.slot")
            panel:SetLabelVisible(true)
            self.stackPanels[stack.anchorID] = panel

            panel.DoClick = function()
                if ( !outer.onSlotSelected ) then return end

                outer.onSlotSelected(outer, panel:GetOrigin())
            end

            panel.DoDoubleClick = function()
                outer:HandleSlotDoubleClick(panel)
            end
        end

        panel:SetItem(stack.class)
        panel:SetCount(#stack.rows)
        panel:SetSize(math.floor(stack.width * slotSize), math.floor(stack.height * slotSize))

        local targetX = math.floor((stack.x - 1) * slotSize)
        local targetY = math.floor((stack.y - 1) * slotSize)
        if ( bFresh or bSnapAll or panel.bDropAnimHidden ) then
            self:SnapPanel(panel, targetX, targetY)
        else
            local curX, curY = panel:GetPos()
            if ( curX != targetX or curY != targetY ) then
                panel:MoveToFront()
                self:GlidePanel(panel, targetX, targetY)
            end
        end

        panel:SetOrigin({
            kind       = self.originKind,
            instanceID = stack.anchorID,
            class      = stack.class,
        })
        panel:SetRowData(stack.anchorID, inventory.items[stack.anchorID])
        panel:SetSelected(self.selectedInstanceID == stack.anchorID)
    end
end

function PANEL:OnSizeChanged(newW, newH)
    if ( istable(self.boundInventory) ) then
        self:Refresh()
    end
end

vgui.Register("marauth.inventory.grid", PANEL, "EditablePanel")
