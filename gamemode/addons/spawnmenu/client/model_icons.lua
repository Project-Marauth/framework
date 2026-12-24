--- Spawnmenu tiles whose art is a live model preview rather than a rendered material: the Items tab and the lootables category of the Entities tab both build their tiles here.
---@realm client

-- Most model previews that may load their model in one frame. A category can hold hundreds of tiles, and every preview is a `ClientsideModel`; spreading the loads keeps a fast scroll from stalling a frame.
local PREVIEW_LOADS_PER_FRAME = 6

local previewLoadFrame = -1
local previewLoadCount = 0

--- Claims one of this frame's preview loads, so a tile builds its model only when the frame still has budget.
---@realm client
---@return boolean bClaimed True when the caller may load its model this frame.
local function claimPreviewLoad()
    local frame = FrameNumber()
    if ( frame != previewLoadFrame ) then
        previewLoadFrame = frame
        previewLoadCount = 0
    end

    if ( previewLoadCount >= PREVIEW_LOADS_PER_FRAME ) then return false end

    previewLoadCount = previewLoadCount + 1

    return true
end

--- Builds the tile itself: the `ContentIcon` shell every other creation tab uses, with its flat `DImage` swapped for a live `marauth.model`. An item carries a model rather than a rendered `entities/<class>.png`, so there is no material to hand `SetMaterial`: but the base paints whatever sits on `self.Image` by hand from its own `Paint` rather than letting Derma draw it as a child, so replacing that field is the whole substitution and the hover overlay, admin shield and name plate still land on top of the preview instead of under it. The live panel is also what keeps recolourable garments honest: the engine's cached spawn icons are keyed on model, skin and bodygroups with nowhere to carry a material-proxy colour, so thirty tinted variants of one jacket mesh would otherwise all render as the same untinted icon.
---
--- Two details make the swap work. The preview is taken out of the paint walk with `SetPaintedManually` and drawn through `PaintManual`, the documented pair for painting a panel yourself, rather than being hidden the way the `DImage` it replaces was: a hidden panel is skipped by the pass that maintains absolute positions, and `DModelPanel:Paint` resolves its 3D viewport through `LocalToScreen(0, 0)`, so hiding it puts every model somewhere off its own tile and the grid reads as empty. And the `PaintAt` the base calls is `DImage`'s own destination-rect blit, which a model panel has no equivalent for, so it answers by drawing itself where it already sits: the preview is parented at exactly the rect the base asks for, bar the few-pixel inward nudge applied while the tile is held down, and chasing that would mean moving the panel mid-`Paint` and reading back a position that has not been recomputed yet.
---
--- The model is built on the tile's first paint, through `loadPreview`, because painting only reaches tiles in view: a category of hundreds of tiles then creates only the few dozen models on screen instead of one per tile the moment it opens.
---@realm client
---@param container Panel|nil The `ContentContainer` the tile is added to.
---@param contentType string Content type the tile reports, as registered with `spawnmenu.AddContentType`.
---@param obj table Icon descriptor carrying `spawnname`, `nicename` and `admin`.
---@param loadPreview function Called once with the `marauth.model` preview to set its model and camera.
---@return Panel icon The built tile.
function marauth.spawnmenu:CreateModelContentIcon(container, contentType, obj, loadPreview)
    local icon = vgui.Create("ContentIcon", container)
    icon:SetContentType(contentType)
    icon:SetSpawnName(obj.spawnname)
    icon:SetName(obj.nicename or obj.spawnname)
    icon:SetAdminOnly(obj.admin)

    local x, y = icon.Image:GetPos()
    local width, height = icon.Image:GetSize()
    icon.Image:Remove()

    local preview = icon:Add("marauth.model")
    preview:SetPos(x, y)
    preview:SetSize(width, height)

    preview:SetPaintedManually(true)
    preview:SetStatic(true)

    preview.PaintAt = function(panel)
        if ( !panel.bLoaded ) then
            if ( !claimPreviewLoad() ) then return end

            panel.bLoaded = true
            loadPreview(panel)
        end

        panel:PaintManual()
    end

    icon.Image = preview

    return icon
end
