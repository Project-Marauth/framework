--- The kit's scrolling surfaces and builders. `marauth.kit.scroll` is a scroll panel that glides instead of stepping and shows a hairline bar only while it is in use. `marauth.kit.page` adds a reading column with responsive gutters, bottom breathing room, and builder methods that dock kit controls in order and stamp them into one reveal cascade.
---@realm client

local kit = marauth.kit

---@class marauth.kit.scroll : DScrollPanel
--- Smooth-scrolling panel with an auto-hiding hairline scrollbar. Wheel input sets a target that the view glides toward; dragging the grip or setting the scroll directly still works and simply moves the target with it.
local SCROLL = {}

function SCROLL:Init()
    kit.KeepDockOrder(self:GetCanvas())

    self.scrollTarget = 0
    self.scrollLast = 0
    self.barAlpha = 0
    self.lastActivity = 0

    local bar = self:GetVBar()
    bar:SetWide(ScreenScale(1.5))
    bar:SetHideButtons(true)
    bar.Paint = self.PaintTrack

    bar.btnGrip.Paint = function(grip, width, height)
        self:PaintGrip(grip, width, height)
    end
end

--- Paints nothing for the track; the grip alone shows position.
---@realm client
function SCROLL.PaintTrack()
end

--- Paints the grip as a hairline that fades in while the panel is hovered or scrolling.
---@realm client
---@param grip Panel
---@param width number
---@param height number
function SCROLL:PaintGrip(grip, width, height)
    if ( self.barAlpha <= 0.01 ) then return end

    marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 90 * self.barAlpha))
end

function SCROLL:OnMouseWheeled(delta)
    local bar = self:GetVBar()
    if ( !bar.Enabled ) then return false end

    local before = self.scrollTarget
    self.scrollTarget = math.Clamp(self.scrollTarget - delta * ScreenScale(30), 0, bar.CanvasSize)
    self.lastActivity = RealTime()

    return before != self.scrollTarget
end

--- Glides to a scroll offset.
---@realm client
---@param y number
function SCROLL:GlideTo(y)
    self.scrollTarget = math.max(0, tonumber(y) or 0)
    self.lastActivity = RealTime()
end

--- Glides until a child sits near the top of the view.
---@realm client
---@param panel Panel A descendant of this scroll panel.
function SCROLL:GlideToChild(panel)
    if ( !IsValid(panel) ) then return end

    self:InvalidateLayout(true)

    local _, y = self:GetCanvas():GetChildPosition(panel)
    self:GlideTo(y - ScreenScale(4))
end

--- Jumps to a scroll offset without gliding.
---@realm client
---@param y number
function SCROLL:JumpTo(y)
    self.scrollTarget = math.max(0, tonumber(y) or 0)
    self:GetVBar():SetScroll(self.scrollTarget)
    self.scrollLast = self:GetVBar():GetScroll()
end

--- The current scroll offset, for restoring after a rebuild.
---@realm client
---@return number y
function SCROLL:GetScrollY()
    return self:GetVBar():GetScroll()
end

--- Holds the scroll offset across an in-place rebuild. The emptied canvas clamps the scroll to zero before the new content is laid out, so the offset is re-applied over the next few frames once the rebuilt content has its height.
---@realm client
---@param y number
function SCROLL:HoldScroll(y)
    self.heldScroll = y
    self.heldFrames = 3
end

--- Re-applies a held scroll offset after laying out the rebuilt content, and lets go of it after a few frames.
---@realm client
function SCROLL:ApplyHeldScroll()
    self:GetCanvas():InvalidateLayout(true)
    self:InvalidateLayout(true)
    self:JumpTo(self.heldScroll)

    self.heldFrames = self.heldFrames - 1
    if ( self.heldFrames > 0 ) then return end

    self.heldScroll = nil
    self.kitSettled = nil
end

function SCROLL:Think()
    if ( self.heldScroll ) then
        self:ApplyHeldScroll()
    end

    local bar = self:GetVBar()
    local current = bar:GetScroll()

    if ( math.abs(current - self.scrollLast) > 0.5 ) then
        self.scrollTarget = current
        self.lastActivity = RealTime()
    end

    self.scrollTarget = math.Clamp(self.scrollTarget, 0, bar.Enabled and bar.CanvasSize or 0)

    if ( current != self.scrollTarget ) then
        bar:SetScroll(kit.Damp(current, self.scrollTarget, MARAUTH_KIT_DAMP_SMOOTH))
    end

    self.scrollLast = bar:GetScroll()

    local bShow = bar.Enabled and ( self:IsHovered() or self:IsChildHovered() or bar.Dragging or RealTime() - self.lastActivity < 0.8 )
    self.barAlpha = kit.Damp(self.barAlpha, bShow and 1 or 0, 10)
end

vgui.Register("marauth.kit.scroll", SCROLL, "DScrollPanel")

local ScrollBase = baseclass.Get("DScrollPanel")

---@class marauth.kit.page : marauth.kit.scroll
--- A page body: a scroll panel whose content fills its width, flush with the sub-tab strip above it. A page used outside a shell can cap its own column with `SetColumn`. Build it with the methods below rather than docking raw Derma.
local PAGE = {}

function PAGE:Init()
    self.column = false
    self.padTop = ScreenScale(2)
    self.padBottom = ScreenScale(10)
    self.gutter = -1

    kit.ResetCounters(self)
end

--- Caps the content column at a width in `ScreenScale` units, centring it with even gutters; false, the default, fills the pane.
---@realm client
---@param units number|false
function PAGE:SetColumn(units)
    self.column = isnumber(units) and units or false
    self.gutter = -1
    self:InvalidateLayout()
end

--- Sets the space above the first and below the last element.
---@realm client
---@param top number Pixels.
---@param bottom number Pixels.
function PAGE:SetEdgePadding(top, bottom)
    self.padTop = top
    self.padBottom = bottom
    self.gutter = -1
    self:InvalidateLayout()
end

function PAGE:PerformLayout(width, height)
    ScrollBase.PerformLayout(self, width, height)

    local gutter = 0
    if ( self.column ) then
        gutter = math.max(0, ( width - ScreenScale(self.column) ) / 2)
    end

    gutter = math.floor(gutter)
    if ( gutter == self.gutter ) then return end

    self.gutter = gutter
    self:GetCanvas():DockPadding(gutter, self.padTop, gutter, 0)
end

function PAGE:Rebuild()
    ScrollBase.Rebuild(self)

    local canvas = self:GetCanvas()
    canvas:SetTall(canvas:GetTall() + ( self.padBottom or 0 ))
end

--- Empties the page and restarts its cascade and section numbering. An in-place refresh keeps the scroll offset and builds its content already revealed, so data changing underneath the player neither jumps the page to the top nor replays the fade-in.
---@realm client
---@param bKeepScroll? boolean Keep the scroll offset, for an in-place refresh.
function PAGE:Reset(bKeepScroll)
    local scroll = self:GetScrollY()

    self:Clear()
    kit.ResetCounters(self)

    if ( !bKeepScroll ) then
        self.kitSettled = nil
        self.heldScroll = nil
        self:JumpTo(0)
        return
    end

    self.kitSettled = true
    self:HoldScroll(self.heldScroll or scroll)
end

--- Docks a page heading. See `marauth.kit.Hero`.
---@realm client
---@param title string
---@param eyebrow? string
---@param body? string
---@return Panel
function PAGE:Hero(title, eyebrow, body)
    return kit.Hero(self, title, eyebrow, body)
end

--- Docks a numbered section header. See `marauth.kit.Section`.
---@realm client
---@param title string
---@param opts? table
---@return Panel
function PAGE:Section(title, opts)
    return kit.Section(self, title, opts)
end

--- Docks wrapped prose. See `marauth.kit.Body`.
---@realm client
---@param text string
---@param color? Color
---@param font? string
---@return Panel
function PAGE:Body(text, color, font)
    return kit.Body(self, text, color, font)
end

--- Docks a list row. See `marauth.kit.Row`.
---@realm client
---@param primary string
---@param secondary? string
---@param opts? table
---@return Panel
function PAGE:Row(primary, secondary, opts)
    return kit.Row(self, primary, secondary, opts)
end

--- Docks a wrapping row of actions. See `marauth.kit.Actions`.
---@realm client
---@return Panel
function PAGE:Actions()
    return kit.Actions(self)
end

--- Docks a key and value line. See `marauth.kit.Detail`.
---@realm client
---@param caption string
---@param value string
---@param color? Color
---@return Panel
function PAGE:Detail(caption, value, color)
    return kit.Detail(self, caption, value, color)
end

--- Docks an empty state. See `marauth.kit.Empty`.
---@realm client
---@param title string
---@param body? string
---@return Panel
function PAGE:Empty(title, body)
    return kit.Empty(self, title, body)
end

--- Docks a back link. See `marauth.kit.Back`.
---@realm client
---@param label string
---@param callback fun()
---@return Panel
function PAGE:Back(label, callback)
    return kit.Back(self, label, callback)
end

vgui.Register("marauth.kit.page", PAGE, "marauth.kit.scroll")

--- Docks a page heading: eyebrow, wrapping display title and an optional lead paragraph. One per page at most, at the top.
---@realm client
---@param parent Panel
---@param title string
---@param eyebrow? string Small letterspaced line above the title.
---@param body? string Lead paragraph below the title.
---@return Panel
function kit.Hero(parent, title, eyebrow, body)
    local hero = parent:Add("marauth.kit.hero")
    hero:Dock(TOP)
    hero:DockMargin(0, ScreenScale(2), 0, ScreenScale(4))
    hero:SetInfo(title, eyebrow, body)
    kit.Stamp(parent, hero)

    return hero
end

--- Docks a section header. Sections are numbered in build order unless told otherwise.
---@realm client
---@param parent Panel
---@param title string
---@param opts? table { index?: number|false, trailing?: string }; `index = false` drops the ghost numeral.
---@return Panel
function kit.Section(parent, title, opts)
    opts = opts or {}

    local count = ( parent.kitSectionCount or 0 ) + 1
    parent.kitSectionCount = count

    local index = opts.index
    if ( index == nil ) then
        index = count
    end

    local section = parent:Add("marauth.kit.section")
    section:Dock(TOP)
    section:DockMargin(0, ScreenScale(count > 1 and 8 or 2), 0, ScreenScale(3))
    section:SetInfo(title, index or nil, opts.trailing)
    kit.Stamp(parent, section)

    return section
end

--- Docks wrapped prose.
---@realm client
---@param parent Panel
---@param text string
---@param color? Color Defaults to a muted white.
---@param font? string Defaults to `marauth.kit.body`.
---@return Panel
function kit.Body(parent, text, color, font)
    local label = parent:Add("marauth.kit.text")
    label:Dock(TOP)
    label:DockMargin(0, 0, 0, ScreenScale(3))
    label:SetFont(font or "marauth.kit.body")
    label:SetTextColor(color or MARAUTH_COLOR_WHITE_60)
    label:SetText(tostring(text or ""))
    kit.Stamp(parent, label)

    return label
end

--- Docks a micro caption, the label half of a field.
---@realm client
---@param parent Panel
---@param text string
---@return Panel
function kit.Caption(parent, text)
    local label = parent:Add("marauth.kit.text")
    label:Dock(TOP)
    label:SetWrap(false)
    label:SetAutoStretchVertical(false)
    label:SetFont("marauth.kit.meta")
    label:SetTextColor(MARAUTH_COLOR_WHITE_40)
    label:SetText(kit.Spaced(marauth.language:Translate(text)))
    label:SizeToContentsY()
    kit.Stamp(parent, label)

    return label
end

--- Docks a list row.
---@realm client
---@param parent Panel
---@param primary string
---@param secondary? string
---@param opts? table { accent?: Color, meta?: string, icon?: IMaterial|string, onClick?: fun(row: Panel), bSelected?: boolean }
---@return Panel
function kit.Row(parent, primary, secondary, opts)
    opts = opts or {}

    local row = parent:Add("marauth.kit.row")
    row:Dock(TOP)
    row:SetInfo(primary, secondary, opts.accent)
    row:SetMeta(opts.meta)
    row:SetIcon(opts.icon)
    row:SetSelected(opts.bSelected == true)

    if ( isfunction(opts.onClick) ) then
        row:SetClickable(true)
        row.DoClick = opts.onClick
    end

    kit.Stamp(parent, row)

    return row
end

--- Docks a row of actions that wraps onto further lines when the pane is too narrow. Add buttons with `marauth.kit.Action(row, ...)`.
---@realm client
---@param parent Panel
---@return Panel row A `DIconLayout`.
function kit.Actions(parent)
    local row = parent:Add("DIconLayout")
    row:Dock(TOP)
    row:DockMargin(0, ScreenScale(2), 0, ScreenScale(3))
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))
    row:SetTall(ScreenScale(11))
    row.Think = kit.ApplyReveal
    kit.Stamp(parent, row)

    return row
end

--- Adds an action button. Inside an actions row it flows; anywhere else, dock it yourself.
---@realm client
---@param parent Panel
---@param text string
---@param callback fun(button: Panel)
---@param opts? table { accent?: Color, bPrimary?: boolean, bLocked?: boolean, tip?: string, tipBody?: string, wide?: number, glyph?: string }
---@return Panel
function kit.Action(parent, text, callback, opts)
    opts = opts or {}

    local button = parent:Add("marauth.kit.action")

    if ( isnumber(opts.wide) ) then
        button:SetWide(opts.wide)
    end

    button:SetAction(text, opts.accent)
    button:SetGlyph(opts.glyph)
    button:SetPrimary(opts.bPrimary == true)
    button:SetLocked(opts.bLocked == true)
    button:SetCallback(callback)

    if ( isstring(opts.tip) ) then
        kit.Tip(button, opts.tip, opts.tipBody)
    end

    return button
end

--- Docks a row of selectable chips for filters and small pickers.
---@realm client
---@param parent Panel
---@param entries table Array of { id, name, color?, description? }; a description becomes the chip's tooltip.
---@param opts table { getSelected: fun(): any, setSelected: fun(id: any) }
---@return Panel row A `DIconLayout`.
function kit.ChoiceRow(parent, entries, opts)
    local row = parent:Add("DIconLayout")
    row:Dock(TOP)
    row:DockMargin(0, 0, 0, ScreenScale(3))
    row:SetSpaceX(ScreenScale(2))
    row:SetSpaceY(ScreenScale(2))
    row:SetTall(ScreenScale(10))
    row.Think = kit.ApplyReveal
    kit.Stamp(parent, row)

    for i = 1, #entries do
        local entry = entries[i]

        local chip = row:Add("marauth.kit.choice")
        chip:SetChoice(entry.name, entry.color)

        chip.Think = function(this)
            this:SetSelected(opts.getSelected() == entry.id)
        end

        chip.DoClick = function()
            opts.setSelected(entry.id)
        end

        if ( isstring(entry.description) ) then
            kit.Tip(chip, entry.name, entry.description)
        end
    end

    return row
end

--- Docks a key and value line.
---@realm client
---@param parent Panel
---@param caption string
---@param value string
---@param color? Color
---@return Panel
function kit.Detail(parent, caption, value, color)
    local detail = parent:Add("marauth.kit.detail")
    detail:Dock(TOP)
    detail:SetInfo(caption, value, color)
    kit.Stamp(parent, detail)

    return detail
end

--- Docks a progress rail.
---@realm client
---@param parent Panel
---@param fraction number In [0, 1].
---@param caption? string
---@param value? string
---@param accent? Color
---@return Panel
function kit.Progress(parent, fraction, caption, value, accent)
    local progress = parent:Add("marauth.kit.progress")
    progress:Dock(TOP)
    progress:DockMargin(0, 0, 0, ScreenScale(3))
    progress:SetInfo(caption, value, accent)
    progress:SetFraction(fraction)
    kit.Stamp(parent, progress)

    return progress
end

--- Docks an empty state.
---@realm client
---@param parent Panel
---@param title string
---@param body? string
---@return Panel
function kit.Empty(parent, title, body)
    local empty = parent:Add("marauth.kit.empty")
    empty:Dock(TOP)
    empty:SetInfo(title, body)
    kit.Stamp(parent, empty)

    return empty
end

--- Docks a back link for drill-down views.
---@realm client
---@param parent Panel
---@param label string
---@param callback fun()
---@return Panel
function kit.Back(parent, label, callback)
    local holder = parent:Add("Panel")
    holder:Dock(TOP)
    holder:DockMargin(0, 0, 0, ScreenScale(2))
    holder:SetTall(ScreenScale(10))
    holder.Think = kit.ApplyReveal
    kit.Stamp(parent, holder)

    local back = holder:Add("marauth.kit.back")
    back:Dock(LEFT)
    back:SetLabel(label)
    back:SetCallback(callback)

    return back
end
