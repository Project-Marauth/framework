# UI and HUD

Generic UI pieces (fonts, colors, base buttons) live in the shared UI folder, `src/ui/`. A panel that belongs to one subsystem lives next to it as a `cl_ui*.lua` file, so the inventory tab sits with the inventory service.

## Fonts

Fonts are registered centrally in `src/ui/cl_fonts.lua` under names shaped `"marauth.<context>.<style>"`, such as `"marauth.main.button"`, `"marauth.ui.body"` or `"marauth.hud.use"`. The face is DIN Pro. Font sizes go through `ScreenScaleH`, while all layout (widths, heights, margins, gaps) uses `ScreenScale`. To add a font, add a `marauth.fonts:Create(name, face, size)` line to that file. Never call `surface.CreateFont` inside a panel.

## Colors

The palette in `src/ui/sh_colors.lua` defines `MARAUTH_COLOR_*` constants:

- Base: `MARAUTH_COLOR_WHITE`, `MARAUTH_COLOR_BLACK`, and named colors such as `MARAUTH_COLOR_GRAY`.
- Opacity variants: `MARAUTH_COLOR_WHITE_20`, `MARAUTH_COLOR_BLACK_80` and the other steps.
- Status: `MARAUTH_COLOR_ERROR`, `_SUCCESS`, `_INFO`, `_WARNING`.

Use the constants. To fade one, write `ColorAlpha(MARAUTH_COLOR_WHITE, 60)`, not an inline `Color(255, 255, 255, 127)`.

## Panels

- Register panels with `vgui.Register` on a Derma base such as `DFrame`.
- Put behavior in named methods such as `PANEL:StartSequence()`, not in anonymous callbacks spread through hooks and timers.
- Clean up panel-scoped timers in `PANEL:OnRemove`. A timer that fires into a removed panel is a common crash.

```lua
local PANEL = {}

function PANEL:Init()
    self:SetTitle("")
end

vgui.Register("marauth.myschema.mypanel", PANEL, "DFrame")
```

A panel scoped to one subsystem or addon stays with it. Only generic pieces such as buttons, tabs, the palette and fonts belong in `src/ui/`. Shared sound, model and material paths go in the shared UI files, not hardcoded per panel.

## Menu tabs

The F1 tabs (Help, Admin, Tutorials, Settings and Progression) are built from `marauth.kit`, so they share one sub-tab strip, one type scale, one set of buttons and rows, and one motion language. Build new tab UI from these pieces, not raw Derma. The main parts are `marauth.kit.shell` (the sub-tab strip and pages in one centred column), `marauth.kit.page` (a scrolling page with builders such as `Section`, `Row` and `Action`), `marauth.kit.split` (a list beside a detail that folds to one column when narrow) and the controls and dialogs such as `kit.Modal` and `kit.Confirm`. The full reference is in the repo's `.claude/menu-kit.md`.

## HUD layers

The HUD can be drawn through pixel shaders. A **layer** is a named slice of the HUD bound to a shader. Everything painted on its event goes to an offscreen target and comes back through the shader. The schema picks the shader. The only player setting is `hud.effects`, which turns shading off for performance.

Two layers come with the framework, both unshaded: `hud` (event `HUDPaintShaded`, above the 3D scene and below VGUI) and `overlay` (event `PostRenderShaded`, above all VGUI). Style one with `marauth.hud:SetLayerShader("hud", "curve", { intensity = 0.4, edgeFade = 0.2 })`.

### Adding a layer

Register the layer, then paint on its event:

```lua
marauth.hud:RegisterLayer("visor", {
    event  = "HUDPaintVisor",
    shader = "crt",
    order  = 50
})

function ADDON:HUDPaintVisor()
    local client = marauth.client
    if ( !marauth.util:IsValidPlayer(client) ) then return end

    draw.SimpleText(client:Nick(), "marauth.hud.use", ScreenScale(16), ScreenScale(16), MARAUTH_COLOR_WHITE)
end
```

Layers draw in ascending `order` (default 100). Other options are `intensity`, `edgeFade`, `tint`, `params` and `enabled`. Painters can use `GM:`, `ADDON:` or `hook.Add`. Every layer's event fires each frame, shaded or not, so a painter never checks the mode. A layer bound to `none` costs nothing.

### What to leave unshaded

Two kinds of drawing break inside a layer, and both break quietly:

- Anything anchored to a world position. A shader moves screen points, so a `ToScreen` marker drifts off its target. Nameplates, ESP and the typing indicator stay on the ordinary hooks, and so does the crosshair, which marks where a shot lands.
- Anything that reads the screen. RNDX `:Blur()` copies whatever target is bound, so inside a layer it returns the half-drawn HUD and a frosted backdrop comes out black. Code that blurs the screen, samples `_rt_FullFrameFB` or calls `render.UpdateScreenEffectTexture` stays on the unshaded hooks.

Everything else that is screen-anchored decoration belongs on a layer.

### Overriding per frame

`AdjustHUDLayer` runs for each layer before it draws and can rewrite its look for that frame:

```lua
hook.Add("AdjustHUDLayer", "myschema.wounded", function(layer, state)
    if ( layer.id != "hud" or !marauth.client:IsWounded() ) then return end

    state.definition = "glitch"
    state.intensity = 0.8
end)
```

### Shipped shaders

- `none`: straight to the screen, with no render target and no cost.
- `curve`: the surface wraps toward the viewer, with the edges leaning in.
- `barrel`: bulges away like a picture tube, rounding the corners.
- `cylinder`: bent around a vertical axis only, so columns stay level.
- `crt`: bulged glass with scanlines, side convergence error and a mains flicker.
- `hologram`: chromatic fringing, a sweeping band and an unsteady flicker.
- `glass`: bloom, faint scanlines and a slow sweep on flat glass. It moves nothing, so world-anchored painters can use it.
- `glitch`: a curved surface with bursts of tearing and color separation.
- `focus`: sharp in the middle, falling out of focus toward the edges.

### Adding your own shader

Write the HLSL as `<name>_ps2x.hlsl` in `tools/shaders/`, include the shared header, then run `tools/shaders/build_shaders.ps1`, which installs the compiled `.vcs` files into `content/shaders/fxc/`. Register it with `marauth.hud:RegisterShader(id, { name, description, pixshader, curvature, params })`, then bind a layer to its id with `SetLayerShader`. `curvature` is the signed warp at full intensity, clamped to ±0.35: negative wraps toward the viewer, positive bulges away.

### Shipping the compiled shaders

The engine loads a custom `.vcs` only from the game folder, a folder addon, the `content/` folder of the gamemode being played, or a mounted Workshop item. Build materials from `marauth.hud:ResolveShader(pixshader)`, which returns a name the engine can load, mounting a checksummed copy when it must. A shader that cannot draw at all leaves its layer unshaded and logs one warning.
