--- The F1 menu shell (`marauth.tab`): the character side on the left (who you are, what you wear and carry in your slots, how you are doing), the open tab in the middle under a header, and the rail of tab glyphs on the right. Nothing in the frame is boxed: hairlines, glyphs and type over the blurred world. Every movement in the frame (opening, closing, collapsing the character side, switching tabs) is damped per frame rather than tweened, and the frame lays itself out from the screen's real proportions, so it holds together from 4:3 to ultrawide.
---@realm client

local kit = marauth.kit

-- Health states, ordered worst to best. Health gets its own ladder rather than the `marauth.needs` tiers because it moves in whole chunks a hit at a time where a need creeps, so it wants finer steps near the top: taking a shotgun blast off full should change the word before the dial is a third down. The first entry whose fraction the player is at or under wins, so a character on exactly zero reads `Dying` instead of falling through to the healthy end.
local HEALTH_STATES = {
    { fraction = 0.00, label = "inventory.health.dying" },
    { fraction = 0.15, label = "inventory.health.critical" },
    { fraction = 0.35, label = "inventory.health.wounded" },
    { fraction = 0.60, label = "inventory.health.injured" },
    { fraction = 0.85, label = "inventory.health.hurt" },
    { fraction = 1.00, label = "inventory.health.healthy" },
}

--- Glyphs for the needs the framework ships, used when a need registers no `icon` of its own.
local NEED_GLYPHS = {
    hunger = "utensils",
    thirst = "droplets",
    energy = "moon",
}

--- Apparel slots down the first column of nodes, top to bottom, the way a body reads.
local APPAREL_ORDER = {
    MARAUTH_APPAREL_HEAD,
    MARAUTH_APPAREL_FACE,
    MARAUTH_APPAREL_EYES,
    MARAUTH_APPAREL_TORSO,
    MARAUTH_APPAREL_HANDS,
    MARAUTH_APPAREL_LEGS,
    MARAUTH_APPAREL_FEET,
}

--- Equipment slots down the second column of nodes, top to bottom.
local EQUIPMENT_ORDER = {
    MARAUTH_EQUIPMENT_PRIMARY,
    MARAUTH_EQUIPMENT_SECONDARY,
    MARAUTH_EQUIPMENT_TERTIARY,
    MARAUTH_EQUIPMENT_ARMOR,
}

--- Size of a gear node against a full slot node. Gear nodes match the clothing and equipment nodes, so the whole side reads as one set of slots.
local GEAR_NODE_SCALE = 1

--- Columns of the gear block under the apparel column. The first column fills top to bottom in step with the apparel rows; a shorter last column is centred against it, so the default seven sit four beside three, staggered like a honeycomb.
local GEAR_COLUMNS = 2

--- Share of the screen height, from the left edge, that the slot columns stay inside. The paper doll's face begins just past it, so the slots never cover the character; a wide screen, whose `ScreenScale` units outgrow its height, shrinks the nodes to stay inside.
local SLOT_GUTTER_SHARE = 0.25

-- Yaw the paper doll's head turns by while the inventory tab is up, in degrees. Positive is the character's own left, which reads as screen-right here: the preview camera sits off the model's front-right, so the head ends up angled toward the grid the player is working in.
local MODEL_HEAD_TURN_YAW = 20

--- Damping rate of the frame opening and closing.
local OPEN_RATE = 11

--- Damping rate of the character side collapsing and expanding.
local COLLAPSE_RATE = 13

--- Seconds between two reads of the paper doll's appearance signature, which serialises the player's look and is too costly to build every frame.
local PREVIEW_CHECK_INTERVAL = 0.25

--- Seconds between two reads of what the hovered item would do to the need dials.
local STAT_PREVIEW_INTERVAL = 0.1

--- Seconds between two reads of the figures the header and the character side show, such as money.
local FIGURES_INTERVAL = 0.5

-- Pulses per second of a dial's hover preview, and the alpha range each pulse sweeps.
local STAT_PREVIEW_RATE = 2
local STAT_PREVIEW_ALPHA_MIN = 60
local STAT_PREVIEW_ALPHA_MAX = 230

-- Reads the player's health as a 0-1 fraction of their max, which is what both the dial and the state lookup want.
local function getHealthFraction(client)
    return client:Health() / math.max(1, client:GetMaxHealth())
end

-- Maps a 0-1 health fraction onto its display state. Overhealed players clamp back to the top entry rather than falling off the end of the ladder.
local function getHealthState(fraction)
    fraction = math.Clamp(tonumber(fraction) or 0, 0, 1)

    for i = 1, #HEALTH_STATES do
        local state = HEALTH_STATES[i]
        if ( fraction <= state.fraction ) then return marauth.language:Get(state.label) end
    end

    return marauth.language:Get(HEALTH_STATES[#HEALTH_STATES].label)
end

-- Status dials along the bottom of the character side. Health comes off the player entity; everything after it is a registered `marauth.needs` meter, so a schema that registers a need of its own gets a dial for free and in the right place. Each descriptor resolves its own fraction, value and label at paint time rather than caching them, because they drift continuously and the menu stays open across the drift. A character whose faction opts out of needs gets the health dial alone: their meters never move, so drawing them would only ever show three full dials.
local function buildStatusBars(localCharacter)
    local bars = {
        {
            id = "health",
            color = MARAUTH_COLOR_HEALTH,
            glyph = "heart",
            caption = kit.Spaced(marauth.language:Get("inventory.dial.health")),
            GetFraction = function(client)
                return getHealthFraction(client)
            end,
            GetValue = function(client)
                return client:Health()
            end,
            GetMax = function(client)
                return client:GetMaxHealth()
            end,
            GetLabel = function(client)
                return getHealthState(getHealthFraction(client))
            end,
        },
    }

    if ( marauth.needs:IsIgnored(localCharacter) ) then return bars end

    local needs = marauth.needs:GetAll()
    for i = 1, #needs do
        local need = needs[i]
        bars[#bars + 1] = {
            id = need.id,
            color = need.color,
            glyph = need.icon or NEED_GLYPHS[need.id] or "circle-dashed",
            caption = kit.Spaced(marauth.language:Translate(need.name)),
            GetFraction = function(client, character)
                if ( !istable(character) ) then return 1 end

                return marauth.needs:GetFraction(character, need.id)
            end,
            GetValue = function(client, character)
                if ( !istable(character) ) then return need.max end

                return marauth.needs:GetLevel(character, need.id)
            end,
            GetMax = function()
                return need.max
            end,
            GetLabel = function(client, character)
                if ( !istable(character) ) then return marauth.language:Translate(need.name) end

                return marauth.needs:GetLabel(need.id, marauth.needs:GetTier(character, need.id))
            end,
        }
    end

    return bars
end

local function isSpawnMenuKey(key)
    local bind = input.LookupBinding("+menu", true)
    local boundKey = bind and input.GetKeyCode(bind)

    return key == boundKey or ( !boundKey and key == KEY_Q )
end

-- Resolves a rowID against the `character.itemClasses` bridge map, accepting either key form. The map arrives over the wire, and a payload that round-tripped through a string-keyed encoder hands back `["17"]` where the equipment tables hold `17`. Mirrors `resolveClassForRow` in the character meta. Returns nil when the row is unknown: the caller renders that slot as empty, never as nothing.
local function resolveBridgeClass(classes, rowID)
    if ( !istable(classes) or !rowID ) then return nil end

    local class = classes[rowID] or classes[tostring(rowID)]

    return isstring(class) and class or nil
end

--- Keeps empty slots clickable for Derma without invoking a previous item's action.
local function onEmptyCellClicked()
end

---@class marauth.tab.divider : DButton
--- The seam between the character side and the tab: a hairline that fades out at both ends with a chevron at its middle, pointing the way the side will move.
local DIVIDER = {}

function DIVIDER:Init()
    self:SetText("")
    self:SetCursor("hand")
end

function DIVIDER:DoClick()
    local shell = self.shell
    if ( !IsValid(shell) ) then return end

    shell:ToggleCharacterSide()
end

function DIVIDER:Paint(width, height)
    local hover = kit.Hover(self, self:IsHovered())
    local cx = math.floor(width / 2)
    local glyphSize = math.floor(ScreenScale(6))
    local cy = height / 2

    kit.RuleVertical(cx, 0, cy - glyphSize, ColorAlpha(MARAUTH_COLOR_WHITE, 26 + 30 * hover))
    kit.RuleVertical(cx, cy + glyphSize, height - cy - glyphSize, ColorAlpha(MARAUTH_COLOR_WHITE, 26 + 30 * hover))

    local shell = self.shell
    local glyph = ( IsValid(shell) and shell.bCharacterCollapsed ) and "chevron-right" or "chevron-left"

    marauth.glyph:DrawCentered(glyph, cx - ( hover * ScreenScale(0.6) ) * ( glyph == "chevron-left" and 1 or -1 ), cy, glyphSize, ColorAlpha(MARAUTH_COLOR_WHITE, 110 + 130 * hover))
end

function DIVIDER:PaintOver()
end

vgui.Register("marauth.tab.divider", DIVIDER, "DButton")

---@class marauth.tab.close : DButton
--- The close action in the top-right corner: a letterspaced word and a cross, brightening under the cursor.
local CLOSE = {}

function CLOSE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self.spacedLabel = kit.Spaced(marauth.language:Get("inventory.action.close"))

    local glyph = math.floor(ScreenScale(5))
    self:SetSize(kit.TextSize(self.spacedLabel, "marauth.kit.meta") + glyph + ScreenScale(8), math.floor(ScreenScale(10)))
end

function CLOSE:Paint(width, height)
    local hover = kit.Hover(self, self:IsHovered())
    local color = ColorAlpha(MARAUTH_COLOR_WHITE, 110 + 145 * hover)
    local glyph = math.floor(ScreenScale(5))

    marauth.glyph:Draw("x", width - glyph, ( height - glyph ) / 2, glyph, color)
    draw.SimpleText(self.spacedLabel, "marauth.kit.meta", width - glyph - ScreenScale(2), height / 2, color, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

function CLOSE:PaintOver()
end

vgui.Register("marauth.tab.close", CLOSE, "DButton")

---@class marauth.tab.discord : DButton
--- The Discord link beside the close action in the top-right corner.
local DISCORD = {}

function DISCORD:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTooltip(marauth.language:Get("inventory.tab.discord"))
    self:SetSize(math.floor(ScreenScale(15)), math.floor(ScreenScale(15)))
end

function DISCORD:Paint(width, height)
    local alpha = self:IsHovered() and 255 or 110
    local size = math.floor(math.min(width, height) * 0.8)

    marauth.render.DrawMaterial(0, ( width - size ) / 2, ( height - size ) / 2, size, size,
        ColorAlpha(MARAUTH_COLOR_WHITE, alpha), marauth.ui:GetMaterial(MARAUTH_MATERIAL_ICON_DISCORD))
end

function DISCORD:DoClick()
    gui.OpenURL(MARAUTH_CONFIG_LINK_DISCORD)
end

function DISCORD:PaintOver()
end

vgui.Register("marauth.tab.discord", DISCORD, "DButton")

---@class marauth.tab.side : EditablePanel
--- The character side's own surface: it paints who the side shows (an emblem in a ring, the faction, the name, the role and money) and the need dials, and it hosts the slot nodes, so all of it slides as one when the side collapses. Slot input it does not handle itself is passed to the shell.
local SIDE = {}

function SIDE:Init()
    self.dials = {}
    self.dialFracs = {}
end

function SIDE:HandleSlotDoubleClick(slot)
    if ( !IsValid(self.shell) ) then return end

    self.shell:HandleSlotDoubleClick(slot)
end

--- Layout of everything on the side, in its own coordinates: the identity block, a column of apparel nodes, a column of equipment nodes beside it, the gear block of small pouch nodes under the apparel column, and the dial row at the bottom. Every slot stays in the gutter left of the paper doll's face (see `SLOT_GUTTER_SHARE`), and the nodes shrink when the screen is too short for the apparel column or too wide for the gutter. The dials spread across the side up to a set spacing, so their captions keep room on a narrow 4:3 side as well as a wide one.
---@realm client
---@param width number
---@param height number
---@return table layout
function SIDE:ComputeLayout(width, height)
    local margin = math.floor(ScreenScale(9))
    local dialCount = math.max(1, #self.dials)
    local dialSize = math.floor(ScreenScale(22))
    local dialPitch = math.floor(dialSize + ScreenScale(13))

    if ( dialCount > 1 ) then
        local spread = ( width - margin * 2 - dialSize ) / ( dialCount - 1 )
        dialPitch = math.floor(math.Clamp(spread, dialPitch, dialSize + ScreenScale(24)))
    end

    if ( margin * 2 + dialPitch * ( dialCount - 1 ) + dialSize > width ) then
        dialPitch = math.floor(( width - margin * 2 ) / dialCount)
        dialSize = math.floor(math.min(dialSize, dialPitch - ScreenScale(8)))
    end

    local dialBlock = dialSize + math.floor(ScreenScale(15))
    local dialTop = height - math.floor(ScreenScale(10)) - dialBlock

    local node = ScreenScale(17)
    local gap = ScreenScale(4.5)
    local top = math.floor(ScreenScale(46))
    local scale = 1

    local available = dialTop - top - ScreenScale(8)
    local gearRows = math.max(1, math.ceil(MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE / GEAR_COLUMNS))
    local needed = math.max(( node + gap ) * #APPAREL_ORDER - gap, ( node + gap ) * ( #APPAREL_ORDER + gearRows - 1 ) + node * GEAR_NODE_SCALE)
    if ( needed > available ) then
        scale = available / needed
    end

    local extent = node * 2 + gap * 1.6
    local room = height * SLOT_GUTTER_SHARE - margin
    if ( extent * scale > room ) then
        scale = room / extent
    end

    scale = math.max(0.45, scale)
    node = math.floor(node * scale)
    gap = math.floor(gap * scale)

    local pitch = node + gap
    local gearNode = math.floor(node * GEAR_NODE_SCALE)
    local gearPitch = gearNode + math.floor(gap * 1.6)
    local equipmentX = margin + node + math.floor(gap * 1.6)
    local equipmentTop = top + math.floor(pitch * 1.5)

    return {
        margin = margin,
        node = node,
        pitch = pitch,
        top = top,
        apparelX = margin,
        equipmentX = equipmentX,
        equipmentTop = equipmentTop,
        gearNode = gearNode,
        gearPitch = gearPitch,
        gearX = margin,
        gearRows = gearRows,
        gearTop = top + #APPAREL_ORDER * pitch,
        dialSize = dialSize,
        dialPitch = dialPitch,
        dialTop = dialTop,
    }
end

--- Places every node the shell has handed over for the current layout.
---@realm client
function SIDE:PerformLayout(width, height)
    local layout = self:ComputeLayout(width, height)
    self.layout = layout

    local shell = self.shell
    if ( !IsValid(shell) or !istable(shell.nodes) ) then return end

    for key, node in pairs(shell.nodes) do
        if ( !IsValid(node) ) then continue end

        local x, y
        local size = layout.node

        if ( node.nodeKind == "apparel" ) then
            x, y = layout.apparelX, layout.top + ( node.nodeIndex - 1 ) * layout.pitch
        elseif ( node.nodeKind == "equipment" ) then
            x, y = layout.equipmentX, layout.equipmentTop + ( node.nodeIndex - 1 ) * layout.pitch
        else
            local index = node.nodeIndex - 1
            local rows = layout.gearRows
            local column = math.floor(index / rows)
            local inColumn = math.min(rows, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE - column * rows)

            x = layout.gearX + column * layout.gearPitch
            y = layout.gearTop + math.floor(( index % rows + ( rows - inColumn ) / 2 ) * layout.pitch)
            size = layout.gearNode
        end

        node:SetPos(x, y)
        node:SetSize(size, size)
    end
end

--- Draws text with a soft drop shadow, so it stays readable over the character preview.
---@realm client
---@param text string
---@param font string
---@param x number
---@param y number
---@param color Color
---@param alignX? number
---@param alignY? number
local function drawShadowed(text, font, x, y, color, alignX, alignY)
    draw.SimpleText(text, font, x + 1, y + 1, ColorAlpha(MARAUTH_COLOR_BLACK, color.a * 0.7), alignX or TEXT_ALIGN_LEFT, alignY or TEXT_ALIGN_TOP)
    draw.SimpleText(text, font, x, y, color, alignX or TEXT_ALIGN_LEFT, alignY or TEXT_ALIGN_TOP)
end

--- Paints the identity block: the faction emblem white inside a ring in the faction's colour, the faction letterspaced above the name, and a line under it with the role and money (or, while searching someone, what is being searched).
---@realm client
---@param identity table From `marauth.tab:GetSideFigures`.
function SIDE:PaintIdentity(identity)
    local margin = math.floor(ScreenScale(9))
    local ring = math.floor(ScreenScale(22))
    local top = math.floor(ScreenScale(10))
    local cx, cy = margin + ring / 2, top + ring / 2
    local accent = identity.accent

    marauth.render.DrawCircle(cx, cy, ring, ColorAlpha(MARAUTH_COLOR_BLACK, 90))
    kit.Ring(cx, cy, ring / 2, math.max(1, ScreenScale(0.45)), ColorAlpha(accent, 170))

    if ( identity.emblem ) then
        local size = math.floor(ring * 0.56)

        surface.SetDrawColor(255, 255, 255, 235)
        surface.SetMaterial(identity.emblem)
        surface.DrawTexturedRect(cx - size / 2, cy - size / 2, size, size)
    end

    local x = margin + ring + math.floor(ScreenScale(5))
    local maxWide = self:GetWide() - x - margin

    if ( identity.fittedWide != maxWide ) then
        identity.fittedWide = maxWide
        identity.fittedName = kit.Ellipsize(identity.name, "marauth.tab.name", maxWide)
    end

    local nameY = top + ScreenScale(3.5)
    local _, nameTall = kit.TextSize("A", "marauth.tab.name")

    drawShadowed(identity.eyebrow, "marauth.kit.meta", x, top - ScreenScale(0.5), ColorAlpha(accent, 235))
    drawShadowed(identity.fittedName, "marauth.tab.name", x, nameY, MARAUTH_COLOR_WHITE)

    local subY = math.max(top + ScreenScale(17.5), nameY + nameTall)
    local glyph = math.floor(ScreenScale(4))

    for i = 1, #identity.facts do
        local fact = identity.facts[i]

        if ( fact.glyph and marauth.glyph:Draw(fact.glyph, x, subY + ScreenScale(0.5), glyph, MARAUTH_COLOR_WHITE_40) ) then
            x = x + glyph + ScreenScale(1.5)
        end

        drawShadowed(fact.text, "marauth.kit.small", x, subY, fact.color or MARAUTH_COLOR_WHITE_60)
        x = x + kit.TextSize(fact.text, "marauth.kit.small") + ScreenScale(6)
    end
end

--- Paints the need dials: a thin ring per need filling clockwise from the top in the need's colour, its glyph inside, its state and value under it, and its name in small capitals. A hovered item that would change a need pulses the span it would add (white) or take (red).
---@realm client
---@param layout table From `ComputeLayout`.
function SIDE:PaintDials(layout)
    local shell = self.shell
    local client = marauth.client
    if ( !IsValid(client) or #self.dials == 0 ) then return end

    local character = client:GetCharacter()
    local radius = layout.dialSize / 2
    local thickness = math.max(2, math.floor(ScreenScale(0.9)))
    local cy = layout.dialTop + radius
    local pulse = ( math.sin(RealTime() * STAT_PREVIEW_RATE * math.pi * 2) + 1 ) / 2

    for i = 1, #self.dials do
        local data = self.dials[i]
        local cx = layout.margin + ( i - 1 ) * layout.dialPitch + radius
        local fraction = math.Clamp(data.GetFraction(client, character) or 0, 0, 1)
        local shown = kit.Damp(self.dialFracs[i] or fraction, fraction, 6)
        local color = kit.Lift(data.color, 1.7)
        local projected = IsValid(shell) and shell:GetProjectedFraction(data, client, fraction) or fraction

        self.dialFracs[i] = shown

        kit.Ring(cx, cy, radius, 1, MARAUTH_COLOR_WHITE_10)
        kit.Arc(cx, cy, radius, thickness, 270, 360 * shown, ColorAlpha(color, 235))

        if ( projected != fraction ) then
            local alpha = Lerp(pulse, STAT_PREVIEW_ALPHA_MIN, STAT_PREVIEW_ALPHA_MAX)
            local from, to = math.min(projected, fraction), math.max(projected, fraction)
            local tint = projected > fraction and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_ERROR

            kit.Arc(cx, cy, radius, thickness, 270 + 360 * from, 360 * ( to - from ), ColorAlpha(tint, alpha))
        end

        local glyphAlpha = fraction < 0.2 and Lerp(pulse, 120, 255) or 230
        marauth.glyph:DrawCentered(data.glyph, cx, cy, layout.dialSize * 0.42, ColorAlpha(color, glyphAlpha))

        local label = marauth.language:Translate(data.GetLabel(client, character) or "")
        local value = tostring(math.floor(tonumber(data.GetValue(client, character)) or 0))
        local labelY = layout.dialTop + layout.dialSize + ScreenScale(2.5)
        local labelWide = kit.TextSize(label, "marauth.kit.small")
        local valueWide = kit.TextSize(value, "marauth.kit.small")
        local bValue = labelWide + ScreenScale(1.5) + valueWide <= layout.dialPitch - ScreenScale(3)
        local startX = cx - ( bValue and labelWide + ScreenScale(1.5) + valueWide or labelWide ) / 2

        drawShadowed(label, "marauth.kit.small", startX, labelY, MARAUTH_COLOR_WHITE)

        if ( bValue ) then
            drawShadowed(value, "marauth.kit.small", startX + labelWide + ScreenScale(1.5), labelY, MARAUTH_COLOR_WHITE_40)
        end

        drawShadowed(data.caption, "marauth.kit.meta", cx, labelY + ScreenScale(7), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_CENTER)
    end
end

--- Paints the note that marks the side as somebody else while it shows a search subject, where the player's own dials normally sit, so searching your own corpse never looks like your own inventory.
---@realm client
---@param identity table
---@param layout table
function SIDE:PaintSubjectNote(identity, layout)
    if ( !identity.note or identity.note == "" ) then return end

    local width = math.min(self:GetWide() - layout.margin * 2, ScreenScale(150))
    if ( self.noteSource != identity.note or self.noteWidth != width ) then
        self.noteSource = identity.note
        self.noteWidth = width
        self.noteLines = kit.WrapText(identity.note, "marauth.kit.small", width)
    end

    local _, lineTall = kit.TextSize("A", "marauth.kit.small")
    local y = self:GetTall() - ScreenScale(12) - #self.noteLines * lineTall

    marauth.render().Rect(layout.margin, y - ScreenScale(3), math.floor(ScreenScale(24)), 1):Color(MARAUTH_COLOR_WARNING.r, MARAUTH_COLOR_WARNING.g, MARAUTH_COLOR_WARNING.b, 120):Draw()

    for i = 1, #self.noteLines do
        drawShadowed(self.noteLines[i], "marauth.kit.small", layout.margin, y + ( i - 1 ) * lineTall, MARAUTH_COLOR_WHITE_80)
    end
end

function SIDE:Paint(width, height)
    local shell = self.shell
    if ( !IsValid(shell) ) then return end

    local identity = shell:GetSideFigures()
    if ( !identity ) then return end

    local layout = self.layout or self:ComputeLayout(width, height)

    self:PaintIdentity(identity)

    if ( shell.subject ) then
        self:PaintSubjectNote(identity, layout)
        return
    end

    self:PaintDials(layout)
end

vgui.Register("marauth.tab.side", SIDE, "EditablePanel")

local PANEL = {}

function PANEL:Init()
    if ( IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Remove()
    end

    marauth.ui.tab = self

    self.bCharacterCollapsed = marauth.ui.tabCharacterCollapsed == true
    self.characterCollapseFraction = self.bCharacterCollapsed and 1 or 0
    self.openFrac = 0
    self.nodes = {}
    self.nextPreviewCheck = 0
    self.nextStatPreview = 0
    self.nextFigures = 0
    self.tabFrac = 1
    self.contentInset = nil
    self.contentInsetTarget = 0
    self.bContentDirty = false
    self.bInsetGliding = false

    self:SetSize(ScrW(), ScrH())
    self:Center()
    self:MakePopup()
    self:SetAlpha(0)

    self.model = self:Add("marauth.model")
    self.model:SetSize(self:GetTall(), self:GetTall())
    self.model:SetFOV(20)
    self.model:SetCamPos(Vector(64, -24, 56))
    self.model:SetLookAt(Vector(0, 0, 56))

    self.model.Think = function(this)
        self:ThinkPreview()

        local entity = this.Entity
        if ( !IsValid(entity) ) then return end

        local fraction = kit.Ease(self.openFrac) * ( 1 - self.characterCollapseFraction )
        entity:SetPos(LerpVector(fraction, Vector(-16, -32, 0), Vector(-32, 6, 0)))
    end

    self.model.PaintOver = function(this, width, height)
        local color = ColorAlpha(MARAUTH_COLOR_BLACK_50, MARAUTH_COLOR_BLACK_50.a * (1 - self.characterCollapseFraction))
        marauth.render.DrawMaterial(0, 0, 0, width, height, color, MARAUTH_MATERIAL_GRADIENT_LEFT)
    end

    timer.Simple(0, function()
        if ( !IsValid(self) or !IsValid(self.model) ) then return end

        local camZ = 56
        local entity = self.model.Entity
        if ( IsValid(entity) ) then
            local head

            for i = 0, entity:GetBoneCount() - 1 do
                local name = entity:GetBoneName(i)
                if ( name and string.find(string.lower(name), "head") ) then
                    head = i
                    break
                end
            end

            if ( head ) then
                local headPos = entity:GetBonePosition(head)
                if ( headPos ) then
                    camZ = headPos.z - 8
                end
            end
        end

        self.model:SetCamPos(Vector(60, -20, camZ))
        self.model:SetLookAt(Vector(0, 0, camZ))
    end)

    self.model:SetAmbientLight(Color( 95, 105, 130 ) )

    self.side = self:Add("marauth.tab.side")
    self.side.shell = self
    self.side.dials = buildStatusBars(IsValid(marauth.client) and marauth.client:GetCharacter() or nil)

    self.container = self:Add("EditablePanel")
    self.container.Paint = function(_, width, height)
        self:PaintHeader(width, height)
    end

    self.tabs = self:Add("EditablePanel")
    self.tabs.PerformLayout = function(_, width, height)
        self:LayoutRail(width, height)
    end

    self.tabs.Paint = function(_, width, height)
        self:PaintRail(width, height)
    end

    self.close = self:Add("marauth.tab.close")
    self.close:SetZPos(32767)

    self.close.DoClick = function()
        self:Close()
    end

    self.discord = self:Add("marauth.tab.discord")
    self.discord:SetZPos(32767)

    self.divider = self:Add("marauth.tab.divider")
    self.divider.shell = self
    self.divider:SetZPos(32767)
    self:UpdateCharacterDivider()

    self:RefreshPlayerPreview(true)
    self:CreateCharacterSlots()

    local hookName = "marauth.tab.character.refresh." .. tostring(self)
    hook.Add("OnInventoryUpdated", hookName, function()
        if ( !IsValid(self) ) then
            hook.Remove("OnInventoryUpdated", hookName)
            return
        end

        self:CreateCharacterSlots()
    end)

    hook.Add("OnStorageContainerSnapshot", hookName, function()
        if ( !IsValid(self) ) then
            hook.Remove("OnStorageContainerSnapshot", hookName)
            return
        end

        if ( self.subject ) then
            self:CreateCharacterSlots()
        end
    end)

    self.refreshHookName = hookName

    self:LayoutShell()
    self:CreateTabButtons()

    local outer = self
    self:Receiver(MARAUTH_INVENTORY_DRAG_CHANNEL, function(_, dragged, dropped)
        if ( !dropped ) then return end

        outer:HandleWorldDrop(dragged)
    end)

    self:Open()
end

--- Reads the status effects of the item under the cursor. Polling the hovered panel rather than tracking enter and exit means a slot removed mid-hover cannot leave a preview behind. Nothing previews during a drag, when the cursor is carrying an item rather than pointing at one.
---@realm client
---@return table|nil effects Signed point changes keyed by dial id.
function PANEL:ResolveStatPreview()
    if ( dragndrop.IsDragging() ) then return nil end

    local hovered = vgui.GetHoveredPanel()
    if ( !IsValid(hovered) or !isfunction(hovered.GetStatEffects) ) then return nil end

    return hovered:GetStatEffects()
end

--- Returns where a dial would land under the current hover preview, or `fraction` when the hovered item does not touch it.
---@realm client
---@param data table Dial descriptor.
---@param client Player The local player.
---@param fraction number The dial's current 0-1 fill.
---@return number projected The dial's 0-1 fill after use.
function PANEL:GetProjectedFraction(data, client, fraction)
    local delta = self.statPreview and tonumber(self.statPreview[data.id]) or 0
    if ( delta == 0 ) then return fraction end

    return math.Clamp(fraction + delta / math.max(1, data.GetMax(client)), 0, 1)
end

--- Updates the divider's action hint to match the character-side destination.
---@realm client
function PANEL:UpdateCharacterDivider()
    self.divider:SetTooltip(self.bCharacterCollapsed and marauth.language:Get("inventory.divider.show") or marauth.language:Get("inventory.divider.hide"))
end

--- Toggles the shared character side without replacing the active tab or its widgets.
---@realm client
function PANEL:ToggleCharacterSide()
    if ( self.bClosing or RealTime() < (self.openingUntil or 0) ) then return end

    self.bCharacterCollapsed = !self.bCharacterCollapsed
    marauth.ui.tabCharacterCollapsed = self.bCharacterCollapsed
    self:UpdateCharacterDivider()
    self:UpdateCharacterVisibility()
end

--- Width of the character side: a third of the screen, held back on very wide screens so the side does not outgrow the character standing in it.
---@realm client
---@return number wide
function PANEL:GetSideWide()
    return math.floor(math.min(self:GetWide() / 3, self:GetTall() * 0.62))
end

--- Width of the tab rail along the right edge.
---@realm client
---@return number wide
function PANEL:GetRailWide()
    return math.floor(ScreenScale(22))
end

--- Height of the header over the open tab.
---@realm client
---@return number tall
function PANEL:GetHeaderTall()
    return math.floor(ScreenScale(30))
end

--- Returns the content's left edge for the current eased character-side width.
---@realm client
---@return number left Content X in the tab shell.
function PANEL:GetContentLeft()
    return Lerp(kit.Ease(self.characterCollapseFraction), self:GetSideWide() + ScreenScale(16), ScreenScale(14))
end

--- Hides character widgets once the side has slid away and disables them while it is collapsed. While the side shows somebody else (see `ResolveSubject`), the local player's dials stay hidden, and the subject's own slots show in the nodes when the search provides them.
---@realm client
function PANEL:UpdateCharacterVisibility()
    local bVisible = self.characterCollapseFraction < 0.999
    local bInteractive = !self.bCharacterCollapsed and !self.bClosing

    self.model:SetVisible(bVisible)

    if ( IsValid(self.side) ) then
        self.side:SetVisible(bVisible)
        self.side:SetMouseInputEnabled(bInteractive)
    end

    local bNodes = self.subject == nil or istable(self:GetSubjectSession())

    for _, node in pairs(self.nodes) do
        if ( IsValid(node) ) then
            node:SetVisible(bNodes and !node.bDropAnimHidden)
            node:SetMouseInputEnabled(bInteractive and bNodes)
        end
    end
end

--- Asks `GetInventoryTabSubject` whether the character side should show someone other than the local player, such as a body being searched. A subject is `{ id, entity, name, faction, class, label, note }`: `entity` supplies the look, name/faction/class the header, and the optional `label` / `note` the caption and explanation the side draws so it never passes for the player's own. Visibility is re-applied whenever the answer changes, so the side reverts on its own the moment the hook stops answering.
---@realm client
---@return table|nil subject The subject to show, or nil for the local player.
function PANEL:ResolveSubject()
    local subject = hook.Run("GetInventoryTabSubject", self)
    if ( !istable(subject) or !IsValid(subject.entity) ) then subject = nil end

    local previousID = self.subjectID
    self.subject = subject
    self.subjectID = subject and subject.id or nil

    if ( self.subjectID != previousID ) then
        self.modelAppearanceSignature = nil
        self.figures = nil
        self:CreateCharacterSlots()
    end

    return subject
end

--- Returns the name and faction index the character side should show: the subject's when there is one, otherwise the local player's own. Returns nil while the local player has no character.
---@realm client
---@return string|nil name Display name.
---@return number faction Faction index.
function PANEL:GetSideIdentity()
    local subject = self.subject
    if ( subject ) then
        return isstring(subject.name) and subject.name or marauth.language:Get("inventory.unknown"), tonumber(subject.faction) or 0
    end

    local character = marauth.client:GetCharacter()
    if ( !character ) then return nil, 0 end

    return marauth.client:GetDisplayName(marauth.client) or marauth.language:Get("inventory.unknown"), character:GetFaction()
end

-- Drawn for a faction that sets no icon.
local DEFAULT_EMBLEM = Material("marauth/ui/faction_default.png", "smooth mips")

--- Resolves a faction's emblem to a material, whatever form the faction declared it in.
---@realm client
---@param faction table
---@return IMaterial
local function resolveEmblem(faction)
    return marauth.faction:GetIconMaterial(faction) or DEFAULT_EMBLEM
end

--- Gathers what the side's identity block and the header show, rebuilt a couple of times a second rather than every frame: the emblem, the faction, the name, the facts under it, and the subject's note.
---@realm client
---@return table|nil figures
function PANEL:GetSideFigures()
    if ( self.figures and RealTime() < self.nextFigures ) then return self.figures end

    self.nextFigures = RealTime() + FIGURES_INTERVAL

    local name, factionIndex = self:GetSideIdentity()
    if ( !name ) then
        self.figures = nil
        return nil
    end

    local faction = marauth.faction:GetByIndex(factionIndex)
    local figures = {
        name = name,
        accent = kit.Lift(istable(faction) and faction.color or MARAUTH_COLOR_GRAY_LIGHT, 1.25),
        emblem = istable(faction) and resolveEmblem(faction) or nil,
        eyebrow = kit.Spaced(istable(faction) and marauth.language:Translate(faction.name) or marauth.language:Get("inventory.unknown")),
        facts = {},
    }

    local subject = self.subject
    if ( subject ) then
        figures.eyebrow = kit.Spaced(isstring(subject.label) and marauth.language:Translate(subject.label) or marauth.language:Get("inventory.subject.searching"))
        figures.accent = MARAUTH_COLOR_WARNING
        figures.note = marauth.language:Translate(subject.note)

        if ( istable(faction) ) then
            figures.facts[1] = { glyph = "id-card", text = marauth.language:Translate(faction.name) }
        end

        self.figures = figures

        return figures
    end

    local character = marauth.client:GetCharacter()
    local class = istable(character) and marauth.class:GetByIndex(character:GetClass()) or nil

    if ( istable(class) and isstring(class.name) ) then
        figures.facts[#figures.facts + 1] = { glyph = "id-card", text = marauth.language:Translate(class.name) }
    end

    if ( istable(character) and isfunction(character.GetCurrency) ) then
        figures.facts[#figures.facts + 1] = { glyph = "coins", text = marauth.currency:Format(tonumber(character:GetCurrency()) or 0, true) }
    end

    self.figures = figures

    return figures
end

--- Moves and sizes every part of the frame for the current open and collapse fractions. Runs every frame while anything is moving and whenever the screen changes size; positions only, nothing is rebuilt.
---@realm client
function PANEL:LayoutShell()
    local width, height = self:GetWide(), self:GetTall()
    local open = kit.Ease(self.openFrac)
    local collapse = kit.Ease(self.characterCollapseFraction)
    local sideWide = self:GetSideWide()
    local railWide = self:GetRailWide()
    local margin = math.floor(ScreenScale(4))

    local railX = width - railWide - margin + ( 1 - open ) * ( railWide + margin * 4 )
    self.tabs:SetPos(math.floor(railX), 0)
    self.tabs:SetSize(railWide, height)

    local closeX = width - self.close:GetWide() - ScreenScale(6) + ( 1 - open ) * ScreenScale(12)
    local closeY = math.floor(ScreenScale(7))
    self.close:SetPos(math.floor(closeX), closeY)
    self.discord:SetPos(math.floor(closeX - self.discord:GetWide() - ScreenScale(8)),
        math.floor(closeY + ( self.close:GetTall() - self.discord:GetTall() ) / 2 + ScreenScale(1)))

    local sideX = -sideWide * collapse - ( 1 - open ) * sideWide * 0.25
    self.side:SetPos(math.floor(sideX), 0)
    self.side:SetSize(sideWide, height)
    self.side:SetAlpha(255 * ( 1 - collapse ))

    local left = self:GetContentLeft()
    local right = width - railWide - margin - ScreenScale(12)
    local contentWide = math.max(1, math.floor(right - left))
    local contentX = left + ( 1 - open ) * ScreenScale(24)
    local containerTall = height - math.floor(ScreenScale(16))
    local tabTall = containerTall - self:GetHeaderTall()

    self.contentInsetTarget = self:ResolveContentInset(contentWide, tabTall)

    if ( !self.bInsetGliding or !self.contentInset or self.contentInset == self.contentInsetTarget ) then
        self.contentInset = self.contentInsetTarget
        self.bInsetGliding = false
    end

    local inset = math.floor(self.contentInset)
    local wide = math.max(1, contentWide - inset * 2)

    self.container:SetPos(math.floor(contentX + inset), math.floor(ScreenScale(8)))
    self.container:SetSize(wide, containerTall)
    self.container:SetAlpha(255 * open)

    self.divider:SetSize(math.floor(ScreenScale(10)), height - math.floor(ScreenScale(40)))
    self.divider:SetPos(math.floor(left - ScreenScale(12)), math.floor(ScreenScale(20)))

    if ( IsValid(self.activeTab) ) then
        local slide = ( 1 - kit.Ease(self.tabFrac) ) * ScreenScale(4)

        self.activeTab:SetPos(0, math.floor(self:GetHeaderTall() + slide))

        if ( self.activeTab:GetWide() != wide or self.activeTab:GetTall() != tabTall ) then
            self.activeTab:SetSize(wide, tabTall)
            self.activeTab:InvalidateLayout(true)
        end
    end

    self:UpdateCharacterVisibility()
end

--- How far the content stands in from each side, for a tab that wants less width than it is given. A tab says so with `GetPreferredWide(width, height)`; the spare width is split either side, so the tab and its header sit centred between the character side and the rail instead of leaving a gap on the right.
---@realm client
---@param contentWide number Width the content area has.
---@param tabTall number Height the tab has under the header.
---@return number inset Pixels on each side.
function PANEL:ResolveContentInset(contentWide, tabTall)
    local tab = self.activeTab
    if ( !IsValid(tab) or !isfunction(tab.GetPreferredWide) ) then return 0 end

    local preferred = tab:GetPreferredWide(contentWide, tabTall)
    if ( !isnumber(preferred) or preferred >= contentWide ) then return 0 end

    return math.floor(( contentWide - preferred ) / 2)
end

--- Marks the content for a fresh layout on the next frame, for a tab whose wanted width just changed, such as the inventory opening a container beside the backpack. The content glides to its new width rather than jumping; a collapse or a resize follows its own motion instead, and a tab switch lands at once under the new tab's fade.
---@realm client
function PANEL:InvalidateContentWidth()
    self.bContentDirty = true
    self.bInsetGliding = true
end

--- Advances the frame's motion: opening and closing, the character side sliding, the open tab easing in, and the throttled reads of what the hovered item would do.
---@realm client
function PANEL:Think()
    if ( RealTime() >= self.nextStatPreview ) then
        self.nextStatPreview = RealTime() + STAT_PREVIEW_INTERVAL
        self.statPreview = !self.bClosing and self:ResolveStatPreview() or nil
    end

    local openTarget = self.bClosing and 0 or 1
    local collapseTarget = self.bCharacterCollapsed and 1 or 0
    local insetTarget = self.contentInsetTarget or 0
    local bInsetMoving = self.bInsetGliding and self.contentInset != nil and self.contentInset != insetTarget
    local bMoving = self.openFrac != openTarget or self.characterCollapseFraction != collapseTarget or self.tabFrac != 1 or bInsetMoving or self.bContentDirty

    self.bContentDirty = false
    self.openFrac = kit.Damp(self.openFrac, openTarget, OPEN_RATE)
    self.characterCollapseFraction = kit.Damp(self.characterCollapseFraction, collapseTarget, COLLAPSE_RATE)
    self.tabFrac = kit.Damp(self.tabFrac, 1, MARAUTH_KIT_DAMP_SMOOTH)

    if ( bInsetMoving ) then
        self.contentInset = kit.Damp(self.contentInset, insetTarget, COLLAPSE_RATE)

        if ( math.abs(self.contentInset - insetTarget) < 0.5 ) then
            self.contentInset = insetTarget
        end
    end

    self:SetAlpha(255 * kit.Ease(self.openFrac))

    if ( IsValid(self.activeTab) ) then
        self.activeTab:SetAlpha(255 * kit.Ease(self.tabFrac))
    end

    if ( self.bClosing and self.openFrac <= 0.02 ) then
        self:Remove()
        return
    end

    if ( bMoving or self.layoutWidth != self:GetWide() or self.layoutHeight != self:GetTall() ) then
        self.layoutWidth = self:GetWide()
        self.layoutHeight = self:GetTall()
        self:LayoutShell()
    end
end

-- Appends everything about an entity's look that the preview copies to a signature parts list, so a rebuild only happens when one of them actually moved.
local function appendAppearance(parts, entity)
    local proxyColors = marauth.appearance:GetProxyColors(entity)

    parts[#parts + 1] = entity:GetModel() or ""
    parts[#parts + 1] = tostring(entity:GetSkin() or 0)
    parts[#parts + 1] = istable(proxyColors) and util.TableToJSON(proxyColors) or ""

    for i = 0, entity:GetNumBodyGroups() - 1 do
        parts[#parts + 1] = tostring(entity:GetBodygroup(i))
    end

    return parts
end

--- Re-checks the paper doll's appearance a few times a second. Building the signature serialises the player's look, which is fine at this rate and needless every frame.
---@realm client
function PANEL:ThinkPreview()
    if ( RealTime() < self.nextPreviewCheck ) then return end

    self.nextPreviewCheck = RealTime() + PREVIEW_CHECK_INTERVAL
    self:RefreshPlayerPreview()
end

--- Rebuilds the inventory's character preview only when the shown character's model, skin, or bodygroups differ from the last rendered state. That is the embodied player, or the subject from `ResolveSubject` while there is one. Inventory updates and player-entity bodygroup replication can arrive on different ticks, so the preview re-checks a few times a second and converges as soon as replication lands.
---@realm client
---@param force? boolean Rebuild even when the computed appearance signature is unchanged.
function PANEL:RefreshPlayerPreview(force)
    if ( !IsValid(self.model) ) then return end

    local subject = self:ResolveSubject()
    if ( subject ) then
        self:RefreshSubjectPreview(subject, force)
        return
    end

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local character = client:GetCharacter()
    local signature = table.concat(appendAppearance({ istable(character) and character:GetGender() or "" }, client), ":")
    if ( !force and self.modelAppearanceSignature == signature ) then return end

    self.modelAppearanceSignature = signature
    self.model:SetPlayer(client)
end

--- Rebuilds the preview from a subject's entity, played with the subject's class preview animation when it has one.
---@realm client
---@param subject table Subject from `ResolveSubject`.
---@param force? boolean Rebuild even when the computed appearance signature is unchanged.
function PANEL:RefreshSubjectPreview(subject, force)
    local entity = subject.entity
    local signature = table.concat(appendAppearance({ "subject", tostring(subject.id) }, entity), ":")
    if ( !force and self.modelAppearanceSignature == signature ) then return end

    self.modelAppearanceSignature = signature

    local class = marauth.class:GetByIndex(tonumber(subject.class) or 0)
    self.model:MirrorEntity(entity, class and class.previewAnim)
end

--- Catch-all handler for a drag released outside every inventory box. The player's own rows go to the ground from wherever they are: a backpack row drops as-is, and an equipment / apparel row is released straight out of its slot rather than having to be put back in the backpack first. Container rows belong to a foreign inventory and are ignored. The actual world spawn is delegated to the server, which re-validates ownership and the bound / issued restrictions.
---@realm client
---@param dragged table Engine dragndrop payload; index 1 is the dragged slot panel.
function PANEL:HandleWorldDrop(dragged)
    local panel = istable(dragged) and dragged[1] or nil
    if ( !IsValid(panel) or !isfunction(panel.GetOrigin) ) then return end

    local origin = panel:GetOrigin()
    if ( !istable(origin) ) then return end

    if ( origin.kind == "equipment" ) then
        return marauth.inventory:RequestDropEquipped(origin.slot, origin.miscIndex)
    end

    if ( origin.kind == "apparel" ) then
        return marauth.inventory:RequestDropWorn(origin.slot)
    end

    if ( origin.kind != "backpack" ) then return end

    local rowID = tonumber(origin.instanceID)
    if ( !rowID ) then return end

    marauth.inventory:RequestDrop(rowID)
end

function PANEL:OnRemove()
    if ( isstring(self.refreshHookName) ) then
        hook.Remove("OnInventoryUpdated", self.refreshHookName)
        hook.Remove("OnStorageContainerSnapshot", self.refreshHookName)
    end
end

--- Returns the node for a slot, creating it the first time. Nodes are kept for the life of the menu and re-wired on every refresh, so an inventory update changes what a node shows instead of tearing every slot down and building it again.
---@realm client
---@param kind string "apparel", "equipment" or "misc".
---@param index number Position in its column or row.
---@return Panel node
function PANEL:GetNode(kind, index)
    if ( !IsValid(self.side) ) then return nil end

    local key = kind .. ":" .. index
    local node = self.nodes[key]
    if ( IsValid(node) ) then return node end

    node = self.side:Add("marauth.inventory.slot")
    node:SetStyle("node")
    node.nodeKind = kind
    node.nodeIndex = index
    self.nodes[key] = node

    return node
end

--- Wires every node for the current subject: the player's own equipment, apparel and gear, or, while a search with slots is open, the subject's.
---@realm client
function PANEL:CreateCharacterSlots()
    if ( !IsValid(self.side) ) then return end

    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    local character = client:GetCharacter()
    if ( !istable(character) ) then return end

    local session = self:GetSubjectSession()
    if ( istable(session) ) then
        self:CreateSubjectSlots(session.slots, istable(session.classes) and session.classes or {})
        self:FinishCharacterSlots()
        return
    end

    local equipment = istable(character.equipment) and character.equipment or {}
    local apparel   = istable(character.apparel) and character.apparel or {}
    local classes   = istable(character.itemClasses) and character.itemClasses or {}

    for i = 1, #APPAREL_ORDER do
        local key = APPAREL_ORDER[i]
        local rowID = tonumber(apparel[key])
        local class = (rowID and rowID > 0) and resolveBridgeClass(classes, rowID) or nil
        self:WireApparelCell(self:GetNode("apparel", i), rowID, class, key)
    end

    for i = 1, #EQUIPMENT_ORDER do
        local key = EQUIPMENT_ORDER[i]
        local rowID = tonumber(equipment[key])
        local class = (rowID and rowID > 0) and resolveBridgeClass(classes, rowID) or nil
        self:WireEquipmentCell(self:GetNode("equipment", i), rowID, class, key, nil)
    end

    local miscList = istable(equipment[MARAUTH_EQUIPMENT_MISC]) and equipment[MARAUTH_EQUIPMENT_MISC] or {}
    for i = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
        local rowID = tonumber(miscList[i] or miscList[tostring(i)])
        local class = (rowID and rowID > 0) and resolveBridgeClass(classes, rowID) or nil
        self:WireEquipmentCell(self:GetNode("misc", i), rowID, class, MARAUTH_EQUIPMENT_MISC, i)
    end

    self:FinishCharacterSlots()
end

--- Lays the nodes out and applies visibility after a re-wire.
---@realm client
function PANEL:FinishCharacterSlots()
    if ( IsValid(self.side) ) then
        self.side:InvalidateLayout()
    end

    self:UpdateCharacterVisibility()
end

--- Returns the open search session the character side is showing, when it carries character slots for the subject.
---@realm client
---@return table|nil session Cached storage session with `slots` and `classes`.
function PANEL:GetSubjectSession()
    if ( !istable(self.subject) ) then return nil end

    local _, recordID, session = marauth.lootable:GetOpenSession()
    if ( !istable(session) or recordID != self.subject.id or !istable(session.slots) ) then return nil end

    return session
end

--- Wires the nodes with a search subject's apparel, equipment and gear, in the same places as the player's own.
---@realm client
---@param slots table Subject slot maps `{ equipment, apparel }`, shaped like `character.equipment` and `character.apparel`.
---@param classes table Bridge map resolving rowID -> item class.
function PANEL:CreateSubjectSlots(slots, classes)
    local equipment = istable(slots.equipment) and slots.equipment or {}
    local apparel = istable(slots.apparel) and slots.apparel or {}

    for i = 1, #APPAREL_ORDER do
        local key = APPAREL_ORDER[i]
        self:WireSubjectCell(self:GetNode("apparel", i), tonumber(apparel[key]), classes, "apparel", key, nil)
    end

    for i = 1, #EQUIPMENT_ORDER do
        local key = EQUIPMENT_ORDER[i]
        self:WireSubjectCell(self:GetNode("equipment", i), tonumber(equipment[key]), classes, "equipment", key, nil)
    end

    local miscList = istable(equipment[MARAUTH_EQUIPMENT_MISC]) and equipment[MARAUTH_EQUIPMENT_MISC] or {}
    for i = 1, MARAUTH_INVENTORY_EQUIPMENT_MISC_SIZE do
        self:WireSubjectCell(self:GetNode("misc", i), tonumber(miscList[i] or miscList[tostring(i)]), classes, "equipment", MARAUTH_EQUIPMENT_MISC, i)
    end
end

--- Shows a slot's kind on an empty node: its glyph, and a tooltip naming it.
---@realm client
---@param cell Panel
---@param slotKey string
---@param hint string Second tooltip line.
local function setEmptySlot(cell, slotKey, hint)
    local info = marauth.inventory.slotInfo[slotKey]

    cell:SetGlyph(info and info.glyph or nil)
    cell:SetItem("")
    cell:SetOrigin(nil)
    cell.DoClick = onEmptyCellClicked
    cell:SetTooltip(( info and marauth.language:Translate(info.title) or marauth.language:Get("inventory.slot.equipment") ) .. ( hint and ( "\n" .. hint ) or "" ))
end

--- Configures a node as one of a search subject's slots. An occupied node can be dragged into the backpack, or double-clicked, to take the item; nothing can be dropped onto it.
---@realm client
---@param cell Panel The node to configure.
---@param rowID number|nil rowID of the item in the slot.
---@param classes table Bridge map resolving rowID -> item class.
---@param slotKind string `"equipment"` or `"apparel"`.
---@param slotKey string Equipment or apparel slot key.
---@param miscIndex? number Position within the gear block when slotKey is MARAUTH_EQUIPMENT_MISC.
function PANEL:WireSubjectCell(cell, rowID, classes, slotKind, slotKey, miscIndex)
    cell.bSubjectSlot = true
    self:WireNodeDrop(cell)

    local class = ( rowID and rowID > 0 ) and resolveBridgeClass(classes, rowID) or nil
    if ( !isstring(class) or class == "" ) then
        setEmptySlot(cell, slotKey, nil)
        return
    end

    cell:SetGlyph(nil)
    cell:SetItem(class)
    cell.DoClick = onEmptyCellClicked
    cell:SetOrigin({
        kind       = "containerSlot",
        slotKind   = slotKind,
        slot       = slotKey,
        miscIndex  = miscIndex,
        instanceID = rowID,
        class      = class,
    })
end

--- Double-click on a character-side node: takes the item out of a search subject's slot into the backpack.
---@realm client
---@param slot Panel The double-clicked node.
function PANEL:HandleSlotDoubleClick(slot)
    local origin = IsValid(slot) and slot:GetOrigin() or nil
    if ( !istable(origin) or origin.kind != "containerSlot" ) then return end

    marauth.storage:RequestTakeSlot(origin.slotKind, origin.slot, origin.miscIndex)
end

--- A node's position in the shell's own coordinates, for animations that live on the shell.
---@realm client
---@param cell Panel
---@return number x
---@return number y
function PANEL:GetNodeShellPos(cell)
    return self:ScreenToLocal(cell:LocalToScreen(0, 0))
end

--- Glides a ghost of the dragged item into a node while the server confirms the move.
---@realm client
---@param cell Panel Target node.
---@param sourcePanel Panel|nil Panel the drag came from, hidden for the glide when it stays on screen.
---@param class string Item class.
function PANEL:GlideIntoNode(cell, sourcePanel, class)
    local size = cell:GetWide()
    if ( size <= 0 ) then return end

    local x, y = self:GetNodeShellPos(cell)
    marauth.inventory.dragGhost:Slide(self, sourcePanel, x, y, size, class, nil, "node")
end

--- Installs a node's drop handling once: what a drag over it may do, and what releasing it there requests. The closures read the node's current slot (`dropSlotKey`, `dropMiscIndex`, `nodeKind`, `bSubjectSlot`) when they run, so re-wiring a node never needs a second receiver. A subject's node takes no drops at all.
---@realm client
---@param cell Panel The node.
function PANEL:WireNodeDrop(cell)
    if ( cell.bDropWired ) then return end

    cell.bDropWired = true

    local outer = self

    marauth.inventory.dragHover:WireCell(cell, {
        classify = function(o)
            if ( cell.bSubjectSlot ) then return nil end

            local mySlot  = cell.dropSlotKey
            local myIndex = cell.dropMiscIndex

            if ( cell.nodeKind == "apparel" ) then
                if ( o.kind != "backpack" ) then return "invalid" end

                local definition = isstring(o.class) and marauth.item:Get(o.class) or nil
                if ( !istable(definition) or definition.apparelSlot != mySlot ) then return "invalid" end

                return "valid"
            end

            if ( o.kind == "backpack" ) then
                local definition = isstring(o.class) and marauth.item:Get(o.class) or nil
                if ( !istable(definition) ) then return "invalid" end
                if ( definition.equipSlot != mySlot ) then return "invalid" end

                return "valid"
            end

            if ( mySlot == MARAUTH_EQUIPMENT_MISC
                and o.kind == "equipment"
                and o.slot == MARAUTH_EQUIPMENT_MISC
                and isnumber(o.miscIndex)
                and isnumber(myIndex)
                and o.miscIndex != myIndex ) then
                return "valid"
            end

            return "invalid"
        end,
        onDrop = function(o, dragged)
            if ( cell.bSubjectSlot ) then return end

            local mySlot  = cell.dropSlotKey
            local myIndex = cell.dropMiscIndex
            local sourcePanel = istable(dragged) and dragged[1] or nil

            if ( cell.nodeKind == "apparel" ) then
                if ( o.kind != "backpack" ) then return end

                local id = tonumber(o.instanceID)
                if ( !id ) then return end

                outer:GlideIntoNode(cell, sourcePanel, o.class)
                marauth.inventory:RequestWear(id, mySlot)
                return
            end

            if ( o.kind == "backpack" ) then
                local id = tonumber(o.instanceID)
                if ( !id ) then return end

                outer:GlideIntoNode(cell, sourcePanel, o.class)
                marauth.inventory:RequestEquip(id, mySlot, myIndex)
                return
            end

            if ( mySlot == MARAUTH_EQUIPMENT_MISC
                and o.kind == "equipment"
                and o.slot == MARAUTH_EQUIPMENT_MISC
                and isnumber(o.miscIndex)
                and isnumber(myIndex)
                and o.miscIndex != myIndex ) then

                outer:GlideIntoNode(cell, nil, o.class)
                marauth.inventory:RequestSwapMisc(o.miscIndex, myIndex)
            end
        end,
    })
end

--- Configures a node as an equipment slot. The origin descriptor carries `instanceID = rowID` and `class` so the card can resolve the item without round-tripping through `inventory.equipment` (which doesn't exist anymore: equipment lives on the character). Safe to call on every refresh: a node already showing the item keeps its picture, and the drop handling is installed once.
---@realm client
---@param cell Panel The node to configure.
---@param rowID number|nil rowID of the equipped item, or nil/0 for an empty node.
---@param class string|nil Item class id, or nil for an empty node.
---@param slotKey string Equipment slot key (MARAUTH_EQUIPMENT_*).
---@param miscIndex? number Position within the gear block when slotKey is MARAUTH_EQUIPMENT_MISC.
function PANEL:WireEquipmentCell(cell, rowID, class, slotKey, miscIndex)
    local outer = self

    cell.bSubjectSlot = nil
    cell.dropSlotKey = slotKey
    cell.dropMiscIndex = miscIndex
    self:WireNodeDrop(cell)

    if ( !rowID or rowID <= 0 or !isstring(class) ) then
        setEmptySlot(cell, slotKey, marauth.language:Get("inventory.slot.drag_equipment"))
        return
    end

    local origin = {
        kind       = "equipment",
        slot       = slotKey,
        miscIndex  = miscIndex,
        instanceID = rowID,
        class      = class,
    }

    cell:SetGlyph(nil)
    cell:SetItem(class)
    cell:SetOrigin(origin)
    cell.DoClick = function() outer:OnCharacterCellClicked(origin) end
end

--- Apparel counterpart to WireEquipmentCell. Apparel nodes don't support node-to-node swaps (each apparel slot is type-specific, head / face / torso / hands / legs / feet, and items aren't interchangeable between them), so a drop is backpack-only. The hover preview still surfaces type validity so the player sees green on a wearable / red on a misfit.
---@realm client
---@param cell Panel The node to configure.
---@param rowID number|nil rowID of the worn item, or nil/0 for an empty node.
---@param class string|nil Item class id, or nil for an empty node.
---@param slotKey string Apparel slot key (MARAUTH_APPAREL_*).
function PANEL:WireApparelCell(cell, rowID, class, slotKey)
    local outer = self

    cell.bSubjectSlot = nil
    cell.dropSlotKey = slotKey
    cell.dropMiscIndex = nil
    self:WireNodeDrop(cell)

    if ( !rowID or rowID <= 0 or !isstring(class) ) then
        setEmptySlot(cell, slotKey, marauth.language:Get("inventory.slot.drag_apparel"))
        return
    end

    local origin = {
        kind       = "apparel",
        slot       = slotKey,
        instanceID = rowID,
        class      = class,
    }

    cell:SetGlyph(nil)
    cell:SetItem(class)
    cell:SetOrigin(origin)
    cell.DoClick = function() outer:OnCharacterCellClicked(origin) end
end

--- Opens the frame: a sound, and the open fraction starts easing toward one.
---@realm client
function PANEL:Open()
    self.openingUntil = RealTime() + 0.35
    self.bClosing = false

    marauth.client:EmitSound("marauth/ui/woosh_effect_8.wav", 75, 120, 1, CHAN_STATIC)
end

--- Closes the frame: input stops at once and the frame eases away, removing itself when it has.
---@realm client
function PANEL:Close()
    if ( self.bClosing ) then return end

    self.bClosing = true
    self.statPreview = nil

    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)

    marauth.client:EmitSound("marauth/ui/woosh_effect_8.wav", 75, 80, 1, CHAN_STATIC)
end

--- Places the rail's buttons: the main tabs from the top, the tabs that ask to sit at the bottom from the bottom, with a fading hairline between the groups.
---@realm client
---@param width number
---@param height number
function PANEL:LayoutRail(width, height)
    local size = math.floor(ScreenScale(16))
    local x = math.floor(( width - size ) / 2)
    local topPitch = math.floor(ScreenScale(21))
    local bottomPitch = math.floor(ScreenScale(19))
    local y = math.floor(ScreenScale(38))
    local bottomY = height - math.floor(ScreenScale(10)) - size

    for _, button in ipairs(self.railTop or {}) do
        if ( !IsValid(button) ) then continue end

        button:SetPos(x, y)
        button:SetSize(size, size)
        y = y + topPitch
    end

    local bottom = self.railBottom or {}
    for i = #bottom, 1, -1 do
        local button = bottom[i]
        if ( !IsValid(button) ) then continue end

        button:SetPos(x, bottomY)
        button:SetSize(size, size)
        bottomY = bottomY - bottomPitch
    end

    self.railSeparatorY = #bottom > 0 and ( bottomY + size + bottomPitch - math.floor(ScreenScale(5))) or nil
end

--- Paints the hairline between the rail's two groups.
---@realm client
---@param width number
---@param height number
function PANEL:PaintRail(width, height)
    if ( !self.railSeparatorY ) then return end

    kit.Rule(math.floor(width * 0.2), self.railSeparatorY, math.floor(width * 0.6), MARAUTH_COLOR_WHITE_20)
end

--- Builds the rail from the `CreateTabButtons` definitions. A definition with a `panel` opens that tab; one with an `action` function instead runs it on click and never becomes the open tab, which is how the rail carries commands such as returning to the main menu. `order` (default 0) sorts a group, higher later, so within the bottom group the highest sits at the very foot of the rail.
---@realm client
function PANEL:CreateTabButtons()
    local buttons = {}
    hook.Run("CreateTabButtons", buttons)

    for i, button in ipairs(buttons) do
        button.railIndex = i
    end

    table.sort(buttons, function(a, b)
        local orderA, orderB = tonumber(a.order) or 0, tonumber(b.order) or 0
        if ( orderA != orderB ) then return orderA < orderB end

        return a.railIndex < b.railIndex
    end)

    self.tabButtons = buttons
    self.railTop = {}
    self.railBottom = {}
    self.railButtons = {}

    local first

    for _, button in ipairs(buttons) do
        local tabButton = self.tabs:Add("marauth.tab.button")
        tabButton:SetIcon(button.icon)
        tabButton:SetGlyph(button.glyph)
        local title = marauth.language:Translate(button.title) or marauth.language:Get("kit.menu")
        tabButton:SetTitle(title)

        local tooltip = title
        local description = marauth.language:Translate(button.description)
        if ( isstring(description) and description != "" ) then
            tooltip = tooltip .. "\n" .. description
        end

        tabButton:SetTooltip(tooltip)

        if ( isfunction(tabButton.SetBadgeSource) ) then
            tabButton:SetBadgeSource(isfunction(button.badge) and button.badge or function()
                return hook.Run("GetTabButtonBadge", button.panel)
            end)
        end

        local bAction = isfunction(button.action)

        tabButton.DoClick = function()
            if ( bAction ) then
                button.action(self)
                return
            end

            self:CreateTab(button)
        end

        tabButton.tabDefinition = button
        self.railButtons[#self.railButtons + 1] = tabButton

        if ( button.bBottom ) then
            self.railBottom[#self.railBottom + 1] = tabButton
        else
            self.railTop[#self.railTop + 1] = tabButton

            if ( !bAction ) then
                first = first or tabButton
            end
        end

        if ( !bAction and marauth.ui.tabLast == button.panel ) then
            tabButton:DoClick()
        end
    end

    if ( !IsValid(self.activeTab) and IsValid(first) ) then
        first:DoClick()
    end

    self.tabs:InvalidateLayout()
end

--- Marks the rail button of the open tab.
---@realm client
function PANEL:UpdateRailSelection()
    for _, tabButton in ipairs(self.railButtons or {}) do
        if ( IsValid(tabButton) ) then
            tabButton:SetSelected(tabButton.tabDefinition == self.activeTabButton)
        end
    end
end

function PANEL:CreateTab(button)
    if ( button.panel == "marauth.tab.inventory" and !marauth.inventory:CanInteract(marauth.client) ) then return end

    self.container:Clear()
    self.activeTab       = nil
    self.activeTabButton = button
    self.headerTitle     = nil
    self.headerMeta      = nil
    self.nextHeaderMeta  = 0

    local tab = self.container:Add(button.panel)
    tab:SetSize(self.container:GetWide(), self.container:GetTall() - self:GetHeaderTall())
    tab:SetPos(0, self:GetHeaderTall())

    self.activeTab = tab
    self.tabFrac = 0
    tab:SetAlpha(0)

    if ( button.callback ) then
        button.callback(tab)
    end

    self.bInsetGliding = false

    tab:InvalidateLayout(true)
    self:RefreshTabHeader()
    self:UpdateRailSelection()

    marauth.ui.tabLast = button.panel

    self:UpdateModelHeadTurn()
end

--- Sets the header's title from a list of blocks. The first block's `text` names the tab, falling back to the tab button's title; further blocks and their placement are no longer drawn, since the header now names the whole tab once on the left.
---@realm client
---@param blocks table Array of `{ text? }` descriptors.
function PANEL:SetTabHeader(blocks)
    local button = istable(self.activeTabButton) and self.activeTabButton or {}
    local first = istable(blocks) and blocks[1] or nil
    local title = marauth.language:Translate(istable(first) and isstring(first.text) and first.text or button.title) or marauth.language:Get("kit.menu")

    if ( self.headerSource == title ) then return end

    self.headerSource = title
    self.headerTitle = kit.Spaced(title)
end

--- Re-titles the header for the active tab, asking the tab itself how it wants to be named and falling back to its tab button.
---@realm client
function PANEL:RefreshTabHeader()
    if ( !istable(self.activeTabButton) ) then return end

    local blocks

    if ( IsValid(self.activeTab) and isfunction(self.activeTab.GetTabHeader) ) then
        blocks = self.activeTab:GetTabHeader()
    end

    self:SetTabHeader(istable(blocks) and blocks or { {} })
end

--- Figures the active tab shows on the right of the header (see the tab's `GetTabHeaderMeta`), read a couple of times a second.
---@realm client
---@return table meta Array of `{ glyph?, text }`.
function PANEL:GetHeaderMeta()
    if ( self.headerMeta and RealTime() < ( self.nextHeaderMeta or 0 ) ) then return self.headerMeta end

    self.nextHeaderMeta = RealTime() + FIGURES_INTERVAL
    self.headerMeta = {}

    if ( IsValid(self.activeTab) and isfunction(self.activeTab.GetTabHeaderMeta) ) then
        local meta = self.activeTab:GetTabHeaderMeta()
        self.headerMeta = istable(meta) and meta or {}
    end

    for i = 1, #self.headerMeta do
        self.headerMeta[i].text = marauth.language:Translate(self.headerMeta[i].text)
    end

    return self.headerMeta
end

--- Paints the header over the open tab: a small caption, the tab's name letterspaced, the tab's own figures on the right, and a hairline under them that fades out at both ends.
---@realm client
---@param width number
---@param height number
function PANEL:PaintHeader(width, height)
    local tall = self:GetHeaderTall()

    self.eyebrowSpaced = self.eyebrowSpaced or kit.Spaced(marauth.language:Get("inventory.shell.eyebrow"))

    draw.SimpleText(self.eyebrowSpaced, "marauth.kit.meta", 0, ScreenScale(2), MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(self.headerTitle or "", "marauth.tab.heading", 0, ScreenScale(8), MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    local meta = self:GetHeaderMeta()
    local x = width
    local y = ScreenScale(15)
    local glyph = math.floor(ScreenScale(4.5))

    for i = #meta, 1, -1 do
        local entry = meta[i]
        local textWide = kit.TextSize(entry.text or "", "marauth.kit.body")

        draw.SimpleText(entry.text or "", "marauth.kit.body", x, y, MARAUTH_COLOR_WHITE_80, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        x = x - textWide - ScreenScale(1.5)

        if ( entry.glyph and marauth.glyph:Draw(entry.glyph, x - glyph, y - glyph / 2, glyph, MARAUTH_COLOR_WHITE_40) ) then
            x = x - glyph
        end

        x = x - ScreenScale(8)
    end

    kit.Rule(0, tall - ScreenScale(5), width, MARAUTH_COLOR_WHITE_10)
end

--- Points the paper doll's head at the inventory grid while the inventory tab is up, and re-centres it for every other tab. The model panel eases between the two, so this only ever names the destination.
---@realm client
function PANEL:UpdateModelHeadTurn()
    if ( !IsValid(self.model) ) then return end

    local bInventory = istable(self.activeTabButton) and self.activeTabButton.panel == "marauth.tab.inventory"
    self.model:SetHeadYaw(bInventory and MODEL_HEAD_TURN_YAW or 0)
end

--- Returns the live inventory-tab panel, switching to it first if a different tab is currently active. Returns nil when no inventory tab is registered (some other addon disabled it).
---@realm client
---@return Panel|nil The active inventory-tab panel, or nil when none is registered.
function PANEL:OpenInventoryTab()
    if ( !marauth.inventory:CanInteract(marauth.client) ) then return nil end

    if ( IsValid(self.activeTab) and istable(self.activeTabButton) and self.activeTabButton.panel == "marauth.tab.inventory" ) then
        return self.activeTab
    end

    if ( !istable(self.tabButtons) ) then return nil end

    for _, button in pairs(self.tabButtons) do
        if ( istable(button) and button.panel == "marauth.tab.inventory" ) then
            self:CreateTab(button)
            return self.activeTab
        end
    end

    return nil
end

--- Click handler for an equipment / apparel node on the character side. Opens (or switches to) the inventory tab and tells it to show the item's card. The card handles equipment/apparel origins natively (Unequip / Take Off actions), so the player never has to leave the character side to act on what they clicked. Holding the drag modifier suppresses the whole gesture, matching the grid cells: shift-pressing a worn or equipped item is the start of a drag into the bag, not a request to read its card.
---@realm client
---@param origin table Origin descriptor for the clicked node (kind, slot, instanceID, class).
function PANEL:OnCharacterCellClicked(origin)
    if ( !istable(origin) ) then return end
    if ( marauth.inventory:IsDragModifierHeld() ) then return end

    local panel = self:OpenInventoryTab()
    if ( !IsValid(panel) or !isfunction(panel.SelectOrigin) ) then return end

    panel:SelectOrigin(origin)
end

function PANEL:OnKeyCodePressed(key)
    if ( key == KEY_BACKSPACE and IsValid(self.activeTab)
        and isfunction(self.activeTab.ReturnToContainer) and self.activeTab:ReturnToContainer() ) then
        return
    end

    if ( isSpawnMenuKey(key) or key == KEY_ESCAPE ) then
        self:Close()
    end
end

function PANEL:Paint(width, height)
    marauth.render.DrawBlur(0, 0, width, height)
    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_WHITE_70, marauth.ui.backdrops.background)
    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_WHITE_10, marauth.ui.backdrops.backgroundDetailed)
end

vgui.Register("marauth.tab", PANEL, "EditablePanel")

if ( IsValid(marauth.ui.tab) ) then
    marauth.ui.tab:Remove()

    timer.Simple(0.1, function()
        vgui.Create("marauth.tab")
    end)
end

concommand.Add("marauth_ui_tab", function()
    if ( IsValid(marauth.ui.tab) ) then
        marauth.ui.tab:Remove()
        return
    end

    vgui.Create("marauth.tab")
end)
