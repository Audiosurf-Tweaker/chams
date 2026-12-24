-- Pixel-only glow shaders for API 10.
--
-- The vertex stage stays the game's fixed-function pipeline: lighting, vertex
-- colours, texture-coordinate generation, the world/view/projection transforms
-- and the original FVF are all still the game's. A ps_2_0 shader replaces only
-- the final fixed-function texture blend, so COLOR0 is the lit surface colour
-- and TEXCOORD0 is stage 0's coordinate (including generated coordinates).
--
-- Quest3D's own texture stage is read at draw time with state:texture_stage(0);
-- the material chooses the variant that reproduces its colour operation.
--
-- Pixel registers:
--   c0 = tint.r, tint.g, tint.b, brightness
--   c1 = opacity, unused, unused, unused

local template = [=[
sampler2D BaseTex : register(s0);
float4 GlowParams : register(c0);
float4 GlowMeta : register(c1);

float4 main(float4 vertexColor : COLOR0, float2 uv : TEXCOORD0) : COLOR0
{
#if GLOW_OP == 0
    float3 base = vertexColor.rgb;
#else
    float3 lit = vertexColor.rgb;
    float3 sampled = tex2D(BaseTex, uv).rgb;
#if GLOW_OP == 4
    float3 base = lit * sampled;
#elif GLOW_OP == 5
    float3 base = lit * sampled * 2.0;
#elif GLOW_OP == 6
    float3 base = lit * sampled * 4.0;
#elif GLOW_OP == 8
    float3 base = lit + sampled - 0.5;
#elif GLOW_OP == 10
    float3 base = lit - sampled;
#elif GLOW_OP == 11
    float3 base = lit + sampled - lit * sampled;
#else
    float3 base = float3(0.0, 0.0, 0.0);
#endif
#endif

    float3 colour = saturate(base * GlowParams.rgb * GlowParams.a);
    return float4(colour, GlowMeta.x);
}
]=]

-- D3DTOP values used here. MODULATE, MODULATE2X and SUBTRACT are also named
-- by tw.dx.constants; D3D9 does not renumber the other two in between.
local operators = {
    flat = 0,
    modulate = 4,
    modulate2x = 5,
    modulate4x = 6,
    addsigned = 8,
    subtract = 10,
    addsmooth = 11,
}

return function(name)
    local op = operators[name]
    assert(op ~= nil, "unknown glow shader " .. tostring(name))
    return "#define GLOW_OP " .. tostring(op) .. "\n" .. template
end
