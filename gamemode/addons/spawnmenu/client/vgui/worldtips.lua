--- World tooltip overlay used by `AddWorldTip` (called by some Sandbox-era entities). Renders a small tooltip pointing at an entity in the world.
---@realm client

local cl_drawworldtooltips = CreateConVar("cl_drawworldtooltips", "1", { FCVAR_ARCHIVE }, "Whether tooltips should draw when looking at certain Sandbox entities.")
local WorldTip = nil

--- Queues a world tooltip for rendering on the next `HUDPaint`. Called by some Sandbox-era entities; the tip lives for a short window before fading.
---@realm client
---@param unused1 any Unused; kept for Sandbox call-signature compatibility.
---@param text string Text to display in the tooltip.
---@param unused2 any Unused; kept for Sandbox call-signature compatibility.
---@param pos Vector World position the tooltip points at.
---@param ent Entity Optional entity whose position overrides `pos` while valid.
function AddWorldTip(unused1, text, unused2, pos, ent)
    local now = SysTime()
    if ( !WorldTip or WorldTip.text != text or WorldTip.ent != ent or now > WorldTip.dietime + 0.1 ) then
        WorldTip = {
            text = text,
            ent = ent,
            revealAt = now,
        }
    end

    WorldTip.pos = pos
    WorldTip.dietime = now + 0.05
end

--- Draws a single world tooltip as a shared card beside the target position.
---@realm client
---@param tip table Tooltip state table holding `text`, `pos`, and optional `ent`.
local function DrawWorldTip(tip)
    if ( IsValid(tip.ent) ) then
        tip.pos = tip.ent:GetPos()
    end

    local pos = tip.pos:ToScreen()

    if ( !pos.visible ) then return end

    if ( !tip.layout or tip.screenW != ScrW() or tip.screenH != ScrH() ) then
        tip.layout = marauth.tooltip:Build(marauth.language:Translate(tip.text))
        tip.screenW = ScrW()
        tip.screenH = ScrH()
    end

    local layout = tip.layout
    local gap = ScreenScale(3)
    local x = math.Clamp(pos.x + gap, 0, math.max(0, ScrW() - layout.width))
    local y = math.Clamp(pos.y + gap, 0, math.max(0, ScrH() - layout.height))
    local reveal = marauth.tooltip:GetReveal(SysTime() - tip.revealAt)
    local fade = marauth.tooltip:GetFade(SysTime() - tip.dietime)
    y = math.min(y + ScreenScale(2) * ( 1 - reveal ), math.max(0, ScrH() - layout.height))
    local alpha = surface.GetAlphaMultiplier()
    surface.SetAlphaMultiplier(alpha * reveal * fade)
    marauth.tooltip:Draw(layout, x, y)
    surface.SetAlphaMultiplier(alpha)
end

hook.Add("HUDPaint", "marauth.spawnmenu.PaintWorldTips", function()
    if ( !cl_drawworldtooltips:GetBool() ) then return end

    if ( WorldTip and WorldTip.dietime + 0.1 > SysTime() ) then
        DrawWorldTip(WorldTip)
    end
end)
