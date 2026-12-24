local toDraw3d = {}
local sprites3d = 0

local toDraw2d = {}
local sprites2d = 0

local material = Material("sprites/light_ignorez")

function draw.VectorSprite(position, size, color, constantSize)
    if (!isvector(position)) then
        error("bad argument #1 to draw.DrawVectorSprite (Vector expected, got " .. type(position) .. ")")
    end

    if (!isnumber(size)) then
        error("bad argument #2 to draw.DrawVectorSprite (number expected, got " .. type(size) .. ")")
    end

    if (!IsColor(color)) then
        error("bad argument #3 to draw.DrawVectorSprite (Color expected, got " .. type(color) .. ")")
    end

    local tbl = { position, size, color }

    if (constantSize) then
        sprites2d = sprites2d + 1
        toDraw2d[sprites2d] = tbl
    else
        sprites3d = sprites3d + 1
        toDraw3d[sprites3d] = tbl
    end
end

local render_SetMaterial = render.SetMaterial
local render_DrawSprite = render.DrawSprite
hook.Add("PreDrawEffects", "draw.VectorSprite", function()
    if (sprites3d ~= 0) then
        render_SetMaterial(material)

        for i = 1, sprites3d do
            local info = toDraw3d[i]
            toDraw3d[i] = nil -- Clear the table every frame

            render_DrawSprite(info[1], info[2], info[2], info[3])
        end

        sprites3d = 0
    end
end)

local surface_SetMaterial = surface.SetMaterial
local surface_SetDrawColor = surface.SetDrawColor
local surface_DrawTexturedRect = surface.DrawTexturedRect
hook.Add("DrawOverlay", "draw.VectorSprite", function()
    if (sprites2d ~= 0) then
        surface_SetMaterial(material)

        for i = 1, sprites2d do
            local info = toDraw2d[i]
            toDraw2d[i] = nil

            local pos2d = info[1]:ToScreen()

            if pos2d.visible then
                surface_SetDrawColor(info[3])
                surface_DrawTexturedRect(pos2d.x, pos2d.y, info[2], info[2])
            end
        end

        sprites2d = 0
    end
end)
