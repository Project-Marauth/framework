--- Create-group form. Collects name, alignment, emblem, and color, then asks the server to create the group. All validation is re-done server-side; this panel only gathers input. Presented in the framework's cinematic-mono treatment: a live identity header, numbered sections with ghost numerals and hairline rules, boxed-invert choices, and a founding bar pinned to the bottom.
---@class marauth.groups.create : EditablePanel
local PANEL = {}

local ui = marauth.groups.ui

function PANEL:Init()
    self.selectedAlignment = MARAUTH_CONFIG_GROUP_ALIGNMENTS[1] and MARAUTH_CONFIG_GROUP_ALIGNMENTS[1].id or ""
    self.selectedEmblem = MARAUTH_CONFIG_GROUP_EMBLEMS[1] and MARAUTH_CONFIG_GROUP_EMBLEMS[1].id or ""
    self.groupColor = Color(90, 140, 220)

    self:BuildHeader()
    self:BuildFooter()

    self.scroll = self:Add("DScrollPanel")
    self.scroll:Dock(FILL)
    self.scroll:GetVBar():SetWide(0)

    self:BuildIdentity()
    self:BuildAlignment()
    self:BuildEmblem()
    self:BuildColor()
end

--- Returns the alignment record currently picked, falling back to the first configured one.
---@realm client
---@return table|nil
function PANEL:GetAlignment()
    return marauth.groups:GetAlignment(self.selectedAlignment) or MARAUTH_CONFIG_GROUP_ALIGNMENTS[1]
end

--- Returns the trimmed name currently typed.
---@realm client
---@return string
function PANEL:GetTypedName()
    return IsValid(self.nameEntry) and string.Trim(self.nameEntry:GetValue() or "") or ""
end

--- Whether the typed name passes the same length and character gate the server applies through `marauth.groups:SanitizeGroupName`. The server re-validates regardless.
---@realm client
---@return boolean
function PANEL:IsNameValid()
    return marauth.groups:SanitizeGroupName(self:GetTypedName()) != nil
end

--- Builds the identity header: a framed live emblem preview beside the letterspaced title, subtitle, and a readout of the group as configured so far.
---@realm client
function PANEL:BuildHeader()
    local outer = self
    local spacedTitle = ui.Spaced(marauth.language:Get("groups.create.title"))

    local header = self:Add("DPanel")
    header:Dock(TOP)
    header:SetTall(ScreenScale(32))
    header:SetMouseInputEnabled(false)
    marauth.typography.SetRevealIndex(header, 0)

    header.Paint = function(this, w, h)
        local a = marauth.typography.GetRevealFrac(this)
        if ( a <= 0 ) then return end

        local color = outer.groupColor
        local size = ScreenScale(26)
        local top = (h - ScreenScale(6) - size) / 2

        marauth.render.DrawOutlined(0, 0, top, size, size, ColorAlpha(color, 120 * a), 1)

        local emblem = marauth.groups:GetEmblem(outer.selectedEmblem)
        local material = emblem and marauth.groups:Material(emblem.material)
        if ( material ) then
            local inset = ScreenScale(5)
            marauth.render.DrawMaterial(0, inset, top + inset, size - inset * 2, size - inset * 2, ColorAlpha(color, 255 * a), material)
        end

        local x = size + ScreenScale(8)
        draw.SimpleText(spacedTitle, "marauth.groups.display", x, h * 0.26, ColorAlpha(MARAUTH_COLOR_WHITE, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(marauth.language:Get("groups.create.subtitle"), "marauth.groups.small", x, h * 0.52, ColorAlpha(MARAUTH_COLOR_WHITE, 90 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        local name = outer:GetTypedName()
        local nameText = name != "" and ui.Spaced(name) or ui.Spaced(marauth.language:Get("groups.create.unnamed"))
        draw.SimpleText(nameText, "marauth.groups.meta", x, h * 0.76, ColorAlpha(color, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        surface.SetFont("marauth.groups.meta")
        local nameWidth = surface.GetTextSize(nameText)
        local alignment = outer:GetAlignment()
        if ( istable(alignment) ) then
            local separatorX = x + nameWidth + ScreenScale(4)
            draw.SimpleText("/", "marauth.groups.meta", separatorX, h * 0.76, ColorAlpha(MARAUTH_COLOR_WHITE, 60 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(ui.Spaced(marauth.language:Translate(alignment.name)), "marauth.groups.meta", separatorX + ScreenScale(4), h * 0.76, ColorAlpha(alignment.color, 255 * a), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        end

        marauth.render.Draw(0, 0, h - ScreenScale(4), w, 1, ColorAlpha(MARAUTH_COLOR_WHITE, 26 * a))
    end
end

--- Builds the pinned founding bar: cost readout over a boxed-invert create button that locks until the name is valid.
---@realm client
function PANEL:BuildFooter()
    local outer = self
    local costLabel = ui.Spaced(marauth.language:Get("groups.create.cost"))
    local costText = MARAUTH_CONFIG_GROUP_CREATION_COST > 0
        and marauth.currency:Format(MARAUTH_CONFIG_GROUP_CREATION_COST, true)
        or marauth.language:Get("groups.create.free")

    local footer = self:Add("DPanel")
    footer:Dock(BOTTOM)
    footer:SetTall(ScreenScale(30))
    footer:DockPadding(0, ScreenScale(12), 0, 0)

    footer.Paint = function(_, w, h)
        marauth.render.Draw(0, 0, 1, w, 1, MARAUTH_COLOR_WHITE_10)

        draw.SimpleText(costLabel, "marauth.groups.meta", 0, ScreenScale(4), MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        draw.SimpleText(costText, "marauth.groups.meta", w, ScreenScale(4), outer.groupColor, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)
    end

    self.createButton = footer:Add("marauth.groups.action")
    self.createButton:Dock(FILL)
    self.createButton:SetAction(marauth.language:Get("groups.create.submit"), MARAUTH_COLOR_SUCCESS)

    self.createButton:SetCallback(function()
        outer:Submit()
    end)

    self.createButton.Think = function(this)
        this:SetLocked(!outer:IsNameValid())
    end
end

--- Builds the name field: a hairline underline that brightens on focus, with a live character counter in ghost numerals.
---@realm client
function PANEL:BuildIdentity()
    local outer = self

    ui.Section(self.scroll, 1, marauth.language:Get("groups.create.identity"))

    local field = self.scroll:Add("DPanel")
    field:Dock(TOP)
    field:SetTall(ScreenScale(15))

    self.nameEntry = field:Add("DTextEntry")
    self.nameEntry:Dock(FILL)
    self.nameEntry:DockMargin(0, 0, ScreenScale(22), 0)
    self.nameEntry:SetUpdateOnType(true)
    self.nameEntry:SetMaximumCharCount(MARAUTH_CONFIG_GROUP_NAME_MAX)
    self.nameEntry:SetPlaceholderText(marauth.language:Get("groups.create.name.placeholder"))
    ui.StyleEntry(self.nameEntry)
    marauth.character:RestrictNameEntry(self.nameEntry)

    field.Paint = function(_, w, h)
        local typedName = outer:GetTypedName()
        local length = utf8.len(typedName) or string.len(typedName)
        local counter = string.format("%02d/%02d", length, MARAUTH_CONFIG_GROUP_NAME_MAX)
        local bValid = outer:IsNameValid()

        draw.SimpleText(counter, "marauth.groups.meta", w, h / 2, bValid and MARAUTH_COLOR_WHITE_40 or ColorAlpha(MARAUTH_COLOR_ERROR, 140), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
        marauth.render.Draw(0, 0, h - 1, w, 1, MARAUTH_COLOR_WHITE_05)
    end

    local hint = ui.Body(self.scroll, marauth.language:Get("groups.create.name.hint", MARAUTH_CONFIG_GROUP_NAME_MIN, MARAUTH_CONFIG_GROUP_NAME_MAX), MARAUTH_COLOR_WHITE_30)
    hint:DockMargin(0, ScreenScale(2), 0, 0)
    hint:SetFont("marauth.groups.small")
    hint:SizeToContentsY()
end

--- Builds the alignment selector with emblem-style icons and the picked alignment's description underneath.
---@realm client
function PANEL:BuildAlignment()
    local outer = self

    ui.Section(self.scroll, 2, marauth.language:Get("groups.create.alignment"))

    ui.ChoiceRow(self.scroll, MARAUTH_CONFIG_GROUP_ALIGNMENTS, {
        getSelected = function() return outer.selectedAlignment end,
        setSelected = function(id) outer.selectedAlignment = id end,
    })

    local description = self.scroll:Add("DPanel")
    description:Dock(TOP)
    description:DockMargin(0, ScreenScale(3), 0, 0)
    description:SetTall(ScreenScale(8))
    description:SetMouseInputEnabled(false)

    description.Paint = function(_, w, h)
        local alignment = outer:GetAlignment()
        if ( !istable(alignment) or !isstring(alignment.description) ) then return end

        draw.SimpleText(marauth.language:Translate(alignment.description), "marauth.groups.small", 0, h / 2, MARAUTH_COLOR_WHITE_40, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

--- Builds the emblem picker on the shared grid builder, with the picked emblem's name read out beneath.
---@realm client
function PANEL:BuildEmblem()
    local outer = self

    ui.Section(self.scroll, 3, marauth.language:Get("groups.create.emblem"))

    ui.EmblemGrid(self.scroll, {
        getSelected = function() return outer.selectedEmblem end,
        setSelected = function(id) outer.selectedEmblem = id end,
        getAccent   = function() return outer.groupColor end,
    })

    local readout = self.scroll:Add("DPanel")
    readout:Dock(TOP)
    readout:DockMargin(0, ScreenScale(3), 0, 0)
    readout:SetTall(ScreenScale(8))
    readout:SetMouseInputEnabled(false)

    readout.Paint = function(_, w, h)
        local emblem = marauth.groups:GetEmblem(outer.selectedEmblem)
        local text = istable(emblem) and marauth.language:Translate(emblem.name) or marauth.language:Get("groups.create.emblem.none")

        draw.SimpleText(ui.Spaced(text), "marauth.groups.meta", 0, h / 2, MARAUTH_COLOR_WHITE_50, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end
end

--- Builds the color picker on the shared framed-mixer builder.
---@realm client
function PANEL:BuildColor()
    local outer = self

    ui.Section(self.scroll, 4, marauth.language:Get("groups.create.color"))

    ui.ColorField(self.scroll, self.groupColor, function(color)
        outer.groupColor = color
    end)
end

--- Sends the create request to the server.
---@realm client
function PANEL:Submit()
    if ( !self:IsNameValid() ) then return end

    local color = self.groupColor

    local name = self:GetTypedName()
    local colorTable = { color.r, color.g, color.b }

    net.Start("marauth.groups.create")
        net.WriteString(name)
        net.WriteString(self.selectedAlignment)
        net.WriteString(self.selectedEmblem)
        net.WriteUInt(#colorTable, 16)
        for i = 1, #colorTable do
            net.WriteDouble(colorTable[i])
        end
    net.SendToServer()
end

function PANEL:Paint(w, h)
end

vgui.Register("marauth.groups.create", PANEL, "EditablePanel")
