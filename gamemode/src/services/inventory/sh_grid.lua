---@class marauth.inventory
--- Backpack grid / placement helpers for `marauth.inventory.meta`. Pure positional logic, no networking, no DB. Operates on the same INVENTORY metatable populated in `sh_inventory.lua`; the `marauth.inventory.meta = marauth.inventory.meta or {}` idiom there guarantees we attach to the canonical table regardless of load order.
marauth.inventory      = marauth.inventory      or {}
marauth.inventory.meta = marauth.inventory.meta or {}
marauth.inventory.meta.__index = marauth.inventory.meta

local INVENTORY = marauth.inventory.meta

--- Resolves a two-stack swap without changing either stack; both footprints must fit without overlapping each other or any remaining items.
---@realm shared
---@param rowID number Dragged row id.
---@param x number Target cell X.
---@param y number Target cell Y.
---@param bSingle? boolean Move only the dragged row instead of its entire stack.
---@return table|nil targetRows Rows to move back to the source anchor, or nil when blocked.
---@return number|nil targetX Destination anchor X.
---@return number|nil targetY Destination anchor Y.
function INVENTORY:GetStackSwap(rowID, x, y, bSingle)
    rowID = tonumber(rowID)
    x, y = tonumber(x), tonumber(y)
    local source, definition = self:GetItem(rowID)
    if ( !istable(source) or !istable(definition) or !x or !y ) then return end
    if ( !self:IsValidBackpackPosition(x, y, 1, 1) ) then return end

    local excludeSet = {}
    for id, entry in pairs(self.items) do
        if ( id == rowID or (!bSingle and istable(entry) and entry.class == source.class and entry.x == source.x and entry.y == source.y) ) then
            excludeSet[id] = true
        end
    end

    local target, targetDefinition

    for id, entry in pairs(self.items) do
        if ( excludeSet[id] or !istable(entry) ) then continue end

        local item = marauth.item:Get(entry.class)
        if ( !istable(item) ) then continue end

        local width, height = tonumber(item.width) or 1, tonumber(item.height) or 1
        if ( x >= entry.x and x < entry.x + width and y >= entry.y and y < entry.y + height ) then
            target, targetDefinition = entry, item
            break
        end
    end

    if ( !target or (target.x == source.x and target.y == source.y) ) then return end

    local targetRows = {}
    for id, entry in pairs(self.items) do
        if ( istable(entry) and entry.class == target.class and entry.x == target.x and entry.y == target.y ) then
            targetRows[#targetRows + 1] = id
            excludeSet[id] = true
        end
    end

    local width, height = tonumber(definition.width) or 1, tonumber(definition.height) or 1
    local targetWidth, targetHeight = tonumber(targetDefinition.width) or 1, tonumber(targetDefinition.height) or 1
    if ( !self:IsBackpackRectFreeForStack(target.x, target.y, width, height, excludeSet) ) then return end
    if ( !self:IsBackpackRectFreeForStack(source.x, source.y, targetWidth, targetHeight, excludeSet) ) then return end
    if ( target.x < source.x + targetWidth and target.x + width > source.x and target.y < source.y + targetHeight and target.y + height > source.y ) then return end

    return targetRows, target.x, target.y
end

--- Counts items at exactly `(x, y)` with the given class. Used by the stack-cap check: same-class rows can share a cell up to `maxStack`; different classes are mutually exclusive. The leading underscore marks this as an internal helper: call sites inside the inventory subsystem are fine, external code should prefer `CountItem`.
---@realm shared
---@param class string Item class id to match.
---@param x number Cell X.
---@param y number Cell Y.
---@param excludeRowID? number rowID treated as already-removed for the test.
---@return number count Number of matching rows at the cell.
function INVENTORY:_CountAtCell(class, x, y, excludeRowID)
    local count = 0
    for rowID, entry in pairs(self.items) do
        if ( rowID == excludeRowID ) then continue end
        if ( !istable(entry) ) then continue end

        if ( entry.class == class and entry.x == x and entry.y == y ) then
            count = count + 1
        end
    end

    return count
end

--- True if `(x, y, width, height)` is empty in the backpack OR if the only items in that rect are same-class as `class` and adding one more wouldn't exceed the class's `maxStack`. maxStack semantics: `0` → infinite (always passes the cap check); `1` → strictly singular (no stacking); `>1` → up to N rows per cell.
---@realm shared
---@param x number Anchor cell X.
---@param y number Anchor cell Y.
---@param width number Footprint width in cells.
---@param height number Footprint height in cells.
---@param excludeRowID? number rowID treated as already-removed for the test.
---@param class? string Class id of the item being placed (or nil to require empty).
---@return boolean bFree True when the rect can accept the item.
function INVENTORY:IsBackpackRectFree(x, y, width, height, excludeRowID, class)
    if ( !self:IsValidBackpackPosition(x, y, width, height) ) then return false end

    local x2 = x + (tonumber(width)  or 1) - 1
    local y2 = y + (tonumber(height) or 1) - 1

    local definition = isstring(class) and marauth.item:Get(class) or nil
    local maxStack   = definition and (tonumber(definition.maxStack) or 1) or 0

    for rowID, entry in pairs(self.items) do
        if ( rowID == excludeRowID ) then continue end
        if ( !istable(entry) ) then continue end

        local entryDef = marauth.item:Get(entry.class)
        local sw = entryDef and (tonumber(entryDef.width)  or 1) or 1
        local sh = entryDef and (tonumber(entryDef.height) or 1) or 1
        local sx = tonumber(entry.x) or 1
        local sy = tonumber(entry.y) or 1
        local sx2 = sx + sw - 1
        local sy2 = sy + sh - 1

        if ( x > sx2 or x2 < sx or y > sy2 or y2 < sy ) then continue end

        if ( !definition or entry.class != class ) then return false end
        if ( sx != x or sy != y ) then return false end
        if ( maxStack == 1 ) then return false end
    end

    if ( definition and maxStack != 0 and maxStack > 1 ) then
        local existing = self:_CountAtCell(class, x, y, excludeRowID)
        if ( existing >= maxStack ) then return false end
    end

    return true
end

--- Searches for the top-left corner of the first cell that can accept the given class. Falls through to plain placement when class doesn't stack or no stackable cell exists.
---@realm shared
---@param class string Item class id to place.
---@param excludeRowID? number Row treated as already removed for placement.
---@return number|false x Anchor X, or false when no spot exists.
---@return number|nil y Anchor Y, or nil when no spot exists.
function INVENTORY:FindFirstEmptyPosition(class, excludeRowID)
    local definition = isstring(class) and marauth.item:Get(class) or nil
    if ( !definition ) then return false, nil end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1

    for y = 1, self:GetHeight() do
        for x = 1, self:GetWidth() do
            if ( self:IsBackpackRectFree(x, y, width, height, excludeRowID, class) ) then
                return x, y
            end
        end
    end

    return false, nil
end

--- Finds an existing stack with capacity before looking for an empty slot, ordered from top to bottom and left to right.
---@realm shared
---@param class string Item class id to place.
---@param excludeRowID? number Row treated as already removed for placement.
---@return number|false x Anchor X, or false when no spot exists.
---@return number|nil y Anchor Y, or nil when no spot exists.
function INVENTORY:FindStackOrEmptyPosition(class, excludeRowID)
    local definition = isstring(class) and marauth.item:Get(class) or nil
    if ( !istable(definition) ) then return false, nil end

    local width = tonumber(definition.width) or 1
    local height = tonumber(definition.height) or 1
    local targetX, targetY

    if ( tonumber(definition.maxStack) != 1 ) then
        local visited = {}

        for rowID, entry in pairs(self.items) do
            if ( rowID == excludeRowID or !istable(entry) or entry.class != class ) then continue end

            local cell = entry.x * 1000 + entry.y
            if ( visited[cell] ) then continue end

            visited[cell] = true
            if ( !self:IsBackpackRectFree(entry.x, entry.y, width, height, excludeRowID, class) ) then continue end

            if ( !targetY or entry.y < targetY or (entry.y == targetY and entry.x < targetX) ) then
                targetX, targetY = entry.x, entry.y
            end
        end
    end

    if ( targetX ) then return targetX, targetY end

    return self:FindFirstEmptyPosition(class, excludeRowID)
end

--- Returns a function handing out the anchor for each further row of `class`, in the order repeated `FindStackOrEmptyPosition` calls would, for anything placing many rows at once. It stays on one anchor until that stack is full, so the grid is searched once per stack rather than once per row. The caller must put each row in the items map before asking for the next anchor.
---@realm shared
---@param class string Item class id to place.
---@param x? number Preferred anchor X, used for as long as it can take the class.
---@param y? number Preferred anchor Y.
---@return fun(): number|false, number|nil nextAnchor Returns the next anchor, or false when nothing fits.
function INVENTORY:GetPlacer(class, x, y)
    local definition = marauth.item:Get(class)
    local width = definition and tonumber(definition.width) or 1
    local height = definition and tonumber(definition.height) or 1
    local maxStack = definition and tonumber(definition.maxStack) or 1
    local room = 0

    x, y = tonumber(x), tonumber(y)
    if ( !x or !y or x != math.floor(x) or y != math.floor(y) ) then x, y = nil, nil end

    return function()
        if ( room < 1 ) then
            if ( !x or !self:IsBackpackRectFree(x, y, width, height, nil, class) ) then
                x, y = self:FindStackOrEmptyPosition(class)
            end

            if ( !x ) then return false end

            room = maxStack == 0 and math.huge or maxStack - self:_CountAtCell(class, x, y)
        end

        room = room - 1

        return x, y
    end
end

--- Stack-aware variant of `IsBackpackRectFree`. Treats every rowID in `excludeSet` as removed for the test, and validates that adding `addCount` more same-class rows at the destination won't exceed the class's `maxStack`.
---@realm shared
---@param x number Anchor cell X.
---@param y number Anchor cell Y.
---@param width number Footprint width in cells.
---@param height number Footprint height in cells.
---@param excludeSet table `{[rowID] = true}` set; rows treated as removed.
---@param class string Item class id being placed.
---@param addCount number Number of rows being placed at the anchor.
---@return boolean bFree True when the rect can accept the stack.
function INVENTORY:IsBackpackRectFreeForStack(x, y, width, height, excludeSet, class, addCount)
    if ( !self:IsValidBackpackPosition(x, y, width, height) ) then return false end

    if ( !istable(excludeSet) ) then excludeSet = {} end

    local x2 = x + (tonumber(width)  or 1) - 1
    local y2 = y + (tonumber(height) or 1) - 1

    local definition = isstring(class) and marauth.item:Get(class) or nil
    local maxStack   = definition and (tonumber(definition.maxStack) or 1) or 0

    for rowID, entry in pairs(self.items) do
        if ( excludeSet[rowID] ) then continue end
        if ( !istable(entry) ) then continue end

        local entryDef = marauth.item:Get(entry.class)
        local sw = entryDef and (tonumber(entryDef.width)  or 1) or 1
        local sh = entryDef and (tonumber(entryDef.height) or 1) or 1
        local sx = tonumber(entry.x) or 1
        local sy = tonumber(entry.y) or 1
        local sx2 = sx + sw - 1
        local sy2 = sy + sh - 1

        if ( x > sx2 or x2 < sx or y > sy2 or y2 < sy ) then continue end

        if ( !definition or entry.class != class ) then return false end
        if ( sx != x or sy != y ) then return false end
        if ( maxStack == 1 ) then return false end
    end

    if ( definition and maxStack != 0 and maxStack > 1 ) then
        local existing = 0
        for rowID, entry in pairs(self.items) do
            if ( excludeSet[rowID] ) then continue end
            if ( !istable(entry) ) then continue end

            if ( entry.class == class and entry.x == x and entry.y == y ) then
                existing = existing + 1
            end
        end

        if ( existing + (tonumber(addCount) or 1) > maxStack ) then return false end
    end

    return true
end

--- Stack-aware empty-position search. Same scan order as `FindFirstEmptyPosition` but ignores `excludeSet` rows and validates via the stack-cap path. Optionally skips a `(forbidX, forbidY)` cell so SplitStack can avoid landing back on the source anchor.
---@realm shared
---@param class string Item class id to place.
---@param excludeSet table `{[rowID] = true}` set; rows treated as removed.
---@param addCount number Number of rows being placed at the anchor.
---@param forbidX? number Cell X to skip (e.g. the source anchor).
---@param forbidY? number Cell Y to skip (e.g. the source anchor).
---@return number|false x Anchor X, or false when no spot exists.
---@return number|nil y Anchor Y, or nil when no spot exists.
function INVENTORY:FindFirstEmptyPositionExcluding(class, excludeSet, addCount, forbidX, forbidY)
    local definition = isstring(class) and marauth.item:Get(class) or nil
    if ( !definition ) then return false, nil end

    local width  = tonumber(definition.width)  or 1
    local height = tonumber(definition.height) or 1

    for y = 1, self:GetHeight() do
        for x = 1, self:GetWidth() do
            if ( forbidX and x == forbidX and y == forbidY ) then continue end

            if ( self:IsBackpackRectFreeForStack(x, y, width, height, excludeSet, class, addCount) ) then
                return x, y
            end
        end
    end

    return false, nil
end

--- Approximate count of free tiles. Used by `HasSpaceForItem` for pre-flight insert checks. Each occupied cell is counted once even when multiple rows stack there (a stacked cell is still one tile).
---@realm shared
---@return number free Number of unoccupied tiles in the backpack.
function INVENTORY:CountEmptyTiles()
    local total = self:GetWidth() * self:GetHeight()
    local seen  = {}
    local used  = 0

    for _, entry in pairs(self.items) do
        if ( !istable(entry) ) then continue end

        local definition = marauth.item:Get(entry.class)
        local sw = definition and (tonumber(definition.width)  or 1) or 1
        local sh = definition and (tonumber(definition.height) or 1) or 1
        for dy = 0, sh - 1 do
            for dx = 0, sw - 1 do
                local key = (entry.x + dx) * 1000 + (entry.y + dy)
                if ( !seen[key] ) then
                    seen[key] = true
                    used = used + 1
                end
            end
        end
    end

    return total - used
end

-- ---------------------------------------------------------------------------
-- Sorted layout
-- ---------------------------------------------------------------------------

--- Pools an inventory's rows by class and deals them back out into stacks of at most `maxStack`, which is what merges the half-empty stacks a container collects over time. A class the registry no longer knows stays one row to a 1x1 stack, the footprint every placement check already gives it.
---@realm shared
---@param inventory table Inventory to read.
---@return table stacks Array of `{ category, name, class, width, height, area, rows }`.
local function buildSortStacks(inventory)
    local classRows = {}
    for rowID, entry in pairs(inventory.items) do
        if ( !istable(entry) ) then continue end

        classRows[entry.class] = classRows[entry.class] or {}
        table.insert(classRows[entry.class], rowID)
    end

    local stacks = {}
    for class, rowIDs in pairs(classRows) do
        table.sort(rowIDs)

        local definition = marauth.item:Get(class)
        local width    = definition and (tonumber(definition.width)  or 1) or 1
        local height   = definition and (tonumber(definition.height) or 1) or 1
        local maxStack = definition and (tonumber(definition.maxStack) or 1) or 1
        if ( maxStack < 1 ) then maxStack = math.huge end

        local stack

        for _, rowID in ipairs(rowIDs) do
            if ( !stack or #stack.rows >= maxStack ) then
                stack = {
                    category = marauth.item:GetCategoryLabel(definition and definition.category),
                    name     = string.lower(tostring(definition and definition.name or class)),
                    class    = class,
                    width    = width,
                    height   = height,
                    area     = width * height,
                    rows     = {},
                }
                stacks[#stacks + 1] = stack
            end

            stack.rows[#stack.rows + 1] = rowID
        end
    end

    return stacks
end

--- Orders stacks by category, largest footprint first inside one, then by name, so a sorted grid reads as labelled groups. Row ids break the last ties, which keeps a class's fullest stack first and the order strict.
---@realm shared
---@param a table Stack from `buildSortStacks`.
---@param b table Stack from `buildSortStacks`.
---@return boolean bBefore Whether `a` belongs before `b`.
local function compareByCategory(a, b)
    if ( a.category != b.category ) then return a.category < b.category end
    if ( a.area != b.area ) then return a.area > b.area end
    if ( a.name != b.name ) then return a.name < b.name end
    if ( a.class != b.class ) then return a.class < b.class end

    return a.rows[1] < b.rows[1]
end

--- Orders stacks by footprint alone, the order that packs tightest, for a grid too full to keep its categories together.
---@realm shared
---@param a table Stack from `buildSortStacks`.
---@param b table Stack from `buildSortStacks`.
---@return boolean bBefore Whether `a` belongs before `b`.
local function compareByFootprint(a, b)
    if ( a.area != b.area ) then return a.area > b.area end

    return compareByCategory(a, b)
end

--- Whether every cell of a footprint is still unclaimed in a packing pass.
---@realm shared
---@param occupied table Claimed cells keyed `x * 1000 + y`.
---@param x number Anchor cell X.
---@param y number Anchor cell Y.
---@param width number Footprint width in cells.
---@param height number Footprint height in cells.
---@return boolean bFree
local function isPackedRectFree(occupied, x, y, width, height)
    for cellY = y, y + height - 1 do
        for cellX = x, x + width - 1 do
            if ( occupied[cellX * 1000 + cellY] ) then return false end
        end
    end

    return true
end

--- Packs stacks in their current order, each into the first gap reading from the top-left corner. Tracks claimed cells in a flat map rather than through `IsBackpackRectFree`, because a client can ask for this repeatedly and that check walks every row for every cell.
---@realm shared
---@param stacks table Ordered stacks from `buildSortStacks`.
---@param gridWidth number Grid width in cells.
---@param gridHeight number Grid height in cells.
---@return table|nil layout rowID -> `{ x, y }`, or nil when a stack has nowhere to go.
local function packSortStacks(stacks, gridWidth, gridHeight)
    local occupied = {}
    local layout = {}

    for _, stack in ipairs(stacks) do
        local anchorX, anchorY

        for y = 1, gridHeight - stack.height + 1 do
            for x = 1, gridWidth - stack.width + 1 do
                if ( isPackedRectFree(occupied, x, y, stack.width, stack.height) ) then
                    anchorX, anchorY = x, y
                    break
                end
            end

            if ( anchorX ) then break end
        end

        if ( !anchorX ) then return nil end

        for cellY = anchorY, anchorY + stack.height - 1 do
            for cellX = anchorX, anchorX + stack.width - 1 do
                occupied[cellX * 1000 + cellY] = true
            end
        end

        for _, rowID in ipairs(stack.rows) do
            layout[rowID] = { x = anchorX, y = anchorY }
        end
    end

    return layout
end

--- Plans a tidy arrangement of this inventory without changing it: stacks of a class merged as far as `maxStack` allows, then packed from the top-left corner by category, or by size alone when the categories don't fit in order. Returns nil when neither order fits, which a very full grid of mixed shapes can manage even though its current arrangement evidently does.
---@realm shared
---@return table|nil layout rowID -> `{ x, y }`, or nil when no order fits.
function INVENTORY:GetSortedLayout()
    local stacks = buildSortStacks(self)
    local gridWidth, gridHeight = self:GetWidth(), self:GetHeight()

    table.sort(stacks, compareByCategory)
    local layout = packSortStacks(stacks, gridWidth, gridHeight)
    if ( layout ) then return layout end

    table.sort(stacks, compareByFootprint)

    return packSortStacks(stacks, gridWidth, gridHeight)
end
