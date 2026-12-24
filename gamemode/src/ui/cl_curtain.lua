-- Startup black curtain. The panel blocks input while its black fill is drawn after VGUI; readiness and fading advance only on rendered frames.
local STABLE_FRAME_TIME = 0.05
local STABLE_FRAMES_REQUIRED = 30
local MIN_SHOW_TIME = 0.5
local MAX_WAIT_TIME = 30
local FADE_TIME = 1.2

--- Full-screen black cover shown while the framework boots (`marauth.boot.curtain`).
---@class marauth.boot.curtain : EditablePanel
local PANEL = {}

--- Creates the input blocker and preserves pending builders if an earlier panel was removed during startup.
---@realm client
function PANEL:Init()
    if ( IsValid(marauth.ui.curtain) ) then
        marauth.ui.curtain:Remove()
    end

    marauth.ui.curtain = self
    marauth.boot.queued = marauth.boot.queued or {}

    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
    self:SetZPos(32767)
    self:MakePopup()
    self:SetPaintedManually(true)

    self.elapsed = 0
    self.stableFrames = 0
    self.queued = marauth.boot.queued
    self.bRevealing = false
    self.fadeElapsed = 0
end

--- Refits the input blocker after a resolution change.
---@realm client
function PANEL:OnScreenSizeChanged()
    self:SetSize(ScrW(), ScrH())
    self:SetPos(0, 0)
end

--- Stores a builder until the rendered frames settle.
---@realm client
---@param callback fun() Builder that creates the UI to reveal.
function PANEL:Queue(callback)
    self.queued[#self.queued + 1] = callback
end

--- Builds deferred UI outside the render pass once enough visible frames have settled, with a timeout for slow clients.
---@realm client
function PANEL:Think()
    if ( self.bRevealing ) then return end

    self:MoveToFront()

    if ( self.elapsed >= MAX_WAIT_TIME or ( self.elapsed >= MIN_SHOW_TIME and self.stableFrames >= STABLE_FRAMES_REQUIRED and #self.queued > 0 ) ) then
        self:Reveal()
    end
end

--- Builds the queued UI under opaque black and starts the reveal on the next rendered frame.
---@realm client
function PANEL:Reveal()
    if ( self.bRevealing ) then return end

    self.bRevealing = true
    marauth.boot.bReady = true
    self.lastRenderTime = nil

    self:SetMouseInputEnabled(false)
    self:SetKeyboardInputEnabled(false)

    local queued = self.queued
    self.queued = {}
    marauth.boot.queued = self.queued

    for i = 1, #queued do
        local bSuccess, err = pcall(queued[i])
        if ( !bSuccess ) then
            marauth.util:PrintWarning("Boot UI failed: " .. tostring(err))
        end
    end
end

--- Paints above VGUI and measures actual render intervals, keeping startup stalls from consuming the visible fade.
---@realm client
function PANEL:Render()
    local now = SysTime()
    local frameTime = self.lastRenderTime and math.max(now - self.lastRenderTime, 0) or 0
    self.lastRenderTime = now

    local alpha = 255
    if ( self.bRevealing ) then
        self.fadeElapsed = self.fadeElapsed + math.min(frameTime, STABLE_FRAME_TIME)
        alpha = 255 * ( 1 - math.Clamp(self.fadeElapsed / FADE_TIME, 0, 1) )
    else
        self.elapsed = self.elapsed + frameTime
        self.stableFrames = frameTime > 0 and frameTime <= STABLE_FRAME_TIME and self.stableFrames + 1 or 0
    end

    marauth.render().Rect(-1, -1, ScrW() + 2, ScrH() + 2):Color(0, 0, 0, alpha):Draw()

    if ( self.bRevealing and alpha <= 0 ) then
        self:Remove()
    end
end

vgui.Register("marauth.boot.curtain", PANEL, "EditablePanel")

--- Restores a missing startup curtain until the boot gate has opened.
---@realm client
---@return Panel|nil curtain Active startup curtain.
function marauth.boot:EnsureCurtain()
    if ( !self.bReady and !IsValid(marauth.ui.curtain) ) then
        vgui.Create("marauth.boot.curtain")
    end

    return marauth.ui.curtain
end

--- Draws the startup cover after all other framework overlays.
---@realm client
function marauth.boot:RenderCurtain()
    local curtain = marauth.ui.curtain
    if ( !IsValid(curtain) ) then return end

    curtain:Render()
end

hook.Add("Think", "marauth.boot.curtain", function()
    marauth.boot:EnsureCurtain()
end)

marauth.boot:EnsureCurtain()
