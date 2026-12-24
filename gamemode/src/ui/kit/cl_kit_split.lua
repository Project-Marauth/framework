--- The kit's list and detail layout. On a wide pane the list and the detail sit side by side with a fading divider between them; on a narrow one only one shows at a time, the detail slides in over the list, and a back link returns to it.
---@realm client

local kit = marauth.kit

---@class marauth.kit.split : EditablePanel
--- List on the left, detail on the right, folding to one column below `MARAUTH_KIT_COMPACT_WIDTH`. Fill the list with `GetList()` (a `marauth.kit.page`) and show a detail with `ShowDetail(build)`.
local SPLIT = {}

function SPLIT:Init()
    self.listFraction = 0.4
    self.listMin = 110
    self.listMax = 170
    self.detailFrac = 0
    self.bDetailOpen = false
    self.bCompact = false

    self.list = self:Add("marauth.kit.page")
    self.list:SetColumn(false)

    self.detail = self:Add("marauth.kit.page")
    self.detail:SetColumn(false)

    self.emptyTitle = marauth.language:Get("kit.split.empty.title")
    self.emptyBody = marauth.language:Get("kit.split.empty.body")
    self:ClearDetail()
end

--- Sets the list column's share of the width and its bounds in `ScreenScale` units.
---@realm client
---@param fraction number
---@param minUnits number
---@param maxUnits number
function SPLIT:SetListWidth(fraction, minUnits, maxUnits)
    self.listFraction = fraction
    self.listMin = minUnits
    self.listMax = maxUnits
    self:InvalidateLayout()
end

--- Sets the empty state the detail shows when nothing is selected.
---@realm client
---@param title string
---@param body? string
function SPLIT:SetEmptyText(title, body)
    self.emptyTitle = marauth.language:Translate(title)
    self.emptyBody = marauth.language:Translate(body)

    if ( !self.bDetailOpen ) then
        self:ClearDetail()
    end
end

--- The list page.
---@realm client
---@return Panel
function SPLIT:GetList()
    return self.list
end

--- The detail page.
---@realm client
---@return Panel
function SPLIT:GetDetail()
    return self.detail
end

--- Whether a detail is open, as opposed to the empty state.
---@realm client
---@return boolean
function SPLIT:IsDetailOpen()
    return self.bDetailOpen == true
end

--- Whether the split is currently folded to one column.
---@realm client
---@return boolean
function SPLIT:IsCompact()
    return self.bCompact
end

--- Rebuilds the detail page with `build(detail, split)` and brings it into view. In one-column mode the detail gets a back link first.
---@realm client
---@param build fun(detail: Panel, split: Panel)
---@param bKeepScroll? boolean Keep the detail's scroll offset, for an in-place refresh.
function SPLIT:ShowDetail(build, bKeepScroll)
    self.detailBuild = build
    self.detail:Reset(bKeepScroll)

    if ( self.bCompact ) then
        self.detail:Back(marauth.language:Get("kit.back"), function()
            self:CloseDetail()
        end)
    end

    build(self.detail, self)
    self.bDetailOpen = true
end

--- Re-runs the last detail build in place, for data that changed underneath it.
---@realm client
function SPLIT:RefreshDetail()
    if ( !self.bDetailOpen or !isfunction(self.detailBuild) ) then return end

    self:ShowDetail(self.detailBuild, true)
end

--- Closes the detail: in one-column mode it slides back to the list, side by side it returns to the empty state.
---@realm client
function SPLIT:CloseDetail()
    if ( self.bCompact ) then
        self.bDetailOpen = false
    else
        self:ClearDetail()
    end

    self:OnDetailClosed()
end

--- Called when the detail is closed through its back link. Override it, for example to clear a list selection.
---@realm client
function SPLIT:OnDetailClosed()
end

--- Shows the empty state in the detail.
---@realm client
function SPLIT:ClearDetail()
    self.detailBuild = nil
    self.bDetailOpen = false
    self.detail:Reset()
    self.detail:Empty(self.emptyTitle, self.emptyBody)
end

function SPLIT:PerformLayout(width, height)
    local bCompact = kit.IsCompact(width)

    if ( bCompact != self.bCompact ) then
        self.bCompact = bCompact

        if ( self.bDetailOpen and isfunction(self.detailBuild) ) then
            self:ShowDetail(self.detailBuild, true)
        end
    end

    if ( bCompact ) then
        self.list:SetSize(width, height)
        self.detail:SetSize(width, height)
        return
    end

    local listWide = math.Clamp(width * self.listFraction, ScreenScale(self.listMin), ScreenScale(self.listMax))
    listWide = math.floor(math.min(listWide, width * 0.6))

    self.listWide = listWide
    self.list:SetSize(listWide, height)
    self.list:SetPos(0, 0)
    self.list:SetAlpha(255)
    self.list:SetVisible(true)

    self.detail:SetSize(width - listWide - ScreenScale(8), height)
    self.detail:SetPos(listWide + ScreenScale(8), 0)
    self.detail:SetAlpha(255)
    self.detail:SetVisible(true)
end

function SPLIT:Think()
    if ( !self.bCompact ) then return end

    self.detailFrac = kit.Damp(self.detailFrac, self.bDetailOpen and 1 or 0, MARAUTH_KIT_DAMP_SMOOTH + 4)

    local eased = kit.Ease(self.detailFrac)
    local width = self:GetWide()
    local shift = ScreenScale(12)

    self.list:SetVisible(eased < 0.999)
    self.list:SetPos(math.floor(-shift * eased), 0)
    self.list:SetAlpha(255 * ( 1 - eased ))

    self.detail:SetVisible(eased > 0.001)
    self.detail:SetPos(math.floor(shift * ( 1 - eased )), 0)
    self.detail:SetAlpha(255 * eased)
    self.detail:SetWide(width)
end

function SPLIT:Paint(width, height)
    if ( self.bCompact or !self.listWide ) then return end

    kit.RuleVertical(self.listWide + ScreenScale(4), 0, height, MARAUTH_COLOR_WHITE_10)
end

vgui.Register("marauth.kit.split", SPLIT, "EditablePanel")
