---@class marauth.inventory.dragHover
--- Shared drag-hover preview + drop dispatch for individual slot cells. The backpack grid (`cl_ui_grid.lua`) paints its own preview at the parent level because the preview spans an arbitrary item footprint over a continuous grid; this helper handles the simpler case of fixed-size single-cell drop targets (misc / equipment / apparel docks) by registering a per-cell Receiver and an overlay painted in the cell's own look.
---@realm client
marauth.inventory.dragHover = marauth.inventory.dragHover or {}

--- Wires a slot cell as a drag-and-drop target with a coloured hover preview. While a compatible drag hovers the cell, `classify(origin)` decides whether to paint a `"valid"` (green), `"invalid"` (red), or `"combine"` (blue) verdict; returning nil suppresses the preview entirely. On release, `onDrop(origin, dragged)` fires regardless of the classify result so the caller can do its own rejection handling. Safe to call repeatedly on the same cell: the overlay installs at most once.
---@realm client
---@param cell Panel A `marauth.inventory.slot` instance.
---@param opts table Options table with `classify` (function(origin) -> "valid"|"invalid"|"combine"|nil) and `onDrop` (function(origin, dragged)) fields.
function marauth.inventory.dragHover:WireCell(cell, opts)
    if ( !IsValid(cell) or !istable(opts) ) then return end

    cell.dragHoverStatus = nil
    cell.dragHoverFrame  = 0

    cell:Receiver(MARAUTH_INVENTORY_DRAG_CHANNEL, function(_, dragged, dropped)
        local panel = istable(dragged) and dragged[1] or nil
        if ( !IsValid(panel) or !isfunction(panel.GetOrigin) ) then return end

        local origin = panel:GetOrigin()
        if ( !istable(origin) ) then return end

        if ( !dropped ) then
            cell.dragHoverStatus = isfunction(opts.classify) and opts.classify(origin) or nil
            cell.dragHoverFrame  = FrameNumber()
            return
        end

        cell.dragHoverStatus = nil
        if ( isfunction(opts.onDrop) ) then opts.onDrop(origin, dragged) end
    end)

    if ( cell.bDragHoverPainterInstalled ) then return end

    cell.bDragHoverPainterInstalled = true

    local prevPaintOver = cell.PaintOver
    cell.PaintOver = function(this, w, h)
        local frame = this.dragHoverFrame or 0
        if ( FrameNumber() - frame > 1 ) then
            this.dragHoverStatus = nil
        end

        if ( isfunction(prevPaintOver) ) then prevPaintOver(this, w, h) end

        if ( this.dragHoverStatus and isfunction(this.PaintDropStatus) ) then
            this:PaintDropStatus(this.dragHoverStatus, w, h)
        end
    end
end
