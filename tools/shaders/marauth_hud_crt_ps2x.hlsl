// Cathode ray tube: a bulged glass face, phosphor colour split at the sides, scanlines that follow the
// curved surface instead of the flat screen, and the faint mains flicker of a tube running off AC.
//
// ParamA = scanline strength 0..1
// ParamB = phosphor split in pixels
// ParamC = flicker amount 0..1
// ParamD = scanline period in pixels

#include "marauth_hud_common.hlsl"

float4 main(PS_INPUT i) : COLOR
{
    float2 uv = CurveUV(i.uv, Curvature, Aspect);
    float mask = InsideMask(uv);

    // The split grows toward the sides, which is where a real tube's convergence error lives.
    float2 split = float2(ParamB * TexelSize.x * (i.uv.x - 0.5) * 2.0, 0.0);

    float4 col = SampleHud(uv);
    col.r = SampleHud(uv - split).r;
    col.b = SampleHud(uv + split).b;

    // Measured on the warped coordinate, so the lines bow with the glass rather than staying level.
    float row = frac(uv.y / (TexelSize.y * max(ParamD, 1.0)));
    float scan = abs(row * 2.0 - 1.0);
    col.rgb *= lerp(1.0, scan, ParamA);

    col.rgb *= 1.0 - ParamC * (0.5 + 0.5 * sin(Time * 120.0));

    return Finish(col, i.uv, mask);
}
