-- "Crystal glass" material for indexed player-car geometry: translucent
-- prismatic shading, alpha blend and no depth writes.

local C = tw.dx.constants

local Crystal = {}

function Crystal.new(env)
    local jobs = env.jobs
    local report = env.report
    local stats = env.data.materials
    local clock = env.clock

    local function applies(category, live)
        return category.id == "player" and live.material == "crystal"
    end

    local function request(pool, category)
        local live = category.live
        if live.enabled and applies(category, live) then
            pool:want("neon_vs")
            pool:want("crystal_ps")
        end
    end

    local function queue(state, category)
        local vertex = jobs.neon_vs
        local pixel = jobs.crystal_ps
        if not vertex.ready or not pixel.ready then return false end

        local live = category.live
        local p = live.params
        local params = live.neon_params
        params[1], params[2], params[3] = p[1], p[2], p[3]
        params[4], params[5] = p[4], p[5]
        params[9] = clock.time
        params[10], params[11], params[12] = 0, 0, 0

        local result = state:shader_pair(vertex.job, pixel.job, live.neon_options)
        if result < 0 then
            stats.crystal_fallback = stats.crystal_fallback + 1
            report:fail("crystal.pair", "state:shader_pair", result)
            return false
        end

        result = state:render_state(C.ALPHABLENDENABLE, 1)
        if result < 0 then report:fail("crystal.state", "render_state", result); return true end
        result = state:render_state(C.SRCBLEND, C.BLEND_SRCALPHA)
        if result < 0 then report:fail("crystal.state", "render_state", result); return true end
        result = state:render_state(C.DESTBLEND, C.BLEND_INVSRCALPHA)
        if result < 0 then report:fail("crystal.state", "render_state", result); return true end
        result = state:render_state(C.BLENDOP, C.BLENDOP_ADD)
        if result < 0 then report:fail("crystal.state", "render_state", result); return true end
        -- Glass must not stop later transparent parts from showing through.
        result = state:render_state(C.ZWRITEENABLE, 0)
        if result < 0 then report:fail("crystal.state", "render_state", result); return true end

        stats.crystal_queued = stats.crystal_queued + 1
        report:applied(category.id, "crystal")
        return true
    end

    return {
        applies = applies,
        request = request,
        queue = queue,
    }
end

return Crystal
