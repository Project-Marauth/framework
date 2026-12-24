DEFINE_BASECLASS("marauth.create.step")

--- The grooming step (`marauth.create.step.grooming`): hair, facial hair and the tint that goes on both. Nothing here is built by the step itself; it hosts `marauth.create.grooming`, the same block the barber hosts against a live character, so what the creator offers and what a barber can later change are the same set by construction.
---@class marauth.create.step.grooming : marauth.create.step
local PANEL = {}

PANEL.framing = "head"

--- Builds the shared grooming block and the note shown when the chosen model offers nothing to style.
---@realm client
function PANEL:Build()
    self.grooming = vgui.Create("marauth.create.grooming", self)
    self.grooming:Dock(TOP)
    self.grooming:SetOnChange(function(style) self:ApplyStyle(style) end)

    self.note = vgui.Create("marauth.text", self)
    self.note:Dock(TOP)
    self.note:SetFont("marauth.ui.body")
    self.note:SetTextColor(MARAUTH_COLOR_WHITE_60)
    self.note:SetText(marauth.language:Get("character.grooming.none"))
    self.note:SetWrap(true)
    self.note:SetAutoStretchVertical(true)
    self.note:SetVisible(false)
end

--- Points the grooming block at the session and hides it entirely on a model carrying neither a hair nor a beard bodygroup, where every row would be empty.
---@realm client
function PANEL:Refresh()
    local session = self:GetSession()
    if ( !istable(session) ) then return end

    self.grooming:SetContext(session, {
        hair = session.hair,
        beard = session.beard,
        hairColor = session.hairColor,
    })

    local bAnything = marauth.create:CanShowHair(session) or marauth.create:CanShowBeard(session)

    self.grooming:SetVisible(bAnything)
    self.note:SetVisible(!bAnything)

    self:InvalidateLayout()
end

--- Writes a style the block reported back into the session. Routed through `Commit` like every other edit, so the mannequin and the tiles are re-dressed from one place.
---@realm client
---@param style table `{ hair, beard, hairColor }`.
function PANEL:ApplyStyle(style)
    self:Commit(function(session)
        session.hair = style.hair
        session.beard = style.beard
        session.hairColor = style.hairColor
    end)
end

vgui.Register("marauth.create.step.grooming", PANEL, "marauth.create.step")

marauth.create:RegisterStep({
    id = "grooming",
    order = 20,
    panel = "marauth.create.step.grooming",
    title = "@character.grooming.hair",
    IsAvailable = function(session)
        if ( !istable(session) ) then return true end

        local faction = marauth.create:GetFaction(session)

        return !( istable(faction) and faction.bNoGrooming )
    end,
})
