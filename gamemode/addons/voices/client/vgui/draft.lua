---@class marauth.chatbox.voice.row : marauth.chatbox.command.row
local PANEL = {}

--- Creates a wrapping transcript within the shared command preview row.
function PANEL:Init()
    self.BaseClass.Init(self)
    self.quote = self:Add("DLabel")
    self.quote:SetFont("marauth.chat.command.desc")
    self.quote:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.quote:SetWrap(true)
    self.quote:SetAutoStretchVertical(true)
    self.quote:SetMouseInputEnabled(false)
end

--- Binds a recording without playing it.
function PANEL:SetCommand(definition)
    self.def = definition
    self.quote:SetText(definition.text)
    self:SetTooltip(definition.text .. "\n" .. definition.alias .. "\n" .. marauth.voices:GetCategoryName(definition.category))
    self:SetTall(64)
end

--- Fits the transcript to the current dock width.
function PANEL:Think()
    surface.SetFont("marauth.chat.text.bold")
    local _, height = surface.GetTextSize("Wg")
    self.quote:SetPos(8, height + 6)
    self.quote:SetWide(math.max(32, self:GetWide() - 16))
    self:SetTall(height + self.quote:GetTall() + 12)
end

--- Draws the recording alias with the command preview's selection styling.
function PANEL:Paint(width, height)
    if ( !self.def ) then return end

    if ( self.bSelected or self:IsHovered() ) then
        marauth.render.Draw(2, 0, 0, width, height, MARAUTH_COLOR_WHITE_10)
        marauth.render.Draw(0, 0, 0, 2, height, MARAUTH_COLOR_INFO)
    end

    draw.SimpleText(self.def.alias, "marauth.chat.text.bold", 8, 5, MARAUTH_COLOR_WHITE)
end

vgui.Register("marauth.chatbox.voice.row", PANEL, "marauth.chatbox.command.row")
