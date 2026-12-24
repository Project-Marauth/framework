DEFINE_BASECLASS("marauth.create.step")

--- The naming step (`marauth.create.step.identity`): the last thing asked, once there is a face to attach the name to. Holds the slot notice, the entry and the naming guidelines, and is the only step that can refuse to be left.
---@class marauth.create.step.identity : marauth.create.step
local PANEL = {}

PANEL.framing = "portrait"

--- Builds the name entry and the guidelines block.
---@realm client
function PANEL:Build()
    self.nameSection = self:AddSection(marauth.language:Get("character.identity.name"))

    self.entry = self.nameSection:Add("marauth.create.entry")
    self.entry:SetTall(ScreenScale(16))
    self.entry:SetPlaceholderText(marauth.language:Get("character.identity.placeholder"))
    self.entry.OnChange = function(entry) self:OnNameChanged(entry) end
    marauth.character:RestrictNameEntry(self.entry)

    self.guidelineSection = self:AddSection(marauth.language:Get("character.identity.guidelines"))

    local stack = self.guidelineSection:Add("marauth.stack")

    for i = 1, #marauth.create.guidelines do
        local guideline = vgui.Create("marauth.text", stack)
        guideline:Dock(TOP)
        guideline:DockMargin(0, 0, 0, ScreenScale(1))
        guideline:SetFont("marauth.ui.body")
        guideline:SetTextColor(MARAUTH_COLOR_WHITE_60)
        guideline:SetText("\xE2\x80\xA2  " .. marauth.language:Translate(marauth.create.guidelines[i]))
        guideline:SetWrap(true)
        guideline:SetAutoStretchVertical(true)
    end
end

--- Re-reads the entry and the slot notice. The notice is built here rather than at construction because the server can widen a player's slot allowance while the menu is open.
---@realm client
function PANEL:Refresh()
    local session = self:GetSession()
    if ( !istable(session) ) then return end

    self.nameSection:SetBody(self:BuildSlotNotice())

    if ( self.entry:GetValue() != session.name ) then
        self.entry:SetValue(session.name or "")
    end

    self:InvalidateLayout()
end

--- Builds the "you are filling slot N of M" sentence. Reads the server-networked slot limit, so a player granted extra slots sees the widened count without the copy needing to be schema-specific.
---@realm client
---@return string notice
function PANEL:BuildSlotNotice()
    local used = #marauth.client:GetCharacters()
    local limit = marauth.client:GetCharacterLimit()

    if ( limit <= 1 ) then
        return marauth.language:Get("character.identity.only")
    end

    return marauth.language:Get("character.identity.slot", math.min(used + 1, limit), limit)
end

--- Writes the typed name into the session. Committed like any other edit so the footer re-reads whether the step can be left. Text that got past the entry's keystroke filter, such as a paste, is stripped by `marauth.character:CleanNameEntry` first.
---@realm client
---@param entry Panel The text entry.
function PANEL:OnNameChanged(entry)
    local cleaned = marauth.character:CleanNameEntry(entry)

    self:Commit(function(session)
        session.name = cleaned
    end)
end

--- Refuses to leave the step until the name is long enough to survive the server's own check, and says which way it is wrong rather than only that it is.
---@realm client
---@return boolean bValid, string|nil reason
function PANEL:Validate()
    local name = string.Trim(self:GetSession().name or "")

    if ( name == "" ) then
        return false, "@character.identity.empty"
    end

    if ( !marauth.character:IsValidNameText(name) ) then
        return false, "@character.identity.invalid"
    end

    local length = string.len(name)

    if ( length < MARAUTH_CONFIG_CHARACTER_NAME_MIN ) then
        return false, marauth.language:Pack("character.identity.min", MARAUTH_CONFIG_CHARACTER_NAME_MIN)
    end

    if ( length > MARAUTH_CONFIG_CHARACTER_NAME_MAX ) then
        return false, marauth.language:Pack("character.identity.max", MARAUTH_CONFIG_CHARACTER_NAME_MAX)
    end

    return true
end

vgui.Register("marauth.create.step.identity", PANEL, "marauth.create.step")

marauth.create:RegisterStep({
    id = "identity",
    order = 40,
    panel = "marauth.create.step.identity",
    title = "@character.identity.tab",
})
