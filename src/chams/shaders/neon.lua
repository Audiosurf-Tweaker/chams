-- Shared neon vertex stage and the "Caramel" pixel material for indexed geometry.
-- (FVF XYZ|NORMAL|TEX1). shader_pair supplies the live WORLD/VIEW/PROJECTION
-- matrices in vertex c0..c11.
--
-- The full surface is opaque so every pixel can write depth and survive the
-- later, depth-tested road. The glow comes from the shader: a drifting plasma
-- field, a layered Fresnel rim, moving scanlines and twinkling flecks.
-- Pixel registers:
--   c0 = block/tint colour rgb + brightness
--   c1 = opacity / strength, unused, mode (0 = plasma, 1 = hologram), unused
--   c2 = animation time in seconds, unused, unused, unused

local vertex = [=[
row_major float4x4 WorldMatrix : register(c0);
row_major float4x4 ViewMatrix : register(c4);
row_major float4x4 ProjectionMatrix : register(c8);
#ifndef TW_ECHO_INSTANCING
float4 ShellStyle : register(c12);
#endif

struct VS_IN
{
    float3 position : POSITION0;
    float3 normal : NORMAL0;
    float2 uv : TEXCOORD0;
#ifdef TW_BAKED_ECHO
    float3 part_position : TEXCOORD1;
#endif
#ifdef TW_ECHO_INSTANCING
    float4 shell_style : TEXCOORD3;
    float4 glow_params : TEXCOORD4;
#endif
};

struct VS_OUT
{
    float4 position : POSITION0;
    float3 view_pos : TEXCOORD0;
    float3 view_normal : TEXCOORD1;
    float3 local_pos : TEXCOORD2;
    float2 uv : TEXCOORD3;
#ifdef TW_ECHO_INSTANCING
    float4 glow_params : TEXCOORD4;
#endif
};

VS_OUT main(VS_IN input)
{
    VS_OUT output;
#ifdef TW_ECHO_INSTANCING
    const float4 style = input.shell_style;
    output.glow_params = input.glow_params;
#else
    const float4 style = ShellStyle;
#endif
    // x is shell inflation; yzw are a translation in view space.
    const float3 normal_dir = normalize(input.normal);
    const float3 shell_pos = input.position + normal_dir * style.x;
    const float4 world_pos = mul(float4(shell_pos, 1.0), WorldMatrix);
    float4 view_pos = mul(world_pos, ViewMatrix);
    view_pos.xyz += style.yzw;
    output.position = mul(view_pos, ProjectionMatrix);
    output.view_pos = view_pos.xyz;
#ifdef TW_BAKED_ECHO
    output.local_pos = input.part_position;
#else
    output.local_pos = input.position;
#endif
    output.uv = input.uv;

    // Cofactor transform of the normal for an arbitrary affine world matrix.
    const float3x3 world_view = mul((float3x3)WorldMatrix, (float3x3)ViewMatrix);
    const float3 x = cross(world_view[1], world_view[2]);
    const float3 y = cross(world_view[2], world_view[0]);
    const float3 z = cross(world_view[0], world_view[1]);
    const float orientation = dot(world_view[0], x) < 0 ? -1 : 1;
    output.view_normal = orientation * (normal_dir.x * x + normal_dir.y * y + normal_dir.z * z);
    return output;
}
]=]

local pixel = [=[
#ifndef TW_ECHO_INSTANCING
float4 GlowParams : register(c0);
#endif
float4 GlowMeta : register(c1);
float4 FxTime : register(c2);

struct PS_IN
{
    float3 view_pos : TEXCOORD0;
    float3 view_normal : TEXCOORD1;
    float3 local_pos : TEXCOORD2;
    float2 uv : TEXCOORD3;
#ifdef TW_ECHO_INSTANCING
    float4 glow_params : TEXCOORD4;
#endif
};

float hash13(float3 p)
{
    p = frac(p * 0.1031);
    p += dot(p, p.zyx + 31.32);
    return frac((p.x + p.y) * p.z);
}

float3 hash33(float3 p)
{
    p = frac(p * float3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yxz + 33.33);
    return frac((p.xxy + p.yxx) * p.zyx);
}

float value_noise(float3 p)
{
    const float3 i = floor(p);
    float3 f = frac(p);
    f = f * f * (3.0 - 2.0 * f);

    const float a = lerp(hash13(i + float3(0, 0, 0)), hash13(i + float3(1, 0, 0)), f.x);
    const float b = lerp(hash13(i + float3(0, 1, 0)), hash13(i + float3(1, 1, 0)), f.x);
    const float c = lerp(hash13(i + float3(0, 0, 1)), hash13(i + float3(1, 0, 1)), f.x);
    const float d = lerp(hash13(i + float3(0, 1, 1)), hash13(i + float3(1, 1, 1)), f.x);
    return lerp(lerp(a, b, f.y), lerp(c, d, f.y), f.z);
}

float4 main(PS_IN input) : COLOR0
{
#ifdef TW_ECHO_INSTANCING
    const float4 glow_params = input.glow_params;
#else
    const float4 glow_params = GlowParams;
#endif
    const float3 n = normalize(input.view_normal);
    const float3 view_dir = normalize(-input.view_pos);
    const float facing = saturate(abs(dot(n, view_dir)));

    const float rim = pow(1.0 - facing, 2.6);
    const float rim_hot = pow(1.0 - facing, 7.0);
    const float t = FxTime.x;
    const float3 p = input.local_pos;

    // Hologram mode, used for the ghost echoes and crystal shards. It is a
    // separate branch of this already-compiled job: additive, scanlined rim
    // energy rather than the opaque plasma body.
    if (GlowMeta.z > 0.5)
    {
        const float rim_hologram = pow(1.0 - facing, 2.1);
        const float hot = pow(1.0 - facing, 6.0);
        const float scan = 0.5 + 0.5 * sin(p.y * 165.0 - t * 7.5 + p.x * 7.0);
        const float sweep = 0.5 + 0.5 * sin(p.y * 12.0 + t * 2.3);
        const float flicker = 0.88 + 0.12 * sin(t * 19.0 + p.x * 17.0);
        const float energy = (0.20 + 0.68 * rim_hologram + 0.30 * hot
            + 0.20 * scan * sweep) * flicker;
        const float3 tinted = lerp(glow_params.rgb, float3(1.0, 1.0, 1.0),
            saturate(hot * 0.55 + rim_hologram * 0.20));
        const float strength = 0.55 + 0.45 * GlowMeta.x;
        const float3 colour = saturate(tinted * glow_params.a * strength * energy);
        return float4(colour, 1.0);
    }

    // Two octaves of drifting 3D value noise form the plasma inside the block.
    const float n1 = value_noise(p * 2.4 + float3(0.0, t * 0.42, 0.0));
    const float n2 = value_noise(p * 4.7 + float3(t * 0.27, -t * 0.19, 0.0));
    const float plasma = smoothstep(0.28, 0.78, n1 * 0.65 + n2 * 0.35);

    // Bright contour veins from the plasma field.
    const float vein_raw = saturate(1.0 - abs(n1 - 0.52) * 7.0);
    const float vein = vein_raw * vein_raw;

    // A slow moving scan band and fine bright hash lines.
    const float scan = 0.5 + 0.5 * sin(p.y * 22.0 - t * 3.2 + n1 * 2.0);
    const float band = 0.5 + 0.5 * sin(p.y * 7.0 + t * 1.1 + p.x * 3.0);

    // Sparse twinkling particles: a random point inside each small projected
    // cell. Mixing z into both 2D axes keeps particles visible on every face.
    const float2 spark_coord = float2(p.x + p.z * 0.371, p.y + p.z * 0.529);
    const float2 q = spark_coord * 11.0;
    const float2 cell = floor(q);
    const float2 f = frac(q) - 0.5;
    const float3 rnd = hash33(float3(cell, 17.0));
    const float2 offset = (rnd.xy - 0.5) * 0.6;
    const float radius = 0.075 + 0.125 * rnd.z;
    const float d = length(f - offset);
    const float spark_core = saturate(1.0 - d / radius);
    const float blink = 0.5 + 0.5 * sin(t * (1.5 + rnd.z * 4.0) + rnd.y * 6.2831853);
    const float spark = spark_core * spark_core * smoothstep(0.25, 0.85, blink);

    // The body is always filled: opacity is an artistic glow gain, while every
    // pixel is opaque so the later road is correctly hidden behind the block.
    const float body = 0.20 + 0.28 * facing + 0.34 * plasma + 0.10 * scan * band + 0.25 * vein;
    const float glow = body + rim * 0.95 + rim_hot * 0.85 + spark * 1.25 + 0.10 * scan * band;
    const float strength = 0.70 + 0.30 * GlowMeta.x;

    const float3 base = glow_params.rgb;
    const float3 tinted = lerp(base, float3(1.0, 1.0, 1.0),
        saturate(rim_hot * 0.62 + spark * 0.55 + vein * 0.25));
    const float3 colour = saturate(tinted * glow_params.a * strength * glow);
    return float4(colour, 1.0);
}
]=]

return {
    vertex = vertex,
    pixel = pixel,
}
