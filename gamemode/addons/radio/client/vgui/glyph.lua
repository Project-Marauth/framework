---@class marauth.radio
--- The walkie-talkie glyph. Drawn from `marauth.render` primitives so it stays sharp at any resolution and needs no shipped asset, matching how the voice panel draws its microphone. Drop a white walkie-talkie PNG at `content/materials/marauth/icons/walkie-talkie.png` and it is used instead: that path resolves to the error material while the file is missing, which is what the fallback keys off.
---@realm client

--- Returns the walkie-talkie material when one has actually been shipped, or nil to fall back to the vector glyph.
---@realm client
---@return IMaterial|nil
function marauth.radio:GetIconMaterial()
    local material = marauth.ui:GetMaterial(MARAUTH_MATERIAL_ICON_WALKIE_TALKIE)
    if ( !material or material:IsError() ) then return nil end

    return material
end

--- Draws the walkie-talkie inside a square box: body, antenna, speaker grille, and a channel knob. `level` lights the grille bars from the top down the way the mic glyph fills its capsule, so the badge reads as active while someone is keyed up.
---@realm client
---@param x number Box left.
---@param y number Box top.
---@param size number Box side length.
---@param color Color Glyph colour; its alpha scales the whole drawing.
---@param level number Grille fill in [0, 1].
function marauth.radio:DrawGlyph(x, y, size, color, level)
    local material = self:GetIconMaterial()
    if ( material ) then
        marauth.render.DrawMaterial(0, x, y, size, size, color, material)
        return
    end

    level = math.Clamp(tonumber(level) or 0, 0, 1)

    local dim = ColorAlpha(color, color.a * 0.35)
    local thickness = math.max(1, size * 0.08)

    local antennaWidth = math.max(1, size * 0.1)
    local antennaX = x + size * 0.24
    local antennaTop = y + size * 0.02

    marauth.render().Rect(antennaX, antennaTop, antennaWidth, size * 0.3)
        :Rad(antennaWidth * 0.5)
        :Color(color)
        :Draw()

    local bodyWidth = size * 0.6
    local bodyHeight = size * 0.74
    local bodyX = x + ( size - bodyWidth ) * 0.5
    local bodyY = y + size - bodyHeight

    marauth.render().Rect(bodyX, bodyY, bodyWidth, bodyHeight)
        :Rad(size * 0.14)
        :Outline(thickness)
        :Color(color)
        :Draw()

    local barWidth = bodyWidth * 0.56
    local barX = bodyX + ( bodyWidth - barWidth ) * 0.5
    local barHeight = math.max(1, size * 0.06)
    local barGap = size * 0.1

    for i = 1, 3 do
        local threshold = ( i - 1 ) / 3

        marauth.render().Rect(barX, bodyY + size * 0.12 + ( i - 1 ) * barGap, barWidth, barHeight)
            :Rad(barHeight * 0.5)
            :Color(level > threshold and color or dim)
            :Draw()
    end

    local knob = size * 0.16

    marauth.render().Circle(bodyX + bodyWidth * 0.5, bodyY + bodyHeight - knob, knob)
        :Color(color)
        :Draw()
end
