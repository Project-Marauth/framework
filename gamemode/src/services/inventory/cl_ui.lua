--- F1 inventory tab. Composes a `marauth.inventory.grid` for the player's backpack with the `marauth.inventory.inspect` card for the selected item. With nothing open the card stands as a column beside the backpack; with a container open the container's grid joins the backpack's at the same cell size and the card lies along the bottom as a strip, so neither grid is ever hidden by the other or by the card. A caption names each grid and a line of key hints runs under them.
---@realm client

local kit = marauth.kit

hook.Add("CreateTabButtons", "marauth.tab.buttons.inventory", function(buttons)
    buttons[#buttons + 1] = {
        title    = "@inventory.tab.title",
        description = "@inventory.tab.description",
        icon     = MARAUTH_MATERIAL_ICON_BACKPACK,
        glyph    = "backpack",
        panel    = "marauth.tab.inventory",
        callback = function(panel)
            local client = marauth.client
            local inventory = marauth.util:IsValidPlayer(client) and client:GetInventory() or nil
            panel:SetInventory(inventory)
        end,
    }
end)

-- Live registry of mounted inventory composers. The OnInventoryUpdated handler walks this and rebinds each panel; only the local player's own inventory ever fires this hook (cl_inventory_net's inventory.sync handler).
local liveInventoryPanels = {}

hook.Add("OnInventoryUpdated", "marauth.tab.inventory.refresh", function(inventory)
    for panel in pairs(liveInventoryPanels) do
        if ( !IsValid(panel) ) then
            liveInventoryPanels[panel] = nil
            continue
        end

        panel:SetInventory(inventory)
    end
end)

-- Pouch foley bookkeeping. Re-selecting the inventory button the player is already on isn't a no-op: cl_ui_tab's CreateTab clears the container and adds a fresh composer, so a naive emit on each Init / OnRemove fires a whole open + close pair for a tab that never changed. `bPouchOpen` tracks whether the pouch is audibly open so repeat mounts stay silent.
local bPouchOpen = false

--- True while at least one inventory composer is still mounted. Used as the authority on whether a teardown was a real close or just a rebuild, since `Panel:Remove` queues the delete rather than running OnRemove inline: the replacement's Init and the outgoing panel's OnRemove can land in either order, and this check doesn't care which.
---@realm client
---@return boolean bMounted Whether a live composer remains.
local function hasLiveInventoryPanel()
    for panel in pairs(liveInventoryPanels) do
        if ( IsValid(panel) ) then return true end

        liveInventoryPanels[panel] = nil
    end

    return false
end

--- Plays the pouch-open foley the first time a composer mounts, and no-ops for every remount until a matching close has actually played.
---@realm client
local function openInventoryPouch()
    if ( bPouchOpen ) then return end

    bPouchOpen = true
    marauth.inventory:EmitPouchSound(MARAUTH_SOUNDS_INVENTORY_OPEN)
end

--- Defers the pouch-close foley by a frame and drops it entirely if a composer is mounted again by the time it fires, which is what keeps a same-tab rebuild silent.
---@realm client
local function closeInventoryPouch()
    if ( !bPouchOpen ) then return end

    timer.Simple(0, function()
        if ( !bPouchOpen or hasLiveInventoryPanel() ) then return end

        bPouchOpen = false
        marauth.inventory:EmitPouchSound(MARAUTH_SOUNDS_INVENTORY_CLOSE)
    end)
end

--- Largest a grid cell is drawn, in `ScreenScale` units. Past this a wide or tall pane leaves room around the grid rather than blowing items up to poster size.
local CELL_MAX_UNITS = 30

--- Smallest a cell may be, in `ScreenScale` units, before the card gives up its column and lies along the bottom instead, handing the width back to the grid.
local CELL_MIN_FOR_COLUMN_UNITS = 15

--- Bounds, in `ScreenScale` units, on the width of the card's column.
local COLUMN_MIN_UNITS = 84
local COLUMN_MAX_UNITS = 118

--- Height of the card's strip, in `ScreenScale` units.
local STRIP_UNITS = 44

---@class marauth.inventory : Panel
local PANEL = {}

--- Builds the composer: the backpack grid, the container grid and its sort action, the card, drop handlers, and the storage trace hooks.
---@realm client
function PANEL:Init()
    self.inspect       = self:Add("marauth.inventory.inspect")
    self.containerGrid = self:Add("marauth.inventory.grid")
    self.grid          = self:Add("marauth.inventory.grid")

    self.containerSort = kit.Action(self, marauth.language:Get("inventory.action.sort"), function()
        marauth.storage:RequestSort()
    end, { glyph = "arrow-up-down", tip = marauth.language:Get("inventory.action.sort"), tipBody = marauth.language:Get("inventory.action.sort_tip") })

    self.containerSort:SetVisible(false)

    self.inspect:SetGrid(self.grid)

    self.containerGrid:SetVisible(false)
    self.containerGrid:SetOriginKind("container")
    self.containerInventory = nil
    self.containerTitle     = nil
    self.containerRecordID  = nil
    self.containerEntity    = nil
    self.lastStorageTrace   = 0

    self.boundInventory = nil
    self.selectedOrigin = nil
    self.bInspecting    = false
    self.containerFrac  = 0

    local outer = self
    self.grid:SetOnSlotSelected(function(_, origin)
        outer:HandleSlotClicked(origin)
    end)

    self.containerGrid:SetAcceptFilter(function(definition, origin)
        return outer:CanDepositOrigin(definition, origin)
    end)

    self.grid:SetOnDoubleClick(function(grid, origin)
        outer:HandleGridDoubleClick(grid, origin)
    end)

    self.containerGrid:SetOnSlotSelected(function(_, origin)
        outer:HandleSlotClicked(origin)
    end)

    self.containerGrid:SetOnDoubleClick(function(grid, origin)
        outer:HandleGridDoubleClick(grid, origin)
    end)

    self.grid:SetOnTransfer(function(grid, origin)
        return outer:HandleGridTransfer(grid, origin)
    end)

    self.containerGrid:SetOnTransfer(function(grid, origin)
        return outer:HandleGridTransfer(grid, origin)
    end)

    self.grid:SetOnEmptyClick(function()
        outer:ClearSelection()
    end)

    self.containerGrid:SetOnEmptyClick(function()
        outer:ClearSelection()
    end)

    self.containerGrid:SetOnDrop(function(grid, dragged)
        outer:HandleContainerDrop(grid, dragged)
    end)

    self.grid:SetOnDrop(function(grid, dragged)
        outer:HandlePlayerDrop(grid, dragged)
    end)

    liveInventoryPanels[self] = true

    local hookName = "marauth.tab.inventory.storage." .. tostring(self)
    self.storageHookName = hookName

    hook.Add("OnStorageContainerOpened", hookName, function(recordID, inventory, title)
        if ( !IsValid(self) ) then hook.Remove("OnStorageContainerOpened", hookName) return end

        self:OpenContainer(inventory, title, recordID)
    end)

    hook.Add("OnStorageContainerClosed", hookName, function(recordID)
        if ( !IsValid(self) ) then hook.Remove("OnStorageContainerClosed", hookName) return end

        if ( recordID == self.containerRecordID ) then self:CloseContainer() end
    end)

    hook.Add("OnStorageContainerSnapshot", hookName, function(recordID, inventory)
        if ( !IsValid(self) ) then hook.Remove("OnStorageContainerSnapshot", hookName) return end

        self:OnContainerSnapshot(recordID, inventory)
    end)

    openInventoryPouch()
end

local STORAGE_TRACE_INTERVAL = 0.2

--- Returns the storage entity the local player is currently aiming at (within MARAUTH_STORAGE_TRACE_DISTANCE), or nil.
---@realm client
---@return Entity|nil entity The aimed-at storage entity, or nil when none is in range.
function PANEL:TraceForStorage()
    local client = marauth.client
    if ( !IsValid(client) ) then return nil end

    local trace = util.TraceLine({
        start  = client:EyePos(),
        endpos = client:EyePos() + client:GetAimVector() * MARAUTH_STORAGE_TRACE_DISTANCE,
        filter = client,
    })

    local entity = trace.Entity
    if ( !IsValid(entity) ) then return nil end
    if ( !marauth.storage:GetEntityBindingKey(entity) ) then return nil end

    return entity
end

function PANEL:Think()
    if ( !marauth.inventory:CanInteract(marauth.client) ) then
        self:SetMouseInputEnabled(false)
        self:SetKeyboardInputEnabled(false)
        self:SetVisible(false)
        marauth.storage:RequestClose()
        self:Remove()
        return
    end

    self:PollTransferKey()
    self:StepContainerReveal()

    if ( CurTime() - self.lastStorageTrace < STORAGE_TRACE_INTERVAL ) then return end

    self.lastStorageTrace = CurTime()

    local entity = self:TraceForStorage()

    if ( IsValid(entity) ) then
        if ( entity == self.containerEntity ) then return end

        self.containerEntity = entity
        marauth.storage:RequestOpen(entity)
        return
    end

    if ( istable(marauth.lootable) and isfunction(marauth.lootable.GetOpenSession) ) then
        local lootEntity, lootRecordID, lootSession = marauth.lootable:GetOpenSession()
        if ( istable(lootSession) ) then
            if ( self.containerRecordID != lootRecordID ) then
                self.containerEntity = lootEntity
                self:OpenContainer(lootSession.inventory, lootSession.title, lootRecordID)
            end

            return
        end
    end

    if ( self.containerEntity or self.containerInventory ) then
        marauth.storage:RequestClose()
        self.containerEntity = nil
        self:CloseContainer()
    end
end

--- Eases the container grid in as it opens, so it arrives rather than appears.
---@realm client
function PANEL:StepContainerReveal()
    local target = istable(self.containerInventory) and 1 or 0
    if ( self.containerFrac == target ) then return end

    self.containerFrac = kit.Damp(self.containerFrac, target, MARAUTH_KIT_DAMP_SMOOTH)

    if ( IsValid(self.containerGrid) and self.containerGrid:IsVisible() ) then
        self.containerGrid:SetAlpha(255 * kit.Ease(self.containerFrac))
    end
end

--- Resolves the cell the cursor is over in the grid receiving a cross-inventory transfer. The footprint is read out of `source`, the inventory the row is leaving, because the row has no entry in the receiving grid yet. Returns nils when the cursor is outside the grid or the item would overhang its edge, which is the server's cue to fall back to the first free position instead of refusing the transfer.
---@realm client
---@param grid Panel The grid receiving the drop.
---@param source table|nil The inventory the dragged row currently lives in.
---@param rowID number Row id being transferred.
---@return number|nil x Target column, or nil when the drop cell can't take the item.
---@return number|nil y Target row, or nil when the drop cell can't take the item.
function PANEL:ResolveTransferCell(grid, source, rowID)
    if ( !IsValid(grid) or !istable(source) ) then return nil, nil end

    local _, definition = source:GetItem(rowID)

    return self:ResolveDropCell(grid, definition)
end

--- Resolves the cell the cursor is over in a grid for an item with `definition`'s footprint, or nils when it would not fit there.
---@realm client
---@param grid Panel The grid receiving the drop.
---@param definition table|nil Item definition being dropped.
---@return number|nil x Target column.
---@return number|nil y Target row.
function PANEL:ResolveDropCell(grid, definition)
    if ( !IsValid(grid) or !istable(definition) ) then return nil, nil end

    local target = grid:GetInventory()
    if ( !istable(target) ) then return nil, nil end

    local slotSize = grid:CalcSlotSize()
    if ( slotSize <= 0 ) then return nil, nil end

    local curX, curY = grid:CursorInGrid()
    local gridX = math.floor(curX / slotSize) + 1
    local gridY = math.floor(curY / slotSize) + 1

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1

    if ( gridX < 1 or gridY < 1 ) then return nil, nil end
    if ( gridX + width  - 1 > target.width  ) then return nil, nil end
    if ( gridY + height - 1 > target.height ) then return nil, nil end

    return gridX, gridY
end

--- Sends a drag between the backpack and the open container, matching drags inside one grid: the whole stack goes by default, and holding the drag modifier peels off only the dragged row.
---@realm client
---@param direction string "toContainer" or "toBackpack".
---@param rowID number Row id of the dragged stack's anchor.
---@param x number|nil Target column, or nil for the first free position.
---@param y number|nil Target row, or nil for the first free position.
function PANEL:RequestDragTransfer(direction, rowID, x, y)
    if ( marauth.inventory:IsDragModifierHeld() ) then
        return marauth.storage:RequestTransfer(direction, rowID, x, y)
    end

    marauth.storage:RequestTransferStack(direction, rowID, x, y)
end

--- Backpack-grid drop handler. Drags from the container grid, or from the character slots of someone being searched, are transfers landing on the cell they were released over; drags from the backpack onto itself fall through to the default move path.
---@realm client
---@param grid Panel The player backpack grid receiving the drop.
---@param dragged table Engine dragndrop payload; index 1 is the dragged slot panel.
function PANEL:HandlePlayerDrop(grid, dragged)
    local panel = istable(dragged) and dragged[1] or nil
    if ( !IsValid(panel) or !isfunction(panel.GetOrigin) ) then return end

    local origin = panel:GetOrigin()
    if ( !istable(origin) ) then return end

    if ( origin.kind == "container" ) then
        local rowID = tonumber(origin.instanceID)
        if ( !rowID ) then return end

        local targetX, targetY = self:ResolveTransferCell(grid, self.containerInventory, rowID)
        self:RequestDragTransfer("toBackpack", rowID, targetX, targetY)
        return
    end

    if ( origin.kind == "containerSlot" ) then
        local definition = isstring(origin.class) and marauth.item:Get(origin.class) or nil
        local targetX, targetY = self:ResolveDropCell(grid, definition)
        marauth.storage:RequestTakeSlot(origin.slotKind, origin.slot, origin.miscIndex, targetX, targetY)
        return
    end

    grid.onDrop = nil
    grid:HandleDrop(dragged)
    grid.onDrop = function(g, d) self:HandlePlayerDrop(g, d) end
end

--- Whether the open container would take the item behind `origin`, asked of the container's storage type so a refused drag shows red rather than only bouncing back from the server. Anything that isn't leaving the player's backpack is left to the grid's own checks.
---@realm client
---@param definition table Item definition being dragged.
---@param origin table Slot origin descriptor of the dragged item.
---@return boolean bAccepted
function PANEL:CanDepositOrigin(definition, origin)
    if ( !istable(origin) or origin.kind != "backpack" ) then return true end

    local session = self.containerRecordID and marauth.storage.openSessions[self.containerRecordID] or nil
    if ( !istable(session) ) then return true end

    return ( marauth.storage:CanDepositItem(marauth.client, session.type, session, tonumber(origin.instanceID), definition) )
end

--- Whether the open container is one the player may sort, which is what puts the sort action beside its caption.
---@realm client
---@return boolean bSortable
function PANEL:CanSortContainer()
    local session = self.containerRecordID and marauth.storage.openSessions[self.containerRecordID] or nil
    if ( !istable(session) ) then return false end

    return marauth.storage:CanSort(marauth.client, session.type, session.charID)
end

--- Container-grid drop handler. Backpack drags become `storage.transferStack toContainer` (or `storage.transfer` with the drag modifier held) aimed at the cell they were released over; container drags within the same grid become `storage.move` / `storage.moveStack`.
---@realm client
---@param grid Panel The container grid receiving the drop.
---@param dragged table Engine dragndrop payload; index 1 is the dragged slot panel.
function PANEL:HandleContainerDrop(grid, dragged)
    local panel = istable(dragged) and dragged[1] or nil
    if ( !IsValid(panel) or !isfunction(panel.GetOrigin) ) then return end

    local origin = panel:GetOrigin()
    if ( !istable(origin) ) then return end

    local rowID = tonumber(origin.instanceID)
    if ( !rowID ) then return end

    if ( origin.kind == "backpack" ) then
        local targetX, targetY = self:ResolveTransferCell(grid, self.boundInventory, rowID)
        self:RequestDragTransfer("toContainer", rowID, targetX, targetY)
        return
    end

    if ( origin.kind != "container" ) then return end

    local container = self.containerInventory
    if ( !istable(container) ) then return end

    local entry, definition = container:GetItem(rowID)
    if ( !istable(entry) or !istable(definition) ) then return end

    local slotSize = grid:CalcSlotSize()
    if ( slotSize <= 0 ) then return end

    local curX, curY = grid:CursorInGrid()
    local gridX = math.floor(curX / slotSize) + 1
    local gridY = math.floor(curY / slotSize) + 1

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1
    local targetRows, targetX, targetY = container:GetStackSwap(rowID, gridX, gridY, marauth.inventory:IsDragModifierHeld())
    if ( targetRows ) then
        gridX, gridY = targetX, targetY
    end

    if ( gridX < 1 or gridY < 1 ) then return end
    if ( gridX + width  - 1 > container.width  ) then return end
    if ( gridY + height - 1 > container.height ) then return end
    if ( entry.x == gridX and entry.y == gridY ) then return end

    grid:StartDropAnim(dragged, rowID, gridX, gridY, slotSize, width, height, definition.id)

    if ( marauth.inventory:IsDragModifierHeld() ) then
        marauth.storage:RequestMove(rowID, gridX, gridY)
    else
        marauth.storage:RequestMoveStack(rowID, gridX, gridY)
    end
end

--- Double-click shortcut for the active inventory grids. Backpack items go to storage when a container is open; container items go back to the backpack.
---@realm client
---@param grid Panel The grid receiving the double click.
---@param origin table Slot origin descriptor.
function PANEL:HandleGridDoubleClick(grid, origin)
    self:HandleGridTransfer(grid, origin)
end

--- Sends a quick transfer to the opposite inventory: the whole stack while the drag modifier is held, one row otherwise.
---@realm client
---@param direction string "toContainer" or "toBackpack".
---@param rowID number Row id of the clicked stack's anchor.
function PANEL:RequestQuickTransfer(direction, rowID)
    if ( marauth.inventory:IsDragModifierHeld() ) then
        return marauth.storage:RequestTransferStack(direction, rowID, nil, nil)
    end

    marauth.storage:RequestTransfer(direction, rowID, nil, nil)
end

--- Transfers one row, or the whole stack with the drag modifier held, from either grid to the opposite inventory when a container is open.
---@realm client
---@param grid Panel Grid containing the item.
---@param origin table Slot origin descriptor.
---@return boolean bHandled Whether a transfer was requested.
function PANEL:HandleGridTransfer(grid, origin)
    if ( !IsValid(grid) or !istable(origin) or !istable(self.containerInventory) ) then return false end
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return false end

    local rowID = tonumber(origin.instanceID)
    if ( !rowID ) then return false end

    if ( grid.originKind == "backpack" ) then
        if ( !istable(self.boundInventory) or !self.boundInventory:GetItem(rowID) ) then return false end

        self:RequestQuickTransfer("toContainer", rowID)
        return true
    end

    if ( grid.originKind == "container" ) then
        if ( !self.containerInventory:GetItem(rowID) ) then return false end

        self:RequestQuickTransfer("toBackpack", rowID)
        return true
    end

    return false
end

--- Handles keyboard bindings once per press on the hovered grid slot.
---@realm client
function PANEL:PollTransferKey()
    local key = tonumber(marauth.option:Get("inventory.transferKey", MOUSE_RIGHT)) or 0
    local bDown = key > KEY_NONE and key <= KEY_LAST and input.IsKeyDown(key)
    local bPressed = bDown and (!self.bTransferKeyDown or self.transferKey != key)
    self.bTransferKeyDown = bDown
    self.transferKey = key

    if ( !bPressed or !istable(self.containerInventory) or dragndrop.IsDragging() ) then return end

    local slot = vgui.GetHoveredPanel()
    while ( IsValid(slot) ) do
        local grid = slot:GetParent()
        if ( (grid == self.grid or grid == self.containerGrid) and isfunction(slot.GetOrigin) ) then
            if ( grid:HandleSlotTransfer(slot, key) ) then slot:OnDepressed() end
            return
        end

        slot = grid
    end
end

--- Rebind the player-side grid and re-resolve any standing selection against the new state. Equipment / apparel selections from cl_tab's character side remain valid as long as the underlying slot still holds the same item.
---@realm client
---@param inventory table|nil Inventory instance to bind; a fresh empty inventory is created when nil or malformed.
function PANEL:SetInventory(inventory)
    if ( !istable(inventory) or !istable(inventory.items) ) then
        inventory = marauth.inventory:Create()
    elseif ( getmetatable(inventory) != marauth.inventory.meta ) then
        setmetatable(inventory, marauth.inventory.meta)
    end

    local previous = self.boundInventory
    local bResized = !istable(previous) or previous.width != inventory.width or previous.height != inventory.height

    self.boundInventory = inventory
    self:InvalidateLayout(true)
    self.grid:SetInventory(inventory)

    if ( self.selectedOrigin ) then
        self:ApplySelection(self.selectedOrigin)
    end

    if ( bResized ) then
        self:RequestShellLayout()
    end
end

--- Whether two origin descriptors point at the same slot. Used to make re-clicking the selected item toggle the selection off.
---@realm client
---@param a table|nil First origin descriptor.
---@param b table|nil Second origin descriptor.
---@return boolean bSame True when both describe the same slot.
local function isSameOrigin(a, b)
    if ( !istable(a) or !istable(b) ) then return false end
    if ( a.kind != b.kind ) then return false end

    return a.instanceID == b.instanceID and a.slot == b.slot and a.miscIndex == b.miscIndex
end

--- Resolves the inventory an origin's item lives in: the open container for container origins, the player's own bag for everything else.
---@realm client
---@param origin table Origin descriptor identifying the slot.
---@return table|nil inventory The backing inventory, or nil when none is bound.
function PANEL:GetOriginSource(origin)
    if ( istable(origin) and origin.kind == "container" and istable(self.containerInventory) ) then
        return self.containerInventory
    end

    return self.boundInventory
end

--- Click gesture on an occupied grid cell. Holding the drag modifier suppresses the selection entirely so a shift-press only ever starts a drag.
---@realm client
---@param origin table Origin descriptor for the clicked cell.
function PANEL:HandleSlotClicked(origin)
    if ( marauth.inventory:IsDragModifierHeld() ) then return end

    self:SelectOrigin(origin)
end

--- Public selection entry point. Used by: * the player grid's slot click, * the container grid's slot click, * cl_ui_tab.lua's character-side equipment / apparel nodes. Re-selecting the standing selection toggles it off, and an origin that no longer resolves to a real item clears instead of leaving a stale card up.
---@realm client
---@param origin table Origin descriptor with at least `kind` and `instanceID` fields.
function PANEL:SelectOrigin(origin)
    if ( !istable(origin) ) then return end

    if ( self.bInspecting and isSameOrigin(self.selectedOrigin, origin) ) then
        self:ClearSelection()
        return
    end

    self:ApplySelection(origin)
end

--- Binds an origin into the card without the click-toggle behaviour, clearing instead when it no longer resolves to a real item. This is the path a consumed / transferred / stolen item takes when the standing selection is re-run against fresh state.
---@realm client
---@param origin table Origin descriptor identifying the slot.
function PANEL:ApplySelection(origin)
    if ( !istable(origin) ) then return end

    local source = self:GetOriginSource(origin)
    local definition = marauth.inventory.ResolveOrigin(source, origin)
    if ( !istable(definition) ) then
        self:ClearSelection()
        return
    end

    self.selectedOrigin = origin
    self.bInspecting    = true

    if ( origin.kind == "backpack" ) then
        self.grid:SetSelectedInstanceID(origin.instanceID)
        if ( IsValid(self.containerGrid) ) then self.containerGrid:SetSelectedInstanceID(nil) end
    elseif ( origin.kind == "container" ) then
        self.containerGrid:SetSelectedInstanceID(origin.instanceID)
        if ( IsValid(self.grid) ) then self.grid:SetSelectedInstanceID(nil) end
    else
        if ( IsValid(self.grid) ) then self.grid:SetSelectedInstanceID(nil) end
        if ( IsValid(self.containerGrid) ) then self.containerGrid:SetSelectedInstanceID(nil) end
    end

    self.inspect:SetOrigin(source, origin)
end

--- Clears the standing selection and deselects every grid, putting the card back to its empty state.
---@realm client
function PANEL:ClearSelection()
    local bWasInspecting = self.bInspecting

    self.selectedOrigin = nil
    self.bInspecting    = false

    if ( IsValid(self.grid) )          then self.grid:SetSelectedInstanceID(nil) end
    if ( IsValid(self.containerGrid) ) then self.containerGrid:SetSelectedInstanceID(nil) end
    if ( IsValid(self.inspect) and ( bWasInspecting or !self.bCardBuilt ) ) then self.inspect:SetOrigin(nil, nil) end

    self.bCardBuilt = true
end

--- Clears the selection while a container is open, which Backspace does. The container stays on screen either way now; this only drops the card back to its empty state.
---@realm client
---@return boolean bReturned Whether a selection was cleared while a container was open.
function PANEL:ReturnToContainer()
    if ( !istable(self.containerInventory) or !self.bInspecting ) then return false end

    self:ClearSelection()

    return true
end

-- ---------------------------------------------------------------------------
-- Container view (storage chests, bag-within-bag items, etc.)
-- ---------------------------------------------------------------------------

--- Opens a second grid bound to a foreign inventory beside the backpack. The drag wiring between the two grids lives on this composer; this method only handles the mode change.
---@realm client
---@param inventory table The sub-inventory to display beside the backpack.
---@param title? string Optional caption over the container grid.
---@param recordID? number Storage record id this view belongs to (for live snapshot rebinds).
function PANEL:OpenContainer(inventory, title, recordID)
    if ( !istable(inventory) ) then return end

    local bFresh = !istable(self.containerInventory)

    self.containerInventory = inventory
    self.containerTitle     = isstring(title) and marauth.language:Translate(title) or marauth.language:Get("inventory.container.storage")
    self.containerSpaced    = kit.Spaced(self.containerTitle)
    self.containerRecordID  = tonumber(recordID)

    if ( bFresh ) then
        self.containerFrac = 0
        self.containerGrid:SetAlpha(0)
    end

    self:ClearSelection()
    self.containerGrid:SetInventory(inventory)
    self:InvalidateLayout(true)
    self:RequestShellLayout()
end

--- Tears down the container view and gives the space back to the backpack and the card's column.
---@realm client
function PANEL:CloseContainer()
    if ( !self.containerInventory ) then return end

    self.containerInventory = nil
    self.containerTitle     = nil
    self.containerSpaced    = nil
    self.containerRecordID  = nil

    if ( IsValid(self.containerGrid) ) then
        self.containerGrid:Clear()
        self.containerGrid:SetVisible(false)
    end

    if ( istable(self.selectedOrigin) and self.selectedOrigin.kind == "container" ) then
        self:ClearSelection()
    end

    self:InvalidateLayout(true)
    self:RequestShellLayout()
end

--- Re-binds the container grid when the server pushes a snapshot for the open record (linked storage updates, admin edits, etc.).
---@realm client
---@param recordID number Storage record id the snapshot is for; ignored when it doesn't match the open container.
---@param inventory table The refreshed container inventory to rebind.
function PANEL:OnContainerSnapshot(recordID, inventory)
    if ( recordID != self.containerRecordID ) then return end

    self.containerInventory = inventory

    if ( IsValid(self.containerGrid) ) then
        self.containerGrid:SetInventory(inventory)
    end

    if ( istable(self.selectedOrigin) and self.selectedOrigin.kind == "container" ) then
        self:ApplySelection(self.selectedOrigin)
    end
end

function PANEL:OnRemove()
    liveInventoryPanels[self] = nil

    if ( isstring(self.storageHookName) ) then
        hook.Remove("OnStorageContainerOpened", self.storageHookName)
        hook.Remove("OnStorageContainerClosed", self.storageHookName)
        hook.Remove("OnStorageContainerSnapshot", self.storageHookName)
    end

    if ( self.containerInventory ) then
        marauth.storage:RequestClose()
    end

    closeInventoryPouch()
end

--- Height of the caption row over the grids.
---@realm client
---@return number tall
local function captionTall()
    return math.floor(ScreenScale(13))
end

--- Height of the hint row under the grids.
---@realm client
---@return number tall
local function hintTall()
    return math.floor(ScreenScale(12))
end

--- Picks the cell size for a set of grids sharing one row of the composer: the largest that fits every grid's columns across the width and the tallest grid's rows into the height, capped so items never blow up to poster size.
---@realm client
---@param columns number Total columns across the row.
---@param rows number Rows of the tallest grid.
---@param width number Available width.
---@param height number Available height.
---@return number cell
local function fitCell(columns, rows, width, height)
    if ( columns <= 0 or rows <= 0 or width <= 0 or height <= 0 ) then return 0 end

    return math.floor(math.min(width / columns, height / rows, ScreenScale(CELL_MAX_UNITS)))
end

--- Works out the backpack alone: the grid on the left and the card's column beside it, or, on a pane too narrow for both, the grid across the top and the card as a strip along the bottom. Once the grid has reached its largest cell, spare width goes to the column up to its widest, and what is still left over is reported as unused so the shell can centre the tab.
---@realm client
---@param width number
---@param height number
---@return table plan
function PANEL:PlanBackpack(width, height)
    local inventory = self.boundInventory
    local columns = istable(inventory) and tonumber(inventory.width) or 0
    local rows = istable(inventory) and tonumber(inventory.height) or 0
    local gap = math.floor(ScreenScale(12))
    local top = captionTall()
    local columnMax = math.floor(ScreenScale(COLUMN_MAX_UNITS))
    local columnWide = math.floor(math.Clamp(width * 0.3, ScreenScale(COLUMN_MIN_UNITS), columnMax))
    local gridHeight = height - top - hintTall()
    local cell = fitCell(columns, rows, width - columnWide - gap, gridHeight)

    if ( cell < ScreenScale(CELL_MIN_FOR_COLUMN_UNITS) ) then
        local stripTall = math.floor(ScreenScale(STRIP_UNITS))
        cell = fitCell(columns, rows, width, gridHeight - stripTall - gap)

        return {
            bStrip = true,
            cell = cell,
            top = top,
            gridWide = columns * cell,
            gridTall = rows * cell,
            hintY = top + rows * cell,
            cardX = 0,
            cardY = top + rows * cell + hintTall() + gap,
            cardWide = width,
            cardTall = stripTall,
            wide = width,
        }
    end

    columnWide = math.min(columnMax, math.max(columnWide, width - columns * cell - gap))

    local cardX = columns * cell + gap

    return {
        bStrip = false,
        cell = cell,
        top = top,
        gridWide = columns * cell,
        gridTall = rows * cell,
        hintY = top + rows * cell,
        cardX = cardX,
        cardY = top,
        cardWide = math.max(1, math.min(columnWide, width - cardX)),
        cardTall = height - top,
        wide = cardX + columnWide,
    }
end

--- Works out the backpack and an open container side by side at one cell size, with the card as a strip underneath both.
---@realm client
---@param width number
---@param height number
---@return table plan
function PANEL:PlanContainer(width, height)
    local backpack = self.boundInventory
    local container = self.containerInventory
    local backpackColumns = istable(backpack) and tonumber(backpack.width) or 0
    local backpackRows = istable(backpack) and tonumber(backpack.height) or 0
    local containerColumns = tonumber(container.width) or 0
    local containerRows = tonumber(container.height) or 0

    local gap = math.floor(ScreenScale(14))
    local top = captionTall()
    local stripTall = math.floor(ScreenScale(STRIP_UNITS))
    local rows = math.max(backpackRows, containerRows)
    local cell = fitCell(backpackColumns + containerColumns, rows, width - gap, height - top - hintTall() - stripTall - gap)
    local used = ( backpackColumns + containerColumns ) * cell + gap
    local hintY = top + rows * cell

    return {
        bStrip = true,
        cell = cell,
        top = top,
        gridWide = backpackColumns * cell,
        gridTall = backpackRows * cell,
        containerX = backpackColumns * cell + gap,
        containerWide = containerColumns * cell,
        containerTall = containerRows * cell,
        hintY = hintY,
        cardX = 0,
        cardY = hintY + hintTall() + math.floor(gap * 0.5),
        cardWide = math.min(width, math.max(used, ScreenScale(COLUMN_MAX_UNITS * 2))),
        cardTall = stripTall,
        wide = math.min(width, math.max(used, ScreenScale(COLUMN_MAX_UNITS * 2))),
    }
end

--- Works out where the grids, the card and the hint row go for a size, without moving anything.
---@realm client
---@param width number
---@param height number
---@return table plan
function PANEL:PlanLayout(width, height)
    if ( istable(self.containerInventory) ) then
        return self:PlanContainer(width, height)
    end

    return self:PlanBackpack(width, height)
end

--- How wide the tab would like to be when given `width` by `height`: the grids and the card at their settled size. The shell centres the tab in whatever is left over, so a wide screen or a collapsed character side spreads the space evenly instead of leaving it all to the right.
---@realm client
---@param width number
---@param height number
---@return number wide
function PANEL:GetPreferredWide(width, height)
    if ( width <= 0 or height <= 0 ) then return width end

    return math.ceil(self:PlanLayout(width, height).wide)
end

--- Asks the shell to lay the content out again, for a change that alters how wide this tab wants to be.
---@realm client
function PANEL:RequestShellLayout()
    local shell = marauth.ui.tab
    if ( !IsValid(shell) or shell.activeTab != self or !isfunction(shell.InvalidateContentWidth) ) then return end

    shell:InvalidateContentWidth()
end

--- Lays out the grids, the card, the captions and the hint row for the current mode.
---@realm client
---@param width number Composer width in pixels.
---@param height number Composer height in pixels.
function PANEL:PerformLayout(width, height)
    if ( width <= 0 or height <= 0 ) then return end

    local plan = self:PlanLayout(width, height)
    local bContainer = istable(self.containerInventory)

    self.bStripCard = plan.bStrip
    self.hintY = plan.hintY

    self.grid:SetSlotSizeOverride(plan.cell)
    self.grid:SetPos(0, plan.top)
    self.grid:SetSize(plan.gridWide, plan.gridTall)

    self.containerGrid:SetVisible(bContainer)

    if ( bContainer ) then
        self.containerGrid:SetSlotSizeOverride(plan.cell)
        self.containerGrid:SetPos(plan.containerX, plan.top)
        self.containerGrid:SetSize(plan.containerWide, plan.containerTall)
    end

    local bSortable = bContainer and self:CanSortContainer()
    self.containerSort:SetVisible(bSortable)

    if ( bSortable ) then
        self.containerSort:SetTall(math.floor(ScreenScale(9)))
        self.containerSort:SetPos(plan.containerX + plan.containerWide - self.containerSort:GetWide(), math.floor(( plan.top - self.containerSort:GetTall() ) / 2) - ScreenScale(1))
    end

    self.inspect:SetPos(plan.cardX, plan.cardY)
    self.inspect:SetSize(plan.cardWide, plan.cardTall)

    if ( !self.bCardBuilt ) then
        self:ClearSelection()
    end

    self:RefreshTabHeader()
end

--- The key hints for the current mode, cached per mode so the hint row never rebuilds its text while it paints.
---@realm client
---@return table hints Array of `{ glyph?, key?, text }`.
function PANEL:GetHints()
    local bContainer = istable(self.containerInventory)
    local bDragging = dragndrop.IsDragging()
    local transferKey = tonumber(marauth.option:Get("inventory.transferKey", MOUSE_RIGHT)) or 0
    local mode = ( bContainer and "container" or "backpack" ) .. ( bDragging and ".drag" or "" ) .. "." .. transferKey

    if ( self.hintMode == mode ) then return self.hints end

    self.hintMode = mode

    if ( bDragging ) then
        self.hints = {
            { key = "SHIFT", text = marauth.language:Get("inventory.hint.move_one") },
            { glyph = "arrow-down-to-line", text = marauth.language:Get("inventory.hint.drop_outside") },
        }

        return self.hints
    end

    if ( bContainer ) then
        self.hints = {
            { glyph = "move", text = marauth.language:Get("inventory.hint.drag_between") },
            { key = kit.KeyName(transferKey), text = marauth.language:Get("inventory.hint.send_one") },
            { key = "SHIFT + " .. kit.KeyName(transferKey), text = marauth.language:Get("inventory.hint.send_stack") },
            { key = "SHIFT", text = marauth.language:Get("inventory.hint.drag_one") },
        }

        return self.hints
    end

    self.hints = {
        { glyph = "move", text = marauth.language:Get("inventory.hint.drag_to_move") },
        { key = "SHIFT", text = marauth.language:Get("inventory.hint.drag_one") },
        { glyph = "arrow-down-to-line", text = marauth.language:Get("inventory.hint.drag_outside") },
    }

    return self.hints
end

--- Draws a grid's caption: its glyph and letterspaced name on the left, a quiet figure on the right, over a hairline that fades out.
---@realm client
---@param x number Grid left edge.
---@param wide number Grid width.
---@param glyph string
---@param spaced string Letterspaced name.
---@param trailing? string Right-aligned text.
---@param bTrailingSpace? boolean Leave room on the right for an action instead of drawing `trailing`.
function PANEL:PaintCaption(x, wide, glyph, spaced, trailing, bTrailingSpace)
    local tall = captionTall()
    local glyphSize = math.floor(ScreenScale(4.5))
    local y = math.floor(tall / 2) - ScreenScale(1)

    marauth.glyph:Draw(glyph, x, y - glyphSize / 2, glyphSize, MARAUTH_COLOR_WHITE_60)
    draw.SimpleText(spaced, "marauth.kit.section", x + glyphSize + ScreenScale(2), y, MARAUTH_COLOR_WHITE_70, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( trailing and !bTrailingSpace ) then
        draw.SimpleText(trailing, "marauth.kit.meta", x + wide, y, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    kit.Rule(x, tall - ScreenScale(3), wide, MARAUTH_COLOR_WHITE_10)
end

--- Draws the hint row: each hint a glyph or a key cap followed by a few words.
---@realm client
---@param x number
---@param y number
function PANEL:PaintHints(x, y)
    local hints = self:GetHints()
    local glyphSize = math.floor(ScreenScale(4))
    local gap = ScreenScale(8)

    for i = 1, #hints do
        local hint = hints[i]

        if ( hint.key ) then
            local keyWide = kit.TextSize(hint.key, "marauth.kit.meta") + ScreenScale(3)
            local keyTall = math.floor(ScreenScale(5.5))

            marauth.render().Rect(x, y - keyTall / 2, keyWide, keyTall):Outline(1):Color(255, 255, 255, 70):Draw()
            draw.SimpleText(hint.key, "marauth.kit.meta", x + keyWide / 2, y, MARAUTH_COLOR_WHITE_70, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            x = x + keyWide + ScreenScale(2)
        elseif ( hint.glyph ) then
            marauth.glyph:Draw(hint.glyph, x, y - glyphSize / 2, glyphSize, MARAUTH_COLOR_WHITE_40)
            x = x + glyphSize + ScreenScale(1.5)
        end

        local textWide = kit.TextSize(hint.text, "marauth.kit.small")
        draw.SimpleText(hint.text, "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        x = x + textWide + gap
    end
end

function PANEL:Paint(width, height)
    if ( IsValid(self.grid) and istable(self.boundInventory) ) then
        local used, total = self.grid:GetCellUsage()
        self.backpackSpaced = self.backpackSpaced or kit.Spaced(marauth.language:Get("inventory.origin.backpack"))

        self:PaintCaption(self.grid:GetX(), self.grid:GetWide(), "backpack", self.backpackSpaced, used .. " / " .. total)
    end

    if ( istable(self.containerInventory) and IsValid(self.containerGrid) and self.containerGrid:IsVisible() ) then
        local used, total = self.containerGrid:GetCellUsage()

        self:PaintCaption(self.containerGrid:GetX(), self.containerGrid:GetWide(), "package", self.containerSpaced or "", used .. " / " .. total, self.containerSort:IsVisible())
    end

    if ( self.hintY ) then
        self:PaintHints(self.grid:GetX(), self.hintY + math.floor(hintTall() / 2) + ScreenScale(1))
    end
end

--- Header for the tab shell: the tab's title and, on the right, what the character carries in money.
---@realm client
---@return table blocks Header descriptors for `marauth.tab:SetTabHeader`.
function PANEL:GetTabHeader()
    return { { text = "@inventory.tab.title" } }
end

--- Figures the shell shows on the right of its header for this tab, as `{ glyph, text }` entries.
---@realm client
---@return table meta
function PANEL:GetTabHeaderMeta()
    local client = marauth.client
    local character = marauth.util:IsValidPlayer(client) and client:GetCharacter() or nil
    if ( !istable(character) or !isfunction(character.GetCurrency) ) then return {} end

    return { { glyph = "coins", text = marauth.currency:Format(tonumber(character:GetCurrency()) or 0, true) } }
end

--- Asks the owning tab shell to re-title its header row. No-op when this composer isn't the mounted tab.
---@realm client
function PANEL:RefreshTabHeader()
    local shell = marauth.ui.tab
    if ( !IsValid(shell) or shell.activeTab != self ) then return end
    if ( !isfunction(shell.RefreshTabHeader) ) then return end

    shell:RefreshTabHeader()
end

vgui.Register("marauth.inventory", PANEL, "EditablePanel")

PANEL = {}

function PANEL:Init()
end

vgui.Register("marauth.tab.inventory", PANEL, "marauth.inventory")
