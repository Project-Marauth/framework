--- Admin panel pieces built on the shared menu kit: the state header each section opens with, the list row that carries a Steam avatar and a line that keeps itself current, the record header a detail pane opens with, the three-state privilege row, and `marauth.admin.listview`, the searchable list and detail layout the Access, Bans, Usergroups and Anti-Cheat sections share. Everything here draws in kit fonts and moves through `marauth.kit.Hover` and `marauth.kit.Damp`, so a section reads as one more page of the menu rather than a tool of its own.
---@realm client

local kit = marauth.kit

--- A group holds no verdict of its own on a privilege and resolves it through its parent.
MARAUTH_TRISTATE_INHERIT = 0

--- A group explicitly grants a privilege.
MARAUTH_TRISTATE_ALLOW = 1

--- A group explicitly refuses a privilege, overriding whatever its parent grants.
MARAUTH_TRISTATE_DENY = 2

--- Seconds a changed state word takes to rise into place.
local STATUS_CHANGE_TIME = 0.45

--- Seconds a pulsing status pip takes for one ring.
local STATUS_PULSE_TIME = 2.2

--- Seconds a privilege row keeps showing the verdict it asked for while the server answers.
local PRIVILEGE_PENDING_TIME = 3

--- Copies a list of chips with their names and descriptions resolved in the active language, for `kit.ChoiceRow`, which draws them as given.
---@realm client
---@param entries table Array of { id, name, color?, description? }.
---@return table shown
function marauth.admin:TranslateChoices(entries)
    local shown = {}

    for i = 1, #entries do
        shown[i] = {
            id = entries[i].id,
            name = marauth.language:Translate(entries[i].name),
            color = entries[i].color,
            description = marauth.language:Translate(entries[i].description),
        }
    end

    return shown
end

---@class marauth.admin.status : Panel
--- Section state header: a status pip and a letterspaced state word in the state's colour, a wrapped line saying what that state means, and a quieter readout beneath. The colour eases between states and a changed state word rises into place with a ring off the pip, so a sync that flips the state is noticed rather than missed.
local STATUS = {}

function STATUS:Init()
    self:SetTall(ScreenScale(20))

    self.accent = MARAUTH_COLOR_WHITE
    self.shownR, self.shownG, self.shownB = 255, 255, 255
    self.metaColor = MARAUTH_COLOR_WHITE_40
    self.lines = {}
    self.changeTime = -STATUS_CHANGE_TIME
    self.bPulse = false
end

--- Binds the state word, its colour, the explanation and the readout. Only the explanation and the readout's presence change the header's height.
---@realm client
---@param title string State word, letterspaced here.
---@param accent? Color Defaults to white.
---@param body? string What the state means, wrapped to the width.
---@param meta? string Readout line, drawn as given.
---@param metaColor? Color Defaults to a faint white.
function STATUS:SetInfo(title, accent, body, meta, metaColor)
    local spaced = kit.Spaced(title)
    if ( isstring(self.spacedTitle) and self.spacedTitle != spaced ) then
        self.changeTime = RealTime()
    end

    self.spacedTitle = spaced
    self.accent = IsColor(accent) and accent or MARAUTH_COLOR_WHITE
    self.metaColor = IsColor(metaColor) and metaColor or MARAUTH_COLOR_WHITE_40

    local newBody = isstring(body) and body != "" and body or nil
    local newMeta = isstring(meta) and meta != "" and meta or nil

    if ( newBody != self.body or ( newMeta != nil ) != ( self.meta != nil ) ) then
        self.layoutWide = nil
        self:InvalidateLayout()
    end

    self.body = newBody
    self.meta = newMeta
end

--- Sets whether the pip rings continuously, for a state that is still settling such as a list that has not loaded.
---@realm client
---@param bPulse boolean
function STATUS:SetPulse(bPulse)
    self.bPulse = bPulse == true
end

function STATUS:PerformLayout(width)
    local bMeta = self.meta != nil
    if ( self.layoutWide == width and self.layoutMeta == bMeta ) then return end

    self.layoutWide = width
    self.layoutMeta = bMeta
    self.lines = self.body and kit.WrapText(self.body, "marauth.kit.body", width) or {}

    local _, bodyTall = kit.TextSize("A", "marauth.kit.body")
    local _, smallTall = kit.TextSize("A", "marauth.kit.small")
    local tall = ScreenScale(10) + #self.lines * bodyTall

    if ( bMeta ) then
        tall = tall + ScreenScale(1.5) + smallTall
    end

    self.bodyTall = bodyTall
    self:SetTall(math.ceil(tall + ScreenScale(1)))
end

function STATUS:Think()
    kit.ApplyReveal(self)

    self.shownR = kit.Damp(self.shownR, self.accent.r, MARAUTH_KIT_DAMP_SMOOTH)
    self.shownG = kit.Damp(self.shownG, self.accent.g, MARAUTH_KIT_DAMP_SMOOTH)
    self.shownB = kit.Damp(self.shownB, self.accent.b, MARAUTH_KIT_DAMP_SMOOTH)
end

--- The pip's outward ring for this frame: a one-off ring after a state change, otherwise a slow repeating one while pulsing.
---@realm client
---@return number frac Ring progress in [0, 1], or -1 for no ring.
function STATUS:GetRingFrac()
    local since = RealTime() - self.changeTime
    if ( since < STATUS_CHANGE_TIME * 2 ) then
        return since / ( STATUS_CHANGE_TIME * 2 )
    end

    if ( !self.bPulse ) then return -1 end

    return ( RealTime() % STATUS_PULSE_TIME ) / STATUS_PULSE_TIME
end

function STATUS:Paint(width, height)
    if ( !isstring(self.spacedTitle) ) then return end

    local color = Color(self.shownR, self.shownG, self.shownB)
    local change = kit.Ease(( RealTime() - self.changeTime ) / STATUS_CHANGE_TIME)
    local lift = ( 1 - kit.Reveal(self) ) * ScreenScale(3)
    local titleY = math.floor(ScreenScale(4.5) + lift + ( 1 - change ) * ScreenScale(2))
    local pip = ScreenScale(2.5)
    local pipX = pip / 2

    marauth.render.DrawCircle(pipX, titleY, pip, color)

    local ring = self:GetRingFrac()
    if ( ring >= 0 ) then
        marauth.render.DrawCircleOutlined(pipX, titleY, pip + ScreenScale(5) * kit.Ease(ring), ColorAlpha(color, 140 * ( 1 - ring )), 1)
    end

    draw.SimpleText(self.spacedTitle, "marauth.kit.section", pip + ScreenScale(3.5), titleY, ColorAlpha(color, 255 * math.max(change, 0.15)), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    local y = ScreenScale(10) + lift

    for i = 1, #self.lines do
        draw.SimpleText(self.lines[i], "marauth.kit.body", 0, y, MARAUTH_COLOR_WHITE_60, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        y = y + ( self.bodyTall or 0 )
    end

    if ( !self.meta ) then return end

    draw.SimpleText(kit.Ellipsize(self.meta, "marauth.kit.small", width), "marauth.kit.small", 0, y + ScreenScale(1.5), self.metaColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
end

vgui.Register("marauth.admin.status", STATUS, "Panel")

---@class marauth.admin.identity : Panel
--- Detail-pane header for one record: an optional Steam avatar, the record's name in the kit's title face, a quiet second line, and an optional status tag on the right.
local IDENTITY = {}

function IDENTITY:Init()
    self:SetTall(ScreenScale(20))
    self:SetMouseInputEnabled(false)
end

--- Binds the name, the second line and, when it is a real account, the avatar.
---@realm client
---@param title string
---@param subtitle? string
---@param steamID64? string Draws that account's avatar when valid.
function IDENTITY:SetInfo(title, subtitle, steamID64)
    self.title = tostring(title or "")
    self.subtitle = isstring(subtitle) and subtitle != "" and subtitle or nil

    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    if ( !IsValid(self.avatar) ) then
        self.avatar = self:Add("AvatarImage")
        self.avatar:SetMouseInputEnabled(false)
    end

    self.avatar:SetSteamID(steamID64, 184)
    self:InvalidateLayout()
end

--- Replaces the name, for one that arrives after the header is on screen.
---@realm client
---@param title string
function IDENTITY:SetTitle(title)
    self.title = tostring(title or "")
end

--- Sets or replaces the status tag on the right.
---@realm client
---@param text string
---@param accent? Color
function IDENTITY:SetTag(text, accent)
    if ( !IsValid(self.tag) ) then
        self.tag = self:Add("marauth.kit.tag")
    end

    self.tag:SetTag(text, accent)
    self:InvalidateLayout()
end

function IDENTITY:PerformLayout(width, height)
    if ( IsValid(self.avatar) ) then
        local size = height - ScreenScale(2)
        self.avatar:SetSize(size, size)
        self.avatar:SetPos(0, math.floor(( height - size ) / 2))
    end

    if ( IsValid(self.tag) ) then
        self.tag:SetPos(width - self.tag:GetWide(), math.floor(height * 0.38 - self.tag:GetTall() / 2))
    end
end

function IDENTITY:Think()
    kit.ApplyReveal(self)
end

function IDENTITY:Paint(width, height)
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local x = IsValid(self.avatar) and ( self.avatar:GetWide() + ScreenScale(4) ) or 0
    local right = IsValid(self.tag) and ( width - self.tag:GetWide() - ScreenScale(3) ) or width
    local bSub = self.subtitle != nil

    draw.SimpleText(kit.Ellipsize(self.title or "", "marauth.kit.title", right - x), "marauth.kit.title", x, height * ( bSub and 0.38 or 0.5 ) + slide, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( !bSub ) then return end

    draw.SimpleText(kit.Ellipsize(self.subtitle, "marauth.kit.small", width - x), "marauth.kit.small", x, height * 0.74 + slide, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

vgui.Register("marauth.admin.identity", IDENTITY, "Panel")

local RowBase = baseclass.Get("marauth.kit.row")

---@class marauth.admin.record : marauth.kit.row
--- A kit list row that can also lead with a Steam avatar, end with a status tag, and refresh its own lines once a second, for a deadline that counts down while the list is open.
local RECORD = {}

function RECORD:Init()
    self.nextTick = 0
end

--- Leads the row with an account's Steam avatar. Loaded from the id rather than from a player, because most rows belong to accounts that are not connected.
---@realm client
---@param steamID64? string Ignored unless it is a valid SteamID64.
function RECORD:SetAvatar(steamID64)
    if ( !marauth.util:IsSteamID64(steamID64) ) then return end

    if ( !IsValid(self.avatar) ) then
        self.avatar = vgui.Create("AvatarImage", self)
        self.avatar:SetMouseInputEnabled(false)
        self.avatar:SetSize(0, 0)
    end

    self.avatar:SetSteamID(steamID64, 64)
    self:InvalidateLayout()
end

--- Sets or replaces the status tag at the row's right end.
---@realm client
---@param text string
---@param accent? Color
function RECORD:SetTag(text, accent)
    if ( !IsValid(self.tag) ) then
        self.tag = self:AddTrailing(vgui.Create("marauth.kit.tag"))
    end

    self.tag:SetTag(text, accent)
    self:InvalidateLayout()
end

--- Sets a function run with the row now and then once a second, to rewrite lines that age while they are on screen.
---@realm client
---@param ticker fun(row: Panel)
function RECORD:SetTicker(ticker)
    self.ticker = ticker
    self.nextTick = RealTime() + 1

    ticker(self)
end

--- Replaces only the second line, keeping the first and its tint.
---@realm client
---@param secondary? string
function RECORD:SetSecondary(secondary)
    self:SetInfo(self.primary, secondary, self.accent)
end

--- Replaces only the first line, keeping the second and the tint.
---@realm client
---@param primary string
function RECORD:SetPrimary(primary)
    self:SetInfo(primary, self.secondary, self.accent)
end

function RECORD:PerformLayout(width, height)
    RowBase.PerformLayout(self, width, height)

    if ( !IsValid(self.avatar) ) then return end

    local inset = ScreenScale(2)
    local others = self.trailingWide - inset - self.avatar:GetWide()
    self.trailingWide = others > 0 and ( others + inset ) or 0

    local size = math.floor(height * 0.62)
    self.avatar:SetSize(size, size)
    self.avatar:SetPos(ScreenScale(3), math.floor(( height - size ) / 2))
    self:SetInset(ScreenScale(6) + size)
end

function RECORD:Think()
    RowBase.Think(self)

    if ( !isfunction(self.ticker) or RealTime() < self.nextTick ) then return end

    self.nextTick = RealTime() + 1
    self.ticker(self)
end

vgui.Register("marauth.admin.record", RECORD, "marauth.kit.row")

---@class marauth.admin.privilege : marauth.button.base
--- Three-state privilege row: inherit, allow, deny. A boolean toggle cannot express this model, because a group holding no opinion on a privilege is different from one that explicitly denies it: only the explicit deny overrides what the parent granted. The verdict sits in a segmented strip on the right with a marker that glides between segments; clicking a segment picks it, clicking the rest of the row cycles inherit, allow, deny. The inherit segment says what the group would resolve to with no verdict of its own.
local PRIVILEGE = {}

function PRIVILEGE:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(15))

    self.state = MARAUTH_TRISTATE_INHERIT
    self.bInherited = false
    self.bReadOnly = false
    self.pendingUntil = 0
    self.pressTime = 0
    self.segments = {}
    self.markerX = 0
    self.markerWide = 0
    self.bMarkerPlaced = false
    self.markerR, self.markerG, self.markerB = 255, 255, 255

    self.labels = {
        [MARAUTH_TRISTATE_ALLOW] = kit.Spaced(marauth.language:Get("admin.panel.privilege.allow")),
        [MARAUTH_TRISTATE_DENY] = kit.Spaced(marauth.language:Get("admin.panel.privilege.deny")),
    }
    self.inheritOn = kit.Spaced(marauth.language:Get("admin.panel.privilege.inherit.on"))
    self.inheritOff = kit.Spaced(marauth.language:Get("admin.panel.privilege.inherit.off"))
end

--- Binds the row to a privilege.
---@realm client
---@param label string Display name.
---@param sublabel? string Second line, typically the privilege id and its minimum tier.
function PRIVILEGE:SetInfo(label, sublabel)
    self.label = tostring(label or "")
    self.sublabel = isstring(sublabel) and sublabel != "" and sublabel or nil
end

--- Sets the group's verdict and what it would resolve to with no verdict of its own, clearing any verdict still waiting on the server.
---@realm client
---@param state number One of the `MARAUTH_TRISTATE_*` constants.
---@param bInherited boolean Whether the inheritance chain grants this privilege.
function PRIVILEGE:SetState(state, bInherited)
    self.state = tonumber(state) or MARAUTH_TRISTATE_INHERIT
    self.bInherited = bInherited == true
    self.pendingUntil = 0
    self.labels[MARAUTH_TRISTATE_INHERIT] = self.bInherited and self.inheritOn or self.inheritOff
    self:InvalidateLayout()
end

--- Shows a verdict that was sent but not yet confirmed, until a time, so a row rebuilt from an older sync still shows the latest click.
---@realm client
---@param state number One of the `MARAUTH_TRISTATE_*` constants.
---@param untilTime number `RealTime()` at which the row falls back to its confirmed verdict.
function PRIVILEGE:SetPending(state, untilTime)
    self.pendingState = state
    self.pendingUntil = untilTime
    self.bMarkerPlaced = false
end

--- Sets the callback fired with the chosen state on click.
---@realm client
---@param callback fun(state: number)
function PRIVILEGE:SetCallback(callback)
    self.callback = callback
end

--- Makes the row display-only: no hover, no sounds, no clicks.
---@realm client
---@param bReadOnly boolean
function PRIVILEGE:SetReadOnly(bReadOnly)
    self.bReadOnly = bReadOnly == true
    self:SetCursor(self.bReadOnly and "arrow" or "hand")
end

--- The verdict the row currently shows: one it asked the server for in the last few seconds, else the one it was given.
---@realm client
---@return number state
function PRIVILEGE:GetShownState()
    if ( self.pendingState and RealTime() < self.pendingUntil ) then
        return self.pendingState
    end

    return self.state
end

--- The segment under a local x position, if any.
---@realm client
---@param x number
---@return number|nil state
function PRIVILEGE:GetSegmentAt(x)
    for state, segment in pairs(self.segments) do
        if ( x >= segment.x and x < segment.x + segment.wide ) then
            return state
        end
    end
end

function PRIVILEGE:PerformLayout(width, height)
    local pad = ScreenScale(6)
    local x = width - ScreenScale(1)
    local order = { MARAUTH_TRISTATE_DENY, MARAUTH_TRISTATE_ALLOW, MARAUTH_TRISTATE_INHERIT }

    for i = 1, #order do
        local state = order[i]
        local wide = kit.TextSize(self.labels[state] or "", "marauth.kit.meta") + pad

        x = x - wide
        self.segments[state] = { x = x, wide = wide }
    end

    self.segmentsLeft = x
end

function PRIVILEGE:OnCursorEntered()
    if ( self.bReadOnly ) then return end

    self:PlayInterfaceSound(self:GetHoverSound(), 1)
end

function PRIVILEGE:OnCursorExited()
end

function PRIVILEGE:OnMousePressed(code)
    if ( self.bReadOnly or code != MOUSE_LEFT or !isfunction(self.callback) ) then return end

    local shown = self:GetShownState()
    local picked = self:GetSegmentAt(self:CursorPos())
    local nextState = picked or ( ( shown + 1 ) % 3 )
    if ( nextState == shown ) then return end

    self:PlayInterfaceSound(self:GetClickSound(), 1)
    self.pressTime = RealTime()
    self.pendingState = nextState
    self.pendingUntil = RealTime() + ( MARAUTH_USERGROUP_PENDING_TIME or PRIVILEGE_PENDING_TIME )
    self.callback(nextState)
end

--- The marker colour for a verdict: green for allow, red for deny, white for inherit.
---@realm client
---@param state number
---@return Color
local function verdictColor(state)
    if ( state == MARAUTH_TRISTATE_ALLOW ) then return MARAUTH_COLOR_SUCCESS end
    if ( state == MARAUTH_TRISTATE_DENY ) then return MARAUTH_COLOR_ERROR end

    return MARAUTH_COLOR_WHITE
end

function PRIVILEGE:Think()
    kit.ApplyReveal(self)

    local shown = self:GetShownState()
    local segment = self.segments[shown]
    if ( !segment ) then return end

    local accent = verdictColor(shown)

    if ( !self.bMarkerPlaced ) then
        self.markerX, self.markerWide = segment.x, segment.wide
        self.markerR, self.markerG, self.markerB = accent.r, accent.g, accent.b
        self.bMarkerPlaced = true
        return
    end

    self.markerX = kit.Damp(self.markerX, segment.x)
    self.markerWide = kit.Damp(self.markerWide, segment.wide)
    self.markerR = kit.Damp(self.markerR, accent.r)
    self.markerG = kit.Damp(self.markerG, accent.g)
    self.markerB = kit.Damp(self.markerB, accent.b)
end

function PRIVILEGE:Paint(width, height)
    local bHovered = !self.bReadOnly and self:IsHovered()
    local frac = kit.Hover(self, bHovered)
    local shown = self:GetShownState()
    local bPending = self.pendingState != nil and RealTime() < self.pendingUntil

    kit.Wash(width, height, frac, 8)
    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    local press = ( RealTime() - self.pressTime ) / 0.3
    if ( press < 1 ) then
        marauth.render.Draw(0, 0, 0, width, height, ColorAlpha(MARAUTH_COLOR_WHITE, 18 * ( 1 - kit.Ease(press) )))
    end

    local boxTall = ScreenScale(8)
    local boxY = math.floor(( height - boxTall ) / 2)
    local marker = Color(self.markerR, self.markerG, self.markerB)
    local bInheritShown = shown == MARAUTH_TRISTATE_INHERIT

    if ( self.bMarkerPlaced ) then
        local fill = bInheritShown and 16 or 215
        if ( bPending ) then
            fill = fill * ( 0.55 + 0.45 * math.abs(math.sin(RealTime() * 5)) )
        end

        marauth.render.Draw(0, math.floor(self.markerX), boxY, math.floor(self.markerWide), boxTall, ColorAlpha(marker, fill))
        marauth.render.DrawOutlined(0, math.floor(self.markerX), boxY, math.floor(self.markerWide), boxTall, ColorAlpha(marker, bInheritShown and 70 or 230), 1)
    end

    local hoveredSegment = bHovered and self:GetSegmentAt(self:CursorPos()) or nil

    for state, segment in pairs(self.segments) do
        local color = MARAUTH_COLOR_WHITE_30

        if ( state == shown ) then
            color = bInheritShown and ( self.bInherited and MARAUTH_COLOR_WHITE_80 or MARAUTH_COLOR_WHITE_50 ) or MARAUTH_COLOR_BLACK
        elseif ( state == hoveredSegment ) then
            color = ColorAlpha(verdictColor(state), 220)
        end

        draw.SimpleText(self.labels[state] or "", "marauth.kit.meta", segment.x + segment.wide / 2, height / 2, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end

    if ( !isstring(self.label) ) then return end

    local x = ScreenScale(3)
    local maxWide = ( self.segmentsLeft or width ) - x - ScreenScale(4)
    local slide = ( 1 - kit.Reveal(self) ) * ScreenScale(2)
    local labelColor = ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 215, 255))

    if ( !self.sublabel ) then
        draw.SimpleText(kit.Ellipsize(self.label, "marauth.kit.body", maxWide), "marauth.kit.body", x, height / 2 + slide, labelColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        return
    end

    draw.SimpleText(kit.Ellipsize(self.label, "marauth.kit.body", maxWide), "marauth.kit.body", x, height * 0.36 + slide, labelColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    draw.SimpleText(kit.Ellipsize(self.sublabel, "marauth.kit.small", maxWide), "marauth.kit.small", x, height * 0.7 + slide, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function PRIVILEGE:PaintOver()
end

vgui.Register("marauth.admin.privilege", PRIVILEGE, "marauth.button.base")

---@class marauth.admin.privilegeCategory : marauth.button.base
--- A category heading inside the privilege grid: a fold marker and the letterspaced name on the left, how many of its privileges the group holds and how many it decides itself, and, when the group is editable, Allow / Deny / Inherit links that apply to every privilege the heading currently covers. Clicking the left part folds the category.
local CATEGORY = {}

function CATEGORY:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetTall(ScreenScale(12))

    self.bFolded = false
    self.bEditable = false
    self.links = {}
    self.linkOrder = { MARAUTH_TRISTATE_ALLOW, MARAUTH_TRISTATE_DENY, MARAUTH_TRISTATE_INHERIT }
    self.linkLabels = {
        [MARAUTH_TRISTATE_ALLOW] = kit.Spaced(marauth.language:Get("admin.panel.category.all.allow")),
        [MARAUTH_TRISTATE_DENY] = kit.Spaced(marauth.language:Get("admin.panel.category.all.deny")),
        [MARAUTH_TRISTATE_INHERIT] = kit.Spaced(marauth.language:Get("admin.panel.category.all.inherit")),
    }
end

--- Binds the heading.
---@realm client
---@param title string Category name, letterspaced here.
---@param counts? string Quiet readout after the name.
function CATEGORY:SetInfo(title, counts)
    self.title = kit.Spaced(title or "")
    self.counts = isstring(counts) and counts or nil
end

--- Sets whether the category is folded, for the marker.
---@realm client
---@param bFolded boolean
function CATEGORY:SetFolded(bFolded)
    self.bFolded = bFolded == true
end

--- Shows the bulk links. Without them the heading only folds.
---@realm client
---@param bEditable boolean
function CATEGORY:SetEditable(bEditable)
    self.bEditable = bEditable == true
    self:InvalidateLayout()
end

--- Sets what happens on a fold click and on a bulk link.
---@realm client
---@param onToggle fun()
---@param onBulk? fun(state: number)
function CATEGORY:SetCallbacks(onToggle, onBulk)
    self.onToggle = onToggle
    self.onBulk = onBulk
end

function CATEGORY:PerformLayout(width, height)
    self.links = {}
    if ( !self.bEditable ) then return end

    local x = width
    local pad = ScreenScale(5)

    for i = #self.linkOrder, 1, -1 do
        local state = self.linkOrder[i]
        local wide = kit.TextSize(self.linkLabels[state], "marauth.kit.meta") + pad

        x = x - wide
        self.links[state] = { x = x, wide = wide }
    end

    self.linksLeft = x
end

--- The bulk link under a local x position, if any.
---@realm client
---@param x number
---@return number|nil state
function CATEGORY:GetLinkAt(x)
    for state, link in pairs(self.links) do
        if ( x >= link.x and x < link.x + link.wide ) then return state end
    end
end

function CATEGORY:OnMousePressed(code)
    if ( code != MOUSE_LEFT ) then return end

    local state = self:GetLinkAt(self:CursorPos())

    if ( state != nil ) then
        if ( isfunction(self.onBulk) ) then
            self:PlayInterfaceSound(self:GetClickSound(), 1)
            self.onBulk(state)
        end

        return
    end

    if ( isfunction(self.onToggle) ) then
        self:PlayInterfaceSound(self:GetClickSound(), 1)
        self.onToggle()
    end
end

function CATEGORY:OnCursorEntered()
    self:PlayInterfaceSound(self:GetHoverSound(), 1)
end

function CATEGORY:Think()
    kit.ApplyReveal(self)
end

function CATEGORY:Paint(width, height)
    local bHovered = self:IsHovered()
    local frac = kit.Hover(self, bHovered)
    local hoveredLink = bHovered and self:GetLinkAt(self:CursorPos()) or nil

    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)

    local markerX = ScreenScale(1)
    local markerColor = ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(frac, 110, 220))
    draw.SimpleText(self.bFolded and "+" or "-", "marauth.kit.meta", markerX + ScreenScale(1.5), height / 2, markerColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

    local x = ScreenScale(6)
    local titleColor = ColorAlpha(MARAUTH_COLOR_WHITE, Lerp(( hoveredLink == nil ) and frac or 0, 150, 235))
    draw.SimpleText(self.title or "", "marauth.kit.meta", x, height / 2, titleColor, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( self.counts ) then
        local titleWide = kit.TextSize(self.title or "", "marauth.kit.meta")
        local maxWide = ( self.linksLeft or width ) - x - titleWide - ScreenScale(8)

        draw.SimpleText(kit.Ellipsize(self.counts, "marauth.kit.small", maxWide), "marauth.kit.small", x + titleWide + ScreenScale(4), height / 2, MARAUTH_COLOR_WHITE_30, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    for state, link in pairs(self.links) do
        local color = MARAUTH_COLOR_WHITE_30

        if ( state == hoveredLink ) then
            color = state == MARAUTH_TRISTATE_ALLOW and MARAUTH_COLOR_SUCCESS or ( state == MARAUTH_TRISTATE_DENY and MARAUTH_COLOR_ERROR or MARAUTH_COLOR_WHITE )
        end

        draw.SimpleText(self.linkLabels[state], "marauth.kit.meta", link.x + link.wide / 2, height / 2, color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

vgui.Register("marauth.admin.privilegeCategory", CATEGORY, "marauth.button.base")

---@class marauth.admin.listview : EditablePanel
--- The layout the list sections share: a state header and a wrapping row of section actions across the top, then a `marauth.kit.split` whose list holds a search field, filter chips and one row per record, and whose detail shows the record that was picked. Subclasses fill it by overriding `GetEntries`, `GetEntryKey`, `PassesFilter`, `MatchesSearch`, `BuildRow`, `BuildDetail`, `GetEmptyText`, `RefreshStatus` and `GetCount`, then calling `SetupSearch`, `SetupFilters`, `FinishHeader` and `Populate(true)` from their own `Init`. A filter or search change rebuilds the rows with the reveal cascade; a data refresh rebuilds them in place, keeps the scroll offset and the open record, and does not replay the cascade.
local VIEW = {}

function VIEW:Init()
    self.rows = {}
    self.hooks = {}
    self.filter = "all"
    self.search = ""
    self.listBase = 0

    self.status = self:Add("marauth.admin.status")
    self.status:Dock(TOP)
    self.status:DockMargin(0, ScreenScale(1), 0, 0)
    kit.Stamp(self, self.status)

    self.actions = kit.Actions(self)
    self.actions:DockMargin(0, ScreenScale(4), 0, 0)

    self.divider = self:Add("Panel")
    self.divider:Dock(TOP)
    self.divider:SetTall(ScreenScale(9))
    self.divider:SetMouseInputEnabled(false)
    self.divider.Think = kit.ApplyReveal
    self.divider.Paint = self.PaintDivider
    kit.Stamp(self, self.divider)

    self.split = self:Add("marauth.kit.split")
    self.split:Dock(FILL)
    self.split:SetListWidth(0.5, 130, 210)

    self.split.OnDetailClosed = function()
        self:OnDetailClosed()
    end

    self.list = self.split:GetList()
end

--- Paints the rule between the header and the split.
---@realm client
---@param panel Panel
---@param width number
---@param height number
function VIEW.PaintDivider(panel, width, height)
    kit.Rule(0, math.floor(height / 2), width, MARAUTH_COLOR_WHITE_10)
end

--- Adds an action to the header's action row.
---@realm client
---@param text string
---@param callback fun(button: Panel)
---@param opts? table Options for `marauth.kit.Action`.
---@return Panel button
function VIEW:AddAction(text, callback, opts)
    return kit.Action(self.actions, text, callback, opts)
end

--- Docks the search field at the top of the list.
---@realm client
---@param placeholder string
---@param tipBody? string What the search matches against.
---@return Panel entry
function VIEW:SetupSearch(placeholder, tipBody)
    self.searchEntry = kit.Search(self.list, placeholder, function(text)
        self:SetSearch(text)
    end)

    if ( isstring(tipBody) ) then
        kit.Tip(self.searchEntry, marauth.language:Get("admin.panel.search.label"), tipBody)
    end

    return self.searchEntry
end

--- Docks the filter chips under the search field.
---@realm client
---@param filters table Array of { id, name, color?, description? }.
---@return Panel row
function VIEW:SetupFilters(filters)
    self.filterRow = kit.ChoiceRow(self.list, marauth.admin:TranslateChoices(filters), {
        getSelected = function()
            return self.filter
        end,
        setSelected = function(id)
            self:SetFilter(id)
        end,
    })

    return self.filterRow
end

--- Hides an action row that ended up empty and marks where the list's own controls end, so rebuilt rows cascade from just below them. Call once the header and list controls are built.
---@realm client
function VIEW:FinishHeader()
    self.actions:SetVisible(#self.actions:GetChildren() > 0)
    self.listBase = self.list.kitRevealCount or 0
end

--- Applies a search term and rebuilds the rows.
---@realm client
---@param text string
function VIEW:SetSearch(text)
    self.search = string.lower(text or "")
    self:Populate(true)
end

--- Applies a filter and rebuilds the rows.
---@realm client
---@param id string
function VIEW:SetFilter(id)
    if ( self.filter == id ) then return end

    self.filter = id
    self:Populate(true)
end

--- Listens for a hook that means the listed data changed; the listener removes itself once the panel is gone.
---@realm client
---@param event string Hook name.
function VIEW:ListenFor(event)
    local id = "marauth.admin.listview." .. tostring(self)
    self.hooks[event] = id

    hook.Add(event, id, function(...)
        if ( !IsValid(self) ) then
            hook.Remove(event, id)
            return
        end

        self:OnListenedEvent(event, ...)
    end)
end

--- Called when a hook registered with `ListenFor` fires. Refreshes in place by default.
---@realm client
---@param event string
function VIEW:OnListenedEvent(event)
    self:Populate(false)
end

function VIEW:OnRemove()
    for event, id in pairs(self.hooks) do
        hook.Remove(event, id)
    end
end

--- The records to list. Override it.
---@realm client
---@return table entries
function VIEW:GetEntries()
    return {}
end

--- A stable key for a record, used to keep it selected across refreshes. Override it.
---@realm client
---@param entry table
---@return string key
function VIEW:GetEntryKey(entry)
    return tostring(entry)
end

--- Whether a record passes the active filter. Override it.
---@realm client
---@param entry table
---@return boolean
function VIEW:PassesFilter(entry)
    return true
end

--- Whether a record matches the search term. Override it.
---@realm client
---@param entry table
---@return boolean
function VIEW:MatchesSearch(entry)
    return true
end

--- Builds one record's row with `AddRow` and returns it. Override it.
---@realm client
---@param entry table
---@return Panel|nil row
function VIEW:BuildRow(entry)
end

--- Fills the detail page for one record. Override it.
---@realm client
---@param page Panel A `marauth.kit.page`.
---@param entry table
function VIEW:BuildDetail(page, entry)
end

--- The empty state's title and line for the current filter and search. Override it.
---@realm client
---@return string title
---@return string|nil body
function VIEW:GetEmptyText()
    return marauth.language:Get("admin.panel.empty.nothing"), nil
end

--- Rewrites the state header and any actions whose label follows the state. Override it.
---@realm client
function VIEW:RefreshStatus()
end

--- The count shown beside the section's label in the sub-tab strip, or nil for none. Override it.
---@realm client
---@return number|nil count
function VIEW:GetCount()
end

--- Docks a list row in the kit's visual language, with the avatar and tag options the admin rows need.
---@realm client
---@param primary string
---@param secondary? string
---@param opts? table { accent?: Color, meta?: string, steamID64?: string, tag?: string, tagAccent?: Color, tip?: string, tipBody?: string }
---@return Panel row A `marauth.admin.record`.
function VIEW:AddRow(primary, secondary, opts)
    opts = opts or {}

    local row = self.list:Add("marauth.admin.record")
    row:Dock(TOP)
    row:SetInfo(primary, secondary, opts.accent)
    row:SetMeta(opts.meta)
    row:SetAvatar(opts.steamID64)

    if ( isstring(opts.tag) ) then
        row:SetTag(opts.tag, opts.tagAccent)
    end

    if ( isstring(opts.tip) ) then
        kit.Tip(row, opts.tip, opts.tipBody)
    end

    kit.Stamp(self.list, row)

    return row
end

--- Finds a listed record by key.
---@realm client
---@param key string
---@return table|nil entry
function VIEW:FindEntry(key)
    if ( key == nil ) then return nil end

    local entries = self:GetEntries()
    for i = 1, #entries do
        if ( self:GetEntryKey(entries[i]) == key ) then
            return entries[i]
        end
    end
end

--- Marks a panel as already revealed, so an in-place refresh does not fade it in again.
---@realm client
---@param panel Panel
function VIEW.Settle(panel)
    if ( !IsValid(panel) ) then return end

    panel.fRevealStart = nil
    panel.bKitRevealed = true
    panel:SetAlpha(255)
end

--- Removes every row the last `Populate` added, leaving the search field and the chips.
---@realm client
function VIEW:ClearRows()
    for i = 1, #self.rows do
        if ( IsValid(self.rows[i]) ) then
            self.rows[i]:Remove()
        end
    end

    self.rows = {}
end

--- Rebuilds the rows against the active filter and search term, then the state header, the open record and the strip's count.
---@realm client
---@param bAnimate? boolean Replay the reveal cascade, for a change the player asked for.
function VIEW:Populate(bAnimate)
    if ( !IsValid(self.list) ) then return end

    local scroll = self.list:GetScrollY()
    self:ClearRows()
    self.list.kitRevealCount = self.listBase

    local entries = self:GetEntries()

    for i = 1, #entries do
        local entry = entries[i]
        if ( !self:PassesFilter(entry) or !self:MatchesSearch(entry) ) then continue end

        local row = self:BuildRow(entry)
        if ( !IsValid(row) ) then continue end

        row.adminView = self
        row.adminKey = self:GetEntryKey(entry)
        row:SetSelected(row.adminKey == self.selectedKey)
        row:SetClickable(true)
        row.DoClick = self.OnRowClicked

        if ( !bAnimate ) then
            self.Settle(row)
        end

        self.rows[#self.rows + 1] = row
    end

    if ( #self.rows == 0 ) then
        local empty = kit.Empty(self.list, self:GetEmptyText())

        if ( !bAnimate ) then
            self.Settle(empty)
        end

        self.rows[1] = empty
    end

    self:RefreshStatus()
    self:RefreshSelection()
    self:UpdatePageCount()

    self.list:GetCanvas():InvalidateLayout(true)
    self.list:InvalidateLayout(true)
    self.list:HoldScroll(scroll)
end

--- Opens the record behind a clicked row.
---@realm client
---@param row Panel
function VIEW.OnRowClicked(row)
    local view = row.adminView
    if ( !IsValid(view) ) then return end

    view:SelectEntry(row.adminKey)
end

--- Selects a record and shows it in the detail, sliding it in when the split is folded.
---@realm client
---@param key string
function VIEW:SelectEntry(key)
    if ( !self:FindEntry(key) ) then return end

    self.selectedKey = key
    self:MarkSelection()

    self.split:ShowDetail(function(page)
        local entry = self:FindEntry(key)
        if ( !entry ) then return end

        self:BuildDetail(page, entry)
    end)
end

--- Moves the selected marker to the row of the selected record.
---@realm client
function VIEW:MarkSelection()
    for i = 1, #self.rows do
        local row = self.rows[i]
        if ( IsValid(row) and row.adminKey ) then
            row:SetSelected(row.adminKey == self.selectedKey)
        end
    end
end

--- Rebuilds the open record in place after a refresh, or clears it when the record is gone.
---@realm client
function VIEW:RefreshSelection()
    if ( self.selectedKey == nil ) then return end

    if ( !self:FindEntry(self.selectedKey) ) then
        self.selectedKey = nil
        self.split:ClearDetail()
        return
    end

    self:RefreshDetail()
end

--- Re-runs the open record's build without replaying its reveal.
---@realm client
function VIEW:RefreshDetail()
    self.split:RefreshDetail()

    for _, child in ipairs(self.split:GetDetail():GetCanvas():GetChildren()) do
        self.Settle(child)
    end
end

--- Clears the selection when the folded detail's back link returns to the list.
---@realm client
function VIEW:OnDetailClosed()
    self.selectedKey = nil
    self:MarkSelection()
end

--- Pushes `GetCount` into the sub-tab strip beside this section's label.
---@realm client
function VIEW:UpdatePageCount()
    if ( !IsValid(self.shell) or !isstring(self.shellPageID) ) then return end

    self.shell:SetPageCount(self.shellPageID, self:GetCount())
end

--- Called by the shell once the section is on screen; the strip count can only be set from here on.
---@realm client
---@param shell Panel
function VIEW:OnPageShown(shell)
    self.shell = shell
    self:UpdatePageCount()
end

vgui.Register("marauth.admin.listview", VIEW, "EditablePanel")
