--- Scoreboard panel ("marauth.scoreboard"). Slides in from the left, lists every player sorted by usergroup rank then name, and refreshes on a 0.5s tick when the player count changes.
local PANEL = {}

--- Builds the scoreboard, sizes it to a third of the screen, and animates it into view.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.scoreboard) ) then
        marauth.ui.scoreboard:Remove()
    end

    marauth.ui.scoreboard = self
    self:CaptureScoreboardButtons()

    self.panelW = math.Round(ScrW() / 3)

    self:SetSize(self.panelW, ScrH())
    self:SetPos(-self.panelW, 0)
    self:SetAlpha(0)
    self:MakePopup()
    self:SetKeyboardInputEnabled(false)

    self:BuildHeader()
    self:BuildFooter()
    self:BuildList()

    self:MoveTo(0, 0, 0.35, 0, -1)
    self:AlphaTo(255, 0.25)
end

-- can't use config here, since the config ain't loaded by schema yet, shiiiiiiiiit
local navLinks = {
    ["Discord"] = "https://discord.gg/project-resilience",
    ["Website"] = "https://project-marauth.com",
}

local navNames = {
    ["Website"] = "@scoreboard.nav.website",
}

--- Builds the header bar with the brand logo, player count label, and nav links.
---@realm client
function PANEL:BuildHeader()
    local header = vgui.Create("EditablePanel", self)
    header:Dock(TOP)
    header:SetTall(ScreenScale(32))

    local brand = vgui.Create("EditablePanel", header)
    brand:Dock(LEFT)
    brand:DockMargin(8, 8, 8, 8)
    brand:SetWide(header:GetTall() - 16)

    brand.Paint = function(pnl, w, h)
        marauth.render.DrawMaterial(0, 0, 0, w, h, MARAUTH_COLOR_WHITE, MARAUTH_MATERIAL_LOGO)
    end

    self.lblCount = vgui.Create("marauth.text", header)
    self.lblCount:Dock(LEFT)
    self.lblCount:SetFont("marauth.scoreboard.nav")
    self.lblCount:SetText(marauth.language:Get("scoreboard.players", 0, game.MaxPlayers()))
    self.lblCount:SetTextColor(MARAUTH_COLOR_WHITE_50)
    self.lblCount:SizeToContents()

    for label, link in pairs(navLinks) do
        local sep = vgui.Create("marauth.text", header)
        sep:Dock(LEFT)
        sep:SetFont("marauth.scoreboard.nav")
        sep:SetText(" | ")
        sep:SetTextColor(MARAUTH_COLOR_WHITE_50)

        local btn = label == "Discord" and vgui.Create("EditablePanel", header) or vgui.Create("marauth.text", header)
        btn:Dock(LEFT)

        if ( label == "Discord" ) then
            btn:DockMargin(0, 24, 0, 24)
            btn:SetWide(header:GetTall() - 48)
            btn:SetTooltip("Discord")

            btn.Paint = function(pnl, w, h)
                marauth.render.DrawMaterial(0, 0, 0, w, h, pnl:IsHovered() and MARAUTH_COLOR_WHITE or MARAUTH_COLOR_WHITE_50, marauth.ui:GetMaterial(MARAUTH_MATERIAL_ICON_DISCORD))
            end
        else
            btn:SetFont("marauth.scoreboard.nav")
            btn:SetText(marauth.language:Translate(navNames[label] or label))
            btn:SetTextColor(MARAUTH_COLOR_WHITE_50)
        end

        btn:SetMouseInputEnabled(true)

        if ( label != "Discord" ) then
            btn.OnCursorEntered = function() btn:SetTextColor(MARAUTH_COLOR_WHITE) end
            btn.OnCursorExited  = function() btn:SetTextColor(MARAUTH_COLOR_WHITE_50) end
        end

        btn.OnMousePressed = function()
            gui.OpenURL(link)
        end
    end
end

--- Builds the footer bar showing the schema version string, or the framework's own version when the schema declares none.
---@realm client
function PANEL:BuildFooter()
    local version = istable(SCHEMA) and SCHEMA.version or nil
    if ( version == nil or version == "" ) then
        version = GAMEMODE.Version or marauth.language:Get("scoreboard.unknown")
    end

    local footer = vgui.Create("EditablePanel", self)
    footer:Dock(BOTTOM)
    footer:SetTall(ScreenScale(12))
    footer:DockPadding(8, 0, 8, 0)

    local ver = vgui.Create("marauth.text", footer)
    ver:Dock(LEFT)
    ver:SetFont("marauth.scoreboard.version")
    ver:SetText(marauth.language:Get("scoreboard.version", tostring(version)))
    ver:SizeToContents()
end

--- Builds the scrolling player list container with its scrollbar hidden.
---@realm client
function PANEL:BuildList()
    self.scroll = vgui.Create("DScrollPanel", self)
    self.scroll:Dock(FILL)
    self.scroll:DockMargin(8, 8, 8, 8)

    local sbar = self.scroll:GetVBar()
    sbar:SetWide(0)
end

--- Captures every scoreboard binding once per opening, including alternate buttons and command aliases.
---@realm client
function PANEL:CaptureScoreboardButtons()
    self.scoreboardButtons = {}

    for button = BUTTON_CODE_NONE + 1, BUTTON_CODE_LAST do
        local bind = input.LookupKeyBinding( button )
        if ( isstring( bind ) ) then
            bind = input.TranslateAlias( bind ) or bind

            for command in string.gmatch( string.lower( bind ), "[^;]+" ) do
                if ( string.match( command, "^%s*(%S+)" ) == "+showscores" ) then
                    self.scoreboardButtons[#self.scoreboardButtons + 1] = button
                    break
                end
            end
        end
    end
end

--- Reads local button state so a lost ScoreboardHide event cannot leave the popup open.
---@realm client
---@return boolean bHeld Whether any captured scoreboard button is still held.
function PANEL:IsScoreboardHeld()
    for _, button in ipairs( self.scoreboardButtons ) do
        if ( input.IsButtonDown( button ) ) then return true end
    end

    return false
end

--- Whether rows should show character identity instead of Steam identity: Alt is held and the local player holds the scoreboard characters privilege.
---@realm client
---@return boolean bShow Whether character identity is shown.
function PANEL:IsShowingCharacters()
    if ( !input.IsKeyDown(KEY_LALT) and !input.IsKeyDown(KEY_RALT) ) then return false end
    if ( !IsValid(marauth.client) ) then return false end

    return marauth.client:HasPrivilege(MARAUTH_PRIV_SCOREBOARD_CHARACTERS)
end

--- Handles closing before player refreshes, using wall time independently of simulation and animation callbacks.
---@realm client
function PANEL:Think()
    if ( self.bHiding ) then
        if ( SysTime() >= self.removeAt ) then
            self:Remove()
        end

        return
    end

    if ( !system.HasFocus() or gui.IsGameUIVisible() or gui.IsConsoleVisible() or input.IsButtonDown( KEY_ESCAPE ) or !self:IsScoreboardHeld() ) then
        self:Hide()
        return
    end

    self.bShowCharacters = self:IsShowingCharacters()

    if ( (self.nextRefresh or 0) < CurTime() ) then
        local count = player.GetCount()
        if ( count != self.lastPlayerCount ) then
            self.lastPlayerCount = count
            self:RefreshPlayers()
        end

        self.nextRefresh = CurTime() + 0.5
    end
end

--- Rebuilds the player list, sorting by usergroup rank then name, and updates the count label.
---@realm client
function PANEL:RefreshPlayers()
    if ( !IsValid(self.scroll) ) then return end

    self.scroll:Clear()

    local players = player.GetAll()
    table.sort(players, function(a, b)
        local groupA = marauth.usergroup:GetOrDefault(a:GetUserGroup())
        local groupB = marauth.usergroup:GetOrDefault(b:GetUserGroup())
        local rankA = istable(groupA) and groupA:GetImmunity() or 0
        local rankB = istable(groupB) and groupB:GetImmunity() or 0

        if ( rankA != rankB ) then
            return rankA > rankB
        end

        return a:GetDisplayName(marauth.client) < b:GetDisplayName(marauth.client)
    end)

    if ( IsValid(self.lblCount) ) then
        self.lblCount:SetText(marauth.language:Get("scoreboard.players", #players, game.MaxPlayers()))
        self.lblCount:SizeToContents()
    end

    for i, client in ipairs(players) do
        self:AddRow(client, i)
    end
end

local options = {
    {
        "@scoreboard.menu.copy_steam_name",
        function(client)
            SetClipboardText(client:SteamName())
        end
    },
    {
        "@scoreboard.menu.copy_character_name",
        function(client)
            local char = client:GetCharacter()
            if ( char ) then SetClipboardText(char.name) end
        end
    },
    {
        "@scoreboard.menu.copy_steamid",
        function(client)
            SetClipboardText(client:SteamID())
        end
    },
    {
        "@scoreboard.menu.copy_steamid64",
        function(client)
            SetClipboardText(client:SteamID64())
        end
    },
    {
        "@scoreboard.menu.open_profile",
        function(client)
            gui.OpenURL("https://steamcommunity.com/profiles/" .. client:SteamID64())
        end
    },
    { "SPACER" },
    { "@scoreboard.menu.cancel" },
}

local function Resize(imageW, imageH, panelW, panelH, scale)
    local ratio = math.min(panelW / imageW, panelH / imageH) * scale
    return imageW * ratio, imageH * ratio
end

local PING_GOOD = 80
local PING_FAIR = 150

--- Returns the colour for a ping in milliseconds: green when good, yellow when noticeable, red when bad.
---@realm client
---@param ping number The player's ping in milliseconds.
---@return Color color The colour to draw the ping with.
local function GetPingColor(ping)
    if ( ping < PING_GOOD ) then return MARAUTH_COLOR_SUCCESS end
    if ( ping < PING_FAIR ) then return MARAUTH_COLOR_WARNING end

    return MARAUTH_COLOR_ERROR
end

--- Adds a single player row with avatar, country flag, name, usergroup, ping, and a right-click context menu. While staff hold Alt the avatar, name and usergroup swap to the character's model icon, name and faction. The name is the one the player's own side sees (their apparent name with themselves as the viewer), so a Combine unit shows its designation rather than an outsider's "Metrocop", and anyone without such a name shows their character name.
---@realm client
---@param client Player Player this row represents.
---@param index number One-based position of the row in the list.
function PANEL:AddRow(client, index)
    local row = vgui.Create("EditablePanel", self.scroll)
    row:Dock(TOP)
    row:SetTall(ScreenScale(16))

    row:SetMouseInputEnabled(true)

    row.OnMousePressed = function()
        if ( self.bHiding or !IsValid( client ) ) then return end

        local menu = DermaMenu( false, self )
        self.contextMenu = menu

        hook.Run("PlayerScoreboardOptions", client, menu)

        for _, opt in ipairs(options) do
            if ( opt[1] == "SPACER" ) then
                menu:AddSpacer()
            else
                menu:AddOption(marauth.language:Translate(opt[1]), function()
                    if ( opt[2] and IsValid(client) ) then
                        opt[2](client)
                    end
                end)
            end
        end

        menu:Open()
    end

    row.Think = function(pnl)
        if ( !IsValid(client) ) then
            pnl:Remove()
        end
    end

    local hoverFrac = 0
    local bHovered  = false

    row.OnCursorEntered = function() bHovered = true end
    row.OnCursorExited  = function() bHovered = false end

    row.Paint = function(pnl, width, height)
        marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_GRAY_DARKER, MARAUTH_MATERIAL_GRADIENT_LEFT)
        marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_GRAY_DARKER, MARAUTH_MATERIAL_GRADIENT_LEFT)
        marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_GRAY_DARKER, MARAUTH_MATERIAL_GRADIENT_LEFT)
        marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_GRAY_DARKER, MARAUTH_MATERIAL_GRADIENT_LEFT)

        hoverFrac = Lerp(FrameTime() * 12, hoverFrac, bHovered and 1 or 0)

        if ( hoverFrac > 0.005 ) then
            marauth.render.Draw(0, 0, 0, width, height, Color(255, 255, 255, math.Round(18 * hoverFrac)))
        end
    end

    local portrait = vgui.Create("EditablePanel", row)
    portrait:Dock(LEFT)
    portrait:DockMargin(ScreenScale(1), ScreenScale(1), ScreenScale(1), ScreenScale(1))
    portrait:SetWide(row:GetTall() - ScreenScale(2))
    portrait:SetMouseInputEnabled(false)

    local avatar = vgui.Create("AvatarImage", portrait)
    avatar:Dock(FILL)
    avatar:SetPlayer(client, 64)
    avatar:SetMouseInputEnabled(false)

    local modelIcon = vgui.Create("ModelImage", portrait)
    modelIcon:Dock(FILL)
    modelIcon:SetMouseInputEnabled(false)
    modelIcon:SetVisible(false)

    local iconModel, iconSkin

    portrait.Think = function(pnl)
        if ( !IsValid(client) ) then return end

        local bShowCharacters = self.bShowCharacters == true
        if ( bShowCharacters ) then
            local model, skin = client:GetModel(), client:GetSkin()
            if ( model != iconModel or skin != iconSkin ) then
                iconModel, iconSkin = model, skin
                modelIcon:SetModel(model, skin)
            end
        end

        if ( modelIcon:IsVisible() != bShowCharacters ) then
            modelIcon:SetVisible(bShowCharacters)
            avatar:SetVisible(!bShowCharacters)
        end
    end

    local flagCode = client:GetSyncVar("countryCode", "")
    local flagMat  = (flagCode != "") and Material("flags16/" .. flagCode .. ".png", "smooth mips") or Material("../html/img/unk_flag.png", "smooth mips")

    local flagW, flagH = Resize(16, 11, row:GetTall(), row:GetTall(), 0.33)

    local flagPnl = vgui.Create("EditablePanel", row)
    flagPnl:Dock(LEFT)
    flagPnl:SetWide(flagW + ScreenScale(4))
    flagPnl:SetMouseInputEnabled(false)

    flagPnl.Paint = function(pnl, w, h)
        if ( !flagMat ) then return end

        local x = w / 2 - flagW / 2
        local y = h / 2 - flagH / 2

        marauth.render.DrawMaterial(0, x, y, flagW, flagH, MARAUTH_COLOR_WHITE, flagMat)
    end

    local content = vgui.Create("EditablePanel", row)
    content:Dock(FILL)
    content:DockMargin(0, 0, 8, 0)
    content:SetMouseInputEnabled(false)

    content.Paint = function(panel, width, height)
        if ( !IsValid(client) ) then return end

        local name, groupName, groupColor

        if ( self.bShowCharacters ) then
            local character = client:GetCharacter()
            local faction = marauth.faction:GetByIndex(client:Team())

            name = client:GetApparentName(client) or istable(character) and isstring(character.name) and character.name or client:SteamName()
            groupName = istable(faction) and marauth.language:Translate(faction.name or faction.id) or marauth.language:Get("scoreboard.faction.none")
            groupColor = istable(faction) and IsColor(faction.color) and faction.color or MARAUTH_COLOR_WHITE_50
        else
            local groupData = marauth.usergroup:GetOrDefault(client:GetUserGroup())

            name = client:SteamName()
            groupName = istable(groupData) and groupData.name or marauth.language:Get("scoreboard.group.user")
            groupColor = istable(groupData) and groupData:GetColor() or MARAUTH_COLOR_WHITE
        end

        local ping = client:Ping()
        local pingColor = Color(255, 255, 255, 175)
        if ( client:IsBot() ) then
            ping = marauth.language:Get("scoreboard.bot")
        else
            pingColor = GetPingColor(ping)
        end

        draw.SimpleText(name, "marauth.scoreboard.name", 0, height / 2, MARAUTH_COLOR_WHITE, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        draw.SimpleText(groupName, "marauth.scoreboard.role", width / 2, height / 2, groupColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
        draw.SimpleText(ping, "marauth.scoreboard.ping", width / 1.25, height / 2, pingColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
end

--- Removes the scoreboard's popup without closing menus owned by other interfaces.
---@realm client
function PANEL:CloseContextMenu()
    if ( !IsValid( self.contextMenu ) ) then return end

    self.contextMenu:MouseCapture( false )
    self.contextMenu:Hide()
    self.contextMenu:Remove()
    self.contextMenu = nil
end

--- Releases input immediately and gives the closing animation a fixed removal deadline, even when MoveTo is a no-op.
---@realm client
function PANEL:Hide()
    if ( self.bHiding ) then return end

    self.bHiding = true
    self.removeAt = SysTime() + 0.3

    self:Stop()
    self:SetMouseInputEnabled( false )
    self:SetKeyboardInputEnabled( false )
    self:MouseCapture( false )
    self:CloseContextMenu()

    self:AlphaTo( 0, 0.2 )
    self:MoveTo( -self.panelW, 0, 0.3, 0, 1 )
end

--- Cleans up owned popups and releases the active reference without disturbing a replacement scoreboard.
---@realm client
function PANEL:OnRemove()
    self:CloseContextMenu()

    if ( marauth.ui.scoreboard == self ) then
        marauth.ui.scoreboard = nil
    end
end

function PANEL:Paint(width, height)
    marauth.render.DrawMaterial(0, 0, 0, width / 2, height, MARAUTH_COLOR_BLUE_10, MARAUTH_MATERIAL_GRADIENT_LEFT)

    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_GRAY_DARKER, MARAUTH_MATERIAL_GRADIENT_LEFT)
    marauth.render.DrawMaterial(0, 0, 0, width, height, MARAUTH_COLOR_BLACK_20, MARAUTH_MATERIAL_GRADIENT_LEFT)
end

vgui.Register("marauth.scoreboard", PANEL, "EditablePanel")

if ( IsValid(marauth.ui.scoreboard) ) then
    marauth.ui.scoreboard:Remove()
end
