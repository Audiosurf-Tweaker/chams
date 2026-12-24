-- Material subsystem: the shared glow path plus custom world materials.

local BlockColor = require("chams.block_color")
local Glow = require("chams.materials.glow")
local Neon = require("chams.materials.neon")
local Crystal = require("chams.materials.crystal")

local Materials = {}

function Materials.new(env)
    local data = env.data
    local stats = {
        applied = {},
        unknown_ops = {},
        first_unknown = "",
        neon_queued = 0,
        neon_fallback = 0,
        crystal_queued = 0,
        crystal_fallback = 0,
    }
    data.materials = stats
    env.block_color = BlockColor.new(env.report)
    return {
        glow = Glow.new(env),
        neon = Neon.new(env),
        crystal = Crystal.new(env),
    }
end

return Materials
