-- Neon block halo: after a block draw, the same #4368 triangle mesh is drawn
-- twice more, inflated along its normals and additively lit by aura_shell.

local dx = tw.dx
local c = dx.constants
local Util = require("chams.util")
local finite = Util.finite
local clamp = Util.clamp
local shell = require("chams.shaders.shell")

local LAYER_SPECS = {
    { inflate = 0.060, intensity = 0.60, power = 1.50, hot_mix = 0.55 },
    { inflate = 0.190, intensity = 0.30, power = 1.20, hot_mix = 0.30 },
}

local BlockAura = {}

function BlockAura.new(env, category)
    local report = env.report
    local jobs = env.jobs
    local clock = env.clock
    local effects = env.data.effects or {}
    env.data.effects = effects
    local stats = effects.block_aura or {}
    effects.block_aura = stats
    stats.attach_calls = stats.attach_calls or 0
    stats.attached = stats.attached or 0
    stats.post_calls = stats.post_calls or 0
    stats.layers_drawn = stats.layers_drawn or 0
    stats.color_missing = stats.color_missing or 0

    local vertices = nil
    if dx.structs.effect_vertices and #shell.indices <= 3072 then
        vertices = dx.structs.effect_vertices(#shell.indices)
        for slot = 1, #shell.indices do
            local source_index = shell.indices[slot] - 1
            local base = source_index * 3
            local point = vertices[slot - 1]
            point.x = shell.positions[base + 1]
            point.y = shell.positions[base + 2]
            point.z = shell.positions[base + 3]
            point.nx = shell.normals[base + 1]
            point.ny = shell.normals[base + 2]
            point.nz = shell.normals[base + 3]
        end
    else
        report:issue("block_aura.vertices",
            "effect_vertices unavailable or aura mesh too large", false)
    end

    local layers = {}
    for _, spec in ipairs(LAYER_SPECS) do
        local style = { spec.inflate, 0, 0, 0 }
        local params = { 1, 1, 1, 0, 0, spec.power, spec.hot_mix, 0 }
        layers[#layers + 1] = {
            intensity = spec.intensity,
            params = params,
            options = {
                transforms = 0,
                vertex = { first = 12, values = style },
                pixel = { first = 0, values = params },
            },
        }
    end

    local missing_color = { 1, 1, 1 }

    local function on_geometry(cat, state, geometry_group, geometry_index, target_index)
        if category == nil or cat ~= category or not cat.live.enabled
            or cat.live.material ~= "aura" then
            return nil
        end
        if target_index ~= 4339 or geometry_index ~= 4368 then return nil end

        stats.attach_calls = stats.attach_calls + 1
        local r, g, b = env.block_color.read()
        local result = state:set_postprocess_data({
            r or missing_color[1], g or missing_color[2], b or missing_color[3],
        })
        if result < 0 then
            report:fail("block_aura.attach", "state:set_postprocess_data", result)
        else
            stats.attached = stats.attached + 1
        end
        if r == nil then stats.color_missing = stats.color_missing + 1 end
        return r, g, b
    end

    local function on_postprocess(state)
        if category == nil or not category.live.enabled
            or category.live.material ~= "aura" then
            return
        end
        local group, index = state:geometry()
        if index ~= 4368 or group == nil
            or string.match(string.lower(tostring(group)), "rendercommon%.cgr$") == nil then
            return
        end

        stats.post_calls = stats.post_calls + 1
        local color = state:postprocess_data()
        if type(color) ~= "table"
            or not finite(color[1]) or not finite(color[2]) or not finite(color[3]) then
            stats.color_missing = stats.color_missing + 1
            color = missing_color
        end
        if not vertices or not jobs.neon_vs.ready or not jobs.aura_shell.ready then return end

        local live = category.live
        local p = live.params
        local gain = clamp((0.5 + 2.1 * p[5]) * p[4], 0.0, 4.0)
        local r = color[1] * p[1]
        local g = color[2] * p[2]
        local b = color[3] * p[3]

        local hr = state:render_state(c.ALPHABLENDENABLE, 1)
        if hr < 0 then report:fail("block_aura.state", "render_state", hr); return end
        hr = state:render_state(c.SRCBLEND, c.BLEND_ONE)
        if hr < 0 then report:fail("block_aura.state", "render_state", hr); return end
        hr = state:render_state(c.DESTBLEND, c.BLEND_ONE)
        if hr < 0 then report:fail("block_aura.state", "render_state", hr); return end
        hr = state:render_state(c.BLENDOP, c.BLENDOP_ADD)
        if hr < 0 then report:fail("block_aura.state", "render_state", hr); return end

        for _, layer in ipairs(layers) do
            local params = layer.params
            params[1], params[2], params[3] = r, g, b
            params[4] = gain * layer.intensity
            params[5] = clock.time
            local pair_result = state:shader_pair(jobs.neon_vs.job, jobs.aura_shell.job, layer.options)
            if pair_result < 0 then
                report:fail("block_aura.shader", "state:shader_pair", pair_result)
                return
            end
            local draw_result = state:draw_effect(vertices)
            if draw_result < 0 then
                report:fail("block_aura.draw", "state:draw_effect", draw_result)
                return
            end
            stats.layers_drawn = stats.layers_drawn + 1
        end
    end

    local function subscribe()
        local channel = dx.object3d_ch("RenderCommon", 4339)
        if channel.on_postprocess then
            channel:on_postprocess(on_postprocess)
        else
            report:issue("block_aura.postprocess",
                "on_postprocess is missing on RenderCommon #4339", false)
        end
    end

    local function request(pool, cat)
        if category ~= nil and cat == category and cat.live.enabled
            and cat.live.material == "aura" then
            pool:want("aura_shell")
        end
    end

    return {
        on_geometry = on_geometry,
        subscribe = subscribe,
        request = request,
    }
end

return BlockAura
