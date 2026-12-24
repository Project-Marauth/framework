DEFINE_BASECLASS("DButton")

-- Drag-and-drop channel name. Receivers (the backpack grid and the equipment / apparel docks) match by this string.
MARAUTH_INVENTORY_DRAG_CHANNEL = MARAUTH_INVENTORY_DRAG_CHANNEL or "marauth.inv.item"

local kit = marauth.kit

--- Whether the inventory's drag modifier (either shift key) is currently held. On the quick-transfer key it does the opposite of a drag and sends the whole stack instead of one row. On a drag, shift means "this press is a drag, not a click": it peels a single row off a stack instead of carrying the whole one, and it suppresses click-to-inspect so the item card can't open under a press the player meant as a grab. The suppression matters most with a container open, where the card and the container grid share the left pane, so opening the card takes the container the player is dragging out of off the screen mid-gesture.
---@realm client
---@return boolean bHeld Whether either shift key is down.
function marauth.inventory:IsDragModifierHeld()
    return input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
end

---@class marauth.inventory.slot : DButton
--- One inventory cell. Three looks share the behaviour: "item", an item floating on the grid with a soft wash, its name and its count, nothing boxed; "node", a round character-side slot that shows its kind as a line glyph while empty and its item once filled; "plain", the bare item for icons other panels embed. Every look shows the item as a live `marauth.model` preview.
local PANEL = {}

AccessorFunc(PANEL, "bSelected", "Selected", FORCE_BOOL)
AccessorFunc(PANEL, "icon", "Icon")
AccessorFunc(PANEL, "iconColor", "IconColor")

-- Default tint applied to the empty-slot background icon. Dim white so the icon reads as a hint rather than competing with item models when full. Override per-slot via `SetIconColor(Color(...))`; alpha controls translucency.
local DEFAULT_ICON_COLOR = Color(255, 255, 255, 70)

-- Height of the condition line along the bottom of an item, as a share of the cell. Thin enough to read as a gauge on the item rather than as another element competing with it.
local CONDITION_LINE_HEIGHT = 0.035

-- Share of a node's diameter its glyph and its item fill.
local NODE_GLYPH_SHARE = 0.42
local NODE_ITEM_SHARE = 0.66

-- Smallest on-screen cell, in pixels, that still gets a name label; below it the name would be cut to nothing.
local LABEL_MIN_CELL = 44

function PANEL:Init()
    self:SetText("")
    self:SetDoubleClickingEnabled(true)
    self.item = ""
    self.count = 1
    self.origin = nil
    self.rowID = 0
    self.icon = nil
    self.iconColor = DEFAULT_ICON_COLOR
    self.iconMaterial = nil
    self.glyph = nil
    self.style = "item"
    self.bLabel = false
    self.canConfiscate = false
    self.iconCamData = nil
    self.bDurable = false
    self.maxDurability = MARAUTH_DURABILITY_MAX
    self.hoverFrac = 0
    self.selectedFrac = 0
end

--- Picks the cell's look: "item" (default), "node" or "plain".
---@realm client
---@param style string
function PANEL:SetStyle(style)
    self.style = ( style == "node" or style == "plain" ) and style or "item"
    self:InvalidateLayout()
end

--- Returns the cell's look.
---@realm client
---@return string style
function PANEL:GetStyle()
    return self.style or "item"
end

--- Shows the item's name along the bottom of the cell. The grid turns this on; embedded icons leave it off.
---@realm client
---@param bVisible boolean
function PANEL:SetLabelVisible(bVisible)
    self.bLabel = bVisible == true
end

--- Sets the empty-slot background icon. Pass a material path string, a `Material(...)` IMaterial, or nil to clear. The icon only renders when the slot has no item: populating it via SetItem hides the icon.
---@realm client
---@param value string|IMaterial|nil Material path, IMaterial, or nil to clear.
function PANEL:SetIcon(value)
    self.icon = value

    if ( isstring(value) ) then
        self.iconMaterial = Material(value, "smooth mips")
    elseif ( type(value) == "IMaterial" ) then
        self.iconMaterial = value
    else
        self.iconMaterial = nil
    end
end

--- Sets the line glyph an empty slot shows (see `marauth.glyph`), drawn in place of the background icon when its texture is available.
---@realm client
---@param name? string Glyph name, or nil to clear.
function PANEL:SetGlyph(name)
    self.glyph = isstring(name) and name != "" and name or nil
end

--- Sets the tint applied to the empty-slot background icon. Alpha is the translucency knob (0 = invisible, 255 = opaque). Pass nil to restore the default dim-white tint.
---@realm client
---@param color Color|nil Tint colour, or nil to restore the default.
function PANEL:SetIconColor(color)
    self.iconColor = IsColor(color) and color or DEFAULT_ICON_COLOR
end

--- Sets the item id displayed in this slot. Looking the id up in the registry tells us which model to render and what tooltip text to attach. Pass an empty string to clear the visual (used on empty cells, which never have an item id).
--
-- No-ops when the id is unchanged so the grid's diff-based refresh can safely re-call this on every Refresh without rebuilding the item view.
---@realm client
---@param value string Item id, or "" to clear.
function PANEL:SetItem(value)
    local next = isstring(value) and value or ""
    if ( self.item == next ) then return end

    self.item = next
    self:RefreshItemView()
end

--- Returns the item id currently displayed in this slot, or "" when empty.
---@realm client
---@return string item Item id, or "" when the slot is empty.
function PANEL:GetItem()
    return self.item or ""
end

--- Sets the stack count rendered in the corner. Counts of 1 or less render nothing (we don't want a "1" overlay on every single item).
---@realm client
---@param value number Stack count (clamped to a minimum of 1).
function PANEL:SetCount(value)
    local count = math.max(1, tonumber(value) or 1)
    if ( self.count == count ) then return end

    self.count = count
    self.countText = count > 1 and ( "x" .. count ) or nil
end

--- Returns the stack count rendered in the corner.
---@realm client
---@return number count Current stack count (at least 1).
function PANEL:GetCount()
    return self.count or 1
end

--- Refreshes row-specific text without rebuilding the item view: the tooltip and the name label.
---@param rowID? number Item instance id.
---@param entry? table Visible row including declared display metadata.
function PANEL:SetRowData(rowID, entry)
    self.rowID = tonumber(rowID) or 0
    self.itemEntry = entry

    local definition = marauth.item:Get(self:GetItem())
    if ( !definition ) then return end

    if ( IsValid(self.iconPanel) and isfunction(definition.GetModelMaterial) ) then
        self.iconPanel:SetMaterialOverride(definition:GetModelMaterial(entry, rowID))
    end

    local name = marauth.language:Translate(definition:GetName(entry, rowID))
    local desc = marauth.language:Translate(definition:GetDescription(entry, rowID))
    local tooltip = name
    if ( desc != "" ) then tooltip = tooltip .. "\n" .. desc end

    local details = {}
    if ( definition.dropOnDeath ) then details[#details + 1] = marauth.language:Get("inventory.tooltip.death_drop") end
    if ( definition.permanent or definition.soulBound ) then details[#details + 1] = marauth.language:Get("inventory.tooltip.bound") end
    if ( #details > 0 ) then tooltip = tooltip .. "\n\n" .. table.concat(details, "\n") end

    self:SetTooltip(tooltip)

    if ( self.labelSource != name ) then
        self.labelSource = name
        self.spacedLabel = kit.Spaced(name)
        self.fittedLabel = nil
    end
end

--- (Re)builds the model preview child and the hover tooltip from the current item id. Safe to call repeatedly; the previous preview is removed.
---@realm client
function PANEL:RefreshItemView()
    if ( IsValid(self.iconPanel) ) then
        self.iconPanel:Remove()
        self.iconPanel = nil
    end

    self:SetTooltip(nil)

    self.bDurable = false
    self.maxDurability = MARAUTH_DURABILITY_MAX
    self.labelSource = nil
    self.spacedLabel = nil
    self.fittedLabel = nil

    local id = self:GetItem()
    if ( id == "" ) then
        self.canConfiscate = false
        self.iconCamData = nil
        self.definition = nil
        self:SetCursor("arrow")
        return
    end

    local definition = marauth.item:Get(id)
    if ( !istable(definition) ) then return end

    self.definition = definition
    self.canConfiscate = definition.canConfiscate == true
    self.iconCamData = istable(definition.iconCamData) and definition.iconCamData or nil

    self.bDurable = marauth.durability:IsTracked(definition)
    self.maxDurability = marauth.durability:GetMax(definition)

    self:SetCursor("hand")

    self:BuildModel(definition)

    self:SetRowData(self.rowID, self.itemEntry)
    self:InvalidateLayout()
end

--- Creates the model preview child for a definition. The model is held still: an item has nothing to animate, and skipping the per-frame animation is most of what a preview costs beyond its draw.
---@realm client
---@param definition table
function PANEL:BuildModel(definition)
    local model = isstring(definition.model) and definition.model or ""
    if ( model == "" ) then return end

    local icon = self:Add("marauth.model")
    icon:SetMouseInputEnabled(false)
    icon:SetStatic(true)
    icon:SetModel(model, definition.skin)
    icon:SetProxyColors(definition.proxyColors)

    if ( self.iconCamData and isangle(self.iconCamData.entAng) ) then
        icon.entAng = self.iconCamData.entAng

        if ( IsValid(icon.Entity) ) then
            icon.Entity:SetAngles(self.iconCamData.entAng)
        end
    end

    self.iconPanel = icon
end

--- Frames the item preview so the whole model fits inside the cell, honouring the item definition's `iconCamData` when it declares one. The framing itself lives on `marauth.model` (`PANEL:FitCamera`) so the inventory grid and the spawnmenu's item tab cannot drift apart.
---@realm client
function PANEL:RenderIcon()
    if ( !IsValid(self.iconPanel) ) then return end

    self.iconPanel:FitCamera(self.iconCamData)
end

--- The rectangle the item itself is drawn in, inside the cell, for the current look.
---@realm client
---@param width number
---@param height number
---@return number x
---@return number y
---@return number wide
---@return number tall
function PANEL:GetItemRect(width, height)
    if ( self.style == "node" ) then
        local size = math.floor(math.min(width, height) * NODE_ITEM_SHARE)

        return math.floor(( width - size ) / 2), math.floor(( height - size ) / 2), size, size
    end

    local pad = self.style == "plain" and 0 or math.floor(math.min(width, height) * 0.08)

    return pad, pad, width - pad * 2, height - pad * 2
end

function PANEL:PerformLayout(width, height)
    if ( !IsValid(self.iconPanel) ) then return end

    local x, y, wide, tall = self:GetItemRect(width, height)

    self.iconPanel:SetPos(x, y)
    self.iconPanel:SetSize(wide, tall)
    self:RenderIcon()
end

--- Tags this panel with a descriptor identifying where its item lives inside the inventory, and registers the panel as Droppable on the shared drag channel. Receivers read this to dispatch the right network request based on the source.
--
-- Origin shapes: `{ kind = "backpack",  instanceID = N }` `{ kind = "equipment", slot = key [, miscIndex = N] }` `{ kind = "apparel",   slot = key }`
--
-- Empty cells leave origin nil and are not registered with the drag system. Pass nil to clear (the panel becomes non-draggable on next render; the engine doesn't expose an "un-droppable" call so the existing Droppable tag persists for this panel's lifetime).
---@realm client
---@param origin table|nil Origin descriptor identifying where the item lives, or nil to clear.
function PANEL:SetOrigin(origin)
    self.origin = istable(origin) and origin or nil
    self.rowID = self.origin and ( tonumber(self.origin.instanceID) or 0 ) or 0

    if ( self.origin ) then
        self:Droppable(MARAUTH_INVENTORY_DRAG_CHANNEL)
    end
end

--- Returns the origin descriptor tagged onto this slot, or nil for empty cells.
---@realm client
---@return table|nil origin Origin descriptor, or nil when unset.
function PANEL:GetOrigin()
    return self.origin
end

--- Resolves the condition of the row this cell is showing. Returns nil for an empty cell, for an item that does not wear, and for a cell with no row behind it, which is what the painters branch on. A stack reports its anchor row: the anchor is the row the Use verb spends and the row a drag carries first, so it is the one whose condition the player is actually about to work.
---@realm client
---@return number|nil condition Current condition points.
---@return number|nil max The item's ceiling.
---@return number|nil fraction `condition / max`, in `[0, 1]`.
function PANEL:GetCondition()
    if ( !self.bDurable ) then return nil end

    local rowID = tonumber(self.rowID) or 0
    if ( rowID <= 0 ) then return nil end

    local max = tonumber(self.maxDurability) or MARAUTH_DURABILITY_MAX
    local value = math.Clamp(marauth.durability:Get(rowID) or max, MARAUTH_DURABILITY_BROKEN, max)

    return value, max, value / max
end

--- Whether the condition gauge shows on this cell: only for an item that has started to wear.
---@realm client
---@return boolean bShown
function PANEL:HasConditionGauge()
    local _, _, fraction = self:GetCondition()

    return fraction != nil and fraction < 1
end

--- Draws the condition gauge along the bottom edge of the cell. Kept off pristine items on purpose: a gauge under every weapon in the bag is noise, and the point of it is to catch the eye when something has started to go. A broken row always draws, full width and in the broken colour, because that one has to be unmissable.
---@realm client
---@param x number Left edge.
---@param y number Top edge.
---@param width number Width.
---@param height number Height.
function PANEL:PaintCondition(x, y, width, height)
    local _, _, fraction = self:GetCondition()
    if ( !fraction or fraction >= 1 ) then return end

    local lineHeight = math.max(2, math.floor(height * CONDITION_LINE_HEIGHT))
    local lineY = y + height - lineHeight
    local filled = ( fraction <= 0 ) and width or math.max(lineHeight, width * fraction)

    marauth.render.Draw(0, x, lineY, width, lineHeight, MARAUTH_COLOR_WHITE_10)
    marauth.render.Draw(0, x, lineY, filled, lineHeight, marauth.durability:GetColor(fraction))
end

--- Returns what using the item in this cell would do to the status bars, for the character side's hover preview. Returns nil for an empty cell, an item with no stat effects, and a broken row, since a broken item cannot be used.
---@realm client
---@return table|nil effects Signed point changes keyed by bar id.
function PANEL:GetStatEffects()
    local definition = marauth.item:Get(self:GetItem())
    if ( !istable(definition) or !isfunction(definition.GetStatEffects) ) then return nil end
    if ( self.bDurable and marauth.durability:IsBroken(self.rowID) ) then return nil end

    return definition:GetStatEffects(marauth.client, self.itemEntry, self.rowID)
end

function PANEL:OnCursorEntered()
    if ( !IsValid(marauth.client) or self:GetItem() == "" ) then return end

    marauth.client:EmitSound(MARAUTH_SOUNDS_BUTTON_HOVER, 75, 100, 0.6, CHAN_STATIC)
end

function PANEL:OnCursorExited()
end

--- Consumes the transfer binding on occupied container/backpack slots and delegates other presses to DButton so dragging stays intact.
---@realm client
---@param code number Pressed mouse button.
function PANEL:OnMousePressed(code)
    local parent = self:GetParent()
    if ( IsValid(parent) and isfunction(parent.HandleSlotTransfer) and parent:HandleSlotTransfer(self, code) ) then
        self:OnDepressed()
        return
    end

    return BaseClass.OnMousePressed(self, code)
end

--- Supports mouse-wheel bindings for quick transfers.
---@realm client
---@param delta number Wheel direction.
---@return boolean|nil bHandled Whether the wheel requested a transfer.
function PANEL:OnMouseWheeled(delta)
    if ( delta == 0 ) then return end

    local parent = self:GetParent()
    local code = delta > 0 and MOUSE_WHEEL_UP or MOUSE_WHEEL_DOWN
    if ( IsValid(parent) and isfunction(parent.HandleSlotTransfer) and parent:HandleSlotTransfer(self, code) ) then
        self:OnDepressed()
        return true
    end
end

--- Plays click feedback for ordinary presses and quick transfers.
function PANEL:OnDepressed()
    if ( !IsValid(marauth.client) ) then return end

    marauth.client:EmitSound(MARAUTH_SOUNDS_BUTTON_CLICK, 75, 100, 1, CHAN_STATIC)
end

-- Fired by dragndrop.StartDragging the moment the engine promotes a held mouse button into an actual drag, so the grab foley lands when the item leaves its cell rather than on every click. The stock implementation lives on the Panel metatable (not on DButton's control table, so `BaseClass` can't reach it) and sets the `Dragging` flag the drag machinery relies on, so call it through explicitly before decorating.
local PANEL_META = FindMetaTable("Panel")

function PANEL:OnStartDragging()
    PANEL_META.OnStartDragging(self)

    marauth.inventory:EmitGrabSound()
end

-- Release half of the grab pair. This lives on the drag itself rather than in the drop-animation funnels so a drag let go over dead space still lands a sound, and so an accepted drop can't emit twice (the ghost slide and the grid's own drop anim both run on this same frame).
function PANEL:OnStopDragging()
    PANEL_META.OnStopDragging(self)

    marauth.inventory:EmitGrabSound()
end

function PANEL:DoDoubleClick()
    local parent = self:GetParent()
    if ( !IsValid(parent) or !isfunction(parent.HandleSlotDoubleClick) ) then return end

    parent:HandleSlotDoubleClick(self)
end

--- Draws the empty-slot hint: the line glyph when it is available, the background icon otherwise.
---@realm client
---@param x number
---@param y number
---@param size number
---@param color Color
function PANEL:PaintEmptyHint(x, y, size, color)
    if ( self.glyph and marauth.glyph:Draw(self.glyph, x, y, size, color) ) then return end
    if ( !self.iconMaterial ) then return end

    local inset = size * 0.1

    surface.SetDrawColor(color.r, color.g, color.b, color.a)
    surface.SetMaterial(self.iconMaterial)
    surface.DrawTexturedRect(x + inset, y + inset, size - inset * 2, size - inset * 2)
end

--- Updates the damped hover and selection fractions every look shares.
---@realm client
function PANEL:UpdateFractions()
    local bHovered = self:IsHovered() and ( self:GetItem() != "" or self.style == "node" )
    self.hoverFrac = kit.Damp(self.hoverFrac or 0, ( bHovered or self:GetSelected() ) and 1 or 0)
    self.selectedFrac = kit.Damp(self.selectedFrac or 0, self:GetSelected() and 1 or 0)
end

function PANEL:Paint(width, height)
    self:UpdateFractions()

    if ( self.style == "node" ) then
        self:PaintNode(width, height)
        return
    end

    if ( self:GetItem() == "" ) then
        if ( self.style == "item" and ( self.glyph or self.iconMaterial ) ) then
            local size = math.min(width, height) * 0.5
            self:PaintEmptyHint(( width - size ) / 2, ( height - size ) / 2, size, self.iconColor or DEFAULT_ICON_COLOR)
        end

        return
    end

    if ( self.style != "item" ) then return end

    local glow = self:GetGlowColor(self.hoverFrac, self.selectedFrac)
    if ( IsColor(glow) and glow.a > 0 ) then
        marauth.render().Rect(0, 0, width, height):Material(MARAUTH_MATERIAL_GRADIENT_RADIAL):Color(glow.r, glow.g, glow.b, glow.a):Draw()
        return
    end

    local wash = 14 + 16 * self.hoverFrac + 10 * self.selectedFrac

    marauth.render().Rect(0, 0, width, height):Material(MARAUTH_MATERIAL_GRADIENT_RADIAL):Color(255, 255, 255, wash):Draw()
end

--- Resolves the glow drawn behind the item in place of the plain wash. Contraband (`canConfiscate`) glows red; everything else returns nil and keeps the wash. Panels that embed a slot can replace this method on the instance to hide or recolour the glow. Called every paint frame, so keep overrides cheap.
---@realm client
---@param hover number Hover animation fraction in [0, 1].
---@param selected number Selection animation fraction in [0, 1].
---@return Color|nil color Glow colour, nil for the plain wash.
function PANEL:GetGlowColor(hover, selected)
    if ( !self.canConfiscate ) then return nil end

    return ColorAlpha(MARAUTH_COLOR_CONTRABAND_GLOW, math.min(255, 110 + 60 * hover + 40 * selected))
end

--- Paints the round character-side look: a hairline ring that firms up when the slot holds something, the slot's glyph while it is empty, the item once filled, and the item's condition as an arc under it.
---@realm client
---@param width number
---@param height number
function PANEL:PaintNode(width, height)
    local diameter = math.min(width, height)
    local radius = diameter / 2
    local cx, cy = width / 2, height / 2
    local bFilled = self:GetItem() != ""
    local hover = self.hoverFrac
    local selected = self.selectedFrac

    if ( bFilled ) then
        marauth.render.DrawCircle(cx, cy, diameter, ColorAlpha(MARAUTH_COLOR_WHITE, 10 + 10 * hover + 10 * selected))

        local glow = self:GetGlowColor(hover, selected)
        if ( IsColor(glow) and glow.a > 0 ) then
            marauth.render.DrawMaterial(0, cx - radius, cy - radius, diameter, diameter, glow, MARAUTH_MATERIAL_GRADIENT_RADIAL)
        end
    end

    local ringAlpha = ( bFilled and 120 or 42 ) + 90 * math.max(hover, selected)
    kit.Ring(cx, cy, radius, math.max(1, ScreenScale(0.4)), ColorAlpha(MARAUTH_COLOR_WHITE, math.min(255, ringAlpha)))

    if ( !bFilled ) then
        local size = diameter * NODE_GLYPH_SHARE
        self:PaintEmptyHint(cx - size / 2, cy - size / 2, size, ColorAlpha(MARAUTH_COLOR_WHITE, 60 + 70 * hover))
        return
    end

    local _, _, fraction = self:GetCondition()
    if ( !fraction or fraction >= 1 ) then return end

    local thickness = math.max(2, ScreenScale(0.7))
    kit.Arc(cx, cy, radius, thickness, 45, 90, MARAUTH_COLOR_WHITE_10)
    kit.Arc(cx, cy, radius, thickness, 45 + 90 * ( 1 - math.max(fraction, 0.04) ), 90 * math.max(fraction, 0.04), marauth.durability:GetColor(fraction))
end

--- Paints a drag-and-drop verdict over the cell: "valid", "invalid" or "combine". Nodes ring and wash in the verdict's colour, item cells tint their whole rectangle.
---@realm client
---@param status string|nil
---@param width number
---@param height number
function PANEL:PaintDropStatus(status, width, height)
    local color = status == "valid" and MARAUTH_COLOR_SUCCESS or status == "invalid" and MARAUTH_COLOR_ERROR or status == "combine" and MARAUTH_COLOR_INFO or nil
    if ( !color ) then return end

    if ( self.style == "node" ) then
        local diameter = math.min(width, height)
        marauth.render.DrawCircle(width / 2, height / 2, diameter, ColorAlpha(color, 30))
        kit.Ring(width / 2, height / 2, diameter / 2, math.max(1, ScreenScale(0.6)), ColorAlpha(color, 220))
        return
    end

    marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(color, 28))
    kit.Frame(width, height, ColorAlpha(color, 170))
end

--- Draws the item's name along the bottom of the cell, cut to fit and only where the cell is large enough to hold a readable part of it.
---@realm client
---@param width number
---@param height number
function PANEL:PaintLabel(width, height)
    if ( !self.bLabel or !self.spacedLabel or math.min(width, height) < LABEL_MIN_CELL ) then return end

    local maxWide = width - ScreenScale(4)
    if ( self.fittedWidth != maxWide or !self.fittedLabel ) then
        self.fittedWidth = maxWide
        self.fittedLabel = kit.Ellipsize(self.spacedLabel, "marauth.inventory.label", maxWide)
    end

    local bottom = self:HasConditionGauge() and ScreenScale(3) or ScreenScale(1.5)

    draw.SimpleText(self.fittedLabel, "marauth.inventory.label", ScreenScale(2), height - bottom, ColorAlpha(MARAUTH_COLOR_WHITE, 120 + 80 * self.hoverFrac), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
end

function PANEL:PaintOver(width, height)
    if ( self:GetItem() == "" or self.style == "node" ) then return end

    local x, y, wide, tall = self:GetItemRect(width, height)

    if ( self.bDurable and marauth.durability:IsBroken(self.rowID) ) then
        marauth.render.Draw(0, x, y, wide, tall, MARAUTH_COLOR_DURABILITY_BROKEN_WASH)
    end

    local edge = math.max(1, math.floor(ScreenScale(1)))
    self:PaintCondition(edge, 0, width - edge * 2, height - edge)

    if ( self.style == "item" ) then
        local outline = math.max(self.selectedFrac * 220, self.hoverFrac * 50)
        if ( outline > 1 ) then
            kit.Frame(width, height, ColorAlpha(MARAUTH_COLOR_WHITE, outline))
        end

        self:PaintLabel(width, height)
    end

    if ( self.countText ) then
        draw.SimpleText(self.countText, "marauth.inventory.count", width - ScreenScale(1.5), ScreenScale(0.5), MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    end
end

vgui.Register("marauth.inventory.slot", PANEL, "DButton")
