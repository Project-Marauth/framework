// Projected hologram: a surface wrapped toward the viewer, chromatic fringing that opens up toward the
// edges the way a cheap projection does, a bright band sweeping down the image, fine scanlines, and an
// unsteady flicker on the alpha so the whole thing reads as projected light rather than as a panel.
//
// ParamA = chromatic fringe in pixels at the screen edge
// ParamB = sweep speed in sweeps per second
// ParamC = sweep brightness 0..1
// ParamD = scanline strength 0..1
// ParamE = flicker amount 0..1

#include "marauth_hud_common.hlsl"

float4 main(PS_INPUT i) : COLOR
{
    float2 uv = CurveUV(i.uv, Curvature, Aspect);
    float mask = InsideMask(uv);

    float2 fringe = (i.uv - 0.5) * 2.0 * ParamA * TexelSize;

    float4 col = SampleHud(uv);
    col.r = SampleHud(uv - fringe).r;
    col.b = SampleHud(uv + fringe).b;

    // A soft band travelling top to bottom. Squaring the falloff keeps its core tight and its tail long.
    float sweep = 1.0 - saturate(abs(uv.y - frac(Time * ParamB)) / 0.08);
    sweep *= sweep;

    col.rgb *= 1.0 + sweep * ParamC;
    col.a = saturate(col.a * (1.0 + sweep * ParamC * 0.5));

    float row = frac(uv.y / (TexelSize.y * 3.0));
    col.rgb *= 1.0 - ParamD * 0.5 * (1.0 - abs(row * 2.0 - 1.0));

    // Two incommensurate rates, so the flicker never settles into a visible loop.
    col.a *= 1.0 - ParamE * (0.5 + 0.5 * sin(Time * 43.0) * sin(Time * 97.0));

    return Finish(col, i.uv, mask);
}
