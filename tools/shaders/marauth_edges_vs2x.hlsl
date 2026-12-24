// The shader model 3 vertex shader `marauth_edges2` is drawn through. Not a HUD surface. Direct3D 9 wants a
// ps_3_0 pixel shader paired with a vs_3_0 vertex shader: some drivers put up with the engine's older
// default one and others answer it with a black screen.
//
// A fullscreen quad drawn in a 2D context arrives in pixels with an identity model matrix, so the engine's
// view-projection alone places it.

const float4x4 ViewProj : register(c8);

struct VS_INPUT
{
    float4 pos : POSITION;
    float2 uv  : TEXCOORD0;
};

struct VS_OUTPUT
{
    float4 pos : POSITION;
    float2 uv  : TEXCOORD0;
};

VS_OUTPUT main(const VS_INPUT vert)
{
    VS_OUTPUT o = (VS_OUTPUT)0;
    o.pos = mul(vert.pos, ViewProj);
    o.uv = vert.uv;

    return o;
}
