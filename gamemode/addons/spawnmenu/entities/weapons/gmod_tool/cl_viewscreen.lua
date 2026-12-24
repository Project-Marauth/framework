local matScreen     = Material("models/weapons/v_toolgun/screen")
local txBackground  = surface.GetTextureID("models/weapons/v_toolgun/screen_bg")
local toolmode      = GetConVar("gmod_toolmode")
local TEX_SIZE      = 256

local RTTexture = GetRenderTarget("GModToolgunScreen", TEX_SIZE, TEX_SIZE)

surface.CreateFont("GModToolScreen", {
    font   = "Helvetica",
    size   = 60,
    weight = 900,
})

--- Draws horizontally scrolling text (with a drop shadow) across the toolgun screen render target.
---@realm client
---@param text string The text to scroll.
---@param y number The vertical center position to draw at.
---@param texwide number The width of the screen texture.
local function DrawScrollingText(text, y, texwide)
    local w, h = surface.GetTextSize(text)
    w = w + 64

    y = y - h / 2

    local x = RealTime() * 250 % w * -1

    while ( x < texwide ) do
        surface.SetTextColor(0, 0, 0, 255)
        surface.SetTextPos(x + 3, y + 3)
        surface.DrawText(text)

        surface.SetTextColor(255, 255, 255, 255)
        surface.SetTextPos(x, y)
        surface.DrawText(text)

        x = x + w
    end
end

--- Renders the toolgun's view-model screen, delegating to the active tool's DrawToolScreen or showing the tool name.
---@realm client
function SWEP:RenderScreen()
    matScreen:SetTexture("$basetexture", RTTexture)

    render.PushRenderTarget(RTTexture)
    cam.Start2D()

        surface.SetDrawColor(255, 255, 255, 255)
        surface.SetTexture(txBackground)
        surface.DrawTexturedRect(0, 0, TEX_SIZE, TEX_SIZE)

        if ( self:GetToolObject() and self:GetToolObject().DrawToolScreen ) then
            self:GetToolObject():DrawToolScreen(TEX_SIZE, TEX_SIZE)
        else
            surface.SetFont("GModToolScreen")
            DrawScrollingText("#tool." .. toolmode:GetString() .. ".name", 104, TEX_SIZE)
        end

    cam.End2D()
    render.PopRenderTarget()
end
