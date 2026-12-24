// Depth of field on the surface: a curved display whose middle stays sharp and whose periphery softens,
// the way a lens focused on the centre of a curved panel cannot hold its edges. The blur starts outside
// a sharp central disc and grows quadratically from there.
//
// ParamA = blur radius in pixels at the screen corner
// ParamB = radius of the sharp centre as a fraction of the half diagonal, 0..1

#include "marauth_hud_common.hlsl"

float4 main(PS_INPUT i) : COLOR
{
    float2 uv = CurveUV(i.uv, Curvature, Aspect);
    float mask = InsideMask(uv);

    // Aspect-corrected, so the sharp region is a circle on the screen. Measured in normalised
    // coordinates it would be an ellipse as wide as the screen's aspect ratio, which on 16:9 leaves
    // the top and bottom of the image soft while the sides an equal distance away are still sharp.
    float2 d = (i.uv - 0.5) * 2.0;
    d.x *= Aspect;

    float sharp = saturate(ParamB);
    float dist = saturate((length(d) / sqrt(Aspect * Aspect + 1.0) - sharp) / max(1.0 - sharp, 0.001));
    float2 texel = TexelSize * ParamA * dist * dist;

    // Nine taps, gathered premultiplied so that partly covered pixels average correctly, then divided
    // back out to straight alpha once. Sampling through SampleHud instead would divide each tap by its
    // own alpha and let a nearly empty tap dominate the average.
    float4 sum = tex2D(HudTex, uv) * 0.1667;
    sum += tex2D(HudTex, uv + texel * float2(-1.0,  0.0)) * 0.125;
    sum += tex2D(HudTex, uv + texel * float2( 1.0,  0.0)) * 0.125;
    sum += tex2D(HudTex, uv + texel * float2( 0.0, -1.0)) * 0.125;
    sum += tex2D(HudTex, uv + texel * float2( 0.0,  1.0)) * 0.125;
    sum += tex2D(HudTex, uv + texel * float2(-1.0, -1.0)) * 0.0833;
    sum += tex2D(HudTex, uv + texel * float2( 1.0, -1.0)) * 0.0833;
    sum += tex2D(HudTex, uv + texel * float2(-1.0,  1.0)) * 0.0833;
    sum += tex2D(HudTex, uv + texel * float2( 1.0,  1.0)) * 0.0833;

    sum.rgb /= max(sum.a, 0.0001);

    return Finish(sum, i.uv, mask);
}
