-- Presentation only, so it loads in the last tier alongside the other decoration services. Nothing in the framework needs the registries to exist while it boots: `src/hooks/cl_hooks.lua` drives the passes and is included after every service, and the built-in registrations need `marauth.option` (tier "highest") and nothing else.
SYSTEM.tier = "lowest"

---@class marauth.hud
--- The HUD surface. A layer is a named slice of the HUD bound to a pixel shader: everything drawn on that layer's event is painted into an offscreen target and blitted back through the shader, so one part of the HUD can be curved while another is run through a picture tube and a third is left flat. Which shader a layer uses is the developer's decision, not the player's.
---@field shaders table Map of `id -> shader definition`. The catalogue of what a layer may be bound to.
---@field layers table Map of `id -> layer definition`.
---@field passes table Map of pass name (`"hud"` / `"overlay"`) to the array of layer ids in that pass, kept sorted by `order`.
marauth.hud = marauth.hud or {}
marauth.hud.shaders = marauth.hud.shaders or {}
marauth.hud.layers = marauth.hud.layers or {}
marauth.hud.passes = marauth.hud.passes or {}

-- The resolved appearance of the layer being drawn, refilled per layer per frame and offered to the `AdjustHUDLayer` hook before it is used. One reused table rather than one per layer per frame, because this is read in a paint path.
marauth.hud.state = marauth.hud.state or {}
