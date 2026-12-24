DEFINE_BASECLASS("marauth.stack")

--- Base class for a creation step (`marauth.create.step`). A step is a column of sections over one shared session: it never owns navigation, never owns the mannequin, and never mutates the session directly. Every change goes through `Commit`, which normalises the session and hands the changed keys back so a step can refresh only what moved. Subclasses implement `Build`, `Refresh` and, where a step can be incomplete, `Validate`.
---@class marauth.create.step : marauth.stack
---@field framing string Named preview framing this step asks the mannequin to move to.
---@field bFullWidth boolean When true the step is given the whole screen width rather than the form column.
---@field bFillHeight boolean When true the creator sizes the step to the body area instead of letting it measure itself, for a step that anchors its content rather than stacking it.
local PANEL = {}

AccessorFunc(PANEL, "pCreator", "Creator")

PANEL.framing = "body"
PANEL.bFullWidth = false
PANEL.bFillHeight = false

--- Docks the step. Deliberately does NOT call `Build`: `vgui.Register` injects an empty `Init` into every panel table that does not declare one (`mtable.Init = mtable.Init or function() end`), so a subclass without its own `Init` never inherits this one, and anything driven from here would silently not run for exactly the panels that need it most. Building is driven from `SetSession` instead, which the creator always calls on the finished panel.
---@realm client
function PANEL:Init()
    BaseClass.Init(self)

    self:Dock(TOP)
end

--- Builds the step's sections. Subclasses override this; the base builds nothing. Called once, immediately before the first refresh, so a subclass may read the session while building.
---@realm client
function PANEL:Build()
end

--- Points the step at the session it presents, building its sections on the first call. Called once, when the creator first opens the step.
---@realm client
---@param session table The creation session.
function PANEL:SetSession(session)
    self.session = session

    if ( !self.bBuilt ) then
        self.bBuilt = true

        self:Build()
    end

    self:Refresh()
end

--- Returns the session the step presents.
---@realm client
---@return table session
function PANEL:GetSession()
    return self.session
end

--- Re-reads the session and updates the step's rows. `changed` names the session keys that moved, or is nil when everything should be re-read. Subclasses override this; the base does nothing.
---@realm client
---@param changed table|nil Set of changed session keys, keyed by name.
function PANEL:Refresh(changed)
end

--- Reports whether the step is complete enough to leave. Subclasses override this where a step can be incomplete; the base always allows it.
---@realm client
---@return boolean bValid, string|nil reason
function PANEL:Validate()
    return true
end

--- Mutates the session and lets the creator normalise, re-dress the mannequin and refresh this step. The only way a step is allowed to change anything: routing every edit through here is what keeps the dependent fields (which faces exist, which hair styles the model offers, whether the outfit still matches a preset) resolved in one place instead of at each call site.
---@realm client
---@param mutate fun(session: table) Applies the change to the session.
function PANEL:Commit(mutate)
    local creator = self:GetCreator()
    if ( !IsValid(creator) ) then return end

    creator:Commit(mutate)
end

--- Creates a section docked under whatever the step has built so far.
---@realm client
---@param title string Section header.
---@param body? string Optional body copy shown under the header.
---@return Panel section
function PANEL:AddSection(title, body)
    local section = vgui.Create("marauth.form.section", self)
    section:Dock(TOP)
    section:DockMargin(0, 0, 0, ScreenScale(7))
    section:SetTitle(title)

    if ( isstring(body) ) then
        section:SetBody(body)
    end

    return section
end

--- Creates a section whose content is a tile row, the shape almost every step section takes.
---@realm client
---@param title string Section header.
---@param options? table `{ body = string, min = number, max = number, mode = string, tall = number }`. `tall` only applies in strip mode, where the row does not measure itself.
---@return Panel section, Panel row
function PANEL:AddTileSection(title, options)
    options = options or {}

    local section = self:AddSection(title, options.body)

    local row = section:Add("marauth.tile.row")
    row:SetTileRange(options.min or 16, options.max or 24)

    if ( isstring(options.mode) ) then
        row:SetMode(options.mode)
    end

    if ( options.mode == MARAUTH_TILE_ROW_STRIP ) then
        row:SetTall(ScreenScale(options.tall or 11))
    end

    return section, row
end

vgui.Register("marauth.create.step", PANEL, "marauth.stack")
