// Cylindrical surface: bent around a vertical axis only, the way a wraparound monitor is. Columns keep
// their vertical spacing while the sides push toward the viewer, and rows near the sides grow with them
// so the top and bottom edges read as the rim of a canopy rather than as two straight lines.
//
// ParamA = rise, how much the rows near the sides grow relative to the horizontal bend, 0..1.

#include "marauth_hud_common.hlsl"

float4 main(PS_INPUT i) : COLOR
{
    float k = Curvature;
    float rise = ParamA;

    float2 p = i.uv * 2.0 - 1.0;
    float x2 = p.x * p.x;

    // Both bends are zero on the centre line, which is what leaves the middle of the screen at its
    // true scale. Scaling the horizontal term back out to pin the side edges was the obvious next
    // step and the wrong one: it is a horizontal-only multiply, so it stretched every element on the
    // screen, the centred ones included. Wrapping a flat image onto a cylinder costs the outer
    // fraction of its width, and paying that at the sides beats paying it everywhere.
    float2 warped;
    warped.x = p.x * (1.0 + k * x2);
    warped.y = p.y * (1.0 + k * rise * Aspect * Aspect * x2);

    float2 uv = warped * 0.5 + 0.5;
    float4 col = SampleHud(uv);

    return Finish(col, i.uv, InsideMask(uv));
}
