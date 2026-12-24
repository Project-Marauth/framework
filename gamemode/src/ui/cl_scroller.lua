--- Vertical scroll panel with eased wheel scrolling (`marauth.scroller.vertical`). Children added to it are reparented onto an inner canvas; `SetInverted` scrolls from the bottom up, as a chat log does.
---@class marauth.scroller.vertical : DPanel
local PANEL = {}

AccessorFunc(PANEL, "Padding", "Padding")
AccessorFunc(PANEL, "pnlCanvas", "Canvas")
AccessorFunc(PANEL, "m_bInverted", "Inverted", FORCE_BOOL)
AccessorFunc(PANEL, "m_bStackToTop", "StackToTop", FORCE_BOOL)

-- Pixels one wheel notch scrolls the vertical scroller.
local WHEEL_STEP_VERTICAL = 120

-- Pixels one wheel notch scrolls the horizontal scroller.
local WHEEL_STEP_HORIZONTAL = 175

-- Pixels per second the horizontal scroller moves while an arrow is held or a drag nears an edge.
local HOLD_SPEED = 500

-- Distance from either edge, in pixels, at which a drag starts scrolling the horizontal scroller.
local DRAG_EDGE = 30

-- Fraction of the remaining distance the scroll offset closes each frame.
local SCROLL_EASE = 0.1

--- Creates the canvas and the hidden scrollbar.
---@realm client
function PANEL:Init()
    self.pnlCanvas = vgui.Create("Panel", self)
    self.pnlCanvas:SetMouseInputEnabled(true)

    self.pnlCanvas.OnMousePressed = function(canvas, code)
        canvas:GetParent():OnMousePressed(code)
    end

    self.pnlCanvas.PerformLayout = function()
        self:PerformLayoutInternal()
        self:InvalidateParent()
    end

    self.VBar = self:Add("DVScrollBar")
    self.VBar:Dock(RIGHT)
    self.VBar:SetWide(0)

    self:SetPadding(0)
    self:SetMouseInputEnabled(true)

    self:SetPaintBackgroundEnabled(false)
    self:SetPaintBorderEnabled(false)
    self:SetPaintBackground(false)

    self.ScrollLerp = 0
    self.ScrollTarget = 0
end

--- Moves `panel` onto the canvas. When inverted and stacking to the top, newer panels sort above older ones.
---@realm client
---@param panel Panel The panel to add.
function PANEL:AddItem(panel)
    panel:SetParent(self:GetCanvas())

    if ( self:GetInverted() and self:GetStackToTop() ) then
        panel:SetZPos(-#self:GetCanvas():GetChildren())
    end
end

--- Routes every child parented to the scroller onto its canvas.
---@realm client
---@param child Panel The child just added.
function PANEL:OnChildAdded(child)
    self:AddItem(child)
end

--- Sizes the scroller to its canvas.
---@realm client
function PANEL:SizeToContents()
    self:SetSize(self.pnlCanvas:GetSize())
end

--- Returns the scrollbar.
---@realm client
---@return Panel vbar
function PANEL:GetVBar()
    return self.VBar
end

--- Returns the canvas that holds the scrolled children.
---@realm client
---@return Panel canvas
function PANEL:GetCanvas()
    return self.pnlCanvas
end

--- Returns the usable content width.
---@realm client
---@return number width
function PANEL:InnerWidth()
    return self.pnlCanvas:GetWide()
end

--- Fits the canvas height to its children, centring it when `m_bNoSizing` is set and it is shorter than the scroller.
---@realm client
function PANEL:Rebuild()
    self.pnlCanvas:SizeToChildren(false, true)

    if ( self.m_bNoSizing and self.pnlCanvas:GetTall() < self:GetTall() ) then
        self.pnlCanvas:SetPos(0, ( self:GetTall() - self.pnlCanvas:GetTall() ) * 0.5)
    end
end

--- Moves the scroll target by one wheel step, clamped to the content.
---@realm client
---@param delta number Wheel delta.
---@return boolean bHandled
function PANEL:OnMouseWheeled(delta)
    if ( self:GetInverted() ) then
        delta = -delta
    end

    self.ScrollTarget = self.ScrollTarget - delta * WHEEL_STEP_VERTICAL
    self.ScrollTarget = math.Clamp(self.ScrollTarget, 0, math.max(0, self.pnlCanvas:GetTall() - self:GetTall()))

    return true
end

--- Takes the scrollbar's offset as the new scroll target.
---@realm client
---@param offset number Scroll offset in pixels.
function PANEL:OnVScroll(offset)
    self.ScrollTarget = offset
end

--- Scrolls so `panel` sits in the vertical centre of the view.
---@realm client
---@param panel Panel A child of the canvas.
function PANEL:ScrollToChild(panel)
    self:InvalidateLayout(true)

    local _, y = self.pnlCanvas:GetChildPosition(panel)
    local _, height = panel:GetSize()

    self.ScrollTarget = y + height * 0.5 - self:GetTall() * 0.5
end

--- Eases the scroll offset toward its target and re-lays out while it is moving.
---@realm client
function PANEL:Think()
    local previousScroll = self.ScrollLerp
    self.ScrollLerp = Lerp(SCROLL_EASE, self.ScrollLerp, self.ScrollTarget)

    if ( math.abs(previousScroll - self.ScrollLerp) > 0.001 or math.abs(self.ScrollLerp - self.ScrollTarget) > 1 ) then
        self:InvalidateLayout()
    end
end

--- Sizes the scrollbar and canvas, clamps the scroll and positions the canvas at the current offset.
---@realm client
function PANEL:PerformLayoutInternal()
    local wide = self:GetWide()

    self:Rebuild()

    self.VBar:SetUp(self:GetTall(), self.pnlCanvas:GetTall())

    local maxScroll = math.max(0, self.pnlCanvas:GetTall() - self:GetTall())
    self.ScrollTarget = math.Clamp(self.ScrollTarget, 0, maxScroll)
    self.ScrollLerp = math.Clamp(self.ScrollLerp, 0, maxScroll)

    if ( self.VBar.Enabled ) then
        wide = wide - self.VBar:GetWide()
    end

    if ( self:GetInverted() ) then
        self.pnlCanvas:SetPos(0, self:GetTall() - self.pnlCanvas:GetTall() + self.ScrollLerp)
    else
        self.pnlCanvas:SetPos(0, -self.ScrollLerp)
    end

    self.pnlCanvas:SetWide(wide)
    self:Rebuild()
end

--- Lays out the canvas.
---@realm client
function PANEL:PerformLayout()
    self:PerformLayoutInternal()
end

--- Removes every child from the canvas.
---@realm client
function PANEL:Clear()
    return self.pnlCanvas:Clear()
end

vgui.Register("marauth.scroller.vertical", PANEL, "DPanel")

--- Horizontal scroller with eased motion, arrow buttons and optional drag-and-drop reordering (`marauth.scroller.horizontal`). Panels are added through `AddPanel` and laid out left to right.
---@class marauth.scroller.horizontal : Panel
PANEL = {}

AccessorFunc(PANEL, "m_iOverlap", "Overlap")
AccessorFunc(PANEL, "m_bShowDropTargets", "ShowDropTargets", FORCE_BOOL)

--- Creates the drag canvas and the two arrow buttons.
---@realm client
function PANEL:Init()
    self.Panels = {}
    self.OffsetX = 0
    self.OffsetXLerp = 0
    self.FrameTime = 0

    self.pnlCanvas = vgui.Create("DDragBase", self)
    self.pnlCanvas:SetDropPos("6")
    self.pnlCanvas:SetUseLiveDrag(false)

    self.pnlCanvas.OnModified = function()
        self:OnDragModified()
    end

    self.pnlCanvas.UpdateDropTarget = function(canvas, drop, target)
        if ( !self:GetShowDropTargets() ) then return end

        DDragBase.UpdateDropTarget(canvas, drop, target)
    end

    self.pnlCanvas.OnChildAdded = function(canvas, child)
        local dragName = canvas:GetDnD()
        if ( !dragName ) then return end

        child:Droppable(dragName)

        child.OnDrop = function()
            return self:DropChild(canvas, child)
        end
    end

    self:SetOverlap(0)

    self.btnLeft = self:Add("marauth.button", self)
    self.btnLeft:SetText("")

    self.btnRight = self:Add("marauth.button", self)
    self.btnRight:SetText("")
end

--- Reinserts a dropped `child` at the slot nearest the cursor.
---@realm client
---@param canvas Panel The drag canvas.
---@param child Panel The panel that was dropped.
---@return Panel child The same panel, as `DDragBase` expects.
function PANEL:DropChild(canvas, child)
    local x = canvas:LocalCursorPos()
    local closest = self.pnlCanvas:GetClosestChild(x, canvas:GetTall() / 2)
    local index = 0

    for i = 1, #self.Panels do
        if ( self.Panels[i] == closest ) then
            index = i

            break
        end
    end

    table.RemoveByValue(self.Panels, child)
    table.insert(self.Panels, index, child)

    self:InvalidateLayout()

    return child
end

--- Returns the canvas that holds the scrolled panels.
---@realm client
---@return Panel canvas
function PANEL:GetCanvas()
    return self.pnlCanvas
end

--- Sets the scroll offset in pixels and re-lays out immediately.
---@realm client
---@param x number Scroll offset.
function PANEL:SetScroll(x)
    self.OffsetX = x

    self:InvalidateLayout(true)
end

--- Scrolls so `panel` sits in the horizontal centre of the view.
---@realm client
---@param panel Panel A panel added through `AddPanel`.
function PANEL:ScrollToChild(panel)
    self:InvalidateLayout(true)

    local x = self.pnlCanvas:GetChildPosition(panel)

    self:SetScroll(x + panel:GetWide() / 2 - self:GetWide() / 2)
end

--- Sets whether dragged panels move live while dragging.
---@realm client
---@param bLive boolean
function PANEL:SetUseLiveDrag(bLive)
    self.pnlCanvas:SetUseLiveDrag(bLive)
end

--- Makes the panels reorderable by drag and drop under `name`.
---@realm client
---@param name string Drag-and-drop group name.
---@param bAllowCopy? boolean Whether a drop may copy instead of move.
function PANEL:MakeDroppable(name, bAllowCopy)
    self.pnlCanvas:MakeDroppable(name, bAllowCopy)
end

--- Appends `panel` to the end of the row.
---@realm client
---@param panel Panel The panel to add.
function PANEL:AddPanel(panel)
    self.Panels[#self.Panels + 1] = panel
    panel:SetParent(self.pnlCanvas)

    self:InvalidateLayout(true)
end

--- Removes every panel from the row.
---@realm client
function PANEL:Clear()
    self.pnlCanvas:Clear()
    self.Panels = {}
end

--- Scrolls by one wheel step.
---@realm client
---@param delta number Wheel delta.
---@return boolean bHandled
function PANEL:OnMouseWheeled(delta)
    self.OffsetX = self.OffsetX - delta * WHEEL_STEP_HORIZONTAL

    self:InvalidateLayout(true)

    return true
end

--- Scrolls while an arrow is held or a drag nears an edge, and eases the drawn offset toward the target.
---@realm client
function PANEL:Think()
    local frameTime = VGUIFrameTime() - self.FrameTime
    self.FrameTime = VGUIFrameTime()

    if ( self.btnRight:IsDown() ) then
        self.OffsetX = self.OffsetX + HOLD_SPEED * frameTime
        self:InvalidateLayout(true)
    end

    if ( self.btnLeft:IsDown() ) then
        self.OffsetX = self.OffsetX - HOLD_SPEED * frameTime
        self:InvalidateLayout(true)
    end

    if ( dragndrop.IsDragging() ) then
        local x = self:LocalCursorPos()

        if ( x < DRAG_EDGE ) then
            self.OffsetX = self.OffsetX - HOLD_SPEED * frameTime
        elseif ( x > self:GetWide() - DRAG_EDGE ) then
            self.OffsetX = self.OffsetX + HOLD_SPEED * frameTime
        end

        self:InvalidateLayout(true)
    end

    self.OffsetXLerp = Lerp(SCROLL_EASE, self.OffsetXLerp, self.OffsetX)

    self:PerformLayout()
end

--- Lays the panels out left to right, clamps the scroll and shows each arrow only when there is content past it.
---@realm client
function PANEL:PerformLayout()
    local width, height = self:GetSize()
    self.pnlCanvas:SetTall(height)

    local x = 0

    for i = 1, #self.Panels do
        local panel = self.Panels[i]
        if ( !IsValid(panel) or !panel:IsVisible() ) then continue end

        panel:SetPos(x, 0)
        panel:SetTall(height)

        if ( panel.ApplySchemeSettings ) then
            panel:ApplySchemeSettings()
        end

        if ( panel.GetDockMargin ) then
            local left, _, right = panel:GetDockMargin()
            x = x + ( left or 0 ) + ( right or 0 )
        end

        x = x + panel:GetWide() - self.m_iOverlap
    end

    self.pnlCanvas:SetWide(x + self.m_iOverlap)

    if ( width < self.pnlCanvas:GetWide() ) then
        self.OffsetX = math.Clamp(self.OffsetX, 0, self.pnlCanvas:GetWide() - width)
    else
        self.OffsetX = 0
    end

    self.pnlCanvas.x = -self.OffsetXLerp

    self.btnLeft:SetSize(15, 15)
    self.btnLeft:AlignLeft(4)
    self.btnLeft:AlignBottom(5)

    self.btnRight:SetSize(15, 15)
    self.btnRight:AlignRight(4)
    self.btnRight:AlignBottom(5)

    self.btnLeft:SetVisible(self.pnlCanvas.x < 0)
    self.btnRight:SetVisible(self.pnlCanvas.x + self.pnlCanvas:GetWide() > width)
end

--- Called after a drag reorders the panels. Override to react.
---@realm client
function PANEL:OnDragModified()
end

--- Builds the Derma example sheet for this control.
---@realm client
---@param className string Control class name.
---@param sheet Panel The example property sheet.
function PANEL:GenerateExample(className, sheet)
    local scroller = vgui.Create("marauth.scroller.horizontal")
    scroller:Dock(TOP)
    scroller:SetHeight(64)
    scroller:DockMargin(5, 50, 5, 50)
    scroller:SetOverlap(-4)

    for _ = 0, 16 do
        local image = vgui.Create("DImage", scroller)
        image:SetImage("scripted/breen_fakemonitor_1")
        scroller:AddPanel(image)
    end

    sheet:AddSheet(className, scroller, nil, true, true)
end

vgui.Register("marauth.scroller.horizontal", PANEL, "Panel")
