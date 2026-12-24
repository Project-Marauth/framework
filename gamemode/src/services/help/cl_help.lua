--- Shell memory key the Help tab remembers its last page under.
local MEMORY_KEY = "help"

--- Registers the Help tab with the F1 menu, carrying a player who last had the old standalone Credits tab open over to its page here.
---@realm client
---@param buttons table
hook.Add("CreateTabButtons", "marauth.tab.buttons.help", function(buttons)
    if ( marauth.ui.tabLast == "marauth.tab.credits" ) then
        marauth.ui.tabLast = "marauth.tab.help"
        marauth.kit.memory[MEMORY_KEY] = "credits"
    end

    buttons[#buttons + 1] = {
        title = "@help.tab.title",
        description = "@help.tab.description",
        icon = marauth.ui:GetMaterial("marauth/icons/groups/open-book.png"),
        glyph = "book-open",
        panel = "marauth.tab.help",
        bBottom = true,
    }
end)

---@class marauth.tab.help : EditablePanel
--- The Help tab: a kit shell whose pages are collected through `CreateHelpTabs(tabs)`. Each entry is a kit page definition, at least `{ id, title, panel, order }`, so schemas add pages without touching this file.
local PANEL = {}

function PANEL:Init()
    self:CarryOverMemory()

    self.shell = self:Add("marauth.kit.shell")
    self.shell:Dock(FILL)
    self.shell:SetMemoryKey(MEMORY_KEY)

    self:BuildPages()
end

--- Seeds the shell's memory from the page id the previous Help tab kept on `marauth.ui.helpLast`, so a player returns to the page they last read.
---@realm client
function PANEL:CarryOverMemory()
    if ( marauth.kit.memory[MEMORY_KEY] != nil ) then return end
    if ( !isstring(marauth.ui.helpLast) ) then return end

    marauth.kit.memory[MEMORY_KEY] = marauth.ui.helpLast
end

--- Collects the page definitions from `CreateHelpTabs` and opens the shell on the remembered page, or explains that there is nothing to read.
---@realm client
function PANEL:BuildPages()
    local definitions = {}
    hook.Run("CreateHelpTabs", definitions)

    self.shell:SetPages(definitions)

    if ( definitions[1] == nil ) then
        self.shell:ShowEmpty(marauth.language:Get("help.empty.title"), marauth.language:Get("help.empty.body"))
        return
    end

    self.shell:Open()
end

function PANEL:Paint(width, height)
end

vgui.Register("marauth.tab.help", PANEL, "EditablePanel")
