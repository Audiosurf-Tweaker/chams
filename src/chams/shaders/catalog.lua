-- Every logical shader in the script, registered once with the eight-slot pool.

local ShaderPool = require("chams.shaders.pool")
local glow_source = require("chams.shaders.glow")
local neon_source = require("chams.shaders.neon")
local aura_source = require("chams.shaders.aura")
local crystal_source = require("chams.shaders.crystal")

local pool = ShaderPool.new(8)
local jobs = {}
local order = {}

local function define(name, source, profile, priority)
    local info = pool:define(name, source, profile, priority)
    jobs[name] = info
    order[#order + 1] = name
    return info
end

for _, name in ipairs({
    "flat", "modulate", "modulate2x", "modulate4x", "subtract",
}) do
    define(name, glow_source(name), "ps_2_0", name == "modulate4x" and 20 or 80)
end

define("neon_vs", neon_source.vertex, "vs_3_0", 90)
define("neon_ps", neon_source.pixel, "ps_3_0", 85)
define("aura_shell", aura_source.pixel, "ps_3_0", 85)
define("crystal_ps", crystal_source.pixel, "ps_3_0", 90)

return {
    pool = pool,
    jobs = jobs,
    order = order,
}
