// Curved surface, and nothing else. One shader backs both the `curve` and `barrel` registrations: the
// sign of the curvature constant is the only difference between wrapping the surface toward the viewer
// and bulging it away.

#include "marauth_hud_common.hlsl"

float4 main(PS_INPUT i) : COLOR
{
    float2 uv = CurveUV(i.uv, Curvature, Aspect);
    float4 col = SampleHud(uv);

    return Finish(col, i.uv, InsideMask(uv));
}
