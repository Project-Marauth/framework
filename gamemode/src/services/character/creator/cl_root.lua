--- The character creator (`marauth.main.create`). Hosts one session, one mannequin and one step at a time, kept as bare as the selection screen: the steps registered through `marauth.create:RegisterStep` are plain text tabs along the top, each open once every step before it is complete, RETURN sits in the top-left corner and BACK and CONTINUE at the foot of the column, and the root owns everything they share, so a step file holds presentation and nothing else. Steps are hidden rather than destroyed when the player moves on, which is what makes stepping back land on a step that still holds every pick.
---@class marauth.main.create : EditablePanel
---@realm client

-- Fraction of the screen the mannequin occupies before the form column starts, matched to the `body` framing's own rect so the two never overlap.
local COLUMN_SPLIT = 0.36

-- The opening, in seconds from the creator appearing: when the return link and the footer settle in, and how long each piece takes.
local INTRO_LINK_AT = 0.1
local INTRO_FOOTER_AT = 0.4
local INTRO_LENGTH = 0.55

-- Seconds a newly opened tab's content takes to slide in, and how far it travels in `ScreenScale` units, from the right going forward and from the left going back.
local STEP_SLIDE_TIME = 0.35
local STEP_SLIDE = 12

--- How far a timed move has settled, eased, in [0, 1].
---@realm client
---@param start number When the move began, from `RealTime`.
---@param at number Seconds after `start` it begins.
---@param length number Seconds it takes.
---@return number frac
local function settle(start, at, length)
    return marauth.kit.Ease(math.Clamp(( RealTime() - start - at ) / length, 0, 1))
end

local PANEL = {}

--- Builds the mannequin, the band of shade that keeps the top row readable over it, the return link, the tabs, the step body and the footer, then opens the first step.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.create) ) then
        marauth.ui.create:Remove()
    end

    marauth.ui.create = self

    self:SetSize(ScrW(), ScrH())
    self:Center()

    self.session = marauth.create:NewSession()
    self.definitions = marauth.create:GetSteps(self.session)
    self.panels = {}
    self.index = 0
    self.openTime = RealTime()
    self.stepStart = 0
    self.stepDirection = 1

    self.preview = vgui.Create("marauth.create.preview", self)

    self.scrim = vgui.Create("Panel", self)
    self.scrim:SetMouseInputEnabled(false)

    self.scrim.Paint = function(_, width, height)
        marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_60, MARAUTH_MATERIAL_GRADIENT_UP)
    end

    self.back = vgui.Create("marauth.select.link", self)
    self.back:SetLink(marauth.language:Get("character.action.return"), "chevron-left")
    self.back:SetCallback(function() self:Abandon() end)

    self.rail = vgui.Create("marauth.create.rail", self)
    self.rail:SetTall(ScreenScale(10))
    self.rail:SetSteps(self.definitions)
    self.rail:SetOnPick(function(index) self:GoTo(index) end)

    self.column = vgui.Create("Panel", self)

    self.footer = vgui.Create("marauth.create.footer", self.column)
    self.footer:Dock(BOTTOM)
    self.footer:SetTall(ScreenScale(16))
    self.footer:SetOnBack(function() self:Back() end)
    self.footer:SetOnNext(function() self:Next() end)

    self.body = vgui.Create("DScrollPanel", self.column)
    self.body:Dock(FILL)
    self.body:DockMargin(0, 0, 0, ScreenScale(6))
    self.body:GetVBar():SetWide(0)

    self.preview:SetLook(self.session)
    self:GoTo(1)
end

--- Clears the singleton reference so a later open builds a fresh creator rather than finding a removed panel.
---@realm client
function PANEL:OnRemove()
    if ( marauth.ui.create != self ) then return end

    marauth.ui.create = nil
end

--- Returns the session every step reads and writes.
---@realm client
---@return table session
function PANEL:GetSession()
    return self.session
end

--- Applies a change to the session, re-resolves everything that depends on it, re-dresses the mannequin and refreshes the active step against only the keys that actually moved. A faction change also re-reads which steps apply.
---@realm client
---@param mutate? fun(session: table) Applies the change to the session.
function PANEL:Commit(mutate)
    if ( isfunction(mutate) ) then
        mutate(self.session)
    end

    local changed = marauth.create:Normalise(self.session)

    self.preview:SetLook(self.session)

    if ( changed.faction ) then
        self:RefreshSteps()
    end

    self:RefreshStep(changed)
end

--- Re-reads which steps apply to the session after its faction changed. Panels for steps that stay keep their picks, panels for dropped steps are removed, and the player stays on the step they were on. A step that only now appears has no panel yet, so `GetReachable` treats it as not reached and it cannot be skipped. If the active step itself was dropped, the step now in its place opens instead.
---@realm client
function PANEL:RefreshSteps()
    local previous = self.definitions
    local definitions = marauth.create:GetSteps(self.session)

    if ( marauth.create:SameList(previous, definitions) ) then return end

    local kept = {}
    for i = 1, #previous do
        kept[previous[i].id] = self.panels[i]
    end

    local activeID = previous[self.index] and previous[self.index].id
    local oldIndex = self.index
    local index

    self.definitions = definitions
    self.panels = {}

    for i = 1, #definitions do
        local id = definitions[i].id

        self.panels[i] = kept[id]
        kept[id] = nil

        if ( id == activeID ) then index = i end
    end

    for _, panel in pairs(kept) do
        if ( IsValid(panel) ) then panel:Remove() end
    end

    self.rail:SetSteps(definitions)
    self:InvalidateLayout()

    if ( index ) then
        self.index = index
        self:RefreshFooter()
        return
    end

    self.index = 0
    self:GoTo(math.min(math.max(oldIndex, 1), #definitions))
end

--- Returns the step panel currently shown, or nil before the first step is opened.
---@realm client
---@return Panel|nil step
function PANEL:GetActiveStep()
    local step = self.panels[self.index]

    return IsValid(step) and step or nil
end

--- Creates the step panel at `index` if it does not exist yet, and returns it. Steps are built lazily so opening the creator costs the first step rather than all five.
---@realm client
---@param index number Step position.
---@return Panel|nil step
function PANEL:EnsureStep(index)
    if ( IsValid(self.panels[index]) ) then return self.panels[index] end

    local definition = self.definitions[index]
    if ( !istable(definition) ) then return nil end

    local step = vgui.Create(definition.panel, self.body:GetCanvas())
    if ( !IsValid(step) ) then
        marauth.util:PrintError("[Create] Step '" .. definition.id .. "' names a panel that does not exist: " .. definition.panel)
        return nil
    end

    step:SetVisible(false)
    step:SetCreator(self)
    step:SetSession(self.session)

    self.panels[index] = step

    return step
end

--- The furthest tab the player may open: every step before it has been visited and is complete. Steps not opened yet count as incomplete, so the first walk through stays in order. Also returns why the next tab is closed, when a step's own check says so.
---@realm client
---@return number reachable
---@return string|nil reason
function PANEL:GetReachable()
    for i = 1, #self.definitions - 1 do
        local step = self.panels[i]
        if ( !IsValid(step) ) then return i, nil end

        local bValid, reason = step:Validate()
        if ( bValid == false ) then return i, reason end
    end

    return #self.definitions, nil
end

--- Shows the step at `index`, hiding whichever was shown before, and moves the mannequin to that step's framing. Moving forward past an incomplete step refuses with the reason that step gives; moving back is always allowed.
---@realm client
---@param index number Step position.
function PANEL:GoTo(index)
    index = math.Clamp(index, 1, #self.definitions)
    if ( self.index == index ) then return end

    local reachable, reason = self:GetReachable()

    if ( index > reachable and index > self.index and self.index > 0 ) then
        marauth.client:EmitSound("buttons/button10.wav", 75, 100, 0.4)

        if ( isstring(reason) ) then
            marauth.client:Notify(reason, MARAUTH_TYPE_NOTICE)
        end

        return
    end

    local previous = self:GetActiveStep()
    if ( IsValid(previous) ) then
        previous:SetVisible(false)
    end

    local step = self:EnsureStep(index)
    if ( !IsValid(step) ) then return end

    self.stepDirection = ( self.index > 0 and index < self.index ) and -1 or 1
    self.stepStart = RealTime()
    self.index = index

    step:SetVisible(true)
    step:Refresh()
    step:SetAlpha(0)
    step:AlphaTo(255, 0.25)

    self.preview:SetFraming(step.framing)

    self:RefreshFooter()
    self:InvalidateLayout()
end

--- Refreshes the active step and the footer after a session change.
---@realm client
---@param changed table|nil Set of changed session keys, keyed by name.
function PANEL:RefreshStep(changed)
    local step = self:GetActiveStep()
    if ( IsValid(step) ) then
        step:Refresh(changed)
    end

    self:RefreshFooter()
end

--- Re-reads the active step's readiness into the footer and the tabs, shows BACK past the first tab and relabels the forward button on the last one.
---@realm client
function PANEL:RefreshFooter()
    local step = self:GetActiveStep()
    local bValid, reason = true, nil

    if ( IsValid(step) ) then
        bValid, reason = step:Validate()
    end

    self.rail:SetActive(self.index, ( self:GetReachable() ))
    self.footer:SetBackVisible(self.index > 1)
    self.footer:SetNextLabel(marauth.language:Get(self.index >= #self.definitions and "character.action.begin" or "character.action.continue"))
    self.footer:SetState(bValid != false, reason)
end

--- Advances to the next step, or finalises the character when there is none. A step that reports itself incomplete refuses the move and says why.
---@realm client
function PANEL:Next()
    local step = self:GetActiveStep()
    if ( IsValid(step) ) then
        local bValid, reason = step:Validate()
        if ( bValid == false ) then
            marauth.client:EmitSound("buttons/button10.wav", 75, 100, 0.4)

            if ( isstring(reason) ) then
                marauth.client:Notify(reason, MARAUTH_TYPE_NOTICE)
            end

            return
        end
    end

    if ( self.index >= #self.definitions ) then
        self:Finalize()
        return
    end

    self:GoTo(self.index + 1)
end

--- Steps back, or abandons creation when there is nowhere further back to go.
---@realm client
function PANEL:Back()
    if ( self.index <= 1 ) then
        self:Abandon()
        return
    end

    self:GoTo(self.index - 1)
end

--- Leaves the creator for the selection screen, or the splash when the player owns no characters to select. Nothing has been sent to the server, so the session is simply dropped.
---@realm client
function PANEL:Abandon()
    local menu = self:GetParent()
    if ( !IsValid(menu) ) then return end

    local characters = marauth.client:GetCharacters()
    if ( characters[1] != nil and menu.ShowSelect ) then
        menu:ShowSelect()
        return
    end

    if ( menu.ShowSplash ) then
        menu:ShowSplash()
    end
end

--- Escape steps back a step, or out of the creator from the first one, the same as the back button.
---@realm client
function PANEL:OnMenuEscape()
    self:Back()
end

--- Hands the finished session to the framework, which projects it onto the `character.create` contract and sends it. Since the tabs can be opened in any order, every step is checked first, and the first one still incomplete is opened with the reason it gives.
---@realm client
function PANEL:Finalize()
    for i = 1, #self.definitions do
        local step = self:EnsureStep(i)

        if ( IsValid(step) ) then
            local bValid, reason = step:Validate()

            if ( bValid == false ) then
                marauth.client:EmitSound("buttons/button10.wav", 75, 100, 0.4)
                self:GoTo(i)

                if ( isstring(reason) ) then
                    marauth.client:Notify(reason, MARAUTH_TYPE_NOTICE)
                end

                return
            end
        end
    end

    hook.Run("CharacterCreationFinalized", marauth.create:ToPayload(self.session))
    marauth.character:SetMenuBusy(marauth.language:Get("character.busy.creating"))
end

--- Plays the opening and the tab change: RETURN drops in, the footer rises, and a newly opened tab's content slides in from the side the player moved toward. Relays out every frame while any of them is still moving.
---@realm client
function PANEL:Think()
    local link = settle(self.openTime, INTRO_LINK_AT, INTRO_LENGTH)
    local footer = settle(self.openTime, INTRO_FOOTER_AT, INTRO_LENGTH)
    local step = settle(self.stepStart, 0, STEP_SLIDE_TIME)

    if ( link >= 1 and footer >= 1 and step >= 1 and self.bSettled ) then return end

    self.bSettled = link >= 1 and footer >= 1 and step >= 1
    self.introLink, self.introFooter, self.stepSlide = link, footer, step

    self.back:SetAlpha(255 * link)
    self.footer:SetAlpha(255 * footer)
    self:InvalidateLayout()
end

--- Places the mannequin behind everything, RETURN in the top-left corner, the tabs centred along the top and the form column beside the mannequin, widening the column to the whole screen for a step that asks for it and sizing a fill-height step to the body area, since such a step anchors its content rather than measuring it.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:PerformLayout(width, height)
    self.preview:SetPos(0, 0)
    self.preview:SetSize(width, height)

    local step = self:GetActiveStep()
    local margin = ScreenScale(24)
    local top = ScreenScale(16)
    local left = ( IsValid(step) and step.bFullWidth ) and margin or math.floor(width * COLUMN_SPLIT)
    local columnTop = ScreenScale(38)
    local columnHeight = height - columnTop - ScreenScale(14)
    local railWide = self.rail:GetContentWide()

    self.scrim:SetPos(0, 0)
    self.scrim:SetSize(width, ScreenScale(34))

    self.back:SetPos(margin, top - math.floor(( 1 - ( self.introLink or 1 ) ) * ScreenScale(4)))

    self.rail:SetWide(railWide)
    self.rail:SetPos(math.floor(( width - railWide ) / 2), top)

    self.column:SetPos(left + math.floor(( 1 - ( self.stepSlide or 1 ) ) * self.stepDirection * ScreenScale(STEP_SLIDE)), columnTop)
    self.column:SetSize(width - left - margin, columnHeight)
    self.footer:DockMargin(0, math.floor(( 1 - ( self.introFooter or 1 ) ) * ScreenScale(6)), 0, 0)
    self.column:InvalidateLayout()

    if ( IsValid(step) and step.bFillHeight ) then
        step:SetTall(columnHeight - self.footer:GetTall() - ScreenScale(6))
    end
end

--- Draws a pool of shade behind the form column, so the cards read over a bright scene without a panel behind them, and a softer one where the mannequin stands.
---@realm client
---@param width number Panel width in pixels.
---@param height number Panel height in pixels.
function PANEL:Paint(width, height)
    local step = self:GetActiveStep()
    if ( IsValid(step) and step.bFullWidth ) then return end

    local shadeWide = width * ( 1 - COLUMN_SPLIT ) + ScreenScale(40)

    marauth.render.DrawMaterial(0, width - shadeWide, 0, shadeWide, height, MARAUTH_COLOR_BLACK_80, MARAUTH_MATERIAL_GRADIENT_RIGHT)
    marauth.render.DrawMaterial(0, 0, height * 0.05, width * COLUMN_SPLIT, height, MARAUTH_COLOR_BLACK_50, MARAUTH_MATERIAL_GRADIENT_RADIAL)
end

vgui.Register("marauth.main.create", PANEL, "EditablePanel")
