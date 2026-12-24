---@class marauth.glyph
--- Interface glyphs: one family of stroked line icons (Lucide, ISC licence, plus framework-drawn weapon, gear and apparel marks on the same 24 unit grid), shipped as white masks under `materials/marauth/glyphs/` and tinted at draw time. Buttons, slots, captions and readouts draw from here so every icon in the menu shares one weight and one grid; identity marks such as faction emblems stay as drawn. The source SVGs and the renderer live in `tools/glyphs`.
---@field cache table<string, IMaterial|false> Resolved materials by glyph name; false marks a glyph whose texture did not load, so it is not looked up again every frame.
marauth.glyph = marauth.glyph or {}
marauth.glyph.cache = marauth.glyph.cache or {}

--- Folder the glyph masks live in, relative to `materials/`.
MARAUTH_GLYPH_FOLDER = "marauth/glyphs/"

--- Returns a glyph's material, or nil when the texture is missing (for example on a client whose Workshop copy predates the glyph). The answer is cached either way.
---@realm client
---@param name string Glyph name, such as "backpack".
---@return IMaterial|nil material
function marauth.glyph:Get(name)
    if ( !isstring(name) or name == "" ) then return nil end

    local cached = self.cache[name]
    if ( cached != nil ) then return cached or nil end

    local material = Material(MARAUTH_GLYPH_FOLDER .. name .. ".png", "smooth mips")
    if ( !material or material:IsError() ) then
        self.cache[name] = false
        return nil
    end

    self.cache[name] = material

    return material
end

--- Whether a glyph's texture is available.
---@realm client
---@param name string
---@return boolean bAvailable
function marauth.glyph:Has(name)
    return self:Get(name) != nil
end

--- Draws a glyph into a square, tinted. When the glyph is missing and a fallback material is given, the fallback is drawn slightly smaller in its place, which is how a tab keeps its old filled icon on a client that has not downloaded the new glyphs yet.
---@realm client
---@param name string Glyph name.
---@param x number Left edge.
---@param y number Top edge.
---@param size number Side length in pixels.
---@param color Color Tint, alpha included.
---@param fallback? IMaterial Drawn when the glyph is missing.
---@return boolean bDrawn Whether anything was drawn.
function marauth.glyph:Draw(name, x, y, size, color, fallback)
    local material = self:Get(name)

    if ( !material ) then
        if ( !fallback or type(fallback) != "IMaterial" or fallback:IsError() ) then return false end

        local inset = size * 0.12
        material = fallback
        x, y, size = x + inset, y + inset, size - inset * 2
    end

    surface.SetDrawColor(color.r, color.g, color.b, color.a)
    surface.SetMaterial(material)
    surface.DrawTexturedRect(math.floor(x), math.floor(y), math.floor(size), math.floor(size))

    return true
end

--- Draws a glyph centred on a point.
---@realm client
---@param name string Glyph name.
---@param cx number Centre x.
---@param cy number Centre y.
---@param size number Side length in pixels.
---@param color Color Tint, alpha included.
---@param fallback? IMaterial Drawn when the glyph is missing.
---@return boolean bDrawn
function marauth.glyph:DrawCentered(name, cx, cy, size, color, fallback)
    return self:Draw(name, cx - size / 2, cy - size / 2, size, color, fallback)
end

--- Drops every cached lookup, so a glyph that arrived after it was first asked for is found on the next draw.
---@realm client
function marauth.glyph:Flush()
    self.cache = {}
end
