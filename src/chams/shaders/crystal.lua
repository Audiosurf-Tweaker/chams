-- "Crystal glass" material for indexed player-car geometry.
--
-- Uses the same vertex stage as the neon materials (neon_vs): it provides
-- view-space position/normal, local position and the first UV set. The pixel
-- stage is intentionally translucent: a cooler glass body, prismatic
-- refraction-like bands and bright Fresnel facets. Depth and draw order stay
-- the game's; only the blend factors are requested by the crystal material.
--
-- Pixel registers:
--   c0 = tint rgb + brightness
--   c1 = opacity / glass density, unused, unused, unused
--   c2 = animation time in seconds, unused, unused, unused

local pixel = [=[
float4 CrystalParams : register(c0);
float4 CrystalMeta : register(c1);
float4 FxTime : register(c2);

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
    const float t = FxTime.x;
    const float3 n = normalize(input.view_normal);
    const float3 v = normalize(-input.view_pos);
    const float facing = saturate(abs(dot(n, v)));
    const float3 p = input.local_pos;

    // Sweeping internal caustics: two slow refracted noise fields plus sharp
    // crystal veins. The view angle shifts the pattern like light in glass.
    const float n1 = value_noise(p * 2.8 + n * 1.3 + float3(0.0, t * 0.13, t * 0.08));
    const float n2 = value_noise(p * 6.1 - n * 1.8 + float3(t * 0.17, 0.0, -t * 0.11));
    const float caustic = smoothstep(0.43, 0.80, n1 * 0.62 + n2 * 0.38);
    const float vein_raw = saturate(1.0 - abs(n1 - 0.53) * 8.0);
    const float vein = vein_raw * vein_raw;

    // Sharp, angular facets: a slowly rotating saw-like interference built
    // from the local position and the view-facing normal.
    const float facet_phase = (p.x * 0.71 + p.y * 0.37 + p.z * 0.56) * 14.0
        + n.x * 2.7 + n.y * 1.9 + t * 0.45;
    const float facet_raw = saturate(1.0 - abs(frac(facet_phase) * 2.0 - 1.0));
    const float facet = facet_raw * facet_raw * facet_raw;

    // Sparse prismatic glints that breathe independently across the hull.
    const float3 cell_pos = p * 7.0 + n * 2.0;
    const float3 cell = floor(cell_pos);
    const float3 local = frac(cell_pos) - 0.5;
    const float glint_hash = hash13(cell + floor(n * 17.0));
    const float glint_gate = 0.5 + 0.5 * sin(t * (1.1 + glint_hash * 2.5) + glint_hash * 43.0);
    const float glint = pow(saturate(1.0 - length(local) * 2.2), 5.0)
        * smoothstep(0.62, 0.96, glint_gate);

    const float fresnel = pow(1.0 - facing, 2.7);
    const float hot_edge = pow(1.0 - facing, 6.5);

    // Prismatic dispersion: angle-dependent pastel hue, mixed back toward the
    // chosen Tint so white reads as clear ice rather than fixed rainbow paint.
    const float3 spectrum = 0.5 + 0.5 * cos(6.2831853 * (
        facing * 1.35 + n1 * 0.35 + float3(0.00, 0.33, 0.67)));
    const float prism_mix = saturate(fresnel * 0.70 + facet * 0.18);
    float3 base = CrystalParams.rgb * lerp(float3(1.0, 1.0, 1.0), spectrum, 0.62);
    base = lerp(base, CrystalParams.rgb, 0.22);

    const float body = 0.22 + 0.24 * facing + 0.38 * caustic + 0.18 * vein + 0.16 * facet;
    const float glow = body + fresnel * 0.95 + hot_edge * 1.10 + glint * 1.30;
    const float strength = 0.65 + 0.35 * CrystalMeta.x;

    float3 colour = base * glow * CrystalParams.a * strength;
    colour = lerp(colour, float3(1.0, 1.0, 1.0) * glow * CrystalParams.a * strength,
        saturate(hot_edge * 0.68 + glint * 0.70 + facet * 0.10));

    // Glass density: more transparent looking straight through a facet and
    // nearly opaque along its grazing rim. Opacity still reads as "how much
    // glass", not as a glow-only knob.
    const float density = 0.18 + 0.68 * CrystalMeta.x;
    const float alpha = saturate(density * (0.55 + 0.45 * facing) + fresnel * 0.62 + hot_edge * 0.16);
    return float4(saturate(colour), alpha);
}
]=]

return { pixel = pixel }
