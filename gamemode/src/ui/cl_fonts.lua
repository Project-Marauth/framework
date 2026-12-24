---@class marauth.fonts
--- Thin wrapper around `surface.CreateFont` that registers the gamemode's named fonts with a consistent baseline (height-scaled size, antialiasing on). Every framework UI font is declared here so style names stay in one place.
---@field stored table<string, marauth.fonts.spec> Every declared font, keyed by name, holding its unscaled spec.
---@field generation number Increments whenever a font is registered or rebuilt. Code that caches text measurements across frames compares it, because a font rebuilt for a new resolution measures differently under the same name.
marauth.fonts = marauth.fonts or {}
marauth.fonts.stored = marauth.fonts.stored or {}
marauth.fonts.generation = marauth.fonts.generation or 0

---@class marauth.fonts.spec
--- The unscaled declaration of one font, kept so it can be rebuilt at a new resolution.
---@field font string Source font face name.
---@field size number Base height before `ScreenScaleH`.
---@field additional? table Extra `surface.CreateFont` fields merged over the defaults.
---@field bLive boolean True once the font has been registered with the engine.

--- Registers one stored spec against the current resolution. Scaling happens here rather than at declaration, because `surface.CreateFont` bakes the pixel height in and the resolution can change afterwards.
---@realm client
---@param name string Font identifier.
---@param spec marauth.fonts.spec The spec to register.
local function RegisterFont(name, spec)
    local data = {
        font = spec.font,
        size = ScreenScaleH(spec.size),
        antialias = true,
        extended = true,
    }

    if ( spec.additional ) then
        for key, value in pairs(spec.additional) do
            data[key] = value
        end
    end

    surface.CreateFont(name, data)

    spec.bLive = true
    marauth.fonts.generation = marauth.fonts.generation + 1
end

--- Declares a font and registers it immediately. `size` is run through `ScreenScaleH` so fonts stay resolution-independent; antialiasing is on by default, and so is `extended`, which lets translated text draw letters beyond Latin-1 (Polish, Turkish, Cyrillic). The spec is kept so the font can be rebuilt when the resolution changes.
---@realm client
---@param name string Unique font identifier used at draw time (e.g. "marauth.chat.text").
---@param font string Source font face name (e.g. "DIN Pro Bold").
---@param size number Base height, scaled via `ScreenScaleH` before creation.
---@param additional? table Extra `surface.CreateFont` fields (e.g. `italic`, `weight`, `blursize`) merged over the defaults.
function marauth.fonts:Create(name, font, size, additional)
    local spec = { font = font, size = size, additional = additional, bLive = false }
    self.stored[name] = spec

    RegisterFont(name, spec)
end

--- Declares a font without registering it, for faces used only by a panel that is not on screen at load. The owning panel calls `Ensure` before it draws; a font drawn before then silently falls back to the engine default.
---@realm client
---@param name string Unique font identifier used at draw time.
---@param font string Source font face name.
---@param size number Base height, scaled via `ScreenScaleH` at registration.
---@param additional? table Extra `surface.CreateFont` fields merged over the defaults.
function marauth.fonts:Register(name, font, size, additional)
    self.stored[name] = { font = font, size = size, additional = additional, bLive = false }
end

--- Registers a declared font if it is not registered yet. Cheap and idempotent, so a panel can call it unconditionally in its `Init`.
---@realm client
---@param name string Font identifier declared via `Create` or `Register`.
---@return boolean bReady True when the font is registered, false when no such font was declared.
function marauth.fonts:Ensure(name)
    local spec = self.stored[name]
    if ( !spec ) then return false end
    if ( spec.bLive ) then return true end

    RegisterFont(name, spec)

    return true
end

--- Rebuilds every registered font against the current resolution. Without this, fonts keep the pixel size they were created with after a resolution change or a switch to windowed mode, until the game restarts.
---@realm client
function marauth.fonts:Refresh()
    for name, spec in pairs(self.stored) do
        if ( spec.bLive ) then
            RegisterFont(name, spec)
        end
    end
end

-- Deferred by a frame because `ScreenScaleH` reads the cached `ScrH`, which another `OnScreenSizeChanged` handler (`src/external/cl_scrcache.lua`) refreshes in no guaranteed order.
hook.Add("OnScreenSizeChanged", "marauth.fonts.resize", function()
    timer.Simple(0, function()
        marauth.fonts:Refresh()
    end)
end)

-- General interface faces.
marauth.fonts:Create("marauth.text", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.main.button", "DIN Pro Bold", 6, { italic = true })
marauth.fonts:Create("marauth.ui.action", "DIN Pro Medium", 6)
marauth.fonts:Create("marauth.ui.header", "DIN Pro Bold", 7)
marauth.fonts:Create("marauth.ui.body", "DIN Pro Medium", 7)
marauth.fonts:Create("marauth.ui.caption", "DIN Pro Medium", 5)

-- The menu kit's type scale (`src/ui/kit/`). Every kit page draws from these faces only, which keeps the Help, Admin and Tutorials tabs reading as one screen.
marauth.fonts:Create("marauth.kit.display", "DIN Pro Bold", 15)
marauth.fonts:Create("marauth.kit.title", "DIN Pro Bold", 10)
marauth.fonts:Create("marauth.kit.section", "DIN Pro Bold", 7)
marauth.fonts:Create("marauth.kit.nav", "DIN Pro Medium", 7)
marauth.fonts:Create("marauth.kit.button", "DIN Pro Medium", 6)
marauth.fonts:Create("marauth.kit.body", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.kit.strong", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.kit.small", "DIN Pro Regular", 7)
marauth.fonts:Create("marauth.kit.meta", "DIN Pro Medium", 6)
marauth.fonts:Create("marauth.kit.quote", "DIN Pro Light", 11, { italic = true })
marauth.fonts:Create("marauth.kit.ghost", "DIN Pro Bold", 18)
marauth.fonts:Create("marauth.kit.numeral", "DIN Pro Light", 24)

-- Main menu: the landing options and the oversized character name on the selection stage.
marauth.fonts:Create("marauth.main.option", "DIN Pro Bold", 11)
marauth.fonts:Create("marauth.main.display", "DIN Pro Bold", 26)
marauth.fonts:Create("marauth.main.numeral", "DIN Pro Light", 12)

-- Character creation.
marauth.fonts:Create("marauth.create.title", "DIN Pro Bold", 48)
marauth.fonts:Create("marauth.create.header", "DIN Pro Bold", 14)
marauth.fonts:Create("marauth.create.body", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.create.entry", "DIN Pro Medium", 16)
marauth.fonts:Create("marauth.create.icon", "DIN Pro Black", 24)
marauth.fonts:Create("marauth.create.name", "DIN Pro Medium", 22, { italic = true })
marauth.fonts:Create("marauth.create.subtext", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.create.step", "DIN Pro Bold", 7)
marauth.fonts:Create("marauth.create.step.ghost", "DIN Pro Bold", 16)
marauth.fonts:Create("marauth.create.reason", "DIN Pro Medium", 6)

-- Character selection.
marauth.fonts:Create("marauth.select.title", "DIN Pro Bold", 20)
marauth.fonts:Create("marauth.select.ghost", "DIN Pro Bold", 26)
marauth.fonts:Create("marauth.select.name", "DIN Pro Bold", 9)
marauth.fonts:Create("marauth.select.subtext", "DIN Pro Regular", 6)
marauth.fonts:Create("marauth.select.preview.name", "DIN Pro Bold", 20, { italic = true })
marauth.fonts:Create("marauth.select.preview.meta", "DIN Pro Medium", 7)
marauth.fonts:Create("marauth.select.confirm.title", "DIN Pro Bold", 12)
marauth.fonts:Create("marauth.select.confirm.body", "DIN Pro Regular", 8)

-- Scoreboard.
marauth.fonts:Create("marauth.scoreboard.nav", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.scoreboard.name", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.scoreboard.role", "DIN Pro Bold", 8, { blursize = 1 })
marauth.fonts:Create("marauth.scoreboard.ping", "DIN Pro Light", 8)
marauth.fonts:Create("marauth.scoreboard.version", "DIN Pro Regular", 6)

-- F1 tab menu.
marauth.fonts:Create("marauth.tab.name", "DIN Pro Bold", 16)
marauth.fonts:Create("marauth.tab.title", "DIN Pro Bold", 16)
marauth.fonts:Create("marauth.tab.faction", "DIN Pro Medium", 10)
marauth.fonts:Create("marauth.tab.close", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.tab.heading", "DIN Pro Bold", 13)
marauth.fonts:Create("marauth.tab.dial", "DIN Pro Light", 9)

-- Inventory.
marauth.fonts:Create("marauth.inventory.label", "DIN Pro Medium", 4.75)
marauth.fonts:Create("marauth.inventory.count", "DIN Pro Regular", 6)

-- HUD, voice and nameplates.
marauth.fonts:Create("marauth.hud.use", "DIN Pro Light", 11, { weight = 100 })
marauth.fonts:Create("marauth.hud.interaction", "DIN Pro Medium", 9, { italic = true })
marauth.fonts:Create("marauth.hud.interaction.timer", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.voice.label", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.nameplate.name", "DIN Pro Bold", 14)
marauth.fonts:Create("marauth.nameplate.faction", "DIN Pro Regular", 8)

-- Chat box.
marauth.fonts:Create("marauth.chat.text", "DIN Pro Regular", 9)
marauth.fonts:Create("marauth.chat.text.bold", "DIN Pro Bold", 9)
marauth.fonts:Create("marauth.chat.text.italic", "DIN Pro Regular", 9, { italic = true })
marauth.fonts:Create("marauth.chat.text.bold.italic", "DIN Pro Bold", 9, { italic = true })
marauth.fonts:Create("marauth.chat.small", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.chat.small.bold", "DIN Pro Bold", 8)
marauth.fonts:Create("marauth.chat.small.italic", "DIN Pro Regular", 8, { italic = true })
marauth.fonts:Create("marauth.chat.small.bold.italic", "DIN Pro Bold", 8, { italic = true })
marauth.fonts:Create("marauth.chat.command.desc", "DIN Pro Regular", 7)
marauth.fonts:Create("marauth.chat.command.meta", "DIN Pro Medium", 6)
marauth.fonts:Create("marauth.chat.overhead", "DIN Pro Medium", 8)
marauth.fonts:Create("marauth.chat.overhead.shadow", "DIN Pro Medium", 8, { blursize = 3 })
marauth.fonts:Create("marauth.chat.overhead.bold", "DIN Pro Bold", 8)
marauth.fonts:Create("marauth.chat.overhead.bold.shadow", "DIN Pro Bold", 8, { blursize = 3 })
marauth.fonts:Create("marauth.chat.overhead.italic", "DIN Pro Medium", 8, { italic = true })
marauth.fonts:Create("marauth.chat.overhead.italic.shadow", "DIN Pro Medium", 8, { italic = true, blursize = 3 })

-- Director tools.
marauth.fonts:Create("marauth.director.title", "DIN Pro Bold", 7)
marauth.fonts:Create("marauth.director.body", "DIN Pro Regular", 5)
marauth.fonts:Create("marauth.director.subtitle", "DIN Pro Medium", 6, { italic = true })
marauth.fonts:Create("marauth.director.timeline", "DIN Pro Regular", 5)

-- Quiz panel.
marauth.fonts:Create("marauth.quiz.headline", "DIN Pro Black", 24)
marauth.fonts:Create("marauth.quiz.question", "DIN Pro Medium", 14)
marauth.fonts:Create("marauth.quiz.choice", "DIN Pro Regular", 10)
marauth.fonts:Create("marauth.quiz.body", "DIN Pro Regular", 9)
marauth.fonts:Create("marauth.quiz.caption", "DIN Pro Bold", 6)
marauth.fonts:Create("marauth.quiz.key", "DIN Pro Bold", 7)
marauth.fonts:Create("marauth.quiz.timer", "DIN Pro Medium", 10)
marauth.fonts:Create("marauth.quiz.stat", "DIN Pro Light", 30, { weight = 300 })
marauth.fonts:Create("marauth.quiz.score", "DIN Pro Light", 40, { weight = 300 })
marauth.fonts:Create("marauth.quiz.ghost", "DIN Pro Light", 110, { weight = 300 })
marauth.fonts:Create("marauth.quiz.glyph", "DIN Pro Medium", 12)

-- World markers.
marauth.fonts:Create("marauth.marker.title", "DIN Pro Black", 5)
marauth.fonts:Create("marauth.marker.subtitle", "DIN Pro Regular", 4)

-- Tooltips.
marauth.fonts:Create("marauth.tooltip.title", "DIN Pro Bold", 14)
marauth.fonts:Create("marauth.tooltip.body", "DIN Pro Regular", 8)
marauth.fonts:Create("marauth.tooltip.detail", "DIN Pro Bold", 8)
