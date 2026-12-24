local FONT = "marauth.editorText.label"

-- Pixel size of the font. Labels are scaled in the world, so it is fixed instead of following the screen height.
local FONT_SIZE = 64

-- How far the text moves up so the first baseline, and not the top of the line, sits on the label's origin.
local BASELINE_OFFSET = -math.Round(FONT_SIZE * 0.8)

marauth.fonts:Create(FONT, "Consolas", FONT_SIZE, {
    size = FONT_SIZE,
    outline = true,
})

--- Shows or hides the labels, and requests them when they are switched on. Labels received earlier stay visible until the new list is complete.
---@realm client
---@param bShown boolean
function marauth.editorText:SetShown(bShown)
    self.bShown = bShown

    marauth.client:Notify(marauth.language:Get(bShown and "editortext.shown" or "editortext.hidden"))

    if ( !bShown ) then return end

    net.Start("marauth.editorText.request")
    net.SendToServer()
end

--- Reads one label from the current message and works out everything drawing it needs.
---@realm client
---@return table label
local function readLabel()
    local text = net.ReadString()
    local size = net.ReadFloat()
    local color = Color(net.ReadUInt(8), net.ReadUInt(8), net.ReadUInt(8))
    local position = Vector(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
    local angles = Angle(net.ReadFloat(), net.ReadFloat(), net.ReadFloat())
    local right, up = angles:Right(), angles:Up()

    return {
        text = text,
        scale = size / FONT_SIZE,
        color = color,
        position = position,
        drawAngles = right:AngleEx(right:Cross(up)),
    }
end

--- Reads one message of a transfer. The first message drops whatever an unfinished transfer left behind, and the last one replaces the visible labels.
---@realm client
function marauth.editorText:ReadLabels()
    if ( net.ReadBool() ) then
        self.pending = {}
    end

    local pending = self.pending
    if ( !pending ) then return end

    while ( net.ReadBool() ) do
        pending[#pending + 1] = readLabel()
    end

    if ( !net.ReadBool() ) then return end

    self.labels = pending
    self.pending = nil

    if ( self.bShown and #pending == 0 ) then
        marauth.client:Notify(marauth.language:Get("editortext.none"))
    end
end

--- Draws every label within the draw distance.
---@realm client
function marauth.editorText:Draw()
    if ( !self.bShown ) then return end

    local client = marauth.client
    if ( !IsValid(client) or !client:HasPrivilege(MARAUTH_PRIV_EDITOR_TEXT) ) then return end

    local labels = self.labels
    local origin = EyePos()
    local distance = marauth.option:Get("editorText.drawDistance", MARAUTH_EDITOR_TEXT_DRAW_DISTANCE)
    local distanceSqr = distance * distance

    for i = 1, #labels do
        local label = labels[i]
        if ( origin:DistToSqr(label.position) > distanceSqr ) then continue end

        cam.Start3D2D(label.position, label.drawAngles, label.scale)
            draw.DrawText(label.text, FONT, 0, BASELINE_OFFSET, label.color)
        cam.End3D2D()
    end
end
