// The eyes of a tired character, drawn over the finished frame. Not a HUD surface: this reads the
// framebuffer, so it runs from RenderScreenspaceEffects through `marauth.exhaustion` and shares nothing
// with the HUD constant layout.
//
// Second version: one wide eye or two, and a look without blood vessels for players who would rather
// not see them. `marauth_eyelids_ps2x.hlsl` stays only for clients whose Workshop content predates this
// file; the Lua drives it with the old constant layout until they have this one.
//
// Two jobs. Under the lids the picture goes wrong the way tired eyes do: the two eyes stop converging
// into one image, focus softens, colour drains, the edges of vision close in, and a yawn leaves tears
// swimming along the lower lid. On top of that the lids themselves close, and they are not black. Light
// comes through skin, so a closed eye in a bright place is a dim red with the shadow of the retina's own
// blood vessels drifting across it, which is why the lid colour is fed in from the light at the eye.
//
//   c0 = (upper lid 0..1, two eyes 0..1, aspect ratio w/h, seconds wrapped to 1000)
//   c1 = (eye separation in uv, focus softness in uv, colour drain 0..1, tunnel 0..1)
//   c2 = (lid glow r, lid glow g, lid glow b, tears 0..1)
//   c3 = (retina drift x, retina drift y, heartbeat pulse 0..1, blood vessels 0..1)
//
// $basetexture is _rt_FullFrameFB. $texture1 is the retina map: R vessels, G cloud, B fundus brightness.
// Targets ps_2_0b, so every choice is made with step / lerp / saturate rather than a branch.

sampler SceneTex : register(s0);
sampler RetinaTex : register(s1);

const float4 Constants0 : register(c0);
const float4 Constants1 : register(c1);
const float4 Constants2 : register(c2);
const float4 Constants3 : register(c3);

#define LidTop      Constants0.x
#define TwoEyes     Constants0.y
#define Aspect      Constants0.z
#define Time        Constants0.w
#define Separation  Constants1.x
#define Softness    Constants1.y
#define Drain       Constants1.z
#define Tunnel      Constants1.w
#define LidGlow     Constants2.xyz
#define Tears       Constants2.w
#define RetinaDrift Constants3.xy
#define Pulse       Constants3.z
#define Vessels     Constants3.w

// Half-width of the soft edge of a lid, in the -1..1 screen space. A lid is too close to focus on.
#define LID_SOFT 0.17

// With two eyes, how far each sits from the middle of the screen and how wide it is. They overlap in
// the middle, so the two openings run into each other with a pinch where they meet.
#define EYE_OFFSET 0.42
#define EYE_WIDTH  0.62

struct PS_INPUT
{
    float2 uv    : TEXCOORD0;
    float2 zeros : TEXCOORD1;
    float2 tc2   : TEXCOORD2;
    float4 color : TEXCOORD3;
};

float4 main(PS_INPUT i) : COLOR
{
    float2 p = i.uv * 2.0 - 1.0;

    // Tears pool along the lower lid and bend the picture behind them, more the lower they sit.
    float pool = Tears * saturate(p.y * 1.4 + 0.35);
    float2 uv = i.uv;
    uv.x += pool * 0.005 * sin(p.y * 9.0 + Time * 1.9);
    uv.y += pool * 0.014 * sin(p.x * 5.0 - Time * 1.3);

    // The two eyes' images, a little off each other, averaged with a soft ring of neighbours. All taps
    // collapse onto one texel at zero, so a rested character's picture passes through untouched.
    float2 eye = float2(Separation, Separation * 0.2);
    float2 ring = float2(Softness, Softness * Aspect);
    float3 col = tex2D(SceneTex, uv + eye).rgb * 0.3;
    col += tex2D(SceneTex, uv - eye).rgb * 0.3;
    col += tex2D(SceneTex, uv + ring).rgb * 0.1;
    col += tex2D(SceneTex, uv - ring).rgb * 0.1;
    col += tex2D(SceneTex, uv + ring * float2(-1.0, 1.0)).rgb * 0.1;
    col += tex2D(SceneTex, uv + ring * float2(1.0, -1.0)).rgb * 0.1;

    float luma = dot(col, float3(0.3, 0.59, 0.11));
    col = lerp(col, luma * float3(1.0, 0.97, 0.92), Drain);

    float2 reach = p * float2(1.0, 0.82);
    col *= 1.0 - Tunnel * smoothstep(0.3, 1.3, sqrt(dot(reach, reach)));

    // Each lid edge is a parabola: the upper arches away from the middle of the eye, the lower is
    // flatter, and together they leave the almond a real eye looks out of. Fully closed they overlap.
    // The lower lid moves far less than the upper and only really rises near the end, and one lid
    // drifts a little lower than the other, the way a tired face does.
    float bottom = LidTop * LidTop * LidTop;
    float tilt = sin(Time * 0.23) * LidTop * 0.05;
    float upperBase = lerp(-1.95, 0.22, LidTop) + tilt * p.x;
    float lowerBase = lerp(1.95, 0.08, bottom) - tilt * 0.5 * p.x;

    float arch = p.x * p.x;
    float one = max(upperBase + 0.6 * arch - p.y, p.y - lowerBase + 0.28 * arch);

    // Two eyes: the same almond around each eye's own centre. A pixel is open if either eye sees it.
    float xl = (p.x + EYE_OFFSET) / EYE_WIDTH;
    float xr = (p.x - EYE_OFFSET) / EYE_WIDTH;
    float left = max(upperBase + 0.6 * xl * xl - p.y, p.y - lowerBase + 0.28 * xl * xl);
    float right = max(upperBase + 0.6 * xr * xr - p.y, p.y - lowerBase + 0.28 * xr * xr);

    float inside = lerp(one, min(left, right), TwoEyes);
    float mask = smoothstep(-LID_SOFT, LID_SOFT, inside);

    // The lashes are a blur of shadow just past the lid, and the rim is the thinnest skin, so it glows.
    col *= 1.0 - 0.6 * smoothstep(-LID_SOFT * 3.0, -LID_SOFT * 0.5, inside);
    float rim = 1.0 - smoothstep(0.0, LID_SOFT * 2.5, inside);

    float2 rv = float2((i.uv.x - 0.5) * Aspect * 0.56, (i.uv.y - 0.5) * 0.56) + 0.5 + RetinaDrift;
    float3 retina = tex2D(RetinaTex, rv).rgb;
    float cloud = tex2D(RetinaTex, rv * 0.7 + float2(Time * 0.006, Time * -0.004)).g;

    // Without the blood vessels the fundus shading goes too, since its bright disc reads as an eyeball.
    float fundus = lerp(0.9, 0.5 + retina.b * 0.8, Vessels);
    float tissue = fundus * (0.7 + cloud * 0.6) * (1.0 + rim * 1.2);
    float vessels = 1.0 - retina.r * (0.48 + Pulse * 0.5) * Vessels;
    float3 lid = LidGlow * tissue * vessels * (1.0 + Pulse * 0.35);

    return float4(lerp(col, lid, mask), 1.0);
}
