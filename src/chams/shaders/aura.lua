-- Pixel shader for the Neon material's postprocess glow shell.
--
-- The shell is the actual block mesh (#4368), inflated in neon_vs along its
-- outward normals, and drawn after the road in object:on_postprocess with
-- read-only scene depth. Because it is real geometry, the glow follows the
-- block shape and is automatically clipped by anything already in front.
--
-- Pixel registers:
--   c0 = block/tint colour rgb, layer glow gain
--   c1 = animation time, rim power, hot-edge mix, unused
--
-- Blend state: additive (ONE, ONE).

local pixel = [=[
float4 AuraColor : register(c0);
float4 AuraMeta : register(c1);

struct PS_IN
{
    float3 view_pos : TEXCOORD0;
    float3 view_normal : TEXCOORD1;
    float3 local_pos : TEXCOORD2;
    float2 uv : TEXCOORD3;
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

float4 main(PS_IN input) : COLOR0
{
    const float3 n = normalize(input.view_normal);
    const float3 view_dir = normalize(-input.view_pos);
    const float facing = saturate(abs(dot(n, view_dir)));
    const float t = AuraMeta.x;

    // Broad soft rim + a tight white-hot outline at the inflated silhouette.
    const float rim = pow(1.0 - facing, AuraMeta.y);
    const float hot = pow(1.0 - facing, 4.0);

    // Slow electric pulse running over the shell.
    const float band = 0.5 + 0.5 * sin(input.local_pos.y * 9.0 - t * 2.6 + input.local_pos.x * 4.0);
    const float shimmer = 0.84 + 0.16 * band;

    // Sparse twinkles: particles belonging to the glow shell itself.
    const float2 coord = float2(
        input.local_pos.x + input.local_pos.z * 0.371,
        input.local_pos.y + input.local_pos.z * 0.529) * 12.0;
    const float2 cell = floor(coord);
    const float2 f = frac(coord) - 0.5;
    const float3 rnd = hash33(float3(cell, 17.0));
    const float2 offset = (rnd.xy - 0.5) * 0.6;
    const float radius = 0.06 + 0.10 * rnd.z;
    const float spark_core = saturate(1.0 - length(f - offset) / radius);
    const float blink = 0.5 + 0.5 * sin(t * (1.5 + 4.0 * rnd.z) + rnd.y * 6.2831853);
    const float spark = spark_core * spark_core * smoothstep(0.45, 0.95, blink);

    const float energy = rim * shimmer + hot * 0.45 + spark * (0.25 + 0.75 * rim);
    const float3 base = AuraColor.rgb;
    const float3 tinted = lerp(base, float3(1.0, 1.0, 1.0), saturate(hot * AuraMeta.z + spark * 0.35));
    return float4(saturate(tinted * AuraColor.a * energy), 1.0);
}
]=]

return { pixel = pixel }
