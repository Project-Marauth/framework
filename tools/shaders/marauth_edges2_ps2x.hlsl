// MARAUTH_PS30: built for shader model 3, because it skips flat pixels with a real branch.
//
// Makes hard outer corners of the world look slightly rounded. Not a HUD surface: it reads the scene and
// the engine's depth view, and runs from `marauth.edges`. Only shading changes, so a corner seen against
// the sky keeps its sharp outline.
//
// The lighting is already in the frame, so a rounded normal alone would change nothing. Instead each side
// of a corner is eased toward the colour of the other, and both meet halfway at the edge.
//
// Everything is worked out in view space: x right, y down, z into the screen.
//
//   c0 = (tangent of half the horizontal view angle, the same vertically, pixels one unit covers at a depth of one unit, corner radius in units)
//   c1 = (world up in view space x, y, z, debug 0 off / 1 mask / 2 rounded normal)
//   c2 = (strength 0..1, highlight 0..1, largest radius in pixels, unused)
//   c3 = (1 / width, 1 / height, cosine where a corner starts to count, cosine where it counts fully)
//
// $basetexture is _rt_FullFrameFB. $texture1 is _rt_ResolvedFullFrameDepth, which GShader turns into a
// 32-bit float target: depth / 4000, and exactly 1 in the sky. GShader's rebuilt positions and normals are not
// used, which saves the passes that rebuild them.

sampler SceneTex : register(s0);
sampler DepthTex : register(s1);

const float4 Constants0 : register(c0);
const float4 Constants1 : register(c1);
const float4 Constants2 : register(c2);
const float4 Constants3 : register(c3);

#define HalfView    Constants0.xy
#define Focal       Constants0.z
#define Radius      Constants0.w
#define WorldUp     Constants1.xyz
#define Debug       Constants1.w
#define Strength    Constants2.x
#define Highlight   Constants2.y
#define MaxPixels   Constants2.z
#define Texel       Constants3.xy
#define CosStart    Constants3.z
#define CosFull     Constants3.w

#define PAIRS 4

// Units a depth of one stands for.
#define DEPTH_RANGE 4000.0

// How far past the radius the ring sits, so a corner is still caught between two of its taps.
#define RING_REACH 1.1

// Bend in reciprocal depth, as a share of the pixel's own, below which a pixel is on a flat face.
#define FLAT_LIMIT 0.00003

// How far along the other face a tap may land, in radii, before it is taken for a surface behind.
#define FACE_REACH 8.0

// How much of the texture's own detail gives way right at the edge. Wall textures often end in a dark seam
// there, which would otherwise draw the hard corner straight back in.
#define SEAM_FADE 0.7

// Half of the ring. The other half is the same steps taken backwards.
static const float2 RING[PAIRS] =
{
    float2(1.0, 0.0), float2(0.0, 1.0), float2(0.7071, 0.7071), float2(0.7071, -0.7071)
};

struct PS_INPUT
{
    float2 uv : TEXCOORD0;
};

// The depth target is filtered, and a blend across an edge is a depth that nothing in the scene has. The pixel's
// own coordinate is a texel centre and every step taken from it is a whole number of texels.
float DepthAt(float2 uv)
{
    return tex2Dlod(DepthTex, float4(uv, 0.0, 0.0)).r * DEPTH_RANGE;
}

float3 PositionFrom(float2 uv, float depth)
{
    return float3((uv * 2.0 - 1.0) * HalfView, 1.0) * depth;
}

float3 PositionAt(float2 uv)
{
    return PositionFrom(uv, DepthAt(uv));
}

float InverseDepth(float3 position)
{
    return 1.0 / max(position.z, 0.01);
}

// The slope of the pixel's own face along one screen axis. Reciprocal depth is linear across a flat face, so
// the side whose two steps carry on in a straight line to this pixel is the side that lies on its face.
float3 FaceSlope(float2 uv, float2 stride, float3 position, float inverse)
{
    float3 ahead = PositionAt(uv + stride);
    float3 behind = PositionAt(uv - stride);
    float aheadError = abs(2.0 * InverseDepth(ahead) - InverseDepth(PositionAt(uv + stride * 2.0)) - inverse);
    float behindError = abs(2.0 * InverseDepth(behind) - InverseDepth(PositionAt(uv - stride * 2.0)) - inverse);

    return aheadError < behindError ? ahead - position : position - behind;
}

float3 FacingNormal(float3 across, float3 down, float3 position)
{
    float3 normal = cross(across, down);
    normal /= max(length(normal), 1e-20);

    return dot(normal, position) > 0.0 ? -normal : normal;
}

float4 main(PS_INPUT i) : COLOR
{
    float4 scene = tex2Dlod(SceneTex, float4(i.uv, 0.0, 0.0));
    float4 plain = Debug > 0.5 ? float4(0.0, 0.0, 0.0, 1.0) : float4(scene.rgb, 1.0);

    float2 here = (floor(i.uv / Texel) + 0.5) * Texel;
    float depth = DepthAt(here);
    if (abs(depth - DEPTH_RANGE) < 0.01)
        return plain;

    float inverse = 1.0 / max(depth, 0.01);

    // A corner narrower than a pixel or two would only shimmer, so the effect is gone before that.
    float pixels = Radius * Focal * inverse;
    float fade = saturate((pixels - 1.0) * 0.5);
    if (fade <= 0.0)
        return plain;

    // Up close the ring stops growing, and the radius shrinks with it so its taps still reach the edge.
    float radius = Radius * min(1.0, MaxPixels / pixels);
    pixels = min(pixels, MaxPixels);

    // Reciprocal depth is linear across a flat face, so there the two ends of a pair average out to the middle.
    // That only holds when both are the same whole number of texels away.
    float2 steps[PAIRS];
    float bend = 0.0;

    [unroll]
    for (int p = 0; p < PAIRS; p++)
    {
        steps[p] = floor(RING[p] * pixels * RING_REACH + 0.5) * Texel;
        float ahead = 1.0 / max(DepthAt(here + steps[p]), 0.01);
        float behind = 1.0 / max(DepthAt(here - steps[p]), 0.01);
        bend = max(bend, 2.0 * inverse - ahead - behind);
    }

    [branch]
    if (bend < FLAT_LIMIT * inverse)
        return plain;

    float3 position = PositionFrom(here, depth);
    float2 stride = Texel * clamp(floor(pixels / 6.0), 1.0, 6.0);
    float3 across = FaceSlope(here, float2(stride.x, 0.0), position, inverse);
    float3 down = FaceSlope(here, float2(0.0, stride.y), position, inverse);
    float3 normal = FacingNormal(across, down, position);

    float3 ownColor = scene.rgb;
    float ownWeight = 1.0;
    float3 otherColor = 0.0;
    float otherWeight = 0.0;
    float share = 0.0;
    float3 otherNormal = 0.0;

    [unroll]
    for (int s = 0; s < PAIRS * 2; s++)
    {
        float2 away = s < PAIRS ? steps[s % PAIRS] : -steps[s % PAIRS];
        float2 uv = here + away;
        float3 offset = PositionAt(uv) - position;
        float height = dot(normal, offset);
        float3 tapColor = tex2Dlod(SceneTex, float4(uv, 0.0, 0.0)).rgb;

        [branch]
        if (abs(height) < radius * 0.05)
        {
            ownColor += tapColor;
            ownWeight += 1.0;
        }
        else if (height < 0.0)
        {
            // Step away from this pixel, so the slope of the other face is never read across the edge.
            float2 outward = (away < 0.0 ? -1.0 : 1.0) * stride;
            float3 tapPosition = position + offset;
            float3 tapAcross = PositionAt(uv + float2(outward.x, 0.0)) - tapPosition;
            float3 tapDown = PositionAt(uv + float2(0.0, outward.y)) - tapPosition;
            float3 tapNormal = FacingNormal(tapAcross, tapDown, tapPosition);

            // Where this pixel's face meets the other one, measured along this face.
            float cosine = dot(normal, tapNormal);
            float sine = sqrt(max(1.0 - cosine * cosine, 0.0001));
            float edge = dot(tapNormal, offset) / sine;
            float3 corner = (tapNormal - normal * cosine) / sine * edge;

            float near = edge < -0.05 * radius ? 0.0 : saturate(1.0 - edge / radius);
            float joined = saturate(2.0 - length(offset - corner) / (radius * FACE_REACH * 0.5));
            float sharp = smoothstep(CosStart, CosFull, cosine);
            float2 beyond = uv + outward;
            float onScreen = all(beyond == saturate(beyond)) ? 1.0 : 0.0;
            float weight = near * near * joined * sharp * onScreen;

            otherColor += tapColor * weight;
            otherNormal += tapNormal * weight;
            otherWeight += weight;
            share = max(share, weight);
        }
    }

    if (otherWeight <= 0.0001)
        return plain;

    // Grass, wires and railings have no face of their own around the pixel, and would only sparkle.
    share *= fade * saturate((ownWeight - 1.0) * 0.5);
    ownColor /= ownWeight;
    otherColor /= otherWeight;

    float3 rounded = normalize(lerp(normal, normalize(otherNormal), share * 0.5));

    if (Debug > 1.5)
        return float4(rounded * 0.5 + 0.5, 1.0);

    if (Debug > 0.5)
        return float4(share.xxx, 1.0);

    float3 target = lerp(ownColor, otherColor, share * 0.5);
    float3 gain = clamp((target + 0.004) / (ownColor + 0.004), 0.25, 4.0);
    float3 surface = lerp(scene.rgb, ownColor, share * SEAM_FADE);

    // A worn edge catches a little light, more where it faces up.
    float glint = Highlight * share * share * (0.6 + 0.4 * dot(rounded, WorldUp));

    return float4(lerp(scene.rgb, surface * gain * (1.0 + glint), Strength), 1.0);
}
