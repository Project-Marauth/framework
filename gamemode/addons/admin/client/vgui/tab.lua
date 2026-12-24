--- Registers the "Admin" tab in the F1 main menu and implements its shell. The tab owns no screen of its own: it is a `marauth.kit.shell` whose sub-tabs are the sections registered through `marauth.admin:RegisterSection`, each hosting that section's panel, so new admin tooling arrives as a registration rather than as an edit to this file, and the tab's sub-tabs look and move like every other tab's.
---@realm client

local kit = marauth.kit

--- The local player, preferring the framework's cached handle.
---@realm client
---@return Player|nil client
local function localPlayer()
    return IsValid(marauth.client) and marauth.client or LocalPlayer()
end

hook.Add("CreateTabButtons", "marauth.tab.buttons.admin", function(buttons)
    local client = localPlayer()
    if ( !IsValid(client) ) then return end

    local sections = marauth.admin:GetSections()
    local bAny = false

    for i = 1, #sections do
        if ( !marauth.admin:CanAccessSection(client, sections[i]) ) then continue end

        bAny = true
        break
    end

    if ( !bAny ) then return end

    buttons[#buttons + 1] = {
        title    = "@admin.panel.tab.title",
        description = "@admin.panel.tab.description",
        icon     = MARAUTH_MATERIAL_ICON_KEY,
        glyph    = "key-round",
        panel    = "marauth.tab.admin",
        bBottom  = true,
        callback = function(panel)
            panel:Populate()
        end,
    }
end)

---@class marauth.tab.admin : EditablePanel
--- Host panel: a kit shell with one sub-tab per section the player may open.
local PANEL = {}

function PANEL:Init()
    self.shell = self:Add("marauth.kit.shell")
    self.shell:Dock(FILL)
    self.shell:SetMemoryKey("admin")

    self.shell.OnPageChanged = function(_, id)
        self:OnSectionChanged(id)
    end
end

--- The page definitions for every section the player may open, in registry order.
---@realm client
---@param client Player
---@return table pages
function PANEL:GetPages(client)
    local pages = {}
    local sections = marauth.admin:GetSections()

    for i = 1, #sections do
        local def = sections[i]
        if ( !marauth.admin:CanAccessSection(client, def) ) then continue end

        pages[#pages + 1] = {
            id = def.id,
            title = marauth.language:Translate(def.name),
            order = def.order,
            panel = def.panel,
        }
    end

    return pages
end

--- Builds the strip from the registry and opens the last-viewed section, or the first one the player may reach. Re-running it while a section is open keeps that section exactly as it is, so a refresh never tears down a form the admin is mid-way through filling in.
---@realm client
function PANEL:Populate()
    local client = localPlayer()
    if ( !IsValid(client) ) then return end

    local pages = self:GetPages(client)

    if ( #pages == 0 ) then
        self.shell:SetPages({})
        self.shell:ShowEmpty(marauth.language:Get("admin.panel.tab.empty.title"), marauth.language:Get("admin.panel.tab.empty.body"))
        return
    end

    self.shell:SetPages(pages)
    self:AttachTips(pages)

    local wanted = self.shell:GetActiveID() or marauth.admin.sectionLast
    if ( !isstring(wanted) or !marauth.admin:CanAccessSection(client, wanted) ) then
        wanted = nil
    end

    self.shell:Open(wanted)
end

--- Gives each sub-tab its section's description as a tooltip.
---@realm client
---@param pages table
function PANEL:AttachTips(pages)
    for i = 1, #pages do
        local def = marauth.admin:GetSection(pages[i].id)
        local item = self.shell.nav:GetItem(pages[i].id)

        if ( istable(def) and IsValid(item) and def.description != "" ) then
            kit.Tip(item, marauth.language:Translate(def.name), marauth.language:Translate(def.description))
        end
    end
end

--- Remembers the open section across menu openings.
---@realm client
---@param id string
function PANEL:OnSectionChanged(id)
    marauth.admin.sectionLast = id
end

vgui.Register("marauth.tab.admin", PANEL, "EditablePanel")
