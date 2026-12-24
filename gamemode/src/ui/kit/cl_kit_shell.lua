--- The kit's sub-page navigation. `marauth.kit.nav` is the one sub-tab strip every tab uses: letterspaced labels on a fading rule, with a single indicator that glides to the selected label. `marauth.kit.shell` pairs the strip with a page host that cross-fades and slides between pages, remembers the last page per tab, and builds pages from a list of definitions.
---@realm client

local kit = marauth.kit

---@class marauth.kit.navitem : marauth.button.base
--- One label in the sub-tab strip.
local ITEM = {}

function ITEM:Init()
    self:SetText("")
    self:SetCursor("hand")
    self:SetClickSound(MARAUTH_SOUNDS_UI_ENTER)
end

--- Binds the item to its page id, label and optional count.
---@realm client
---@param id string
---@param title string
---@param count? number|string
function ITEM:SetInfo(id, title, count)
    self.pageID = id
    self.spacedLabel = kit.Spaced(marauth.language:Translate(title))
    self:SetCount(count)
end

--- Sets or clears the small count drawn after the label.
---@realm client
---@param count? number|string
function ITEM:SetCount(count)
    self.countText = ( isnumber(count) or ( isstring(count) and count != "" ) ) and tostring(count) or nil
    self:SizeToLabel()
end

--- Sizes the item to its label and count.
---@realm client
function ITEM:SizeToLabel()
    local wide = kit.TextSize(self.spacedLabel or "", "marauth.kit.nav")

    if ( self.countText ) then
        wide = wide + ScreenScale(2) + kit.TextSize(self.countText, "marauth.kit.meta")
    end

    self.labelWide = wide
    self:SetWide(wide + ScreenScale(9))
end

function ITEM:DoClick()
    local nav = self.nav
    if ( !IsValid(nav) ) then return end

    nav:Choose(self.pageID)
end

function ITEM:Paint(width, height)
    local bActive = self:GetSelected()
    local frac = kit.Hover(self, self:IsHovered())
    local active = kit.Damp(self.activeFrac or 0, bActive and 1 or 0)
    self.activeFrac = active

    local alpha = math.max(Lerp(frac, 110, 200), Lerp(active, 0, 255))
    local x = 0
    local y = height / 2 - ScreenScale(0.5)

    draw.SimpleText(self.spacedLabel or "", "marauth.kit.nav", x, y, ColorAlpha(MARAUTH_COLOR_WHITE, alpha), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

    if ( !self.countText ) then return end

    local labelWide = kit.TextSize(self.spacedLabel or "", "marauth.kit.nav")
    draw.SimpleText(self.countText, "marauth.kit.meta", x + labelWide + ScreenScale(2), y - ScreenScale(1.5), ColorAlpha(MARAUTH_COLOR_WHITE, alpha * 0.5), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
end

function ITEM:PaintOver()
end

vgui.Register("marauth.kit.navitem", ITEM, "marauth.button.base")

---@class marauth.kit.nav : EditablePanel
--- The sub-tab strip. Items flow left to right; when they outgrow the strip, the wheel scrolls it sideways and the selected item is kept in view. A trailing slot on the right holds per-tab tools such as a search field.
local NAV = {}

function NAV:Init()
    self:SetTall(ScreenScale(14))

    self.trailing = self:Add("EditablePanel")
    self.trailing:Dock(RIGHT)
    self.trailing:SetWide(0)

    self.strip = self:Add("EditablePanel")
    self.strip:Dock(FILL)

    self.canvas = self.strip:Add("Panel")

    self.items = {}
    self.offset = 0
    self.offsetTarget = 0
    self.indicatorX = 0
    self.indicatorWide = 0
    self.bIndicatorPlaced = false
end

--- Replaces the strip's items.
---@realm client
---@param pages table Array of { id, title, count? } in display order.
function NAV:SetItems(pages)
    self.canvas:Clear()
    self.items = {}

    for i = 1, #pages do
        local page = pages[i]

        local item = self.canvas:Add("marauth.kit.navitem")
        item.nav = self
        item:SetInfo(page.id, page.title, page.count)
        item:SetSelected(page.id == self.activeID)

        self.items[#self.items + 1] = item
    end

    self.bIndicatorPlaced = false
    self:InvalidateLayout(true)
end

--- Updates one item's count.
---@realm client
---@param id string
---@param count? number|string
function NAV:SetCount(id, count)
    for i = 1, #self.items do
        if ( self.items[i].pageID == id ) then
            self.items[i]:SetCount(count)
        end
    end

    self:InvalidateLayout()
end

--- Marks an item selected without firing `OnChoose`.
---@realm client
---@param id string
function NAV:SetActive(id)
    self.activeID = id

    for i = 1, #self.items do
        self.items[i]:SetSelected(self.items[i].pageID == id)
    end

    self:KeepActiveInView()
end

--- Selects an item and fires `OnChoose`.
---@realm client
---@param id string
function NAV:Choose(id)
    if ( id == self.activeID ) then return end

    self:SetActive(id)
    self:OnChoose(id)
end

--- Called when the player picks an item. Override it.
---@realm client
---@param id string
function NAV:OnChoose(id)
end

--- The right-docked slot for tools that belong to the whole tab.
---@realm client
---@return Panel
function NAV:GetTrailing()
    return self.trailing
end

--- Sizes the trailing slot.
---@realm client
---@param wide number
function NAV:SetTrailingWide(wide)
    self.trailing:SetWide(wide)
    self:InvalidateLayout()
end

--- The item for an id, if present.
---@realm client
---@param id string
---@return Panel|nil
function NAV:GetItem(id)
    for i = 1, #self.items do
        if ( self.items[i].pageID == id ) then return self.items[i] end
    end
end

--- Scrolls the strip so the selected item is fully visible.
---@realm client
function NAV:KeepActiveInView()
    local item = self:GetItem(self.activeID)
    if ( !IsValid(item) ) then return end

    local visible = self.strip:GetWide()
    local x = item:GetX()

    if ( x - self.offsetTarget < 0 ) then
        self.offsetTarget = x
    elseif ( x + item:GetWide() - self.offsetTarget > visible ) then
        self.offsetTarget = x + item:GetWide() - visible
    end
end

function NAV:PerformLayout(width, height)
    local x = 0

    for i = 1, #self.items do
        local item = self.items[i]
        item:SetPos(x, 0)
        item:SetTall(height - 1)
        x = x + item:GetWide()
    end

    self.canvas:SetSize(x, height)
    self.contentWide = x
    self:KeepActiveInView()
end

function NAV:OnMouseWheeled(delta)
    local overflow = ( self.contentWide or 0 ) - self.strip:GetWide()
    if ( overflow <= 0 ) then return false end

    self.offsetTarget = math.Clamp(self.offsetTarget - delta * ScreenScale(20), 0, overflow)

    return true
end

function NAV:Think()
    local overflow = math.max(0, ( self.contentWide or 0 ) - self.strip:GetWide())
    self.offsetTarget = math.Clamp(self.offsetTarget, 0, overflow)
    self.offset = kit.Damp(self.offset, self.offsetTarget, MARAUTH_KIT_DAMP_SMOOTH)
    self.canvas:SetPos(-math.floor(self.offset), 0)

    local item = self:GetItem(self.activeID)
    if ( !IsValid(item) ) then return end

    local targetX = item:GetX()
    local targetWide = item.labelWide or 0

    if ( !self.bIndicatorPlaced ) then
        self.indicatorX = targetX
        self.indicatorWide = targetWide
        self.bIndicatorPlaced = true
        return
    end

    self.indicatorX = kit.Damp(self.indicatorX, targetX, MARAUTH_KIT_DAMP_FAST)
    self.indicatorWide = kit.Damp(self.indicatorWide, targetWide, MARAUTH_KIT_DAMP_FAST)
end

function NAV:Paint(width, height)
    kit.Rule(0, height - 1, width, MARAUTH_COLOR_WHITE_10)
end

function NAV:PaintOver(width, height)
    if ( !self.bIndicatorPlaced ) then return end

    local x = self.indicatorX - self.offset
    marauth.render.Draw(0, math.floor(x), height - 2, math.floor(self.indicatorWide), 2, MARAUTH_COLOR_WHITE)

    local overflow = ( self.contentWide or 0 ) - self.strip:GetWide()
    if ( overflow <= 1 ) then return end

    if ( self.offset > 1 ) then
        draw.SimpleText("\xE2\x80\xB9", "marauth.kit.nav", 0, height / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    if ( self.offset < overflow - 1 ) then
        draw.SimpleText("\xE2\x80\xBA", "marauth.kit.nav", self.strip:GetWide(), height / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
end

vgui.Register("marauth.kit.nav", NAV, "EditablePanel")

---@class marauth.kit.shell : EditablePanel
--- A tab with sub-pages: the strip on top and a page host below, both held to one centred column no wider than `MARAUTH_KIT_COLUMN_WIDTH`. Pages come from definitions; each is built fresh when selected unless it asks to be kept alive. Switching cross-fades the pages and slides them toward the side the new page sits on.
local SHELL = {}

function SHELL:Init()
    self.column = MARAUTH_KIT_COLUMN_WIDTH
    self.gutter = -1

    self.nav = self:Add("marauth.kit.nav")
    self.nav:Dock(TOP)
    self.nav:DockMargin(0, 0, 0, ScreenScale(5))

    self.nav.OnChoose = function(_, id)
        self:SelectPage(id)
    end

    self.host = self:Add("EditablePanel")
    self.host:Dock(FILL)

    self.host.PerformLayout = function(host, width, height)
        for _, child in ipairs(host:GetChildren()) do
            child:SetSize(width, height)
        end
    end

    self.pages = {}
    self.byID = {}
    self.alive = {}
    self.transitions = {}
end

--- Sets the widest the shell's column grows, in `ScreenScale` units; false lets it fill the tab.
---@realm client
---@param units number|false
function SHELL:SetColumn(units)
    self.column = isnumber(units) and units or false
    self.gutter = -1
    self:InvalidateLayout()
end

function SHELL:PerformLayout(width, height)
    local gutter = 0
    if ( self.column ) then
        gutter = math.floor(math.max(0, ( width - ScreenScale(self.column) ) / 2))
    end

    if ( gutter == self.gutter ) then return end

    self.gutter = gutter
    self:DockPadding(gutter, 0, gutter, 0)
end

--- Sets the key the last selected page is remembered under for the session.
---@realm client
---@param key string
function SHELL:SetMemoryKey(key)
    self.memoryKey = key
end

--- Replaces the page definitions. Each is { id, title, panel?, build?, order?, count?, bKeepAlive? }: `panel` is a class name to create, `build(container, shell)` fills a plain container instead. Pages sort by `order`, then id.
---@realm client
---@param pages table
function SHELL:SetPages(pages)
    local sorted = {}
    local seen = {}

    for i = 1, #pages do
        local page = pages[i]
        if ( !istable(page) or !isstring(page.id) or seen[page.id] ) then continue end

        seen[page.id] = true
        sorted[#sorted + 1] = page
    end

    table.sort(sorted, function(a, b)
        local orderA, orderB = a.order or 100, b.order or 100
        if ( orderA == orderB ) then return a.id < b.id end

        return orderA < orderB
    end)

    self.pages = sorted
    self.byID = {}

    for i = 1, #sorted do
        sorted[i].index = i
        self.byID[sorted[i].id] = sorted[i]
    end

    self.nav:SetItems(sorted)
end

--- Opens the shell on a page: the one asked for, else the remembered one, else the first. Shows the empty state when there are no pages.
---@realm client
---@param preferred? string
function SHELL:Open(preferred)
    local id = preferred

    if ( !self.byID[id] and self.memoryKey ) then
        id = marauth.kit.memory[self.memoryKey]
    end

    if ( !self.byID[id] ) then
        id = self.pages[1] and self.pages[1].id
    end

    if ( !id ) then
        self:ShowEmpty(marauth.language:Get("kit.empty.title"), marauth.language:Get("kit.empty.body"))
        return
    end

    self:SelectPage(id, true)
end

--- Switches to a page. Re-selecting the open page does nothing, so a live refresh never tears down a form mid-edit.
---@realm client
---@param id string
---@param bInstant? boolean Skip the transition.
---@return Panel|nil page
function SHELL:SelectPage(id, bInstant)
    local def = self.byID[id]
    if ( !def ) then return end
    if ( self.activeID == id and IsValid(self.activePage) ) then return self.activePage end

    local previous = self.activePage
    local previousDef = self.byID[self.activeID]
    local direction = ( previousDef and previousDef.index > def.index ) and -1 or 1

    if ( IsValid(previous) ) then
        self:Transition(previous, 0, -direction, bInstant)
    end

    local page = self:CreatePage(def)

    self.activeID = id
    self.activePage = page
    self.nav:SetActive(id)

    if ( self.memoryKey ) then
        marauth.kit.memory[self.memoryKey] = id
    end

    self:Transition(page, 1, direction, bInstant or !IsValid(previous))

    if ( isfunction(page.OnPageShown) ) then
        page:OnPageShown(self)
    end

    if ( isfunction(def.OnSelect) ) then
        def.OnSelect(page, self)
    end

    self:OnPageChanged(id, page)

    return page
end

--- Called after the open page changes. Override it.
---@realm client
---@param id string
---@param page Panel
function SHELL:OnPageChanged(id, page)
end

--- Builds a page from its definition, or reuses a kept-alive one.
---@realm client
---@param def table
---@return Panel page
function SHELL:CreatePage(def)
    local kept = self.alive[def.id]
    if ( IsValid(kept) ) then
        kept:SetVisible(true)
        kept:SetMouseInputEnabled(true)
        kept:MoveToFront()
        return kept
    end

    local page

    if ( isstring(def.panel) ) then
        page = self.host:Add(def.panel)
    else
        page = self.host:Add("EditablePanel")

        if ( isfunction(def.build) ) then
            def.build(page, self)
        end
    end

    page.shell = self
    page.shellPageID = def.id
    page:SetSize(self.host:GetWide(), self.host:GetTall())

    if ( def.bKeepAlive ) then
        self.alive[def.id] = page
    end

    return page
end

--- Starts a page easing toward shown or hidden.
---@realm client
---@param page Panel
---@param target number 1 to show, 0 to hide.
---@param direction number 1 when the page enters from the right or leaves to the right, -1 for the left.
---@param bInstant? boolean
function SHELL:Transition(page, target, direction, bInstant)
    page.shellTarget = target
    page.shellDirection = direction
    page.shellFrac = bInstant and target or ( page.shellFrac or ( 1 - target ) )
    page:SetMouseInputEnabled(target == 1)

    self.transitions[page] = true
    self:StepTransition(page)
end

--- Advances one page's transition and finishes it when it lands.
---@realm client
---@param page Panel
function SHELL:StepTransition(page)
    page.shellFrac = kit.Damp(page.shellFrac, page.shellTarget, MARAUTH_KIT_DAMP_SMOOTH + 4)

    local eased = kit.Ease(page.shellFrac)
    local offset = ( 1 - eased ) * ScreenScale(10) * page.shellDirection

    page:SetAlpha(255 * eased)
    page:SetPos(math.floor(offset), 0)

    if ( page.shellFrac != page.shellTarget ) then return end

    self.transitions[page] = nil

    if ( page.shellTarget == 1 ) then return end

    if ( self.alive[page.shellPageID] == page ) then
        page:SetVisible(false)
        return
    end

    page:Remove()
end

function SHELL:Think()
    for page in pairs(self.transitions) do
        if ( !IsValid(page) ) then
            self.transitions[page] = nil
            continue
        end

        self:StepTransition(page)
    end
end

--- Rebuilds the open page in place, without a transition, for data that changed underneath it.
---@realm client
function SHELL:RefreshActive()
    local def = self.byID[self.activeID]
    if ( !def ) then return end

    if ( IsValid(self.activePage) ) then
        self.transitions[self.activePage] = nil
        self.activePage:Remove()
    end

    self.alive[def.id] = nil
    self.activePage = nil

    local id = self.activeID
    self.activeID = nil
    self:SelectPage(id, true)
end

--- The open page's id.
---@realm client
---@return string|nil
function SHELL:GetActiveID()
    return self.activeID
end

--- The open page's panel.
---@realm client
---@return Panel|nil
function SHELL:GetActivePage()
    return self.activePage
end

--- Updates a page's count in the strip.
---@realm client
---@param id string
---@param count? number|string
function SHELL:SetPageCount(id, count)
    local def = self.byID[id]
    if ( def ) then
        def.count = count
    end

    self.nav:SetCount(id, count)
end

--- The strip's right-docked slot for tab-wide tools; size it with `SetTrailingWide`.
---@realm client
---@return Panel
function SHELL:GetTrailing()
    return self.nav:GetTrailing()
end

--- Sizes the strip's trailing slot.
---@realm client
---@param wide number
function SHELL:SetTrailingWide(wide)
    self.nav:SetTrailingWide(wide)
end

--- Replaces the page host with an empty state.
---@realm client
---@param title string
---@param body? string
function SHELL:ShowEmpty(title, body)
    self.host:Clear()
    self.transitions = {}
    self.alive = {}
    self.activeID = nil
    self.activePage = nil

    local page = self.host:Add("marauth.kit.page")
    page:SetSize(self.host:GetWide(), self.host:GetTall())
    page:Empty(title, body)
end

vgui.Register("marauth.kit.shell", SHELL, "EditablePanel")
