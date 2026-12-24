# HUD surface shaders

The HLSL sources behind `marauth.hud`. Each `*_ps2x.hlsl` here compiles to one `.vcs` in
`content/shaders/fxc/`, which is the name a shader definition passes as `pixshader`.

`marauth_eyelids2_ps2x.hlsl` is the exception: it is not a HUD surface. `marauth_eyelids_ps2x.hlsl` is its first version, kept compiled for clients whose Workshop content predates the second. It reads the framebuffer, runs from
`RenderScreenspaceEffects` through `marauth.exhaustion`, and declares its own constants in its header.

`marauth_edges2_ps2x.hlsl` is not a HUD surface either. It rounds the look of hard corners from the engine's
depth view, through `marauth.edges`. It contains the marker `MARAUTH_PS30`, which makes the build
script compile it for shader model 3, and is drawn with its own vertex shader, `marauth_edges_vs2x.hlsl`.

## Building

```powershell
.\tools\shaders\build_shaders.ps1                       # all of them
.\tools\shaders\build_shaders.ps1 -Name marauth_hud_crt  # just one
.\tools\shaders\build_shaders.ps1 -NoInstall             # compile without installing
```

The script compiles every source, fails loudly if any of them produced no output, and copies the
results into `content/shaders/fxc/`. Commit both the source and the compiled `.vcs`: the compiler is
Windows-only and nobody should need it to run a server.

## Adding a shader

1. Copy an existing `*_ps2x.hlsl`. Keep the `_ps2x` suffix - the compiler substitutes the shader model
   for the `2x`, so `foo_ps2x.hlsl` becomes `foo_ps20b.vcs`.
2. `#include "marauth_hud_common.hlsl"` and read your inputs through the named defines it declares
   rather than by register, so a constant that moves only moves in one place.
3. End with `Finish(col, i.uv, mask)` so the shader honours the layer's tint and edge fade.
4. Build, then register it from Lua with `marauth.hud:RegisterShader` and bind a layer to it. See
   [.claude/hud-shaders.md](../../.claude/hud-shaders.md).

## Geometry rules

The shared `CurveUV` bends each axis by the other axis. Its bend weights are
`(1, aspect * aspect) / (1 + aspect * aspect)`, keeping curvature bounded on wide and portrait displays.
A uniform fit scale brings the whole source HUD inside the screen, including its corners, while
preserving the centre's proportions. Curved outer edges can leave transparent space over the world.
Pinning only the four edge midpoints is insufficient: negative curvature still crops corner text.

Screen-space radius calculations must also account for aspect ratio.

The local-only `warp_probe.py` is excluded from Git and requires an existing development copy. It replays the warp math in numpy and reports exactly that: where each screen edge lands in
the source, what fraction of the screen samples off it, and the local x/y scale ratio (1.0 means circles
stay circles). Run it before and after touching any warp, and keep the rejected radial formulation in it
as the counter-example.

```powershell
python tools/shaders/warp_probe.py
```

## Constraints worth knowing

- **Shader model 2.0b.** No dynamic branching: an `if` is either flattened or rejected, and loops must
  be unrolled. Select with `step`, `lerp` and `saturate`. The budget is roughly 64 ALU instructions,
  four textures and sixteen float constants, and all sixteen constants are already spoken for by the
  layout in `marauth_hud_common.hlsl`.
- **No mips on the surface target**, so `tex2D` is the only sampler call available. `tex2Dlod` and the
  gradient variants are not.
- `line` is a reserved word in HLSL. Naming a variable that is a confusing compile error.
- The compiler reports a failed compile on stderr and still exits 0. The build script therefore checks
  for the output file rather than the exit code, and anything else driving the compiler should too.

## Toolchain

`bin/ShaderCompile.exe` is [SCell555/ShaderCompile](https://github.com/SCell555/ShaderCompile), a
standalone reimplementation of Valve's shader compiler that needs neither the Source SDK nor the DirectX
SDK. It is **not** Valve's bundled `shadercompile.exe`, which is the distributed render-farm tool and
will not work here.

## Distribution

Garry's Mod loads a custom `.vcs` from the game folder, from a folder addon, from the `content/`
directory of the gamemode being played and from mounted Workshop items. `content/` ships as this repo's
Workshop content item, and `shaders/fxc/*.vcs` is on the addon whitelist `gmad` enforces, so the
compiled shaders survive packing.

The client still checks, because a file being mounted does not mean the engine can load it: the
download folder and a `content/` directory in a gamemode folder that is not named after the gamemode
being played are readable from Lua and invisible to the shader loader, and a material bound to such a
shader puts nothing on screen. `marauth.hud:ResolveShader` returns the name a material should pass as `$pixshader`: the
shader's own when the engine can load it, otherwise a copy it mounts from the data folder under a name
carrying the file's checksum. A shader the client cannot draw through at all falls back to an unshaded
HUD and logs one warning naming the file.

The engine keeps the first shader it loads under a name until the game is closed. After rebuilding a
shader, restart the game to see it.
