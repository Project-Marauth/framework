--- Reusable inspect panel: the selected item's card, built from the menu kit. It has two layouts: "column", a scrolling column beside the grid (picture and name, description, condition, details, actions), and "strip", one row across the bottom when there is no room for a column, such as with a container open.
--
-- Bound to (inventory, origin) via `SetOrigin`. Origin shapes: `{ kind = "backpack",  instanceID = N }` `{ kind = "equipment", slot = key [, miscIndex = N] }` `{ kind = "apparel",   slot = key }`
--
-- Custom contexts (NPC trade, world-item peek, container view) can swap the action list via `SetActionsBuilder(fn)`: the default builder implements the player-inventory action set (Use/Drop/Equip/Wear/ Unequip/Take Off). The builder receives: fn(inspectPanel, definition, count, rowID, origin, x, y, columnW) and is expected to add buttons via the panel's own `AddAction(...)`.
---@realm client

local kit = marauth.kit

---@class marauth.inventory.slotInfo
--- Display name and glyph for every equipment and apparel slot, shared by the character side's nodes and the item card.
marauth.inventory.slotInfo = {
    [MARAUTH_EQUIPMENT_PRIMARY] = { title = "@inventory.slot.primary_weapon", glyph = "rifle" },
    [MARAUTH_EQUIPMENT_SECONDARY] = { title = "@inventory.slot.secondary_weapon", glyph = "pistol" },
    [MARAUTH_EQUIPMENT_TERTIARY] = { title = "@inventory.slot.tertiary_weapon", glyph = "knife" },
    [MARAUTH_EQUIPMENT_ARMOR] = { title = "@inventory.slot.armor", glyph = "shield" },
    [MARAUTH_EQUIPMENT_MISC] = { title = "@inventory.slot.gear", glyph = "pouch" },
    [MARAUTH_APPAREL_HEAD] = { title = "@inventory.slot.headwear", glyph = "hard-hat" },
    [MARAUTH_APPAREL_FACE] = { title = "@inventory.slot.facewear", glyph = "gas-mask" },
    [MARAUTH_APPAREL_EYES] = { title = "@inventory.slot.eyewear", glyph = "glasses" },
    [MARAUTH_APPAREL_TORSO] = { title = "@inventory.slot.torso", glyph = "shirt" },
    [MARAUTH_APPAREL_HANDS] = { title = "@inventory.slot.gloves", glyph = "hand" },
    [MARAUTH_APPAREL_LEGS] = { title = "@inventory.slot.legwear", glyph = "trousers" },
    [MARAUTH_APPAREL_FEET] = { title = "@inventory.slot.footwear", glyph = "boot" },
}

--- Glyphs for the item verbs the framework ships, by action name. Schema verbs without an entry show their label alone.
local ACTION_GLYPHS = {
    ["Use"] = "zap",
    ["Equip"] = "hand",
    ["Unequip"] = "undo-2",
    ["Wear"] = "shirt",
    ["Take Off"] = "undo-2",
    ["Drop"] = "arrow-down-to-line",
    ["Split"] = "split",
    ["Take"] = "import",
    ["Store"] = "archive",
    ["Read"] = "book-open",
    ["Refill"] = "droplets",
}

--- Where an origin's item is, as the eyebrow over its name says it.
local ORIGIN_CAPTIONS = {
    backpack = { text = "inventory.origin.backpack", glyph = "backpack" },
    container = { text = "inventory.origin.container", glyph = "package" },
    equipment = { text = "inventory.origin.equipped", glyph = "hand" },
    apparel = { text = "inventory.origin.worn", glyph = "shirt" },
}

--- Sizes a stack of detail rows' caption column to its longest caption, never narrower than `minWide`, so no caption is cut and the values still line up.
---@realm client
---@param details table Array of `marauth.kit.detail` panels.
---@param minWide number
---@return number wide The caption column's width.
local function fitDetailCaptions(details, minWide)
    local wide = minWide

    for i = 1, #details do
        wide = math.max(wide, details[i]:GetCaptionWide())
    end

    for i = 1, #details do
        details[i]:SetLabelWide(wide)
    end

    return wide
end

--- Gives a set of action buttons one width, the widest label's, so the card's actions read as an even row.
---@realm client
---@param buttons table Array of `marauth.kit.action` panels.
---@return number wide The shared width.
local function evenActions(buttons)
    local wide = 0

    for i = 1, #buttons do
        wide = math.max(wide, buttons[i]:GetWide())
    end

    for i = 1, #buttons do
        buttons[i]:SetWide(wide)
    end

    return wide
end

local PANEL = {}

function PANEL:Init()
    self.boundInventory = nil
    self.boundOrigin    = nil
    self.boundGrid      = nil
    self.actionsBuilder = nil
    self.layout         = "column"
    self.pendingActions = {}
    self.actionColumnW  = 0
    self.actionCursorY  = 0
    self.emptyTitle = marauth.language:Get("inventory.empty.title")
    self.emptyBody = marauth.language:Get("inventory.empty.body")
end

--- Replace the action-column generator. Pass nil to revert to default.
---@realm client
---@param fn function|nil Builder `fn(inspectPanel, definition, count, rowID, origin, x, y, columnW)`, or nil for default.
function PANEL:SetActionsBuilder(fn)
    self.actionsBuilder = isfunction(fn) and fn or nil
end

--- Bind the sibling inventory grid panel. Kept for composers that size the card against the grid; the card itself no longer depends on it.
---@realm client
---@param grid Panel|nil The sibling `marauth.inventory.grid` panel, or nil to unbind.
function PANEL:SetGrid(grid)
    self.boundGrid = IsValid(grid) and grid or nil
end

--- Picks the card's layout, "column" or "strip", rebuilding it when the layout changes.
---@realm client
---@param layout string
function PANEL:SetLayout(layout)
    layout = layout == "strip" and "strip" or "column"
    if ( self.layout == layout ) then return end

    self.layout = layout
    self:Rebuild()
end

--- Returns the card's layout.
---@realm client
---@return string layout
function PANEL:GetLayout()
    return self.layout
end

--- Sets what the card says while nothing is selected.
---@realm client
---@param title string
---@param body? string
function PANEL:SetEmptyText(title, body)
    self.emptyTitle = title
    self.emptyBody = body
end

--- Resolves the item described by an origin against the local inventory + character. Returns `(definition, count, rowID)`: `definition`: registry table (or nil if class isn't registered) `count`: stack length for backpack origins, 1 for equipment/apparel `rowID`: the marauth_items row id, when known Equipment / apparel rowIDs come from `character.equipment` / `character.apparel`; their classes route through the bridge map at `character.itemClasses` populated by the inventory.sync handler. Exposed on `marauth.inventory` so composers can test whether a standing selection still points at a real item without duplicating the lookup.
---@realm client
---@param inventory table The bound inventory instance.
---@param origin table Origin descriptor identifying the slot.
---@return table|nil definition Item registry definition, or nil if unresolved.
---@return number|nil count Stack length for backpack origins, 1 for equipment/apparel.
---@return number|nil rowID The marauth_items row id, when known.
function marauth.inventory.ResolveOrigin(inventory, origin)
    if ( !istable(inventory) or !istable(origin) ) then return nil, nil, nil end

    local client = marauth.client
    local character = marauth.util:IsValidPlayer(client) and client:GetCharacter() or nil

    if ( origin.kind == "backpack" or origin.kind == "container" ) then
        local rowID = tonumber(origin.instanceID)
        local entry = istable(inventory.items) and inventory.items[rowID] or nil
        if ( !istable(entry) ) then return nil, nil, nil end

        local definition = marauth.item:Get(entry.class)
        if ( !istable(definition) ) then return nil, nil, rowID end

        local count = 0
        for _, other in pairs(inventory.items) do
            if ( istable(other) and other.class == entry.class
                 and other.x == entry.x and other.y == entry.y ) then
                count = count + 1
            end
        end

        return definition, count, rowID
    end

    if ( origin.kind == "equipment" ) then
        if ( !istable(character) ) then return nil, nil, nil end

        local definition, rowID = character:GetEquippedItem(origin.slot, origin.miscIndex)
        if ( !definition ) then return nil, nil, rowID end

        return definition, 1, rowID
    end

    if ( origin.kind == "apparel" ) then
        if ( !istable(character) ) then return nil, nil, nil end

        local definition, rowID = character:GetWornItem(origin.slot)
        if ( !definition ) then return nil, nil, rowID end

        return definition, 1, rowID
    end

    return nil, nil, nil
end

--- Re-render against the given (inventory, origin). Pass `(nil, nil)` to clear out everything.
---@realm client
---@param inventory table|nil Inventory instance to inspect, or nil to clear.
---@param origin table|nil Origin descriptor identifying the slot, or nil to clear.
function PANEL:SetOrigin(inventory, origin)
    self.boundInventory = inventory
    self.boundOrigin    = origin
    self:Rebuild()
end

--- Builds the card's eyebrow: where the item is, and for a worn or equipped item, which slot. The short form drops where the item is for the slot's name alone, for a card too narrow for both.
---@realm client
---@param origin table
---@param count number
---@return string text
---@return string|nil glyph
---@return string short
function PANEL:GetEyebrow(origin, count)
    local caption = ORIGIN_CAPTIONS[origin.kind] or ORIGIN_CAPTIONS.backpack
    local text = marauth.language:Get(caption.text)
    local glyph = caption.glyph
    local short = text

    local slot = marauth.inventory.slotInfo[origin.slot]
    if ( slot and ( origin.kind == "equipment" or origin.kind == "apparel" ) ) then
        local slotTitle = marauth.language:Translate(slot.title)
        text = marauth.language:Get("inventory.eyebrow.slot", text, slotTitle)
        short = slotTitle
        glyph = slot.glyph
    end

    if ( ( tonumber(count) or 1 ) > 1 ) then
        text = marauth.language:Get("inventory.eyebrow.count", text, count)
        short = marauth.language:Get("inventory.eyebrow.count", short, count)
    end

    return text, glyph, short
end

--- Collects the facts the card lists under the description, as `{ caption, value, glyph?, color? }` rows.
---@realm client
---@param definition table
---@param count number
---@return table rows
function PANEL:CollectDetails(definition, count)
    local rows = {}

    local maxStack = tonumber(definition.maxStack) or 1
    if ( maxStack != 1 ) then
        local cap = ( maxStack == 0 ) and "\xE2\x88\x9E" or tostring(maxStack)
        rows[#rows + 1] = { caption = marauth.language:Get("inventory.detail.stack"), value = string.format("%d / %s", tonumber(count) or 1, cap), glyph = "layers" }
    end

    rows[#rows + 1] = { caption = marauth.language:Get("inventory.detail.size"), value = string.format("%d \xC3\x97 %d", tonumber(definition.width) or 1, tonumber(definition.height) or 1), glyph = "ruler" }

    rows[#rows + 1] = { caption = marauth.language:Get("inventory.detail.drops_on_death"), value = marauth.language:Get(definition.dropOnDeath and "inventory.value.yes" or "inventory.value.no"), glyph = "skull", color = definition.dropOnDeath and MARAUTH_COLOR_WARNING or nil }

    if ( definition.permanent or definition.soulBound ) then
        rows[#rows + 1] = { caption = marauth.language:Get("inventory.detail.bound"), value = marauth.language:Get("inventory.value.cannot_drop"), glyph = "lock" }
    end

    local skill = marauth.progression.skill:Get(definition.craftingSkill)
    local client = LocalPlayer()
    local character = IsValid(client) and client:GetCharacter() or nil
    if ( skill and character and (tonumber(definition.craftingXP) or 0) > 0 ) then
        local experience = marauth.progression.skill:EstimateAward(character, skill.id, definition.craftingXP)
        rows[#rows + 1] = { caption = marauth.language:Get("inventory.detail.crafting_xp"), value = marauth.language:Get("inventory.detail.crafting_xp_value", string.Comma(experience), skill.name), glyph = "anvil" }
    end

    return rows
end

--- Walk the card down. Triggered by SetOrigin and externally by composers when the underlying inventory mutates (after an inventory sync). Always wipes children first; a nil or invalid binding shows the empty state.
---@realm client
function PANEL:Rebuild()
    self:Clear()
    self.page = nil
    self.pendingActions = {}

    local definition, count, rowID = marauth.inventory.ResolveOrigin(self.boundInventory, self.boundOrigin)
    if ( !istable(definition) ) then
        self:BuildEmpty()
        return
    end

    local entry = istable(self.boundInventory) and istable(self.boundInventory.items) and self.boundInventory.items[rowID] or nil
    local card = {
        definition = definition,
        count = tonumber(count) or 1,
        rowID = rowID,
        entry = entry,
        name = marauth.language:Translate(tostring(definition:GetName(entry, rowID) or "")),
        description = marauth.language:Translate(tostring(definition:GetDescription(entry, rowID) or "")),
        details = self:CollectDetails(definition, tonumber(count) or 1),
    }

    card.eyebrow, card.eyebrowGlyph, card.eyebrowShort = self:GetEyebrow(self.boundOrigin, card.count)

    if ( self.actionsBuilder ) then
        self.actionsBuilder(self, definition, count, rowID, self.boundOrigin, 0, 0, self:GetWide())
    else
        self:BuildDefaultActions(definition, rowID, self.boundOrigin)
    end

    card.actions = self.pendingActions

    if ( self.layout == "strip" ) then
        self:BuildStrip(card)
        return
    end

    self:BuildColumn(card)
end

--- Shows the empty state in the card's layout.
---@realm client
function PANEL:BuildEmpty()
    local empty = self:Add("marauth.inventory.inspect.empty")
    empty:Dock(FILL)
    empty:SetInfo(self.emptyTitle, self.emptyBody, self.layout == "strip")
end

--- Builds the column layout into a kit page: heading with the item's picture, description, condition, details and actions.
---@realm client
---@param card table Card model from `Rebuild`.
function PANEL:BuildColumn(card)
    local page = self:Add("marauth.kit.page")
    page:Dock(FILL)
    page:SetEdgePadding(0, ScreenScale(6))
    self.page = page

    local heading = page:Add("marauth.inventory.inspect.heading")
    heading:Dock(TOP)
    heading:DockMargin(0, 0, 0, ScreenScale(4))
    heading:SetCard(card, false)
    kit.Stamp(page, heading)

    if ( card.description != "" ) then
        kit.Body(page, card.description, MARAUTH_COLOR_WHITE_60)
    end

    self:AddConditionRow(page, card)

    local details = {}

    for i = 1, #card.details do
        local row = card.details[i]
        local detail = kit.Detail(page, row.caption, row.value, row.color)
        detail:SetGlyph(row.glyph)
        details[i] = detail
    end

    fitDetailCaptions(details, ScreenScale(36))

    self:AddActionRow(page, card.actions)
end

--- Builds the strip layout: heading and description on the left, details in the middle, actions on the right.
---@realm client
---@param card table Card model from `Rebuild`.
function PANEL:BuildStrip(card)
    local strip = self:Add("marauth.inventory.inspect.strip")
    strip:Dock(FILL)
    strip:SetCard(card, self)
end

--- Adds the live condition readout to a parent, when the item wears.
---@realm client
---@param parent Panel
---@param card table
---@return Panel|nil row
function PANEL:AddConditionRow(parent, card)
    local rowID = tonumber(card.rowID) or 0
    if ( rowID <= 0 or !marauth.durability:IsTracked(card.definition) ) then return nil end

    local row = parent:Add("marauth.inventory.inspect.condition")
    row:Dock(TOP)
    row:DockMargin(0, ScreenScale(1), 0, ScreenScale(3))
    row:SetItem(card.definition, rowID)
    kit.Stamp(parent, row)

    return row
end

--- Adds the item's actions as kit buttons in a row that wraps. The first action is the primary one.
---@realm client
---@param parent Panel
---@param actions table Pending actions from `AddAction`.
---@return Panel|nil row
function PANEL:AddActionRow(parent, actions)
    if ( #actions == 0 ) then return nil end

    local row = kit.Actions(parent)
    row:DockMargin(0, ScreenScale(4), 0, 0)

    local buttons = {}

    for i = 1, #actions do
        local action = actions[i]

        buttons[i] = kit.Action(row, action.label, action.callback, {
            bPrimary = i == 1,
            glyph = action.glyph,
            accent = action.accent,
        })
    end

    evenActions(buttons)

    return row
end

--- Queues an action button for the card. Builders (default or custom) call this; the buttons are laid out once the whole card is known.
---@realm client
---@param label string Button text.
---@param onClick function Called when the button is pressed.
---@param opts? table `{ glyph?, accent? }`.
function PANEL:AddAction(label, onClick, opts)
    opts = opts or {}

    self.pendingActions[#self.pendingActions + 1] = {
        label = marauth.language:Translate(tostring(label or "")),
        callback = onClick,
        glyph = opts.glyph,
        accent = opts.accent,
    }
end

--- Default action set for the player's own inventory. Builders for trade / container / world peek contexts replace this entirely. Walks `marauth.item:CollectActions(definition)` for the verb list, so every item's available actions come from its base chain (`base_item` / `base_consumable` / `base_equipment` / `base_apparel`) plus any per-item `ITEM.actions = { ... }` declared on the item itself or on a schema-specific base. Each action's `OnCanRun(item, origin, ctx)` gate decides whether the button appears for this origin (backpack / equipment / apparel).
---@realm client
---@param definition table Item registry definition.
---@param rowID number|nil The marauth_items row id, when known.
---@param origin table Origin descriptor identifying the slot.
function PANEL:BuildDefaultActions(definition, rowID, origin)
    local condition

    if ( origin.kind == "container" and istable(self.boundInventory) and istable(self.boundInventory.durability) ) then
        condition = tonumber(self.boundInventory.durability[rowID])
    end

    local context = {
        panel      = self,
        rowID      = tonumber(rowID) or 0,
        stackCount = self:ResolveStackCount(origin),
        bBroken    = condition != nil and condition <= 0 or marauth.durability:IsBroken(rowID),
    }

    local actions = marauth.item:CollectActions(definition)
    for i = 1, #actions do
        local action = actions[i]
        if ( isfunction(action.OnCanRun) and !action.OnCanRun(definition, origin, context) ) then continue end

        local label = action.label
        if ( isfunction(label) ) then
            label = label(definition, origin, context) or action.name
        elseif ( !isstring(label) ) then
            label = action.name
        end

        self:AddAction(label, function()
            if ( isfunction(action.OnRun) ) then
                action.OnRun(definition, origin, context)
            end
        end, { glyph = action.glyph or ACTION_GLYPHS[action.name] })
    end
end

--- Counts rows in the source stack for a backpack origin. Returns 1 for equipment / apparel origins (they're never stacked) and 0 when the origin can't be resolved.
---@realm client
---@param origin table Origin descriptor identifying the slot.
---@return number count Stack row count, or 0 when unresolved.
function PANEL:ResolveStackCount(origin)
    local _, count = marauth.inventory.ResolveOrigin(self.boundInventory, origin)
    return tonumber(count) or 0
end

--- Picks the lowest-indexed empty misc equipment slot, or nil if all are occupied. Reads from the local character's equipment map (now the canonical source): `0` / nil entries are unoccupied.
---@realm client
---@return number|nil index 1-based misc slot index, or nil when all are occupied.
function PANEL:FindFirstFreeMiscIndex()
    local client = marauth.client
    local character = marauth.util:IsValidPlayer(client) and client:GetCharacter() or nil
    if ( !istable(character) or !istable(character.equipment) ) then return 1 end

    local miscList = character.equipment[MARAUTH_EQUIPMENT_MISC]
    if ( !istable(miscList) ) then return 1 end

    for i = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
        local rowID = tonumber(miscList[i])
        if ( !rowID or rowID <= 0 ) then return i end
    end

    return nil
end

function PANEL:PerformLayout(width, height)
    local bStrip = width > height * 2.4

    if ( ( bStrip and "strip" or "column" ) != self.layout ) then
        self:SetLayout(bStrip and "strip" or "column")
    end
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.inventory.inspect", PANEL, "EditablePanel")

---@class marauth.inventory.inspect.heading : Panel
--- The card's heading: the item's picture on a soft wash beside a letterspaced eyebrow and the item's name, wrapped to two lines at most; the strip layout adds the description under it.
local HEADING = {}

function HEADING:Init()
    self:SetMouseInputEnabled(false)
    self.nameLines = {}
    self.bodyLines = {}

    self.preview = self:Add("marauth.inventory.slot")
    self.preview:SetMouseInputEnabled(false)
    self.preview:SetStyle("plain")
end

--- Binds a card model.
---@realm client
---@param card table Card model from `marauth.inventory.inspect:Rebuild`.
---@param bWithBody boolean Also show the description, for the strip layout.
function HEADING:SetCard(card, bWithBody)
    self.card = card
    self.bWithBody = bWithBody == true
    self.spacedEyebrow = kit.Spaced(card.eyebrow or "")
    self.spacedEyebrowShort = kit.Spaced(card.eyebrowShort or card.eyebrow or "")
    self.fittedEyebrow = self.spacedEyebrow
    self.layoutWide = nil

    self.preview:SetItem(card.definition.id)
    self.preview:SetRowData(card.rowID, card.entry)

    self:InvalidateLayout(true)
end

--- Side length of the item picture.
---@realm client
---@return number size
function HEADING:GetPreviewSize()
    return math.floor(ScreenScale(self.bWithBody and 30 or 26))
end

function HEADING:PerformLayout(width)
    if ( !self.card or self.layoutWide == width ) then return end

    self.layoutWide = width

    local preview = self:GetPreviewSize()
    local textWide = math.max(ScreenScale(20), width - preview - ScreenScale(5))
    local eyebrowWide = textWide - ( self.card.eyebrowGlyph and math.floor(ScreenScale(4)) + ScreenScale(1.5) or 0 )

    if ( kit.TextSize(self.spacedEyebrow, "marauth.kit.meta") <= eyebrowWide ) then
        self.fittedEyebrow = self.spacedEyebrow
    else
        self.fittedEyebrow = kit.Ellipsize(self.spacedEyebrowShort, "marauth.kit.meta", eyebrowWide)
    end

    self.nameLines = kit.WrapText(self.card.name, "marauth.kit.title", textWide)
    while ( #self.nameLines > 2 ) do
        table.remove(self.nameLines)
    end

    self.bodyLines = {}
    if ( self.bWithBody and self.card.description != "" ) then
        self.bodyLines = kit.WrapText(self.card.description, "marauth.kit.small", textWide)
    end

    local _, nameTall = kit.TextSize("A", "marauth.kit.title")
    local _, bodyTall = kit.TextSize("A", "marauth.kit.small")
    local textTall = ScreenScale(8) + #self.nameLines * nameTall + ( #self.bodyLines > 0 and ScreenScale(2) + #self.bodyLines * bodyTall or 0 )

    self.nameTall, self.bodyTall = nameTall, bodyTall
    self.preview:SetSize(preview, preview)
    self.preview:SetPos(0, 0)

    if ( !self.bFixedTall ) then
        self:SetTall(math.ceil(math.max(preview, textTall)))
    end
end

--- Pins the heading's height, cutting the description to what fits, for the strip layout.
---@realm client
---@param tall number
function HEADING:SetFixedTall(tall)
    self.bFixedTall = true
    self:SetTall(tall)
end

function HEADING:Think()
    kit.ApplyReveal(self)
end

function HEADING:Paint(width, height)
    if ( !self.card ) then return end

    local preview = self:GetPreviewSize()

    marauth.render().Rect(-preview * 0.2, -preview * 0.2, preview * 1.4, preview * 1.4):Material(MARAUTH_MATERIAL_GRADIENT_RADIAL):Color(255, 255, 255, 18):Draw()

    local x = preview + ScreenScale(5)
    local y = ( 1 - kit.Reveal(self) ) * ScreenScale(2)

    local eyebrow = self.fittedEyebrow or self.spacedEyebrow

    if ( self.card.eyebrowGlyph ) then
        local size = math.floor(ScreenScale(4))
        marauth.glyph:Draw(self.card.eyebrowGlyph, x, y + ScreenScale(0.5), size, MARAUTH_COLOR_WHITE_40)
        draw.SimpleText(eyebrow, "marauth.kit.meta", x + size + ScreenScale(1.5), y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    else
        draw.SimpleText(eyebrow, "marauth.kit.meta", x, y, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    end

    y = y + ScreenScale(8)

    for i = 1, #self.nameLines do
        draw.SimpleText(self.nameLines[i], "marauth.kit.title", x, y, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ( self.nameTall or 0 )
    end

    if ( #self.bodyLines == 0 ) then return end

    y = y + ScreenScale(2)

    for i = 1, #self.bodyLines do
        if ( y + ( self.bodyTall or 0 ) > height ) then break end

        draw.SimpleText(self.bodyLines[i], "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ( self.bodyTall or 0 )
    end
end

vgui.Register("marauth.inventory.inspect.heading", HEADING, "Panel")

---@class marauth.inventory.inspect.condition : Panel
--- Live condition readout: the percentage and its tier in words over a thin gauge in the condition's colour. Painted rather than built from labels so it tracks a value that moves while the card is open: a player swinging a machete with the inventory up watches the gauge fall.
local CONDITION = {}

function CONDITION:Init()
    self:SetMouseInputEnabled(false)
    self:SetTall(ScreenScale(11))
    self.spacedCaption = kit.Spaced(marauth.language:Get("inventory.condition.caption"))
    self.shown = nil
end

--- Binds the item the readout follows.
---@realm client
---@param definition table
---@param rowID number
function CONDITION:SetItem(definition, rowID)
    self.definition = definition
    self.rowID = rowID
end

function CONDITION:Think()
    kit.ApplyReveal(self)
end

function CONDITION:Paint(width, height)
    local value, _, fraction = marauth.durability:Resolve(self.rowID, self.definition)
    if ( !value ) then return end

    self.shown = self.shown and kit.Damp(self.shown, fraction, MARAUTH_KIT_DAMP_SMOOTH) or fraction

    local color = marauth.durability:GetColor(fraction)
    local tier = marauth.language:Translate(marauth.durability:GetTierLabel(marauth.durability:GetTier(fraction)))
    local textY = height * 0.35
    local glyph = math.floor(ScreenScale(4))

    marauth.glyph:Draw("gauge", 0, textY - glyph / 2, glyph, MARAUTH_COLOR_WHITE_40)
    draw.SimpleText(self.spacedCaption, "marauth.kit.meta", glyph + ScreenScale(1.5), textY, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("%d%%  %s", math.floor(fraction * 100 + 0.5), tier), "marauth.kit.small", width, textY, color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)

    local railY = height - ScreenScale(2)
    marauth.render.Draw(0, 0, railY, width, 1, MARAUTH_COLOR_WHITE_10)
    marauth.render.Draw(0, 0, railY - 1, math.max(2, math.floor(width * self.shown)), 2, color)
end

vgui.Register("marauth.inventory.inspect.condition", CONDITION, "Panel")

---@class marauth.inventory.inspect.strip : EditablePanel
--- The card laid out as one row: heading and description, then the details and condition, then the actions, each in its own column across the width.
local STRIP = {}

function STRIP:Init()
    self.heading = self:Add("marauth.inventory.inspect.heading")
    self.facts = self:Add("EditablePanel")
    self.actions = self:Add("DIconLayout")
    self.actions:SetSpaceX(ScreenScale(2))
    self.actions:SetSpaceY(ScreenScale(2))

    kit.ResetCounters(self)
end

--- Binds a card model.
---@realm client
---@param card table
---@param inspect Panel The owning `marauth.inventory.inspect`.
function STRIP:SetCard(card, inspect)
    self.heading:SetCard(card, true)
    kit.Stamp(self, self.heading)

    inspect:AddConditionRow(self.facts, card)

    local details = {}

    for i = 1, #card.details do
        local row = card.details[i]
        local detail = kit.Detail(self.facts, row.caption, row.value, row.color)
        detail:SetGlyph(row.glyph)
        details[i] = detail
    end

    self.captionWide = fitDetailCaptions(details, ScreenScale(30))

    local buttons = {}

    for i = 1, #card.actions do
        local action = card.actions[i]

        buttons[i] = kit.Action(self.actions, action.label, action.callback, {
            bPrimary = i == 1,
            glyph = action.glyph,
            accent = action.accent,
        })
    end

    self.actionButtons = buttons
    self.actionWide = evenActions(buttons)

    self:InvalidateLayout(true)
end

function STRIP:PerformLayout(width, height)
    local gap = ScreenScale(8)
    local actionsWide = math.floor(math.max(math.Clamp(width * 0.26, ScreenScale(60), ScreenScale(110)), self:GetActionsWide(height)))
    local factsWide = math.floor(math.max(math.Clamp(width * 0.26, ScreenScale(56), ScreenScale(100)), ( self.captionWide or 0 ) + ScreenScale(18)))
    local headingWide = math.max(ScreenScale(40), width - actionsWide - factsWide - gap * 2)

    self.heading:SetPos(0, 0)
    self.heading:SetWide(headingWide)
    self.heading:SetFixedTall(height)

    self.facts:SetPos(headingWide + gap, 0)
    self.facts:SetSize(factsWide, height)

    self.actions:SetPos(headingWide + factsWide + gap * 2, ScreenScale(1))
    self.actions:SetWide(actionsWide)
    self.actions:Layout()
end

--- Width the actions need so every button stays inside the strip: as many rows as the strip's height holds, and as many columns of the shared button width as that takes.
---@realm client
---@param height number Height of the strip.
---@return number wide
function STRIP:GetActionsWide(height)
    local buttons = self.actionButtons or {}
    if ( #buttons == 0 ) then return 0 end

    local space = ScreenScale(2)
    local maxRows = math.max(1, math.floor(( height - ScreenScale(1) + space ) / ( buttons[1]:GetTall() + space )))
    local columns = math.ceil(#buttons / maxRows)

    return columns * ( self.actionWide or 0 ) + space * ( columns - 1 ) + 1
end

function STRIP:Paint(width, height)
end

vgui.Register("marauth.inventory.inspect.strip", STRIP, "EditablePanel")

---@class marauth.inventory.inspect.empty : Panel
--- What the card shows with nothing selected: a pointer glyph where the item's picture goes, a letterspaced title where its name goes and a line of guidance under it, so picking an item swaps the card's contents in place instead of moving them. The strip lays the same along one line.
local EMPTY = {}

function EMPTY:Init()
    self:SetMouseInputEnabled(false)
    self.lines = {}
end

--- Binds the text.
---@realm client
---@param title string
---@param body? string
---@param bInline boolean Lay the text along one line, for the strip.
function EMPTY:SetInfo(title, body, bInline)
    self.spacedTitle = kit.Spaced(marauth.language:Translate(title) or "")
    self.body = isstring(body) and marauth.language:Translate(body) or nil
    self.bInline = bInline == true
    self.layoutWide = nil
end

--- Side length of the picture spot, matching the heading's so the empty state and a selected item line up.
---@realm client
---@return number size
function EMPTY:GetPreviewSize()
    return math.floor(ScreenScale(26))
end

function EMPTY:PerformLayout(width)
    if ( self.layoutWide == width ) then return end

    self.layoutWide = width

    local textWide = math.max(ScreenScale(20), width - self:GetPreviewSize() - ScreenScale(5))
    self.lines = ( self.body and !self.bInline ) and kit.WrapText(self.body, "marauth.kit.small", textWide) or {}
end

function EMPTY:Paint(width, height)
    if ( self.bInline ) then
        local glyph = math.floor(ScreenScale(6))
        local y = height / 2

        marauth.glyph:Draw("mouse-pointer-click", 0, y - glyph / 2, glyph, MARAUTH_COLOR_WHITE_20)
        draw.SimpleText(self.spacedTitle, "marauth.kit.section", glyph + ScreenScale(4), y - ScreenScale(3), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(self.body or "", "marauth.kit.small", glyph + ScreenScale(4), y + ScreenScale(3.5), MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        return
    end

    local preview = self:GetPreviewSize()
    local glyph = math.floor(preview * 0.36)

    marauth.render().Rect(-preview * 0.2, -preview * 0.2, preview * 1.4, preview * 1.4):Material(MARAUTH_MATERIAL_GRADIENT_RADIAL):Color(255, 255, 255, 10):Draw()

    marauth.glyph:DrawCentered("mouse-pointer-click", preview / 2, preview / 2, glyph, MARAUTH_COLOR_WHITE_20)

    local x = preview + ScreenScale(5)
    local _, lineTall = kit.TextSize("A", "marauth.kit.small")

    draw.SimpleText(self.spacedTitle, "marauth.kit.section", x, ScreenScale(1), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    local y = ScreenScale(9)

    for i = 1, #self.lines do
        draw.SimpleText(self.lines[i], "marauth.kit.small", x, y, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + lineTall
    end
end

vgui.Register("marauth.inventory.inspect.empty", EMPTY, "Panel")

--- Opens the split-stack dialog for `rowID`: a kit dialog with a slider over 1 .. count - 1 (splitting all of them is a no-op the server would reject). Confirm sends `inventory.splitStack`; the server places the new stack at FindFirstEmptyPosition.
---@realm client
---@param rowID number The marauth_items row id of the source stack anchor.
---@param stackCount number Current size of the source stack.
---@param definition table Item registry definition.
function marauth.inventory.OpenSplitDialog(rowID, stackCount, definition)
    if ( (tonumber(stackCount) or 0) <= 1 ) then return end
    if ( !istable(definition) ) then return end

    local maxTake = math.max(1, math.floor(tonumber(stackCount) or 1) - 1)
    local take = math.max(1, math.floor(maxTake / 2))

    local modal = kit.Modal(marauth.language:Get("inventory.split.title", definition:GetName()), math.min(ScreenScale(170), ScrW() * 0.9), ScreenScale(74))

    local readout = kit.Body(modal, "", MARAUTH_COLOR_WHITE_70)

    local function refresh()
        readout:SetText(marauth.language:Get("inventory.split.readout", take, maxTake + 1))
    end

    refresh()

    local slider = modal:Add("marauth.kit.slider")
    slider:Dock(TOP)
    slider:SetTall(ScreenScale(10))
    slider:DockMargin(0, ScreenScale(1), 0, ScreenScale(4))
    slider:SetRange(1, maxTake, 1, 0)
    slider:SetValue(take, true)

    slider.OnValueChanged = function(_, value)
        take = math.Clamp(math.floor(tonumber(value) or 1), 1, maxTake)
        refresh()
    end

    local row = modal:Add("EditablePanel")
    row:Dock(BOTTOM)
    row:SetTall(ScreenScale(11))

    local cancel = kit.Action(row, marauth.language:Get("inventory.action.cancel"), function()
        modal:Close()
    end)

    cancel:Dock(LEFT)
    cancel:DockMargin(0, 0, ScreenScale(3), 0)

    local confirm = kit.Action(row, marauth.language:Get("inventory.action.split"), function()
        marauth.inventory:RequestSplitStack(rowID, take)
        modal:Close()
    end, { bPrimary = true, glyph = "split" })

    confirm:Dock(FILL)

    row.PerformLayout = function(_, width)
        cancel:SetWide(math.floor(width * 0.35))
    end
end
