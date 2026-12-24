// Light on glass. Everything on the layer throws a soft bloom onto the surface around it, faint scanlines
// run through it and a slow band sweeps down the image. Nothing here moves a point on screen, so a painter
// anchored to a world position can use this layer without sliding off what it labels.
//
// The bloom comes from a second texture rather than from taps in this shader. Sparse taps turn a thin line
// into a row of ghosts, and hiding those with noise leaves a screen-door grain over everything, so the
// service blurs a half-size copy of the layer first and this only has to add it in. There is deliberately
// no colour split either: alpha comes from one place, so moving red and blue pushes small type and thin
// lines green.
//
// ParamA = bloom strength
// ParamB = scanline strength 0..1
// ParamC = flicker amount 0..1

#include "marauth_hud_common.hlsl"

sampler BloomTex : register(s1);

// How many times the band crosses the screen per second, and how far it reaches either side of its core.
#define SWEEP_RATE 0.11
#define SWEEP_WIDTH 0.09

float4 main(PS_INPUT i) : COLOR
{
    float2 uv = i.uv;

    // Both premultiplied, so the two add as light. The blurred copy keeps no usable alpha, so its own
    // brightest channel stands in for how much of the world it covers.
    float4 sharp = tex2D(HudTex, uv);
    float3 bloom = tex2D(BloomTex, uv).rgb * ParamA;
    float gap = 1.0 - sharp.a;

    float4 col;
    col.a = saturate(sharp.a + max(bloom.r, max(bloom.g, bloom.b)) * gap);
    col.rgb = (sharp.rgb + bloom * gap) / max(col.a, 0.0001);

    float sweep = 1.0 - saturate(abs(uv.y - frac(Time * SWEEP_RATE)) / SWEEP_WIDTH);
    sweep *= sweep;

    col.rgb *= 1.0 + sweep * 0.45 * Intensity;

    float row = frac(uv.y / (TexelSize.y * 3.0));
    col.rgb *= 1.0 - ParamB * 0.5 * (1.0 - abs(row * 2.0 - 1.0));

    // Two incommensurate rates, so the flicker never settles into a visible loop.
    col.a *= 1.0 - ParamC * (0.5 + 0.5 * sin(Time * 43.0) * sin(Time * 97.0));

    return Finish(col, uv, 1.0);
}
