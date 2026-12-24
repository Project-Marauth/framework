--- A panel that sizes itself to the docked children it holds (`marauth.stack`). Derma will grow a panel to fit its content in a scroll canvas but not anywhere else, so anything hosting a column of self-sizing blocks (form sections, tile rows) needs this: it measures its visible children each pass and pushes the total up to its parent only when the total actually moved, which converges instead of looping.
---@class marauth.stack : Panel
local PANEL = {}

--- Initialises the stack with no measured height, so the first pass always reports one.
---@realm client
function PANEL:Init()
    self.layoutHeight = -1
end

--- Returns the total docked height of the stack's visible children, dock margins included.
---@realm client
---@return number height
function PANEL:GetStackHeight()
    local total = 0

    for _, child in ipairs(self:GetChildren()) do
        if ( !child:IsVisible() ) then continue end

        local _, marginTop, _, marginBottom = child:GetDockMargin()
        total = total + child:GetTall() + ( marginTop or 0 ) + ( marginBottom or 0 )
    end

    return total
end

--- Applies a measured height, telling the parent to re-measure only when the value moved.
---@realm client
---@param height number The height the stack needs.
function PANEL:ApplyHeight(height)
    if ( self.layoutHeight == height ) then return end

    self.layoutHeight = height
    self:SetTall(height)

    local parent = self:GetParent()
    if ( IsValid(parent) ) then
        parent:InvalidateLayout()
    end
end

--- Re-measures the stack against its current children.
---@realm client
function PANEL:PerformLayout()
    self:ApplyHeight(self:GetStackHeight())
end

vgui.Register("marauth.stack", PANEL, "Panel")
