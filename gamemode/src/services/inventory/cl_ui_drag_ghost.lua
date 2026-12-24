--- Shared drop-animation helper. The engine's dragndrop releases the dragged panel back to its original cell position the moment the mouse button is up, but the server echo that actually moves / equips / unequips the row arrives one or two frames later: without a smoothing layer, the player sees the panel snap back to where it came from and then teleport (or vanish) to wherever the inventory ended up. This helper spawns a transient ghost slot at the engine drag preview's last cursor position, glides it to the target cell, and (optionally) hides the source panel for the duration so the source's snap-back is invisible. On arrival the source is revealed and / or whatever caller bookkeeping is needed runs via `onComplete`.
---@realm client

---@class marauth.inventory.dragGhost
--- Drop-animation helper that glides a transient ghost slot from the cursor to a target cell while the server echo is in flight.
marauth.inventory.dragGhost = marauth.inventory.dragGhost or {}

local kit = marauth.kit

--- Damping rate of the glide, matching how items slide inside a grid so every move in the inventory reads as one motion.
local GHOST_RATE = 22

--- Closest the ghost gets, in pixels, before it lands.
local GHOST_SNAP_DISTANCE = 0.75

--- Longest a glide may run, in seconds, before the ghost lands regardless. Guards against a target that keeps moving.
local GHOST_MAX_TIME = 0.6

--- Ends a ghost's glide: removes it, reveals its source and runs the completion callback, each at most once.
---@realm client
---@param ghost Panel
local function land(ghost)
    if ( ghost.bLanded ) then return end

    ghost.bLanded = true

    local sourcePanel = ghost.ghostSource
    if ( IsValid(sourcePanel) and sourcePanel.bDropAnimHidden ) then
        sourcePanel:SetVisible(true)
        sourcePanel.bDropAnimHidden = nil
    end

    local onComplete = ghost.ghostComplete
    ghost:Remove()

    if ( isfunction(onComplete) ) then onComplete() end
end

--- `Think` of a ghost: one damped step toward its target, landing when it arrives or runs out of time.
---@realm client
---@param ghost Panel
local function stepGhost(ghost)
    ghost.ghostX = kit.Damp(ghost.ghostX, ghost.ghostTargetX, GHOST_RATE)
    ghost.ghostY = kit.Damp(ghost.ghostY, ghost.ghostTargetY, GHOST_RATE)
    ghost:SetPos(math.Round(ghost.ghostX), math.Round(ghost.ghostY))

    local bArrived = math.abs(ghost.ghostX - ghost.ghostTargetX) < GHOST_SNAP_DISTANCE and math.abs(ghost.ghostY - ghost.ghostTargetY) < GHOST_SNAP_DISTANCE
    if ( bArrived or RealTime() - ghost.ghostStart > GHOST_MAX_TIME ) then
        land(ghost)
    end
end

--- Launches a ghost of an item inside `parent` from a start position to a target, both in `parent`'s local coordinates.
---@realm client
---@param parent Panel Container the ghost lives in.
---@param class string Item id the ghost shows.
---@param wide number Ghost width in pixels.
---@param tall number Ghost height in pixels.
---@param startX number
---@param startY number
---@param targetX number
---@param targetY number
---@param opts? table `{ sourcePanel?, onComplete?, count?, style? }`.
---@return Panel|nil ghost
function marauth.inventory.dragGhost:Launch(parent, class, wide, tall, startX, startY, targetX, targetY, opts)
    if ( !IsValid(parent) ) then return nil end

    opts = opts or {}

    local ghost = parent:Add("marauth.inventory.slot")
    ghost:SetMouseInputEnabled(false)
    ghost:SetStyle(opts.style or "item")
    ghost:SetItem(isstring(class) and class or "")
    ghost:SetCount(opts.count or 1)
    ghost:SetSize(math.floor(wide), math.floor(tall))
    ghost:SetPos(math.Round(startX), math.Round(startY))
    ghost:MoveToFront()

    ghost.ghostX, ghost.ghostY = startX, startY
    ghost.ghostTargetX, ghost.ghostTargetY = targetX, targetY
    ghost.ghostStart = RealTime()
    ghost.ghostSource = opts.sourcePanel
    ghost.ghostComplete = opts.onComplete
    ghost.Think = stepGhost

    if ( IsValid(opts.sourcePanel) ) then
        opts.sourcePanel:SetVisible(false)
        opts.sourcePanel.bDropAnimHidden = true
    end

    return ghost
end

--- Spawns the ghost and glides it from the cursor to `(targetX, targetY)` inside `parent`'s local coordinates. If `sourcePanel` is supplied it's hidden for the duration and revealed on arrival (refresh / server-echo paths typically reposition that panel during the glide, so revealing it at the end puts it wherever the inventory believes it lives now). `onComplete` runs after the ghost is removed and the source is revealed.
---@realm client
---@param parent Panel The container the ghost lives in. Target coords are in this panel's local space; the cursor start position is converted from screen coords via `parent:ScreenToLocal`.
---@param sourcePanel Panel|nil Persistent source panel to hide for the duration (e.g. a misc occupied cell during a swap). Pass nil when there's no persistent source: for example a slot → backpack move where the slot cell just empties out on refresh.
---@param targetX number Local X in `parent`.
---@param targetY number Local Y in `parent`.
---@param size number Cell size in pixels (square).
---@param class string Item id used to populate the ghost.
---@param onComplete function|nil Optional callback invoked after the glide finishes; ghost is already removed and the source revealed by that point.
---@param style? string Look of the ghost, "item" (default) or "node".
function marauth.inventory.dragGhost:Slide(parent, sourcePanel, targetX, targetY, size, class, onComplete, style)
    if ( !IsValid(parent) ) then return end

    local startX, startY = parent:ScreenToLocal(gui.MouseX() + 8 - size * 0.5, gui.MouseY() + 8 - size * 0.5)

    self:Launch(parent, class, size, size, startX, startY, targetX, targetY, {
        sourcePanel = sourcePanel,
        onComplete = onComplete,
        style = style,
    })
end
