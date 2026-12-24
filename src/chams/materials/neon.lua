-- "Caramel" / Neon core: an opaque plasma surface driven by the shared neon
-- vertex and pixel stages. The block aura effect adds its shells afterwards.

local C = tw.dx.constants
local Util = require("chams.util")
local clamp = Util.clamp

local Neon = {}

function Neon.new(env)
    local jobs = env.jobs
    local report = env.report
    local stats = env.data.materials
    local block_color = env.block_color
    local clock = env.clock

    local function applies(live)
        return live.material == "neon" or live.material == "aura"
    end

    local function request(pool, category)
        local live = category.live
        if live.enabled and applies(live) then
            pool:want("neon_vs")
            pool:want("neon_ps")
        end
    end

    local function is_supported_geometry(category, group, index)
        if group == nil then return false end
        local group_name = string.lower(tostring(group))
        return string.match(group_name, "rendercommon%.cgr$") ~= nil
            and category.def.neon_geometry ~= nil
            and category.def.neon_geometry[index] == true
    end

    local function queue(state, category, group, index, known_r, known_g, known_b)
        local vertex = jobs.neon_vs
        local pixel = jobs.neon_ps
        if not vertex.ready or not pixel.ready then return false end
        if not is_supported_geometry(category, group, index) then return false end

        local live = category.live
        local p = live.params
        local neon = live.neon_params
        local r, g, b = known_r, known_g, known_b
        if r == nil then r, g, b = block_color.read() end
        if r ~= nil then
            neon[1] = clamp(r, 0, 1) * p[1]
            neon[2] = clamp(g, 0, 1) * p[2]
            neon[3] = clamp(b, 0, 1) * p[3]
        else
            neon[1], neon[2], neon[3] = p[1], p[2], p[3]
        end
        neon[4] = p[4]
        neon[5] = p[5]
        -- c2.x = animation time in seconds for plasma / scans / twinkling.
        neon[9] = clock.time
        neon[10], neon[11], neon[12] = 0, 0, 0

        local result = state:shader_pair(vertex.job, pixel.job, live.neon_options)
        if result < 0 then
            stats.neon_fallback = stats.neon_fallback + 1
            report:fail("neon.pair", "state:shader_pair", result)
            return false
        end

        result = state:render_state(C.ALPHABLENDENABLE, 1)
        if result < 0 then report:fail("neon.blend", "render_state", result); return true end
        result = state:render_state(C.SRCBLEND, C.BLEND_SRCALPHA)
        if result < 0 then report:fail("neon.blend", "render_state", result); return true end
        result = state:render_state(C.DESTBLEND, C.BLEND_INVSRCALPHA)
        if result < 0 then report:fail("neon.blend", "render_state", result); return true end
        result = state:render_state(C.BLENDOP, C.BLENDOP_ADD)
        if result < 0 then report:fail("neon.blend", "render_state", result); return true end

        stats.neon_queued = stats.neon_queued + 1
        report:applied(category.id, "neon")
        return true
    end

    return {
        applies = applies,
        request = request,
        queue = queue,
    }
end

return Neon
