// Failing display: a curved surface interrupted by bursts of horizontal tearing and colour separation.
// Time is quantised into steps; each step rolls once for whether a burst is running, and every band of
// rows draws its own tear offset for that step, so the picture holds still between bursts instead of
// shimmering constantly.
//
// ParamA = tear reach in pixels
// ParamB = burst chance per step 0..1
// ParamC = band height in pixels
// ParamD = colour split in pixels during a burst
// ParamE = steps per second

#include "marauth_hud_common.hlsl"

float Hash(float2 p)
{
    return frac(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453);
}

float4 main(PS_INPUT i) : COLOR
{
    float2 uv = CurveUV(i.uv, Curvature, Aspect);
    float mask = InsideMask(uv);

    float stepIndex = floor(Time * ParamE);
    float burst = step(1.0 - ParamB, Hash(float2(stepIndex, 0.37)));

    float band = floor(uv.y / (TexelSize.y * max(ParamC, 1.0)));
    float noise = Hash(float2(band, stepIndex)) - 0.5;

    float2 tear = float2(noise * ParamA * TexelSize.x * burst, 0.0);
    float2 split = float2(ParamD * TexelSize.x * burst, 0.0);

    float4 col = SampleHud(uv + tear);
    col.r = SampleHud(uv + tear - split).r;
    col.b = SampleHud(uv + tear + split).b;

    return Finish(col, i.uv, mask * InsideMask(uv + tear));
}
