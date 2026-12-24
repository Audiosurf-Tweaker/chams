-- Crystal aura: three orbiting, faceted clip-space shards around the current
-- player anchor. This is independent of the captured-mesh Echo effect.

local dx = tw.dx
local glyph = require("chams.shaders.glyph")

local HALF_WIDTH = 0.075
local HALF_HEIGHT = 0.045

local CrystalAura = {}

function CrystalAura.new(env)
    local report = env.report
    local jobs = env.jobs
    local clock = env.clock
    local effects = env.data.effects or {}
    env.data.effects = effects
    local stats = effects.crystal_aura or {}
    effects.crystal_aura = stats
    stats.draws = stats.draws or 0

    local vertices = nil
    if dx.structs.effect_vertices then
        vertices = dx.structs.effect_vertices(#glyph.vertices)
    else
        report:issue("crystal_aura.setup",
            "Crystal aura needs tw.dx.structs.effect_vertices", false)
    end

    local holo_params = { 1, 1, 1, 1, 1, 0, 1, 0, 0, 0, 0, 0 }
    local holo_vertex_values = {}
    for _ = 1, 3 do
        for row = 0, 3 do
            for col = 0, 3 do
                holo_vertex_values[#holo_vertex_values + 1] = row == col and 1 or 0
            end
        end
    end
    for _ = 1, 4 do holo_vertex_values[#holo_vertex_values + 1] = 0 end
    local holo_options = {
        vertex = { first = 0, values = holo_vertex_values },
        pixel = { first = 0, values = holo_params },
    }

    local function draw_glyph(state, ax, ay, az, half_width, half_height,
        r, g, b, gain, strength)
        local base_vertices = glyph.vertices
        for index = 1, #base_vertices do
            local base = base_vertices[index]
            local point = vertices[index - 1]
            local px = ax + base[1] * half_width
            local py = ay + base[2] * half_height
            local pz = az - 0.0015
            point.x, point.y, point.z = px, py, pz
            local length = math.sqrt(px * px + py * py + pz * pz)
            if length < 0.00001 then length = 1.0 end
            local nx = -px / length + base[3] * 0.62
            local ny = -py / length + base[4] * 0.62
            local nz = -pz / length + base[5] * 0.62
            local nlength = math.sqrt(nx * nx + ny * ny + nz * nz)
            if nlength < 0.00001 then nlength = 1.0 end
            point.nx, point.ny, point.nz = nx / nlength, ny / nlength, nz / nlength
        end
        holo_params[1], holo_params[2], holo_params[3] = r, g, b
        holo_params[4] = gain
        holo_params[5] = strength
        holo_params[6] = 0
        holo_params[7] = 1
        holo_params[8] = 0
        holo_params[9] = clock.time
        holo_params[10], holo_params[11], holo_params[12] = 0, 0, 0

        local hr = state:shader_pair(jobs.neon_vs.job, jobs.neon_ps.job, holo_options)
        if hr < 0 then
            report:fail("crystal_aura.shader", "state:shader_pair", hr)
            return false
        end
        hr = state:draw_effect(vertices)
        if hr < 0 then
            report:fail("crystal_aura.draw", "state:draw_effect", hr)
            return false
        end
        return true
    end

    local function draw(state, live, anchor)
        if vertices == nil then return true end
        if not jobs.neon_vs.ready or not jobs.neon_ps.ready then return true end

        local p = live.params
        local strength = 0.55 + 0.45 * p[5]
        local base_gain = p[4] * (0.45 + 0.55 * p[5]) * 0.95
        local orbit = clock.time * 1.35
        for shard = 1, 3 do
            local angle = orbit + shard * 2.0943951
            local pulse = 0.84 + 0.16 * math.sin(clock.time * 2.1 + shard * 1.7)
            local sx = anchor.ax + math.cos(angle) * 0.105
            local sy = anchor.ay + math.sin(angle) * 0.043
            local scale = (0.34 + 0.06 * math.sin(angle * 1.7)) * pulse
            if not draw_glyph(state, sx, sy, anchor.az,
                HALF_WIDTH * scale, HALF_HEIGHT * scale,
                p[1], p[2], p[3], base_gain * 0.72 * pulse, strength) then
                return false
            end
            stats.draws = stats.draws + 1
        end
        return true
    end

    return { draw = draw }
end

return CrystalAura
