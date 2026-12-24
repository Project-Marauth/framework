--- Registers the "Progression" tab in the F1 menu and implements its host: a `marauth.kit.shell` with one sub-page per view that has something to show (Standing, Skills, Factions), each a list beside the open entry's detail. Every progression push refreshes the built pages in place.
---@realm client

local ui = marauth.progression.ui

-- Every client-side hook that can move a number this tab draws. All are re-fired by `cl_net.lua` when the server pushes, so the tab never polls and never asks for anything.
local REFRESH_HOOKS = {
    "OnSkillXPChanged",
    "OnSkillLevelUp",
    "OnSkillMilestoneReached",
    "OnSkillBoosterChanged",
    "OnSkillBonusChanged",
    "OnSkillPracticeChanged",
    "OnFactionXPChanged",
    "OnFactionLevelUp",
    "OnPointsChanged",
    "OnPointTierChanged",
}

hook.Add("CreateTabButtons", "marauth.tab.buttons.progression", function(buttons)
    if ( #ui.GetAvailableViews() == 0 ) then return end

    buttons[#buttons + 1] = {
        title = "@progression.tab.title",
        description = "@progression.tab.description",
        icon = MARAUTH_MATERIAL_ICON_BAR_CHART,
        glyph = "chart-no-axes-column",
        panel = "marauth.tab.progression",
    }
end)

---@class marauth.tab.progression : EditablePanel
--- Tab panel: the shell and its `marauth.progression.page` sub-pages. Several pushes in one frame, such as an award that levels a skill and reaches a milestone, collapse into one refresh on the next think.
local PANEL = {}

function PANEL:Init()
    self.pages = {}
    self.bDirty = false

    self.shell = self:Add("marauth.kit.shell")
    self.shell:Dock(FILL)
    self.shell:SetMemoryKey("progression")
    self.shell:SetPages(self:GetPageDefinitions())
    self.shell:Open()

    self.hookName = "marauth.progression.tab.refresh." .. tostring(self)

    for i = 1, #REFRESH_HOOKS do
        hook.Add(REFRESH_HOOKS[i], self.hookName, function()
            self:MarkDirty()
        end)
    end
end

function PANEL:OnRemove()
    for i = 1, #REFRESH_HOOKS do
        hook.Remove(REFRESH_HOOKS[i], self.hookName)
    end
end

--- The shell's page definitions, one per available view.
---@realm client
---@return table definitions
function PANEL:GetPageDefinitions()
    local views = ui.GetAvailableViews()
    local definitions = {}

    for i = 1, #views do
        local view = views[i]

        definitions[i] = {
            id = view.id,
            title = marauth.language:Translate(view.title),
            order = i,
            bKeepAlive = true,
            build = function(container)
                self:BuildPage(container, view)
            end,
        }
    end

    return definitions
end

--- Builds a view's page into the container the shell made for it.
---@realm client
---@param container Panel
---@param view table
function PANEL:BuildPage(container, view)
    local page = container:Add("marauth.progression.page")
    page:Dock(FILL)
    page:Setup(self, view)

    self.pages[view.id] = page
end

--- Queues a refresh for the next think.
---@realm client
function PANEL:MarkDirty()
    self.bDirty = true
end

--- Refreshes every built page in place.
---@realm client
function PANEL:Refresh()
    for id, page in pairs(self.pages) do
        if ( !IsValid(page) ) then
            self.pages[id] = nil
            continue
        end

        page:Populate(true)
    end
end

function PANEL:Think()
    if ( !self.bDirty ) then return end

    self.bDirty = false
    self:Refresh()
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.tab.progression", PANEL, "EditablePanel")
