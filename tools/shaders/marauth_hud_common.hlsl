// Shared declarations for the marauth HUD surface shaders.
//
// Every shader here is a `screenspace_general` pixel shader. The HUD service paints one frame of HUD
// into a render target, binds that target as $basetexture and blits it back to the screen through one
// of these shaders, so a shader's whole job is to decide where on the surface each screen pixel looks
// and how the sample is tinted.
//
// Constant layout, written every frame by `marauth.hud:ApplyConstants`:
//   c0 = (signed curvature, aspect ratio w/h, edge fade 0..1, seconds wrapped to 1000)
//   c1 = (tint r, tint g, tint b, tint a)
//   c2 = (1 / width, 1 / height, intensity 0..1, shader parameter A)
//   c3 = (shader parameter B, C, D, E)
//
// Targets ps_2_0b, which has no dynamic flow control, so every choice is made with step / lerp /
// saturate rather than a branch.

sampler HudTex : register(s0);

const float4 Constants0 : register(c0);
const float4 Constants1 : register(c1);
const float4 Constants2 : register(c2);
const float4 Constants3 : register(c3);

#define Curvature    Constants0.x
#define Aspect       Constants0.y
#define EdgeFadeStr  Constants0.z
#define Time         Constants0.w
#define Tint         Constants1
#define TexelSize    Constants2.xy
#define Intensity    Constants2.z
#define ParamA       Constants2.w
#define ParamB       Constants3.x
#define ParamC       Constants3.y
#define ParamD       Constants3.z
#define ParamE       Constants3.w

struct PS_INPUT
{
    float2 uv    : TEXCOORD0;
    float2 zeros : TEXCOORD1;
    float2 tc2   : TEXCOORD2;
    float4 color : TEXCOORD3;
};

// Cross-axis curvature uses a bounded aspect-correct bend and a uniform fit scale so the entire HUD remains visible without stretching its centre.
float2 CurveUV(float2 uv, float k, float aspect)
{
    float2 p = uv * 2.0 - 1.0;
    float aspectSquared = aspect * aspect;
    float2 bend = k * float2(1.0, aspectSquared) / (1.0 + aspectSquared);
    float fit = 1.0 + min(min(bend.x, bend.y), 0.0);
    float2 warped = p * (1.0 + bend * p.yx * p.yx) / fit;

    return warped * 0.5 + 0.5;
}

// 1 while the warped coordinate is still on the surface, 0 once it has left it. Out-of-surface pixels
// end up fully transparent rather than black, because the blit composites over the world.
float InsideMask(float2 uv)
{
    float2 s = step(0.0, uv) * step(uv, 1.0);
    return s.x * s.y;
}

// Dims the outer half of the screen, reaching (1 - strength) at the very edge. Driven by the screen
// coordinate rather than the warped one, so the fade follows the display and not the surface.
float EdgeFade(float2 screenUV, float strength)
{
    float2 d = abs(screenUV * 2.0 - 1.0);
    float dist = max(d.x, d.y);
    return 1.0 - strength * smoothstep(0.5, 1.0, dist);
}

// The HUD target holds premultiplied colour, because the service draws it with an ordinary over blend
// onto a target cleared to zero. Recovering straight alpha lets a shader scale alpha on its own for
// fades and masks without darkening the colour with it.
float4 SampleHud(float2 uv)
{
    float4 c = tex2D(HudTex, uv);
    c.rgb /= max(c.a, 0.0001);
    return c;
}

// The straight-alpha finish every shader ends with: tint, edge fade, and the on-surface mask.
float4 Finish(float4 col, float2 screenUV, float mask)
{
    col *= Tint;
    col.a *= EdgeFade(screenUV, EdgeFadeStr) * mask;
    return col;
}
